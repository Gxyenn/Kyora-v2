#!/usr/bin/env bash
# =============================================================================
#  Kyora · Pindahkan media chat/gift/background dari database ke layanan luar
#
#  Sebelum kebijakan hibrida, commit 4a0412f menyimpan SEMUA unggahan ke tabel
#  `public.media` (termasuk background dan lampiran chat/gift sebagai kind='lain').
#  Skrip ini memindahkan baris warisan itu ke Imgur (cadangan: catbox.moe), mengganti
#  setiap rujukan `/media/<id>` di database menjadi URL layanan luar, lalu menghapus
#  baris media tersebut.
#
#  Pemakaian (dari folder vps/):
#      ./media-pindah.sh --dry-run      lihat rencana (bawaan, tidak mengubah apa pun)
#      ./media-pindah.sh --terapkan     unggah + ganti rujukan + hapus baris (minta konfirmasi)
#      ./media-pindah.sh --help
#
#  Aman dijalankan berulang (idempoten): baris yang sudah pindah tidak ada lagi di DB.
#  Tidak ada data yang dihapus tanpa --terapkan dan konfirmasi "YA".
# =============================================================================
echo "media-pindah.sh dinonaktifkan: semua media kini disimpan di server sendiri (public.media)." >&2
echo "Skrip ini memindahkan media KELUAR ke Imgur/catbox dan menghapus barisnya — tidak dipakai lagi." >&2
exit 1

set -euo pipefail
cd "$(dirname -- "${BASH_SOURCE[0]}")"
DIR="$(pwd)"
export LC_ALL=C

bantuan() { sed -n '2,/^# =====/p' "$DIR/$(basename "${BASH_SOURCE[0]}")" | sed '$d' | sed 's/^# \{0,1\}//'; }

MODE="dry"
for a in "$@"; do
  case "$a" in
    -h|--help) bantuan; exit 0 ;;
    --dry-run) MODE="dry" ;;
    --terapkan) MODE="apply" ;;
    *) echo "Pilihan tidak dikenal: $a (coba --help)" >&2; exit 1 ;;
  esac
done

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

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

IMGUR_CLIENT_ID="${KYORA_IMGUR_CLIENT_ID:-546c25a59c58ad7}"
IMGUR_UPLOAD="https://api.imgur.com/3/image"
CATBOX_UPLOAD="https://catbox.moe/user/api.php"

# ---------------------------------------------------------------- sqld (chat/gift)
sqld_jalan() { # sqld_jalan "SQL" → mencetak balasan JSON pipeline
  Q="$1" python3 -I -c 'import json,os;print(json.dumps({"requests":[{"type":"execute","stmt":{"sql":os.environ["Q"]}},{"type":"close"}]}))' \
    | dk run --rm -i --network kyora_default curlimages/curl:8.11.1 -sS -m 60 \
        -H 'Content-Type: application/json' --data-binary @- http://sqld:8080/v2/pipeline 2>/dev/null
}

sqld_ok() { # sqld_ok "SQL" → 0 bila perintah dieksekusi tanpa galat
  local jawab
  jawab="$(sqld_jalan "$1")" || return 1
  printf '%s' "$jawab" | python3 -I -c 'import json,sys
try: d=json.load(sys.stdin)
except Exception: sys.exit(1)
r=(d.get("results") or [{}])[0]
sys.exit(0 if r.get("type")=="ok" else 1)'
}

# Hitung rujukan di sqld (chat global + inbox). Gagal = keluar 1.
sqld_hitung() {
  local id="$1" jawab
  jawab="$(sqld_jalan "SELECT (SELECT count(*) FROM global_messages WHERE body LIKE '%/media/$id%') + (SELECT count(*) FROM inbox WHERE body LIKE '%/media/$id%' OR reply_preview LIKE '%/media/$id%') + (SELECT count(*) FROM premium_gifts WHERE message LIKE '%/media/$id%')")" || return 1
  printf '%s' "$jawab" | python3 -I -c 'import json,sys
try: d=json.load(sys.stdin)
except Exception: sys.exit(1)
r=(d.get("results") or [{}])[0]
if r.get("type")!="ok": sys.exit(1)
rows=r["response"]["result"].get("rows") or []
print(rows[0][0].get("value",0) if rows else 0)'
}

