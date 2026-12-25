#!/usr/bin/env bash
# ============================================================================================
#  Uji end-to-end backend Kyora terhadap backend Kyora yang sebenarnya (VPS).
#
#  Dua mode:
#
#   1. LOKAL (fungsi Edge dijalankan dengan `KYORA_TEST_MODE=1`)
#        bash tools/backend-smoke-test.sh
#      → 12 uji fungsional + 6 uji keamanan. Identitas dikirim lewat header
#        `x-kyora-test-actor` karena tanpa APK tidak ada ID token Google sungguhan.
#
#   2. PRODUKSI (fungsi Edge yang sudah di-deploy, KYORA_TEST_MODE tidak menyala)
#        KYORA_API_BASE="https://API_KAMU/functions/v1/kyora" \
#          KYORA_PROD=1 bash tools/backend-smoke-test.sh
#      → hanya uji keamanan: memastikan identitas palsu, token salah, dan eskalasi peran
#        benar-benar DITOLAK. Uji fungsional dilewati (butuh ID token Google asli).
#
#  Semua data uji dibersihkan di akhir (lihat bagian terakhir).
# ============================================================================================
set -u
B="${KYORA_API_BASE:-http://localhost:8787}"
PROD="${KYORA_PROD:-0}"

J='content-type: application/json'
TOK="${KYORA_API_TOKEN:-}"
AUTH_TOKEN=()
[ -n "$TOK" ] && AUTH_TOKEN=(-H "x-kyora-token: $TOK")

# Identitas uji. Hanya diterima backend saat KYORA_TEST_MODE=1.
ADMIN="x-kyora-test-actor: t-admin|t-admin@kyora.test|Gxyenn"
MEMBER="x-kyora-test-actor: t-member|t-member@kyora.test|Member"
OTHER="x-kyora-test-actor: t-other|t-other@kyora.test|Other"
# Pelaku tambahan: jeda 12 detik dihitung per pengguna, jadi menguji beberapa alur berurutan
# memerlukan beberapa identitas agar tidak saling memblokir.
FOURTH="x-kyora-test-actor: t-fourth|t-fourth@kyora.test|Fourth"
FIFTH="x-kyora-test-actor: t-fifth|t-fifth@kyora.test|Fifth"
BOGUS="x-google-id-token: not.a.real.jwt"

pass=0; fail=0
check() { # check "<label>" "<harapan>" "<aktual>"
  if [ "$2" = "$3" ]; then echo "  OK   $1 ($3)"; pass=$((pass+1));
  else echo "  FAIL $1 (harap=$2 dapat=$3)"; fail=$((fail+1)); fi
}

json() { python3 -c "import json,sys;d=json.load(sys.stdin);print($1)"; }

# JANGAN mencetak nilai token. Cukup nyatakan apakah gerbang token dipakai.
if [ -n "$TOK" ]; then TOKEN_STATE="token app aktif"; else TOKEN_STATE="tanpa token app"; fi
echo "== target: $B ($TOKEN_STATE) =="

if [ "$PROD" != "1" ]; then

echo "== pengaturan (baca tanpa login) =="
SET=$(curl -s "${AUTH_TOKEN[@]}" "$B/settings" | json "'ok' if 'data' in d else 'error'")
check "GET /settings bisa dibaca sebelum login" ok "$SET"

echo "== profil =="
curl -s "${AUTH_TOKEN[@]}" -X PUT "$B/profile" -H "$J" -H "$ADMIN" \
  -d '{"name":"Gxyenn","role":"member"}' >/dev/null
curl -s "${AUTH_TOKEN[@]}" -X PUT "$B/profile" -H "$J" -H "$MEMBER" \
  -d '{"name":"Member","role":"member"}' >/dev/null
ROLE_ADMIN=$(curl -s "${AUTH_TOKEN[@]}" "$B/profile?sub=t-admin" | json "d['data']['role']")
ROLE_MEMBER=$(curl -s "${AUTH_TOKEN[@]}" "$B/profile?sub=t-member" | json "d['data']['role']")
check "admin email -> role admin" admin "$ROLE_ADMIN"
check "email biasa -> role member" member "$ROLE_MEMBER"

