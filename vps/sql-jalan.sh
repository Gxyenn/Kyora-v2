#!/usr/bin/env bash
# =============================================================================
#  Kyora · Run SQL
#
#  Alur: git pull → terapkan berkas sql/*.sql yang belum pernah dijalankan →
#        jalankan vps/migrasi.sh → bangun ulang & nyalakan backend.
#
#  Sifat: aman, idempoten, tidak pernah menghapus data. Berkas yang sudah
#  diterapkan dicatat di public.skema_terpasang (nama + checksum + waktu).
#
#  Pemakaian:
#      ./sql-jalan.sh                 jalankan normal
#      ./sql-jalan.sh --dry-run       hanya tampilkan rencana (tidak mengubah apa pun)
#      ./sql-jalan.sh --tanpa-tarik   lewati git pull
#      ./sql-jalan.sh --help
# =============================================================================
set -euo pipefail
cd "$(dirname -- "${BASH_SOURCE[0]}")"
DIR="$(pwd)"
ROOT="$(cd .. && pwd)"
export LC_ALL=C

DRY=0
TARIK=1
for a in "$@"; do
  case "$a" in
    --dry-run)      DRY=1 ;;
    --tanpa-tarik)  TARIK=0 ;;
    -h|--help)      sed -n '2,/^# =====/p' "$DIR/$(basename "${BASH_SOURCE[0]}")" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Pilihan tidak dikenal: $a (coba --help)" >&2; exit 1 ;;
  esac
done

info()  { printf '==> %s\n' "$*"; }
ok()    { printf '  ok  %s\n' "$*"; }
ingat() { printf '  !!  %s\n' "$*"; }
gagal() { printf '  xx  %s\n' "$*" >&2; }

DOCKER_SUDO=""
siapkan_docker() {
  command -v docker >/dev/null 2>&1 || { gagal "Docker belum terpasang. Jalankan ./pasang.sh dulu."; return 1; }
  if docker info >/dev/null 2>&1; then DOCKER_SUDO=""
  elif command -v sudo >/dev/null 2>&1 && sudo docker info >/dev/null 2>&1; then DOCKER_SUDO="sudo"
  else gagal "Docker tidak bisa dijalankan. Cek: sudo systemctl status docker"; return 1; fi
}
dk() { if [ -n "$DOCKER_SUDO" ]; then sudo docker "$@"; else docker "$@"; fi; }
dc() { dk compose "$@"; }

psql_db() { # psql_db [argumen psql...]
  dc exec -T db psql -U postgres -d postgres -X -q -v ON_ERROR_STOP=1 "$@"
}

# ------------------------------------------------------------------ git pull --
if [ "$TARIK" = "1" ]; then
  if [ "$DRY" = "1" ]; then
    info "Rencana: git pull --ff-only di $ROOT (dilewati karena --dry-run)"
  else
    command -v git >/dev/null 2>&1 || { gagal "git tidak tersedia; jalankan dengan --tanpa-tarik."; exit 1; }
    info "Menarik perubahan terbaru dari GitHub"
    if ! git -C "$ROOT" pull --ff-only; then
      gagal "git pull gagal. Perbaiki dulu (mis. perubahan lokal), lalu ulangi."
      gagal "Tidak ada SQL yang dijalankan dan tidak ada data yang diubah."
      exit 1
    fi
  fi
else
  info "git pull dilewati (--tanpa-tarik)"
fi

# ------------------------------------------------------- daftar berkas SQL --
mapfile -t BERKAS < <(
  # Baseline selalu pertama, lalu berkas baru bernomor sesuai urutan nama.
  [ -f "$ROOT/sql/penuh-basic.sql" ] && printf '%s\n' 'penuh-basic.sql'
  find "$ROOT/sql" -maxdepth 1 -type f -name '*.sql' ! -name 'penuh-basic.sql' -printf '%f\n' 2>/dev/null | sort
)
if [ "${#BERKAS[@]}" -eq 0 ]; then
  gagal "Tidak ada berkas .sql di $ROOT/sql"
  exit 1
fi

# ------------------------------------------------------------------ dry-run --
if [ "$DRY" = "1" ]; then
  info "Mode dry-run: tidak ada git pull, SQL, migrasi, atau restart yang dijalankan."
  if ! siapkan_docker >/dev/null 2>&1; then
    ingat "Docker/database tidak tersedia; status 'sudah diterapkan' tidak bisa dibaca."
    for b in "${BERKAS[@]}"; do printf '  akan dipertimbangkan: sql/%s\n' "$b"; done
  elif ! dc ps --status running --services 2>/dev/null | grep -qx db; then
    ingat "Service db belum berjalan; status 'sudah diterapkan' tidak bisa dibaca."
    for b in "${BERKAS[@]}"; do printf '  akan dipertimbangkan: sql/%s\n' "$b"; done
  else
    ada_terpasang="$(psql_db -Atc "SELECT to_regclass('public.skema_terpasang')" 2>/dev/null || true)"
    for b in "${BERKAS[@]}"; do
      ck="$(sha256sum "$ROOT/sql/$b" | awk '{print $1}')"
      if [ -n "$ada_terpasang" ]; then
        lama="$(psql_db -Atc "SELECT checksum FROM public.skema_terpasang WHERE nama = '$b'" 2>/dev/null || true)"
      else
        lama=""
      fi
      if [ -n "$lama" ] && [ "$lama" = "$ck" ]; then
        printf '  lewati   sql/%s (sudah diterapkan)\n' "$b"
      elif [ -n "$lama" ]; then
        printf '  PERIKSA  sql/%s (checksum berubah — tidak dijalankan otomatis)\n' "$b"
      else
        printf '  jalankan sql/%s\n' "$b"
      fi
    done
  fi
  printf '\n  Setelah SQL: jalankan vps/migrasi.sh, lalu bangun ulang backend.\n'
  exit 0
