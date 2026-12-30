#!/usr/bin/env bash
# =============================================================================
#  Kyora Panel — dashboard real-time di terminal + alat kelola VPS
#
#  Jalankan dari folder vps/ (atau lewat ./pasang.sh panel):
#
#      ./panel.sh                    menu utama
#
#  Di menu: panah ↑/↓ (atau j/k) untuk memilih, Enter untuk membuka, angka 1-9 untuk
#  langsung memilih, q untuk kembali. Isinya: pengguna, Premium & gift, transaksi,
#  blokir, admin, pengumuman & perawatan, server & domain, database & backup, setelan .env, dashboard.
#
#  Tanpa dashboard:
#      ./panel.sh --sekali                       cetak satu potret status lalu selesai
#      ./panel.sh --interval 5                   refresh tiap 5 detik
#      ./panel.sh --alamat https://api.domain.com    ganti alamat langsung
#      ./panel.sh --alamat ip                    kembali memakai IP VPS (http)
#      ./panel.sh --kyrstal                      langsung ke menu gift Kyrstal
#      ./panel.sh --kyrstal 12345 500            gift 500 Kyrstal ke ID publik 12345 (tetap konfirmasi)
#      ./panel.sh --backup-drive                 langsung ke menu Backup penting & Google Drive
#                                                (status, upload, daftar, restore; login Google dari aplikasi)
#
#  Dashboard hanya membaca status; aksi mengubah data selalu minta konfirmasi atau input.
# =============================================================================
set -o pipefail

DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$DIR" || exit 1
ENV_FILE="$DIR/.env"
INTERVAL=3
SEKALI=0
ALAMAT_CLI=""
LANGSUNG_LIMIT=0
LANGSUNG_KYRSTAL=0
LANGSUNG_BACKUP_DRIVE=0
KYRSTAL_ID=""
KYRSTAL_JUMLAH=""
SIKLUS=0
STAT=""
LEBAR=80
DOCKER_SUDO=""

if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  C_HIJAU=$'\033[32m'; C_KUNING=$'\033[33m'; C_MERAH=$'\033[31m'; C_BIRU=$'\033[36m'
  C_TEBAL=$'\033[1m';  C_REDUP=$'\033[2m';   C_MATI=$'\033[0m'
else
  C_HIJAU=""; C_KUNING=""; C_MERAH=""; C_BIRU=""; C_TEBAL=""; C_REDUP=""; C_MATI=""
fi

bantuan() { sed -n '2,/^# =====/p' "$DIR/$(basename "${BASH_SOURCE[0]}")" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0; }

while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help)        bantuan ;;
    --sekali|--once)  SEKALI=1 ;;
    --interval)       INTERVAL="${2:-3}"; shift ;;
    --alamat)         ALAMAT_CLI="${2:-}"; shift ;;
    --limit|--limit-gift|--limit-reset) LANGSUNG_LIMIT=1 ;;
    --backup-drive) LANGSUNG_BACKUP_DRIVE=1 ;;
    --kyrstal|--gift-kyrstal)
      LANGSUNG_KYRSTAL=1
      case "${2:-}" in ""|--*) ;; *) KYRSTAL_ID="${2#\#}"; KYRSTAL_JUMLAH="${3:-}"; shift; [ $# -le 1 ] || shift ;; esac ;;
    *) echo "Pilihan tidak dikenal: $1 (coba --help)" >&2; exit 1 ;;
  esac
  shift
done
case "$INTERVAL" in ''|*[!0-9]*) INTERVAL=3 ;; esac
[ "$INTERVAL" -ge 1 ] || INTERVAL=3

# ------------------------------------------------------------------ utilitas --
env_ambil() { # env_ambil KUNCI
  [ -f "$ENV_FILE" ] || return 0
  grep -E "^$1=" "$ENV_FILE" 2>/dev/null | head -n1 | cut -d= -f2- | tr -d "\"'" || true
}

env_paksa() { # env_paksa KUNCI NILAI → selalu timpa, nilai ditulis apa adanya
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

siapkan_docker() {
  command -v docker >/dev/null 2>&1 || { echo "Docker belum terpasang. Jalankan ./pasang.sh dulu." >&2; exit 1; }
  if docker info >/dev/null 2>&1; then DOCKER_SUDO=""
  elif command -v sudo >/dev/null 2>&1 && sudo docker info >/dev/null 2>&1; then
    DOCKER_SUDO="sudo"
    docker() { sudo docker "$@"; }; export -f docker   # backup.sh & pasang.sh memanggil `docker` langsung
  else
    echo "Docker tidak bisa dijalankan. Cek: sudo systemctl status docker" >&2; exit 1
  fi
  [ -f "$DIR/docker-compose.yml" ] || { echo "docker-compose.yml tidak ada di $DIR. Jalankan dari folder vps/." >&2; exit 1; }
  [ -f "$ENV_FILE" ] || { echo ".env belum ada: jalankan ./pasang.sh dulu." >&2; exit 1; }
}
dk() { if [ -n "$DOCKER_SUDO" ]; then sudo docker "$@"; else docker "$@"; fi; }
dc() { dk compose "$@"; }

layanan_jalan() { # layanan_jalan NAMA → 0 bila container-nya sedang berjalan
  dc ps -a --format '{{.Service}}|{{.State}}' 2>/dev/null \
    | awk -F'|' -v s="$1" '$1 == s && $2 == "running" { ada = 1 } END { exit !ada }'
}

alamat_otomatis() { # IP publik VPS; kalau gagal IP lokal
  local ip=""
  ip=$(curl -4 -fsS --max-time 8 https://api.ipify.org 2>/dev/null || true)
  [[ "$ip" =~ ^[0-9]+(\.[0-9]+){3}$ ]] || ip=$(hostname -I 2>/dev/null | awk '{print $1}' || true)
  [[ "$ip" =~ ^[0-9]+(\.[0-9]+){3}$ ]] || ip="127.0.0.1"
  printf 'http://%s' "$ip"
}

normalisasi_alamat() { # "api.x.com" → https://api.x.com ; "1.2.3.4" → http://1.2.3.4
  local a="${1//[[:space:]]/}"
  a="${a%/}"
  case "$a" in
    ip|IP) alamat_otomatis ;;
    http://*|https://*) printf '%s' "$a" ;;
    "") printf '' ;;
    *) if [[ "$a" =~ ^[0-9]+(\.[0-9]+){3}(:[0-9]+)?$ ]]; then printf 'http://%s' "$a"; else printf 'https://%s' "$a"; fi ;;
  esac
}

# ============================================================ pengumpul data ====
ambil_host() {
  LOAD="$(cut -d' ' -f1-3 /proc/loadavg 2>/dev/null || echo '? ? ?')"
  CORE="$(nproc 2>/dev/null || echo 1)"
  LOAD_PCT="$(awk -v l="${LOAD%% *}" -v c="$CORE" 'BEGIN{ if (c<1) c=1; printf "%d", l*100/c }' 2>/dev/null || echo 0)"
  local tot avail
  tot="$(awk '/MemTotal/{print $2}' /proc/meminfo 2>/dev/null || echo 1)"
  avail="$(awk '/MemAvailable/{print $2}' /proc/meminfo 2>/dev/null || echo 0)"
  [ "${tot:-0}" -gt 0 ] || tot=1
  RAM_TOT=$((tot/1024)); RAM_PAKAI=$(((tot-avail)/1024)); RAM_PCT=$(((tot-avail)*100/tot))
  local _fs _blk _used _av _cap
  read -r _fs _blk _used _av _cap _ < <(df -Pk / 2>/dev/null | awk 'NR==2') || true
  DISK_TOT=$(( ${_blk:-0} / 1024 / 1024 )); DISK_PAKAI=$(( ${_used:-0} / 1024 / 1024 )); DISK_PCT="${_cap%\%}"
  : "${DISK_PCT:=0}"
  UPTIME="$(uptime -p 2>/dev/null | sed 's/^up //' || true)"
}

ambil_service() {
  SVC=()
  local b
  while IFS= read -r b; do [ -n "$b" ] && SVC+=("$b"); done < <(
    dc ps -a --format '{{.Service}}|{{.State}}|{{.Health}}|{{.Status}}' 2>/dev/null | sort)
}

ambil_stat() { # CPU & memori per container (agak lambat → tidak tiap siklus)
  STAT="$(dk stats --no-stream --format '{{.Name}}|{{.CPUPerc}}|{{.MemUsage}}' 2>/dev/null | grep '^kyora-' || true)"
}
stat_untuk() { # stat_untuk SERVICE → "cpu|memori"
  printf '%s\n' "$STAT" | awk -F'|' -v s="kyora-$1-" 'index($1, s) == 1 { split($3, m, " / "); print $2 "|" m[1]; exit }'
}

cek_endpoint() { # cek_endpoint BASE → "kode ms"
  local base="${1%/}" token out
  token="$(env_ambil KYORA_API_TOKEN)"
  out="$(curl -s -o /dev/null -m 5 -w '%{http_code} %{time_total}' -H "x-kyora-token: $token" "$base/health" 2>/dev/null || true)"
  [ -n "$out" ] || out="000 0"
  printf '%s %s' "${out%% *}" "$(awk -v t="${out##* }" 'BEGIN{printf "%d", t*1000}' 2>/dev/null || echo 0)"
}

ambil_health() {
  local pub lokal r
  pub="$(env_ambil PUBLIC_URL)"; pub="${pub%/}"
  lokal="http://127.0.0.1"
  case "$pub" in https://*) lokal="$pub" ;; esac   # Caddy+HTTPS tidak melayani Host 127.0.0.1
  r="$(cek_endpoint "$lokal")"; H_LOKAL="${r%% *}"; H_LOKAL_MS="${r##* }"
  H_PUB=""; H_PUB_MS=""
  if [ -n "$pub" ] && [ "$pub" != "$lokal" ]; then
    r="$(cek_endpoint "$pub")"; H_PUB="${r%% *}"; H_PUB_MS="${r##* }"
  fi
}

sql_db() { # sql_db "SQL" → satu baris jawaban psql (kosong bila gagal)
  dc exec -T db psql -U postgres -d postgres -Atc "$1" 2>/dev/null | head -n1 | tr -d '\r' || true
}

tabel_ada() { # tabel_ada schema.tabel → 0 bila tabelnya ada
  [ "$(sql_db "select to_regclass('$1') is not null")" = "t" ]
}

ambil_data() { # lebih jarang (query ke database)
  local out
  # Ukuran database dan jumlah pengguna diambil TERPISAH: dulu keduanya satu query,
  # sehingga tabel `users` yang belum ada (pemasangan baru) membuat seluruh baris DATA
  # kosong tanpa penjelasan. Sekarang yang gagal hanya bagiannya sendiri.
  PG_UKURAN="$(sql_db "select pg_size_pretty(pg_database_size(current_database()))")"
  [ -n "$PG_UKURAN" ] || PG_UKURAN="-"
  PG_USER="-"
  if tabel_ada public.users; then
    out="$(sql_db "select count(*) from public.users")"
    [[ "$out" =~ ^[0-9]+$ ]] && PG_USER="$out"
  fi
  LOG_ERR="$(dc logs --since 5m --no-color kyora 2>&1 | grep -ciE 'error|fatal|panic|exception' || true)"
  [[ "$LOG_ERR" =~ ^[0-9]+$ ]] || LOG_ERR=0
  LOG_AKHIR="$(dc logs --tail 4 --no-color kyora 2>&1 | sed 's/^[^|]*| *//' | cut -c1-$((LEBAR-6)) || true)"
}

ambil_ringkasan() {
  local ada qris skema b r hasil
  RING_QRIS="-"; RING_SKEMA="-"; RING_BACKUP="-"; RING_PENDING="-"; RING_PENDAPATAN="-"
  # Cek keberadaan tabel lebih dulu. Query lama menyebut public.app_settings,
  # kyora_infra.migrasi, dan public.skema_terpasang sekaligus; satu tabel saja yang belum
  # ada (mis. setelah git pull sebelum ./migrasi.sh) membuat SELURUH query gagal dan
  # dashboard menampilkan baris DATA kosong.
  ada="$(sql_db "select (to_regclass('public.app_settings') is not null)::int || '|' || (to_regclass('kyora_infra.migrasi') is not null)::int || '|' || (to_regclass('public.skema_terpasang') is not null)::int")"
  local ada_setting=0 ada_migrasi=0 ada_skema=0
  if [[ "$ada" =~ ^[01]\|[01]\|[01]$ ]]; then
    IFS='|' read -r ada_setting ada_migrasi ada_skema <<<"$ada"
  fi
  if [ "$ada_setting" = 1 ]; then
    qris="$(sql_db "select coalesce(value->>'payload','') from public.app_settings where key = 'premium_qris'")"
    [ -n "$qris" ] && RING_QRIS="terpasang" || RING_QRIS="bawaan"
  fi
  skema=""
  if [ "$ada_migrasi" = 1 ]; then
    skema="$(sql_db "select nama from kyora_infra.migrasi order by nama desc limit 1")"
  fi
  if [ -z "$skema" ] && [ "$ada_skema" = 1 ]; then
    skema="$(sql_db "select nama from public.skema_terpasang order by nama desc limit 1")"
  fi
  [ -n "$skema" ] && RING_SKEMA="$skema"
  b="$(ls -1t "$BK"/kyora-backup-[0-9]*.zip "$BK"/postgres-*.dump 2>/dev/null | head -n1 || true)"
  [ -n "$b" ] && RING_BACKUP="$(basename "$b")"

  [ -n "$(env_ambil KYORA_PANEL_TOKEN)" ] || return 0
  r="$(api GET '/premium/requests?status=all' 2>/dev/null || true)"
  [ -n "$r" ] || return 0
  hasil="$(printf '%s' "$r" | python3 -I -c 'import json,sys,time,datetime
try: d=json.load(sys.stdin) or []
except Exception: sys.exit(0)
kini=datetime.datetime.now()
awal=kini.replace(day=1,hour=0,minute=0,second=0,microsecond=0).timestamp()*1000
p=sum(1 for x in d if x.get("status")=="pending")
rev=sum(int(x.get("amount") or 0) for x in d if x.get("status")=="approved" and int(x.get("created_at") or 0) >= awal)
print("%d|%s" % (p, format(rev, ",").replace(",", ".")))' 2>/dev/null || true)"
  [[ "$hasil" == *"|"* ]] && { RING_PENDING="${hasil%%|*}"; RING_PENDAPATAN="${hasil##*|}"; }
}

# ================================================================ tampilan =====
bar() { # bar PERSEN LEBAR
  local p="${1:-0}" w="$2" n i out warna
  [[ "$p" =~ ^[0-9]+$ ]] || p=0
  [ "$p" -gt 100 ] && p=100
  n=$((p*w/100))
  if [ "$p" -ge 90 ]; then warna="$C_MERAH"; elif [ "$p" -ge 70 ]; then warna="$C_KUNING"; else warna="$C_HIJAU"; fi
  out="$warna"
  for ((i=0;i<n;i++)); do out+="█"; done
  out+="$C_MATI$C_REDUP"
  for ((i=n;i<w;i++)); do out+="░"; done
  printf '%s%s' "$out" "$C_MATI"
}

warna_kode() { # warna_kode KODE → hijau bila 200
  case "$1" in 200) printf '%s%s%s' "$C_HIJAU" "$1" "$C_MATI" ;; 000|"") printf '%smati%s' "$C_MERAH" "$C_MATI" ;; *) printf '%s%s%s' "$C_KUNING" "$1" "$C_MATI" ;; esac
}

L=()
t() { L+=("$1"); }
garis() { local s="" i; for ((i=0;i<LEBAR;i++)); do s+="─"; done; t "${C_REDUP}${s}${C_MATI}"; }

