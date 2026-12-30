#!/usr/bin/env bash
# =============================================================================
#  Kyora — installer VPS satu perintah
#  Letakkan berkas ini di dalam folder `vps/` repo Kyora/Kyora-v2 (branch main),
#  lalu jalankan:
#
#      chmod +x pasang.sh
#      ./pasang.sh
#
#  Script ini idempoten: aman dijalankan ulang kapan saja. Nilai rahasia yang
#  sudah ada di .env tidak akan ditimpa.
#
#  Pilihan:
#      ./pasang.sh --help
#      ./pasang.sh --baru                            database baru, 0 data (skema basic dari sql/)
#      ./pasang.sh --backup /path/kyora-backup.zip   restore dari berkas lokal
#      ./pasang.sh --restore-drive                   install bersih, lalu restore Google Drive
#                                                    (login Google dari aplikasi Kyora)
#      ./pasang.sh --domain https://api.domain.com   alamat akhir, diterapkan SETELAH backend jalan
#      ./pasang.sh --yes                             tanpa tanya-tanya (pakai .env yang ada)
#      ./pasang.sh --env-file /path/kyora.env        pakai berkas env lain
#      ./pasang.sh --no-cron                         jangan pasang backup harian & penjaga sqld
#      ./pasang.sh --skip-build                      jangan build ulang image
#
#  Dashboard & alat kelola (real-time, ganti IP ⇄ domain, restart, log, backup):
#      ./pasang.sh panel                             sama dengan ./panel.sh
#
#  Cadangan sqld (dipakai vps/backup.sh):
#      ./pasang.sh sqld cadangan                    cadangkan sqld di VPS ke backup/
# =============================================================================
set -Eeuo pipefail

DIR_SCRIPT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ENV_FILE="$DIR_SCRIPT/.env"
JAWAB_SEMUA=0
PASANG_CRON=1
LEWATI_BUILD=0
MODE_BARU=0
BACKUP_FILE=""                  # berkas backup (.zip/.dump/.sql.gz/.sql) untuk pindah server
RESTORE_DRIVE=0                 # 1 = install bersih lalu restore dari Google Drive
DOMAIN=""                       # alamat akhir yang diminta lewat --domain (diterapkan setelah backend jalan)
BACKUP_DIR="${BACKUP_DIR:-$HOME/backup}"
SUBPERINTAH=""
KODE_TERAKHIR="000"

# ------------------------------------------------------------------ utilitas --
if [ -t 1 ] && [ "${NO_COLOR:-}" = "" ]; then
  C_HIJAU=$'\033[32m'; C_KUNING=$'\033[33m'; C_MERAH=$'\033[31m'
  C_TEBAL=$'\033[1m';  C_MATI=$'\033[0m'
else
  C_HIJAU=""; C_KUNING=""; C_MERAH=""; C_TEBAL=""; C_MATI=""
fi

info()  { printf '%s==>%s %s\n' "$C_TEBAL" "$C_MATI" "$*"; }
ok()    { printf '%s  ok%s %s\n' "$C_HIJAU" "$C_MATI" "$*"; }
ingat() { printf '%s  !! %s%s\n' "$C_KUNING" "$*" "$C_MATI"; }
gagal() { printf '%s  xx %s%s\n' "$C_MERAH" "$*" "$C_MATI" >&2; }
mati()  { gagal "$*"; printf '\nInstalasi dihentikan. Tidak ada data yang dihapus.\n' >&2; exit 1; }

tanya() { # tanya VAR "pertanyaan" "bawaan"   (nama lokal berawalan _ agar tidak bentrok dengan VAR)
  local _var="$1" _teks="$2" _bawaan="${3:-}" _jawab=""
  if [ "$JAWAB_SEMUA" = "1" ]; then printf -v "$_var" '%s' "$_bawaan"; return 0; fi
  if [ -t 0 ]; then
    if [ -n "$_bawaan" ]; then
      read -r -p "$_teks [$_bawaan]: " _jawab || true
    else
      read -r -p "$_teks: " _jawab || true
    fi
    printf -v "$_var" '%s' "${_jawab:-$_bawaan}"
  else
    printf -v "$_var" '%s' "$_bawaan"
  fi
}

tanya_rahasia() { # input tidak ditampilkan di layar
  local _var="$1" _teks="$2" _jawab=""
  if [ "$JAWAB_SEMUA" = "1" ] || [ ! -t 0 ]; then printf -v "$_var" '%s' ""; return 0; fi
  read -r -s -p "$_teks (kosongkan untuk lewati): " _jawab || true
  echo
  printf -v "$_var" '%s' "$_jawab"
}

bantuan() {
  cat <<'TXT'
Kyora — installer VPS satu perintah

Letakkan berkas ini di dalam folder `vps/` repo Kyora/Kyora-v2 (branch main), lalu jalankan:

    chmod +x pasang.sh
    ./pasang.sh

Script ini idempoten: aman dijalankan ulang kapan saja. Nilai rahasia yang sudah ada
di .env tidak akan ditimpa.

Alur:
    1. Backend dinyalakan dulu memakai alamat otomatis (http://IP_VPS). Tidak ada tanya alamat di awal.
    2. Pilih sumber data: install BERSIH (0 data), restore dari BERKAS LOKAL
       (.zip / .dump / .sql.gz / .sql), atau restore dari GOOGLE DRIVE
       (server dipasang bersih dulu, login Google dari aplikasi, lalu restore
       lewat menu Backup). Bila memilih backup ZIP, rahasia & JWT di .env
       otomatis digabung pintar.
    3. Setelah backend sehat, baru ditanya alamat http/https final (Enter = tetap pakai IP).

Pilihan:
    ./pasang.sh --help
    ./pasang.sh --baru                           database baru, 0 data (skema basic dari sql/)
    ./pasang.sh --backup /path/backup.zip        restore dari berkas lokal
    ./pasang.sh --restore-drive                  install bersih, lalu restore Google Drive
    ./pasang.sh --domain https://api.domain.com  alamat final, diterapkan setelah backend jalan
    ./pasang.sh --yes                            tanpa tanya-tanya (pakai .env yang ada)
    ./pasang.sh --env-file /path/kyora.env       pakai berkas env lain
    ./pasang.sh --no-cron                        jangan pasang backup harian & penjaga sqld
    ./pasang.sh --skip-build                     jangan build ulang image

Dashboard & alat kelola:
    ./pasang.sh panel                            dashboard real-time (atau langsung ./panel.sh)

Cadangan sqld:
    ./pasang.sh sqld cadangan                   cadangkan sqld di VPS ke backup/

Berkas .env yang dibuat berisi kredensial; mode-nya 600 dan tidak ikut di-commit.
TXT
  exit 0
}

# -------------------------------------------------------------------- argumen --
if [ "${1:-}" = "panel" ]; then      # ./pasang.sh panel [opsi panel.sh]
  shift
  [ -f "$DIR_SCRIPT/panel.sh" ] || { echo "panel.sh tidak ditemukan di $DIR_SCRIPT" >&2; exit 1; }
  exec bash "$DIR_SCRIPT/panel.sh" "$@"
fi
ARGS_SQLD=()
if [ "${1:-}" = "sqld" ]; then      # ./pasang.sh sqld cadangan
  SUBPERINTAH="sqld"; shift
  ARGS_SQLD=("$@"); set --
fi
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help)        bantuan ;;
    -y|--yes)         JAWAB_SEMUA=1 ;;
    --no-cron)        PASANG_CRON=0 ;;
    --skip-build)     LEWATI_BUILD=1 ;;
    --baru)           MODE_BARU=1; BACKUP_FILE=""; RESTORE_DRIVE=0 ;;
    --restore-drive)  RESTORE_DRIVE=1; MODE_BARU=1; BACKUP_FILE="" ;;
    --backup)         BACKUP_FILE="${2:-}"; [ -n "$BACKUP_FILE" ] || mati "--backup butuh lokasi berkas (.zip/.dump/.sql.gz/.sql)"; shift ;;
    --backup=*)       BACKUP_FILE="${1#*=}" ;;
    --domain)         DOMAIN="${2:-}"; shift ;;
    --env-file)       ENV_FILE="$(realpath -m -- "${2:-}")"; shift ;;
    *)                mati "Pilihan tidak dikenal: $1 (coba --help)" ;;
  esac
  shift
