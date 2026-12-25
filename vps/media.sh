#!/usr/bin/env bash
# =============================================================================
#  Kyora · Media: database vs layanan luar
#
#  Kebijakan hibrida:
#    • Database  → avatar, bukti transfer/TRX, gambar QRIS (kind avatar/bukti/qris)
#    • Luar      → chat global, gift, background, stiker (Imgur/catbox)
#
#  Skrip ini menampilkan statistik keduanya dan membersihkan media **yatim** di database
#  (biner yang tidak lagi dirujuk users.avatar_url, users.background_url,
#  premium_requests.proof_url, atau app_settings.premium_qris.media_id). Media `qris`
#  tidak pernah dihapus otomatis.
#
#  Pembersihan TIDAK berjalan otomatis saat ada permintaan unggah; hanya lewat
#  perintah ini supaya tidak ada foto yang terhapus saat masih dipakai.
#
#  Pemakaian (dari folder vps/):
#      ./media.sh                 menu interaktif
#      ./media.sh statistik       ringkasan jumlah/ukuran/yatim
#      ./media.sh daftar-yatim    daftar media yang tidak dirujuk
#      ./media.sh bersihkan [--dry-run] [--termasuk-bukti]
#      ./media.sh --help
# =============================================================================
set -euo pipefail
cd "$(dirname -- "${BASH_SOURCE[0]}")"
DIR="$(pwd)"
export LC_ALL=C

bantuan() { sed -n '2,/^# =====/p' "$DIR/$(basename "${BASH_SOURCE[0]}")" | sed '$d' | sed 's/^# \{0,1\}//'; }
case "${1:-}" in -h|--help) bantuan; exit 0 ;; esac

DOCKER_SUDO=""
siapkan_docker() {
  command -v docker >/dev/null 2>&1 || { echo "Docker belum terpasang. Jalankan ./pasang.sh dulu." >&2; exit 1; }
  if docker info >/dev/null 2>&1; then DOCKER_SUDO=""
  elif command -v sudo >/dev/null 2>&1 && sudo docker info >/dev/null 2>&1; then DOCKER_SUDO="sudo"
  else echo "Docker tidak bisa dijalankan. Cek: sudo systemctl status docker" >&2; exit 1; fi
  [ -f "$DIR/docker-compose.yml" ] || { echo "docker-compose.yml tidak ada di $DIR" >&2; exit 1; }
}
dk() { if [ -n "$DOCKER_SUDO" ]; then sudo docker "$@"; else docker "$@"; fi; }
dc() { dk compose "$@"; }
psql_a() { dc exec -T db psql -U postgres -d postgres -X -q -v ON_ERROR_STOP=1 -A -t "$@"; }

# ID media yang masih dirujuk di Postgres (users + salinan premium_requests).
rujukan_pg() {
  psql_a -c "
    SELECT x FROM (
      SELECT substring(avatar_url from '/media/([0-9a-fA-F-]{36})') AS x FROM public.users
      UNION ALL
      SELECT substring(background_url from '/media/([0-9a-fA-F-]{36})') FROM public.users
      UNION ALL
      SELECT substring(proof_url from '/media/([0-9a-fA-F-]{36})') FROM public.premium_requests
      UNION ALL
      SELECT substring(value->>'media_id' from '/media/([0-9a-fA-F-]{36})') FROM public.app_settings
       WHERE key = 'premium_qris'
    ) s WHERE x IS NOT NULL"
}

