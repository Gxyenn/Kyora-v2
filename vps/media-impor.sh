#!/usr/bin/env bash
# =============================================================================
#  Kyora · Impor media lama ke database
#
#  Memindahkan foto yang masih menunjuk layanan gambar publik (Imgur / catbox.moe)
#  ke tabel `public.media`, lalu mengganti nilainya menjadi `/media/<id>`.
#
#  Yang dipindai (sesuai kebijakan media hibrida):
#    • public.users.avatar_url        → jenis avatar
#    • premium_requests.proof_url     → jenis bukti (Postgres DAN sqld)
#
#  `background_url` TIDAK lagi dipindah ke database: sejak kebijakan hibrida, background
#  profil tetap di layanan luar (Imgur/catbox). Kalau baris `background` warisan masih ada
#  di tabel media, pindahkan keluar dengan ./media-pindah.sh.
#
#  Sifat:
#    • idempotent — URL yang sudah `/media/...` dilewati, aman dijalankan berulang.
#    • `--dry-run` hanya melaporkan rencana, tidak mengunduh/mengubah apa pun.
#    • Data lama TIDAK dihapus sebelum penggantian berhasil: biner disimpan dulu,
#      id-nya dibaca ulang, baru kolomnya di-UPDATE.
#    • Berkas yang gagal diunduh/diverifikasi dilaporkan dan dibiarkan apa adanya.
#
#  Pemakaian (dari folder vps/):
#      ./media-impor.sh
#      ./media-impor.sh --dry-run
#      ./media-impor.sh --help
# =============================================================================
set -euo pipefail
cd "$(dirname -- "${BASH_SOURCE[0]}")"
DIR="$(pwd)"
export LC_ALL=C

DRY=0
for a in "$@"; do
  case "$a" in
    --dry-run) DRY=1 ;;
    -h|--help) sed -n '2,/^# =====/p' "$DIR/$(basename "${BASH_SOURCE[0]}")" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Pilihan tidak dikenal: $a (coba --help)" >&2; exit 1 ;;
  esac
done

info() { printf '==> %s\n' "$*"; }
ok()   { printf '  ok  %s\n' "$*"; }
lewati() { printf '  -   %s\n' "$*"; }
gagal() { printf '  xx  %s\n' "$*"; }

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

psql_q() { dc exec -T db psql -U postgres -d postgres -X -q -v ON_ERROR_STOP=1 "$@"; }
psql_a() { dc exec -T db psql -U postgres -d postgres -X -q -v ON_ERROR_STOP=1 -A -t "$@"; }

# Menjalankan SQL di sqld (libSQL) lewat HTTP internal, sama seperti panel.
sqld_sql() { # sqld_sql "SQL" → cetak jawaban mentah (JSON)
  Q="$1" python3 -c 'import json,os;print(json.dumps({"requests":[{"type":"execute","stmt":{"sql":os.environ["Q"]}},{"type":"close"}]}))' 2>/dev/null \
    | dk run --rm -i --network kyora_default curlimages/curl:8.11.1 -sS -m 60 \
        -H 'Content-Type: application/json' --data-binary @- http://sqld:8080/v2/pipeline
}

command -v python3 >/dev/null 2>&1 || { echo "python3 diperlukan: apt install -y python3" >&2; exit 1; }
command -v curl >/dev/null 2>&1 || { echo "curl diperlukan: apt install -y curl" >&2; exit 1; }

POLA_LAYANAN='imgur\.com|catbox\.moe'
TMP="$(mktemp -d)"
trap 'rm -rf -- "$TMP"' EXIT

BERHASIL=0
DILEWATI=0
GAGAL=0
GAGAL_RINCI=()

# MIME + dimensi + validasi magic bytes. Cetak "mime<TAB>lebar<TAB>tinggi" atau keluar 1.
periksa_gambar() { # periksa_gambar BERKAS
  python3 - "$1" <<'PY'
import sys
p = sys.argv[1]
b = open(p, 'rb').read()
mime = ''
if len(b) >= 3 and b[0:3] == b'\xff\xd8\xff':
    mime = 'image/jpeg'
elif len(b) >= 8 and b[:8] == b'\x89PNG\r\n\x1a\n':
    mime = 'image/png'
elif len(b) >= 12 and b[:4] == b'RIFF' and b[8:12] == b'WEBP':
    mime = 'image/webp'
else:
    sys.exit(1)
w = h = ''
try:
    if mime == 'image/png':
        w = int.from_bytes(b[16:20], 'big'); h = int.from_bytes(b[20:24], 'big')
    elif mime == 'image/webp':
        t = b[12:16]
        if t == b'VP8X':
            w = 1 + int.from_bytes(b[24:27], 'little'); h = 1 + int.from_bytes(b[27:30], 'little')
        elif t == b'VP8 ':
            w = int.from_bytes(b[26:28], 'little') & 0x3fff; h = int.from_bytes(b[28:30], 'little') & 0x3fff
        elif t == b'VP8L':
            w = 1 + (((b[22] & 0x3f) << 8) | b[21]); h = 1 + (((b[24] & 0x0f) << 10) | (b[23] << 2) | ((b[22] & 0xc0) >> 6))
    elif mime == 'image/jpeg':
        i = 2
        while i + 9 < len(b):
            if b[i] != 0xff:
                i += 1; continue
            m = b[i+1]
            if 0xc0 <= m <= 0xcf and m not in (0xc4, 0xc8, 0xcc):
                h = (b[i+5] << 8) | b[i+6]; w = (b[i+7] << 8) | b[i+8]; break
            ln = (b[i+2] << 8) | b[i+3]
            if ln < 2: break
            i += 2 + ln
except Exception:
    w = h = ''
print('%s\t%s\t%s' % (mime, w, h))
PY
}