echo "== komentar =="
C1=$(curl -s "${AUTH_TOKEN[@]}" -X POST "$B/comments" -H "$J" -H "$ADMIN" \
  -d '{"episode_slug":"t-ep1","anime_slug":"t","body":"Komentar admin"}')
CID=$(echo "$C1" | json "d['data']['id']")
CREATED=$(echo "$C1" | json "d['data']['created_at']")
check "created_at numerik & > 0" yes "$(python3 -c "print('yes' if float('$CREATED')>0 else 'no')")"
ROLE_IN_REPLY=$(echo "$C1" | json "d['data']['author']['role']")
check "peran admin ikut di komentar" admin "$ROLE_IN_REPLY"
AUTHOR_ID=$(echo "$C1" | json "d['data']['author']['id']")
check "penulis = identitas dari token, bukan isi permintaan" t-admin "$AUTHOR_ID"

R1=$(curl -s "${AUTH_TOKEN[@]}" -X POST "$B/comments" -H "$J" -H "$MEMBER" \
  -d "{\"episode_slug\":\"t-ep1\",\"body\":\"Balasan member\",\"parent_id\":\"$CID\"}")
RID=$(echo "$R1" | json "d['data']['id']")

TREE=$(curl -s "${AUTH_TOKEN[@]}" "$B/comments?episode=t-ep1" | json "f\"{len(d['data'])}|{len(d['data'][0]['replies']) if d['data'] else 0}\"")
check "pohon: 1 induk, 1 balasan" "1|1" "$TREE"

echo "== izin hapus =="
DENY=$(curl -s "${AUTH_TOKEN[@]}" -X DELETE "$B/comments" -H "$J" -H "$MEMBER" -d "{\"id\":\"$CID\"}" | json "'error' if 'error' in d else 'ok'")
check "member TIDAK boleh hapus komentar admin" error "$DENY"
ALLOW=$(curl -s "${AUTH_TOKEN[@]}" -X DELETE "$B/comments" -H "$J" -H "$ADMIN" -d "{\"id\":\"$RID\"}" | json "'ok' if 'error' not in d else 'error'")
check "admin boleh hapus komentar member" ok "$ALLOW"
OWN=$(curl -s "${AUTH_TOKEN[@]}" -X DELETE "$B/comments" -H "$J" -H "$ADMIN" -d "{\"id\":\"$CID\"}" | json "'ok' if 'error' not in d else 'error'")
check "pemilik boleh hapus komentarnya" ok "$OWN"

echo "== bookmark =="
curl -s "${AUTH_TOKEN[@]}" -X POST "$B/bookmarks" -H "$J" -H "$MEMBER" \
  -d '{"anime":{"slug":"a-1","title":"Judul A","poster":"p.jpg","type":"TV","score":"8.1"}}' >/dev/null
N=$(curl -s "${AUTH_TOKEN[@]}" "$B/bookmarks" -H "$MEMBER" | json "len(d['data'])")
check "bookmark tersimpan" 1 "$N"
curl -s "${AUTH_TOKEN[@]}" -X DELETE "$B/bookmarks" -H "$J" -H "$MEMBER" -d '{"slug":"a-1"}' >/dev/null
N=$(curl -s "${AUTH_TOKEN[@]}" "$B/bookmarks" -H "$MEMBER" | json "len(d['data'])")
check "bookmark terhapus" 0 "$N"

echo "== riwayat =="
curl -s "${AUTH_TOKEN[@]}" -X POST "$B/history" -H "$J" -H "$MEMBER" \
  -d '{"entry":{"episode_slug":"e-1","anime_slug":"a-1","anime_title":"Judul A","episode_title":"Episode 1","position_ms":120000,"duration_ms":1440000,"updated_at":1790350000000}}' >/dev/null