susun() {
  L=()
  local pub dom mode row ket dot svc state health stat cpu mem b
  pub="$(env_ambil PUBLIC_URL)"; dom="$(env_ambil DOMAIN)"
  case "$pub" in https://*) mode="domain · HTTPS" ;; http://*) mode="IP · HTTP" ;; *) mode="belum diatur" ;; esac

  printf -v row '%s KYORA PANEL %s  %s%s%s  ·  refresh %ss' "$C_TEBAL" "$C_MATI" "$C_REDUP" "$(date '+%a %d %b %H:%M:%S')" "$C_MATI" "$INTERVAL"
  t "$row"
  printf -v row ' Alamat  %s%s%s  (%s)' "$C_BIRU" "${pub:-—}" "$C_MATI" "$mode"
  t "$row"
  [ -n "$dom" ] && [ "$dom" != ":80" ] && { printf -v row ' Domain  %s' "$dom"; t "$row"; }
  garis

  t "${C_TEBAL} SERVER${C_MATI}  ${C_REDUP}up ${UPTIME:--}${C_MATI}"
  printf -v row ' CPU   %s %3s%%  load %s (%s core)' "$(bar "$LOAD_PCT" 20)" "$LOAD_PCT" "$LOAD" "$CORE"; t "$row"
  printf -v row ' RAM   %s %3s%%  %s / %s MB' "$(bar "$RAM_PCT" 20)" "$RAM_PCT" "$RAM_PAKAI" "$RAM_TOT"; t "$row"
  printf -v row ' Disk  %s %3s%%  %s / %s GB' "$(bar "$DISK_PCT" 20)" "$DISK_PCT" "$DISK_PAKAI" "$DISK_TOT"; t "$row"
  garis

  t "${C_TEBAL} SERVICE${C_MATI}"
  if [ "${#SVC[@]}" -eq 0 ]; then
    t " ${C_KUNING}Belum ada service yang berjalan. Jalankan ./pasang.sh${C_MATI}"
  else
    printf -v row '   %s%-10s %-11s %7s %11s%s' "$C_REDUP" "nama" "status" "cpu" "memori" "$C_MATI"; t "$row"
    for b in "${SVC[@]}"; do
      IFS='|' read -r svc state health _status <<<"$b"
      if [ "$health" = "unhealthy" ]; then dot="${C_MERAH}●${C_MATI}"; ket="tidak sehat"
      elif [ "$state" = "running" ] && { [ -z "$health" ] || [ "$health" = "healthy" ]; }; then dot="${C_HIJAU}●${C_MATI}"; ket="jalan"
      elif [ "$state" = "running" ] && [ "$health" = "starting" ]; then dot="${C_KUNING}●${C_MATI}"; ket="memulai"
      else dot="${C_MERAH}●${C_MATI}"; ket="${state:-?}"; fi
      stat="$(stat_untuk "$svc")"; cpu="${stat%%|*}"; mem="${stat##*|}"
      printf -v row ' %s %-10s %-11s %7s %11s' "$dot" "$svc" "$ket" "${cpu:--}" "${mem:--}"; t "$row"
    done
  fi
  garis

  t "${C_TEBAL} ENDPOINT /health${C_MATI}"
  printf -v row ' lokal  %s  %s ms' "$(warna_kode "$H_LOKAL")" "$H_LOKAL_MS"; t "$row"
  if [ -n "$H_PUB" ]; then
    printf -v row ' publik %s  %s ms  %s%s%s' "$(warna_kode "$H_PUB")" "$H_PUB_MS" "$C_REDUP" "$pub" "$C_MATI"; t "$row"
  fi
  garis

  t "${C_TEBAL} DATA${C_MATI}"
  printf -v row ' Postgres %s   ·   pengguna terdaftar %s' "${PG_UKURAN:--}" "${PG_USER:--}"; t "$row"
  printf -v row ' Premium  %s menunggu   ·   pendapatan bulan ini Rp%s' "$RING_PENDING" "$RING_PENDAPATAN"; t "$row"
  printf -v row ' QRIS %s   ·   backup %s   ·   skema %s' "$RING_QRIS" "$RING_BACKUP" "$RING_SKEMA"; t "$row"
  if [ "${LOG_ERR:-0}" -gt 0 ]; then
    printf -v row ' Log backend: %s%s baris error%s dalam 5 menit terakhir' "$C_MERAH" "$LOG_ERR" "$C_MATI"
  else
    printf -v row ' Log backend: %sbersih%s dalam 5 menit terakhir' "$C_HIJAU" "$C_MATI"
  fi
  t "$row"
  while IFS= read -r b; do [ -n "$b" ] && t "   ${C_REDUP}${b}${C_MATI}"; done <<<"${LOG_AKHIR:-}"
  garis
  t " ${C_TEBAL}q${C_MATI} menu   ${C_TEBAL}a${C_MATI} alamat  ${C_TEBAL}r${C_MATI} restart  ${C_TEBAL}l${C_MATI} log  ${C_TEBAL}b${C_MATI} backup  ${C_TEBAL}s${C_MATI} run SQL  ${C_TEBAL}e${C_MATI} .env  ${C_TEBAL}c${C_MATI} DNS"
}

gambar() {
  local baris
  susun
  [ "$SEKALI" = "1" ] || printf '\033[H'
  for baris in "${L[@]}"; do
    if [ "$SEKALI" = "1" ]; then printf '%s\n' "$baris"; else printf '%s\033[K\n' "$baris"; fi
  done
  [ "$SEKALI" = "1" ] || printf '\033[J'
}

# ================================================================== aksi =======
tanya() { # tanya VAR "pertanyaan" [bawaan]
  local _j=""
  read -r -p "$2 ${3:+[$3] }: " _j || true
  printf -v "$1" '%s' "${_j:-${3:-}}"
}

cek_dns() { # cek_dns HOST → DNS_OK=1 bila A record mengarah ke VPS ini
  local host="$1" ip_vps ip_dns
  ip_vps="$(curl -4 -fsS --max-time 8 https://api.ipify.org 2>/dev/null || true)"
  ip_dns="$(getent ahostsv4 "$host" 2>/dev/null | awk 'NR==1{print $1}' || true)"
  printf '  IP publik VPS : %s\n' "${ip_vps:-tidak terbaca}"
  printf '  DNS %s → %s\n' "$host" "${ip_dns:-BELUM ADA A record}"
  DNS_OK=0
  if [ -z "$ip_dns" ]; then
    printf '  %s!! Buat A record %s → %s di pengelola DNS-mu, tunggu menyebar, lalu coba lagi.%s\n' "$C_KUNING" "$host" "${ip_vps:-IP_VPS}" "$C_MATI"
  elif [ -n "$ip_vps" ] && [ "$ip_dns" != "$ip_vps" ]; then
    printf '  %s!! DNS mengarah ke IP lain. (Kalau memakai proxy Cloudflare oranye, matikan dulu agar sertifikat bisa terbit.)%s\n' "$C_KUNING" "$C_MATI"
  else
    printf '  %sok DNS sudah mengarah ke VPS ini.%s\n' "$C_HIJAU" "$C_MATI"; DNS_OK=1
  fi
}

menu_cek_dns() {
  local d=""
  tanya d "Domain yang dicek (mis. api.domainmu.com)" "$(env_ambil DOMAIN | sed 's/^:80$//')"
  [ -n "$d" ] || { echo "  Dibatalkan."; return 0; }
  d="${d#https://}"; d="${d#http://}"; d="${d%%/*}"
  cek_dns "$d"
}

terapkan_alamat() { # terapkan_alamat ALAMAT_BARU → 0 sukses; gagal = kembali ke alamat lama
  local baru="$1" lama dom_lama dom token batas=30 i=0 kode="000"
  lama="$(env_ambil PUBLIC_URL)"; lama="${lama%/}"; dom_lama="$(env_ambil DOMAIN)"
  case "$baru" in https://*) dom="${baru#https://}"; dom="${dom%%/*}"; batas=120 ;; *) dom=":80" ;; esac
  token="$(env_ambil KYORA_API_TOKEN)"

  printf '  Menerapkan %s (kyora + caddy dinyalakan ulang)...\n' "$baru"
  env_paksa PUBLIC_URL "$baru"; env_paksa DOMAIN "$dom"
  dc up -d kyora caddy >/dev/null 2>&1 || true

  printf '  Menguji %s/health (HTTPS bisa butuh 1-2 menit untuk sertifikat) ' "$baru"
  while [ "$i" -lt "$batas" ]; do
    kode="$(curl -s -o /dev/null -m 8 -w '%{http_code}' -H "x-kyora-token: $token" "$baru/health" 2>/dev/null || echo 000)"
    [ "$kode" = "200" ] && break
    i=$((i+5)); sleep 5; printf '.'
  done
  echo
  if [ "$kode" = "200" ]; then
    printf '  %sok Alamat baru menjawab 200: %s%s\n' "$C_HIJAU" "$baru" "$C_MATI"
    printf '\n  %sLangkah di sisi kamu (alamat berubah!):%s\n' "$C_TEBAL" "$C_MATI"
    printf '   1. GitHub → Settings → Variables: KYORA_BACKEND_URL = %s/functions/v1/kyora\n' "$baru"
    printf '      lalu build ulang APK (Actions → Build App → branch main).\n'
    printf '   2. Webhook DANA/MacroDroid → %s/functions/v1/kyora/webhook/dana\n' "$baru"
    return 0
  fi
  printf '  %sxx Belum menjawab (kode %s). Mengembalikan ke alamat sebelumnya.%s\n' "$C_MERAH" "$kode" "$C_MATI"
  env_paksa PUBLIC_URL "$lama"; env_paksa DOMAIN "${dom_lama:-:80}"
  dc up -d kyora caddy >/dev/null 2>&1 || true
  printf '  Alamat kembali ke %s. Cek DNS dan port 80/443 terbuka, lalu ulangi.\n' "$lama"
  return 1
}

ganti_alamat() { # interaktif
  local pilih="" baru="" d="" lanjut="" lama ip
  lama="$(env_ambil PUBLIC_URL)"
  ip="$(alamat_otomatis)"
  printf '%sGanti alamat backend%s\n\n  Sekarang : %s\n  IP VPS   : %s\n\n' "$C_TEBAL" "$C_MATI" "${lama:-—}" "$ip"
  printf '  1) Pakai IP VPS (http, tanpa domain)\n'
  printf '  2) Pakai domain (HTTPS otomatis dari Caddy)\n'
  printf '  3) Ketik alamat sendiri (http:// atau https://)\n'
  printf '  0) Batal\n\n'
  tanya pilih "Pilih" "0"
  case "$pilih" in
    1) baru="$ip" ;;
    2) tanya d "Domain (mis. api.domainmu.com)" ""
       [ -n "$d" ] || { echo "  Dibatalkan."; return 0; }
       baru="$(normalisasi_alamat "$d")"
       case "$baru" in http://*) baru="https://${baru#http://}" ;; esac
       echo; cek_dns "${baru#https://}"
       if [ "${DNS_OK:-0}" != "1" ]; then
         tanya lanjut "DNS belum cocok. Tetap lanjut? (y/N)" "N"
         case "$lanjut" in y|Y|ya|YA) ;; *) echo "  Dibatalkan."; return 0 ;; esac
       fi ;;
    3) tanya d "Alamat" ""; baru="$(normalisasi_alamat "$d")" ;;
    *) echo "  Dibatalkan."; return 0 ;;
  esac
  [ -n "$baru" ] || { echo "  Alamat kosong. Dibatalkan."; return 0; }
  case "$baru" in http://*|https://*) ;; *) echo "  Alamat tidak valid: $baru"; return 0 ;; esac
  [ "$baru" != "${lama%/}" ] || { echo "  Alamat sama dengan yang sekarang, tidak ada yang diubah."; return 0; }
  tanya lanjut "Terapkan $baru ? (Y/n)" "Y"
  case "$lanjut" in n|N|tidak) echo "  Dibatalkan."; return 0 ;; esac
  echo
  terapkan_alamat "$baru"
}

menu_restart() {
  local daftar="" pilih="" s
  daftar="$(dc config --services 2>/dev/null | sort | tr '\n' ' ')"
  printf '%sRestart service%s\n\n  Tersedia: %s\n  (ketik nama, atau "semua")\n\n' "$C_TEBAL" "$C_MATI" "$daftar"
  tanya pilih "Service" "kyora"
  case "$pilih" in
    semua|all) dc restart ;;
    *) for s in $daftar; do
         [ "$s" = "$pilih" ] && { dc restart "$s"; return 0; }
       done
       echo "  Service tidak dikenal: $pilih" ;;
  esac
}

menu_log() {
  local s="" daftar
  daftar="$(dc config --services 2>/dev/null | sort | tr '\n' ' ')"
  printf '%sLog langsung%s  (Ctrl+C untuk kembali ke dashboard)\n\n  Tersedia: %s\n\n' "$C_TEBAL" "$C_MATI" "$daftar"
  tanya s "Service" "kyora"
  dc logs -f --tail=60 "$s"
}

menu_backup() {
  [ -f "$DIR/backup.sh" ] || { echo "  backup.sh tidak ditemukan."; return 1; }
  printf '%sCadangkan sekarang%s (Postgres + sqld → ~/backup)\n\n' "$C_TEBAL" "$C_MATI"
  bash "$DIR/backup.sh"
}

sql_jalan() {
  printf '%sRun SQL%s  (git pull → sql/ baru → migrasi → restart backend)\n\n' "$C_TEBAL" "$C_MATI"
  printf '  Berkas SQL baru diletakkan di folder sql/ repo. Berkas yang sudah pernah\n'
  printf '  diterapkan tidak dijalankan ulang (dicatat di public.skema_terpasang).\n\n'
  bash "$DIR/sql-jalan.sh"
}

menu_env() {
  local ed r=""
  ed="${EDITOR:-}"
  [ -n "$ed" ] || { command -v nano >/dev/null 2>&1 && ed="nano" || ed="vi"; }
  "$ed" "$ENV_FILE"
  tanya r "Terapkan perubahan (nyalakan ulang backend)? (Y/n)" "Y"
  case "$r" in n|N|tidak) ;; *) dc up -d kyora ;; esac
}

aksi() { # aksi FUNGSI → keluar dari mode dashboard, jalankan, lalu kembali
  printf '\033[?25h\033[2J\033[H'
  "$@"
  printf '\n'
  read -r -s -p "  Tekan Enter untuk kembali ke dashboard... " _ || true
  printf '\033[?25l\033[2J'
}

# ================================================================= menu ========
PILIH=0
pilih() { # pilih "Judul" item... → PILIH=indeks; return 1 bila kembali
  local judul="$1"; shift
  local -a item=("$@")
  local n=${#item[@]} i=0 atas=0 tinggi k sisa j
  [ "$n" -gt 0 ] || return 1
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
    printf '\n %s↑/↓ pilih · Enter buka · q kembali · %d/%d%s\n' "$C_REDUP" $((i+1)) "$n" "$C_MATI"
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
      q|Q|0) printf '\033[?25h\033[2J\033[H'; return 1 ;;
    esac
  done
}

jeda() { printf '\n'; read -r -s -p "  Tekan Enter untuk lanjut... " _ || true; printf '\n'; }
yakin() { local j=""; read -r -p "  $1 (y/N): " j || true; case "$j" in y|Y|ya|YA) return 0 ;; *) echo "  Dibatalkan."; return 1 ;; esac; }
minta_angka() { # minta_angka VAR "pertanyaan" min maks
  local _a=""
  read -r -p "  $2 ($3-$4): " _a || true
  if [[ "$_a" =~ ^[0-9]{1,13}$ ]] && [ "$_a" -ge "$3" ] && [ "$_a" -le "$4" ]; then printf -v "$1" '%s' "$((10#$_a))"; return 0; fi
  echo "  Angka tidak valid."; return 1
}

tanya_angka() { # tanya_angka VAR "pertanyaan" "penjelasan" min maks → minta_angka + satu baris arti
  printf '\n  %s\n  %s\n' "$2" "$3"
  minta_angka "$1" "Isi angka" "$4" "$5"
}

# ================================================================== API ========
# Permintaan dikirim dari container `cron` ke backend lewat jaringan internal Docker.
# Token & isi dikirim lewat stdin, jadi tidak muncul di daftar proses.

KODE_HTTP=""   # diisi curl_cron: kode status HTTP terakhir (000 = tidak tersambung)

curl_cron() { # konfigurasi curl di stdin → isi balasan di stdout; KODE_HTTP = kode
  # Satu tempat untuk semua permintaan. Dulu setiap pemanggil menelan stderr curl dan
  # melaporkan "Backend tidak bisa dihubungi" untuk SEMUA kegagalan, termasuk saat
  # container cron sendiri yang mati atau saat backend menjawab 401/403. Sekarang
  # penyebabnya dibedakan dan kode HTTP-nya ikut ditampilkan.
  local out rc err tmp
  KODE_HTTP=""
  if ! dk info >/dev/null 2>&1; then
    echo "  Docker tidak menjawab. Cek: sudo systemctl status docker" >&2
    return 1
  fi
  if ! layanan_jalan cron; then
    echo "  Container cron tidak berjalan, jadi permintaan ke backend tidak terkirim." >&2
    echo "  Nyalakan: docker compose up -d cron   (atau lihat menu Server → Lihat log)" >&2
    return 1
  fi
  tmp="$(mktemp)" || return 1
  # Batas waktu bawaan 120 dtk; operasi backup (upload/restore Drive) boleh menaikkannya
  # lewat API_TIMEOUT lokal di pemanggil, mis. `local API_TIMEOUT=900`.
  local batas=120
  case "${API_TIMEOUT:-}" in ''|*[!0-9]*) ;; *) batas="$API_TIMEOUT" ;; esac
  out="$(dc exec -T cron curl -sS -m "$batas" -w '\n%{http_code}' -K - 2>"$tmp")"
  rc=$?
  err="$(tr -d '\r' <"$tmp" 2>/dev/null | grep -v '^[[:space:]]*$' | tail -n1)"
  rm -f "$tmp"
  if [[ "$out" == *$'\n'* ]]; then
    KODE_HTTP="${out##*$'\n'}"
    out="${out%$'\n'*}"
  fi
  [[ "$KODE_HTTP" =~ ^[0-9]{3}$ ]] || KODE_HTTP=""
  if [ "$rc" -ne 0 ] || [ -z "$KODE_HTTP" ] || [ "$KODE_HTTP" = "000" ]; then
    KODE_HTTP="${KODE_HTTP:-000}"
    if printf '%s' "$err" | grep -qiE 'could not resolve|failed to connect|connection refused|timed out|no route|empty reply|reset by peer'; then
      echo "  Backend tidak menjawab (kode $KODE_HTTP). Container kyora mungkin mati atau belum siap." >&2
      echo "  Cek: docker compose ps kyora  ·  docker compose logs --tail 40 kyora" >&2
    else
      echo "  Gagal menghubungi backend (kode $KODE_HTTP)${err:+: $err}" >&2
    fi
    return 1
  fi
  printf '%s' "$out"
}

api_berkas() { # api_berkas JALUR BERKAS MIME [HEADER_TAMBAHAN] [BATAS_DETIK] → isi "data" di stdout
  local jalur="$1" berkas="$2" mime="$3" header="${4:-}" batas="${5:-120}" cfg hasil rc
  case "$batas" in ''|*[!0-9]*) batas=120 ;; esac
  [ -f "$berkas" ] || { echo "  Berkas tidak ditemukan: $berkas" >&2; return 1; }
  command -v python3 >/dev/null 2>&1 || { echo "  python3 diperlukan: apt install -y python3" >&2; return 1; }
  cfg="$(mktemp)" && hasil="$(mktemp)" || return 1
  chmod 600 "$cfg"
  TK="$(env_ambil KYORA_API_TOKEN)" PT="$(env_ambil KYORA_PANEL_TOKEN)" JALUR="$jalur" MIME="$mime" HEADER="$header" python3 -I -c 'import os
e=os.environ
def q(s): return "\"" + s.replace("\\","\\\\").replace("\"","\\\"") + "\""
baris=["url = "+q("http://kyora:8787"+e["JALUR"]),
       "request = "+q("POST"),
       "header = "+q("x-kyora-token: "+e["TK"]),
       "header = "+q("x-kyora-panel: "+e["PT"]),
       "header = "+q("content-type: "+e["MIME"])]
