#!/usr/bin/env bash
# Memeriksa .env dan service. Hanya membaca; nilai rahasia tidak ditampilkan.
#   ./cek.sh          env + service
#   ./cek.sh --env    env saja (dipakai pasang.sh)
cd "$(dirname "$0")" || exit 1
[ -f .env ] || { echo ".env belum ada: jalankan ./pasang.sh"; exit 1; }
ambil() { grep -E "^$1=" .env | head -n1 | cut -d= -f2- | tr -d "\"'"; }
kurang=0
periksa() { # periksa KUNCI "akibat bila kosong"
  if [ -n "$(ambil "$1")" ]; then echo "  ok     $1"; else echo "  KOSONG $1 → $2"; kurang=1; fi
}
echo "Wajib:"
for k in PUBLIC_URL POSTGRES_PASSWORD AUTHENTICATOR_PASSWORD JWT_SECRET SERVICE_ROLE_KEY KYORA_API_TOKEN KYORA_CRON_TOKEN; do
  periksa "$k" "backend tidak jalan"
done
periksa KYORA_CATALOG_KEY "daftar anime di app tidak muncul"
echo "Per fitur:"
periksa DANA_WEBHOOK_SECRET "Premium otomatis mati"
periksa MIDTRANS_SERVER_KEY "pembayaran Midtrans mati"
periksa MIDTRANS_PRODUCTION "mode Midtrans tidak jelas (isi true/false)"
for k in FIREBASE_PROJECT_ID FIREBASE_CLIENT_EMAIL FIREBASE_PRIVATE_KEY; do periksa "$k" "notifikasi push mati"; done
[ -n "$(ambil KYORA_GITHUB_TOKEN)" ] && echo "  ok     KYORA_GITHUB_TOKEN" || echo "  -      KYORA_GITHUB_TOKEN (opsional: hanya bila repo rilis APK privat)"

# Repo Kotlin menanam token di Social.kt; repo Flutter (Kyora-v2) dari secret
# KYORA_API_TOKEN saat build — hanya bandingkan bila berkasnya memang ada.
if [ -f ../app/src/main/kotlin/com/kyora/app/data/Social.kt ]; then
  app=$(grep -o 'CLOUD_API_TOKEN: String = "[^"]*"' ../app/src/main/kotlin/com/kyora/app/data/Social.kt | cut -d'"' -f2)
  [ "$app" = "$(ambil KYORA_API_TOKEN)" ] && echo "  ok     token app = token server" || { echo "  BEDA   token app ≠ KYORA_API_TOKEN"; kurang=1; }
else
  echo "  -      token app tidak ada di repo ini (Flutter: samakan secret KYORA_API_TOKEN dengan .env)"
fi
p=$(ambil FIREBASE_PROJECT_ID)
if [ -f ../app/google-services.json ]; then
  g=$(grep -o '"project_id": *"[^"]*"' ../app/google-services.json | cut -d'"' -f4)
  [ -z "$p" ] || [ "$p" = "$g" ] || { echo "  BEDA   FIREBASE_PROJECT_ID harus $g"; kurang=1; }
fi

bentuk() { # bentuk KUNCI REGEX "keterangan" — hanya bila terisi
  local v; v=$(ambil "$1")
  [ -z "$v" ] || [[ "$v" =~ $2 ]] || { echo "  SALAH  $1 → $3"; kurang=1; }
}
bentuk PUBLIC_URL '^https?://' "harus diawali http:// atau https://"
bentuk FIREBASE_CLIENT_EMAIL '@.+\.gserviceaccount\.com$' "harus email service account"
bentuk FIREBASE_PRIVATE_KEY 'BEGIN PRIVATE KEY.+END PRIVATE KEY' "tidak utuh (tempel seluruh private_key)"

[ -s ../sql/penuh-basic.sql ] && echo "  ok     sql/penuh-basic.sql" || { echo "  KOSONG sql/penuh-basic.sql → impor basic tidak tersedia"; kurang=1; }

if [ "${1:-}" = "--env" ]; then
  [ "$kurang" = 0 ] && echo "Env lengkap."
  exit "$kurang"
fi
echo "Service:"
docker compose ps --format '  {{.Service}}: {{.Status}}' 2>/dev/null || echo "  jalankan dengan sudo: sudo ./cek.sh"
[ "$kurang" = 0 ] && echo "Semua lengkap." || echo "Ada yang perlu diisi: nano .env  lalu  sudo docker compose up -d kyora"
exit "$kurang"
