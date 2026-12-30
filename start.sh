#!/usr/bin/env bash
# =============================================================================
#  Kyora — SATU perintah untuk pasang dan kelola server
#
#      ./start.sh
#
#  • Belum terpasang → muncul formulir pemasangan (menu panah seperti panel):
#    pilih sumber data (install bersih, restore berkas lokal, atau restore
#    Google Drive), alamat,
#    isi .env (otomatis terisi bila pakai backup ZIP), lalu pasang otomatis.
#  • Sudah terpasang → langsung membuka panel kelola (Pengguna, VIP & Gift, Clan,
#    Aplikasi, Server, Database & Backup, Setelan).
#
#  Pilihan:
#      ./start.sh --pasang               paksa tampilkan formulir pemasangan
#      ./start.sh --backup /path/bk.zip  pasang + pulihkan backup lama/baru (pindah server)
#      ./start.sh --help
#      ./start.sh --sekali               (terpasang) cetak status lalu selesai
#  Pilihan lain diteruskan ke panel.sh.
#
#  Limit gift & klaim bisa diatur langsung ke .env (ditulis aman, idempoten):
#      ./start.sh --jam-reset 6 --jendela-gift 7 \
#                 --klaim-hari 30 --premium-maks-hari 30
#      ./start.sh --limit-bawaan      tulis SEMUA nilai bawaan yang belum ada di .env
#  Nilai bawaan ditulis otomatis saat memasang dan saat ./start.sh dijalankan pada
#  server yang sudah terpasang — jadi tidak perlu menyebut flag satu per satu.
#  Nilai Panel (app_settings) selalu menang atas .env; .env menang atas bawaan kode.
#
#  Memperbarui server dari GitHub (aman untuk .env yang tidak di-commit):
#      ./start.sh --update      alur tunggal vps/perbarui.sh TANPA backup:
#                               pull, migrasi, build, reload, verifikasi sehat.
#
#  Kesehatan sqld (chat/komentar/gift error 429 "Timed out while opening database connection"):
#      ./start.sh --sehat-sqld   periksa tulis ke sqld; nyalakan ulang bila macet
#
#  Batas gift & klaim:
#      ./start.sh --limit        langsung buka menu Limit & reset (tanpa lewat menu utama)
#
#  Gift Kyrstal (server sudah terpasang):
#      ./start.sh --kyrstal              buka menu gift Kyrstal
#      ./start.sh --kyrstal 12345 500    kirim 500 Kyrstal ke ID publik 12345 (tetap konfirmasi)
#
#  Backup (yang penting saja, bukan full):
#      ./start.sh --backup-drive         menu Backup: ke lokal / ke Google Drive / restore
#                                        (login Google dari aplikasi, bukan dari CLI)
#
#  Limit stiker & foto chat (ditulis ke .env, backend dinyalakan ulang):
#      ./start.sh --stiker-maks 30 --foto-harian 10
#      stiker maks per akun (URL di server) · foto chat maks per akun per hari (reset 00.00 WIB)
#
#  Migrasi database dijalankan otomatis oleh ./start.sh (pasang & --update) lewat vps/migrasi.sh,
#  termasuk 20270207 (clan buatan staf dikunci Level 1: XP/level direset, kapasitas anggota
#  tidak turun) dan perbaikan skema media GIF/MP4 yang berjalan saat backend menyala ulang.
#
#  Cek versi: ./start.sh --versi  (commit yang dipakai + berkas yang masih diubah lokal)
#
#  Pindah repo (mis. Kyora → Kyora-v2) di VPS yang sama:
#      1. Backup dulu (panel → Database & Backup → Backup ke lokal), berkas di ~/backup
#         (di luar repo — jangan hapus folder itu).
#      2. cd ~/Kyora/vps && docker compose down        (tanpa -v dulu = rollback aman)
#      3. rm -rf ~/Kyora                                (~/backup tidak ikut terhapus)
#      4. git clone https://github.com/Gxyenn/Kyora-v2.git && cd Kyora-v2
#      5. ./start.sh --backup ~/backup/kyora-backup-<waktu>.zip
#      Sesudahnya update cukup: ./start.sh --update   (git pull repo ini + migrasi + build)
# =============================================================================
set -o pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
VPS="$ROOT/vps"
ENV_FILE="$VPS/.env"
[ -d "$VPS" ] || { echo "Folder vps/ tidak ditemukan di $ROOT. Jalankan dari repo Kyora (branch main)." >&2; exit 1; }

if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  C_HIJAU=$'\033[32m'; C_KUNING=$'\033[33m'; C_MERAH=$'\033[31m'; C_BIRU=$'\033[36m'
  C_TEBAL=$'\033[1m';  C_REDUP=$'\033[2m';   C_MATI=$'\033[0m'
else
  C_HIJAU=""; C_KUNING=""; C_MERAH=""; C_BIRU=""; C_TEBAL=""; C_REDUP=""; C_MATI=""
fi

[ -f "$VPS/penjelasan.sh" ] && . "$VPS/penjelasan.sh"

bantuan() { sed -n '2,/^# =====/p' "${BASH_SOURCE[0]}" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0; }

# ------------------------------------------------------------------ utilitas --
env_ambil() { # env_ambil KUNCI
  [ -f "$ENV_FILE" ] || return 0
  grep -E "^$1=" "$ENV_FILE" 2>/dev/null | head -n1 | cut -d= -f2- | tr -d "\"'" || true
}

env_paksa() { # env_paksa KUNCI NILAI → timpa/tambah; nilai kosong diabaikan
  local k="$1" v="$2" tmp
  [ -z "$v" ] && return 0
  tmp=$(mktemp "$ENV_FILE.XXXXXX") || return 1
  K="$k" V="$v" awk '
    BEGIN { k = ENVIRON["K"]; v = ENVIRON["V"] }
    index($0, k "=") == 1 || index($0, "# " k "=") == 1 { if (!ada) print k "=" v; ada = 1; next }
    { print }
    END { if (!ada) print k "=" v }
  ' "$ENV_FILE" > "$tmp" && chmod 600 "$tmp" && mv "$tmp" "$ENV_FILE"
}

DOCKER_SUDO=""
siapkan_docker() {
  command -v docker >/dev/null 2>&1 || return 1
  if docker info >/dev/null 2>&1; then DOCKER_SUDO=""
  elif sudo docker info >/dev/null 2>&1; then DOCKER_SUDO="sudo"
  else return 1; fi
}
dk() { if [ -n "$DOCKER_SUDO" ]; then sudo docker "$@"; else docker "$@"; fi; }

