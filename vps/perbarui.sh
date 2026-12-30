#!/usr/bin/env bash
# =============================================================================
#  Kyora — Perbarui Backend (SATU alur untuk start.sh --update dan panel)
#
#      bash vps/perbarui.sh [--tanpa-konfirmasi]
#
#  Urutan tetap, tidak bisa ditukar:
#    [1/6] Backup ringkas dulu        gagal → BERHENTI, tidak ada yang diubah
#    [2/6] Tarik pembaruan repo       perubahan lokal disalin ke ~/backup/lokal-<waktu>/
#                                     lalu berkasnya dikembalikan ke versi repo,
#                                     baru git pull --ff-only (.env & data tidak disentuh)
#    [3/6] Migrasi database           gagal → backend lama tetap jalan
#    [4/6] Build & nyalakan backend   gagal → pesan jelas + cara lihat log
#    [5/6] Muat ulang PostgREST+Caddy
#    [6/6] Verifikasi sehat           /health harus 200 + sqld sehat
#
#  Aman diulang: backup selalu baru, pull ff-only, migrasi tercatat, build idempoten.
# =============================================================================
set -o pipefail
DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$DIR/.." && pwd)"
ENV_FILE="$DIR/.env"
BACKUP_DIR="${BACKUP_DIR:-$HOME/backup}"

if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  C_HIJAU=$'\033[32m'; C_KUNING=$'\033[33m'; C_MERAH=$'\033[31m'; C_BIRU=$'\033[36m'
  C_TEBAL=$'\033[1m';  C_REDUP=$'\033[2m';   C_MATI=$'\033[0m'
else
  C_HIJAU=""; C_KUNING=""; C_MERAH=""; C_BIRU=""; C_TEBAL=""; C_REDUP=""; C_MATI=""
fi

env_ambil() {
  [ -f "$ENV_FILE" ] || return 0
  grep -E "^$1=" "$ENV_FILE" 2>/dev/null | head -n1 | cut -d= -f2- | tr -d "\"'" || true
}

DOCKER_SUDO=""
if command -v docker >/dev/null 2>&1; then
  if docker info >/dev/null 2>&1; then DOCKER_SUDO=""
  elif sudo docker info >/dev/null 2>&1; then DOCKER_SUDO="sudo"; fi
fi
dc() { ( cd "$DIR" && if [ -n "$DOCKER_SUDO" ]; then sudo docker compose "$@"; else docker compose "$@"; fi ); }

langkah() { # langkah "[1/6] Label" perintah... → spinner ringkas, log hanya bila gagal
  local label="$1"; shift
  local log rc mulai detik
  log="$(mktemp)" || return 1
  mulai=$(date +%s)
  printf '  %s…%s %s\n' "$C_BIRU" "$C_MATI" "$label"
  "$@" >"$log" 2>&1; rc=$?
  detik=$(( $(date +%s) - mulai ))
  if [ "$rc" -eq 0 ]; then
    printf '  %s✓%s %s %s(%ds)%s\n' "$C_HIJAU" "$C_MATI" "$label" "$C_REDUP" "$detik" "$C_MATI"
    rm -f "$log"; return 0
  fi
  printf '  %s✗ %s (%ds)%s\n\n' "$C_MERAH" "$label" "$detik" "$C_MATI" >&2
  tail -n 20 "$log" | sed 's/^/    /' >&2
  rm -f "$log"
  return 1
}

gagal() { # gagal "pesan" "langkah berikutnya"
  printf '\n  %sxx Perbarui BERHENTI: %s%s\n' "$C_MERAH" "$1" "$C_MATI" >&2
  printf '  Backend yang lama tetap berjalan. %s\n' "$2" >&2
  exit 1
}