if e.get("HEADER"): baris.append("header = "+q(e["HEADER"]))
for b in baris: print(b)' >"$cfg" || { rm -f "$cfg" "$hasil"; echo "  Gagal menyiapkan permintaan." >&2; return 1; }

  # Konfigurasi curl (berisi token) dikirim lewat stdin ke berkas sementara DI DALAM
  # container, lalu berkas gambar dikirim sebagai stdin pada panggilan kedua. Dengan begitu
  # token tidak pernah muncul di daftar proses host.
  if ! dc exec -T cron sh -c 'umask 077; cat > /tmp/kyora-unggah.cfg' <"$cfg"; then
    rm -f "$cfg" "$hasil"
    echo "  Container cron tidak bisa menerima berkas (mati atau belum siap)." >&2
    return 1
  fi
  rm -f "$cfg"
  # shellcheck disable=SC2016  # $kode sengaja diekspansi di dalam container.
  if ! dc exec -T cron sh -c 'curl -sS -m "$1" -w "\n%{http_code}" -K /tmp/kyora-unggah.cfg --data-binary @-; kode=$?; rm -f /tmp/kyora-unggah.cfg; exit $kode' sh "$batas" <"$berkas" >"$hasil" 2>/dev/null; then
    rm -f "$hasil"
    echo "  Backend tidak menjawab saat mengunggah berkas. Cek menu Server → Lihat log." >&2
    return 1
  fi
  KODE_HTTP="$(tail -n1 "$hasil" 2>/dev/null | tr -d '\r')"
  sed '$d' "$hasil" >"$hasil.badan" 2>/dev/null && mv "$hasil.badan" "$hasil"
  [[ "$KODE_HTTP" =~ ^[0-9]{3}$ ]] || KODE_HTTP="000"
  KODE="$KODE_HTTP" python3 -I -c 'import json,sys,os
kode=os.environ.get("KODE") or "?"
try: d=json.load(sys.stdin)
except Exception: sys.exit("  Jawaban backend tidak terbaca (HTTP %s)." % kode)
if isinstance(d,dict) and "error" in d: sys.exit("  Gagal (HTTP %s): %s" % (kode, d["error"]))
if kode[:1] in ("4","5"): sys.exit("  Backend menolak unggahan (HTTP %s)." % kode)
print(json.dumps(d.get("data") if isinstance(d,dict) else d))' <"$hasil"
  rc=$?
  rm -f "$hasil"
  return $rc
}

api_unduh_berkas() { # api_unduh_berkas JALUR FOLDER_TUJUAN [json] → path berkas .json.gz hasil di stdout
  # Kebalikan api_berkas: POST kecil, jawaban biner (gzip) disimpan ke folder tujuan.
  # Badan biner tidak pernah lewat variabel shell: curl di container cron menulisnya ke
  # berkas sementara container, lalu disalin utuh ke berkas sementara di folder tujuan
  # dan diganti nama setelah kode HTTP + magic gzip terbukti benar.
  local jalur="$1" folder="$2" badan="${3:-}" cfg hdr tmp kode rc nama tujuan sfx="$$"
  command -v python3 >/dev/null 2>&1 || { echo "  python3 diperlukan: apt install -y python3" >&2; return 1; }
  mkdir -p "$folder" || { echo "  Folder tujuan tidak bisa dibuat: $folder" >&2; return 1; }
  cfg="$(mktemp)" && hdr="$(mktemp)" && tmp="$(mktemp "$folder/.kyora-unduh.XXXXXX")" || return 1
  chmod 600 "$cfg" "$tmp"
  TK="$(env_ambil KYORA_API_TOKEN)" PT="$(env_ambil KYORA_PANEL_TOKEN)" JALUR="$jalur" BADAN="$badan" python3 -I -c 'import os
e=os.environ
def q(s): return "\"" + s.replace("\\","\\\\").replace("\"","\\\"") + "\""
c=["url = "+q("http://kyora:8787"+e["JALUR"]),"request = "+q("POST"),
   "header = "+q("x-kyora-token: "+e["TK"]),
   "header = "+q("x-kyora-panel: "+e["PT"])]
if e["BADAN"]: c+=["header = "+q("content-type: application/json"),"data-raw = "+q(e["BADAN"])]
print("\n".join(c))' >"$cfg" || { rm -f "$cfg" "$hdr" "$tmp"; echo "  Gagal menyiapkan permintaan." >&2; return 1; }
  if ! dc exec -T cron sh -c 'umask 077; cat > "/tmp/kyora-unduh-$1.cfg"' sh "$sfx" <"$cfg"; then
    rm -f "$cfg" "$hdr" "$tmp"
    echo "  Container cron tidak bisa menerima berkas (mati atau belum siap)." >&2
    return 1
  fi
  rm -f "$cfg"
  kode="$(dc exec -T cron sh -c 'curl -sS -m 900 -K "/tmp/kyora-unduh-$1.cfg" -D "/tmp/kyora-unduh-$1.hdr" -o "/tmp/kyora-unduh-$1.bin" -w "%{http_code}"; k=$?; rm -f "/tmp/kyora-unduh-$1.cfg"; exit $k' sh "$sfx" 2>/dev/null)"
  rc=$?
  if [ "$rc" -ne 0 ] || ! [[ "$kode" =~ ^[0-9]{3}$ ]] || [ "$kode" = "000" ]; then
    dc exec -T cron rm -f "/tmp/kyora-unduh-$sfx.hdr" "/tmp/kyora-unduh-$sfx.bin" >/dev/null 2>&1
    rm -f "$hdr" "$tmp"
    echo "  Backend tidak menjawab saat membuat backup. Cek menu Server → Lihat log." >&2
    return 1
  fi
  KODE_HTTP="$kode"
  dc exec -T cron cat "/tmp/kyora-unduh-$sfx.hdr" >"$hdr" 2>/dev/null
  if ! dc exec -T cron cat "/tmp/kyora-unduh-$sfx.bin" >"$tmp" 2>/dev/null; then
    dc exec -T cron rm -f "/tmp/kyora-unduh-$sfx.hdr" "/tmp/kyora-unduh-$sfx.bin" >/dev/null 2>&1
    rm -f "$hdr" "$tmp"
    echo "  Berkas backup gagal disalin dari container cron." >&2
    return 1
  fi
  dc exec -T cron rm -f "/tmp/kyora-unduh-$sfx.hdr" "/tmp/kyora-unduh-$sfx.bin" >/dev/null 2>&1
  if [[ "$kode" != 2* ]]; then
    # Badan jawaban bukan gzip melainkan JSON error.
    KODE="$kode" python3 -I -c 'import json,sys,os
kode=os.environ.get("KODE") or "?"
try: d=json.load(sys.stdin)
except Exception: sys.exit("  Jawaban backend tidak terbaca (HTTP %s)." % kode)
if isinstance(d,dict) and "error" in d: sys.exit("  Gagal (HTTP %s): %s" % (kode, d["error"]))
sys.exit("  Backend menolak permintaan (HTTP %s)." % kode)' <"$tmp" >&2
    rm -f "$hdr" "$tmp"
    return 1
  fi
  nama="$(grep -i '^x-kyora-backup-nama:' "$hdr" 2>/dev/null | head -n1 | cut -d: -f2- | tr -d '\r' | sed 's/^ *//')"
  rm -f "$hdr"
  nama="${nama##*/}"
  case "$nama" in ''|.|..|*[!A-Za-z0-9._-]*) nama="kyora-backup-$(date +%Y%m%d-%H%M%S).json.gz" ;; esac
  if [ ! -s "$tmp" ] || [ "$(head -c 2 "$tmp" | od -An -tx1 | tr -d ' \n')" != "1f8b" ]; then
    rm -f "$tmp"
    echo "  Jawaban backend bukan berkas gzip backup; tidak disimpan." >&2
    return 1
  fi
  tujuan="$folder/$nama"
  [ -e "$tujuan" ] && tujuan="$folder/${nama%.json.gz}-$(date +%H%M%S).json.gz"
  mv "$tmp" "$tujuan" && chmod 600 "$tujuan" || { rm -f "$tmp"; echo "  Gagal menyimpan berkas ke $tujuan" >&2; return 1; }
  printf '%s' "$tujuan"
}

js() { # js kunci=teks kunci:=json → objek JSON
  python3 -I -c 'import json,sys
d={}
for a in sys.argv[1:]:
    k,v=a.split("=",1)
    if k.endswith(":"): d[k[:-1]]=json.loads(v)
    else: d[k]=v
print(json.dumps(d))' "$@"
}

api() { # api METODE JALUR [json] → isi "data" di stdout; gagal → pesan di stderr
  local cfg hasil rc
  command -v python3 >/dev/null 2>&1 || { echo "  python3 diperlukan: apt install -y python3" >&2; return 1; }
  cfg="$(mktemp)" && hasil="$(mktemp)" || return 1
  chmod 600 "$cfg"
  if ! METODE="$1" JALUR="$2" BADAN="${3:-}" TK="$(env_ambil KYORA_API_TOKEN)" PT="$(env_ambil KYORA_PANEL_TOKEN)" python3 -I -c 'import os
e=os.environ
def q(s): return "\"" + s.replace("\\","\\\\").replace("\"","\\\"") + "\""
c=["url = "+q("http://kyora:8787"+e["JALUR"]),"request = "+q(e["METODE"]),
   "header = "+q("x-kyora-token: "+e["TK"]),"header = "+q("x-kyora-panel: "+e["PT"])]
if e["BADAN"]: c+=["header = "+q("content-type: application/json"),"data-raw = "+q(e["BADAN"])]
print("\n".join(c))' >"$cfg"; then
    rm -f "$cfg" "$hasil"
    echo "  Gagal menyiapkan permintaan (python3 bermasalah)." >&2
    return 1
  fi
  if ! curl_cron <"$cfg" >"$hasil"; then
    rm -f "$cfg" "$hasil"
    return 1
  fi
  rm -f "$cfg"
  KODE="$KODE_HTTP" python3 -I -c 'import json,sys,os
kode=os.environ.get("KODE") or "?"
try: d=json.load(sys.stdin)
except Exception: sys.exit("  Jawaban backend tidak terbaca (HTTP %s)." % kode)
if isinstance(d,dict) and "error" in d: sys.exit("  Gagal (HTTP %s): %s" % (kode, d["error"]))
if kode[:1] in ("4","5"): sys.exit("  Backend menolak permintaan (HTTP %s)." % kode)
print(json.dumps(d.get("data") if isinstance(d,dict) else d))' <"$hasil"
  rc=$?
  rm -f "$hasil"
  return $rc
}

kirim() { # kirim "pesan sukses" METODE JALUR [json]
  local psn="$1" r; shift
  r="$(api "$@")" || return 1
  printf '  %sok%s %s\n' "$C_HIJAU" "$C_MATI" "$psn"
}

# daftar JSON-array "label python" → ID[] & LABEL[]  (karakter kontrol dibuang)
daftar() { # daftar "$json" 'ekspresi_id' 'ekspresi_label'
  # Satu baris JSON yang bentuknya tak terduga TIDAK boleh mematikan seluruh menu.
  # Dulu `"|".join([...])` di ekspresi id melempar TypeError begitu backend mengirim
  # `public_id` sebagai angka (bigint), dan menu Premium/Blokir langsung mati dengan
  # traceback. Sekarang setiap medan dipaksa jadi teks, dan baris yang gagal dievaluasi
  # tetap ditampilkan (kosong) supaya sisanya masih bisa dipilih.
  ID=(); LABEL=()
  local i l
  while IFS=$'\t' read -r i l; do ID+=("$i"); LABEL+=("$l"); done < <(
    printf '%s' "$1" | EI="$2" EL="$3" python3 -I -c 'import json,sys,os,time
def tgl(ms):
    try: ms=float(ms)
    except (TypeError,ValueError): return "-"
    return time.strftime("%d-%m-%Y %H:%M",time.localtime(ms/1000)) if ms else "-"
def bersih(s): return "".join(c if c.isprintable() else " " for c in str(s))
try: d=json.load(sys.stdin)
except Exception: sys.exit(0)
if isinstance(d,dict): d=[d]
for x in d or []:
    if not isinstance(x,dict): continue
    g={"x":x,"tgl":tgl}
    keluaran=[]
    for kunci in ("EI","EL"):
        try: keluaran.append(bersih(eval(os.environ[kunci],g)))
        except Exception: keluaran.append("")
    print("\t".join(keluaran))')
}
uri() { python3 -I -c 'import sys,urllib.parse;print(urllib.parse.quote(sys.argv[1],safe=""))' "$1"; }

# ------------------------------------------------------------------ pengguna ---
UID_=""; UNAMA=""; UEMAIL=""; UPUB=""
cari_pengguna() { # pilih satu pengguna → UID_ UNAMA UEMAIL UPUB
  local q="" r
  printf '%sCari pengguna%s (nama / username / ID publik; kosong = terbaru)\n' "$C_TEBAL" "$C_MATI"
  read -r -p "  Cari: " q || return 1
  r="$(api GET "/users?q=$(uri "$q")")" || { jeda; return 1; }
  daftar "$r" '"|".join(str(x.get(k) or "") for k in ("id","email","public_id","name"))' \
    '"#%s  %s%s%s" % (x.get("public_id") or "-", x.get("name") or "-", "  ★premium" if x.get("premium_aktif") else "", "  ["+x["role"]+"]" if x.get("role")=="admin" else "")'
  [ "${#ID[@]}" -gt 0 ] || { echo "  Tidak ada pengguna yang cocok."; jeda; return 1; }
  pilih "Hasil pencarian" "${LABEL[@]}" || return 1
  IFS='|' read -r UID_ UEMAIL UPUB UNAMA <<<"${ID[$PILIH]}"
}

beri_premium() { # ke UID_
  local h
  minta_angka h "Berapa hari Premium untuk $UNAMA" 1 3650 || return 1
  kirim "$UNAMA mendapat $h hari Premium." POST /panel/premium "$(js "user_id=$UID_" "days:=$h")"
}
cabut_premium() { yakin "Hapus SEMUA Premium milik $UNAMA?" && kirim "Premium dihapus." POST /premium/revoke "$(js "user_id=$UID_")"; }
# ------------------------------------------------------------- gift Kyrstal ---
KYRSTAL_MAKS=1000000000000   # sama dengan batas /kyrstal/gift di backend

kirim_kyrstal() { # kirim_kyrstal ID_PUBLIK JUMLAH [nama] → konfirmasi, kirim, tampilkan saldo baru
  local id="$1" n="$2" siapa="${3:-}" r
  [[ "$id" =~ ^[0-9]{1,9}$ ]] || { echo "  ID publik harus angka (maks 9 digit)."; return 1; }
  if ! [[ "$n" =~ ^[0-9]{1,13}$ ]] || [ "$((10#$n))" -lt 1 ] || [ "$((10#$n))" -gt "$KYRSTAL_MAKS" ]; then
    echo "  Jumlah harus angka 1 sampai $KYRSTAL_MAKS."; return 1
  fi
  n=$((10#$n))
  yakin "Kirim $n Kyrstal ke ${siapa:+$siapa }#$id?" || return 1
  r="$(api POST /kyrstal/gift "$(js "target=$id" "jumlah:=$n")")" || return 1
  printf '%s' "$r" | OK="$C_HIJAU" NO="$C_MATI" N="$n" ID="$id" python3 -I -c 'import json,sys,os
d=json.load(sys.stdin) or {}; e=os.environ
f=lambda x: format(int(x), ",").replace(",", ".")
print("  %sok%s %s Kyrstal terkirim ke %s (#%s). Saldo sekarang: %s" % (e["OK"], e["NO"], f(e["N"]), d.get("nama") or "-", e["ID"], f(d.get("saldo") or 0)))'
}

beri_kyrstal() { # ke pengguna terpilih (UPUB)
  local n
  [ -n "$UPUB" ] || { echo "  Pengguna ini belum punya ID publik."; return 1; }
  minta_angka n "Jumlah Kyrstal untuk $UNAMA" 1 "$KYRSTAL_MAKS" || return 1
  kirim_kyrstal "$UPUB" "$n" "$UNAMA"
}

gift_kyrstal() { # menu gift Kyrstal: cari pengguna atau ketik ID publik
  local id="" n=""
  while pilih "Gift Kyrstal" "Cari pengguna (nama / username)" "Ketik ID publik langsung"; do
    if [ "$PILIH" = 0 ]; then
      cari_pengguna || continue
      beri_kyrstal
    else
      read -r -p "  ID publik tujuan (kosong = batal): " id || continue
      id="${id//[[:space:]]/}"; id="${id#\#}"
      [ -n "$id" ] || continue
      minta_angka n "Jumlah Kyrstal untuk #$id" 1 "$KYRSTAL_MAKS" && kirim_kyrstal "$id" "$n"
    fi
    jeda
  done
}

blokir() {
  local alasan="" h
  read -r -p "  Alasan blokir: " alasan || true
  [ -n "$alasan" ] || { echo "  Alasan wajib diisi."; return 1; }
  minta_angka h "Lama blokir dalam hari, 0 = permanen" 0 3650 || return 1
  [ "$h" = 0 ] || h=$(( ($(date +%s) + h*86400) * 1000 ))
  yakin "Blokir $UNAMA?" && kirim "$UNAMA diblokir." POST /bans "$(js "user_id=$UID_" "reason=$alasan" "until_ms:=$h")"
}
mute_akun() {
  local satuan="" jumlah="" alasan="" maks=1440
  pilih "Satuan durasi mute untuk $UNAMA" "Menit" "Jam" "Hari" || return 1
  case "$PILIH" in
    0) satuan="menit"; maks=43200 ;;
    1) satuan="jam";   maks=8760 ;;
    2) satuan="hari";  maks=365 ;;
  esac
  minta_angka jumlah "Lama mute dalam $satuan" 1 "$maks" || return 1
  read -r -p "  Alasan mute (opsional, Enter untuk lewati): " alasan || true
  yakin "Mute $UNAMA selama $jumlah $satuan?" && kirim "$UNAMA di-mute ($jumlah $satuan)." POST /mutes "$(js "user_id=$UID_" "duration:=$jumlah" "unit=$satuan" "reason=$alasan")"
}
jadikan_admin() {
  local tag=""
  read -r -p "  Label jabatan (mis. Moderator, boleh kosong): " tag || true
  yakin "Jadikan $UNAMA admin?" && kirim "$UNAMA sekarang admin." POST /admins "$(js "user_id=$UID_" "tag=$tag")"
}