done

# ------------------------------------------------------------------- .env baca --
env_ambil() { # env_ambil KUNCI
  [ -f "$ENV_FILE" ] || return 0
  grep -E "^$1=" "$ENV_FILE" 2>/dev/null | head -n1 | cut -d= -f2- || true
}
env_isi() { # env_isi KUNCI NILAI  → hanya bila kosong
  local k="$1" v="$2"
  [ -z "$v" ] && return 0
  [ -n "$(env_ambil "$k")" ] && return 0
  if grep -qE "^${k}=" "$ENV_FILE" 2>/dev/null; then
    python3 - "$ENV_FILE" "$k" "$v" <<'PY' 2>/dev/null || \
      sed -i "s|^${k}=.*|${k}=${v}|" "$ENV_FILE"
import sys, io
f, k, v = sys.argv[1], sys.argv[2], sys.argv[3]
lines = io.open(f, encoding="utf-8").read().splitlines()
out = []
for ln in lines:
    if ln.startswith(k + "="):
        out.append(k + "=" + v)
    else:
        out.append(ln)
io.open(f, "w", encoding="utf-8").write("\n".join(out) + "\n")
PY
  else
    printf '%s=%s\n' "$k" "$v" >> "$ENV_FILE"
  fi
}
env_paksa() { # env_paksa KUNCI NILAI → selalu timpa; nilai ditulis apa adanya (tanpa sed)
  local k="$1" v="$2" tmp
  [ -z "$v" ] && return 0
  tmp=$(mktemp "$ENV_FILE.XXXXXX")
  K="$k" V="$v" awk '
    BEGIN { k = ENVIRON["K"]; v = ENVIRON["V"] }
    index($0, k "=") == 1 || index($0, "# " k "=") == 1 { if (!ada) print k "=" v; ada = 1; next }
    { print }
    END { if (!ada) print k "=" v }
  ' "$ENV_FILE" > "$tmp"
  mv "$tmp" "$ENV_FILE"
}

# ---------------------------------------------------------------- docker pakai --
DOCKER_SUDO=""
docker_ada() { command -v docker >/dev/null 2>&1; }
deteksi_sudo_docker() {
  if [ -n "$DOCKER_SUDO" ]; then return 0; fi
  if docker info >/dev/null 2>&1; then DOCKER_SUDO=""; return 0; fi
  if command -v sudo >/dev/null 2>&1 && sudo docker info >/dev/null 2>&1; then DOCKER_SUDO="sudo"; return 0; fi
  return 1
}
dk() { if [ -n "$DOCKER_SUDO" ]; then sudo docker "$@"; else docker "$@"; fi; }
dc() { # dc <argumen compose>
  if docker compose version >/dev/null 2>&1; then dk compose "$@"
  elif command -v docker-compose >/dev/null 2>&1; then
    if [ -n "$DOCKER_SUDO" ]; then sudo docker-compose "$@"; else docker-compose "$@"; fi
  else mati "docker compose tidak ditemukan."; fi
}
dc_ok() {
  if docker compose version >/dev/null 2>&1; then return 0; fi
  command -v docker-compose >/dev/null 2>&1
}

# ============================================================== 1. prasyarat ==
banner() {
  printf '\n%s┌──────────────────────────────────────────────┐%s\n' "$C_TEBAL" "$C_MATI"
  printf '%s│   Kyora — pemasangan backend di VPS sendiri   │%s\n' "$C_TEBAL" "$C_MATI"
  printf '%s└──────────────────────────────────────────────┘%s\n\n' "$C_TEBAL" "$C_MATI"
}