tarik_repo() {
  cd "$ROOT" || return 1
  command -v git >/dev/null 2>&1 || { echo "git tidak ditemukan." >&2; return 1; }
  # Perubahan lokal pada berkas teracak: salin dulu ke folder backup (di luar repo),
  # lalu kembalikan berkas itu ke versi repo supaya pull tidak pernah bentrok.
  # Berkas tak teracak (.env, data, backup) tidak disentuh sama sekali.
  local -a ubah=()
  mapfile -t ubah < <(git diff --name-only; git diff --cached --name-only)
  if [ "${#ubah[@]}" -gt 0 ]; then
    local tujuan="$BACKUP_DIR/lokal-$(date +%Y%m%d-%H%M%S)" f
    mkdir -p "$tujuan" || return 1
    for f in "${ubah[@]}"; do
      [ -n "$f" ] || continue
      mkdir -p "$tujuan/$(dirname "$f")"
      cp -a "$ROOT/$f" "$tujuan/$f" 2>/dev/null || true
    done
    printf '  Perubahan lokal (%d berkas) disalin ke %s\n' "${#ubah[@]}" "$tujuan"
    printf '%s\n' "${ubah[@]}" | sed 's/^/    /'
    git checkout -- "${ubah[@]}" || return 1
    git reset -q HEAD -- "${ubah[@]}" 2>/dev/null || true
    git checkout -- "${ubah[@]}" 2>/dev/null || true
  fi
  git pull --ff-only || return 1
  printf '  Sekarang di: %s\n' "$(git log -1 --format='%h %s')"
}

verifikasi_sehat() {
  local pub base token kode i
  pub="$(env_ambil PUBLIC_URL)"; pub="${pub%/}"
  base="http://127.0.0.1"
  case "$pub" in https://*) base="$pub" ;; esac
  token="$(env_ambil KYORA_API_TOKEN)"
  for i in $(seq 1 30); do
    kode="$(curl -s -o /dev/null -m 5 -w '%{http_code}' -H "x-kyora-token: $token" "$base/health" 2>/dev/null || echo 000)"
    [ "$kode" = "200" ] && { printf '  /health menjawab 200.\n'; break; }
    [ "$i" -eq 30 ] && { echo "/health menjawab ${kode:-000} setelah 30x coba." >&2; return 1; }
    sleep 2
  done
  bash "$DIR/sehat-sqld.sh" || return 1
}

# ====================================================================== utama ==
printf '%sPerbarui Backend%s  (backup → pull aman → migrasi → build → reload → verifikasi)\n\n' "$C_TEBAL" "$C_MATI"
printf '  Repo: %s (branch %s)\n' \
  "$(git -C "$ROOT" remote get-url origin 2>/dev/null || echo '-')" \
  "$(git -C "$ROOT" rev-parse --abbrev-ref HEAD 2>/dev/null || echo '-')"
if [ "${1:-}" != "--tanpa-konfirmasi" ] && [ -t 0 ]; then
  j=""; read -r -p "  Perbarui backend sekarang? Backup ringkas dibuat dulu. (y/N): " j || true
  case "$j" in y|Y|ya|YA) ;; *) echo "  Dibatalkan."; exit 0 ;; esac
fi

langkah "[1/6] Backup ringkas pra-update" bash "$DIR/backup.sh" --ringkas \
  || gagal "backup pra-update gagal, pembaruan tidak dilanjutkan." \
           "Periksa ruang disk di $BACKUP_DIR, lalu ulangi."
langkah "[2/6] Menarik pembaruan repo (perubahan lokal diamankan dulu)" tarik_repo \
  || gagal "git pull gagal." \
           "Periksa koneksi/branch repo, lalu ulangi. Salinan perubahan lokal ada di $BACKUP_DIR."
langkah "[3/6] Menerapkan migrasi database" bash "$DIR/migrasi.sh" \
  || gagal "migrasi database gagal, backend tidak dibangun ulang." \
           "Baca pesan di atas, perbaiki, lalu ulangi."
langkah "[4/6] Membangun ulang & menyalakan backend" dc up -d --build kyora \
  || gagal "build backend gagal." \
           "Lihat log: cd vps && docker compose logs --tail=80 kyora"
muat_ulang() { dc restart postgrest && dc restart caddy; }
langkah "[5/6] Muat ulang PostgREST & Caddy" muat_ulang \
  || printf '  %s!! Muat ulang gagal; coba manual: cd vps && docker compose restart postgrest caddy%s\n' "$C_KUNING" "$C_MATI"
langkah "[6/6] Verifikasi sehat (/health + sqld)" verifikasi_sehat \
  || gagal "backend baru belum sehat." \
           "Lihat log: cd vps && docker compose logs --tail=80 kyora. Backup pra-update ada di $BACKUP_DIR bila perlu pulihkan."

printf '\n  %sok Perbarui selesai dan sehat.%s Sekarang di: %s\n' \
  "$C_HIJAU" "$C_MATI" "$(git -C "$ROOT" log -1 --format='%h %s' 2>/dev/null)"