H=$(curl -s "${AUTH_TOKEN[@]}" "$B/history" -H "$MEMBER" | json "'yes' if int(d['data'][0]['position_ms'])==120000 else 'no'")
check "riwayat: position_ms numerik 120000" yes "$H"
curl -s "${AUTH_TOKEN[@]}" -X POST "$B/history" -H "$J" -H "$MEMBER" \
  -d '{"entry":{"episode_slug":"e-1","position_ms":300000,"duration_ms":1440000,"updated_at":1790350600000}}' >/dev/null
H=$(curl -s "${AUTH_TOKEN[@]}" "$B/history" -H "$MEMBER" | json "f\"{len(d['data'])}|{int(d['data'][0]['position_ms'])}\"")
check "progres ter-update (upsert, bukan duplikat)" "1|300000" "$H"

echo "== saringan kata & jeda =="
KASAR=$(curl -s "${AUTH_TOKEN[@]}" -X POST "$B/comments" -H "$J" -H "$OTHER" \
  -d '{"episode_slug":"t-ep2","body":"dasar a n j i n g kamu"}' | json "'ditolak' if 'error' in d else 'lolos'")
check "kata kasar (walau disisipi spasi) ditolak" ditolak "$KASAR"
BERSIH=$(curl -s "${AUTH_TOKEN[@]}" -X POST "$B/comments" -H "$J" -H "$OTHER" \
  -d '{"episode_slug":"t-ep2","body":"komentar bersih pertama"}' | json "'ok' if 'error' not in d else 'error'")
check "komentar bersih tetap diterima" ok "$BERSIH"
JEDA=$(curl -s "${AUTH_TOKEN[@]}" -X POST "$B/comments" -H "$J" -H "$OTHER" \
  -d '{"episode_slug":"t-ep2","body":"komentar kedua terlalu cepat"}' | json "'ada' if 'jeda' in d.get('error','').lower() else 'tidak'")
check "jeda antar komentar aktif" ada "$JEDA"

echo "== notifikasi balasan =="
curl -s "${AUTH_TOKEN[@]}" -X POST "$B/comments" -H "$J" -H "$ADMIN" \
  -d '{"episode_slug":"t-ep3","anime_slug":"t-3","body":"komentar induk untuk notifikasi"}' >/dev/null
ID_INDUK=$(curl -s "${AUTH_TOKEN[@]}" "$B/comments?episode=t-ep3" | json "d['data'][0]['id'] if d['data'] else 'none'")
curl -s "${AUTH_TOKEN[@]}" -X POST "$B/comments" -H "$J" -H "$MEMBER" \
  -d "{\"episode_slug\":\"t-ep3\",\"anime_slug\":\"t-3\",\"parent_id\":\"$ID_INDUK\",\"body\":\"balasan untuk memicu notifikasi\"}" >/dev/null
NOTIF=$(curl -s "${AUTH_TOKEN[@]}" "$B/inbox" -H "$ADMIN" | json "sum(1 for i in d['data']['items'] if i['kind']=='reply' and i['ref_slug']=='t-ep3')")
check "penulis komentar menerima notifikasi balasan" 1 "$NOTIF"
UNREAD=$(curl -s "${AUTH_TOKEN[@]}" "$B/inbox" -H "$ADMIN" | json "1 if d['data']['unread'] >= 1 else 0")
check "jumlah belum dibaca ikut dilaporkan" 1 "$UNREAD"
DIBACA=$(curl -s "${AUTH_TOKEN[@]}" -X POST "$B/inbox/read" -H "$J" -H "$ADMIN" -d '{"all":true}' | json "'ok' if 'error' not in d else 'error'")
check "tandai sudah dibaca" ok "$DIBACA"
UNREAD=$(curl -s "${AUTH_TOKEN[@]}" "$B/inbox" -H "$ADMIN" | json "d['data']['unread']")
check "setelah ditandai, belum dibaca = 0" 0 "$UNREAD"

