#!/usr/bin/env bash
# =============================================================================
#  Pulihkan Kyora dari berkas cadangan (backup lama maupun backup pintar baru).
#
#      ./pulihkan.sh ~/backup/kyora-backup-YYYYMMDD-HHMMSS.zip   (pindah server penuh)
#      ./pulihkan.sh ~/backup/postgres-YYYYMMDD-HHMM.dump        (Postgres saja)
#      ./pulihkan.sh ~/backup/postgres-sql-YYYYMMDD-HHMM.sql.gz  (SQL teks skema+data)
#      ./pulihkan.sh ~/backup/sqld-YYYYMMDD-HHMM.jsonl           (sqld saja)
#
#  Pilihan:
#      --yes / -y                 tanpa konfirmasi interaktif (sama dengan YA=1)
#      --env-mode <mode>          cara tangani .env dari ZIP:
#                                   auto   (bawaan: tanya interaktif, atau gabung bila --yes)
#                                   gabung (impor rahasia & JWT lama, jaga IP/password DB baru)
#                                   simpan (simpan ke .env.dari-backup saja, .env tidak diubah)
#                                   timpa  (timpa .env seluruhnya dengan env.bak)
#      --tanpa-cadangan           jangan buat cadangan pengaman sebelum menukar database
#      --help / -h                tampilkan bantuan ini
#
#  Keamanan:
#      Dump dipulihkan ke database SALINAN dulu (`kyora_coba_<waktu>`), lalu migrasi
#      terbaru dijalankan otomatis (jadi backup lama langsung naik ke skema terbaru).
#      Database aktif baru ditukar bila semuanya berhasil, dan database lama TIDAK
#      dihapus (hanya diganti nama menjadi `kyora_lama_<waktu>`).
# =============================================================================
set -euo pipefail
CWD_AWAL="$(pwd)"
cd "$(dirname -- "${BASH_SOURCE[0]}")"
DIR="$(pwd)"
ROOT="$(cd .. && pwd)"

ENV_MODE="auto"
SQLD_MODE="timpa"
BUAT_CADANGAN=1
F=""

while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help)
      sed -n '2,/^# =====/p' "$DIR/$(basename "${BASH_SOURCE[0]}")" | sed '$d' | sed 's/^# \{0,1\}//'
      exit 0 ;;
    -y|--yes) YA=1 ;;
    --tanpa-cadangan|--no-backup) BUAT_CADANGAN=0 ;;
    --env-mode)
      ENV_MODE="${2:-auto}"; shift ;;
    --env-mode=*)
      ENV_MODE="${1#*=}" ;;
    --sqld-mode)
      SQLD_MODE="${2:-timpa}"; shift ;;
    --sqld-mode=*)
      SQLD_MODE="${1#*=}" ;;
    -*)
      echo "Pilihan tidak dikenal: $1 (coba --help)" >&2; exit 1 ;;
    *)
      if [ -z "$F" ]; then F="$1"; else echo "Argumen berlebih: $1" >&2; exit 1; fi ;;
  esac
  shift
done