# ------------------------------------------------------------- limit & reset ---
# Angka limit disimpan sebagai variabel .env (KYORA_*). Panel (app_settings) tetap menang,
# lalu env, lalu bawaan kode. env_paksa hanya mengubah baris kuncinya sendiri — baris lain utuh.
LIM_JAM_RESET=""; LIM_JENDELA_GIFT=""
LIM_PREMIUM_MAKS_HARI=""
LIM_KLAIM_HARI=""
LIM_STIKER_MAKS=""; LIM_FOTO_HARIAN=""
ADA_LIMIT=0

# Bawaan limit — sama dengan bawaan backend (backend/server/index.ts). Dipakai bila .env
# belum punya kuncinya, supaya setelan limit benar-benar ada di start.sh / .env.
BAWAAN_JAM_RESET=6            # jam reset semua jendela limit (0–23 WIB)
BAWAAN_JENDELA_GIFT=7         # panjang jendela limit gift (hari) — selaras Wibuku
BAWAAN_KLAIM_HARI=30          # maks hari diterima per jendela klaim
BAWAAN_PREMIUM_MAKS_HARI=30   # klaim/gift ditutup bila sisa VIP ≥ N hari (0 = nonaktif)
BAWAAN_STIKER_MAKS=30         # maks stiker per akun (URL disimpan di server)
BAWAAN_FOTO_HARIAN=10         # maks foto chat per akun per hari (reset 00.00 WIB)
POLA_LIMIT='^KYORA_(JAM_RESET|GIFT_JENDELA_HARI|PREMIUM_MAKS_HARI|KLAIM_HARI|STIKER_MAKS|FOTO_HARIAN)='

cek_kisaran() { # cek_kisaran NAMA NILAI MIN MAKS  (kosong = tidak diubah)
  [ -z "$2" ] && return 0
  case "$2" in *[!0-9]*) echo "  $1: '$2' bukan angka." >&2; return 1 ;; esac
  [ "$2" -ge "$3" ] && [ "$2" -le "$4" ] || {
    echo "  $1: $2 di luar rentang $3–$4." >&2; return 1; }
}

simpan_limit() {
  [ -f "$ENV_FILE" ] || { cp "$VPS/.env.example" "$ENV_FILE" && chmod 600 "$ENV_FILE"; } || return 1
  cek_kisaran "--jam-reset" "$LIM_JAM_RESET" 0 23 || return 1
  cek_kisaran "--jendela-gift" "$LIM_JENDELA_GIFT" 1 30 || return 1
  cek_kisaran "--premium-maks-hari" "$LIM_PREMIUM_MAKS_HARI" 0 3650 || return 1
  cek_kisaran "--klaim-hari" "$LIM_KLAIM_HARI" 1 365 || return 1
  cek_kisaran "--stiker-maks" "$LIM_STIKER_MAKS" 1 500 || return 1
  cek_kisaran "--foto-harian" "$LIM_FOTO_HARIAN" 1 1000 || return 1
  env_paksa KYORA_JAM_RESET "$LIM_JAM_RESET"
  env_paksa KYORA_GIFT_JENDELA_HARI "$LIM_JENDELA_GIFT"
  env_paksa KYORA_PREMIUM_MAKS_HARI "$LIM_PREMIUM_MAKS_HARI"
  env_paksa KYORA_KLAIM_HARI "$LIM_KLAIM_HARI"
  env_paksa KYORA_STIKER_MAKS "$LIM_STIKER_MAKS"
  env_paksa KYORA_FOTO_HARIAN "$LIM_FOTO_HARIAN"
  echo "  Tersimpan di $ENV_FILE:"
  grep -E "$POLA_LIMIT" "$ENV_FILE" | sed 's/^/    /'
  if terpasang; then
    echo "  Menyalakan ulang backend supaya nilai baru terbaca…"
    ( cd "$VPS" && dk compose up -d kyora >/dev/null 2>&1 ) && echo "  Backend dinyalakan ulang." \
      || echo "  Peringatan: backend gagal dinyalakan ulang; cek cd vps && sudo docker compose ps"
  else
    echo "  Server belum terpasang; nilai dipakai saat ./start.sh memasang."
  fi
  echo "  Catatan: angka yang diubah dari Panel (VIP & Gift → Pengaturan → Limit & reset) menang atas .env."
}

# Tulis nilai bawaan limit ke .env hanya untuk kunci yang BELUM ada. Idempoten: nilai yang
# sudah diisi (dari panel, dari flag, atau hasil edit manual) tidak pernah ditimpa.
tulis_limit_bawaan() {
  [ -f "$ENV_FILE" ] || return 0
  local jumlah=0
  pasang_bawaan() { # pasang_bawaan KUNCI BAWAAN
    [ -z "$1" ] && return 0
    [ -n "$(env_ambil "$1")" ] && return 0
    env_paksa "$1" "$2" && jumlah=$((jumlah + 1))
  }
  pasang_bawaan KYORA_JAM_RESET                 "$BAWAAN_JAM_RESET"
  pasang_bawaan KYORA_GIFT_JENDELA_HARI         "$BAWAAN_JENDELA_GIFT"
  pasang_bawaan KYORA_KLAIM_HARI                "$BAWAAN_KLAIM_HARI"
  pasang_bawaan KYORA_PREMIUM_MAKS_HARI         "$BAWAAN_PREMIUM_MAKS_HARI"
  pasang_bawaan KYORA_STIKER_MAKS               "$BAWAAN_STIKER_MAKS"
  pasang_bawaan KYORA_FOTO_HARIAN               "$BAWAAN_FOTO_HARIAN"
  if [ "$jumlah" -gt 0 ]; then
    echo "  Limit gift, klaim, stiker & foto: $jumlah nilai bawaan ditulis ke $ENV_FILE."
    echo "  Ubah kapan saja: ./start.sh --klaim-hari 30 --stiker-maks 30 --foto-harian 10 (lihat --help)."
  fi
  return 0
}