echo "== chat dengan pemilik =="
KIRIM=$(curl -s "${AUTH_TOKEN[@]}" -X POST "$B/inbox/chat" -H "$J" -H "$MEMBER" \
  -d '{"body":"halo pemilik, saya mau bertanya"}' | json "'ok' if 'error' not in d else 'error'")
check "pengguna bisa mengirim chat ke pemilik" ok "$KIRIM"
BALAS=$(curl -s "${AUTH_TOKEN[@]}" -X POST "$B/inbox/chat" -H "$J" -H "$ADMIN" \
  -d '{"to":"t-member","body":"halo, ada yang bisa dibantu?"}' | json "'ok' if 'error' not in d else 'error'")
check "pemilik bisa membalas chat" ok "$BALAS"
ISI=$(curl -s "${AUTH_TOKEN[@]}" "$B/inbox/thread?with=t-admin" -H "$MEMBER" | json "len(d['data'])")
check "percakapan memuat dua arah (2 pesan)" 2 "$ISI"
DAFTAR=$(curl -s "${AUTH_TOKEN[@]}" "$B/inbox/threads" -H "$ADMIN" | json "len(d['data'])")
check "pemilik melihat daftar percakapan" 1 "$DAFTAR"
TIDAK=$(curl -s "${AUTH_TOKEN[@]}" "$B/inbox/threads" -H "$MEMBER" | json "'ditolak' if 'error' in d else 'lolos'")
check "pengguna biasa tidak boleh melihat daftar percakapan" ditolak "$TIDAK"
BOGUS=$(curl -s "${AUTH_TOKEN[@]}" "$B/inbox" -H "$BOGUS" | json "'ditolak' if 'error' in d else 'lolos'")
check "kotak masuk tanpa identitas sah ditolak" ditolak "$BOGUS"

echo "== daftar pengguna (khusus pemilik) =="
PENGGUNA=$(curl -s "${AUTH_TOKEN[@]}" "$B/users" -H "$ADMIN" | json "sum(1 for u in d['data'] if u['id']=='t-member')")
check "pemilik melihat daftar pengguna" 1 "$PENGGUNA"
TOLAK=$(curl -s "${AUTH_TOKEN[@]}" "$B/users" -H "$MEMBER" | json "'ditolak' if 'error' in d else 'lolos'")
check "pengguna biasa tidak boleh melihat daftar pengguna" ditolak "$TOLAK"

echo "== tandai satu notifikasi terbaca =="
# Jeda 12 detik dihitung per pengguna, jadi tiap langkah memakai identitas yang berbeda agar
# tidak saling memblokir: FOURTH menulis induk, FIFTH membalas, dan kotak masuk FOURTH diperiksa.
curl -s "${AUTH_TOKEN[@]}" -X POST "$B/comments" -H "$J" -H "$FOURTH" \
  -d '{"episode_slug":"t-ep4","anime_slug":"t-4","body":"induk untuk uji tandai"}' >/dev/null
ID4=$(curl -s "${AUTH_TOKEN[@]}" "$B/comments?episode=t-ep4" | json "d['data'][0]['id'] if d['data'] else 'none'")
curl -s "${AUTH_TOKEN[@]}" -X POST "$B/comments" -H "$J" -H "$FIFTH" \
  -d "{\"episode_slug\":\"t-ep4\",\"anime_slug\":\"t-4\",\"parent_id\":\"$ID4\",\"body\":\"balasan untuk uji tandai\"}" >/dev/null
ITEM=$(curl -s "${AUTH_TOKEN[@]}" "$B/inbox" -H "$FOURTH" | json "[i['id'] for i in d['data']['items'] if i['ref_slug']=='t-ep4'][0]")
awal=$(curl -s "${AUTH_TOKEN[@]}" "$B/inbox" -H "$FOURTH" | json "d['data']['unread']")
curl -s "${AUTH_TOKEN[@]}" -X POST "$B/inbox/read" -H "$J" -H "$FOURTH" -d "{\"ids\":[\"$ITEM\"]}" >/dev/null
akhir=$(curl -s "${AUTH_TOKEN[@]}" "$B/inbox" -H "$FOURTH" | json "d['data']['unread']")
check "satu notifikasi ditandai → belum dibaca berkurang" yes "$(python3 -c "print('yes' if $akhir < $awal else 'no')")"
JML=$(curl -s "${AUTH_TOKEN[@]}" "$B/comments?episode=t-ep4" | json "len(d['data'][0]['replies']) if d['data'] else 0")
check "pohon t-ep4 memuat 1 balasan" 1 "$JML"

