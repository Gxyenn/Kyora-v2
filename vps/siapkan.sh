#!/usr/bin/env bash
# Membuat berkas .env berisi semua nilai rahasia yang bisa dibuat otomatis.
# Pemakaian:  ./siapkan.sh http://IP_VPS      atau      ./siapkan.sh https://api.domainkamu.com
# Aman dijalankan ulang: nilai yang sudah terisi tidak ditimpa.
set -euo pipefail
cd "$(dirname "$0")"

PUBLIC="${1:-}"
[ -f .env ] || cp .env.example .env

ambil() { grep -E "^$1=" .env | head -n1 | cut -d= -f2- || true; }
isi() { # isi KUNCI NILAI  → hanya bila KUNCI masih kosong
  local k="$1" v="$2"
  [ -n "$(ambil "$k")" ] && return 0
  if grep -qE "^${k}=" .env; then sed -i "s|^${k}=.*|${k}=${v}|" .env; else echo "${k}=${v}" >> .env; fi
}
paksa() { local k="$1" v="$2"; if grep -qE "^${k}=" .env; then sed -i "s|^${k}=.*|${k}=${v}|" .env; else printf '\n%s=%s\n' "$k" "$v" >> .env; fi; }
acak() { openssl rand -hex "$1"; }
b64() { openssl base64 -A | tr '+/' '-_' | tr -d '='; }

if [ -n "$PUBLIC" ]; then
  PUBLIC="${PUBLIC%/}"
  paksa PUBLIC_URL "$PUBLIC"
  case "$PUBLIC" in
    https://*) paksa DOMAIN "${PUBLIC#https://}" ;;
    *)         paksa DOMAIN ":80" ;;
  esac
fi
[ -n "$(ambil PUBLIC_URL)" ] || { echo "Isi dulu alamat VPS:  ./siapkan.sh http://IP_VPS"; exit 1; }

isi POSTGRES_PASSWORD "$(acak 16)"
isi AUTHENTICATOR_PASSWORD "$(acak 16)"
isi JWT_SECRET "$(acak 32)"
isi KYORA_CRON_TOKEN "$(acak 24)"
isi KYORA_PANEL_TOKEN "$(acak 32)"

# Kunci service_role = JWT yang ditandatangani JWT_SECRET (dipakai backend untuk bicara ke PostgREST).
if [ -z "$(ambil SERVICE_ROLE_KEY)" ]; then
  H=$(printf '{"alg":"HS256","typ":"JWT"}' | b64)
  P=$(printf '{"role":"service_role","iss":"kyora","iat":%s}' "$(date +%s)" | b64)
  S=$(printf '%s.%s' "$H" "$P" | openssl dgst -sha256 -hmac "$(ambil JWT_SECRET)" -binary | b64)
  isi SERVICE_ROLE_KEY "$H.$P.$S"
fi

# Token APK↔backend harus SAMA dengan yang tertanam di aplikasi (AccountConfig.CLOUD_API_TOKEN).
if [ -z "$(ambil KYORA_API_TOKEN)" ]; then
  T=$(grep -o 'CLOUD_API_TOKEN: String = "[^"]*"' ../app/src/main/kotlin/com/kyora/app/data/Social.kt | sed 's/.*"\(.*\)"/\1/' || true)
  [ -n "$T" ] && isi KYORA_API_TOKEN "$T" || echo "PERINGATAN: token API tidak ditemukan di Social.kt, isi KYORA_API_TOKEN manual."
fi

chmod 600 .env
echo "Selesai. Berkas .env siap. Sekarang isi bagian 'ISI SENDIRI' (nano .env) lalu lanjut."