[ -n "$F" ] || { echo "Pakai: ./pulihkan.sh [opsi] <berkas.zip|.dump|.sql.gz|.sql|.jsonl>" >&2; exit 1; }
F="${F/#\~/$HOME}"
case "$F" in /*) ;; *) [ -s "$CWD_AWAL/$F" ] && F="$CWD_AWAL/$F" ;; esac
[ -s "$F" ] || { echo "Berkas tidak ditemukan atau kosong: $F" >&2; exit 1; }

case "$ENV_MODE" in
  auto|gabung|simpan|timpa) ;;
  *) echo "Nilai --env-mode tidak valid: $ENV_MODE (pakai: auto, gabung, simpan, timpa)" >&2; exit 1 ;;
esac
case "$SQLD_MODE" in
  timpa|gabung) ;;
  *) echo "Nilai --sqld-mode tidak valid: $SQLD_MODE (pakai: timpa, gabung)" >&2; exit 1 ;;
esac

case "$F" in
  *.dump|*.sql|*.sql.gz|*.zip|*.jsonl) ;;
  *) echo "Jenis berkas tidak dikenal. Pakai .zip, .dump, .sql, .sql.gz, atau .jsonl dari vps/backup.sh." >&2; exit 1 ;;
esac

# Jika server belum terpasang (Docker atau .env belum ada), langsung pasang + pulihkan otomatis!
if [ "${DARI_PASANG:-0}" != "1" ] && { ! command -v docker >/dev/null 2>&1 || [ ! -f "$DIR/.env" ]; }; then
  if [ -f "$DIR/pasang.sh" ] && [[ "$F" != *.jsonl ]]; then
    echo "Server Kyora belum terpasang di VPS ini — langsung menjalankan pemasangan sambil memulihkan $(basename "$F")…"
    if [ "${YA:-0}" = "1" ]; then
      exec bash "$DIR/pasang.sh" --yes --backup "$F"
    else
      exec bash "$DIR/pasang.sh" --backup "$F"
    fi
  fi
fi

# Deteksi Docker dengan/tanpa sudo (konsisten dengan backup.sh, migrasi.sh, panel.sh).
DOCKER_SUDO=""
command -v docker >/dev/null 2>&1 || { echo "Docker belum terpasang. Jalankan ./pasang.sh dulu." >&2; exit 1; }
if docker info >/dev/null 2>&1; then DOCKER_SUDO=""
elif command -v sudo >/dev/null 2>&1 && sudo docker info >/dev/null 2>&1; then
  DOCKER_SUDO="sudo"
  docker() { sudo docker "$@"; }; export -f docker
else
  echo "Docker tidak bisa dijalankan. Cek: sudo systemctl status docker" >&2; exit 1
fi
dk() { if [ -n "$DOCKER_SUDO" ]; then sudo docker "$@"; else docker "$@"; fi; }
dc() { dk compose "$@"; }

# ------------------------------------------------------- gabung .env pintar --
gabung_env_pintar() {
  local sumber="$1" target="$DIR/.env"
  [ -s "$sumber" ] || return 0
  command -v python3 >/dev/null 2>&1 || {
    cp "$sumber" "$DIR/.env.dari-backup" && chmod 600 "$DIR/.env.dari-backup"
    echo "  !! python3 tidak ada; .env lama disimpan sebagai vps/.env.dari-backup."
    return 0
  }
  cp "$sumber" "$DIR/.env.dari-backup" && chmod 600 "$DIR/.env.dari-backup"
  [ -f "$target" ] && cp "$target" "$DIR/.env.sebelum-pulih-$(date +%Y%m%d%H%M%S)" && chmod 600 "$DIR"/.env.sebelum-pulih-*

  local token_app=""
  token_app=$(grep -o 'CLOUD_API_TOKEN: String = "[^"]*"' "$ROOT/app/src/main/kotlin/com/kyora/app/data/Social.kt" 2>/dev/null | cut -d'"' -f2 || true)

  SUMBER="$sumber" TARGET="$target" TOKEN_APP="$token_app" python3 -I - <<'PY'
import os, re

src_path = os.environ["SUMBER"]
dst_path = os.environ["TARGET"]
token_app = os.environ.get("TOKEN_APP", "").strip()

# Kunci yang terikat ke VPS / instance Postgres BARU — TIDAK ditimpa dari server lama.
HOST_KEYS = {
    "PUBLIC_URL",
    "DOMAIN",
    "POSTGRES_PASSWORD",
    "AUTHENTICATOR_PASSWORD",
    "KYORA_API_TOKEN",
}

def parse_env(path):
    data = {}
    if not os.path.isfile(path):
        return data
    with open(path, "r", encoding="utf-8", errors="replace") as fh:
        for line in fh:
            s = line.strip()
            if not s or s.startswith("#") or "=" not in s:
                continue
            k, v = s.split("=", 1)
            k = k.strip()
            if re.match(r"^[A-Z_][A-Z0-9_]*$", k):
                data[k] = v
    return data

src = parse_env(src_path)
dst = parse_env(dst_path)

# Baca baris asli target agar komentar & urutan terjaga
lines = []
if os.path.isfile(dst_path):
    with open(dst_path, "r", encoding="utf-8", errors="replace") as fh:
        lines = fh.read().splitlines()

merged_keys = []
updates = {}
for k, v in src.items():
    if k in HOST_KEYS:
        continue
    if v.strip() == "":
        continue
    updates[k] = v
    merged_keys.append(k)

# Token: Social.kt (repo Kotlin) bila ada; selain itu token dari backup menang
# (APK yang beredar dibangun dengan token itu), termasuk bila .env baru beda.
if token_app:
    updates["KYORA_API_TOKEN"] = token_app
elif src.get("KYORA_API_TOKEN"):
    if dst.get("KYORA_API_TOKEN") and dst["KYORA_API_TOKEN"] != src["KYORA_API_TOKEN"]:
        print("  !! KYORA_API_TOKEN .env berbeda dari backup — memakai token backup agar APK lama tetap cocok.")
    updates["KYORA_API_TOKEN"] = src["KYORA_API_TOKEN"]
# Domain HTTPS lama dipertahankan (pindah repo/server alamat sama).
if src.get("PUBLIC_URL", "").startswith("https://") and src.get("DOMAIN") not in ("", ":80"):
    if dst.get("PUBLIC_URL") != src["PUBLIC_URL"]:
        print(f"  ok Alamat lama dipertahankan dari backup: {src['PUBLIC_URL']}")
    updates["PUBLIC_URL"] = src["PUBLIC_URL"]
    updates["DOMAIN"] = src["DOMAIN"]

written = set()
out = []
for ln in lines:
    m = re.match(r"^(?:#\s*)?([A-Z_][A-Z0-9_]*)=", ln)
    if m:
        k = m.group(1)
        if k in updates and k not in written:
            out.append(f"{k}={updates[k]}")
            written.add(k)
            continue
        elif k in updates and k in written:
            continue
    out.append(ln)

for k, v in updates.items():
    if k not in written:
        out.append(f"{k}={v}")

tmp = dst_path + ".merge.tmp"
with open(tmp, "w", encoding="utf-8") as fh:
    fh.write("\n".join(out) + "\n")
os.chmod(tmp, 0o600)
os.replace(tmp, dst_path)
print(f"  ok  .env digabung pintar: {len(merged_keys)} variabel dari backup diterapkan (IP/domain & password DB server baru tetap terjaga).")
PY
}

# ------------------------------------------------------- pulihkan sqld saja --
pulihkan_sqld_berkas() {
  local sqld_f="$1"
  [ -s "$sqld_f" ] || return 0
  local flag_timpa=""
  if [ "$SQLD_MODE" = "timpa" ]; then
    flag_timpa="--timpa"
    echo "Memulihkan sqld (mode timpa bersih — isi sqld disamakan persis dengan backup)…"
  else
    echo "Memulihkan sqld (mode gabung — baris lama yang sudah ada dipertahankan)…"
  fi
  dc up -d sqld >/dev/null
  local i=0
  while [ "$i" -lt 20 ]; do
    if dk run --rm --network kyora_default curlimages/curl:8.11.1 -s -o /dev/null -m 3 http://sqld:8080/health >/dev/null 2>&1; then
      break
    fi
    i=$((i+1)); sleep 1
  done
  local percobaan=1
  while [ "$percobaan" -le 2 ]; do
    if dk run --rm --network kyora_default --user "$(id -u):$(id -g)" \
        -e DENO_DIR=/tmp/deno -e DB_URL=http://sqld:8080 -e DB_TOKEN=lokal \
        -v "$DIR/sqld-alat.ts:/w/sqld-alat.ts:ro" -v "$(dirname "$sqld_f"):/backup:ro" \
        denoland/deno:2.1.4 run --allow-net --allow-env --allow-read --allow-write \
        /w/sqld-alat.ts impor "/backup/$(basename "$sqld_f")" ${flag_timpa:+$flag_timpa}; then
      return 0
    fi
    if [ "$percobaan" -eq 1 ] && [ -f "$DIR/sehat-sqld.sh" ]; then
      echo "  !! Impor sqld gagal pada percobaan 1 — menjalankan sehat-sqld.sh lalu mencoba ulang..."
      bash "$DIR/sehat-sqld.sh" >/dev/null 2>&1 || true
      sleep 2
    fi
    percobaan=$((percobaan + 1))
  done
  echo "PERINGATAN: impor sqld gagal; Postgres sudah pulih. Ulangi lewat vps/BACKUP-README.md." >&2
  return 1
}

# Mode sqld-only (.jsonl)
if [[ "$F" == *.jsonl ]]; then
  if [ "${YA:-0}" != 1 ] && [ -t 0 ]; then
    read -r -p "Pulihkan sqld dari $(basename "$F")? (y/N): " jawab || true
    case "$jawab" in y|Y|ya|YA) ;; *) echo "Dibatalkan."; exit 3 ;; esac
  fi
  dc stop kyora 2>/dev/null || true
  if pulihkan_sqld_berkas "$F"; then
    dc start kyora 2>/dev/null || true
    echo "Selesai memulihkan sqld."
    exit 0
  fi
  dc start kyora 2>/dev/null || true
  echo "GAGAL memulihkan sqld (backend dinyalakan lagi dengan data sqld lama)." >&2
  exit 1
fi

# ------------------------------------------------------- buka ZIP (v1 & v2) --
SQLD_FILE=""; MIGRASI_FILE=""; ENV_BAK_FILE=""; PG_SQL_FALLBACK=""; TMPZ=""
bersihkan_tmp() { [ -n "$TMPZ" ] && rm -rf "$TMPZ" || true; }
trap bersihkan_tmp EXIT

if [[ "$F" == *.zip ]]; then
  command -v python3 >/dev/null 2>&1 || { echo "python3 diperlukan: apt install -y python3" >&2; exit 1; }
  TMPZ="$(mktemp -d)"
  ZF="$F" TD="$TMPZ" python3 -I - <<'PY'
import hashlib, json, os, sys, zipfile

zf = os.environ["ZF"]
td = os.environ["TD"]
try:
    z = zipfile.ZipFile(zf, "r")
except Exception as e:
    sys.exit(f"ZIP tidak valid: {e}")

bad = z.testzip()
if bad is not None:
    sys.exit(f"ZIP rusak pada berkas: {bad}")

ok = {
    "postgres.dump",
    "postgres-sql.sql.gz",
    "sqld.jsonl",
    "env.bak",
    "MANIFEST.txt",
    "manifest.json",
    "migrasi.txt",
    "skema.txt",
}
for n in z.namelist():
    # Tolak path traversal / subfolder aneh
    if "/" in n or "\\" in n or n.startswith(".") or n not in ok:
        sys.exit("Isi ZIP tidak dikenal atau tidak aman: " + n)
    z.extract(n, td)

# Verifikasi SHA-256 dan tampilkan ringkasan bila format v2 (manifest.json)
mp = os.path.join(td, "manifest.json")
if os.path.isfile(mp):
    m = json.load(open(mp, encoding="utf-8"))
    print(f"Format backup : Smart Backup v{m.get('format', 2)} (waktu: {m.get('waktu', '-')})")
    if m.get("git_commit"):
        print(f"Versi asal    : {m.get('git_commit')} ({m.get('git_branch', '-')}) | Postgres {m.get('postgres_version', '-')}")
    if m.get("latest_migration"):
        print(f"Migrasi asal  : {m.get('migrations_count', 0)} terpasang (terbaru: {m['latest_migration']})")
    st = m.get("stats") or {}
    if st:
        parts = [f"{k}={v}" for k, v in st.items()]
        print("Ringkasan     : " + ", ".join(parts))
    for fname, meta in (m.get("files") or {}).items():
        fp = os.path.join(td, fname)
        if not os.path.isfile(fp):
            sys.exit(f"Berkas hilang dari ZIP: {fname}")
        exp = meta.get("sha256", "")
        if exp:
            h = hashlib.sha256()
            with open(fp, "rb") as fh:
                for chunk in iter(lambda: fh.read(65536), b""):
                    h.update(chunk)
            if h.hexdigest() != exp:
                sys.exit(f"Checksum SHA-256 tidak cocok untuk {fname} — backup mungkin korup!")
    print("Verifikasi    : SHA-256 semua berkas lolos ✓")
else:
    print("Format backup : Backup v1 (lama — kompatibel penuh)")
PY
  if   [ -s "$TMPZ/postgres.dump" ];       then
    F="$TMPZ/postgres.dump"
    [ -s "$TMPZ/postgres-sql.sql.gz" ] && PG_SQL_FALLBACK="$TMPZ/postgres-sql.sql.gz"
  elif [ -s "$TMPZ/postgres-sql.sql.gz" ]; then F="$TMPZ/postgres-sql.sql.gz"
  else echo "ZIP ini tidak berisi backup Postgres." >&2; exit 1; fi
  [ -s "$TMPZ/sqld.jsonl" ]  && SQLD_FILE="$TMPZ/sqld.jsonl"
  [ -s "$TMPZ/migrasi.txt" ] && MIGRASI_FILE="$TMPZ/migrasi.txt"
  [ -s "$TMPZ/env.bak" ]     && ENV_BAK_FILE="$TMPZ/env.bak"
  echo "ZIP dibuka    : Postgres ✓  sqld $([ -n "$SQLD_FILE" ] && echo ✓ || echo '(tidak ada)')  .env $([ -n "$ENV_BAK_FILE" ] && echo ✓ || echo '(tidak ada)')"
fi

# Pastikan container Postgres hidup dan siap.
dc up -d db >/dev/null
i=0
until dc exec -T db pg_isready -h 127.0.0.1 -U postgres -d postgres >/dev/null 2>&1; do
  i=$((i+1)); [ "$i" -lt 30 ] || { echo "Postgres tidak siap setelah 30 detik." >&2; exit 1; }
  sleep 1
done

T=$(date +%Y%m%d%H%M%S)
BARU="kyora_coba_$T"; LAMA="kyora_lama_$T"
psqlc() { dc exec -T db psql -U postgres -X -q -v ON_ERROR_STOP=1 "$@"; }

psqlc -d template1 -c "CREATE DATABASE $BARU"
echo "Database uji  : $BARU (database aktif belum disentuh)"
batal() {
  echo "GAGAL. Database aktif tidak berubah." >&2
  psqlc -d template1 -c "DROP DATABASE IF EXISTS $BARU" || true
  bersihkan_tmp
}
trap batal ERR

siapkan_db_uji() {
  psqlc -d "$BARU" <<'SQL'
GRANT USAGE ON SCHEMA public TO anon, authenticated, service_role;
GRANT ALL ON SCHEMA public TO service_role;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON TABLES TO service_role;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON SEQUENCES TO service_role;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON FUNCTIONS TO service_role;
CREATE SCHEMA IF NOT EXISTS kyora_infra;
CREATE TABLE IF NOT EXISTS kyora_infra.migrasi (nama text PRIMARY KEY, waktu timestamptz NOT NULL DEFAULT now());
CREATE OR REPLACE FUNCTION kyora_infra.pgrst_watch() RETURNS event_trigger
LANGUAGE plpgsql AS $$ BEGIN NOTIFY pgrst, 'reload schema'; END; $$;
CREATE EVENT TRIGGER pgrst_watch ON ddl_command_end EXECUTE PROCEDURE kyora_infra.pgrst_watch();
SQL
}
siapkan_db_uji

case "$F" in
  *.dump)
    # Buang entri "SCHEMA public" (sudah ada) supaya pemulihan bisa satu transaksi penuh.
    dc cp "$F" db:/tmp/pulih.dump
    dc exec -T db sh -c "pg_restore -l /tmp/pulih.dump | grep -vE ' (SCHEMA - public|COMMENT - SCHEMA public) ' > /tmp/pulih.list"
    if ! dc exec -T db pg_restore -U postgres -d "$BARU" --no-owner --no-privileges \
        --single-transaction --exit-on-error -L /tmp/pulih.list /tmp/pulih.dump; then
      dc exec -T db rm -f /tmp/pulih.dump /tmp/pulih.list || true
      if [ -n "$PG_SQL_FALLBACK" ] && [ -s "$PG_SQL_FALLBACK" ]; then
        echo "  !! pg_restore gagal (kemungkinan beda versi Postgres) — otomatis beralih ke fallback postgres-sql.sql.gz…"
        psqlc -d template1 -c "DROP DATABASE IF EXISTS $BARU"
        psqlc -d template1 -c "CREATE DATABASE $BARU"
        siapkan_db_uji
        gunzip -c "$PG_SQL_FALLBACK" | sed '/^CREATE SCHEMA public;$/d' | psqlc -d "$BARU" -f -
      else
        exit 1
      fi
    else
      dc exec -T db rm -f /tmp/pulih.dump /tmp/pulih.list
    fi
    ;;
  *.sql.gz)
    echo "Memulihkan SQL teks (skema + data) ke $BARU"
    gunzip -c "$F" | sed '/^CREATE SCHEMA public;$/d' | psqlc -d "$BARU" -f -
    ;;
  *.sql)
    echo "Memulihkan SQL teks (skema + data) ke $BARU"
    sed '/^CREATE SCHEMA public;$/d' "$F" | psqlc -d "$BARU" -f -
    ;;
esac

# Pulihkan catatan migrasi asal (bila backup pintar v2) sebelum menjalankan migrasi.sh,
# sehingga migrasi.sh HANYA menjalankan migrasi baru yang terbit setelah backup dibuat.
if [ -n "$MIGRASI_FILE" ] && [ -s "$MIGRASI_FILE" ]; then
  while IFS= read -r mnama; do
    [ -n "$mnama" ] || continue
    psqlc -d "$BARU" -v n="$mnama" -c "INSERT INTO kyora_infra.migrasi(nama) VALUES (:'n') ON CONFLICT DO NOTHING"
  done < "$MIGRASI_FILE"
  echo "Catatan migrasi asal dipulihkan — hanya migrasi terbaru yang akan diterapkan."
fi

# Beri hak akses ke service_role untuk semua skema aplikasi yang ikut dipulihkan.
psqlc -d "$BARU" <<'SQL'
DO $$
DECLARE s text;
BEGIN
  FOR s IN
    SELECT nspname FROM pg_namespace
    WHERE nspname NOT LIKE 'pg_%' AND nspname NOT IN ('information_schema', 'kyora_infra')
  LOOP
    EXECUTE format('GRANT USAGE ON SCHEMA %I TO anon, authenticated, service_role', s);
    EXECUTE format('GRANT ALL ON SCHEMA %I TO service_role', s);
    EXECUTE format('GRANT ALL ON ALL TABLES IN SCHEMA %I TO service_role', s);
    EXECUTE format('GRANT ALL ON ALL SEQUENCES IN SCHEMA %I TO service_role', s);
    EXECUTE format('GRANT ALL ON ALL FUNCTIONS IN SCHEMA %I TO service_role', s);
  END LOOP;
END $$;
SQL

echo "Menyesuaikan skema ke versi terbaru (migrasi.sh)…"
bash "$DIR/migrasi.sh" "$BARU"

echo "Isi database hasil pemulihan:"
psqlc -d "$BARU" -c "ANALYZE" -c \
  "SELECT relname AS tabel, n_live_tup AS perkiraan_baris FROM pg_stat_user_tables WHERE schemaname='public' ORDER BY 2 DESC LIMIT 12"

if [ "${YA:-0}" != 1 ]; then
  jawab=""
  [ -t 0 ] && read -r -p "Jadikan hasil ini database aktif? (y/N): " jawab || true
  case "$jawab" in
    y|Y|ya|YA) ;;
    *) echo "Database aktif tidak diganti. Hasil uji tetap ada di $BARU."; exit 3 ;;
  esac
fi

# Buat cadangan pengaman otomatis jika database aktif saat ini sudah berisi pengguna.
if [ "$BUAT_CADANGAN" = "1" ]; then
  ada_aktif="$(dc exec -T db psql -U postgres -d postgres -Atc "SELECT CASE WHEN to_regclass('public.users') IS NOT NULL THEN (SELECT count(*) FROM public.users) ELSE 0 END" 2>/dev/null || echo 0)"
  if [ "${ada_aktif:-0}" -gt 0 ] && [ -f "$DIR/backup.sh" ]; then
    echo "Database aktif memiliki $ada_aktif pengguna — membuat cadangan pengaman ringkas dulu…"
    bash "$DIR/backup.sh" --ringkas || echo "  !! Cadangan pengaman gagal, tetapi database lama tetap disimpan sebagai $LAMA."
  fi
fi

# Tangani .env dari backup ZIP
ENV_BERUBAH=0
if [ -n "$ENV_BAK_FILE" ] && [ -s "$ENV_BAK_FILE" ]; then
  mode_eff="$ENV_MODE"
  if [ "$mode_eff" = "auto" ]; then
    if [ "${YA:-0}" = "1" ] || [ ! -t 0 ]; then
      mode_eff="gabung"
    else
      printf '\nBackup ZIP ini berisi .env dari server lama (JWT, Firebase, Midtrans, Katalog, dll.).\n'
      printf '  1) Gabung pintar (REKOMENDASI): impor rahasia & JWT lama agar login user tidak putus, tetap jaga IP/password DB server baru\n'
      printf '  2) Simpan saja ke vps/.env.dari-backup (jangan ubah .env sekarang)\n'
      printf '  3) Timpa seluruh .env dengan backup (hati-hati: ubah PUBLIC_URL & password DB)\n'
      read -r -p "Pilih cara tangani .env [1]: " jenv || true
      case "${jenv:-1}" in
        1) mode_eff="gabung" ;;
        2) mode_eff="simpan" ;;
        3) mode_eff="timpa" ;;
        *) mode_eff="gabung" ;;
      esac
    fi
  fi

  case "$mode_eff" in
    gabung)
      gabung_env_pintar "$ENV_BAK_FILE"
      ENV_BERUBAH=1 ;;
    simpan)
      cp "$ENV_BAK_FILE" "$DIR/.env.dari-backup" && chmod 600 "$DIR/.env.dari-backup"
      echo ".env lama disimpan sebagai vps/.env.dari-backup (TIDAK menimpa .env yang sekarang)." ;;
    timpa)
      [ -f "$DIR/.env" ] && cp "$DIR/.env" "$DIR/.env.sebelum-pulih-$T" && chmod 600 "$DIR/.env.sebelum-pulih-$T"
      cp "$ENV_BAK_FILE" "$DIR/.env" && chmod 600 "$DIR/.env"
      echo ".env ditimpa dari backup (salinan lama: vps/.env.sebelum-pulih-$T)."
      ENV_BERUBAH=1 ;;
  esac
fi

dc stop kyora postgrest cron 2>/dev/null || true
psqlc -d template1 <<SQL
SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname IN ('postgres','$BARU') AND pid <> pg_backend_pid();
BEGIN;
ALTER DATABASE postgres RENAME TO $LAMA;
ALTER DATABASE $BARU RENAME TO postgres;
COMMIT;
SQL
trap - ERR

# Volume lama bisa berpassword beda dari .env final (pindah repo/folder):
# samakan password role ke .env lewat koneksi lokal sebelum service menyala.
env_ambil_lokal() { grep -E "^$1=" "$DIR/.env" 2>/dev/null | head -n1 | cut -d= -f2- | tr -d "\"'"; }
PW_PG="$(env_ambil_lokal POSTGRES_PASSWORD)"; PW_AUTH="$(env_ambil_lokal AUTHENTICATOR_PASSWORD)"
if [ -n "$PW_PG" ] && [ -n "$PW_AUTH" ]; then
  psqlc -d postgres -v pw_pg="$PW_PG" -v pw_auth="$PW_AUTH" <<'SQL' >/dev/null
ALTER ROLE postgres PASSWORD :'pw_pg';
ALTER ROLE authenticator PASSWORD :'pw_auth';
SQL
  echo "Password role Postgres/authenticator disamakan dengan .env final."
fi

STATUS_AKHIR=0
if [ -n "$SQLD_FILE" ]; then
  pulihkan_sqld_berkas "$SQLD_FILE" || STATUS_AKHIR=1
else
  echo "PERINGATAN: backup tidak berisi sqld.jsonl — isi sqld lama (chat/gift) TIDAK diganti." >&2
fi

# Selalu build ulang: image lama dari repo/folder sebelumnya tidak boleh
# melayani database hasil restore + migrasi baru.
if ! dc up -d --build postgrest kyora cron caddy; then
  echo "PERINGATAN: service gagal dinyalakan. Cek: docker compose ps && docker compose logs --tail=80 kyora" >&2
  STATUS_AKHIR=1
fi
psqlc -d postgres -c "NOTIFY pgrst, 'reload schema'" >/dev/null 2>&1 || true

if [ "$STATUS_AKHIR" != "0" ]; then
  echo "SELESAI DENGAN MASALAH. Database lama disimpan sebagai $LAMA (rollback: ganti nama kembali, lihat BACKUP-README)." >&2
  exit 1
fi
echo "Selesai. Database lama disimpan sebagai $LAMA."