# ID media yang masih dirujuk di sqld (inbox/chat PB, global_messages jendela 50 terbaru,
# clan_chat_messages jendela 50 terbaru, dan bukti premium_requests).
# Gagal = keluar 1; pemanggil memutuskan agar tidak salah hapus.
rujukan_sqld() {
  command -v python3 >/dev/null 2>&1 || return 1
  local pengumuman_ids
  pengumuman_ids="$(psql_a -c "SELECT id::text FROM public.global_rooms WHERE kind = 'announcement'" 2>/dev/null || true)"
  local semua_rooms
  semua_rooms="$(psql_a -c "SELECT id::text FROM public.global_rooms" 2>/dev/null || true)"
  local jawab
  jawab="$(PENGUMUMAN="$pengumuman_ids" ROOMS="$semua_rooms" python3 -c '
import json, os
reqs = [
  {"type":"execute","stmt":{"sql":"SELECT proof_url FROM premium_requests WHERE proof_url LIKE '\''%/media/%'\''"}},
  {"type":"execute","stmt":{"sql":"SELECT body FROM inbox WHERE body LIKE '\''%/media/%'\''"}},
  {"type":"execute","stmt":{"sql":"SELECT clan_id, body FROM clan_chat_messages WHERE deleted_at IS NULL AND body LIKE '\''%/media/%'\'' ORDER BY created_at DESC LIMIT 5000"}},
]
peng = set(x.strip() for x in os.environ.get("PENGUMUMAN","").splitlines() if x.strip())
rooms = [x.strip() for x in os.environ.get("ROOMS","").splitlines() if x.strip()]
for rid in rooms:
  if rid in peng:
    reqs.append({"type":"execute","stmt":{"sql":"SELECT body FROM global_messages WHERE room_id = ? AND deleted_at IS NULL AND body LIKE '\''%/media/%'\''","args":[{"type":"text","value":rid}]}})
  else:
    reqs.append({"type":"execute","stmt":{"sql":"SELECT body FROM (SELECT body, deleted_at FROM global_messages WHERE room_id = ? ORDER BY created_at DESC LIMIT 50) WHERE deleted_at IS NULL AND body LIKE '\''%/media/%'\''","args":[{"type":"text","value":rid}]}})
reqs.append({"type":"close"})
print(json.dumps({"requests": reqs}))
' | dk run --rm -i --network kyora_default curlimages/curl:8.11.1 -sS -m 45 \
        -H 'Content-Type: application/json' --data-binary @- http://sqld:8080/v2/pipeline 2>/dev/null)" || return 1
  python3 -c '
import sys, json, re
try: d = json.load(sys.stdin)
except Exception: sys.exit(1)
found = set()
for res in d.get("results", []):
    if res.get("type") != "ok": continue
    resp = res.get("response", {})
    if resp.get("type") != "execute": continue
    for row in resp["result"].get("rows", []):
        for c in row:
            v = "" if c.get("type") == "null" else str(c.get("value") or "")
            for m in re.finditer(r"/media/([0-9a-fA-F-]{36})", v):
                found.add(m.group(1).lower())
for x in sorted(found):
    print(x)
' <<<"$jawab"
}