# ---------------------------------------------------------------- unggah
unggah_imgur() { # unggah_imgur BERKAS NAMA → URL atau kosong
  local f="$1" nama="$2" jawab
  jawab="$(curl -sS -m 180 -H "Authorization: Client-ID $IMGUR_CLIENT_ID" \
    -F "image=@$f;filename=$nama" "$IMGUR_UPLOAD" 2>/dev/null || true)"
  printf '%s' "$jawab" | python3 -I -c 'import json,sys
try: d=json.load(sys.stdin)
except Exception: sys.exit(0)
print(((d.get("data") or {}).get("link") or "").strip())'
}

unggah_catbox() { # unggah_catbox BERKAS NAMA → URL atau kosong
  local f="$1" nama="$2" jawab
  jawab="$(curl -sS -m 180 -F "reqtype=fileupload" -F "fileToUpload=@$f;filename=$nama" \
    "$CATBOX_UPLOAD" 2>/dev/null || true)"
  jawab="$(printf '%s' "$jawab" | tr -d '\r\n')"
  case "$jawab" in http://*|https://*) printf '%s' "$jawab" ;; *) printf '' ;; esac
}

unggah_luar() { # unggah_luar BERKAS NAMA → URL (Imgur dulu, catbox cadangan)
  local url=""
  url="$(unggah_imgur "$1" "$2")"
  [ -n "$url" ] && { printf '%s' "$url"; return 0; }
  echo "    Imgur gagal — mencoba catbox…" >&2
  url="$(unggah_catbox "$1" "$2")"
  [ -n "$url" ] && { printf '%s' "$url"; return 0; }
  return 1
}

# ---------------------------------------------------------------- ganti rujukan
ganti_pg() { # ganti_pg ID URL → ganti di Postgres
  local id="$1" url="$2"
  case "$url" in *"'"*|*$'\n'*) echo "  URL tidak aman, dibatalkan: $url" >&2; return 1 ;; esac
  psql_a -v ON_ERROR_STOP=1 <<SQL
BEGIN;
UPDATE public.users SET avatar_url = replace(avatar_url, '/media/$id', '$url')
 WHERE avatar_url LIKE '%/media/$id%';
UPDATE public.users SET background_url = replace(background_url, '/media/$id', '$url')
 WHERE background_url LIKE '%/media/$id%';
UPDATE public.global_messages SET body = replace(body, '/media/$id', '$url')
 WHERE body LIKE '%/media/$id%';
UPDATE public.premium_requests SET proof_url = replace(proof_url, '/media/$id', '$url')
 WHERE proof_url LIKE '%/media/$id%';
UPDATE public.app_settings SET value = replace(value::text, '/media/$id', '$url')::jsonb
 WHERE value::text LIKE '%/media/$id%';
COMMIT;
SQL
}

ganti_sqld() { # ganti_sqld ID URL
  local id="$1" url="$2"
  case "$url" in *"'"*|*$'\n'*) return 1 ;; esac
  sqld_ok "UPDATE global_messages SET body = replace(body, '/media/$id', '$url') WHERE body LIKE '%/media/$id%'" || return 1
  sqld_ok "UPDATE inbox SET body = replace(body, '/media/$id', '$url') WHERE body LIKE '%/media/$id%'" || return 1
  sqld_ok "UPDATE inbox SET reply_preview = replace(reply_preview, '/media/$id', '$url') WHERE reply_preview LIKE '%/media/$id%'" || return 1
  sqld_ok "UPDATE premium_gifts SET message = replace(message, '/media/$id', '$url') WHERE message LIKE '%/media/$id%'" || return 1
}

hapus_pg() { psql_a -c "DELETE FROM public.media WHERE id = '$1'"; }

siapkan_docker