# Tampilkan versi checkout ini. Berguna saat perubahan tidak muncul setelah git pull:
# berkas yang masih diubah lokal akan MENUTUPI berkas dari repo, jadi perubahannya tidak terlihat.
versi() {
  cd "$ROOT" || return 1
  echo "  Folder  : $ROOT"
  if ! command -v git >/dev/null 2>&1; then echo "  git tidak ditemukan."; return 1; fi
  echo "  Commit  : $(git log -1 --format='%h %s' 2>/dev/null || echo '-') (branch $(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo '-'))"
  local ubah
  ubah="$(git status --porcelain --untracked-files=no 2>/dev/null)"
  if [ -z "$ubah" ]; then
    echo "  Berkas  : bersih (sama dengan commit di atas)"
  else
    echo "  Berkas  : ada perubahan lokal yang MENUTUPI versi repo:"
    printf '%s\n' "$ubah" | sed 's/^/            /'
    echo "  Perubahan di atas tidak akan hilang karena git pull, tapi juga membuat perbaikan"
    echo "  dari repo tidak terlihat. Simpan dulu: git stash push -m cadangan"
  fi
  echo "  panel.sh: $( [ -f "$VPS/panel.sh" ] && { git diff --quiet HEAD -- vps/panel.sh 2>/dev/null && echo 'sama dengan repo' || echo 'BERBEDA dari repo (diubah lokal)'; } || echo 'tidak ada')"
}

# Perbarui backend: SATU alur bersama di vps/perbarui.sh (dipakai juga panel),
# TANPA backup: pull -> migrasi -> build -> reload -> verifikasi sehat.
# Gagal = backend lama tetap jalan.
perbarui() {
  [ -f "$VPS/perbarui.sh" ] || { echo "  vps/perbarui.sh tidak ditemukan." >&2; return 1; }
  bash "$VPS/perbarui.sh" && tulis_limit_bawaan
}

terpasang() { # .env lengkap DAN container kyora sudah ada
  [ -n "$(env_ambil PUBLIC_URL)" ] && [ -n "$(env_ambil POSTGRES_PASSWORD)" ] || return 1
  siapkan_docker || return 1
  ( cd "$VPS" && dk compose ps -a -q kyora 2>/dev/null | grep -q . )
}

LEBAR=80
hitung_lebar() { LEBAR=$(tput cols 2>/dev/null || echo 80); [ "$LEBAR" -ge 40 ] || LEBAR=40; }

AWAL=0; PILIH=0
pilih() { # pilih "Judul" item... → PILIH=indeks; return 1 bila kembali (q). Mulai dari $AWAL.
  local judul="$1"; shift
  local -a item=("$@")
  local n=${#item[@]} i=$AWAL atas=0 tinggi k sisa j
  [ "$n" -gt 0 ] || return 1
  [ "$i" -lt "$n" ] || i=0
  while true; do
    tinggi=$(( $(tput lines 2>/dev/null || echo 24) - 6 )); [ "$tinggi" -ge 5 ] || tinggi=5
    [ "$i" -ge "$atas" ] || atas=$i
    [ "$i" -lt $((atas+tinggi)) ] || atas=$((i-tinggi+1))
    hitung_lebar
    printf '\033[?25l\033[2J\033[H %s%s%s\n\n' "$C_TEBAL" "$judul" "$C_MATI"
    for ((j=atas; j<n && j<atas+tinggi; j++)); do
      if [ "$j" -eq "$i" ]; then printf ' %s❯ %2d  %s%s\n' "$C_BIRU$C_TEBAL" $((j+1)) "${item[$j]:0:$((LEBAR-8))}" "$C_MATI"
      else printf '   %2d  %s\n' $((j+1)) "${item[$j]:0:$((LEBAR-8))}"; fi
    done
    if command -v penjelasan_item >/dev/null 2>&1; then
      printf '\n %s%s%s\n' "$C_REDUP" "$(penjelasan_item "${item[$i]}" | cut -c1-$((LEBAR-2)))" "$C_MATI"
    fi
    printf ' %s↑/↓ pilih · Enter buka · ? penjelasan · q keluar · %d/%d%s\n' "$C_REDUP" $((i+1)) "$n" "$C_MATI"
    IFS= read -rsn1 k || { printf '\033[?25h'; return 1; }
    if [ "$k" = $'\033' ]; then
      sisa=""; read -rsn2 -t 0.2 sisa || true
      case "$sisa" in '[A'|OA) k=k ;; '[B'|OB) k=j ;; *) k=q ;; esac
    fi
    case "$k" in
      k|K) i=$(( (i-1+n) % n )) ;;
      j|J) i=$(( (i+1) % n )) ;;
      [1-9]) if [ "$k" -le "$n" ]; then PILIH=$((k-1)); printf '\033[?25h\033[2J\033[H'; return 0; fi ;;
      "") PILIH=$i; printf '\033[?25h\033[2J\033[H'; return 0 ;;
      '?')
        printf '\033[?25h\033[2J\033[H %sPenjelasan: %s%s\n\n' "$C_TEBAL" "${item[$i]}" "$C_MATI"
        if command -v penjelasan_menu >/dev/null 2>&1; then
          _jm="$(penjelasan_menu "$judul")"; [ -n "$_jm" ] && printf '  %s\n\n' "$_jm"
        fi
        command -v penjelasan_item >/dev/null 2>&1 && printf '  %s\n' "$(penjelasan_item "${item[$i]}")"
        printf '\n'; read -r -s -p "  Tekan Enter untuk kembali ke menu... " _ || true ;;
      q|Q|0) printf '\033[?25h\033[2J\033[H'; return 1 ;;
    esac
  done
}

yakin() { local j=""; read -r -p "  $1 (y/N): " j || true; case "$j" in y|Y|ya|YA) return 0 ;; *) return 1 ;; esac; }
jeda() { printf '\n'; read -r -s -p "  Tekan Enter untuk lanjut... " _ || true; printf '\n'; }
judul() { printf '\033[2J\033[H %s%s%s\n\n' "$C_TEBAL" "$1" "$C_MATI"; }
ingat() { printf '  %s!! %s%s\n' "$C_KUNING" "$*" "$C_MATI"; }
ok() { printf '  %s✓ %s%s\n' "$C_HIJAU" "$*" "$C_MATI"; }
mask() { [ -n "$1" ] && printf '●●●● (terisi)' || printf '—'; }
isi() { [ -n "$1" ] && printf '%s' "$1" || printf '—'; }