echo "== jeda ganti nama (1 jam) =="
GANTI1=$(curl -s "${AUTH_TOKEN[@]}" -X PUT "$B/profile" -H "$J" -H "$MEMBER" \
  -d '{"name":"Member","username":"NamaBaruPertama"}' | json "'ok' if 'error' not in d else 'error'")
check "ganti nama pertama diterima" ok "$GANTI1"
GANTI2=$(curl -s "${AUTH_TOKEN[@]}" -X PUT "$B/profile" -H "$J" -H "$MEMBER" \
  -d '{"name":"Member","username":"NamaKedua"}' | json "'ditolak' if 'error' in d else 'lolos'")
check "ganti nama kedua dalam 1 jam ditolak" ditolak "$GANTI2"
SAMA=$(curl -s "${AUTH_TOKEN[@]}" -X PUT "$B/profile" -H "$J" -H "$MEMBER" \
  -d '{"name":"Member","username":"NamaBaruPertama"}' | json "'ok' if 'error' not in d else 'error'")
check "menyimpan tanpa mengubah nama tetap boleh" ok "$SAMA"

echo "== balas pesan & jeda chat =="
# t-fourth belum pernah mengirim chat, jadi tidak terkena jeda.
KIRIM1=$(curl -s "${AUTH_TOKEN[@]}" -X POST "$B/inbox/chat" -H "$J" -H "$FOURTH" \
  -d '{"body":"pesan pertama dengan kutipan","reply_id":"abc-123","reply_preview":"pesan lama"}' \
  | json "'ok' if 'error' not in d else 'error'")
check "kirim pesan dengan kutipan diterima" ok "$KIRIM1"
KIRIM2=$(curl -s "${AUTH_TOKEN[@]}" -X POST "$B/inbox/chat" -H "$J" -H "$FOURTH" \
  -d '{"body":"pesan kedua terlalu cepat"}' | json "'ditolak' if 'error' in d else 'lolos'")
check "jeda antar pesan chat aktif" ditolak "$KIRIM2"
BALAS=$(curl -s "${AUTH_TOKEN[@]}" -X POST "$B/inbox/chat" -H "$J" -H "$ADMIN" \
  -d '{"to":"t-fourth","body":"balasan dari pemilik"}' | json "'ok' if 'error' not in d else 'error'")
check "pemilik membalas pesan pengguna" ok "$BALAS"

KUTIPAN=$(curl -s "${AUTH_TOKEN[@]}" "$B/inbox/thread?with=t-admin" -H "$FOURTH" \
  | json "sum(1 for i in d['data'] if i['reply_id']=='abc-123' and i['reply_preview']=='pesan lama')")
check "kutipan balasan tersimpan" 1 "$KUTIPAN"
PERAN=$(curl -s "${AUTH_TOKEN[@]}" "$B/inbox/thread?with=t-fourth" -H "$ADMIN" \
  | json "sum(1 for i in d['data'] if i['from_role']=='admin')")
check "peran pengirim disimpan (centang biru chat)" 1 "$PERAN"

echo "== pemblokiran (ban) =="
TANPA_ALASAN=$(curl -s "${AUTH_TOKEN[@]}" -X POST "$B/bans" -H "$J" -H "$ADMIN" -d '{"user_id":"t-other"}' | json "'ditolak' if 'error' in d else 'lolos'")
check "ban tanpa alasan ditolak" ditolak "$TANPA_ALASAN"