# Daftar id yatim: tidak dirujuk di Postgres maupun sqld (melindungi stiker, qris, dan PB chat).
# Argumen: termasuk_bukti(0/1) sqld_ok(0/1)
hitung_yatim() {
  local termasuk_bukti="$1" sqld_ok="$2"
  local -a kandidat=() tetap=()
  mapfile -t kandidat < <(psql_a -F $'\t' -c "
    WITH rujuk AS (
      SELECT substring(avatar_url from '/media/([0-9a-fA-F-]{36})') AS x FROM public.users
      UNION ALL
      SELECT substring(background_url from '/media/([0-9a-fA-F-]{36})') FROM public.users
      UNION ALL
      SELECT substring(logo_url from '/media/([0-9a-fA-F-]{36})') FROM public.clans WHERE status = 'active'
      UNION ALL
      SELECT substring(banner_url from '/media/([0-9a-fA-F-]{36})') FROM public.clans WHERE status = 'active'
      UNION ALL
      SELECT substring(proof_url from '/media/([0-9a-fA-F-]{36})') FROM public.premium_requests
      UNION ALL
      SELECT (m)[1] FROM public.app_settings, regexp_matches(value::text, '/media/([0-9a-fA-F-]{36})', 'g') AS m
      UNION ALL
      SELECT value->>'media_id' FROM public.app_settings WHERE key = 'premium_qris'
    )
    SELECT m.id::text, m.kind, m.ukuran FROM public.media m
     WHERE m.kind NOT IN ('qris', 'stiker')
       AND m.created_at < now() - interval '30 minutes'
       AND NOT EXISTS (SELECT 1 FROM rujuk r WHERE lower(r.x) = lower(m.id::text))
     ORDER BY m.created_at")
  local id kind ukuran
  if [ "$termasuk_bukti" = "0" ]; then
    for baris in "${kandidat[@]}"; do
      IFS=$'\t' read -r id kind ukuran <<<"$baris"
      [ "$kind" = "bukti" ] || tetap+=("$baris")
    done
  else
    tetap=("${kandidat[@]}")
  fi
  if [ "$sqld_ok" = "1" ]; then
    local -A dipakai=()
    while read -r id; do [ -n "$id" ] && dipakai["$id"]=1; done < <(rujukan_sqld || true)
    local -a saring=()
    for baris in "${tetap[@]}"; do
      IFS=$'\t' read -r id kind ukuran <<<"$baris"
      [ -n "${dipakai[${id,,}]:-}" ] || saring+=("$baris")
    done
    tetap=("${saring[@]}")
  else
    # Tanpa sqld, jangan sentuh media chat/feedback/bukti yang rujukannya hidup di sqld.
    local -a aman=()
    for baris in "${tetap[@]}"; do
      IFS=$'\t' read -r id kind ukuran <<<"$baris"
      case "$kind" in
        chat_pb|chat_global|chat_clan|feedback|bukti) ;;
        *) aman+=("$baris") ;;
      esac
    done
    tetap=("${aman[@]}")
  fi
  printf '%s\n' "${tetap[@]}"
}

statistik_luar() {
  printf 'Media warisan di layanan luar (URL Imgur/catbox lama)\n\n'
  psql_a -F ' | ' -c "
    SELECT 'avatar (users.avatar_url)' AS bagian, count(*) AS jumlah
      FROM public.users WHERE avatar_url ILIKE '%imgur%' OR avatar_url ILIKE '%catbox%'
    UNION ALL
    SELECT 'background (users.background_url)', count(*)
      FROM public.users WHERE background_url ILIKE '%imgur%' OR background_url ILIKE '%catbox%'
    UNION ALL
    SELECT 'bukti lama (premium_requests.proof_url)', count(*)
      FROM public.premium_requests WHERE proof_url ILIKE '%imgur%' OR proof_url ILIKE '%catbox%'"
}

statistik() {
  printf 'Media di server Kyora sendiri (public.media) — semua jenis\n\n'
  psql_a -F ' | ' -c "
    SELECT kind AS jenis, count(*) AS jumlah,
           pg_size_pretty(COALESCE(sum(ukuran),0)::bigint) AS ukuran
      FROM public.media GROUP BY kind ORDER BY kind"
  printf '\n'
  psql_a -F ' | ' -c "
    SELECT count(*) AS total_berkas,
           pg_size_pretty(COALESCE(sum(ukuran),0)::bigint) AS total_ukuran,
           pg_size_pretty(pg_total_relation_size('public.media')) AS termasuk_indeks
      FROM public.media"
  local sqld_ok=0
  rujukan_sqld >/dev/null 2>&1 && sqld_ok=1
  local jumlah
  jumlah="$(hitung_yatim 1 "$sqld_ok" | grep -c . || true)"
  printf '\n  Yatim (tidak dirujuk, >30 menit): %s berkas\n' "$jumlah"
  [ "$sqld_ok" = "1" ] || printf '  Catatan: sqld tidak terbaca; media chat & bukti dilewati agar aman.\n'
  printf '\n'
  statistik_luar
}