# -------------------------------------------------------------- isian formulir --
DOMAIN=""              # kosong = pakai IP VPS (http)
BACKUP_FILE=""         # kosong = database baru (0 data); terisi = pulihkan dari backup
RESTORE_MODE="bersih"  # bersih | lokal | drive (restore saat install)
RESTORE_PENTING=""     # berkas .json.gz backup penting lokal: di-restore sesudah install
CAT=""; DANA=""; MIDTRANS=""; MIDTRANS_PROD=""; MIDTRANS_ACQ=""; OWNER=""; ADMIN=""
FB_ID=""; FB_EMAIL=""; FB_KEY=""; API_TOKEN=""

muat_awal() { # isi formulir dari .env bila ada (pemasangan yang terputus bisa dilanjutkan)
  CAT="$(env_ambil KYORA_CATALOG_KEY)"; DANA="$(env_ambil DANA_WEBHOOK_SECRET)"
  MIDTRANS="$(env_ambil MIDTRANS_SERVER_KEY)"; MIDTRANS_PROD="$(env_ambil MIDTRANS_PRODUCTION)"
  MIDTRANS_ACQ="$(env_ambil MIDTRANS_QRIS_ACQUIRER)"
  OWNER="$(env_ambil KYORA_OWNER_EMAILS)"; ADMIN="$(env_ambil KYORA_ADMIN_EMAILS)"
  FB_ID="$(env_ambil FIREBASE_PROJECT_ID)"; FB_EMAIL="$(env_ambil FIREBASE_CLIENT_EMAIL)"
  FB_KEY="$(env_ambil FIREBASE_PRIVATE_KEY)"
  local d; d="$(env_ambil DOMAIN)"
  case "$d" in ""|:80) ;; *) DOMAIN="$d" ;; esac
}

muat_dari_backup_zip() { # pratinjau & isi otomatis field wizard dari env.bak di dalam ZIP backup
  local zf="$1"
  [[ "$zf" == *.zip ]] && [ -s "$zf" ] && command -v python3 >/dev/null 2>&1 || return 0
  local k v
  while IFS=$'\t' read -r k v; do
    [ -n "$v" ] || continue
    case "$k" in
      KYORA_CATALOG_KEY)     [ -n "$CAT" ]      || CAT="$v" ;;
      KYORA_API_TOKEN)       [ -n "$API_TOKEN" ] || API_TOKEN="$v" ;;
      DANA_WEBHOOK_SECRET)   [ -n "$DANA" ]     || DANA="$v" ;;
      MIDTRANS_SERVER_KEY)   [ -n "$MIDTRANS" ] || MIDTRANS="$v" ;;
      MIDTRANS_PRODUCTION)   [ -n "$MIDTRANS_PROD" ] || MIDTRANS_PROD="$v" ;;
      MIDTRANS_QRIS_ACQUIRER) [ -n "$MIDTRANS_ACQ" ] || MIDTRANS_ACQ="$v" ;;
      KYORA_OWNER_EMAILS)    [ -n "$OWNER" ]    || OWNER="$v" ;;
      KYORA_ADMIN_EMAILS)    [ -n "$ADMIN" ]    || ADMIN="$v" ;;
      FIREBASE_PROJECT_ID)   [ -n "$FB_ID" ]    || FB_ID="$v" ;;
      FIREBASE_CLIENT_EMAIL) [ -n "$FB_EMAIL" ] || FB_EMAIL="$v" ;;
      FIREBASE_PRIVATE_KEY)  [ -n "$FB_KEY" ]   || FB_KEY="$v" ;;
    esac
  done < <(ZF="$zf" python3 -I - <<'PY' 2>/dev/null || true
import os, re, zipfile
try:
    with zipfile.ZipFile(os.environ["ZF"], "r") as z:
        if "env.bak" not in z.namelist():
            raise SystemExit(0)
        raw = z.read("env.bak").decode("utf-8", errors="replace")
except Exception:
    raise SystemExit(0)
keys = {
    "KYORA_CATALOG_KEY", "DANA_WEBHOOK_SECRET", "MIDTRANS_SERVER_KEY", "KYORA_API_TOKEN",
    "MIDTRANS_PRODUCTION", "MIDTRANS_QRIS_ACQUIRER", "KYORA_OWNER_EMAILS", "KYORA_ADMIN_EMAILS",
    "FIREBASE_PROJECT_ID", "FIREBASE_CLIENT_EMAIL", "FIREBASE_PRIVATE_KEY",
}
for ln in raw.splitlines():
    s = ln.strip()
    if not s or s.startswith("#") or "=" not in s:
        continue
    k, v = s.split("=", 1)
    k = k.strip()
    if k in keys and v.strip():
        print(f"{k}\t{v}")
PY
  )
  if [ -n "$MIDTRANS" ] && [ -z "$MIDTRANS_PROD" ]; then
    case "$MIDTRANS" in SB-*) MIDTRANS_PROD="false" ;; *) MIDTRANS_PROD="true" ;; esac
  fi
}