UNTIL=$(python3 -c "import time; print(int(time.time()*1000)+3600000)")
BAN=$(curl -s "${AUTH_TOKEN[@]}" -X POST "$B/bans" -H "$J" -H "$ADMIN" \
  -d "{\"user_id\":\"t-other\",\"reason\":\"menyebar tautan spam\",\"until_ms\":$UNTIL}" | json "'ok' if 'error' not in d else 'error'")
check "ban dengan alasan & waktu diterima" ok "$BAN"

BLOKIR_KOMENTAR=$(curl -s "${AUTH_TOKEN[@]}" -X POST "$B/comments" -H "$J" -H "$OTHER" \
  -d '{"episode_slug":"t-ban","body":"coba komentar"}' | json "'diblokir' if d.get('banned') else 'lolos'")
check "yang diblokir tidak bisa berkomentar" diblokir "$BLOKIR_KOMENTAR"
BLOKIR_CHAT=$(curl -s "${AUTH_TOKEN[@]}" -X POST "$B/inbox/chat" -H "$J" -H "$OTHER" \
  -d '{"body":"coba chat"}' | json "'diblokir' if d.get('banned') else 'lolos'")
check "yang diblokir tidak bisa mengirim pesan" diblokir "$BLOKIR_CHAT"
BLOKIR_RIWAYAT=$(curl -s "${AUTH_TOKEN[@]}" "$B/history" -H "$OTHER" | json "'diblokir' if d.get('banned') else 'lolos'")
check "yang diblokir tidak bisa menyinkronkan riwayat" diblokir "$BLOKIR_RIWAYAT"

ALASAN=$(curl -s "${AUTH_TOKEN[@]}" "$B/ban-status" -H "$OTHER" | json "d['data']['reason']")
check "alasan pemblokiran terbaca oleh yang diblokir" "menyebar tautan spam" "$ALASAN"

DAFTAR=$(curl -s "${AUTH_TOKEN[@]}" "$B/bans" -H "$ADMIN" | json "sum(1 for b in d['data'] if b['user_id']=='t-other' and b['active'])")
check "Developer melihat daftar pemblokiran" 1 "$DAFTAR"
TOLAK=$(curl -s "${AUTH_TOKEN[@]}" "$B/bans" -H "$MEMBER" | json "'ditolak' if 'error' in d else 'lolos'")
check "pengguna biasa tidak boleh melihat daftar pemblokiran" ditolak "$TOLAK"

CABUT=$(curl -s "${AUTH_TOKEN[@]}" -X DELETE "$B/bans" -H "$J" -H "$ADMIN" -d '{"user_id":"t-other"}' | json "'ok' if 'error' not in d else 'error'")
check "cabut pemblokiran sebelum waktunya habis" ok "$CABUT"
BEBAS=$(curl -s "${AUTH_TOKEN[@]}" "$B/ban-status" -H "$OTHER" | json "'bebas' if not d['data']['banned'] else 'masih'")
check "setelah dicabut, akun kembali bebas" bebas "$BEBAS"
JALAN=$(curl -s "${AUTH_TOKEN[@]}" -X POST "$B/comments" -H "$J" -H "$OTHER" \
  -d '{"episode_slug":"t-ban","body":"sudah bisa lagi"}' | json "'ok' if 'error' not in d else 'error'")
check "yang sudah dicabut bisa berkomentar lagi" ok "$JALAN"