cek_prasyarat() {
  info "Memeriksa VPS"

  [ -f "$DIR_SCRIPT/docker-compose.yml" ] || \
    mati "docker-compose.yml tidak ditemukan di $DIR_SCRIPT. Jalankan script ini dari dalam folder vps/ repo Kyora/Kyora-v2."

  local os_id="" os_ver="" arch
  if [ -r /etc/os-release ]; then
    . /etc/os-release
    os_id="${ID:-tidak-diketahui}"; os_ver="${VERSION_ID:-}"
  fi
  arch="$(uname -m)"
  case "$arch" in
    x86_64|aarch64|arm64|armv7l) ;;
    *) ingat "Arsitektur $arch belum pernah diuji. Image mungkin tidak tersedia.";;
  esac
  ok "Sistem      : ${os_id} ${os_ver} (${arch})"
  ok "Kernel      : $(uname -r)"

  if [ "$(id -u)" = "0" ]; then
    ok "Hak akses   : root"
  elif command -v sudo >/dev/null 2>&1; then
    ok "Hak akses   : sudo tersedia"
  else
    mati "Perlu root atau sudo untuk memasang Docker dan membuka port 80/443."
  fi

  local ram_mb disk_gb
  ram_mb=$(awk '/MemTotal/{printf "%d", $2/1024}' /proc/meminfo 2>/dev/null || echo 0)
  disk_gb=$(df -Pk "$DIR_SCRIPT" | awk 'NR==2{printf "%d", $4/1024/1024}')
  ok "RAM         : ${ram_mb} MB"
  ok "Disk bebas  : ${disk_gb} GB"
  ok "CPU         : $(nproc) core"
  if [ "${ram_mb:-0}" -lt 1800 ]; then
    ingat "RAM di bawah 2 GB. Postgres + Deno + PostgREST bisa kehabisan memori."
    ingat "Disarankan menambah swap:  fallocate -l 2G /swapfile && chmod 600 /swapfile && mkswap /swapfile && swapon /swapfile"
  fi
  if [ "${disk_gb:-0}" -lt 8 ]; then
    ingat "Disk bebas di bawah 8 GB. Build image butuh ruang; bersihkan dulu bila perlu."
  fi

  # Port publik
  if command -v ss >/dev/null 2>&1; then
    local p
    for p in 80 443; do
      if ss -lntH 2>/dev/null | awk '{print $4}' | grep -qE "[:.]${p}$"; then
        if dk ps --format '{{.Names}}' 2>/dev/null | grep -q kyora; then
          ok "Port $p     : dipakai container Kyora (normal saat menjalankan ulang)"
        else
          mati "Port $p sudah dipakai proses lain. Hentikan dulu (mis. nginx/apache) lalu jalankan ulang."
        fi
      fi
    done
  fi

  # koneksi internet
  if command -v curl >/dev/null 2>&1; then
    curl -fsS --max-time 8 -o /dev/null https://registry-1.docker.io/v2/ 2>/dev/null \
      && ok "Internet    : Docker Hub terjangkau" \
      || ingat "Tidak bisa menghubungi Docker Hub — build image bisa gagal."
  else
    mati "curl tidak terpasang. Pasang dulu: apt install -y curl  (atau padanan distro kamu)."
  fi

  # python3 dibutuhkan untuk backup ZIP pintar, pulihkan.sh, panel.sh, dan impor JSON Firebase.
  if command -v python3 >/dev/null 2>&1; then
    ok "Python 3    : $(python3 --version 2>/dev/null || echo tersedia)"
  elif command -v apt-get >/dev/null 2>&1; then
    info "Memasang python3 (dibutuhkan untuk backup ZIP & panel)"
    if [ "$(id -u)" = "0" ]; then
      apt-get update -qq && apt-get install -y -qq python3 >/dev/null 2>&1 || true
    else
      sudo apt-get update -qq && sudo apt-get install -y -qq python3 >/dev/null 2>&1 || true
    fi
    command -v python3 >/dev/null 2>&1 && ok "Python 3 terpasang" \
      || ingat "python3 belum terpasang — fitur ZIP backup/restore & panel membutuhkannya (apt install -y python3)."
  else
    ingat "python3 tidak ditemukan — pasang python3 agar fitur ZIP backup/restore & panel bekerja penuh."
  fi

  chmod +x "$DIR_SCRIPT"/*.sh 2>/dev/null || true
}

# =============================================================== 2. docker =====
pasang_docker() {
  if docker_ada && dc_ok; then
    ok "Docker sudah terpasang ($(dk --version 2>/dev/null | head -n1))"
  else
    info "Memasang Docker"
    if [ "$(id -u)" = "0" ]; then
      curl -fsSL https://get.docker.com | sh
    else
      curl -fsSL https://get.docker.com | sudo sh
    fi
    docker_ada || mati "Pemasangan Docker gagal. Cek keluaran di atas."
    ok "Docker terpasang"
  fi

  if ! deteksi_sudo_docker; then
    mati "Docker tidak bisa dijalankan. Cek: sudo systemctl status docker"
  else
    # migrasi.sh, pulihkan.sh, backup.sh memanggil `docker` langsung.
    if [ -n "$DOCKER_SUDO" ]; then docker() { sudo docker "$@"; }; export -f docker; fi
    ok "Docker siap dipakai${DOCKER_SUDO:+ (lewat sudo)}"
  fi

  if [ "$(id -u)" != "0" ] && ! id -nG "$USER" 2>/dev/null | grep -qw docker; then
    sudo usermod -aG docker "$USER" 2>/dev/null || true
    ingat "Akun $USER sudah ditambahkan ke grup docker (berlaku setelah login ulang)."
    ingat "Script ini tetap jalan sekarang dengan sudo, jadi kamu tidak perlu logout."
  fi
}

# ================================================================ 3. .env =====
alamat_otomatis() { # IP publik VPS; kalau gagal, IP lokal; terakhir localhost
  local ip=""
  ip=$(curl -4 -fsS --max-time 8 https://api.ipify.org 2>/dev/null || true)
  [[ "$ip" =~ ^[0-9]+(\.[0-9]+){3}$ ]] || ip=$(hostname -I 2>/dev/null | awk '{print $1}' || true)
  [[ "$ip" =~ ^[0-9]+(\.[0-9]+){3}$ ]] || ip="127.0.0.1"
  printf 'http://%s' "$ip"
}

siapkan_env() {
  info "Menyiapkan berkas konfigurasi .env"

  # docker compose & siapkan.sh selalu membaca vps/.env: salin, jangan timpa.
  if [ "$ENV_FILE" != "$DIR_SCRIPT/.env" ]; then
    [ -f "$ENV_FILE" ] || mati "Berkas env tidak ditemukan: $ENV_FILE"
    if [ -f "$DIR_SCRIPT/.env" ] && ! cmp -s "$ENV_FILE" "$DIR_SCRIPT/.env"; then
      mati "$DIR_SCRIPT/.env sudah ada dan isinya berbeda. Gabungkan manual dulu."
    fi
    cp "$ENV_FILE" "$DIR_SCRIPT/.env"
    ENV_FILE="$DIR_SCRIPT/.env"
  fi

  if [ ! -f "$ENV_FILE" ]; then
    if [ -f "$DIR_SCRIPT/.env.example" ]; then
      cp "$DIR_SCRIPT/.env.example" "$ENV_FILE"
      ok "Dibuat dari .env.example"
    else
      : > "$ENV_FILE"
      ok "Dibuat baru"
    fi
  else
    ok "Memakai .env yang sudah ada ($ENV_FILE)"
  fi

  # Nilai yang bisa dibuat sendiri (password, JWT, token cron, token API APK).
  if [ -x "$DIR_SCRIPT/siapkan.sh" ] || [ -f "$DIR_SCRIPT/siapkan.sh" ]; then
    # Alamat TIDAK ditanyakan di sini. Pakai yang sudah ada di .env; kalau belum ada, pakai
    # IP VPS (otomatis). Alamat http/https final baru ditanya setelah backend berjalan.
    local alamat
    alamat="$(env_ambil PUBLIC_URL)"
    if [ -z "$alamat" ]; then
      alamat="$(alamat_otomatis)"
      ok "Alamat sementara: $alamat (bisa diganti setelah backend jalan)"
    fi
    if ! bash "$DIR_SCRIPT/siapkan.sh" "$alamat"; then
      mati "siapkan.sh gagal. Baca pesan di atas."
    fi
    ok "Password, JWT, dan token dibuat otomatis"
  else
    mati "siapkan.sh tidak ditemukan di folder vps/. Pastikan kamu menjalankan versi branch main yang lengkap."
  fi

  # Token server harus sama dengan yang tertanam di APK; kalau beda, semua permintaan ditolak.
  local token_app
  token_app=""; [ -f "$DIR_SCRIPT/../app/src/main/kotlin/com/kyora/app/data/Social.kt" ] && token_app=$(grep -o 'CLOUD_API_TOKEN: String = "[^"]*"' "$DIR_SCRIPT/../app/src/main/kotlin/com/kyora/app/data/Social.kt" 2>/dev/null | cut -d'"' -f2 || true)
  if [ -n "$token_app" ] && [ "$(env_ambil KYORA_API_TOKEN)" != "$token_app" ]; then
    env_paksa KYORA_API_TOKEN "$token_app"
    ingat "KYORA_API_TOKEN disamakan dengan token di aplikasi."
  fi

  # Pastikan kunci wajib benar-benar terisi.
  local k
  for k in PUBLIC_URL POSTGRES_PASSWORD AUTHENTICATOR_PASSWORD JWT_SECRET SERVICE_ROLE_KEY KYORA_API_TOKEN KYORA_CRON_TOKEN; do
    [ -n "$(env_ambil "$k")" ] || mati "$k masih kosong di .env. Jalankan ./siapkan.sh <alamat> lalu ulangi."
  done

  chmod 600 "$ENV_FILE"
  ok "Kunci wajib sudah terisi"
}

firebase_dari_json() { # isi tiga nilai FIREBASE_* sekaligus dari berkas service account
  [ "$JAWAB_SEMUA" != "1" ] && [ -t 0 ] && command -v python3 >/dev/null 2>&1 || return 0
  [ -z "$(env_ambil FIREBASE_PROJECT_ID)" ] || [ -z "$(env_ambil FIREBASE_CLIENT_EMAIL)" ] || \
    [ -z "$(env_ambil FIREBASE_PRIVATE_KEY)" ] || return 0
  local berkas="" hasil pid email kunci
  printf '  Firebase Console → Project settings → Service accounts → Generate new private key.\n'
  tanya berkas "Lokasi berkas JSON itu di VPS (Enter = isi manual)" ""
  [ -n "$berkas" ] || return 0
  hasil=$(python3 -I -c 'import json,sys
d=json.load(open(sys.argv[1]))
print(d["project_id"]); print(d["client_email"]); print(d["private_key"].replace("\n","\\n"))' "${berkas/#\~/$HOME}" 2>/dev/null) || {
    ingat "Berkas tidak terbaca atau bukan service account JSON."; return 0; }
  { read -r pid; read -r email; read -r kunci; } <<<"$hasil"
  env_paksa FIREBASE_PROJECT_ID "$pid"
  env_paksa FIREBASE_CLIENT_EMAIL "$email"
  env_paksa FIREBASE_PRIVATE_KEY "'${kunci}'"
  ok "Firebase diisi dari berkas JSON"
}

midtrans_wajib() { # MIDTRANS_SERVER_KEY + MIDTRANS_PRODUCTION harus terisi sebelum lanjut
  local v kunci mode
  kunci="$(env_ambil MIDTRANS_SERVER_KEY)"
  if [ -z "$kunci" ]; then
    printf '  Midtrans Dashboard → Settings → Access Keys → Generate Server Key.\n'
    printf '  Izin: Core API=Write, Cancel transaction=Write, sisanya None.\n'
    local coba=0
    while [ -z "$kunci" ] && [ "$coba" -lt 3 ]; do
      if [ "$JAWAB_SEMUA" = "1" ] || [ ! -t 0 ]; then break; fi
      printf 'MIDTRANS_SERVER_KEY (wajib, input tidak ditampilkan): '
      read -r -s v || true; echo
      v="${v//[[:space:]]/}"
      case "$v" in SB-Mid-server-*|Mid-server-*) kunci="$v" ;; "") ;; *) printf '  Format kunci tidak dikenal (harus SB-Mid-server-… atau Mid-server-…).\n' ;; esac
      coba=$((coba + 1))
    done
    [ -n "$kunci" ] || mati "MIDTRANS_SERVER_KEY wajib diisi. Isi di $ENV_FILE lalu jalankan ./pasang.sh --skip-build"
    env_paksa MIDTRANS_SERVER_KEY "$kunci"
  fi
  # Mode mengikuti awalan kunci supaya tidak salah: SB- = Sandbox, tanpa SB- = Produksi.
  case "$kunci" in SB-*) mode=false ;; *) mode=true ;; esac
  if [ "$(env_ambil MIDTRANS_PRODUCTION)" != "$mode" ]; then
    env_paksa MIDTRANS_PRODUCTION "$mode"
  fi
  # QRIS Acquirer WAJIB: gopay atau "airpay shopee" (samakan dengan yang aktif di Midtrans).
  local acq; acq="$(env_ambil MIDTRANS_QRIS_ACQUIRER)"
  case "$acq" in gopay|"airpay shopee") ;; *) acq="" ;; esac
  if [ -z "$acq" ]; then
    local coba2=0 p
    while [ -z "$acq" ] && [ "$coba2" -lt 3 ]; do
      if [ "$JAWAB_SEMUA" = "1" ] || [ ! -t 0 ]; then break; fi
      printf '  QRIS Acquirer yang aktif di Midtrans (Settings → Payment → QRIS):\n    1) GoPay\n    2) ShopeePay\n  Pilih [1/2]: '
      read -r p || true
      case "$p" in 1) acq="gopay" ;; 2) acq="airpay shopee" ;; *) printf '  Pilih 1 atau 2.\n' ;; esac
      coba2=$((coba2 + 1))
    done
    if [ -z "$acq" ]; then
      acq="gopay"
      ingat "MIDTRANS_QRIS_ACQUIRER belum dipilih → memakai gopay. Ubah di $ENV_FILE bila yang aktif ShopeePay (airpay shopee)."
    fi
  fi
  env_paksa MIDTRANS_QRIS_ACQUIRER "$acq"
  ok "Midtrans siap (MIDTRANS_PRODUCTION=$mode, MIDTRANS_QRIS_ACQUIRER=$acq)"
  ingat "Pasang Notification URL di Midtrans: $(env_ambil PUBLIC_URL)/functions/v1/kyora/webhook/midtrans"
}

wizard_rahasia() {
  info "Rahasia dari layanan lama"
  printf '  Tekan Enter untuk melewati. Boleh diisi belakangan: nano %s lalu ./pasang.sh --skip-build\n\n' "$ENV_FILE"

  firebase_dari_json
  local v
  [ -z "$(env_ambil KYORA_CATALOG_KEY)" ] && { tanya_rahasia v "KYORA_CATALOG_KEY"; env_paksa KYORA_CATALOG_KEY "$v"; }
  [ -z "$(env_ambil DANA_WEBHOOK_SECRET)" ] && { tanya_rahasia v "DANA_WEBHOOK_SECRET (untuk pembayaran otomatis)"; env_paksa DANA_WEBHOOK_SECRET "$v"; }
  [ -z "$(env_ambil FIREBASE_PROJECT_ID)" ] && { tanya v "FIREBASE_PROJECT_ID"; env_paksa FIREBASE_PROJECT_ID "$v"; }
  [ -z "$(env_ambil FIREBASE_CLIENT_EMAIL)" ] && { tanya v "FIREBASE_CLIENT_EMAIL"; env_paksa FIREBASE_CLIENT_EMAIL "$v"; }
  if [ -z "$(env_ambil FIREBASE_PRIVATE_KEY)" ]; then
    tanya v "FIREBASE_PRIVATE_KEY (tempel satu baris, biarkan \\n apa adanya)" ""
    if [ -n "$v" ]; then
      # Kutip tunggal supaya \n tidak diubah shell/compose.
      v="${v#[\"\']}"; v="${v%[\"\']}"
      env_paksa FIREBASE_PRIVATE_KEY "'${v}'"
    fi
  fi

  # Midtrans: Server Key WAJIB (Premium otomatis), mode Sandbox/Produksi ikut ditetapkan.
  midtrans_wajib

  chmod 600 "$ENV_FILE"

  if [ -z "$(env_ambil DANA_WEBHOOK_SECRET)" ]; then
    env_paksa DANA_WEBHOOK_SECRET "$(openssl rand -hex 24)"
    ingat "DANA_WEBHOOK_SECRET dibuat otomatis. Pasang di MacroDroid sebagai header x-device-secret:"
    ingat "lihat dengan:  grep DANA_WEBHOOK_SECRET $ENV_FILE"
  else
    ok "Webhook DANA sudah punya secret"
  fi

  info "Memeriksa kelengkapan .env"
  bash "$DIR_SCRIPT/cek.sh" --env || ingat "Masih ada yang kosong/salah. Instalasi dilanjutkan; jalankan ./pasang.sh lagi untuk mengisinya."
}

# --------------------------------------------------------------- data awal --
teks_pilihan() {
  if [ "$RESTORE_DRIVE" = "1" ]; then
    printf 'Install bersih, restore Google Drive menyusul dari menu Backup'
  elif [ -n "$BACKUP_FILE" ]; then
    printf 'Pulihkan dari backup (%s) + migrasi terbaru' "$(basename "$BACKUP_FILE")"
  else
    printf 'Postgres: baru (0 data) · sqld: baru (0 data)'
  fi
}

validasi_berkas_backup() {
  local f="${1/#\~/$HOME}"
  [ -s "$f" ] || mati "Berkas backup tidak ditemukan atau kosong: $f"
  case "$f" in
    *.zip|*.dump|*.sql.gz|*.sql) ;;
    *) mati "Format backup tidak didukung: $f (pakai .zip, .dump, .sql.gz, atau .sql)" ;;
  esac
  BACKUP_FILE="$(realpath -m -- "$f" 2>/dev/null || printf '%s' "$f")"
  if [[ "$BACKUP_FILE" == *.zip ]] && [ -f "$DIR_SCRIPT/backup.sh" ] && command -v python3 >/dev/null 2>&1; then
    info "Memeriksa berkas backup ZIP"
    bash "$DIR_SCRIPT/backup.sh" --cek "$BACKUP_FILE" || mati "Berkas backup ZIP rusak atau tidak valid: $BACKUP_FILE"
  fi
  ok "Sumber backup siap: $BACKUP_FILE"
}

cari_daftar_backup() { # cetak daftar berkas backup yang ditemukan (terbaru di atas)
  local -a dirs=("$BACKUP_DIR" "$HOME/backup" "$DIR_SCRIPT/backup" "$HOME" "$(pwd)" "/tmp")
  local d f seen="|"
  for d in "${dirs[@]}"; do
    [ -d "$d" ] || continue
    while IFS= read -r f; do
      [ -s "$f" ] || continue
      case "$f" in *kyora-backup-terbaru.zip) continue ;; esac
      local rp; rp="$(realpath -m -- "$f" 2>/dev/null || printf '%s' "$f")"
      case "$seen" in *"|$rp|"*) continue ;; esac
      seen="${seen}${rp}|"
      printf '%s\n' "$rp"
    done < <(ls -1t "$d"/kyora-backup-*.zip "$d"/postgres-*.dump "$d"/postgres-sql-*.sql.gz "$d"/*.zip "$d"/*.dump 2>/dev/null | head -12 || true)
  done | head -12
}

pilih_data() {
  if [ -n "$BACKUP_FILE" ]; then
    validasi_berkas_backup "$BACKUP_FILE"
    return 0
  fi
  if [ "$MODE_BARU" = "1" ] || [ "$JAWAB_SEMUA" = "1" ] || [ ! -t 0 ]; then
    info "Database baru (0 data)"
    ok "Skema + data dasar akan diterapkan dari sql/penuh-basic.sql"
    return 0
  fi

  info "Sumber data awal — pilih cara install"
  printf '  1) Install bersih — database baru (0 data). Untuk server yang benar-benar baru.\n'
  printf '  2) Restore dari berkas lokal (.zip / .dump / .sql.gz / .sql di VPS ini).\n'
  printf '     Data lama kembali seperti semula, untuk pindah server.\n'
  printf '  3) Restore dari Google Drive — server dipasang bersih dulu, lalu login\n'
  printf '     Google Drive dari menu Backup panel server dan restore dari sana.\n\n'
  local j=""
  tanya j "Pilih sumber data (1/2/3)" "1"
  if [ "$j" = "3" ]; then
    RESTORE_DRIVE=1
    ok "Install bersih dulu; restore Google Drive dilakukan sesudah server jalan."
    printf '     Syarat: env KYORA_GOOGLE_DRIVE_CLIENT_SECRET + KYORA_BACKUP_SECRET terisi.\n'
    return 0
  fi
  if [ "$j" != "2" ]; then
    ok "Memulai dengan database baru (0 data)"
    return 0
  fi

  mkdir -p "$BACKUP_DIR" 2>/dev/null || true
  while true; do
    local -a daftar=()
    mapfile -t daftar < <(cari_daftar_backup)
    if [ "${#daftar[@]}" -gt 0 ]; then
      printf '\n  Backup yang terdeteksi di VPS:\n'
      local idx=1
      for b in "${daftar[@]}"; do
        local sz; sz="$(du -h "$b" 2>/dev/null | awk '{print $1}')"
        printf '    %d) %s (%s)\n' "$idx" "$b" "${sz:-?}"
        idx=$((idx + 1))
      done
      printf '    r) Pindai ulang (jika baru saja upload backup ke VPS)\n'
      printf '    0) Ketik lokasi berkas sendiri\n\n'
      local p=""
      tanya p "Pilih nomor backup / r / 0" "1"
      if [ "$p" = "r" ] || [ "$p" = "R" ]; then continue; fi
      if [[ "$p" =~ ^[0-9]+$ ]] && [ "$p" -ge 1 ] && [ "$p" -le "${#daftar[@]}" ]; then
        BACKUP_FILE="${daftar[$((p-1))]}"
        validasi_berkas_backup "$BACKUP_FILE"
        return 0
      fi
    else
      local ip_skrg; ip_skrg="$(alamat_otomatis)"; ip_skrg="${ip_skrg#http://}"
      printf '\n  Belum ada berkas backup terdeteksi di VPS ini.\n'
      printf '  Unggah dulu ke %s/ (contoh dari laptop/VPS lama):\n' "$BACKUP_DIR"
      printf '    scp kyora-backup-*.zip %s@%s:%s/\n\n' "${USER:-root}" "$ip_skrg" "$BACKUP_DIR"
      local aksi_bk=""
      tanya aksi_bk "Ketik 'r' untuk pindai ulang setelah upload, atau masukkan path berkas (Enter = batal/baru)" "r"
      if [ "$aksi_bk" = "r" ] || [ "$aksi_bk" = "R" ]; then continue; fi
      if [ -z "$aksi_bk" ]; then
        ingat "Beralih ke database baru (0 data)."
        return 0
      fi
      validasi_berkas_backup "$aksi_bk"
      return 0
    fi

    local custom=""
    tanya custom "Lokasi berkas backup (.zip / .dump / .sql.gz / .sql, kosong = pindai ulang)" ""
    [ -n "$custom" ] || continue
    validasi_berkas_backup "$custom"
    return 0
  done
}

impor_env_dari_backup() { # bila BACKUP_FILE berupa .zip berisi env.bak, gabung pintar ke .env sebelum wizard
  [ -n "$BACKUP_FILE" ] && [[ "$BACKUP_FILE" == *.zip ]] || return 0
  [ -f "$ENV_FILE" ] || { [ -f "$DIR_SCRIPT/.env.example" ] && cp "$DIR_SCRIPT/.env.example" "$ENV_FILE" && chmod 600 "$ENV_FILE"; }
  command -v python3 >/dev/null 2>&1 || return 0
  local token_app
  token_app=""; [ -f "$DIR_SCRIPT/../app/src/main/kotlin/com/kyora/app/data/Social.kt" ] && token_app=$(grep -o 'CLOUD_API_TOKEN: String = "[^"]*"' "$DIR_SCRIPT/../app/src/main/kotlin/com/kyora/app/data/Social.kt" 2>/dev/null | cut -d'"' -f2 || true)
  ZF="$BACKUP_FILE" DST="$ENV_FILE" TOKEN_APP="$token_app" python3 -I - <<'PY' || return 0
import os, re, zipfile

zf = os.environ["ZF"]
dst = os.environ["DST"]
token_app = os.environ.get("TOKEN_APP", "").strip()

with zipfile.ZipFile(zf, "r") as z:
    if "env.bak" not in z.namelist():
        raise SystemExit(0)
    raw = z.read("env.bak").decode("utf-8", errors="replace")

# Simpan salinan referensi .env lama
ref = dst + ".dari-backup"
with open(ref, "w", encoding="utf-8") as fh:
    fh.write(raw)
os.chmod(ref, 0o600)

HOST_KEYS = {
    "PUBLIC_URL",
    "DOMAIN",
    "POSTGRES_PASSWORD",
    "AUTHENTICATOR_PASSWORD",
    "KYORA_API_TOKEN",
}

src = {}
for line in raw.splitlines():
    s = line.strip()
    if not s or s.startswith("#") or "=" not in s:
        continue
    k, v = s.split("=", 1)
    k = k.strip()
    if re.match(r"^[A-Z_][A-Z0-9_]*$", k) and v.strip():
        src[k] = v

lines = open(dst, "r", encoding="utf-8", errors="replace").read().splitlines() if os.path.isfile(dst) else []
updates = {k: v for k, v in src.items() if k not in HOST_KEYS}
# Pindah repo/server di alamat yang sama: domain HTTPS lama jangan dibuang
# demi IP otomatis. Hanya dipakai bila backup memang punya domain https.
if src.get("PUBLIC_URL", "").startswith("https://") and src.get("DOMAIN") not in ("", ":80"):
    updates["PUBLIC_URL"] = src["PUBLIC_URL"]
    updates["DOMAIN"] = src["DOMAIN"]
    print(f"  ok Alamat lama dipertahankan dari backup: {src['PUBLIC_URL']}")
if token_app:
    updates["KYORA_API_TOKEN"] = token_app
elif not dict(l.split("=", 1) for l in lines if re.match(r"^KYORA_API_TOKEN=.+", l)) and src.get("KYORA_API_TOKEN"):
    updates["KYORA_API_TOKEN"] = src["KYORA_API_TOKEN"]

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

tmp = dst + ".import.tmp"
with open(tmp, "w", encoding="utf-8") as fh:
    fh.write("\n".join(out) + "\n")
os.chmod(tmp, 0o600)
os.replace(tmp, dst)
print(f"  ok .env digabung pintar dari backup ZIP ({len(updates)} variabel: JWT, Firebase, Midtrans, Katalog, dll.)")
PY
}

pulihkan_data() {
  dc up -d db
  tunggu_service db
  if [ -n "$BACKUP_FILE" ]; then
    ok "Backup $(basename "$BACKUP_FILE") akan dipulihkan pada langkah berikutnya."
    return 0
  fi
  local ada=""
  ada=$(dc exec -T db psql -U postgres -d postgres -Atc \
    "SELECT 1 FROM public.users LIMIT 1" 2>/dev/null || true)
  if [ "$ada" = "1" ]; then
    ok "Database sudah berisi data — dibiarkan apa adanya (tidak dihapus)."
  else
    ok "Database kosong: skema dasar akan diterapkan di langkah berikutnya."
  fi
}

# ================================================================ Alat sqld ===
# Hanya cadangan sqld yang tersisa. Pemulihan/import dari sumber luar atau berkas .db
# sudah dihapus; gunakan sql/ untuk database baru atau --backup untuk backup Kyora.
sqld_perintah() {
  docker_ada || mati "Docker belum terpasang. Jalankan ./pasang.sh dulu."
  deteksi_sudo_docker || mati "Docker tidak bisa dijalankan. Cek: sudo systemctl status docker"
  case "${1:-}" in
    cadangan)
      BACKUP_DIR="$BACKUP_DIR" bash "$DIR_SCRIPT/backup.sh" --sqld-saja
      ;;
    *) mati "Pakai: ./pasang.sh sqld cadangan" ;;
  esac
}

# ================================================================ 5. jalan =====
tunggu_service() { # tunggu_service NAMA [detik]
  local nama="$1" batas="${2:-180}" i=0 status=""
  info "Menunggu service '$nama' sehat"
  while [ "$i" -lt "$batas" ]; do
    status=$(dk inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' \
      "$(dk compose ps -q "$nama" 2>/dev/null | head -n1)" 2>/dev/null || echo "")
    case "$status" in
      healthy|running) ok "Service '$nama' $status"; return 0 ;;
    esac
    i=$((i+3)); sleep 3
    printf '.'
  done
  echo
  gagal "Service '$nama' tidak sehat setelah ${batas}s. 40 baris log terakhir:"
  dk compose logs --tail=40 "$nama" 2>&1 | sed 's/^/    /'
  mati "Perbaiki penyebab di atas lalu jalankan ulang ./pasang.sh"
}

nyalakan() {
  info "Menyalakan database dan lapisan data"
  dc up -d db
  tunggu_service db

  local daftar
  daftar=$(dc config --services 2>/dev/null || true)

  if [ -n "$BACKUP_FILE" ]; then
    # Pastikan sqld menyala lebih dulu bila backup adalah ZIP (berisi sqld.jsonl).
    if [[ "$BACKUP_FILE" == *.zip ]] && printf '%s\n' "$daftar" | grep -qx sqld; then
      dc up -d sqld
    fi
    info "Memulihkan backup ($(basename "$BACKUP_FILE")) + menerapkan migrasi terbaru"
    DARI_PASANG=1 YA=1 bash "$DIR_SCRIPT/pulihkan.sh" --tanpa-cadangan --env-mode simpan "$BACKUP_FILE" \
      || mati "Pemulihan backup gagal. Baca pesan di atas; tidak ada data lama yang dihapus."
    ok "Backup berhasil dipulihkan & disesuaikan ke skema terbaru"
  else
    info "Menerapkan skema database"
    local sudah_skema
    sudah_skema=$(dc exec -T db psql -U postgres -d postgres -Atc "SELECT to_regclass('public.users')" 2>/dev/null || true)
    if [ -z "$sudah_skema" ] && [ -f "$DIR_SCRIPT/../sql/penuh-basic.sql" ]; then
      info "Database kosong: menerapkan sql/penuh-basic.sql (skema + data dasar)"
      dc exec -T db psql -U postgres -d postgres -X -q -v ON_ERROR_STOP=1 -1 \
        < "$DIR_SCRIPT/../sql/penuh-basic.sql" \
        || mati "sql/penuh-basic.sql gagal diterapkan. Baca pesan di atas; tidak ada data yang dihapus."
      ck=$(sha256sum "$DIR_SCRIPT/../sql/penuh-basic.sql" | awk '{print $1}')
      dc exec -T db psql -U postgres -d postgres -X -q -v ON_ERROR_STOP=1 \
        -v nama=penuh-basic.sql -v ck="$ck" <<'SQL' >/dev/null
INSERT INTO public.skema_terpasang (nama, checksum, keterangan)
VALUES (:'nama', :'ck', 'diterapkan pasang.sh')
ON CONFLICT (nama) DO UPDATE SET checksum = EXCLUDED.checksum, keterangan = EXCLUDED.keterangan, diterapkan_pada = now();
SQL
      ok "Skema basic siap"
    fi
    # Jalankan migrasi.sh selalu agar instalasi baru pun mendapat semua migrasi terbaru.
    bash "$DIR_SCRIPT/migrasi.sh" || mati "Skema gagal diterapkan. Baca pesan di atas; cadangan ada di ~/backup."
  fi

  for s in sqld postgrest; do
    if printf '%s\n' "$daftar" | grep -qx "$s"; then dc up -d "$s"; fi
  done

  info "Membangun dan menyalakan backend Kyora"
  if [ "$LEWATI_BUILD" = "1" ]; then
    dc up -d
  else
    dc up -d --build
  fi
  dc restart caddy >/dev/null 2>&1 || true   # Caddyfile dibaca ulang

  for s in kyora postgrest sqld caddy; do
    if printf '%s\n' "$daftar" | grep -qx "$s"; then tunggu_service "$s" 180; fi
  done
}

cek_katalog() { # daftar anime benar-benar bisa diambil?
  local kode
  kode=$(curl -s -o /dev/null -w '%{http_code}' --max-time 20 -H "x-kyora-token: $2" "$1/anime/genres" 2>/dev/null || true)
  case "$kode" in
    200) ok "Katalog anime terbaca" ;;
    503) ingat "Katalog mati: KYORA_CATALOG_KEY kosong." ;;
    401|403) ingat "Katalog ditolak penyedia: KYORA_CATALOG_KEY salah. Perbaiki di $ENV_FILE." ;;
    *) ingat "Katalog belum bisa dicek (kode ${kode:-000})." ;;
  esac
}

tes_health() { # tes_health BASE_URL TOKEN DETIK → 0 bila /health menjawab 200
  local base="${1%/}" token="$2" batas="${3:-60}" i=0 kode="000"
  while [ "$i" -lt "$batas" ]; do
    kode=$(curl -s -o /tmp/kyora-health.$$ -w '%{http_code}' --max-time 8 \
      -H "x-kyora-token: $token" "$base/health" 2>/dev/null || echo 000)
    if [ "$kode" = "200" ]; then return 0; fi
    i=$((i+5)); sleep 5; printf '.'
  done
  echo
  KODE_TERAKHIR="$kode"
  return 1
}

cek_sehat() { # dites lewat alamat lokal: tidak bergantung pada IP publik / DNS
  local token kode="" lokal="http://127.0.0.1" pub
  token="$(env_ambil KYORA_API_TOKEN)"
  pub="$(env_ambil PUBLIC_URL)"
  # Caddy dengan domain HTTPS tidak melayani Host 127.0.0.1 → tes lewat alamat domainnya.
  case "$pub" in https://*) lokal="${pub%/}" ;; esac
  info "Menguji endpoint kesehatan: $lokal/health"
  if tes_health "$lokal" "$token" 60; then
    ok "Backend menjawab 200"
    cek_katalog "$lokal" "$token"
    printf '    %s\n' "$(head -c 300 /tmp/kyora-health.$$ 2>/dev/null || true)"
    rm -f /tmp/kyora-health.$$
    return 0
  fi
  rm -f /tmp/kyora-health.$$
  kode="${KODE_TERAKHIR:-000}"
  gagal "Backend belum menjawab (kode terakhir: $kode)"
  dk compose logs --tail=40 kyora 2>&1 | sed 's/^/    /' || true
  mati "Cek log di atas. Sering karena secret Firebase/DANA belum diisi."
}

# ============================================================ 5b. alamat final ===
normalisasi_alamat() { # "api.x.com" → https://api.x.com ; "1.2.3.4" → http://1.2.3.4
  local a="${1//[[:space:]]/}"
  a="${a%/}"
  case "$a" in
    http://*|https://*) printf '%s' "$a" ;;
    "") printf '' ;;
    *) if [[ "$a" =~ ^[0-9]+(\.[0-9]+){3}(:[0-9]+)?$ ]]; then printf 'http://%s' "$a"; else printf 'https://%s' "$a"; fi ;;
  esac
}

terapkan_alamat() { # terapkan_alamat ALAMAT → tulis .env, nyalakan ulang kyora+caddy
  local alamat="$1" dom
  case "$alamat" in
    https://*) dom="${alamat#https://}"; dom="${dom%%/*}" ;;
    *)         dom=":80" ;;
  esac
  env_paksa PUBLIC_URL "$alamat"
  env_paksa DOMAIN "$dom"
  info "Menerapkan alamat baru (kyora + caddy dinyalakan ulang)"
  dc up -d kyora caddy
  tunggu_service kyora 120
}

atur_alamat() { # ditanya SETELAH backend jalan
  local lama baru="" token
  lama="$(env_ambil PUBLIC_URL)"; lama="${lama%/}"
  token="$(env_ambil KYORA_API_TOKEN)"

  if [ -n "$DOMAIN" ]; then
    baru="$(normalisasi_alamat "$DOMAIN")"
  elif [ "$JAWAB_SEMUA" != "1" ] && [ -t 0 ]; then
    printf '\n  Backend sudah jalan di %s%s%s\n' "$C_TEBAL" "$lama" "$C_MATI"
    printf '  Mau pakai alamat lain? Masukkan http:// atau https:// (mis. https://api.domainkamu.com).\n'
    printf '  HTTPS otomatis dari Caddy bila memakai domain yang sudah mengarah ke VPS ini.\n'
    tanya baru "Alamat baru (Enter = tetap $lama)" ""
    baru="$(normalisasi_alamat "$baru")"
  fi

  if [ -z "$baru" ] || [ "$baru" = "$lama" ]; then
    ok "Alamat tetap: $lama"
    return 0
  fi
  case "$baru" in http://*|https://*) ;; *) ingat "Alamat tidak valid, dilewati: $baru"; return 0 ;; esac

  # Peringatan DNS bila memakai domain HTTPS
  case "$baru" in
    https://*)
      local host ip_vps ip_dns
      host="${baru#https://}"; host="${host%%/*}"; host="${host%%:*}"
      ip_vps="$(curl -4 -fsS --max-time 8 https://api.ipify.org 2>/dev/null || true)"
      ip_dns="$(getent ahostsv4 "$host" 2>/dev/null | awk 'NR==1{print $1}' || true)"
      if [ -z "$ip_dns" ]; then
        ingat "Domain $host belum punya DNS A record. Sertifikat HTTPS akan gagal sampai DNS mengarah ke VPS ini."
      elif [ -n "$ip_vps" ] && [ "$ip_dns" != "$ip_vps" ]; then
        ingat "DNS $host → $ip_dns, sedangkan IP VPS ini $ip_vps. Sertifikat HTTPS bisa gagal."
      elif [ -z "$ip_vps" ]; then
        ingat "DNS $host → $ip_dns (IP publik VPS ini tidak bisa dicek; pastikan sama)."
      else
        ok "DNS $host sudah mengarah ke VPS ini ($ip_dns)"
      fi
      if [ "$JAWAB_SEMUA" != "1" ] && [ -t 0 ] && [ -z "$DOMAIN" ]; then
        local lanjut=""
        tanya lanjut "Tetap terapkan $baru? (Y/n)" "Y"
        case "$lanjut" in n|N|tidak|Tidak) ok "Alamat tetap: $lama"; return 0 ;; esac
      fi
      ;;
  esac

  local dom_lama; dom_lama="$(env_ambil DOMAIN)"
  terapkan_alamat "$baru"

  info "Menguji alamat baru: $baru/health (HTTPS bisa butuh sampai 1-2 menit untuk sertifikat)"
  local batas=30; case "$baru" in https://*) batas=120 ;; esac
  if tes_health "$baru" "$token" "$batas"; then
    rm -f /tmp/kyora-health.$$
    ok "Alamat baru menjawab 200: $baru"
    return 0
  fi
  rm -f /tmp/kyora-health.$$
  gagal "Alamat baru belum menjawab (kode ${KODE_TERAKHIR:-000}). Mengembalikan ke alamat sebelumnya supaya backend tetap bisa dipakai."
  env_paksa PUBLIC_URL "$lama"
  env_paksa DOMAIN "${dom_lama:-:80}"
  dc up -d kyora caddy
  tunggu_service kyora 120
  ingat "Alamat kembali ke $lama. Perbaiki DNS/port 80+443 lalu ulangi: ./pasang.sh --domain $baru"
}

# ================================================================ 6. backup ===
pasang_cron() {
  [ "$PASANG_CRON" = "1" ] || { ingat "Backup harian & penjaga sqld tidak dipasang (--no-cron)."; return 0; }
  command -v crontab >/dev/null 2>&1 || {
    ingat "crontab tidak tersedia — lewati backup otomatis. Pasang paket cron lalu jalankan ./pasang.sh"
    return 0
  }

  local skrip="$DIR_SCRIPT/backup.sh"
  [ -f "$skrip" ] || { ingat "backup.sh tidak ditemukan — lewati backup otomatis."; return 0; }
  chmod +x "$skrip" 2>/dev/null || true
  local log_dir="$BACKUP_DIR"
  mkdir -p "$log_dir" 2>/dev/null || true

  local baris="15 3 * * * cd $DIR_SCRIPT && BACKUP_DIR=$log_dir /usr/bin/env bash $skrip --otomatis >> $log_dir/cron.log 2>&1"
  local isi
  isi=$(crontab -l 2>/dev/null || true)
  # Pindah folder/repo (mis. ~/Kyora → ~/Kyora-v2): buang entri backup/penjaga
  # sqld dari path lama supaya tidak dobel / gagal diam-diam tiap malam.
  local bersih
  bersih=$(printf '%s\n' "$isi" | grep -vE '/vps/(backup|sehat-sqld)\.sh' || true)
  if [ "$bersih" != "$isi" ]; then
    printf '%s\n' "$bersih" | sed '/^$/d' | crontab - || true
    ingat "Entri crontab backup/penjaga sqld dari folder lama dibersihkan (diganti path repo ini)."
    isi=$(crontab -l 2>/dev/null || true)
  fi
  if printf '%s\n' "$isi" | grep -Fq "$skrip"; then
    ok "Backup harian sudah terjadwal sebelumnya"
  else
    { printf '%s\n' "$isi" | sed '/^$/d'; printf '%s\n' "$baris"; } | crontab -
    ok "Backup pintar harian dipasang (03:15 setiap hari) → $log_dir/cron.log"
  fi

  # Pasang juga penjaga sqld (sehat-sqld.sh) tiap 5 menit agar write-lock sqld tidak membuat chat macet.
  local sqld_skrip="$DIR_SCRIPT/sehat-sqld.sh"
  if [ -f "$sqld_skrip" ]; then
    chmod +x "$sqld_skrip" 2>/dev/null || true
    isi=$(crontab -l 2>/dev/null || true)
    if printf '%s\n' "$isi" | grep -Fq "$sqld_skrip"; then
      ok "Penjaga sqld sudah terjadwal sebelumnya"
    else
      local baris_sqld="*/5 * * * * cd $DIR_SCRIPT && /usr/bin/env bash $sqld_skrip >/dev/null 2>&1"
      { printf '%s\n' "$isi" | sed '/^$/d'; printf '%s\n' "$baris_sqld"; } | crontab -
      ok "Penjaga sqld dipasang (cek tiap 5 menit)"
    fi
  fi

  # verifikasi benar-benar terpasang
  if crontab -l 2>/dev/null | grep -Fq "$skrip"; then
    ok "Entri crontab terverifikasi"
  else
    ingat "Entri crontab tidak terbaca kembali — periksa manual dengan: crontab -l"
  fi
}