daftar_yatim() {
  local sqld_ok=0
  rujukan_sqld >/dev/null 2>&1 && sqld_ok=1
  local -a yatim=()
  mapfile -t yatim < <(hitung_yatim 1 "$sqld_ok")
  if [ "${#yatim[@]}" -eq 0 ] || [ -z "${yatim[0]:-}" ]; then
    echo "Tidak ada media yatim."
    return 0
  fi
  printf '%-38s %-12s %10s\n' "ID" "JENIS" "UKURAN"
  local id kind ukuran
  for baris in "${yatim[@]}"; do
    IFS=$'\t' read -r id kind ukuran <<<"$baris"
    printf '%-38s %-12s %10s\n' "$id" "$kind" "$ukuran"
  done
}

bersihkan() {
  local dry=0 termasuk=0
  for a in "$@"; do
    case "$a" in
      --dry-run) dry=1 ;;
      --termasuk-bukti) termasuk=1 ;;
      *) echo "Pilihan tidak dikenal: $a" >&2; return 1 ;;
    esac
  done
  local sqld_ok=0
  rujukan_sqld >/dev/null 2>&1 && sqld_ok=1
  if [ "$termasuk" = "1" ] && [ "$sqld_ok" = "0" ]; then
    echo "sqld tidak bisa dibaca — pembersihan bukti dibatalkan agar bukti yang masih dipakai tidak terhapus." >&2
    echo "Jalankan tanpa --termasuk-bukti (hanya avatar/background/lain), atau pastikan sqld hidup." >&2
    return 1
  fi
  local -a yatim=()
  mapfile -t yatim < <(hitung_yatim "$termasuk" "$sqld_ok")
  if [ "${#yatim[@]}" -eq 0 ] || [ -z "${yatim[0]:-}" ]; then
    echo "Tidak ada media yatim yang perlu dibersihkan."
    return 0
  fi
  local total=0 id kind ukuran
  for baris in "${yatim[@]}"; do
    IFS=$'\t' read -r id kind ukuran <<<"$baris"
    total=$((total + ukuran))
  done
  printf 'Akan menghapus %d berkas yatim (%s byte).\n' "${#yatim[@]}" "$total"
  if [ "$dry" = "1" ]; then
    echo "Dry-run: tidak ada yang dihapus."
    return 0
  fi
  local n=0
  for baris in "${yatim[@]}"; do
    IFS=$'\t' read -r id kind ukuran <<<"$baris"
    psql_a -c "DELETE FROM public.media WHERE id = '$id'" >/dev/null && n=$((n+1))
  done
  echo "Selesai: $n berkas dihapus."
}

siapkan_docker
case "${1:-menu}" in
  menu)
    while true; do
      printf '\nMedia Kyora\n  1) Statistik (database vs layanan luar)\n  2) Daftar yatim\n  3) Bersihkan yatim (dry-run)\n  4) Bersihkan yatim (termasuk bukti)\n  5) Pindahkan media chat/gift/background ke luar (dry-run)\n  6) Pindahkan media chat/gift/background ke luar (TERAPKAN)\n  0) Keluar\n'
      read -r -p "Pilih: " p || exit 0
      case "$p" in
        1) statistik ;;
        2) daftar_yatim ;;
        3) bersihkan --dry-run ;;
        4) bersihkan --termasuk-bukti ;;
        5) bash "$DIR/media-pindah.sh" --dry-run ;;
        6) bash "$DIR/media-pindah.sh" --terapkan ;;
        0|"") exit 0 ;;
        *) echo "Pilihan tidak dikenal." ;;
      esac
    done
    ;;
  statistik) statistik ;;
  daftar-yatim) daftar_yatim ;;
  bersihkan) shift; bersihkan "$@" ;;
  *) echo "Perintah tidak dikenal: $1 (coba --help)" >&2; exit 1 ;;
esac