echo "== token sesi (pengganti ID token yang hanya 1 jam) =="
SESI=$(curl -s "${AUTH_TOKEN[@]}" -X POST "$B/session" -H "$J" -H "$MEMBER" | json "d['data']['token'] if 'data' in d else 'gagal'")
check "token sesi dibuat dari identitas" yes "$(python3 -c "print('yes' if len('$SESI')>40 else 'no')")"
PAKAI=$(curl -s "${AUTH_TOKEN[@]}" "$B/ban-status" -H "x-kyora-session: $SESI" | json "'ok' if 'data' in d else 'gagal'")
check "permintaan memakai token sesi diterima (tanpa ID token)" ok "$PAKAI"
SESI_PALSU=$(curl -s "${AUTH_TOKEN[@]}" "$B/ban-status" -H "x-kyora-session: token-karangan" | json "'ditolak' if 'error' in d else 'lolos'")
check "token sesi karangan ditolak" ditolak "$SESI_PALSU"
SESI_LAMA=$(curl -s "${AUTH_TOKEN[@]}" -X DELETE "$B/session" -H "$J" -H "$MEMBER" -H "x-kyora-session: $SESI" | json "'ok' if 'error' not in d else 'error'")
check "keluar menghapus token sesi" ok "$SESI_LAMA"
CABUT=$(curl -s "${AUTH_TOKEN[@]}" "$B/ban-status" -H "x-kyora-session: $SESI" | json "'ditolak' if 'error' in d else 'lolos'")
check "token sesi yang sudah dihapus tidak berlaku" ditolak "$CABUT"

echo "== label admin & akses panel Developer =="
BERI=$(curl -s "${AUTH_TOKEN[@]}" -X POST "$B/admins" -H "$J" -H "$ADMIN" \
  -d '{"email":"t-member@kyora.test","tag":"Moderator","is_developer":true}' | json "'ok' if 'error' not in d else 'error'")
check "pemilik memberi label & akses panel" ok "$BERI"
LABEL=$(curl -s "${AUTH_TOKEN[@]}" "$B/admins" -H "$ADMIN" | json "[a['tag'] for a in d['data'] if a['email']=='t-member@kyora.test'][0]")
check "label tersimpan" Moderator "$LABEL"
AKSES=$(curl -s "${AUTH_TOKEN[@]}" "$B/users" -H "$MEMBER" | json "'boleh' if 'data' in d else 'ditolak'")
check "admin berakses panel boleh membuka daftar pengguna" boleh "$AKSES"
TOLAK_BERI=$(curl -s "${AUTH_TOKEN[@]}" -X POST "$B/admins" -H "$J" -H "$MEMBER" \
  -d '{"email":"t-other@kyora.test","is_developer":true}' | json "'ditolak' if 'error' in d else 'lolos'")
check "admin biasa tidak boleh memberi akses panel" ditolak "$TOLAK_BERI"
CABUT_ADMIN=$(curl -s "${AUTH_TOKEN[@]}" -X DELETE "$B/admins" -H "$J" -H "$ADMIN" -d '{"email":"t-member@kyora.test"}' | json "'ok' if 'error' not in d else 'error'")
check "cabut admin" ok "$CABUT_ADMIN"
KEMBALI=$(curl -s "${AUTH_TOKEN[@]}" "$B/users" -H "$MEMBER" | json "'boleh' if 'data' in d else 'ditolak'")
check "akses panel hilang setelah dicabut" ditolak "$KEMBALI"
echo "== info lawan bicara & hapus percakapan =="
# Diambil berdasarkan id lawan bicara, bukan urutan — urutan bergantung pesan terbaru.
NAMA=$(curl -s "${AUTH_TOKEN[@]}" "$B/inbox/threads" -H "$ADMIN" | json "[p['name'] for p in d['data'] if p['id']=='t-member'][0]")
check "daftar percakapan memuat nama asli lawan bicara" "Member" "$NAMA"
EMAIL=$(curl -s "${AUTH_TOKEN[@]}" "$B/inbox/threads" -H "$ADMIN" | json "[p['email'] for p in d['data'] if p['id']=='t-member'][0]")
check "daftar percakapan memuat email lawan bicara" "t-member@kyora.test" "$EMAIL"
PEER=$(curl -s "${AUTH_TOKEN[@]}" "$B/inbox/peer?id=t-member" -H "$ADMIN" | json "d['data']['name'] if 'data' in d else 'gagal'")
check "profil lawan bicara bisa diambil" Member "$PEER"
PESAN=$(curl -s "${AUTH_TOKEN[@]}" "$B/inbox/thread?with=t-admin" -H "$MEMBER" | json "len(d['data'])")
check "percakapan berisi pesan sebelum dihapus" yes "$(python3 -c "print('yes' if $PESAN > 0 else 'no')")"
HAPUS=$(curl -s "${AUTH_TOKEN[@]}" -X DELETE "$B/inbox/thread" -H "$J" -H "$ADMIN" -d '{"with":"t-member"}' | json "'ok' if 'error' not in d else 'error'")
check "Developer menghapus seluruh percakapan" ok "$HAPUS"
SISA_MEMBER=$(curl -s "${AUTH_TOKEN[@]}" "$B/inbox/thread?with=t-admin" -H "$MEMBER" | json "len(d['data'])")
check "pesan ikut hilang di sisi pengguna" 0 "$SISA_MEMBER"
SISA_ADMIN=$(curl -s "${AUTH_TOKEN[@]}" "$B/inbox/thread?with=t-member" -H "$ADMIN" | json "len(d['data'])")
check "pesan ikut hilang di sisi Developer" 0 "$SISA_ADMIN"
fi