menu_pengguna() {
  while cari_pengguna; do
    while pilih "$UNAMA  #${UPUB:--}  $UEMAIL" "Beri Premium (gift)" "Cabut Premium" "Kirim Kyrstal" \
        "Mute akun (kunci chat & komentar)" "Buka mute" "Blokir akun" "Buka blokir" "Jadikan admin" "Cabut admin"; do
      case "$PILIH" in
        0) beri_premium ;;
        1) cabut_premium ;;
        2) beri_kyrstal ;;
        3) mute_akun ;;
        4) yakin "Buka mute $UNAMA?" && kirim "Mute dibuka." DELETE /mutes "$(js "user_id=$UID_")" ;;
        5) blokir ;;
        6) yakin "Buka blokir $UNAMA?" && kirim "Blokir dibuka." DELETE /bans "$(js "user_id=$UID_")" ;;
        7) jadikan_admin ;;
        8) yakin "Cabut admin $UNAMA?" && kirim "Admin dicabut." DELETE /admins "$(js "email=$UEMAIL")" ;;
      esac
      jeda
    done
  done
}

# -------------------------------------------------------------- premium & gift ---
gift_semua() {
  local h
  minta_angka h "Berapa hari Premium untuk SEMUA pengguna" 1 365 || return 1
  yakin "Beri $h hari Premium ke SEMUA akun?" && kirim "Semua akun mendapat $h hari Premium." \
    POST /panel/premium "$(js "semua:=true" "days:=$h")"
}

giveaway() { # kartu klaim di Chat Global; biayanya diisikan dulu ke akun pemilik
  local r h n pesan="" saya total
  r="$(api GET /global/rooms)" || return 1
  r="$(printf '%s' "$r" | python3 -I -c 'import json,sys
d=json.load(sys.stdin)
d=d.get("rooms",[]) if isinstance(d,dict) else d
print(json.dumps([x for x in d if x.get("kind")!="announcement"]))')"
  daftar "$r" 'x["id"]' 'x.get("name") or x.get("title") or x["id"]'
  [ "${#ID[@]}" -gt 0 ] || { echo "  Belum ada room Chat Global."; return 1; }
  pilih "Giveaway di room mana?" "${LABEL[@]}" || return 1
  local room="${ID[$PILIH]}"
  minta_angka h "Hari Premium per orang" 1 30 || return 1
  minta_angka n "Jumlah pemenang (yang paling cepat klaim)" 1 100 || return 1
  read -r -p "  Pesan (boleh kosong): " pesan || true
  yakin "Kirim giveaway $h hari untuk $n orang?" || return 1
  saya="$(api GET /me)" || return 1
  saya="$(printf '%s' "$saya" | python3 -I -c 'import json,sys
d=json.load(sys.stdin); print((d.get("user") or d).get("id",""))')"
  [ -n "$saya" ] || { echo "  Akun pemilik tidak terbaca."; return 1; }
  total=$(( h*n + (h*n+1)/2 ))   # sama dengan potongan gift di server
  api POST /panel/premium "$(js "user_id=$saya" "days:=$total")" >/dev/null || return 1
  if ! kirim "Giveaway terkirim." POST /premium/gift "$(js "room=$room" "days:=$h" "slots:=$n" "message=$pesan")"; then
    echo "  Catatan: akun pemilik sudah diberi $total hari Premium untuk biaya giveaway."; return 1
  fi
}

daftar_premium() {
  local r
  r="$(api GET /premium/subscribers)" || { jeda; return 1; }
  daftar "$r" '"|".join([x["user_id"],"",x.get("public_id") or "",x.get("name") or "-"])' \
    '"%s  %s  · %s" % (x.get("name"), "sisa %d hari" % x["remaining_days"] if x["active"] else "habis", tgl(x["until"]))'
  [ "${#ID[@]}" -gt 0 ] || { echo "  Belum ada pengguna Premium."; jeda; return 0; }
  pilih "Pelanggan Premium" "${LABEL[@]}" || return 0
  IFS='|' read -r UID_ UEMAIL UPUB UNAMA <<<"${ID[$PILIH]}"
  pilih "$UNAMA" "Tambah hari Premium" "Cabut Premium" || return 0
  case "$PILIH" in 0) beri_premium ;; 1) cabut_premium ;; esac
  jeda
}

json_ambil() { # json_ambil "$json" ID KUNCI → nilai medan untuk satu baris
  printf '%s' "$1" | ID="$2" KEY="$3" python3 -I -c 'import json,sys,os
for x in json.load(sys.stdin) or []:
    if str(x.get("id")) == os.environ["ID"]:
        v=x.get(os.environ["KEY"], "")
        print("" if v is None else v); break'
}