# Baris warisan: background + lain (chat/gift/stiker). Avatar & bukti TIDAK disentuh.
mapfile -t BARIS < <(psql_a -F $'\t' -c "
  SELECT id::text, kind, mime, ukuran, replace(encode(data, 'base64'), E'\n', '')
    FROM public.media WHERE kind IN ('background','lain')
   ORDER BY created_at")

if [ "${#BARIS[@]}" -eq 0 ] || [ -z "${BARIS[0]:-}" ]; then
  echo "Tidak ada media warisan (kind background/lain) di database. Tidak ada yang perlu dipindah."
  exit 0
fi

if [ "$MODE" = "apply" ]; then
  echo "Mode TERAPKAN: media chat/gift/background akan diunggah ke layanan luar,"
  echo "rujukan /media/<id> diganti URL, lalu baris media dihapus dari database."
  read -r -p "Ketik YA untuk melanjutkan: " jawab || true
  [ "$jawab" = "YA" ] || { echo "Dibatalkan. Tidak ada perubahan."; exit 0; }
fi

echo "Media warisan yang ditemukan: ${#BARIS[@]} berkas"
printf '%-38s %-12s %10s\n' "ID" "JENIS" "UKURAN"

TOTAL=0
for baris in "${BARIS[@]}"; do
  IFS=$'\t' read -r id kind mime ukuran b64 <<<"$baris"
  [ -n "${id:-}" ] || continue
  TOTAL=$((TOTAL + 1))
  ref_pg="$(psql_a -c "
    SELECT
      (SELECT count(*) FROM public.users WHERE avatar_url LIKE '%/media/$id%') +
      (SELECT count(*) FROM public.users WHERE background_url LIKE '%/media/$id%') +
      (SELECT count(*) FROM public.global_messages WHERE body LIKE '%/media/$id%') +
      (SELECT count(*) FROM public.app_settings WHERE value::text LIKE '%/media/$id%')")"
  ref_sqld="$(sqld_hitung "$id" 2>/dev/null || echo '?')"
  printf '%-38s %-12s %10s\n' "$id" "$kind" "$ukuran"
  echo "    rujukan Postgres=$ref_pg sqld=$ref_sqld"

  if [ "$MODE" = "dry" ]; then
    echo "    rencana: unggah ke Imgur/catbox → ganti /media/$id → hapus baris"
    continue
  fi

  # `lain` hampir selalu hidup di sqld; kalau sqld tidak terbaca, jangan hapus barisnya.
  if [ "$kind" = "lain" ] && [ "$ref_sqld" = "?" ]; then
    echo "    DILEWATI: sqld tidak terbaca, jadi rujukan chat/gift tidak bisa dipastikan."
    continue
  fi

  ekst="jpg"
  case "$mime" in image/png) ekst="png" ;; image/webp) ekst="webp" ;; esac
  f="$TMP/$id.$ekst"
  printf '%s' "$b64" | base64 -d > "$f" 2>/dev/null || { echo "    GAGAL: biner tidak bisa dibaca."; continue; }
  [ -s "$f" ] || { echo "    GAGAL: berkas kosong."; continue; }

  echo "    mengunggah…"
  if ! url="$(unggah_luar "$f" "kyora-$id.$ekst")"; then
    echo "    GAGAL: Imgur dan catbox sama-sama menolak. Baris TIDAK dihapus."
    continue
  fi
  echo "    URL: $url"

  if ! ganti_pg "$id" "$url"; then
    echo "    GAGAL mengganti rujukan Postgres. Baris TIDAK dihapus."
    continue
  fi
  # `lain` (chat/gift) selalu hidup di sqld — ganti di sana walau hitungan awal 0, supaya
  # rujukan di inbox/preview yang tidak terhitung tidak tertinggal.
  if [ "$kind" = "lain" ] || [ "$ref_sqld" != "0" ]; then
    if ! ganti_sqld "$id" "$url"; then
      echo "    GAGAL mengganti rujukan sqld. Baris TIDAK dihapus (perbaiki sqld lalu ulangi)."
      continue
    fi
  fi

  hapus_pg "$id" && echo "    ok: rujukan diganti dan baris media dihapus."
done

echo
if [ "$MODE" = "dry" ]; then
  echo "Dry-run selesai: $TOTAL berkas akan dipindah. Tidak ada perubahan."
  echo "Jalankan ./media-pindah.sh --terapkan untuk benar-benar memindahkan."
else
  sisa="$(psql_a -c "SELECT count(*) FROM public.media WHERE kind IN ('background','lain')")"
  echo "Selesai. Sisa media warisan di database: $sisa"
fi