# Simpan biner ke media, cetak id. Tidak pernah mengubah data sumber.
simpan_media() { # simpan_media USER_ID JENIS MIME LEBAR TINGGI BERKAS
  local uid="$1" jenis="$2" mime="$3" lebar="$4" tinggi="$5" berkas="$6"
  local sha ukuran
  sha="$(sha256sum "$berkas" | awk '{print $1}')"
  ukuran="$(wc -c < "$berkas" | tr -d ' ')"
  python3 - "$berkas" "$uid" "$jenis" "$mime" "$ukuran" "$sha" "$lebar" "$tinggi" <<'PY' \
    | psql_a
import base64, sys
berkas, uid, jenis, mime, ukuran, sha, lebar, tinggi = sys.argv[1:9]
data = base64.b64encode(open(berkas, 'rb').read()).decode()
def q(v):
    if v == '':
        return 'NULL'
    return "'" + str(v).replace("'", "''") + "'"
# Idempoten: bila biner yang sama sudah ada untuk pengguna ini, tidak menambah baris.
print("INSERT INTO public.media (user_id, kind, mime, ukuran, sha256, data, lebar, tinggi)")
print("VALUES (%s, %s, %s, %s, %s, decode('%s','base64'), %s, %s)" % (
    q(uid), q(jenis), q(mime), ukuran, q(sha), data, q(lebar), q(tinggi)))
print("ON CONFLICT (user_id, sha256) DO NOTHING;")
print("SELECT id::text FROM public.media WHERE user_id = %s AND sha256 = %s LIMIT 1;" % (q(uid), q(sha)))
PY
}

# Ganti nilai URL di Postgres hanya bila nilainya masih URL lama (aman dari balapan).
ganti_pg() { # ganti_pg TABEL KOLOM ID_KOLOM ID LAMA BARU
  local tabel="$1" kolom="$2" idkol="$3" id="$4" lama="$5" baru="$6"
  local lama_s="${lama//\'/\'\'}" id_s="${id//\'/\'\'}" baru_s="${baru//\'/\'\'}"
  psql_q -c "UPDATE public.$tabel SET $kolom = '$baru_s' WHERE $idkol = '$id_s' AND $kolom = '$lama_s'" >/dev/null
}

ganti_sqld() { # ganti_sqld ID LAMA BARU
  local id="$1" lama="$2" baru="$3"
  local lama_s="${lama//\'/\'\'}" id_s="${id//\'/\'\'}" baru_s="${baru//\'/\'\'}"
  local jawab
  jawab="$(sqld_sql "UPDATE premium_requests SET proof_url = '$baru_s' WHERE id = '$id_s' AND proof_url = '$lama_s'")" \
    || { echo "sqld tidak bisa dihubungi" >&2; return 1; }
  python3 -c '
import sys, json
try: d = json.load(sys.stdin)
except Exception: sys.exit(1)
r = d["results"][0]
sys.exit(0 if r.get("type") == "ok" else 1)
' <<<"$jawab"
}