cari_backup_lokal() {
  local -a dirs=("${BACKUP_DIR:-$HOME/backup}" "$HOME/backup" "$VPS/backup" "$HOME" "$ROOT" "$(pwd)" "/tmp")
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
    done < <(ls -1t "$d"/*.json.gz "$d"/kyora-backup-*.zip "$d"/postgres-*.dump "$d"/postgres-sql-*.sql.gz "$d"/*.zip "$d"/*.dump 2>/dev/null | head -12 || true)
  done | head -12
}

pilih_berkas_backup() { # loop interaktif: pilih backup terdeteksi, pindai ulang setelah upload, atau ketik path
  mkdir -p "${BACKUP_DIR:-$HOME/backup}" 2>/dev/null || true
  while true; do
    local -a daftar=() label=()
    mapfile -t daftar < <(cari_backup_lokal)
    local b sz
    for b in "${daftar[@]}"; do
      sz="$(du -h "$b" 2>/dev/null | awk '{print $1}')"
      label+=("$(basename "$b")  (${sz:-?})  — $(dirname "$b")")
    done
    local idx_rescan=${#daftar[@]}
    label+=("↻ Pindai ulang folder (setelah upload backup ke VPS ini)")
    local idx_info=$((idx_rescan + 1))
    label+=("Cara upload backup ke VPS ini (perintah scp siap salin)")
    local idx_custom=$((idx_info + 1))
    label+=("Ketik lokasi berkas backup sendiri...")

    local jdl="Pilih berkas backup (ditemukan ${#daftar[@]} berkas)"
    [ "${#daftar[@]}" -eq 0 ] && jdl="Belum ada berkas backup terdeteksi — upload ke ~/backup/ lalu pilih ↻ Pindai ulang"

    pilih "$jdl" "${label[@]}" || return 1
    if [ "$PILIH" -eq "$idx_rescan" ]; then
      continue
    elif [ "$PILIH" -eq "$idx_info" ]; then
      local ip_skrg; ip_skrg="$(ip_publik)"; ip_skrg="${ip_skrg:-IP_VPS_INI}"
      judul "Cara upload backup ke VPS ini"
      printf '  Unggah berkas backup (.zip lama/baru, .dump, atau .sql.gz) ke folder:\n'
      printf '    %s%s/backup/%s\n\n' "$C_BIRU" "$HOME" "$C_MATI"
      printf '  Contoh perintah dari laptop atau VPS lama (buka terminal lain, tidak perlu keluar dari sini):\n'
      printf '    scp kyora-backup-*.zip %s@%s:%s/backup/\n\n' "${USER:-root}" "$ip_skrg" "$HOME"
      printf '  Bisa juga lewat SFTP (Termius / FileZilla / WinSCP) ke %s/backup/ atau %s/.\n' "$HOME" "$HOME"
      printf '  Setelah selesai upload, tekan Enter lalu pilih "↻ Pindai ulang folder".\n'
      jeda
      continue
    fi

    local dipilih=""
    if [ "$PILIH" -lt "${#daftar[@]}" ]; then
      dipilih="${daftar[$PILIH]}"
    else
      judul "Lokasi berkas backup"
      printf '  Masukkan path ke .json.gz (backup penting), .zip, .dump, .sql.gz, atau .sql.\n\n'
      read -r -p "  Lokasi berkas (kosong = kembali): " dipilih || true
      [ -n "$dipilih" ] || continue
      dipilih="${dipilih/#\~/$HOME}"
    fi

    if [ ! -s "$dipilih" ]; then
      ingat "Berkas tidak ditemukan atau kosong: $dipilih"; jeda; continue
    fi
    case "$dipilih" in
      *.json.gz|*.zip|*.dump|*.sql.gz|*.sql) ;;
      *) ingat "Format tidak didukung (pakai .json.gz, .zip, .dump, .sql.gz, atau .sql): $dipilih"; jeda; continue ;;
    esac

    if [[ "$dipilih" == *.zip ]] && [ -f "$VPS/backup.sh" ] && command -v python3 >/dev/null 2>&1; then
      judul "Memeriksa berkas backup ZIP"
      if ! bash "$VPS/backup.sh" --cek "$dipilih"; then
        ingat "Berkas backup ZIP rusak atau tidak valid."; jeda; continue
      fi
      muat_dari_backup_zip "$dipilih"
      printf '\n'
      ok "Backup valid! Rahasia dari .env di dalam ZIP otomatis dimuat ke formulir."
      jeda
    else
      ok "Backup siap dipulihkan: $dipilih"
      jeda
    fi
    if [[ "$dipilih" == *.json.gz ]]; then
      # Backup penting: server dipasang bersih dulu, berkas ini di-restore
      # sesudahnya lewat menu Backup (backend yang mengerjakan restore-nya).
      RESTORE_PENTING="$(realpath -m -- "$dipilih" 2>/dev/null || printf '%s' "$dipilih")"
      mkdir -p "${BACKUP_DIR:-$HOME/backup}" 2>/dev/null || true
      case "$RESTORE_PENTING" in
        "${BACKUP_DIR:-$HOME/backup}"/*) ;;
        *) cp -a "$RESTORE_PENTING" "${BACKUP_DIR:-$HOME/backup}/" 2>/dev/null || true ;;
      esac
      BACKUP_FILE=""
    else
      BACKUP_FILE="$(realpath -m -- "$dipilih" 2>/dev/null || printf '%s' "$dipilih")"
    fi
    return 0
  done
}

atur_sumber_data() {
  pilih "Sumber data awal" \
    "Install bersih — database baru (0 data)" \
    "Restore dari berkas lokal (.json.gz / .zip / .dump / .sql.gz)" \
    "Restore dari Google Drive (login Google dari panel/aplikasi)" || return 0
  case "$PILIH" in
    0) RESTORE_MODE="bersih"; BACKUP_FILE=""; RESTORE_PENTING="" ;;
    1) RESTORE_MODE="lokal"; pilih_berkas_backup || true ;;
    2) RESTORE_MODE="drive"; BACKUP_FILE=""; RESTORE_PENTING=""
       judul "Restore dari Google Drive"
       printf '  Server dipasang bersih dulu. Sesudah jalan:\n'
       printf '    1. Menu Backup dibuka: pilih Login Google Drive, buka URL-nya di\n'
       printf '       HP/browser, izinkan, lalu tempel kode callback ke terminal.\n'
       printf '       (Atau login dari aplikasi: Pengaturan → Pengelolaan → Backup.)\n'
       printf '    2. Sesudah terhubung, pilih Restore → Dari Google Drive.\n\n'
       printf '  Syarat server: env KYORA_GOOGLE_DRIVE_CLIENT_SECRET + KYORA_BACKUP_SECRET terisi.\n'
       jeda ;;
  esac
}

atur_midtrans() {
  judul "Midtrans (wajib: Server Key, Mode, dan QRIS Acquirer)"
  printf '  Midtrans Dashboard → Settings → Access Keys → Generate Server Key.\n'
  printf '  Izin key: Core API=Write, Cancel transaction=Write, sisanya None.\n'
  printf '  Mode otomatis dari awalan kunci: SB-Mid-server-* = Sandbox, Mid-server-* = Produksi.\n\n'
  local v=""
  read -r -s -p "  1/3 MIDTRANS_SERVER_KEY (kosong = tidak diubah): " v || true; printf '\n'
  v="${v//[[:space:]]/}"
  if [ -n "$v" ]; then
    case "$v" in
      SB-Mid-server-*) MIDTRANS="$v"; MIDTRANS_PROD="false"; ok "Midtrans Sandbox terisi." ;;
      Mid-server-*)    MIDTRANS="$v"; MIDTRANS_PROD="true";  ok "Midtrans Produksi terisi." ;;
      *)               ingat "Format kunci tidak dikenal (harus diawali SB-Mid-server- atau Mid-server-)." ;;
    esac
  fi
  if [ -z "$MIDTRANS" ]; then
    ingat "Server Key belum terisi."
    jeda
    return 0
  fi
  printf '  2/3 MIDTRANS_PRODUCTION  : %s (otomatis dari kunci)\n' "$MIDTRANS_PROD"
  local awal=0
  [ "$MIDTRANS_ACQ" = "airpay shopee" ] && awal=1
  AWAL=$awal pilih "3/3 QRIS Acquirer — samakan dengan yang aktif di Midtrans (Settings → Payment → QRIS)" \
    "GoPay        (MIDTRANS_QRIS_ACQUIRER=gopay)" \
    "ShopeePay    (MIDTRANS_QRIS_ACQUIRER=airpay shopee)" || true
  if [ "${PILIH:-}" = "1" ]; then MIDTRANS_ACQ="airpay shopee"; elif [ "${PILIH:-}" = "0" ]; then MIDTRANS_ACQ="gopay"; fi
  printf '\033[?25h'
  [ -n "$MIDTRANS_ACQ" ] && ok "QRIS Acquirer: $MIDTRANS_ACQ" || ingat "QRIS Acquirer belum dipilih."
  jeda
}

ip_publik() { curl -4 -fsS --max-time 6 https://api.ipify.org 2>/dev/null || true; }

atur_alamat() {
  local d="" host_ip dns_ip
  pilih "Alamat server" "Pakai IP VPS (http, tanpa domain)" "Pakai domain (HTTPS otomatis)" || return 0
  if [ "$PILIH" -eq 0 ]; then DOMAIN=""; return 0; fi
  judul "Domain"
  printf '  Arahkan A record domain ke IP VPS ini dulu. Port 80 dan 443 harus terbuka.\n\n'
  read -r -p "  Domain (mis. api.domainkamu.com, kosong = batal): " d || true
  d="${d#http://}"; d="${d#https://}"; d="${d%%/*}"; d="${d,,}"
  [ -n "$d" ] || return 0
  if ! [[ "$d" =~ ^([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}$ ]]; then
    ingat "Format domain tidak valid: $d"; jeda; return 0
  fi
  DOMAIN="$d"
  host_ip="$(ip_publik)"; dns_ip="$(getent ahostsv4 "$d" 2>/dev/null | awk 'NR==1{print $1}')"
  if [ -z "$dns_ip" ]; then ingat "DNS $d belum ada. HTTPS baru terbit setelah A record mengarah ke VPS ini."
  elif [ -n "$host_ip" ] && [ "$dns_ip" != "$host_ip" ]; then ingat "DNS $d → $dns_ip, sedangkan IP VPS ini $host_ip."
  else ok "DNS $d mengarah ke $dns_ip"; fi
  jeda
}

baca_rahasia() { # baca_rahasia VAR "label" → kosong = tidak berubah
  local _v=""
  read -r -s -p "  $2 (kosong = tidak diubah): " _v || true; printf '\n'
  [ -z "$_v" ] || printf -v "$1" '%s' "$_v"
}

atur_firebase() {
  local f="" hasil=""
  pilih "Firebase (notifikasi push)" "Dari berkas JSON service account" "Isi manual" "Kosongkan" || return 0
  case "$PILIH" in
    0)
      judul "Firebase"
      printf '  Firebase Console → Project settings → Service accounts → Generate new private key.\n  Unggah berkasnya ke VPS (mis. scp), lalu tulis lokasinya.\n\n'
      read -r -p "  Lokasi berkas JSON (kosong = batal): " f || true
      [ -n "$f" ] || return 0
      command -v python3 >/dev/null 2>&1 || { ingat "python3 diperlukan: apt install -y python3"; jeda; return 0; }
      hasil=$(python3 -I -c 'import json,sys
d=json.load(open(sys.argv[1]))
print(d["project_id"]); print(d["client_email"]); print(d["private_key"].replace("\n","\\n"))' "${f/#\~/$HOME}" 2>/dev/null) || {
        ingat "Berkas tidak terbaca atau bukan service account JSON."; jeda; return 0; }
      { read -r FB_ID; read -r FB_EMAIL; read -r FB_KEY; } <<<"$hasil"
      FB_KEY="'${FB_KEY}'"
      ok "Firebase terisi: $FB_ID"; jeda ;;
    1)
      judul "Firebase (manual)"
      local v=""
      read -r -p "  FIREBASE_PROJECT_ID [$FB_ID]: " v || true; [ -z "$v" ] || FB_ID="$v"
      read -r -p "  FIREBASE_CLIENT_EMAIL [$FB_EMAIL]: " v || true; [ -z "$v" ] || FB_EMAIL="$v"
      read -r -p "  FIREBASE_PRIVATE_KEY (satu baris, biarkan \\n apa adanya): " v || true
      if [ -n "$v" ]; then v="${v#[\"\']}"; v="${v%[\"\']}"; FB_KEY="'${v}'"; fi ;;
    2) FB_ID=""; FB_EMAIL=""; FB_KEY=""; API_TOKEN="" ;;
  esac
}

ubah_teks() { # ubah_teks VAR "label"
  local v=""
  read -r -p "  $2 [$(isi "${!1}")] (kosong = tidak diubah, - = hapus): " v || true
  case "$v" in "") ;; -) printf -v "$1" '%s' "" ;; *) printf -v "$1" '%s' "$v" ;; esac
}

# --------------------------------------------------------------------- pasang --
ringkasan() {
  judul "Ringkasan — siap dipasang"
  case "$RESTORE_MODE" in
    drive) printf '  Data              : install bersih, lalu RESTORE dari Google Drive\n' ;;
    lokal) printf '  Data              : RESTORE dari berkas lokal %s\n' "$([ -n "$RESTORE_PENTING" ] && basename "$RESTORE_PENTING" || basename "$BACKUP_FILE")" ;;
    *)     printf '  Data              : install bersih (0 data, skema basic dari sql/)\n' ;;
  esac
  printf '  Alamat            : %s\n' "$([ -n "$DOMAIN" ] && echo "https://$DOMAIN" || echo 'IP VPS (http)')"
  printf '  Midtrans Key      : %s\n' "$([ -n "$MIDTRANS" ] && echo "terisi (prod=${MIDTRANS_PROD:-auto})" || echo 'KOSONG → WAJIB diisi!')"
  printf '  Midtrans Acquirer : %s\n' "$([ -n "$MIDTRANS_ACQ" ] && echo "$MIDTRANS_ACQ" || echo 'BELUM DIPILIH → WAJIB!')"
  printf '  KYORA_CATALOG_KEY : %s\n' "$([ -n "$CAT" ] && echo terisi || echo 'KOSONG → daftar anime tidak muncul')"
  printf '  Webhook DANA      : %s\n' "$([ -n "$DANA" ] && echo terisi || echo 'dibuat otomatis')"
  printf '  Firebase          : %s\n' "$([ -n "$FB_ID" ] && [ -n "$FB_EMAIL" ] && [ -n "$FB_KEY" ] && echo "$FB_ID" || echo 'tidak lengkap → push mati')"
  printf '\n  Semua nilai rahasia lain (password DB, JWT, token) dibuat/digabung otomatis.\n\n'
}

jalankan_pasang() {
  local -a args=(--yes)
  [ -f "$ENV_FILE" ] || cp "$VPS/.env.example" "$ENV_FILE" || return 1
  chmod 600 "$ENV_FILE"
  env_paksa KYORA_CATALOG_KEY "$CAT"
  env_paksa KYORA_API_TOKEN "$API_TOKEN"
  env_paksa DANA_WEBHOOK_SECRET "$DANA"
  env_paksa MIDTRANS_SERVER_KEY "$MIDTRANS"
  env_paksa MIDTRANS_QRIS_ACQUIRER "$MIDTRANS_ACQ"
  if [ -n "$MIDTRANS" ]; then
    case "$MIDTRANS" in SB-*) MIDTRANS_PROD="false" ;; *) MIDTRANS_PROD="true" ;; esac
    env_paksa MIDTRANS_PRODUCTION "$MIDTRANS_PROD"
  fi
  env_paksa KYORA_OWNER_EMAILS "$OWNER"
  env_paksa KYORA_ADMIN_EMAILS "$ADMIN"
  env_paksa FIREBASE_PROJECT_ID "$FB_ID"
  env_paksa FIREBASE_CLIENT_EMAIL "$FB_EMAIL"
  env_paksa FIREBASE_PRIVATE_KEY "$FB_KEY"

  if [ -n "$BACKUP_FILE" ]; then
    args+=(--backup "$BACKUP_FILE")
  else
    args+=(--baru)
  fi
  [ -z "$DOMAIN" ] || args+=(--domain "https://$DOMAIN")

  printf '\033[2J\033[H'
  bash "$VPS/pasang.sh" "${args[@]}"
}

wizard() {
  local -a item=() kode=()
  local aw=0 v
  add() { kode+=("$1"); item+=("$2"); }
  while true; do
    item=(); kode=()
    add data    "Sumber data        : $(case "$RESTORE_MODE" in drive) echo 'Restore Google Drive';; lokal) echo "Restore lokal ($([ -n "$RESTORE_PENTING" ] && basename "$RESTORE_PENTING" || basename "$BACKUP_FILE"))";; *) echo 'Install bersih (0 data)';; esac)"
    add alamat  "Alamat             : $([ -n "$DOMAIN" ] && echo "https://$DOMAIN" || echo 'IP VPS (http)')"
    add mid     "Midtrans           : $([ -n "$MIDTRANS" ] && printf '●●●● · %s · %s' "$([ "$MIDTRANS_PROD" = "true" ] && echo Produksi || echo Sandbox)" "${MIDTRANS_ACQ:-acquirer WAJIB dipilih}" || echo 'WAJIB diisi (key, mode, acquirer)')"
    add cat     "Katalog API key    : $(mask "$CAT")"
    add dana    "Webhook DANA       : $([ -n "$DANA" ] && mask "$DANA" || echo 'otomatis')"
    add fb      "Firebase (push)    : $([ -n "$FB_ID" ] && [ -n "$FB_EMAIL" ] && [ -n "$FB_KEY" ] && echo "$FB_ID" || echo 'belum lengkap')"
    add owner   "Email Developer    : $(isi "$OWNER")"
    add admin   "Email admin        : $(isi "$ADMIN")"
    add mulai   "▶ MULAI PASANG"
    AWAL=$aw pilih "KYORA · PASANG SERVER  ·  isi yang perlu, lalu pilih ▶ MULAI PASANG" "${item[@]}" || {
      printf '\n'; yakin "Keluar tanpa memasang?" && { printf '\033[?25h\n'; exit 0; }; continue; }
    aw=$PILIH
    case "${kode[$PILIH]}" in
      data)   atur_sumber_data ;;
      alamat) atur_alamat ;;
      mid)    atur_midtrans ;;
      cat)    judul "KYORA_CATALOG_KEY"; baca_rahasia CAT "API key katalog (VelyDocs)" ;;
      dana)   judul "Webhook DANA"; baca_rahasia DANA "DANA_WEBHOOK_SECRET (kosong = dibuat otomatis)" ;;
      fb)     atur_firebase ;;
      owner)  judul "Email Developer utama"; printf '  Pisahkan dengan koma. Akunnya harus sudah pernah login di app.\n\n'; ubah_teks OWNER "Email Developer" ;;
      admin)  judul "Email admin bawaan"; printf '  Pisahkan dengan koma.\n\n'; ubah_teks ADMIN "Email admin" ;;
      mulai)
        if [ -z "$MIDTRANS" ] || [ -z "$MIDTRANS_ACQ" ]; then
          ingat "Midtrans wajib lengkap sebelum memasang: Server Key, Mode (otomatis), dan QRIS Acquirer (gopay / airpay shopee)."
          jeda
          continue
        fi
        ringkasan
        yakin "Mulai pasang sekarang?" || continue
        printf '\033[?25h'
        if jalankan_pasang; then
          printf '\n%sPemasangan selesai.%s\n' "$C_HIJAU$C_TEBAL" "$C_MATI"
          return 0
        fi
        printf '\n%sPemasangan berhenti.%s Isian di .env tersimpan; jalankan ./start.sh lagi untuk melanjutkan.\n' "$C_MERAH$C_TEBAL" "$C_MATI"
        exit 1 ;;
    esac
  done
}

# ===================================================================== utama ==
FORCE=0; ARGS=()
while [ $# -gt 0 ]; do
  a="$1"; shift
  case "$a" in
    -h|--help) bantuan ;;
    --pasang)  FORCE=1 ;;
    --backup)
      [ $# -gt 0 ] || { echo "  --backup butuh lokasi berkas (.zip/.dump/.sql.gz/.sql)." >&2; exit 1; }
      BACKUP_FILE="${1/#\~/$HOME}"; shift; FORCE=1 ;;
    --backup=*)
      BACKUP_FILE="${a#*=}"; BACKUP_FILE="${BACKUP_FILE/#\~/$HOME}"; FORCE=1 ;;
    --limit-bawaan)
      [ -f "$ENV_FILE" ] || { echo "  $ENV_FILE belum ada; jalankan ./start.sh dulu untuk memasang." >&2; exit 1; }
      tulis_limit_bawaan
      echo "  Isi sekarang:"
      grep -E "$POLA_LIMIT" "$ENV_FILE" | sed 's/^/    /'
      exit 0 ;;
    --update|--perbarui)
      perbarui; exit $? ;;
    --versi|--cek)
      versi; exit $? ;;
    --limit|--limit-reset)
      [ -f "$VPS/panel.sh" ] || { echo "  vps/panel.sh tidak ditemukan di $ROOT." >&2; exit 1; }
      [ -t 0 ] && [ -t 1 ] || { echo "  Menu perlu terminal interaktif (jalankan lewat ssh)." >&2; exit 1; }
      exec bash "$VPS/panel.sh" --limit ;;
    --backup-drive)
      [ -f "$VPS/panel.sh" ] || { echo "  vps/panel.sh tidak ditemukan di $ROOT." >&2; exit 1; }
      [ -t 0 ] && [ -t 1 ] || { echo "  Menu perlu terminal interaktif (jalankan lewat ssh)." >&2; exit 1; }
      exec bash "$VPS/panel.sh" --backup-drive ;;
    --kyrstal|--gift-kyrstal)
      [ -f "$VPS/panel.sh" ] || { echo "  vps/panel.sh tidak ditemukan di $ROOT." >&2; exit 1; }
      [ -t 0 ] && [ -t 1 ] || { echo "  Gift Kyrstal perlu terminal interaktif (jalankan lewat ssh)." >&2; exit 1; }
      exec bash "$VPS/panel.sh" --kyrstal "$@" ;;
    --sehat-sqld)
      bash "$VPS/sehat-sqld.sh" "${@}"; exit $? ;;
    --jam-reset|--jendela-gift|\
    --premium-maks-hari|--klaim-hari|--stiker-maks|--foto-harian)
      [ $# -gt 0 ] || { echo "  $a butuh angka." >&2; exit 1; }
      nilai="$1"; shift
      case "$a" in
        --jam-reset)              LIM_JAM_RESET="$nilai" ;;
        --jendela-gift)           LIM_JENDELA_GIFT="$nilai" ;;
        --premium-maks-hari)      LIM_PREMIUM_MAKS_HARI="$nilai" ;;
        --klaim-hari)             LIM_KLAIM_HARI="$nilai" ;;
        --stiker-maks)            LIM_STIKER_MAKS="$nilai" ;;
        --foto-harian)            LIM_FOTO_HARIAN="$nilai" ;;
      esac
      ADA_LIMIT=1 ;;
    *) ARGS+=("$a") ;;
  esac
done

if [ "$ADA_LIMIT" = 1 ]; then
  simpan_limit
  exit $?
fi

if [ "$FORCE" = 0 ] && terpasang; then
  tulis_limit_bawaan
  exec bash "$VPS/panel.sh" "${ARGS[@]}"
fi

[ -t 0 ] && [ -t 1 ] || { echo "start.sh perlu terminal interaktif (jalankan lewat ssh, bukan lewat pipe)." >&2; exit 1; }
trap 'printf "\033[?25h\033[0m\n"' EXIT
muat_awal
if [ -n "$BACKUP_FILE" ]; then
  [ -s "$BACKUP_FILE" ] || { echo "  Berkas backup tidak ditemukan atau kosong: $BACKUP_FILE" >&2; exit 1; }
  BACKUP_FILE="$(realpath -m -- "$BACKUP_FILE" 2>/dev/null || printf '%s' "$BACKUP_FILE")"
  muat_dari_backup_zip "$BACKUP_FILE"
else
  pilih "KYORA · PEMASANGAN SERVER — pilih cara mulai" \
    "Install bersih — server baru (database kosong / 0 data)" \
    "Restore dari berkas lokal (.json.gz / .zip / .dump / .sql.gz)" \
    "Restore dari Google Drive (login Google dari panel/aplikasi)" || { printf '\033[?25h\n'; exit 0; }
  case "$PILIH" in
    1) RESTORE_MODE="lokal"; pilih_berkas_backup || true ;;
    2) RESTORE_MODE="drive" ;;
  esac
fi
wizard
terpasang || { echo "Server belum terdeteksi berjalan. Cek: cd vps && sudo docker compose ps"; exit 1; }
tulis_limit_bawaan
if [ "$RESTORE_MODE" = "drive" ] || [ -n "$RESTORE_PENTING" ]; then
  printf '\n%sLangkah terakhir: restore backup.%s\n' "$C_TEBAL" "$C_MATI"
  if [ "$RESTORE_MODE" = "drive" ]; then
    printf '  1. Tekan Enter di sini: menu Backup dibuka.\n'
    printf '  2. Pilih Login Google Drive, buka URL-nya di HP/browser, izinkan,\n'
    printf '     lalu tempel kode callback ke terminal (atau login dari aplikasi).\n'
    printf '  3. Pilih Restore → Dari Google Drive.\n'
  else
    printf '  Berkas %s sudah disiapkan di %s.\n' "$(basename "$RESTORE_PENTING")" "${BACKUP_DIR:-$HOME/backup}"
    printf '  Tekan Enter: menu Backup dibuka, pilih Restore → Dari lokal, lalu berkas itu.\n'
  fi
  jeda
  trap - EXIT
  exec bash "$VPS/panel.sh" --backup-drive
fi
printf '\n'
jwb=""; read -r -p "  Buka panel kelola sekarang? (Y/n): " jwb || true
case "$jwb" in n|N|tidak) ;; *) trap - EXIT; exec bash "$VPS/panel.sh" ;; esac
printf '\n  Kapan saja: ./start.sh\n\n'