fi

# --------------------------------------------------------- siapkan database --
siapkan_docker
[ -f "$DIR/docker-compose.yml" ] || { gagal "docker-compose.yml tidak ada di $DIR"; exit 1; }
[ -f "$DIR/.env" ] || { gagal ".env belum ada: jalankan ./pasang.sh dulu."; exit 1; }

# Satu proses pada satu waktu, supaya dua panel tidak menjalankan SQL bersamaan.
if command -v flock >/dev/null 2>&1; then
  exec 9>/tmp/kyora-sql-jalan.lock
  flock -n 9 || { gagal "Run SQL lain sedang berjalan. Tunggu sampai selesai."; exit 1; }
fi

info "Memastikan database Postgres menyala"
dc up -d db >/dev/null
i=0
until dc exec -T db pg_isready -h 127.0.0.1 -U postgres -d postgres >/dev/null 2>&1; do
  i=$((i+1)); [ "$i" -lt 40 ] || { gagal "Postgres tidak siap setelah 80 detik."; exit 1; }
  sleep 2
done
ok "Postgres siap"

psql_db -c "CREATE SCHEMA IF NOT EXISTS kyora_infra;
            CREATE TABLE IF NOT EXISTS public.skema_terpasang (
              nama            TEXT PRIMARY KEY,
              checksum        TEXT NOT NULL DEFAULT '',
              keterangan      TEXT NOT NULL DEFAULT '',
              diterapkan_pada TIMESTAMPTZ NOT NULL DEFAULT now()
            );
            CREATE TABLE IF NOT EXISTS kyora_infra.migrasi (
              nama  TEXT PRIMARY KEY,
              waktu TIMESTAMPTZ NOT NULL DEFAULT now()
            );" >/dev/null

# --------------------------------------------------------- terapkan sql/ ----
info "Memeriksa berkas SQL di sql/"
diterapkan=0
dilewati=0
diperiksa=0
for b in "${BERKAS[@]}"; do
  f="$ROOT/sql/$b"
  ck="$(sha256sum "$f" | awk '{print $1}')"
  lama="$(psql_db -Atc "SELECT checksum FROM public.skema_terpasang WHERE nama = '$b'" 2>/dev/null || true)"

  if [ -n "$lama" ] && [ "$lama" = "$ck" ]; then
    printf '  lewati   %s (sudah diterapkan)\n' "$b"
    dilewati=$((dilewati+1))
    continue
  fi
  if [ -n "$lama" ]; then
    ingat "$b sudah pernah diterapkan tetapi isinya berubah."
    ingat "Berkas lama tidak dijalankan ulang. Buat berkas baru bernomor untuk perubahan baru."
    diperiksa=$((diperiksa+1))
    continue
  fi

  # Baseline penuh pada database yang sudah ada dilewati: migrasi penomoran public_id
  # akan mengubah ID pengguna bila dijalankan ulang.
  if [ "$b" = "penuh-basic.sql" ] && [ "$(psql_db -Atc "SELECT to_regclass('public.users')")" != "" ]; then
    ingat "Database sudah punya skema — baseline penuh-basic.sql dilewati."
    psql_db -v nama="$b" -v ck="$ck" <<'SQL' >/dev/null
INSERT INTO public.skema_terpasang (nama, checksum, keterangan)
VALUES (:'nama', :'ck', 'baseline dilewati: database sudah ada')
ON CONFLICT (nama) DO UPDATE
SET checksum = EXCLUDED.checksum, keterangan = EXCLUDED.keterangan, diterapkan_pada = now();
SQL
    dilewati=$((dilewati+1))
    continue
  fi

  printf '  terapkan %s ... ' "$b"
  if psql_db -1 -f - < "$f" >/tmp/kyora-sql-jalan-$b.log 2>&1; then
    psql_db -v nama="$b" -v ck="$ck" <<'SQL' >/dev/null
INSERT INTO public.skema_terpasang (nama, checksum, keterangan)
VALUES (:'nama', :'ck', 'diterapkan sql-jalan')
ON CONFLICT (nama) DO UPDATE
SET checksum = EXCLUDED.checksum, keterangan = EXCLUDED.keterangan, diterapkan_pada = now();
SQL
    echo "ok"
    diterapkan=$((diterapkan+1))
  else
    echo "GAGAL"
    tail -20 "/tmp/kyora-sql-jalan-$b.log" | sed 's/^/      /'
    gagal "$b dibatalkan utuh (satu transaksi). Tidak ada data yang dihapus."
    exit 1
  fi
done

# --------------------------------------------------------------- miGrasi -----
info "Menjalankan migrasi backend (vps/migrasi.sh)"
if ! bash "$DIR/migrasi.sh"; then
  gagal "Migrasi gagal. Baca pesan di atas; berkas yang gagal dibatalkan utuh."
  exit 1
fi

# Reload PostgREST + backend.
psql_db -c "NOTIFY pgrst, 'reload schema'" >/dev/null 2>&1 || true
info "Membangun ulang dan menyalakan backend"
dc up -d --build kyora
dc restart postgrest >/dev/null 2>&1 || true
ok "Backend dinyalakan ulang"

printf '\nSelesai. SQL baru: %d diterapkan, %d dilewati, %d perlu diperiksa.\n' \
  "$diterapkan" "$dilewati" "$diperiksa"
[ "$diperiksa" -eq 0 ] || ingat "Berkas yang checksum-nya berubah tidak dijalankan; buat berkas baru bernomor."