# Proses satu URL: unduh → verifikasi → simpan → ganti. Mengembalikan 0 bila berhasil/dilewati.
proses() { # proses JENIS USER_ID URL GANTI_FUNGSI ARG_TAMBAHAN...
  local jenis="$1" uid="$2" url="$3" ganti="$4"; shift 4
  local batas_mb
  case "$jenis" in avatar|background) batas_mb=2 ;; *) batas_mb=4 ;; esac
  local berkas="$TMP/berkas.$$.$RANDOM"

  if [ "$DRY" = "1" ]; then
    printf '  akan  impor %-10s %s\n' "$jenis" "$url"
    BERHASIL=$((BERHASIL+1))
    return 0
  fi

  if ! curl -fsSL --max-time 90 -A 'Kyora/1.0' "$url" -o "$berkas" 2>/dev/null; then
    GAGAL=$((GAGAL+1)); GAGAL_RINCI+=("$jenis $url — gagal diunduh")
    return 0
  fi
  local ukuran
  ukuran="$(wc -c < "$berkas" | tr -d ' ')"
  if [ "$ukuran" -gt $((batas_mb * 1024 * 1024)) ]; then
    GAGAL=$((GAGAL+1)); GAGAL_RINCI+=("$jenis $url — ${ukuran} byte, melebihi ${batas_mb} MB")
    rm -f -- "$berkas"; return 0
  fi
  local cek mime lebar tinggi
  if ! cek="$(periksa_gambar "$berkas")"; then
    GAGAL=$((GAGAL+1)); GAGAL_RINCI+=("$jenis $url — bukan gambar JPEG/PNG/WebP yang sah")
    rm -f -- "$berkas"; return 0
  fi
  IFS=$'\t' read -r mime lebar tinggi <<<"$cek"

  local id
  if ! id="$(simpan_media "$uid" "$jenis" "$mime" "$lebar" "$tinggi" "$berkas" 2>"$TMP/galat")"; then
    GAGAL=$((GAGAL+1)); GAGAL_RINCI+=("$jenis $url — gagal menyimpan: $(head -n1 "$TMP/galat")")
    rm -f -- "$berkas"; return 0
  fi
  id="$(printf '%s' "$id" | tr -d '[:space:]')"
  if [ -z "$id" ]; then
    GAGAL=$((GAGAL+1)); GAGAL_RINCI+=("$jenis $url — id media tidak terbaca")
    rm -f -- "$berkas"; return 0
  fi

  local baru="/media/$id"
  if "$ganti" "$@" "$url" "$baru"; then
    BERHASIL=$((BERHASIL+1)); ok "$jenis $url → $baru"
  else
    # Baris media dibiarkan; penggantian yang gagal dilaporkan agar bisa diulang.
    GAGAL=$((GAGAL+1)); GAGAL_RINCI+=("$jenis $url — media $id tersimpan tetapi penggantian gagal")
  fi
  rm -f -- "$berkas"
}

ganti_users() { # ganti_users KOLOM USER_ID LAMA BARU
  ganti_pg users "$1" id "$2" "$3" "$4"
}

main() {
  siapkan_docker
  info "Mode: $([ "$DRY" = 1 ] && echo 'dry-run (tidak mengubah apa pun)' || echo 'impor sungguhan')"

  # ── Postgres: avatar saja (background tetap di layanan luar) ─────────────
  info "Memindai public.users.avatar_url"
  while IFS=$'\t' read -r uid jenis kolom url; do
    [ -n "${url:-}" ] || continue
    proses "$jenis" "$uid" "$url" ganti_users "$kolom" "$uid"
  done < <(psql_a -F $'\t' -c "SELECT id, 'avatar', 'avatar_url', avatar_url FROM public.users
                               WHERE avatar_url ~* '$POLA_LAYANAN'")

  # ── Postgres: bukti premium (bila barisnya ada di sini) ─────────────────
  if [ "$(psql_a -c "SELECT to_regclass('public.premium_requests')")" != "" ]; then
    info "Memindai public.premium_requests.proof_url (Postgres)"
    while IFS=$'\t' read -r uid id url; do
      [ -n "${url:-}" ] || continue
      proses "bukti" "$uid" "$url" ganti_pg premium_requests proof_url id "$id"
    done < <(psql_a -F $'\t' -c "SELECT user_id, id::text, proof_url FROM public.premium_requests
                                 WHERE proof_url ~* '$POLA_LAYANAN'")
  fi

  # ── sqld: bukti premium (sumber data transaksi di VPS) ──────────────────
  info "Memindai premium_requests.proof_url (sqld)"
  local daftar
  if daftar="$(sqld_sql "SELECT id, user_id, proof_url FROM premium_requests WHERE proof_url LIKE '%catbox%' OR proof_url LIKE '%imgur%'")"; then
    while IFS=$'\t' read -r id uid url; do
      [ -n "${url:-}" ] || continue
      proses "bukti" "$uid" "$url" ganti_sqld "$id"
    done < <(python3 -c '
import sys, json
try: d = json.load(sys.stdin)
except Exception: sys.exit(0)
r = d.get("results", [{}])[0]
if r.get("type") != "ok": sys.exit(0)
res = r["response"]["result"]
for row in res.get("rows", []):
    print("\t".join("" if c.get("type") == "null" else str(c.get("value")) for c in row))
' <<<"$daftar")
  else
    gagal "sqld tidak bisa dihubungi — bukti premium di sqld dilewati. Jalankan ulang setelah sqld hidup."
  fi

  printf '\nRingkasan: %d berhasil, %d gagal, %d dilewati.\n' "$BERHASIL" "$GAGAL" "$DILEWATI"
  if [ "${#GAGAL_RINCI[@]}" -gt 0 ]; then
    printf '\nYang gagal (data lama TIDAK diubah):\n'
    printf '  • %s\n' "${GAGAL_RINCI[@]}"
  fi
  [ "$DRY" = "1" ] && printf '\nIni dry-run: tidak ada data yang diubah. Jalankan tanpa --dry-run untuk benar-benar memindahkan.\n'
  [ "$GAGAL" -eq 0 ]
}

main "$@"