# =============================================================== 7. ringkasan ==
ringkasan() {
  local url token service
  url="$(env_ambil PUBLIC_URL)"; url="${url%/}"
  token="$(env_ambil KYORA_API_TOKEN)"
  service=$(dc config --services 2>/dev/null | tr '\n' ' ' || true)

  printf '\n%s╔══════════════════════════════════════════════════════════╗%s\n' "$C_HIJAU" "$C_MATI"
  printf '%s║           Backend Kyora sudah berjalan di VPS            ║%s\n' "$C_HIJAU" "$C_MATI"
  printf '%s╚══════════════════════════════════════════════════════════╝%s\n\n' "$C_HIJAU" "$C_MATI"

  printf '%sAlamat backend%s     : %s\n' "$C_TEBAL" "$C_MATI" "$url"
  printf '%sEndpoint APK%s       : %s/functions/v1/kyora\n' "$C_TEBAL" "$C_MATI" "$url"
  printf '%sBerkas rahasia%s     : %s  (mode 600)\n' "$C_TEBAL" "$C_MATI" "$ENV_FILE"
  printf '%sDatabase%s           : %s\n' "$C_TEBAL" "$C_MATI" "$(teks_pilihan)"
  printf '%sService%s            : %s\n' "$C_TEBAL" "$C_MATI" "${service:-tidak terdeteksi}"
  printf '%sBackup harian%s      : %s/cron.log\n\n' "$C_TEBAL" "$C_MATI" "$BACKUP_DIR"

  printf '%sUji cepat (salin apa adanya):%s\n' "$C_TEBAL" "$C_MATI"
  printf '  curl -i %s/health -H "x-kyora-token: %s"\n' "$url" "$token"
  printf '  cd %s && docker compose ps\n' "$DIR_SCRIPT"
  printf '  cd %s && docker compose logs -f kyora\n' "$DIR_SCRIPT"
  printf '  cd %s && ./panel.sh        # dashboard real-time + ganti IP/domain + backup\n\n' "$DIR_SCRIPT"

  printf '%sLangkah tersisa di sisi kamu:%s\n' "$C_TEBAL" "$C_MATI"
  step=1
  if [ "$RESTORE_DRIVE" = "1" ]; then
    printf '  %d. RESTORE GOOGLE DRIVE: di VPS jalankan ./start.sh --backup-drive,\n' "$step"; step=$((step+1))
    printf '     pilih Login Google Drive, buka URL-nya di HP/browser, izinkan,\n'
    printf '     tempel kode callback ke terminal, lalu Restore → Dari Google Drive.\n'
    printf '     (Login dari aplikasi Kyora juga bisa.)\n'
  fi
  if [ -z "$(env_ambil DANA_WEBHOOK_SECRET)" ]; then
    printf '  %d. Isi DANA_WEBHOOK_SECRET di .env — tanpa ini pembayaran otomatis menolak notifikasi.\n' "$step"; step=$((step+1))
  fi
  printf '  %d. Arahkan Notification URL Midtrans ke: %s/functions/v1/kyora/webhook/midtrans\n' "$step" "$url"; step=$((step+1))
  printf '  %d. Arahkan webhook DANA ke: %s/functions/v1/kyora/webhook/dana\n' "$step" "$url"; step=$((step+1))
  printf '  %d. Sambungkan APK: GitHub → Settings → Secrets and variables → Actions → Variables\n' "$step"; step=$((step+1))
  printf '     buat KYORA_BACKEND_URL = %s/functions/v1/kyora\n' "$url"
  printf '     lalu Actions → Build App → Run workflow → pilih branch main.\n'
  case "$url" in
    https://*) printf '\n' ;;
    *) printf '  %d. Bila punya domain + HTTPS: ./pasang.sh --domain https://api.domainkamu.com\n\n' "$step" ;;
  esac

  ingat "Port 5432 (Postgres) dan 8080 (sqld) sengaja tidak dibuka ke internet."
}

# ===================================================================== utama ==
utama() {
  banner
  cd "$DIR_SCRIPT"   # docker compose harus dijalankan dari folder vps/
  cek_prasyarat
  pasang_docker
  pilih_data             # pilih database baru (0 data) ATAU pulihkan dari backup lama/baru
  impor_env_dari_backup  # DULU: .env dari ZIP (token/JWT/domain) sebelum cek kunci wajib
  siapkan_env            # alamat otomatis (IP VPS) + password DB baru
  wizard_rahasia
  pulihkan_data          # cek status database
  nyalakan               # pulihkan backup ATAU terapkan sql/penuh-basic.sql + migrasi + build
  cek_sehat
  atur_alamat            # baru di sini ditanya http/https final
  pasang_cron
  ringkasan
}

trap 'kode=$?; [ "$kode" -ne 0 ] && gagal "Gagal pada baris ${LINENO} (kode $kode)." || true' ERR

if [ "$SUBPERINTAH" = "sqld" ]; then
  cd "$DIR_SCRIPT"
  sqld_perintah "${ARGS_SQLD[@]:-}"
  exit 0
fi
utama "$@"
