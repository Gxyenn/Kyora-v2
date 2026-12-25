#!/usr/bin/env bash
# =============================================================================
#  Kyora — penjaga sqld (libSQL)
#
#      ./sehat-sqld.sh            periksa sekali, perbaiki bila perlu
#      ./sehat-sqld.sh --pantau   periksa terus tiap 60 detik (Ctrl+C berhenti)
#
#  Kenapa perlu: sqld 0.24.33 punya bug write-lock (libsql issue #2286). Saat
#  beberapa penulis berjalan bersamaan dan checkpoint otomatis ikut mengantre,
#  kunci tulis bisa tertinggal di koneksi yang sudah menyerah. Sejak itu SEMUA
#  tulis membeku — baca dan /health tetap 200, jadi Docker tidak pernah
#  menyalakan ulang sendiri — sqld memutar CPU, koneksi menumpuk, dan akhirnya
#  aplikasi menerima:
#      sqld HTTP 429: {"error":"Timed out while opening database connection"}
#
#  Skrip ini memeriksa dengan TULIS sungguhan (BEGIN IMMEDIATE + ROLLBACK),
#  karena /health tidak pernah mendeteksi keadaan itu. Bila tulis tidak dijawab
#  dalam batas waktu, sqld dinyalakan ulang (aman: data ada di disk, tanpa
#  kehilangan) dan WAL di-checkpoint supaya antrean tulis dikuras.
#
#  Jalankan berkala dari crontab host, misalnya tiap 5 menit:
#      */5 * * * * bash /path/ke/kyora/vps/sehat-sqld.sh >/dev/null 2>&1
# =============================================================================
set -uo pipefail
cd "$(dirname "$0")"

BATAS_DETIK="${BATAS_DETIK:-10}"
LOG="$PWD/sehat-sqld.log"
PROBE='{"requests":[{"type":"execute","stmt":{"sql":"BEGIN IMMEDIATE"}},{"type":"execute","stmt":{"sql":"ROLLBACK"}},{"type":"close"}]}'

# `docker` bisa perlu sudo (sama seperti panel.sh / backup.sh).
DOCKER_SUDO=""
siapkan_docker() {
  command -v docker >/dev/null 2>&1 || return 1
  if docker info >/dev/null 2>&1; then DOCKER_SUDO=""
  elif command -v sudo >/dev/null 2>&1 && sudo docker info >/dev/null 2>&1; then DOCKER_SUDO="sudo"
  else return 1; fi
}
dk() { if [ -n "$DOCKER_SUDO" ]; then sudo docker "$@"; else docker "$@"; fi; }

catat() { # catat PESAN
  local baris; baris="$(date '+%F %H:%M:%S')  $*"
  printf '%s\n' "$baris"
  printf '%s\n' "$baris" >> "$LOG" 2>/dev/null || true
}

# Kirim satu pipeline ke sqld lewat curl di container cron (curlimages/curl),
# karena itu satu-satunya image di jaringan compose yang pasti punya curl.
kurir() { # kurir PIPELINE → isi jawaban
  if dk compose ps --status running --services 2>/dev/null | grep -qx cron; then
    dk compose exec -T cron curl -s -m "$BATAS_DETIK" -X POST \
      -H 'Content-Type: application/json' --data-binary "$1" http://sqld:8080/v2/pipeline 2>/dev/null
  else
    dk compose run --rm --no-deps -T --entrypoint curl cron -s -m "$BATAS_DETIK" -X POST \
      -H 'Content-Type: application/json' --data-binary "$1" http://sqld:8080/v2/pipeline 2>/dev/null
  fi
}

# Tulis dianggap sehat bila BEGIN IMMEDIATE dan ROLLBACK dua-duanya "ok" (tanpa error).
tulis_sehat() {
  local jawab jumlah
  jawab="$(kurir "$PROBE")" || return 1
  [ -n "$jawab" ] || return 1
  printf '%s' "$jawab" | grep -q '"type":"error"' && return 1
  jumlah=$(printf '%s' "$jawab" | grep -o '"type":"ok"' | wc -l)
  [ "${jumlah:-0}" -ge 2 ] || return 1
  return 0
}

checkpoint() {
  kurir '{"requests":[{"type":"execute","stmt":{"sql":"PRAGMA wal_checkpoint(TRUNCATE)"}},{"type":"close"}]}' >/dev/null
}

periksa() {
  siapkan_docker || { catat "docker tidak tersedia; pemeriksaan dilewati."; return 2; }
  dk compose ps --status running --services 2>/dev/null | grep -qx sqld || {
    catat "sqld tidak berjalan — dinyalakan."
    dk compose up -d sqld >/dev/null 2>&1 && catat "sqld dinyalakan." || catat "GAGAL menyalakan sqld."
    return 1
  }
  if tulis_sehat; then
    checkpoint
    return 0
  fi
  catat "TULIS MACET: sqld tidak menjawab BEGIN IMMEDIATE dalam ${BATAS_DETIK}s (bug write-lock sqld)."
  catat "Menyalakan ulang sqld…"
  if dk compose restart sqld >/dev/null 2>&1; then
    for _ in $(seq 1 20); do
      sleep 2
      if tulis_sehat; then catat "sqld pulih setelah dinyalakan ulang."; return 0; fi
    done
    catat "sqld masih belum sehat setelah dinyalakan ulang; cek: docker compose logs --tail=80 sqld"
    return 1
  fi
  catat "GAGAL menyalakan ulang sqld."
  return 1
}

case "${1:-}" in
  --pantau)
    catat "Memantau sqld tiap 60 detik (Ctrl+C berhenti)."
    while :; do periksa; sleep 60; done ;;
  -h|--help) sed -n '2,/^# =====/p' "${BASH_SOURCE[0]}" | sed '$d' | sed 's/^# \{0,1\}//' ;;
  "") periksa ;;
  *) echo "Pilihan tidak dikenal: $1 (pakai --pantau atau --help)" >&2; exit 2 ;;
esac