lihat_bukti() { # lihat_bukti ID URL
  local id="$1" url="$2" f="/tmp/kyora-bukti-$1.img" internal=""
  [ -n "$url" ] || { echo "  Bukti bayar tidak tersedia."; return 0; }
  case "$url" in
    /*) internal="http://kyora:8787${url}"; url="$(env_ambil PUBLIC_URL)${url}" ;;
  esac
  printf '  Bukti: %s\n' "$url"
  if ! curl -fsSL -m 60 "$url" -o "$f" 2>/dev/null; then
    # Bukti media baru disajikan backend sendiri; jalur internal dipakai bila domain publik
    # belum bisa dihubungi dari VPS (mis. DNS/HTTPS belum siap).
    local coba="${internal:-$url}"
    if ! dc exec -T cron curl -fsSL -m 60 "$coba" > "$f" 2>/dev/null; then
      echo "  Tidak bisa mengunduh bukti. Buka tautan di atas lewat browser."
      return 0
    fi
  fi
  [ -s "$f" ] || { echo "  Berkas bukti kosong."; return 0; }
  if command -v chafa >/dev/null 2>&1; then
    chafa --size 60x28 "$f" 2>/dev/null && return 0
  elif command -v viu >/dev/null 2>&1; then
    viu -w 60 "$f" 2>/dev/null && return 0
  fi
  printf '  Bukti diunduh ke %s (%s).\\n' "$f" "$(file -b "$f" 2>/dev/null || echo 'gambar')"
  printf '  Buka dengan: scp USER@IP_VPS:%s .\\n' "$f"
}

baca_qris_gambar() { # baca_qris_gambar BERKAS → payload QRIS di stdout
  local f="$1" isi=""
  if command -v zbarimg >/dev/null 2>&1; then
    isi="$(zbarimg --quiet --raw "$f" 2>/dev/null | grep -m1 '^000201' || true)"
  fi
  if [ -z "$isi" ] && python3 -c 'import cv2' >/dev/null 2>&1; then
    isi="$(python3 -I -c 'import cv2,sys
img=cv2.imread(sys.argv[1]); d=cv2.QRCodeDetector(); v,_,_=d.detectAndDecode(img); print(v or "")' "$f" 2>/dev/null || true)"
  fi
  if [ -z "$isi" ] && python3 -c 'from pyzbar.pyzbar import decode; from PIL import Image' >/dev/null 2>&1; then
    isi="$(python3 -I -c 'from pyzbar.pyzbar import decode; from PIL import Image; import sys
for x in decode(Image.open(sys.argv[1])):
    v=x.data.decode("utf-8","ignore")
    if v.startswith("000201"): print(v); break' "$f" 2>/dev/null || true)"
  fi
  # Buang hanya baris baru/tab dan spasi di tepi; spasi di dalam nama merchant adalah
  # bagian payload QRIS dan ikut dihitung CRC.
  isi="$(printf '%s' "$isi" | tr -d '\r\n\t')"
  isi="${isi#"${isi%%[![:space:]]*}"}"
  isi="${isi%"${isi##*[![:space:]]}"}"
  [ -n "$isi" ] || return 1
  printf '%s' "$isi"
}

transaksi() {
  local r="" id="" alasan="" url=""
  while true; do
    r="$(api GET '/premium/requests?status=pending')" || { jeda; return 1; }
    daftar "$r" 'x["id"]' '"%s  ·  %s  ·  %s  ·  Rp%s  ·  %s" % (tgl(x["created_at"]), x.get("name") or "-", x.get("package_name") or "-", x.get("amount") or 0, x.get("note") or "tanpa catatan")'
    if [ "${#ID[@]}" -eq 0 ]; then
      echo "  Tidak ada pengajuan yang menunggu."
      return 0
    fi
    pilih "Pengajuan Premium menunggu" "${LABEL[@]}" || return 0
    id="${ID[$PILIH]}"
    url="$(json_ambil "$r" "$id" proof_url)"
    printf '\n  %s\n' "${LABEL[$PILIH]}"
    printf '  ID pengguna: %s\n' "$(json_ambil "$r" "$id" user_id)"
    printf '  Durasi     : %s hari\n' "$(json_ambil "$r" "$id" duration_days)"
    printf '  Catatan    : %s\n\n' "$(json_ambil "$r" "$id" note)"
    pilih "Aksi" "Setujui (aktifkan Premium)" "Tolak (simpan alasan)" "Lihat bukti bayar" "Kembali" || continue
    case "$PILIH" in
      0)
        yakin "Setujui pengajuan ini dan aktifkan Premium?" || continue
        api POST /premium/requests/decide "$(js "id=$id" "approve:=true")" >/dev/null \
          && printf '  %sok%s Pengajuan disetujui; Premium pengguna sudah aktif.\n' "$C_HIJAU" "$C_MATI"
        jeda ;;
      1)
        read -r -p "  Alasan penolakan [Bukti pembayaran tidak valid]: " alasan || true
        [ -n "$alasan" ] || alasan="Bukti pembayaran tidak valid"
        yakin "Tolak pengajuan dengan alasan: $alasan?" || continue
        api POST /premium/requests/decide "$(js "id=$id" "approve:=false" "reason=$alasan")" >/dev/null \
          && printf '  %sok%s Pengajuan ditolak dan alasan disimpan.\n' "$C_HIJAU" "$C_MATI"
        jeda ;;
      2) lihat_bukti "$id" "$url"; jeda ;;
      *) continue ;;
    esac
  done
}

riwayat_transaksi() {
  local r
  while pilih "Riwayat transaksi Premium" "Menunggu" "Berhasil" "Ditolak" "Semua"; do
    local st=(pending approved rejected all)
    r="$(api GET "/premium/requests?status=${st[$PILIH]}")" || { jeda; continue; }
    daftar "$r" 'x["id"]' '"%s  %s  Rp%s  %s  %s" % (tgl(x["created_at"]), x["name"], x["amount"], x["package_name"], x["status"])'
    [ "${#ID[@]}" -gt 0 ] || { echo "  Kosong."; jeda; continue; }
    pilih "Pilih untuk dihapus dari riwayat" "${LABEL[@]}" || continue
    yakin "Hapus riwayat: ${LABEL[$PILIH]}?" && kirim "Riwayat dihapus." POST /premium/history/delete "$(js "ids:=[\"${ID[$PILIH]}\"]")"
    jeda
  done
}

qris() {
  local r masukan="" baru="" resp="" media_id="" media_baru="" berkas="" mime="" up=""
  r="$(api GET /premium/qris-setting)" || return 1
  media_id="$(printf '%s' "$r" | python3 -I -c 'import json,sys
d=json.load(sys.stdin); print(d.get("media_id") or "")')"
  printf '%s' "$r" | python3 -I -c 'import json,sys
d=json.load(sys.stdin)
print("  QRIS aktif : %s (%s) %s" % (d.get("merchant") or "-", d.get("city") or "-", "buatan sendiri" if d.get("custom") else "bawaan"))
print("  Payload    : %s..." % (d.get("payload") or "")[:60])
print("  Gambar     : %s" % ((d.get("media_url") or "belum ada (hanya payload teks)")))'
  printf '\n  Tempel teks payload QRIS, atau tulis lokasi berkas gambar (PNG/JPG/WebP).\n'
  printf '  Gambar akan disimpan ke database (media kind=qris), jadi berkas di VPS boleh dihapus.\n'
  printf '  Ketik "bawaan" untuk kembali ke QRIS bawaan, kosong = batal.\n\n'
  read -r -p "  QRIS: " masukan || true
  [ -n "$masukan" ] || { echo "  Dibatalkan."; return 0; }
  if [ "$masukan" = "bawaan" ]; then
    baru=""
    media_id=""
  elif [ -f "${masukan/#\~/$HOME}" ]; then
    berkas="${masukan/#\~/$HOME}"
    mime="$(file --mime-type -b "$berkas" 2>/dev/null || true)"
    # `file` tidak selalu terpasang di VPS minimal — tebak dari ekstensi sebagai cadangan.
    if [ -z "$mime" ]; then
      case "${berkas##*.}" in
        png|PNG) mime="image/png" ;;
        webp|WEBP) mime="image/webp" ;;
        jpg|JPG|jpeg|JPEG) mime="image/jpeg" ;;
      esac
    fi
    case "$mime" in
      image/jpeg|image/png|image/webp) ;;
      *) echo "  Berkas bukan JPEG/PNG/WebP: ${mime:-tidak dikenal}"; return 1 ;;
    esac
    baru="$(baca_qris_gambar "$berkas" || true)"
    if [ -z "$baru" ]; then
      echo "  QR tidak bisa dibaca dari gambar (zbarimg/cv2/pyzbar tidak tersedia atau gambar kurang jelas)."
      read -r -p "  Tempel teks payload QRIS sebagai gantinya (kosong = batal): " baru || true
    fi
  else
    baru="$masukan"
  fi
  baru="$(printf '%s' "$baru" | tr -d '\r\n\t')"
  baru="${baru#"${baru%%[![:space:]]*}"}"
  baru="${baru%"${baru##*[![:space:]]}"}"
  [ -n "$baru" ] || [ "$masukan" = "bawaan" ] || { echo "  Payload kosong. Dibatalkan."; return 0; }

  yakin "Simpan QRIS ini? Server akan memvalidasi CRC16 dan awalan 000201." || return 0

  # Unggah gambar QRIS ke database lebih dulu (bila ada berkas). Kalau gagal, payload tetap
  # disimpan dan gambar lama (bila ada) dipertahankan — Panel tidak bergantung pada berkas disk.
  if [ -n "$berkas" ]; then
    printf '  Mengunggah gambar QRIS ke database…\n'
    if up="$(api_berkas /panel/qris "$berkas" "$mime")"; then
      media_baru="$(printf '%s' "$up" | python3 -I -c 'import json,sys
d=json.load(sys.stdin); print(d.get("id") or "")')"
      [ -n "$media_baru" ] && media_id="$media_baru"
      printf '  %sok%s Gambar QRIS tersimpan di database (%s).\n' "$C_HIJAU" "$C_MATI" "$media_id"
    else
      printf '  %sPeringatan:%s gambar QRIS tidak tersimpan; payload tetap disimpan.\n' "$C_KUNING" "$C_MATI"
    fi
  fi

  # Validasi & simpan dilakukan backend (periksaQris + crc16Qris) supaya aturannya sama
  # dengan aplikasi. Payload yang tidak sah ditolak sebelum app_settings diubah.
  if [ -n "$media_id" ]; then
    resp="$(api PUT /premium/qris-setting "$(js "payload=$baru" "media_id=$media_id")")" || { echo "  QRIS tidak disimpan."; return 1; }
  else
    resp="$(api PUT /premium/qris-setting "$(js "payload=$baru")")" || { echo "  QRIS tidak disimpan."; return 1; }
  fi

  printf '\n'
  printf '%s' "$resp" | python3 -I -c 'import json,sys
d=json.load(sys.stdin)
print("  Merchant : %s" % (d.get("merchant") or "-"))
print("  Kota     : %s" % (d.get("city") or "-"))
print("  Gambar   : %s" % (d.get("media_url") or "payload teks saja"))
print("  Status   : %s" % ("QRIS sendiri" if d.get("custom") else "QRIS bawaan"))'
  printf '\n  %sPenting:%s QRIS statis hanya menyimpan identitas merchant. Nominal TIDAK disimpan\n' "$C_KUNING" "$C_MATI"
  printf '  di QRIS ini; server membuat QRIS dinamis per paket (tag 01=12 + nominal tag 54 + CRC).\n'
  printf '  Periksa nama merchant dan kota di atas sudah benar sebelum dipakai pembeli.\n\n'
  printf '  Daftar paket (bawaan + tambahan dari Kelola Premium):\n'
  sql_pg "SELECT id, name, price, duration_days, 'bawaan' AS jenis FROM public.packages
          UNION ALL
          SELECT c->>'id', c->>'name', (c->>'price')::int, (c->>'duration_days')::int, 'tambahan'
            FROM public.app_settings s, jsonb_array_elements(
                 CASE WHEN jsonb_typeof(s.value->'custom') = 'array' THEN s.value->'custom' ELSE '[]'::jsonb END) c
           WHERE s.key = 'premium_pricing'
          ORDER BY 4, 3" 2>/dev/null | sed 's/^/    /' || true
  printf '\n  Pratinjau QRIS dinamis per paket (nominal + payload hasil konversi):\n'
  printf '%s' "$resp" | python3 -I -c 'import json,sys
d=json.load(sys.stdin)
for p in d.get("packages", []):
    print("    %-10s Rp%-7s %-10s %s..." % (p.get("id"), p.get("amount"), p.get("name"), (p.get("qris_payload") or "")[:48]))'
}

# --------------------------------------------------- limit & reset gift ---
# Semua angka disimpan di app_settings.gift_limits dan langsung berlaku (cache backend ≤15 dtk).
# Satu menu untuk SEMUA jendela: gift ke user yang sama, giveaway Chat Global, giveaway Komentar,
# dan klaim. `reset_jam` (WIB) berlaku untuk semuanya.
limit_gift() {
  local r v jg kh rj km baru catatan
  while true; do
    # Nilai awal = bawaan backend. Bila /settings gagal atau gift_limits masih kosong,
    # menu TETAP terbuka dengan angka bawaan; dulu `read` gagal dan `printf '%02d' ""`
    # melempar "integer expression expected" sehingga seluruh menu mati.
    jg=7; kh=30; rj=6; km=30; catatan=""
    r="$(api GET /settings 2>/dev/null)" || r=""
    v=""
    if [ -n "$r" ]; then
      v="$(printf '%s' "$r" | python3 -I -c 'import json,sys
try: d=json.load(sys.stdin) or {}
except Exception: sys.exit(0)
g=d.get("gift_limits") or {}
if not isinstance(g,dict): g={}
def n(k,b,mn,mx):
    try: x=int(g.get(k,b))
    except Exception: x=b
    return x if mn<=x<=mx else b
print(n("jendela_gift_hari",7,1,30),
      n("klaim_hari",30,1,365),
      n("reset_jam",6,0,23),n("premium_maks_hari",30,0,3650))' 2>/dev/null)"
    fi
    if [[ "$v" =~ ^[0-9]+\ [0-9]+\ [0-9]+\ [0-9]+$ ]]; then
      read -r jg kh rj km <<<"$v"
    else
      catatan="  (setelan belum terbaca · memakai nilai bawaan)"
    fi
    local rjt; rjt="$(printf '%02d.00' "$rj")"
    pilih "$(printf 'Limit & Reset — batas klaim\\n  Angka di kanan = nilai sekarang · reset %02d.00 WIB%s' "$rj" "$catatan")" \
        "Hitungan limit diulang tiap · ${jg} hari" \
        "Batas klaim per akun · ${kh} hari" \
        "Jam reset harian · ${rjt} WIB" \
        "Klaim ditutup bila Premium ≥ · $([ "$km" -eq 0 ] && echo nonaktif || echo "$km hari")" \
        "Lihat jam reset berikutnya" || return 0
    case "$PILIH" in
      0) tanya_angka baru "Hitungan limit diulang tiap berapa hari" "Berlaku untuk klaim giveaway. Bawaan 7 hari." 1 30 || { jeda; continue; }
         setelan gift_limits "jendela_gift_hari:=$baru" ;;
      1) tanya_angka baru "Batas klaim per akun" "Paling banyak hari Premium yang boleh diterima satu akun per hitungan." 1 365 || { jeda; continue; }
         setelan gift_limits "klaim_hari:=$baru" ;;
      2) tanya_angka baru "Jam reset harian (WIB)" "Berlaku untuk semua batas di atas. 6 = pukul 06.00 WIB." 0 23 || { jeda; continue; }
         setelan gift_limits "reset_jam:=$baru" ;;
      3) tanya_angka baru "Klaim ditutup bila sisa Premium mencapai (hari)" "Misal 30: yang masih punya Premium 30 hari ke atas tidak bisa klaim; di bawah itu hanya mengisi sampai 30 hari. 0 = tidak pernah ditutup." 0 3650 || { jeda; continue; }
         setelan gift_limits "premium_maks_hari:=$baru" ;;
      4) python3 -I -c 'import sys,datetime as dt
rj,jg,kh,km=map(int,sys.argv[1:5])
tz=dt.timezone(dt.timedelta(hours=7))
ms=int(dt.datetime.now(tz=tz).timestamp()*1000)
def fmt(t): return dt.datetime.fromtimestamp(t/1000,tz).strftime("%d-%m-%Y jam %H.%M WIB")
print("  Batas yang berlaku sekarang:")
print("    Gift pribadi    : tanpa batas hari & kiriman")
print("    Giveaway        : maks 30 hari per orang, tanpa batas kiriman")
print("    Klaim           : maks %d hari, hitungan diulang tiap %d hari" % (kh, jg))
print("    Klaim tutup     : %s" % ("tidak pernah" if km == 0 else "bila sisa Premium %d hari atau lebih" % km))
for nama,n in (("Limit",jg),):
    blok=n*86400000
    geser=(7-rj)*3600000
    start=((ms+geser)//blok)*blok-geser
    print("    %s: sekarang dihitung sejak %s, penuh lagi %s" % (nama,fmt(start),fmt(start+blok)))' "$rj" "$jg" "$kh" "$km" ;;
    esac
    jeda
  done
}

# ------------------------------------------------------- hadiah naik level ---
# Hanya DUA angka, disimpan di app_settings.reward_level dan langsung berlaku (cache backend ≤15 dtk):
#   kyrstal_per_level   — Kyrstal tiap naik 1 level TONTONAN; gift/giveaway tidak memberi Kyrstal (bawaan 250).
#   level_per_hari_gift — level yang didapat PEMBERI tiap 1 hari Premium yang diberikan (bawaan 3).
hadiah_level() {
  local r v kp lp baru catatan
  while true; do
    kp=30; lp=3; catatan=""
    r="$(api GET /settings 2>/dev/null)" || r=""
    v=""
    if [ -n "$r" ]; then
      v="$(printf '%s' "$r" | python3 -I -c 'import json,sys
try: d=json.load(sys.stdin) or {}
except Exception: sys.exit(0)
g=d.get("reward_level") or {}
if not isinstance(g,dict): g={}
def n(k,b,mx):
    try: x=int(g.get(k,b))
    except Exception: x=b
    return x if 0<=x<=mx else b
print(n("kyrstal_per_level",250,100000), n("level_per_hari_gift",3,100))' 2>/dev/null)"
    fi
    if [[ "$v" =~ ^[0-9]+\ [0-9]+$ ]]; then read -r kp lp <<<"$v"; else catatan="  (setelan belum terbaca · memakai nilai bawaan)"; fi
    pilih "$(printf 'Hadiah naik level\n  Angka di kanan = nilai sekarang%s' "$catatan")" \
        "Kyrstal tiap naik 1 level (tonton) · ${kp}" \
        "Level untuk pemberi tiap 1 hari Premium · ${lp}" || return 0
    case "$PILIH" in
      0) tanya_angka baru "Kyrstal tiap naik 1 level" "Hanya untuk tonton (gift/giveaway tanpa Kyrstal). Bawaan 30. 0 = tanpa Kyrstal." 0 100000 || { jeda; continue; }
         setelan reward_level "kyrstal_per_level:=$baru" ;;
      1) tanya_angka baru "Level yang didapat pemberi per 1 hari Premium" "Tiap hari Premium yang diberikan lewat giveaway. Bawaan 3. 0 = tanpa bonus level." 0 100 || { jeda; continue; }
         setelan reward_level "level_per_hari_gift:=$baru" ;;
    esac
    jeda
  done
}

menu_premium() {
  while pilih "Premium & Gift" "Gift Premium ke satu pengguna" "Gift Premium ke SEMUA pengguna" \
      "Giveaway klaim di Chat Global" "Daftar pelanggan Premium" \
      "Pengajuan Premium (setujui/tolak)" "Riwayat transaksi" "Ganti / unggah QRIS" \
      "Limit & Reset klaim" "Gift Kyrstal" "Hadiah naik level (Kyrstal & level gift)"; do
    case "$PILIH" in
      0) cari_pengguna || continue; beri_premium; jeda ;;
      1) gift_semua; jeda ;;
      2) giveaway; jeda ;;
      3) daftar_premium ;;
      4) transaksi ;;
      5) riwayat_transaksi ;;
      6) qris; jeda ;;
      7) limit_gift ;;
      8) gift_kyrstal ;;
      9) hadiah_level ;;
    esac
  done
}

# ------------------------------------------------------- blokir, mute & admin ---
menu_blokir() {
  local r
  while pilih "Blokir & Mute akun"       "Cari pengguna untuk di-mute (menit/jam/hari)"       "Daftar yang di-mute (buka mute)"       "Cari pengguna untuk diblokir"       "Daftar yang diblokir (buka blokir)"; do
    case "$PILIH" in
      0) cari_pengguna && { mute_akun; jeda; } ;;
      1) r="$(api GET /mutes)" || { jeda; continue; }
         daftar "$r" 'x["user_id"]' '"%s  · %s  · sampai %s" % (x.get("name") or x.get("email"), x.get("reason") or "tanpa alasan", tgl(x["until_ms"]))'
         [ "${#ID[@]}" -gt 0 ] || { echo "  Tidak ada akun yang sedang di-mute."; jeda; continue; }
         pilih "Pilih untuk dibuka mute-nya" "${LABEL[@]}" || continue
         yakin "Buka mute ${LABEL[$PILIH]}?" && kirim "Mute dibuka." DELETE /mutes "$(js "user_id=${ID[$PILIH]}")"
         jeda ;;
      2) cari_pengguna && { blokir; jeda; } ;;
      3) r="$(api GET /bans)" || { jeda; continue; }
         daftar "$r" 'x["user_id"]' '"%s  · %s  · %s" % (x.get("name") or x.get("email"), x.get("reason"), "permanen" if not x.get("until_ms") else "sampai "+tgl(x["until_ms"]))'
         [ "${#ID[@]}" -gt 0 ] || { echo "  Tidak ada akun yang diblokir."; jeda; continue; }
         pilih "Pilih untuk dibuka blokirnya" "${LABEL[@]}" || continue
         yakin "Buka blokir ${LABEL[$PILIH]}?" && kirim "Blokir dibuka." DELETE /bans "$(js "user_id=${ID[$PILIH]}")"
         jeda ;;
    esac
  done
}

menu_admin() {
  local r
  while pilih "Admin" "Tambah admin" "Daftar admin (cabut)"; do
    case "$PILIH" in
      0) cari_pengguna && { jadikan_admin; jeda; } ;;
      1) r="$(api GET /admins)" || { jeda; continue; }
         daftar "$r" 'x.get("email")' '"%s  %s%s" % (x.get("name") or x.get("email"), x.get("tag"), "  (pemilik)" if x.get("isOwner") else "")'
         [ "${#ID[@]}" -gt 0 ] || { echo "  Belum ada admin."; jeda; continue; }
         pilih "Pilih admin untuk dicabut" "${LABEL[@]}" || continue
         yakin "Cabut admin ${LABEL[$PILIH]}?" && kirim "Admin dicabut." DELETE /admins "$(js "email=${ID[$PILIH]}")"
         jeda ;;
    esac
  done
}

# ------------------------------------------------- pengumuman, perawatan, dll ---
setelan() { # setelan KUNCI kunci:=json... → gabung dengan nilai lama lalu simpan
  local kunci="$1" lama baru tambah; shift
  lama="$(api GET /settings)" || return 1
  # Balasan kosong / bukan JSON tidak boleh menghasilkan traceback python: anggap saja
  # belum ada setelan, lalu simpan nilai baru apa adanya.
  [ -n "$lama" ] || lama="{}"
  tambah="$(js "$@")" || return 1
  baru="$(printf '%s' "$lama" | K="$kunci" T="$tambah" python3 -I -c 'import json,sys,os
try: d=json.load(sys.stdin) or {}
except Exception: d={}
v=d.get(os.environ["K"]) or {}
if not isinstance(v,dict): v={}
v.update(json.loads(os.environ["T"]))
print(json.dumps({"key":os.environ["K"],"value":v}))')" || { echo "  Gagal menyiapkan setelan."; return 1; }
  kirim "Pengaturan disimpan." PUT /settings "$baru"
}

perawatan() {
  pilih "Mode perawatan" "Nyalakan" "Matikan" || return 0
  if [ "$PILIH" = 1 ]; then setelan maintenance "enabled:=false"; return; fi
  local pesan="" jam
  read -r -p "  Pesan untuk pengguna (kosong = bawaan): " pesan || true
  minta_angka jam "Selama berapa jam, 0 = sampai dimatikan" 0 720 || return 1
  [ "$jam" = 0 ] || jam=$(( ($(date +%s) + jam*3600) * 1000 ))
  yakin "Kunci aplikasi untuk semua pengguna?" && setelan maintenance "enabled:=true" "message=$pesan" "until_ms:=$jam"
}

popup_umum() {
  pilih "Popup pengumuman" "Buat popup baru" "Matikan popup" || return 0
  if [ "$PILIH" = 1 ]; then setelan broadcast "enabled:=false"; return; fi
  local j="" p="" l=""
  read -r -p "  Judul: " j || true
  read -r -p "  Isi: " p || true
  read -r -p "  Tautan (boleh kosong): " l || true
  [ -n "$j$p" ] || { echo "  Kosong, dibatalkan."; return 1; }
  setelan broadcast "enabled:=true" "id=panel-$(date +%s)" "title=$j" "message=$p" "link=$l"
}

push_semua() {
  local j="" p=""
  read -r -p "  Judul notifikasi: " j || true
  read -r -p "  Isi: " p || true
  [ -n "$j" ] && [ -n "$p" ] || { echo "  Judul dan isi wajib."; return 1; }
  yakin "Kirim notifikasi ke semua perangkat?" && kirim "Notifikasi dikirim." POST /panel/push "$(js "title=$j" "body=$p")"
}

donasi() {
  local u=""
  read -r -p "  Tautan Saweria (kosong = hapus): " u || true
  yakin "Simpan?" && setelan donation "saweria_url=$u"
}

masukan() {
  local r
  r="$(api GET /system/feedback)" || return 1
  daftar "$r" 'x.get("id")' '(x.get("body") or "")[:300]'
  [ "${#ID[@]}" -gt 0 ] || { echo "  Belum ada masukan."; return 0; }
  pilih "Masukan pengguna (pilih untuk baca)" "${LABEL[@]}" || return 0
  printf '%s\n' "${LABEL[$PILIH]}" | fold -s -w "$LEBAR"
  api POST /system/feedback/read '{}' >/dev/null || true
}

menu_aplikasi() {
  while pilih "Aplikasi" "Mode perawatan" "Popup pengumuman" "Notifikasi ke semua pengguna" \
      "Tautan donasi" "Masukan pengguna"; do
    case "$PILIH" in
      0) perawatan ;;
      1) popup_umum ;;
      2) push_semua ;;
      3) donasi ;;
      4) masukan ;;
    esac
    jeda
  done
}

# -------------------------------------------------------------- server & domain ---
ubah_env() { # ubah_env KUNCI "keterangan"
  local v="" keluaran
  printf '  %s\n  Sekarang: %s\n' "$2" "$(env_ambil "$1")"
  read -r -p "  Nilai baru (kosong = batal): " v || true
  [ -n "$v" ] || { echo "  Dibatalkan."; return 0; }
  if ! env_paksa "$1" "$v"; then
    echo "  Gagal menulis $ENV_FILE (periksa izin berkas)." >&2
    return 1
  fi
  # Jangan telan pesan docker compose: kalau backend gagal dinyalakan, pengguna harus
  # melihat alasannya (port bentrok, image rusak, .env tidak valid, ...).
  if keluaran="$(dc up -d kyora 2>&1)"; then
    echo "  Disimpan, backend dinyalakan ulang."
  else
    printf '  %sxx Nilai tersimpan, tetapi backend GAGAL dinyalakan ulang:%s\n' "$C_MERAH" "$C_MATI" >&2
    printf '%s\n' "$keluaran" | sed 's/^/    /' >&2
    printf '  Perbaiki .env atau jalankan menu Server → Lihat log.\n' >&2
    return 1
  fi
}

jalankan_langkah() { # jalankan_langkah "[1/5] Label" perintah...
  local label="$1"; shift
  local log pid rc mulai kini detik i=0
  local -a frame=('⠋' '⠙' '⠹' '⠸' '⠼' '⠴' '⠦' '⠧' '⠇' '⠏')
  log="$(mktemp)" || return 1
  mulai=$(date +%s)
  "$@" >"$log" 2>&1 &
  pid=$!
  if [ -t 1 ]; then
    printf '\033[?25l'
    while kill -0 "$pid" 2>/dev/null; do
      kini=$(date +%s); detik=$((kini - mulai))
      printf '\r  %s%s%s %s %s(%ds)%s\033[K' "$C_BIRU" "${frame[$((i % 10))]}" "$C_MATI" "$label" "$C_REDUP" "$detik" "$C_MATI"
      i=$((i + 1))
      sleep 0.1
    done
    printf '\033[?25h'
  else
    printf '  ... %s\n' "$label"
  fi
  wait "$pid"; rc=$?
  kini=$(date +%s); detik=$((kini - mulai))
  if [ "$rc" -eq 0 ]; then
    printf '\r  %s✓%s %s %s(%ds)%s\033[K\n' "$C_HIJAU" "$C_MATI" "$label" "$C_REDUP" "$detik" "$C_MATI"
    rm -f "$log"
    return 0
  fi
  printf '\r  %s✗%s %s %s(%ds)%s\033[K\n' "$C_MERAH" "$C_MATI" "$label" "$C_REDUP" "$detik" "$C_MATI" >&2
  printf '\n  %sxx Update GAGAL pada langkah: %s%s\n' "$C_MERAH" "$label" "$C_MATI" >&2
  tail -n 20 "$log" | sed 's/^/    /' >&2
  printf '  Backend yang lama tetap berjalan. Perbaiki penyebabnya lalu ulangi.\n' >&2
  rm -f "$log"
  return 1
}

perbarui_backend() {
  # Migrasi database dijalankan SEBELUM build: backend baru tidak boleh hidup di skema lama.
  printf '%sPerbarui Backend%s  (git pull → migrasi → build → reload)\n\n' "$C_TEBAL" "$C_MATI"
  printf '  Repo: %s (branch %s)\n' "$(git -C "$DIR/.." remote get-url origin 2>/dev/null || echo '-')" "$(git -C "$DIR/.." rev-parse --abbrev-ref HEAD 2>/dev/null || echo '-')"
  yakin "Perbarui backend sekarang? (backup ringkas dibuat dulu)" || return 0
  jalankan_langkah "[0/5] Backup ringkas pra-update" bash "$DIR/backup.sh" --ringkas || printf '  !! Backup pra-update gagal; pembaruan tetap dilanjutkan.\n'
  jalankan_langkah "[1/5] Menarik pembaruan repo (git pull)" git -C "$DIR/.." pull --ff-only || return 1
  jalankan_langkah "[2/5] Menerapkan migrasi database" bash "$DIR/migrasi.sh" || return 1
  jalankan_langkah "[3/5] Membangun ulang & menyalakan backend (kyora)" dc up -d --build kyora || return 1
  jalankan_langkah "[4/5] Memuat ulang PostgREST" dc restart postgrest || return 1
  jalankan_langkah "[5/5] Memuat ulang Caddy" dc restart caddy || return 1
  # Panel yang sedang jalan masih memakai kode lama: muat ulang supaya menu baru muncul.
  printf '\n  %sok Update selesai.%s Panel akan dibuka ulang.\n' "$C_HIJAU" "$C_MATI"
  jeda
  exec bash "$DIR/panel.sh"
}

menu_server() {
  while pilih "Server & Domain" "Ganti domain / IP" "Cek DNS domain" "Restart service" "Lihat log" \
      "Backup penuh" "Run SQL (sql/ baru)" "Email Developer utama" "Email admin bawaan" \
      "Edit .env" "Perbarui backend (git pull + build)"; do
    case "$PILIH" in
      0) ganti_alamat ;;
      1) menu_cek_dns ;;
      2) menu_restart ;;
      3) menu_log ;;
      4) backup_penuh ;;
      5) sql_jalan ;;
      6) ubah_env KYORA_OWNER_EMAILS "Email Developer utama (pisahkan dengan koma). Akunnya harus sudah pernah login." ;;
      7) ubah_env KYORA_ADMIN_EMAILS "Email admin bawaan (pisahkan dengan koma)." ;;
      8) menu_env ;;
      9) perbarui_backend ;;
    esac
    jeda
  done
}

siapkan_panel() { # pasang KYORA_PANEL_TOKEN sekali; backend perlu dibangun ulang
  [ -n "$(env_ambil KYORA_PANEL_TOKEN)" ] && return 0
  command -v python3 >/dev/null 2>&1 || { echo "python3 diperlukan: apt install -y python3" >&2; exit 1; }
  echo "Menyiapkan akses panel (sekali saja, membangun ulang backend)..."
  env_paksa KYORA_PANEL_TOKEN "$(openssl rand -hex 32)"
  if ! { dc up -d --build kyora cron && dc up -d --force-recreate caddy; }; then
    env_hapus KYORA_PANEL_TOKEN
    echo "Gagal membangun backend. Perbaiki pesan di atas lalu jalankan lagi." >&2; exit 1
  fi
  # Token baru hanya berguna kalau backend benar-benar MEMBACA-nya. Backend perlu waktu
  # boot setelah build, jadi tunggu sampai satu rute khusus panel menjawab (maks ~60 dtk).
  # Dulu token ditulis lalu dianggap beres; kalau build memakai cache lama, semua menu
  # panel gagal 403 tanpa penjelasan.
  local i
  printf '  Menunggu backend menerima token panel '
  for i in $(seq 1 30); do
    if api GET '/panel/check' >/dev/null 2>&1; then
      printf '\n  %sok Token panel diterima backend.%s\n' "$C_HIJAU" "$C_MATI"
      return 0
    fi
    printf '.'
    sleep 2
  done
  printf '\n'
  printf '  %sxx Token panel BELUM diterima backend.%s\n' "$C_MERAH" "$C_MATI" >&2
  printf '  Coba: docker compose up -d --build --force-recreate kyora cron\n' >&2
  printf '  Lalu buka menu Server → Diagnosa untuk melihat penyebabnya.\n' >&2
  return 1
}
env_hapus() { local t; t=$(mktemp "$ENV_FILE.XXXXXX") && grep -v "^$1=" "$ENV_FILE" > "$t"; chmod 600 "$t"; mv "$t" "$ENV_FILE"; }

# ---------------------------------------------------------- database & backup --
BK="${BACKUP_DIR:-$HOME/backup}"
rahasia() { case "$1" in *SECRET*|*TOKEN*|*KEY*|*PASSWORD*|*JWT*|*PASS*) return 0 ;; *) return 1 ;; esac; }

berbahaya() { printf '%s' "$1" | grep -Eiq '\b(drop|truncate|delete|update|alter|insert|grant|revoke)\b'; }

sql_pg() { # sql_pg "SQL"  → jalankan di Postgres
  dc exec -T db psql -U postgres -d postgres -X -P pager=off -c "$1"
}

sql_sqld() { # sql_sqld "SQL" → jalankan di sqld (libSQL) lewat HTTP internal
  command -v python3 >/dev/null 2>&1 || { echo "  python3 diperlukan: apt install -y python3"; return 1; }
  Q="$1" python3 -c 'import json,os;print(json.dumps({"requests":[{"type":"execute","stmt":{"sql":os.environ["Q"]}},{"type":"close"}]}))' \
    | dk run --rm -i --network kyora_default curlimages/curl:8.11.1 -sS -m 60 \
        -H 'Content-Type: application/json' --data-binary @- http://sqld:8080/v2/pipeline \
    | python3 -c '
import sys, json
try:
    d = json.load(sys.stdin)
except Exception as e:
    print("  Jawaban sqld tidak terbaca:", e); sys.exit(1)
r = d["results"][0]
if r["type"] != "ok":
    print("  GAGAL:", r.get("error", {}).get("message", r)); sys.exit(1)
res = r["response"]["result"]
cols = [c["name"] for c in res["cols"]]
if cols:
    print(" | ".join(cols)); print("-" * 40)
    for row in res["rows"]:
        print(" | ".join("NULL" if c["type"] == "null" else str(c.get("value")) for c in row))
    print("(%d baris)" % len(res["rows"]))
else:
    print("OK, %s baris berubah." % res.get("affected_row_count", 0))
'
}

backup_penuh() {
  printf '%sBackup pintar penuh%s\n\n  Isi: Postgres (semua skema + media) · sqld · .env · daftar migrasi · 1 ZIP terverifikasi SHA-256\n  Tujuan: %s\n\n' "$C_TEBAL" "$C_MATI" "$BK"
  mkdir -p "$BK" || return 1
  bash "$DIR/backup.sh" && echo "  Selesai. Berkas terbaru:" && ls -1t "$BK" | head -6 | sed 's/^/    /'
}

backup_ringkas() {
  printf '%sBackup ringkas (ZIP saja, hemat ruang disk)%s\n\n  Membuat ZIP pintar terverifikasi SHA-256 lalu menghapus berkas perantara.\n  Tujuan: %s\n\n' "$C_TEBAL" "$C_MATI" "$BK"
  mkdir -p "$BK" || return 1
  bash "$DIR/backup.sh" --ringkas && echo "  Selesai. ZIP terbaru:" && ls -1t "$BK"/kyora-backup-[0-9]*.zip 2>/dev/null | head -3 | sed 's/^/    /'
}

daftar_backup() {
  printf '%sBerkas backup di %s%s\n\n' "$C_TEBAL" "$BK" "$C_MATI"
  ls -lhtr "$BK" 2>/dev/null | tail -n +2 | awk '{print "  " $6" "$7" "$8"  "$5"  "$9}' | tail -25
  [ -d "$BK" ] || echo "  (folder belum ada)"
}

cek_backup() {
  local -a f=() label=()
  mapfile -t f < <(ls -1t "$BK"/kyora-backup-[0-9]*.zip 2>/dev/null | head -15)
  local b
  for b in "${f[@]}"; do label+=("$(basename "$b")"); done
  label+=("Ketik lokasi berkas .zip sendiri...")
  pilih "Pilih berkas backup ZIP untuk diverifikasi" "${label[@]}" || return 0
  local target=""
  if [ "$PILIH" -lt "${#f[@]}" ]; then
    target="${f[$PILIH]}"
  else
    tanya target "Lokasi berkas .zip" ""
    target="${target/#\~/$HOME}"
  fi
  [ -n "$target" ] || return 0
  bash "$DIR/backup.sh" --cek "$target"
}

pulihkan_postgres() {
  local -a f=() label=()
  mapfile -t f < <(ls -1t "$BK"/kyora-backup-[0-9]*.zip "$BK"/postgres-*.dump "$BK"/postgres-sql-*.sql.gz "$BK"/sqld-*.jsonl 2>/dev/null | head -15)
  local b sz
  for b in "${f[@]}"; do
    sz="$(du -h "$b" 2>/dev/null | awk '{print $1}')"
    label+=("$(basename "$b")  (${sz:-?})")
  done
  label+=("Ketik lokasi berkas backup sendiri (mis. hasil upload scp/SFTP)...")
  pilih "Pilih backup untuk dipulihkan (lama maupun baru)" "${label[@]}" || return 0
  local target=""
  if [ "$PILIH" -lt "${#f[@]}" ]; then
    target="${f[$PILIH]}"
  else
    tanya target "Lokasi berkas (.zip / .dump / .sql.gz / .sql / .jsonl)" ""
    target="${target/#\~/$HOME}"
  fi
  [ -s "$target" ] || { echo "  Berkas tidak ditemukan atau kosong: $target"; return 0; }
  printf '\n  Dipulihkan ke database salinan dulu + migrasi terbaru otomatis.\n'
  printf '  Database lama TIDAK dihapus (hanya diganti nama) + cadangan pengaman dibuat otomatis bila database aktif berisi pengguna.\n'
  yakin "Pulihkan $(basename "$target")?" || return 0
  bash "$DIR/pulihkan.sh" "$target"
}

info_pindah_server() {
  local z=""
  z="$(ls -1t "$BK"/kyora-backup-[0-9]*.zip 2>/dev/null | head -n1 || true)"
  printf '%sPanduan Pindah Server (1 ZIP pintar)%s\n\n' "$C_TEBAL" "$C_MATI"
  if [ -n "$z" ]; then
    local sz; sz="$(du -h "$z" 2>/dev/null | awk '{print $1}')"
    printf '  ZIP terbaru : %s (%s)\n\n' "$z" "${sz:-?}"
    printf '  1. Kirim ZIP ke VPS baru (buat foldernya dulu):\n'
    printf '     ssh user@IP_VPS_BARU '\''mkdir -p ~/backup'\''\n'
    printf '     scp %s user@IP_VPS_BARU:~/backup/\n\n' "$z"
    printf '  2. Di VPS baru:\n'
    printf '     git clone https://github.com/Gxyenn/Kyora-v2.git && cd Kyora-v2\n'
    printf '     ./start.sh --backup ~/backup/%s\n\n' "$(basename "$z")"
    printf '  Pindah repo di VPS yang sama: ZIP sudah di ~/backup (di luar repo, aman).\n'
    printf '  Stop server lama, hapus folder repo lama, clone Kyora-v2, lalu perintah di atas.\n\n'
    printf '  Semua data (Postgres, media, clan, sqld chat/gift) & rahasia (.env/JWT)\n'
    printf '  otomatis dipasang, digabung pintar, dan disesuaikan ke versi skema terbaru.\n'
  else
    printf '  Belum ada kyora-backup-*.zip di %s.\n' "$BK"
    printf '  Jalankan "Backup pintar penuh" atau "Backup ringkas" dulu dari menu ini.\n'
  fi
}

jalankan_sql() {
  local target="$1" q=""
  printf '%sJalankan SQL di %s%s\n\n  Ketik satu perintah SQL (kosong = batal).\n\n' "$C_TEBAL" "$target" "$C_MATI"
  read -r -p "  SQL> " q || true
  [ -n "$q" ] || { echo "  Dibatalkan."; return 0; }
  if berbahaya "$q"; then
    echo "  Perintah ini bisa MENGUBAH data. Disarankan backup dulu (menu Backup penuh)."
    yakin "Tetap jalankan?" || return 0
  fi
  if [ "$target" = Postgres ]; then sql_pg "$q"; else sql_sqld "$q"; fi
}

jalankan_berkas_sql() {
  local berkas=""
  tanya berkas "Lokasi berkas .sql di VPS" ""
  [ -f "$berkas" ] || { echo "  Berkas tidak ditemukan."; return 0; }
  echo "  Berkas ini akan dijalankan di Postgres. Disarankan backup dulu."
  yakin "Jalankan $berkas?" || return 0
  dc exec -T db psql -U postgres -d postgres -X -v ON_ERROR_STOP=1 < "$berkas"
}

# ------------------------------------------- backup penting & Google Drive --
# Backup "penting" (.json.gz) dibuat backend: data inti + media, bukan ZIP pindah
# server. Semua panggilan memakai api()/api_berkas()/api_unduh_berkas() yang sama
# (identitas Developer lewat KYORA_PANEL_TOKEN); tidak ada token baru di sini.
# Login Google TIDAK bisa dari CLI — menghubungkan Drive dilakukan dari aplikasi.

drive_status() { # tampilkan status koneksi Drive (terhubung / belum / env kurang)
  local r
  printf '%sStatus Google Drive%s\n\n' "$C_TEBAL" "$C_MATI"
  r="$(api GET /backup/drive/status)" || return 1
  printf '%s' "$r" | OK="$C_HIJAU" NO="$C_MATI" KUNING="$C_KUNING" python3 -I -c 'import json,sys,os
d=json.load(sys.stdin) or {}; e=os.environ
kurang=d.get("env_kurang") or []
print("  Folder Drive : %s" % (d.get("folder") or "Kyora Backup"))
if kurang or not d.get("terkonfigurasi", d.get("konfigurasi_siap")):
    print("  Status       : %s!! belum dikonfigurasi di server%s" % (e["KUNING"], e["NO"]))
    if kurang: print("  Env kurang   : %s" % ", ".join(str(k) for k in kurang))
    if d.get("pesan"): print("  %s" % d["pesan"])
    print("  Isi env itu di vps/.env lalu nyalakan ulang backend (menu Server).")
elif d.get("terhubung") or d.get("drive_terhubung"):
    print("  Status       : %sok terhubung sebagai %s%s" % (e["OK"], d.get("email") or d.get("drive_email") or "-", e["NO"]))
    if d.get("terhubung_oleh"): print("  Terhubung oleh: %s" % d["terhubung_oleh"])
    if d.get("terhubung_pada"): print("  Terhubung pada: %s" % d["terhubung_pada"])
else:
    print("  Status       : %s!! belum terhubung%s" % (e["KUNING"], e["NO"]))
    print("  Konfigurasi server sudah siap, tinggal login Google dari aplikasi.")
print()
print("  Login/hubungkan Google Drive tidak bisa dari CLI ini: lakukan dari")
print("  aplikasi Kyora sebagai Developer, lalu kembali ke menu ini.")'
}

drive_upload() {
  local r API_TIMEOUT=900
  printf '%sBuat backup penting + upload ke Google Drive%s\n\n' "$C_TEBAL" "$C_MATI"
  printf '  Backend membuat backup penting (.json.gz: data inti + media) lalu\n'
  printf '  meng-upload-nya ke folder Drive. Bisa memakan waktu beberapa menit.\n\n'
  yakin "Buat backup penting sekarang dan upload ke Google Drive?" || return 0
  echo "  Membuat & meng-upload backup… (jangan tutup terminal ini)"
  r="$(api POST /backup/drive/upload '{}')" || return 1
  printf '%s' "$r" | OK="$C_HIJAU" NO="$C_MATI" python3 -I -c 'import json,sys,os
d=json.load(sys.stdin) or {}; e=os.environ
b=d.get("berkas") or {}; s=d.get("ringkasan") or {}
def uk(n):
    try: n=float(n)
    except (TypeError,ValueError): return "-"
    for u in ("B","KB","MB","GB"):
        if n<1024 or u=="GB": return ("%d %s" % (n,u)) if u=="B" else (("%.1f %s" % (n,u)).replace(".",","))
        n/=1024
print("  %sok Backup ter-upload ke Google Drive.%s" % (e["OK"], e["NO"]))
if b.get("name"): print("  Berkas : %s (%s)" % (b["name"], uk(b.get("size"))))
if b.get("created_at"): print("  Waktu  : %s" % b["created_at"])
if s.get("dibuat_at"): print("  Dibuat : %s" % s["dibuat_at"])
if s.get("media_jumlah") is not None: print("  Media  : %s berkas (%s)" % (s["media_jumlah"], uk(s.get("media_byte"))))
if s.get("tabel_dilewati"): print("  Tabel dilewati: %s" % ", ".join(str(t) for t in s["tabel_dilewati"]))'
}

DRIVE_ID=(); DRIVE_LABEL=()
drive_daftar_ambil() { # isi DRIVE_ID[] & DRIVE_LABEL[] dari Drive; gagal/kosong → return 1
  local r
  DRIVE_ID=(); DRIVE_LABEL=()
  r="$(api GET /backup/drive/daftar)" || return 1
  local i l
  while IFS=$'\t' read -r i l; do DRIVE_ID+=("$i"); DRIVE_LABEL+=("$l"); done < <(
    printf '%s' "$r" | python3 -I -c 'import json,sys
from datetime import datetime
def uk(n):
    try: n=float(n)
    except (TypeError,ValueError): return "-"
    for u in ("B","KB","MB","GB"):
        if n<1024 or u=="GB": return ("%d %s" % (n,u)) if u=="B" else (("%.1f %s" % (n,u)).replace(".",","))
        n/=1024
def tgl(s):
    try: return datetime.fromisoformat(str(s).replace("Z","+00:00")).astimezone().strftime("%d-%m-%Y %H.%M")
    except Exception: return str(s or "-")[:16]
try: d=json.load(sys.stdin) or {}
except Exception: d={}
for f in d.get("berkas") or d.get("items") or []:
    if not isinstance(f,dict) or not f.get("id"): continue
    nama=str(f.get("name") or f.get("nama") or "-")
    label="%s  (%s)  ·  %s" % (nama, uk(f.get("size", f.get("ukuran"))), tgl(f.get("created_at") or f.get("waktu")))
    print("%s\t%s" % (f["id"], "".join(c if c.isprintable() else " " for c in label)))')
  if [ "${#DRIVE_ID[@]}" -eq 0 ]; then
    echo "  Belum ada backup di folder Google Drive."
    echo "  Buat dulu lewat menu \"Buat backup penting + upload ke Google Drive\"."
    return 1
  fi
}

drive_daftar() {
  printf '%sDaftar backup di Google Drive%s\n\n' "$C_TEBAL" "$C_MATI"
  drive_daftar_ambil || return 1
  local i
  for i in "${!DRIVE_LABEL[@]}"; do printf '  %2d  %s\n' $((i+1)) "${DRIVE_LABEL[$i]}"; done
}

cetak_hasil_restore() { # cetak_hasil_restore "$json_data"
  printf '%s' "$1" | OK="$C_HIJAU" NO="$C_MATI" KUNING="$C_KUNING" python3 -I -c 'import json,sys,os
d=json.load(sys.stdin) or {}; e=os.environ
print("  %sok Restore selesai.%s" % (e["OK"], e["NO"]))
if d.get("berkas"): print("  Berkas : %s" % d["berkas"])
if d.get("dibuat_at"): print("  Backup dibuat pada: %s" % d["dibuat_at"])
tabel=d.get("tabel") or {}
if isinstance(tabel,dict) and tabel:
    b=sum(int((v or {}).get("berhasil") or 0) for v in tabel.values() if isinstance(v,dict))
    g=sum(int((v or {}).get("gagal") or 0) for v in tabel.values() if isinstance(v,dict))
    print("  Baris tabel: %d berhasil, %d gagal (%d tabel)" % (b, g, len(tabel)))
m=d.get("media") or {}
if isinstance(m,dict) and m:
    print("  Media: %s berhasil, %s gagal" % (m.get("berhasil",0), m.get("gagal",0)))
if d.get("tabel_diabaikan"): print("  Tabel diabaikan: %s" % ", ".join(str(t) for t in d["tabel_diabaikan"]))
for g in (d.get("galat") or [])[:10]: print("  %s!! %s%s" % (e["KUNING"], g, e["NO"]))
if d.get("catatan"): print("  Catatan: %s" % d["catatan"])'
}

konfirmasi_restore() { # konfirmasi tegas: harus mengetik RESTORE persis
  local j=""
  printf '\n  %s!! Restore menimpa data sekarang dengan isi backup (upsert:%s\n' "$C_KUNING" "$C_MATI"
  printf '     baris yang sama diganti versi backup; data di luar backup tidak dihapus).\n'
  printf '     Disarankan buat backup dulu (upload Drive / berkas lokal) sebelum lanjut.\n\n'
  read -r -p "  Ketik RESTORE untuk melanjutkan (selain itu batal): " j || true
  [ "$j" = "RESTORE" ] || { echo "  Dibatalkan."; return 1; }
}

drive_restore() {
  local r API_TIMEOUT=900
  printf '%sRestore dari Google Drive%s\n\n' "$C_TEBAL" "$C_MATI"
  drive_daftar_ambil || return 1
  pilih "Pilih backup Drive untuk di-restore" "${DRIVE_LABEL[@]}" || return 0
  printf '  Dipilih: %s\n' "${DRIVE_LABEL[$PILIH]}"
  konfirmasi_restore || return 0
  echo "  Mengunduh & me-restore backup dari Drive… (jangan tutup terminal ini)"
  r="$(api POST /backup/drive/restore "$(js "file_id=${DRIVE_ID[$PILIH]}" "konfirmasi=RESTORE")")" || return 1
  cetak_hasil_restore "$r"
}

restore_berkas_lokal() {
  local -a f=() label=()
  mapfile -t f < <(ls -1t "$BK"/*.json.gz 2>/dev/null | head -15)
  local b sz target="" r
  for b in "${f[@]}"; do
    sz="$(du -h "$b" 2>/dev/null | awk '{print $1}')"
    label+=("$(basename "$b")  (${sz:-?})")
  done
  label+=("Ketik lokasi berkas .json.gz sendiri (mis. hasil upload scp/SFTP)...")
  printf '%sRestore dari berkas .json.gz lokal%s\n\n' "$C_TEBAL" "$C_MATI"
  pilih "Pilih backup penting lokal untuk di-restore" "${label[@]}" || return 0
  if [ "$PILIH" -lt "${#f[@]}" ]; then
    target="${f[$PILIH]}"
  else
    tanya target "Lokasi berkas .json.gz" ""
    target="${target/#\~/$HOME}"
  fi
  [ -s "$target" ] || { echo "  Berkas tidak ditemukan atau kosong: $target"; return 0; }
  case "$target" in
    *.json.gz|*.gz)
      [ "$(head -c 2 "$target" | od -An -tx1 | tr -d ' \n')" = "1f8b" ] || {
        echo "  Berkas ini bukan gzip yang valid: $target"; return 0; } ;;
    *.json) ;;
    *) echo "  Format tidak didukung (pakai .json.gz backup penting): $target"; return 0 ;;
  esac
  printf '  Dipilih: %s\n' "$target"
  konfirmasi_restore || return 0
  echo "  Mengirim & me-restore berkas… (jangan tutup terminal ini)"
  r="$(api_berkas /backup/restore "$target" application/gzip "x-kyora-konfirmasi: RESTORE" 900)" || return 1
  cetak_hasil_restore "$r"
}

backup_lokal_buat() {
  local berkas sz
  printf '%sBuat backup penting ke berkas lokal%s\n\n' "$C_TEBAL" "$C_MATI"
  printf '  Backend membuat backup penting (.json.gz: data inti + media) lalu\n'
  printf '  berkasnya disimpan ke %s (izin 600). Ini bukan ZIP pindah server.\n\n' "$BK"
  yakin "Buat backup penting sekarang ke $BK?" || return 0
  echo "  Membuat & mengunduh backup… (jangan tutup terminal ini)"
  berkas="$(api_unduh_berkas /backup/buat "$BK" '{}')" || return 1
  sz="$(du -h "$berkas" 2>/dev/null | awk '{print $1}')"
  printf '  %sok Backup tersimpan: %s (%s)%s\n' "$C_HIJAU" "$berkas" "${sz:-?}" "$C_MATI"
}

menu_backup_drive() {
  while pilih "Backup penting & Google Drive" \
      "Status koneksi Google Drive" \
      "Buat backup penting + upload ke Google Drive" \
      "Daftar backup di Google Drive" \
      "Restore dari Google Drive" \
      "Restore dari berkas .json.gz lokal" \
      "Buat backup penting ke berkas lokal ($BK)"; do
    case "$PILIH" in
      0) drive_status ;;
      1) drive_upload ;;
      2) drive_daftar ;;
      3) drive_restore ;;
      4) restore_berkas_lokal ;;
      5) backup_lokal_buat ;;
    esac
    jeda
  done
}

menu_database() {
  while pilih "Database & Backup" \
      "Backup pintar penuh sekarang (verifikasi SHA-256)" \
      "Backup ringkas (ZIP saja, hemat ruang disk)" \
      "Daftar backup" \
      "Periksa & verifikasi isi backup ZIP" \
      "Pulihkan dari backup (ZIP / dump / path sendiri)" \
      "Backup penting & Google Drive" \
      "Panduan pindah server (perintah siap salin)" \
      "Jalankan SQL (Postgres)" \
      "Jalankan SQL (sqld: chat, gift, transaksi)" \
      "Jalankan berkas .sql (Postgres)" \
      "Buka psql interaktif" \
      "Ukuran tabel Postgres" \
      "Media (database vs layanan luar, pindah & bersihkan)" \
      "Run SQL (sql/ + migrasi + restart)"; do
    case "$PILIH" in
      0) backup_penuh ;;
      1) backup_ringkas ;;
      2) daftar_backup ;;
      3) cek_backup ;;
      4) pulihkan_postgres ;;
      5) menu_backup_drive ;;
      6) info_pindah_server ;;
      7) jalankan_sql Postgres ;;
      8) jalankan_sql sqld ;;
      9) jalankan_berkas_sql ;;
      10) dc exec db psql -U postgres -d postgres ;;
      11) sql_pg "SELECT relname AS tabel, n_live_tup AS perkiraan_baris, pg_size_pretty(pg_total_relation_size(relid)) AS ukuran FROM pg_stat_user_tables ORDER BY pg_total_relation_size(relid) DESC LIMIT 20" ;;
      12) bash "$DIR/media.sh" ;;
      13) sql_jalan ;;
    esac
    jeda
  done
}

# ------------------------------------------------------------------ setelan env --
menu_setelan() {
  local -a baris=() kunci=(); local l k v n keluaran
  while true; do
    baris=(); kunci=()
    while IFS= read -r l; do
      k="${l%%=*}"; v="${l#*=}"; v="${v//[\"\']/}"
      rahasia "$k" && v="${v:0:4}***" 
      kunci+=("$k"); baris+=("$k = ${v:0:60}")
    done < <(grep -E '^[A-Z_][A-Z0-9_]*=' "$ENV_FILE" 2>/dev/null)
    baris+=("＋ Tambah variabel baru" "－ Hapus variabel")
    pilih "Setelan (.env)  ·  ubah → backend dinyalakan ulang otomatis" "${baris[@]}" || return 0
    n=${#kunci[@]}
    if [ "$PILIH" -lt "$n" ]; then
      ubah_env "${kunci[$PILIH]}" "Ubah ${kunci[$PILIH]}"; jeda
    elif [ "$PILIH" -eq "$n" ]; then
      tanya k "Nama variabel (huruf besar, mis. KYORA_X)" ""
      [[ "$k" =~ ^[A-Z_][A-Z0-9_]*$ ]] || { echo "  Nama tidak valid."; jeda; continue; }
      ubah_env "$k" "Variabel baru $k"; jeda
    else
      tanya k "Nama variabel yang dihapus" ""
      [[ "$k" =~ ^[A-Z_][A-Z0-9_]*$ ]] || { echo "  Nama tidak valid."; jeda; continue; }
      case "$k" in POSTGRES_PASSWORD|JWT_SECRET|SERVICE_ROLE_KEY|AUTHENTICATOR_PASSWORD|PUBLIC_URL)
        echo "  $k dipakai database/server, tidak boleh dihapus dari sini."; jeda; continue ;; esac
      if yakin "Hapus $k dari .env?"; then
        env_hapus "$k"
        if keluaran="$(dc up -d kyora 2>&1)"; then
          echo "  Dihapus."
        else
          printf '  %sxx Dihapus, tetapi backend gagal dinyalakan ulang:%s\n' "$C_MERAH" "$C_MATI" >&2
          printf '%s\n' "$keluaran" | sed 's/^/    /' >&2
        fi
      fi
      jeda
    fi
  done
}

# ------------------------------------------------------------------ diagnosa ---
# Satu tempat untuk menjawab "kenapa panel/aplikasi tidak jalan?". Setiap baris
# menyebut pemeriksaan, hasilnya, dan langkah perbaikannya.
diagnosa() {
  local gagal=0 peringatan=0 b svc state health sisa k v r nerr owner
  cek_ok()   { printf '  %sok%s %s\n' "$C_HIJAU" "$C_MATI" "$1"; }
  cek_no()   { printf '  %sxx%s %s\n' "$C_MERAH" "$C_MATI" "$1"; gagal=$((gagal + 1)); }
  cek_warn() { printf '  %s!!%s %s\n' "$C_KUNING" "$C_MATI" "$1"; peringatan=$((peringatan + 1)); }

  printf '%sDiagnosa Kyora%s  %s\n\n' "$C_TEBAL" "$C_MATI" "$(date '+%d-%m-%Y %H:%M:%S')"

  # 1. Docker
  if dk info >/dev/null 2>&1; then cek_ok "Docker daemon menjawab."
  else cek_no "Docker daemon tidak menjawab. Jalankan: sudo systemctl start docker"; fi

  # 2. Container
  local -a daftar=()
  mapfile -t daftar < <(dc ps -a --format '{{.Service}}|{{.State}}|{{.Health}}' 2>/dev/null)
  if [ "${#daftar[@]}" -eq 0 ]; then
    cek_no "Tidak ada container sama sekali. Jalankan ./pasang.sh lalu ./panel.sh lagi."
  else
    for b in "${daftar[@]}"; do
      IFS='|' read -r svc state health sisa <<<"$b"
      [ -n "$svc" ] || continue
      if [ "$state" != "running" ]; then
        cek_no "Container $svc tidak jalan (status: ${state:-tidak ada}). Nyalakan: docker compose up -d $svc"
      elif [ "$health" = "unhealthy" ]; then
        cek_no "Container $svc jalan tetapi TIDAK SEHAT (healthcheck gagal). Lihat log-nya."
      else
        cek_ok "Container $svc jalan."
      fi
    done
  fi

  # 3. .env wajib
  for k in PUBLIC_URL POSTGRES_PASSWORD JWT_SECRET KYORA_API_TOKEN KYORA_PANEL_TOKEN; do
    v="$(env_ambil "$k")"
    if [ -z "$v" ]; then
      cek_no ".env: $k kosong. Jalankan ./siapkan.sh atau isi lewat menu Setelan."
    elif rahasia "$k"; then
      cek_ok ".env: $k terisi (${#v} karakter)."
    else
      cek_ok ".env: $k = $v"
    fi
  done

  # 4. Token panel benar-benar diterima backend
  if r="$(api GET '/panel/check' 2>/dev/null)"; then
    cek_ok "Token panel diterima backend (HTTP $KODE_HTTP)."
  else
    cek_no "Backend menolak/mengabaikan token panel (HTTP ${KODE_HTTP:-000}). Bangun ulang: docker compose up -d --build --force-recreate kyora cron"
  fi

  # 5. Endpoint /health
  ambil_health
  if [ "$H_LOKAL" = "200" ]; then cek_ok "Endpoint /health lokal menjawab 200 (${H_LOKAL_MS} ms)."
  else cek_no "Endpoint /health lokal menjawab ${H_LOKAL:-000}. Backend belum siap atau port tertutup."; fi
  if [ -n "$H_PUB" ]; then
    if [ "$H_PUB" = "200" ]; then cek_ok "Endpoint publik $(env_ambil PUBLIC_URL) menjawab 200 (${H_PUB_MS} ms)."
    else cek_no "Endpoint publik $(env_ambil PUBLIC_URL) menjawab ${H_PUB}. Cek DNS, sertifikat, dan port 80/443."; fi
  fi

  # 6. Email pemilik
  owner="$(env_ambil KYORA_OWNER_EMAILS)"
  if [ -z "$owner" ]; then
    cek_warn "KYORA_OWNER_EMAILS kosong: tidak ada akun yang otomatis menjadi pemilik."
  elif printf '%s' "$owner" | grep -Eq '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+'; then
    cek_ok "Email pemilik: $owner"
  else
    cek_warn "KYORA_OWNER_EMAILS tidak terlihat seperti email: $owner"
  fi

  # 7. Postgres
  if [ "$(sql_db 'select 1')" = "1" ]; then
    cek_ok "Postgres menjawab (ukuran $(sql_db "select pg_size_pretty(pg_database_size(current_database()))"))."
    if tabel_ada public.users; then
      cek_ok "Tabel public.users ada ($(sql_db 'select count(*) from public.users') baris)."
    else
      cek_warn "Tabel public.users belum ada. Jalankan ./migrasi.sh (atau menu Database → Run SQL)."
    fi
  else
    cek_no "Postgres tidak menjawab. Cek container db dan POSTGRES_PASSWORD di .env."
  fi

  # 8. sqld (chat, gift, transaksi)
  if layanan_jalan sqld; then
    if dc exec -T cron curl -sS -m 5 -o /dev/null -w '%{http_code}' http://sqld:8080/health 2>/dev/null | grep -q '200'; then
      cek_ok "sqld menjawab 200 di http://sqld:8080/health."
    else
      cek_warn "Container sqld jalan tetapi /health tidak menjawab 200 (chat/gift bisa gagal)."
    fi
  else
    cek_no "Container sqld tidak jalan. Chat, gift, dan transaksi tidak bisa disimpan."
  fi

  # 9. Log backend
  nerr="$(dc logs --since 5m --no-color kyora 2>&1 | grep -ciE 'error|fatal|panic|exception' || true)"
  [[ "$nerr" =~ ^[0-9]+$ ]] || nerr=0
  if [ "$nerr" -eq 0 ]; then cek_ok "Log backend bersih dalam 5 menit terakhir."
  else cek_warn "$nerr baris error di log backend (5 menit terakhir). Lihat menu Server → Lihat log."; fi

  # 10. Sumber daya
  ambil_host
  if [ "${DISK_PCT:-0}" -ge 90 ]; then cek_no "Disk hampir penuh (${DISK_PCT}%). Kosongkan log/backup lama."
  elif [ "${DISK_PCT:-0}" -ge 80 ]; then cek_warn "Disk ${DISK_PCT}% terpakai (${DISK_PAKAI}/${DISK_TOT} GB)."
  else cek_ok "Disk ${DISK_PCT}% terpakai (${DISK_PAKAI}/${DISK_TOT} GB)."; fi
  if [ "${RAM_PCT:-0}" -ge 90 ]; then cek_warn "RAM ${RAM_PCT}% terpakai (${RAM_PAKAI}/${RAM_TOT} MB)."
  else cek_ok "RAM ${RAM_PCT}% terpakai (${RAM_PAKAI}/${RAM_TOT} MB)."; fi

  printf '\n'
  if [ "$gagal" -eq 0 ] && [ "$peringatan" -eq 0 ]; then
    printf '  %sSemua pemeriksaan lolos.%s\n' "$C_HIJAU$C_TEBAL" "$C_MATI"
  elif [ "$gagal" -eq 0 ]; then
    printf '  %sTidak ada masalah wajib, tetapi ada %d hal yang perlu diperhatikan.%s\n' "$C_KUNING" "$peringatan" "$C_MATI"
  else
    printf '  %s%d masalah wajib dan %d peringatan. Perbaiki baris bertanda xx lebih dulu.%s\n' "$C_MERAH" "$gagal" "$peringatan" "$C_MATI"
  fi
}

# --------------------------------------------------------------- clan ---
clan_items() { printf '%s' "$1" | python3 -I -c 'import json,sys
try: d=json.load(sys.stdin)
except Exception: print("[]"); sys.exit(0)
print(json.dumps(d.get("items",[]) if isinstance(d,dict) else (d or [])))'; }

clan_actor() { local a; a="$(env_ambil KYORA_ADMIN_EMAILS)"; printf '%s' "${a:-panel}"; }

cari_clan_panel() { # pilih clan dari daftar (opsional cari) → CLAN_ID CLAN_NAMA
  local q="" st="" r hasil
  CLAN_ID=""; CLAN_NAMA=""
  read -r -p "  Cari nama/tag clan (kosong = semua): " q || true
  read -r -p "  Status (kosong = aktif+suspend | dead = terhapus | all = semua): " st || true
  local qs="?limit=50"
  [ -n "$st" ] && qs="${qs}&status=$(uri "$st")"
  [ -n "$q" ] && qs="${qs}&q=$(uri "$q")"
  r="$(api GET "/panel/clan/list$qs")" || return 1
  hasil="$(clan_items "$r")"
  daftar "$hasil" 'x["id"]' '"%s [%s]  %s  Lv.%s  %s anggota  kas %s" % (x.get("name"), x.get("tag"), x.get("status"), x.get("level"), x.get("member_count"), x.get("wallet_balance"))'
  [ "${#ID[@]}" -gt 0 ] || { echo "  Tidak ada clan."; return 1; }
  pilih "Pilih clan" "${LABEL[@]}" || return 1
  CLAN_ID="${ID[$PILIH]}"; CLAN_NAMA="${LABEL[$PILIH]}"
  return 0
}

clan_detail_tampil() { # clan_detail_tampil JSON
  printf '%s' "$1" | python3 -I -c 'import json,sys
try: d=json.load(sys.stdin)
except Exception as e: sys.exit("  Jawaban tidak terbaca: %s" % e)
c=d.get("clan") or {}; p=d.get("progression") or {}; w=d.get("wallet") or {}
print("  Nama       : %s [%s]" % (c.get("name"), c.get("tag")))
print("  Status     : %s  | join: %s | min level: %s" % (c.get("status"), c.get("join_policy"), c.get("min_level")))
print("  Level/XP   : Lv.%s / %s XP" % (p.get("level",1), p.get("xp",0)))
print("  Anggota    : %s/%s" % (len(d.get("members") or []), c.get("max_members")))
print("  Kas        : %s (masuk %s, keluar %s)" % (w.get("balance",0), w.get("total_in",0), w.get("total_out",0)))
if c.get("description"): print("  Deskripsi  : %s" % c.get("description"))
if c.get("suspended_reason"): print("  Suspend    : %s" % c.get("suspended_reason"))
if c.get("deleted_reason"): print("  Hapus      : %s" % c.get("deleted_reason"))
g=d.get("gacha_pity") or {}
print("  Gacha      : total %s pull, pity L %s/50, M %s/100, item %s" % (g.get("total_pulls",0), g.get("pulls_since_legendary",0), g.get("pulls_since_mythic",0), d.get("gacha_inventory_count",0)))
print("  Anggota:")
for m in d.get("members") or []:
    print("    - %-24s %-8s %s" % ((m.get("name") or "-")[:24], m.get("role"), m.get("username") or ""))'; }

clan_wallet_tampil() { # clan_wallet_tampil JSON
  printf '%s' "$1" | python3 -I -c 'import json,sys,time
d=json.load(sys.stdin); w=d.get("wallet") or {}
print("  Saldo: %s  (masuk %s, keluar %s)" % (w.get("balance",0), w.get("total_in",0), w.get("total_out",0)))
for x in d.get("items") or []:
    t=(x.get("created_at") or "")[:16].replace("T"," ")
    print("  %s  %-16s %+8s  saldo %s -> %s  %s" % (t, x.get("tx_type"), x.get("amount",0), x.get("balance_before"), x.get("balance_after"), (x.get("note") or "")[:50]))'; }

clan_activity_tampil() { # clan_activity_tampil JSON
  printf '%s' "$1" | python3 -I -c 'import json,sys
d=json.load(sys.stdin)
for x in d.get("items") or []:
    t=(x.get("created_at") or "")[:16].replace("T"," ")
    print("  %s  %-18s %s" % (t, x.get("action_type"), (x.get("summary") or "")[:90]))'; }

clan_audit_tampil() { # clan_audit_tampil JSON
  printf '%s' "$1" | python3 -I -c 'import json,sys
d=json.load(sys.stdin)
for x in d.get("items") or []:
    t=(x.get("created_at") or "")[:16].replace("T"," ")
    print("  %s  %-16s %-18s oleh %s  %s" % (t, x.get("action"), (x.get("clan_name") or "-")[:18], x.get("actor"), (x.get("reason") or "")[:50]))'; }

menu_clan() {
  local r hasil pilih=""
  while pilih "Clan" "Statistik keseluruhan clan" "Daftar & pencarian clan" \
      "Detail clan & anggota" "Riwayat transaksi kas" "Riwayat aktivitas clan" \
      "Moderasi clan (suspend / aktifkan)" "Hapus / suspend clan (cepat)" \
      "Pengaturan ekonomi & gacha" "Katalog item & statistik gacha" "Audit log tindakan administrator" \
      "Bersihkan semua clan terhapus (permanen)"; do
    case "$PILIH" in
      0)
        r="$(api GET /panel/clan/stats)" || { jeda; continue; }
        printf '%s' "$r" | python3 -I -c 'import json,sys
d=json.load(sys.stdin)
print("  Total clan        : %s" % d.get("total_clans",0))
print("  Aktif / Suspend   : %s / %s" % (d.get("active_clans",0), d.get("suspended_clans",0)))
print("  Terhapus          : %s" % d.get("deleted_clans",0))
print("  Total anggota     : %s" % d.get("total_members",0))
print("  Permintaan pending: %s" % d.get("pending_requests",0))
print("  Total kas clan    : %s Kyrstal" % d.get("total_wallet_balance",0))
print("  Total donasi      : %s Kyrstal" % d.get("total_donations",0))
print("  Total gacha pull  : %s" % d.get("total_gacha_pulls",0))' ;;
      1)
        local q="" st=""
        read -r -p "  Cari nama/tag (kosong = semua): " q || true
        read -r -p "  Status (kosong = aktif+suspend | dead = terhapus | all = semua): " st || true
        local qs="?limit=50"
        [ -n "$st" ] && qs="${qs}&status=$(uri "$st")"
        [ -n "$q" ] && qs="${qs}&q=$(uri "$q")"
        r="$(api GET "/panel/clan/list$qs")" || { jeda; continue; }
        hasil="$(clan_items "$r")"
        daftar "$hasil" 'x["id"]' '"%s [%s]  %s  Lv.%s  %s/%s anggota  kas %s" % (x.get("name"), x.get("tag"), x.get("status"), x.get("level"), x.get("member_count"), x.get("max_members"), x.get("wallet_balance"))'
        [ "${#ID[@]}" -gt 0 ] && printf '%s\n' "${LABEL[@]}" || echo "  Tidak ada clan yang cocok." ;;
      2)
        cari_clan_panel || { jeda; continue; }
        r="$(api GET "/panel/clan/detail?id=$(uri "$CLAN_ID")")" || { jeda; continue; }
        clan_detail_tampil "$r" ;;
      3)
        cari_clan_panel || { jeda; continue; }
        r="$(api GET "/panel/clan/wallet?id=$(uri "$CLAN_ID")&limit=100")" || { jeda; continue; }
        clan_wallet_tampil "$r" ;;
      4)
        cari_clan_panel || { jeda; continue; }
        r="$(api GET "/panel/clan/activity?id=$(uri "$CLAN_ID")&limit=100")" || { jeda; continue; }
        clan_activity_tampil "$r" ;;
      5)
        cari_clan_panel || { jeda; continue; }
        pilih "Moderasi clan" "Suspend clan" "Aktifkan kembali clan" || { jeda; continue; }
        if [ "$PILIH" = 0 ]; then
          local alasan=""
          read -r -p "  Alasan suspend: " alasan || true
          [ -n "$alasan" ] || { echo "  Alasan wajib."; jeda; continue; }
          yakin "Suspend $CLAN_NAMA? Semua anggota akan dikeluarkan." && \
            kirim "Clan di-suspend." POST /panel/clan/action "$(js "actor=$(clan_actor)" "action=suspend" "clan_id=$CLAN_ID" "reason=$alasan")"
        else
          yakin "Aktifkan kembali $CLAN_NAMA?" && \
            kirim "Clan diaktifkan kembali." POST /panel/clan/action "$(js "actor=$(clan_actor)" "action=activate" "clan_id=$CLAN_ID" "reason=Aktifkan kembali oleh admin")"
        fi ;;
      6)
        cari_clan_panel || { jeda; continue; }
        pilih "Mau diapakan?" "Hapus PERMANEN (hilang dari app & panel)" "Suspend clan" "Hapus biasa (arsip, disembunyikan)" || { jeda; continue; }
        local alasan="" aksi="purge"
        [ "$PILIH" = 1 ] && aksi="suspend"
        [ "$PILIH" = 2 ] && aksi="delete"
        read -r -p "  Alasan (boleh kosong): " alasan || true
        yakin "$aksi → $CLAN_NAMA ? Anggota akan dikeluarkan." || { jeda; continue; }
        kirim "Aksi clan dijalankan." POST /panel/clan/action "$(js "actor=$(clan_actor)" "action=$aksi" "clan_id=$CLAN_ID" "reason=$alasan")" ;;
      7)
        r="$(api GET /panel/clan/settings)" || { jeda; continue; }
        printf '%s' "$r" | python3 -I -c 'import json,sys
s=(json.load(sys.stdin) or {}).get("settings") or {}
for k in ("create_cost_kyrstal","create_min_level","daily_base_limit","daily_grade_bonus","gacha_cost_single","gacha_cost_ten","pity_legendary","pity_mythic"):
    print("  %-20s : %s" % (k, s.get(k)))'
        local a="" b="" c="" d="" e="" f="" g="" h="" isi
        read -r -p "  create_cost_kyrstal (kosong = tetap): " a || true
        read -r -p "  create_min_level (kosong = tetap): " b || true
        read -r -p "  daily_base_limit (kosong = tetap): " c || true
        read -r -p "  daily_grade_bonus (kosong = tetap): " d || true
        read -r -p "  gacha_cost_single (kosong = tetap): " e || true
        read -r -p "  gacha_cost_ten (kosong = tetap): " f || true
        read -r -p "  pity_legendary (kosong = tetap): " g || true
        read -r -p "  pity_mythic (kosong = tetap): " h || true
        isi="$(js "create_cost_kyrstal=$a" "create_min_level=$b" "daily_base_limit=$c" "daily_grade_bonus=$d" "gacha_cost_single=$e" "gacha_cost_ten=$f" "pity_legendary=$g" "pity_mythic=$h")" || { jeda; continue; }
        yakin "Simpan pengaturan ekonomi & gacha?" && \
          kirim "Pengaturan clan disimpan." POST /panel/clan/action "$(js "actor=$(clan_actor)" "action=update_settings" "settings:=$isi")" ;;
      8)
        local qclan=""
        read -r -p "  ID clan (kosong = statistik semua clan): " qclan || true
        if [ -n "$qclan" ]; then
          r="$(api GET "/panel/clan/gacha?clan_id=$(uri "$qclan")")" || { jeda; continue; }
        else
          r="$(api GET /panel/clan/gacha)" || { jeda; continue; }
        fi
        printf '%s' "$r" | python3 -I -c 'import json,sys
d=json.load(sys.stdin); s=d.get("stats") or {}
print("  Total pull       : %s (baris pity %s)" % (s.get("total_pulls",0), s.get("pity_rows",0)))
print("  Item aktif       : %s" % s.get("active_items",0))
print("  Item dimiliki    : %s" % s.get("inventory_count",0))
print("  Riwayat terbaru  : %s pull (duplikat %s, refund %s Kyrstal)" % (s.get("recent_pulls",0), s.get("recent_duplicates",0), s.get("recent_refund_kyrstal",0)))
rc=s.get("recent_rarity") or {}
print("  Rarity (recent)  : C %s | R %s | E %s | L %s | M %s" % (rc.get("C",0), rc.get("R",0), rc.get("E",0), rc.get("L",0), rc.get("M",0)))
print("  Katalog item:")
for x in d.get("items") or []:
    print("    %-14s %-6s %-3s w=%-3s ikon=%-8s %s" % (x.get("id"), x.get("kind"), x.get("rarity"), x.get("weight",1), x.get("icon") or "-", x.get("name")))
print("  Riwayat terbaru:")
for x in d.get("recent") or []:
    t=(x.get("created_at") or "")[:16].replace("T"," ")
    print("    %s  %-3s %-26s dup=%s refund=%s" % (t, x.get("rarity"), (x.get("item_name") or x.get("item_id") or "-")[:26], x.get("is_duplicate"), x.get("refund_kyrstal",0)))' ;;
      9)
        r="$(api GET '/panel/clan/audit?limit=100')" || { jeda; continue; }
        clan_audit_tampil "$r" ;;
      10)
        yakin "Hapus PERMANEN semua clan berstatus terhapus/dibubarkan dari database?" || { jeda; continue; }
        kirim "Clan terhapus dibersihkan." POST /panel/clan/action "$(js "actor=$(clan_actor)" "action=purge_dead")" ;;
    esac
    jeda
  done
}

menu_utama() {
  trap 'printf "\033[?25h\033[0m\n"' EXIT
  trap ':' INT
  siapkan_panel
  while pilih "KYORA PANEL  ·  $(env_ambil PUBLIC_URL)" "Cari pengguna" "Premium & Gift" "Blokir & Mute akun" \
      "Admin" "Clan" "Aplikasi (perawatan, pengumuman, notifikasi)" "Server & Domain" "Database & Backup" "Setelan (.env)" \
      "Dashboard real-time" "Diagnosa (cek cepat)"; do
    case "$PILIH" in
      0) menu_pengguna ;;
      1) menu_premium ;;
      2) menu_blokir ;;
      3) menu_admin ;;
      4) menu_clan ;;
      5) menu_aplikasi ;;
      6) menu_server ;;
      7) menu_database ;;
      8) menu_setelan ;;
      9) dashboard; trap 'printf "\033[?25h\033[0m\n"' EXIT ;;
      10) diagnosa; jeda ;;
    esac
  done
}

# ================================================================== utama ======
selesai() { printf '\033[?25h\033[0m\n'; }

hitung_lebar() {
  LEBAR="$(tput cols 2>/dev/null || echo 80)"
  [[ "$LEBAR" =~ ^[0-9]+$ ]] || LEBAR=80
  [ "$LEBAR" -gt 90 ] && LEBAR=90
  [ "$LEBAR" -lt 40 ] && LEBAR=40
  return 0
}

kumpulkan() {
  SIKLUS=$((SIKLUS+1))
  ambil_host
  ambil_service
  if [ "$SIKLUS" -eq 1 ] || [ $((SIKLUS % 2)) -eq 1 ]; then ambil_stat; fi
  ambil_health
  if [ "$SIKLUS" -eq 1 ] || [ $(((SIKLUS-1) % 5)) -eq 0 ]; then ambil_data; ambil_ringkasan; fi
}

dashboard() {
  local k=""
  trap selesai EXIT
  trap ':' INT                 # Ctrl+C hanya menghentikan log/aksi, bukan dashboard
  printf '\033[?25l\033[2J'
  while true; do
    hitung_lebar
    kumpulkan
    gambar
    if read -rsn1 -t "$INTERVAL" k; then
      case "$k" in
        q|Q) break ;;
        a|A) aksi ganti_alamat ;;
        r|R) aksi menu_restart ;;
        l|L) aksi menu_log ;;
        b|B) aksi menu_backup ;;
        s|S) aksi sql_jalan ;;
        e|E) aksi menu_env ;;
        c|C) aksi menu_cek_dns ;;
      esac
      SIKLUS=0
    fi
  done
  printf '\033[2J\033[H'
}

siapkan_docker

# Pintasan dari start.sh: ./start.sh --limit → langsung ke menu batas gift & klaim.
if [ "$LANGSUNG_LIMIT" = 1 ]; then
  [ -t 0 ] && [ -t 1 ] || { echo "Menu perlu terminal interaktif (jalankan lewat ssh)." >&2; exit 1; }
  hitung_lebar
  limit_gift
  exit $?
fi

# Pintasan dari start.sh: ./start.sh --backup-drive → langsung ke menu Backup penting & Google Drive.
if [ "$LANGSUNG_BACKUP_DRIVE" = 1 ]; then
  [ -t 0 ] && [ -t 1 ] || { echo "Menu perlu terminal interaktif (jalankan lewat ssh)." >&2; exit 1; }
  hitung_lebar
  siapkan_panel
  menu_backup_drive
  exit $?
fi

# Pintasan dari start.sh: ./start.sh --kyrstal [ID JUMLAH]
if [ "$LANGSUNG_KYRSTAL" = 1 ]; then
  [ -t 0 ] && [ -t 1 ] || { echo "Gift Kyrstal perlu terminal interaktif (jalankan lewat ssh)." >&2; exit 1; }
  hitung_lebar
  siapkan_panel
  if [ -n "$KYRSTAL_ID" ]; then kirim_kyrstal "$KYRSTAL_ID" "$KYRSTAL_JUMLAH"; else gift_kyrstal; fi
  exit $?
fi

if [ -n "$ALAMAT_CLI" ]; then
  baru="$(normalisasi_alamat "$ALAMAT_CLI")"
  case "$baru" in http://*|https://*) ;; *) echo "Alamat tidak valid: $ALAMAT_CLI" >&2; exit 1 ;; esac
  case "$baru" in https://*) cek_dns "${baru#https://}" ;; esac
  terapkan_alamat "$baru"
  exit $?
fi

if [ "$SEKALI" = "1" ] || [ ! -t 0 ] || [ ! -t 1 ]; then
  SEKALI=1
  hitung_lebar
  kumpulkan
  ambil_data
  gambar
  exit 0
fi

menu_utama
