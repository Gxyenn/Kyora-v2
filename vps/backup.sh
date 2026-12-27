#!/usr/bin/env bash
# =============================================================================
#  Cadangan Pintar Kyora — Postgres (semua skema + media) + sqld + .env + migrasi.
#  Otomatis menyesuaikan skema/tabel terbaru, memverifikasi integritas SHA-256,
#  dan mengemas semuanya dalam satu ZIP siap pindah server.
#
#      ./backup.sh                  cadangan penuh (semua berkas + ZIP terverifikasi)
#      ./backup.sh --ringkas        hanya simpan ZIP gabungan (hemat ruang disk)
#      ./backup.sh --otomatis       mode terjadwal/cron (penuh + retensi aman)
#      ./backup.sh --cek <file.zip> periksa isi & integritas ZIP tanpa memulihkan
#      ./backup.sh --sqld-saja      hanya ekspor sqld (dipakai `pasang.sh sqld cadangan`)
#
#  Berkas yang dibuat:
#      kyora-backup-<waktu>.zip       SEMUANYA dalam satu ZIP (format v2 + SHA-256)
#                                     — inilah yang dibawa saat pindah server
#                                     (pasang baru: ./start.sh --backup kyora-backup-<waktu>.zip
#                                      atau pulihkan: ./pulihkan.sh kyora-backup-<waktu>.zip)
#      kyora-backup-terbaru.zip       symlink ke ZIP terverifikasi terbaru
#      postgres-<waktu>.dump          pg_dump -Fc (pulihkan lewat ./pulihkan.sh)
#      postgres-penuh-<waktu>.sql.gz  pg_dumpall: semua database + peran
#      postgres-sql-<waktu>.sql.gz    pg_dump teks: skema + data, siap dijalankan
#      postgres-data-<waktu>.sql.gz   pg_dump teks: data saja (untuk isi database kosong)
#      sqld-<waktu>.jsonl             seluruh isi sqld (chat, komentar, transaksi, gift)
#      env-<waktu>.bak                salinan .env (rahasia, mode 600)
#
#  Jadwalkan: dipasang otomatis oleh pasang.sh (03:15). Manual: crontab -e →
#    15 3 * * * cd <repo>/vps && BACKUP_DIR=$HOME/backup bash <repo>/vps/backup.sh --otomatis >> $HOME/backup/cron.log 2>&1
#  Cara pulihkan tiap jenis berkas: lihat vps/BACKUP-README.md
# =============================================================================
set -euo pipefail
cd "$(dirname -- "${BASH_SOURCE[0]}")"
DIR="$(pwd)"
ROOT="$(cd .. && pwd)"
export BACKUP_DIR="${BACKUP_DIR:-$HOME/backup}"
case "$BACKUP_DIR" in /*) ;; *) echo "  !! BACKUP_DIR relatif ($BACKUP_DIR) menjadi $DIR/$BACKUP_DIR di dalam repo — backup ikut hilang bila repo dihapus. Pakai path absolut di luar repo." >&2; BACKUP_DIR="$DIR/$BACKUP_DIR"; export BACKUP_DIR ;; esac

MODE="penuh"
RINGKAS=0
CEK_TARGET=""
while [ $# -gt 0 ]; do
  case "$1" in
    --sqld-saja|sqld) MODE="sqld" ;;
    --ringkas|--zip-saja) RINGKAS=1 ;;
    --otomatis|--auto) MODE="penuh" ;;
    --cek|--verify)
      MODE="cek"
      CEK_TARGET="${2:-}"
      [ -n "$CEK_TARGET" ] || { echo "Pakai: ./backup.sh --cek <berkas.zip>" >&2; exit 1; }
      shift ;;
    -h|--help) sed -n '2,/^# =====/p' "$DIR/$(basename "${BASH_SOURCE[0]}")" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Pilihan tidak dikenal: $1 (coba --help)" >&2; exit 1 ;;
  esac
  shift
done

ingat() { printf '  !!  %s\n' "$*" >&2; }
info()  { printf '==> %s\n' "$*"; }
ok()    { printf '  ok  %s\n' "$*"; }

# ------------------------------------------------------ verifikasi ZIP (--cek) --
verifikasi_zip() {
  local target="$1"
  [ -s "$target" ] || { ingat "Berkas tidak ditemukan atau kosong: $target"; return 1; }
  command -v python3 >/dev/null 2>&1 || { ingat "python3 diperlukan untuk memeriksa ZIP."; return 1; }
  TARGET="$target" python3 -I - <<'PY'
import hashlib, json, os, sys, zipfile

path = os.environ["TARGET"]
try:
    z = zipfile.ZipFile(path, "r")
except Exception as e:
    print(f"  xx  ZIP rusak atau tidak valid: {e}", file=sys.stderr)
    sys.exit(1)

bad = z.testzip()
if bad is not None:
    print(f"  xx  ZIP korup pada berkas: {bad}", file=sys.stderr)
    sys.exit(1)

names = set(z.namelist())
size_mb = os.path.getsize(path) / (1024 * 1024)
print(f"Berkas    : {path} ({size_mb:.2f} MiB)")

if "manifest.json" in names:
    m = json.loads(z.read("manifest.json").decode("utf-8"))
    if (m.get("format") or 2) > 2:
        print(f"  xx  Format backup v{m.get('format')} lebih baru dari script ini — perbarui repo dulu (./start.sh --update).", file=sys.stderr)
        sys.exit(1)
    if not ({"postgres.dump", "postgres-sql.sql.gz"} & names):
        print("  xx  ZIP tidak berisi backup Postgres!", file=sys.stderr)
        sys.exit(1)
    if m.get("sqld_status") not in (None, "ok"):
        print(f"  !!  sqld di backup ini statusnya '{m.get('sqld_status')}' — chat/gift mungkin tidak ikut.", file=sys.stderr)
    if "env.bak" not in names:
        print("  !!  ZIP tidak berisi env.bak — rahasia/JWT lama tidak bisa digabung otomatis.", file=sys.stderr)
    print(f"Format    : Kyora Smart Backup v{m.get('format', 2)}")
    print(f"Waktu     : {m.get('waktu', '-')} ({m.get('timestamp_iso', '-')})")
    if m.get("git_commit"):
        print(f"Versi     : {m.get('git_commit')} (branch {m.get('git_branch', '-')}, repo {m.get('git_remote', '-')})")
    if m.get("postgres_version"):
        print(f"Postgres  : {m.get('postgres_version')}")
    if m.get("schemas"):
        print(f"Skema     : {', '.join(m['schemas'])}")
    if m.get("latest_migration"):
        print(f"Migrasi   : {m.get('migrations_count', 0)} terpasang (terbaru: {m['latest_migration']})")
    st = m.get("stats") or {}
    if st:
        parts = []
        if st.get("users") is not None: parts.append(f"users={st['users']}")
        if st.get("media") is not None: parts.append(f"media={st['media']} ({st.get('media_size', '-')})")
        if st.get("clans") is not None: parts.append(f"clans={st['clans']}")
        if st.get("sqld_rows") is not None: parts.append(f"sqld={st['sqld_rows']} baris")
        if parts:
            print(f"Ringkasan : {', '.join(parts)}")
    if m.get("env_keys"):
        print(f"Kunci .env: {len(m['env_keys'])} variabel tersimpan")

    # Verifikasi SHA-256 setiap berkas di manifest
    files = m.get("files") or {}
    gagal = 0
    for fname, meta in files.items():
        if fname not in names:
            print(f"  xx  Berkas hilang dari ZIP: {fname}", file=sys.stderr)
            gagal += 1
            continue
        h = hashlib.sha256()
        with z.open(fname) as fh:
            for chunk in iter(lambda: fh.read(65536), b""):
                h.update(chunk)
        expected = meta.get("sha256", "")
        if expected and h.hexdigest() != expected:
            print(f"  xx  Checksum tidak cocok untuk {fname}", file=sys.stderr)
            gagal += 1
    if gagal:
        sys.exit(1)
    print(f"  ok  Integritas ZIP & SHA-256 lolos ({len(files)} berkas terverifikasi).")
else:
    print("Format    : Kyora Backup v1 (lama — tetap didukung penuh oleh pulihkan.sh & pasang.sh)")
    if "MANIFEST.txt" in names:
        for ln in z.read("MANIFEST.txt").decode("utf-8", errors="replace").splitlines():
            print(f"  {ln}")
    print(f"Isi       : {', '.join(sorted(names))}")
    has_pg = ("postgres.dump" in names) or ("postgres-sql.sql.gz" in names)
    if not has_pg:
        print("  xx  ZIP tidak berisi backup Postgres!", file=sys.stderr)
        sys.exit(1)
    print("  ok  Integritas ZIP lolos (format v1).")
PY
}

if [ "$MODE" = "cek" ]; then
  verifikasi_zip "$CEK_TARGET"
  exit $?
fi

T="$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BACKUP_DIR"
chmod 700 "$BACKUP_DIR" 2>/dev/null || true

# Satu proses backup pada satu waktu agar cron & manual tidak bertabrakan.
if command -v flock >/dev/null 2>&1; then
  exec 9>/tmp/kyora-backup.lock
  flock -n 9 || { ingat "Proses backup lain sedang berjalan. Tunggu sampai selesai."; exit 1; }
fi

DOCKER_SUDO=""
if command -v docker >/dev/null 2>&1; then
  if docker info >/dev/null 2>&1; then DOCKER_SUDO=""
  elif command -v sudo >/dev/null 2>&1 && sudo docker info >/dev/null 2>&1; then DOCKER_SUDO="sudo"
  fi
fi
dk() { if [ -n "$DOCKER_SUDO" ]; then sudo docker "$@"; else docker "$@"; fi; }
dc() { dk compose "$@"; }

# ------------------------------------------------------------------- sqld ----
SQLD_STATUS="dilewati"
cadangkan_sqld() {
  local keluar="$BACKUP_DIR/sqld-$T.jsonl"
  local gambar="denoland/deno:2.1.4"
  if [ ! -f "$DIR/sqld-alat.ts" ]; then
    ingat "sqld-alat.ts tidak ditemukan; cadangan sqld dilewati."
    return 0
  fi
  dc up -d sqld >/dev/null 2>&1 || true
  local i=0
  while [ "$i" -lt 15 ]; do
    if dk run --rm --network kyora_default curlimages/curl:8.11.1 \
        -s -o /dev/null -m 3 http://sqld:8080/health >/dev/null 2>&1; then break; fi
    i=$((i+1)); sleep 1
  done
  local percobaan=1
  while [ "$percobaan" -le 2 ]; do
    if dk run --rm --network kyora_default --user "$(id -u):$(id -g)" \
        -e DENO_DIR=/tmp/deno -e DB_URL=http://sqld:8080 -e DB_TOKEN=lokal \
        -v "$DIR/sqld-alat.ts:/w/sqld-alat.ts:ro" -v "$BACKUP_DIR:/backup" \
        "$gambar" run --allow-net --allow-env --allow-read --allow-write \
        /w/sqld-alat.ts ekspor "/backup/sqld-$T.jsonl"; then
      if [ -s "$keluar" ]; then
        SQLD_STATUS="ok"
        return 0
      fi
    fi
    rm -f "$keluar"
    if [ "$percobaan" -eq 1 ] && [ -f "$DIR/sehat-sqld.sh" ]; then
      ingat "Ekspor sqld gagal pada percobaan 1 — menjalankan sehat-sqld.sh lalu mencoba ulang..."
      bash "$DIR/sehat-sqld.sh" >/dev/null 2>&1 || true
      sleep 2
    fi
    percobaan=$((percobaan + 1))
  done
  SQLD_STATUS="gagal"
  ingat "Ekspor sqld gagal setelah 2 percobaan; cadangan Postgres tetap dibuat."
  return 0
}

if [ "$MODE" = "sqld" ]; then
  command -v docker >/dev/null 2>&1 || { ingat "Docker belum terpasang."; exit 1; }
  cadangkan_sqld
  if [ "$SQLD_STATUS" = "ok" ]; then
    echo "[$T] cadangan sqld selesai → $BACKUP_DIR"; exit 0
  fi
  echo "[$T] cadangan sqld GAGAL (status: $SQLD_STATUS)" >&2; exit 1
fi

command -v docker >/dev/null 2>&1 || { ingat "Docker belum terpasang. Jalankan ./pasang.sh dulu."; exit 1; }
[ -f docker-compose.yml ] || { ingat "docker-compose.yml tidak ditemukan di $(pwd)"; exit 1; }

# Cek ruang disk bebas sebelum mulai agar tidak memenuhi disk VPS.
disk_mb=$(df -Pm "$BACKUP_DIR" 2>/dev/null | awk 'NR==2{print $4}' || echo 9999)
if [ "${disk_mb:-9999}" -lt 300 ]; then
  ingat "Ruang disk bebas di $BACKUP_DIR hanya ${disk_mb} MB (< 300 MB). Backup dibatalkan agar database aman."
  exit 1
elif [ "${disk_mb:-9999}" -lt 1024 ]; then
  ingat "Ruang disk bebas tinggal ${disk_mb} MB — pertimbangkan mode --ringkas."
fi

# Pastikan database hidup supaya pg_dump tidak mengejar container yang mati.
dc up -d db >/dev/null
i=0
until dc exec -T db pg_isready -h 127.0.0.1 -U postgres -d postgres >/dev/null 2>&1; do
  i=$((i+1)); [ "$i" -lt 30 ] || { ingat "Postgres tidak siap setelah 30 detik."; exit 1; }
  sleep 1
done

psql_q() { dc exec -T db psql -U postgres -d postgres -Atc "$1" 2>/dev/null | tr -d '\r' || true; }

# Deteksi dinamis semua skema aplikasi (selalu termasuk public + skema baru di masa depan).
# Skema sistem (pg_*, information_schema) dan kyora_infra (dibuat ulang saat pulih) dikecualikan.
SCHEMAS=()
while IFS= read -r s; do
  [ -n "$s" ] && SCHEMAS+=("$s")
done < <(psql_q "SELECT nspname FROM pg_namespace WHERE nspname NOT LIKE 'pg_%' AND nspname NOT IN ('information_schema', 'kyora_infra') ORDER BY (nspname <> 'public'), nspname")
if [ "${#SCHEMAS[@]}" -eq 0 ]; then
  SCHEMAS=("public")
fi
SCHEMA_FLAGS=()
for s in "${SCHEMAS[@]}"; do
  SCHEMA_FLAGS+=("--schema=$s")
done
SCHEMAS_CSV="$(IFS=,; echo "${SCHEMAS[*]}")"

# 1) Format custom — cepat dipulihkan lewat vps/pulihkan.sh.
dc exec -T db pg_dump -U postgres -d postgres "${SCHEMA_FLAGS[@]}" --no-owner --no-privileges -Fc \
  > "$BACKUP_DIR/postgres-$T.dump.part"
[ -s "$BACKUP_DIR/postgres-$T.dump.part" ] || { ingat "Dump Postgres kosong; dibatalkan."; rm -f "$BACKUP_DIR/postgres-$T.dump.part"; exit 1; }
mv "$BACKUP_DIR/postgres-$T.dump.part" "$BACKUP_DIR/postgres-$T.dump"

# 2) Semua database + peran/role (SQL teks, dikompres) — hanya bila bukan mode --ringkas.
if [ "$RINGKAS" = "0" ]; then
  dc exec -T db pg_dumpall -U postgres | gzip > "$BACKUP_DIR/postgres-penuh-$T.sql.gz.part"
  mv "$BACKUP_DIR/postgres-penuh-$T.sql.gz.part" "$BACKUP_DIR/postgres-penuh-$T.sql.gz"
fi

# 3) SQL teks penuh siap-jalan: skema + data (pg_dump non-Fc, fallback lintas versi Postgres).
dc exec -T db pg_dump -U postgres -d postgres "${SCHEMA_FLAGS[@]}" --no-owner --no-privileges \
  | gzip > "$BACKUP_DIR/postgres-sql-$T.sql.gz.part"
mv "$BACKUP_DIR/postgres-sql-$T.sql.gz.part" "$BACKUP_DIR/postgres-sql-$T.sql.gz"

# 4) Data saja, tanpa skema — hanya bila bukan mode --ringkas.
if [ "$RINGKAS" = "0" ]; then
  dc exec -T db pg_dump -U postgres -d postgres "${SCHEMA_FLAGS[@]}" --data-only \
    --no-owner --no-privileges --disable-triggers \
    | gzip > "$BACKUP_DIR/postgres-data-$T.sql.gz.part"
  mv "$BACKUP_DIR/postgres-data-$T.sql.gz.part" "$BACKUP_DIR/postgres-data-$T.sql.gz"
fi

# 5) Daftar migrasi & skema terpasang (supaya pulihkan.sh tahu persis migrasi mana yang sudah jalan).
MIGRASI_FILE="$BACKUP_DIR/migrasi-$T.txt"
SKEMA_FILE="$BACKUP_DIR/skema-$T.txt"
if [ "$(psql_q "SELECT to_regclass('kyora_infra.migrasi') IS NOT NULL")" = "t" ]; then
  psql_q "SELECT nama FROM kyora_infra.migrasi ORDER BY nama" > "$MIGRASI_FILE"
fi
if [ "$(psql_q "SELECT to_regclass('public.skema_terpasang') IS NOT NULL")" = "t" ]; then
  psql_q "SELECT nama || '|' || checksum FROM public.skema_terpasang ORDER BY nama" > "$SKEMA_FILE"
fi
[ -s "$MIGRASI_FILE" ] || rm -f "$MIGRASI_FILE"
[ -s "$SKEMA_FILE" ]   || rm -f "$SKEMA_FILE"

# 6) sqld (chat, komentar, transaksi Premium, gift).
cadangkan_sqld

# 7) Salinan .env (berisi rahasia, hanya bisa dibaca pemilik).
[ -f .env ] && { cp .env "$BACKUP_DIR/env-$T.bak"; chmod 600 "$BACKUP_DIR/env-$T.bak"; }

# 8) Kumpulkan metadata pintar untuk manifest.json.
PG_VER="$(psql_q "SHOW server_version")"
GIT_COMMIT="$(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null || true)"
GIT_BRANCH="$(git -C "$ROOT" rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
GIT_REMOTE="$(basename "$(git -C "$ROOT" remote get-url origin 2>/dev/null || echo -)" .git)"
GIT_DIRTY=0; [ -n "$(git -C "$ROOT" status --porcelain --untracked-files=no 2>/dev/null)" ] && GIT_DIRTY=1
STAT_USERS="$(psql_q "SELECT CASE WHEN to_regclass('public.users') IS NOT NULL THEN (SELECT count(*)::text FROM public.users) ELSE '' END")"
STAT_MEDIA="$(psql_q "SELECT CASE WHEN to_regclass('public.media') IS NOT NULL THEN (SELECT count(*)::text FROM public.media) ELSE '' END")"
STAT_MEDIA_SIZE="$(psql_q "SELECT CASE WHEN to_regclass('public.media') IS NOT NULL THEN pg_size_pretty(pg_total_relation_size('public.media')) ELSE '' END")"
STAT_CLANS="$(psql_q "SELECT CASE WHEN to_regclass('public.clans') IS NOT NULL THEN (SELECT count(*)::text FROM public.clans) ELSE '' END")"

# 9) Satu berkas ZIP pintar berisi semua yang dibutuhkan untuk pindah server:
#    Postgres (semua skema + media), SQL fallback, sqld, .env, daftar migrasi,
#    MANIFEST.txt (kompatibel v1), dan manifest.json (v2 + SHA-256).
ZIP_OK=0
buat_zip() {
  local zip="$BACKUP_DIR/kyora-backup-$T.zip"
  command -v python3 >/dev/null 2>&1 || { ingat "python3 tidak ada; ZIP gabungan dilewati (apt install -y python3)."; return 0; }
  BD="$BACKUP_DIR" TT="$T" \
  PG_VER="$PG_VER" SCHEMAS_CSV="$SCHEMAS_CSV" \
  GIT_COMMIT="$GIT_COMMIT" GIT_BRANCH="$GIT_BRANCH" \
  STAT_USERS="$STAT_USERS" STAT_MEDIA="$STAT_MEDIA" \
  STAT_MEDIA_SIZE="$STAT_MEDIA_SIZE" STAT_CLANS="$STAT_CLANS" \
  SQLD_STATUS="$SQLD_STATUS" GIT_REMOTE="${GIT_REMOTE:-}" GIT_DIRTY="${GIT_DIRTY:-0}" \
  python3 -I - <<'PY' || { ingat "Gagal membuat ZIP gabungan."; rm -f "$zip.part"; return 0; }
import datetime, hashlib, json, os, socket, zipfile

bd = os.environ["BD"]
t = os.environ["TT"]
kandidat = [
    ("postgres.dump",        f"postgres-{t}.dump"),
    ("postgres-sql.sql.gz",  f"postgres-sql-{t}.sql.gz"),
    ("sqld.jsonl",           f"sqld-{t}.jsonl"),
    ("env.bak",              f"env-{t}.bak"),
    ("migrasi.txt",          f"migrasi-{t}.txt"),
    ("skema.txt",            f"skema-{t}.txt"),
]
ada = [(n, f) for n, f in kandidat if os.path.isfile(os.path.join(bd, f)) and os.path.getsize(os.path.join(bd, f)) > 0]

def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()

files_meta = {}
for nama, f in ada:
    fp = os.path.join(bd, f)
    files_meta[nama] = {
        "size": os.path.getsize(fp),
        "sha256": sha256_file(fp),
    }

# Hitung baris sqld bila ada
sqld_rows = None
sqld_path = os.path.join(bd, f"sqld-{t}.jsonl")
if os.path.isfile(sqld_path):
    rows = 0
    with open(sqld_path, "r", encoding="utf-8", errors="replace") as fh:
        for line in fh:
            if '"t":"baris"' in line or '"t": "baris"' in line:
                rows += 1
    sqld_rows = rows

# Ambil nama kunci .env (TIDAK PERNAH nilainya) untuk inspeksi cepat
env_keys = []
env_path = os.path.join(bd, f"env-{t}.bak")
if os.path.isfile(env_path):
    with open(env_path, "r", encoding="utf-8", errors="replace") as fh:
        for line in fh:
            s = line.strip()
            if s and not s.startswith("#") and "=" in s:
                k, v = s.split("=", 1)
                if k and v.strip():
                    env_keys.append(k.strip())

# Migrasi
migrasi_list = []
mig_path = os.path.join(bd, f"migrasi-{t}.txt")
if os.path.isfile(mig_path):
    with open(mig_path, "r", encoding="utf-8", errors="replace") as fh:
        migrasi_list = [ln.strip() for ln in fh if ln.strip()]

def to_int(val):
    try:
        return int(val)
    except Exception:
        return None

stats = {}
if to_int(os.environ.get("STAT_USERS")) is not None:
    stats["users"] = to_int(os.environ["STAT_USERS"])
if to_int(os.environ.get("STAT_MEDIA")) is not None:
    stats["media"] = to_int(os.environ["STAT_MEDIA"])
    if os.environ.get("STAT_MEDIA_SIZE"):
        stats["media_size"] = os.environ["STAT_MEDIA_SIZE"]
if to_int(os.environ.get("STAT_CLANS")) is not None:
    stats["clans"] = to_int(os.environ["STAT_CLANS"])
if sqld_rows is not None:
    stats["sqld_rows"] = sqld_rows

manifest = {
    "format": 2,
    "waktu": t,
    "timestamp_iso": datetime.datetime.now(datetime.timezone.utc).isoformat(),
    "hostname": socket.gethostname(),
    "git_commit": os.environ.get("GIT_COMMIT", ""),
    "git_branch": os.environ.get("GIT_BRANCH", ""),
    "git_remote": os.environ.get("GIT_REMOTE", ""),
    "git_dirty": os.environ.get("GIT_DIRTY", "0") == "1",
    "postgres_version": os.environ.get("PG_VER", ""),
    "schemas": [s for s in os.environ.get("SCHEMAS_CSV", "public").split(",") if s],
    "migrations_count": len(migrasi_list),
    "latest_migration": migrasi_list[-1] if migrasi_list else "",
    "sqld_status": os.environ.get("SQLD_STATUS", ""),
    "stats": stats,
    "env_keys": env_keys,
    "files": files_meta,
}

out = os.path.join(bd, f"kyora-backup-{t}.zip.part")
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for nama, f in ada:
        z.write(os.path.join(bd, f), nama)
    z.writestr("MANIFEST.txt",
        "kyora-backup 2\nwaktu=%s\nversi=%s\nskema=%s\nberkas=%s\n" % (
            t,
            manifest["git_commit"] or "-",
            ",".join(manifest["schemas"]),
            ",".join(n for n, _ in ada),
        ))
    z.writestr("manifest.json", json.dumps(manifest, indent=2, ensure_ascii=False) + "\n")
os.chmod(out, 0o600)
os.replace(out, out[:-5])
PY
  if [ -s "$zip" ] && verifikasi_zip "$zip" >/dev/null 2>&1; then
    ZIP_OK=1
    ln -sfn "$(basename "$zip")" "$BACKUP_DIR/kyora-backup-terbaru.zip"
    ok "ZIP gabungan terverifikasi: $zip"
  else
    ingat "Verifikasi ZIP gagal! Berkas lepas tetap disimpan di $BACKUP_DIR."
  fi
}
buat_zip

# Bersihkan berkas perantara kecil (migrasi/skema selalu sudah masuk ZIP).
rm -f "$BACKUP_DIR/migrasi-$T.txt" "$BACKUP_DIR/skema-$T.txt"

# Mode --ringkas: setelah ZIP terverifikasi, hapus berkas lepas untuk menghemat disk.
if [ "$RINGKAS" = "1" ] && [ "$ZIP_OK" = "1" ]; then
  rm -f "$BACKUP_DIR/postgres-$T.dump" "$BACKUP_DIR/postgres-sql-$T.sql.gz" \
        "$BACKUP_DIR/sqld-$T.jsonl" "$BACKUP_DIR/env-$T.bak"
  ok "Mode ringkas: hanya ZIP terverifikasi yang disimpan."
fi

# Retensi cerdas 14 hari — SELALU pertahankan minimal 3 ZIP terbaru agar backup tidak pernah kosong.
retensi_cerdas() {
  local -a zips=() lindungi=()
  mapfile -t zips < <(ls -1t "$BACKUP_DIR"/kyora-backup-*.zip 2>/dev/null | grep -v 'kyora-backup-terbaru\.zip$' || true)
  local idx=0
  for z in "${zips[@]}"; do
    [ "$idx" -lt 3 ] && lindungi+=("$z")
    idx=$((idx + 1))
  done
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    local aman=0
    for p in "${lindungi[@]}"; do
      [ "$f" = "$p" ] && { aman=1; break; }
    done
    [ "$aman" = "1" ] || rm -f "$f"
  done < <(find "$BACKUP_DIR" -maxdepth 1 -type f \( -name 'postgres-*.dump' -o -name 'postgres-*.sql.gz' -o -name 'sebelum-migrasi-*.dump' \
    -o -name 'sqld-*.jsonl' -o -name 'env-*.bak' -o -name 'kyora-backup-*.zip' \) -mtime +14 2>/dev/null)
}
retensi_cerdas

if [ "$ZIP_OK" != "1" ] || [ "$SQLD_STATUS" = "gagal" ]; then
  echo "[$T] cadangan TIDAK UTUH (ZIP_OK=$ZIP_OK sqld=$SQLD_STATUS) → $BACKUP_DIR" >&2
  [ -n "$STAT_USERS" ] && echo "  Ringkasan : users=$STAT_USERS  media=${STAT_MEDIA:-0} (${STAT_MEDIA_SIZE:-0})  clans=${STAT_CLANS:-0}  skema=$SCHEMAS_CSV  sqld=$SQLD_STATUS"
  exit 1
fi
echo "[$T] cadangan pintar selesai → $BACKUP_DIR"
[ -n "$STAT_USERS" ] && echo "  Ringkasan : users=$STAT_USERS  media=${STAT_MEDIA:-0} (${STAT_MEDIA_SIZE:-0})  clans=${STAT_CLANS:-0}  skema=$SCHEMAS_CSV  sqld=$SQLD_STATUS"
ls -1t "$BACKUP_DIR"/kyora-backup-"$T".zip "$BACKUP_DIR"/postgres-*"$T"* "$BACKUP_DIR"/sqld-*"$T"* 2>/dev/null | sed 's/^/  /' || true