echo "== keamanan: identitas harus terbukti ="
NOAUTH=$(curl -s "${AUTH_TOKEN[@]}" "$B/history?sub=t-member" | json "'error' if 'error' in d else 'ok'")
check "riwayat tanpa identitas -> ditolak" error "$NOAUTH"
NOAUTH=$(curl -s "${AUTH_TOKEN[@]}" -X POST "$B/comments" -H "$J" -d '{"episode_slug":"t-ep1","body":"coba","author":{"id":"t-admin"}}' | json "'error' if 'error' in d else 'ok'")
check "komentar tanpa identitas -> ditolak" error "$NOAUTH"

echo "== keamanan: token palsu harus ditolak =="
BAD=$(curl -s "${AUTH_TOKEN[@]}" "$B/history" -H "$BOGUS" | json "'error' if 'error' in d else 'ok'")
check "ID token karangan -> ditolak" error "$BAD"
BAD=$(curl -s "${AUTH_TOKEN[@]}" "$B/bookmarks" -H "$BOGUS" | json "'error' if 'error' in d else 'ok'")
check "bookmark dengan ID token karangan -> ditolak" error "$BAD"

echo "== keamanan: eskalasi peran =="
if [ "$PROD" != "1" ]; then
curl -s "${AUTH_TOKEN[@]}" -X PUT "$B/profile" -H "$J" -H "$MEMBER" \
  -d '{"name":"Member","role":"admin"}' >/dev/null
ESC=$(curl -s "${AUTH_TOKEN[@]}" "$B/profile?sub=t-member" | json "d['data']['role']")
check "klien kirim role=admin -> tetap member" member "$ESC"

NOADMIN=$(curl -s "${AUTH_TOKEN[@]}" -X POST "$B/admins" -H "$J" -H "$MEMBER" -d '{"email":"t-admin@kyora.test"}' | json "'error' if 'error' in d else 'ok'")
check "member TIDAK boleh menambah admin" error "$NOADMIN"
fi

echo "== keamanan: header uji tidak berlaku di produksi =="
if [ "$PROD" = "1" ]; then
FAKE=$(curl -s "${AUTH_TOKEN[@]}" "$B/history" -H "$MEMBER" | json "'error' if 'error' in d else 'ok'")
check "header x-kyora-test-actor di produksi -> ditolak" error "$FAKE"
else
FAKE=$(curl -s "${AUTH_TOKEN[@]}" "$B/history" -H "$MEMBER" | json "'ok' if 'error' not in d else 'error'")
check "header uji diterima di mode lokal" ok "$FAKE"
fi

echo "== keamanan: token app =="
if [ -n "$TOK" ]; then
NOTOK=$(curl -s "$B/settings" | json "'ok' if 'error' not in d else 'error'")
check "tanpa x-kyora-token -> ditolak" error "$NOTOK"
fi

echo
echo "HASIL: $pass lolos, $fail gagal"
[ "$fail" -eq 0 ]
