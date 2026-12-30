#!/usr/bin/env bash
# Menerapkan skema database Kyora dengan urutan yang benar.
#   ./migrasi.sh              → database utama (postgres)
#   ./migrasi.sh nama_db      → database lain (dipakai pulihkan.sh untuk uji coba)
# Berkas yang sudah diterapkan dicatat dan tidak dijalankan lagi. Setiap berkas = satu transaksi:
# kalau gagal, berkas itu dibatalkan utuh. Database berisi data dicadangkan dulu.
set -euo pipefail
cd "$(dirname "$0")"
DB="${1:-postgres}"
# Docker tanpa sudo bila bisa; bila tidak, pakai sudo (sama seperti start.sh, panel.sh, sql-jalan.sh).
# Tanpa ini, di VPS yang butuh sudo, `docker compose exec` gagal "permission denied" dan migrasi
# tidak pernah berjalan — fitur baru (mis. Clan) lalu menjawab "Terjadi kesalahan di server".
DCK="docker"
if [ -z "${PSQL:-}" ] || [ -z "${PG_DUMP:-}" ]; then
  if ! docker info >/dev/null 2>&1 && command -v sudo >/dev/null 2>&1 && sudo docker info >/dev/null 2>&1; then
    DCK="sudo docker"
  fi
fi
# PSQL bisa ditimpa untuk pengujian tanpa Docker.
PSQL="${PSQL:-$DCK compose exec -T db psql -U postgres}"
q() { $PSQL -d "$DB" -X -q -v ON_ERROR_STOP=1 "$@"; }

# Urutan berdasarkan ketergantungan, BUKAN nama berkas. Migrasi baru wajib ditambahkan di sini.
M=../backend/migrations
BERKAS=(../backend/schema.sql)
for n in 20260926_kyora_v2 20260928_kyora_reply_push_pinned 20260929_kyora_avatar_owner \
  20261007_kyora_public_id 20261203_kyora_profile_background 20261203_kyora_background_media \
  20261203_kyora_background_transform 20261203_kyora_public_id_berurutan \
  20261203_kyora_staff_requests 20261206_kyora_saweria_donations 20261206_kyora_donation_link \
  20261206_kyora_user_xp 20261207_kyora_donation_setting 20261207_kyora_leader_rank \
  20261208_kyora_affinity 20261208_kyora_edit_pesan 20261208_kyora_schema_sync \
  20261006_kyora_skip_durasi 20261209_kyora_friendships 20261210_kyora_comment_likes \
  20261210_kyora_poll_votes 20261211_kyora_premium_trx 20261211_kyora_profile_cooldown \
  20261213_kyora_giveaway_rank 20261213_kyora_premium_tag_style 20261214_kyora_kyrstal \
  20261215_kyora_premium_pembayaran 20261216_kyora_selaras_vps 20261217_kyora_premium_manual \
  20261218_kyora_paket 20261219_kyora_media 20261220_kyora_media_hibrida \
  20261221_kyora_limit_gift 20261222_kyora_clan_fondasi \
  20261223_kyora_clan_tahap2 20261224_kyora_clan_tahap3 \
  20261225_kyora_clan_tahap4 20261226_kyora_clan_tahap5 \
  20261227_kyora_clan_peringkat 20261228_kyora_clan_min_level \
  20261229_kyora_clan_syarat_buat_cooldown 20261230_kyora_clan_kelola 20261231_kyora_clan_grade 20270101_kyora_clan_gacha 20270102_kyora_clan_identitas 20270103_kyora_clan_hall 20270104_kyora_premium_wibuku 20270105_kyora_push_event_log 20270106_kyora_gift_tanpa_limit 20270107_kyora_paket_harga_baru 20270108_kyora_clan_revisi 20270109_kyora_clan_gacha_katalog 20270110_kyora_clan_pengaturan_leader 20270111_kyora_clan_donasi_bebas 20270112_kyora_clan_cooldown_per_clan 20270113_kyora_clan_emblem_warna_baru 20270114_kyora_clan_gacha_imortal 20270115_kyora_clan_gacha_basic_epik 20270116_kyora_clan_gacha_legend_mythic 20270117_kyora_clan_gacha_harga_peluang 20270118_kyora_clan_tanpa_persetujuan 20270119_kyora_clan_badge_per_50_level 20270120_kyora_leaderboard_tanpa_staf 20270121_kyora_clan_peran_sederhana 20270122_kyora_clan_leaderboard_semua_clan 20270123_kyora_clan_lv1000_hapus 20270124_kyora_clan_hapus_simpel_lb_tanpa_staf 20270125_kyora_clan_badge1000_blacklist_daily24 20270126_kyora_clan_ganti_identitas_10000 20270127_kyora_clan_chat_edit 20270128_kyora_clan_peran_lengkap 20270129_kyora_clan_persetujuan_dipulihkan 20270130_kyora_media_mandiri 20270131_kyora_clan_slot_anggota_leader 20270201_kyora_premium_midtrans 20270202_kyora_clan_slot_maks_1000 20270203_kyora_clan_gacha_mythic_langka 20270204_kyora_kyrstal_per_level_250 20270205_kyora_stiker_akun_foto_harian 20270206_kyora_clan_staf_unlock 20270207_kyora_clan_staf_level1 20270208_kyora_tag_handle_bio 20270209_kyora_clan_leader_maks_2 20270210_kyora_gacha_rombak 20270211_kyora_gacha_reset 20270212_kyora_gacha_legend_langka 20270213_kyora_premium_events 20270214_kyora_clan_kuota_role 20270215_kyora_clan_gaya_leader 20270216_kyora_kedaluwarsa_chat 20270217_kyora_backup_drive; do BERKAS+=("$M/$n.sql"); done

# Tanpa pipe ke `grep -q`: dengan `pipefail`, grep yang keluar lebih awal membuat printf kena SIGPIPE
# (status 141) begitu daftarnya lebih besar dari buffer 4 KB, sehingga berkas yang SUDAH terdaftar
# dilaporkan "belum masuk daftar".
for f in "$M"/*.sql; do
  terdaftar=0
  for b in "${BERKAS[@]}"; do
    if [ "$b" = "$f" ]; then terdaftar=1; break; fi
  done
  [ "$terdaftar" = 1 ] || { echo "Migrasi belum masuk daftar urutan: $f"; exit 1; }
done

q -c "CREATE SCHEMA IF NOT EXISTS kyora_infra;
      CREATE TABLE IF NOT EXISTS kyora_infra.migrasi (nama text PRIMARY KEY, waktu timestamptz NOT NULL DEFAULT now());"

sudah=$(q -Atc "SELECT nama FROM kyora_infra.migrasi")
tertunda=()
for f in "${BERKAS[@]}"; do
  grep -qxF "$(basename "$f")" <<<"$sudah" || tertunda+=("$f")
done
[ ${#tertunda[@]} -gt 0 ] || { echo "Skema sudah terbaru."; exit 0; }

# Data lama (mis. hasil pulihkan dump) sudah punya ID publik: jangan dinomori ulang.
if [ -n "$(q -Atc "SELECT to_regprocedure('public.kyora_next_public_id()')")" ]; then
  for n in 20261007_kyora_public_id.sql 20261203_kyora_public_id_berurutan.sql; do
    q -c "INSERT INTO kyora_infra.migrasi(nama) VALUES ('$n') ON CONFLICT DO NOTHING"
  done
  sisa=()
  for f in "${tertunda[@]}"; do case "$f" in *_public_id*) ;; *) sisa+=("$f") ;; esac; done
  tertunda=("${sisa[@]}")
fi

if [ "$DB" = postgres ] && [ -n "$(q -Atc "SELECT to_regclass('public.users')")" ]; then
  dir="${BACKUP_DIR:-$HOME/backup}"; mkdir -p "$dir"
  cad="$dir/sebelum-migrasi-$(date +%Y%m%d-%H%M%S).dump"
  ${PG_DUMP:-$DCK compose exec -T db pg_dump -U postgres} -d "$DB" -Fc > "$cad"
  [ -s "$cad" ] || { echo "Cadangan gagal, migrasi dibatalkan."; exit 1; }
  echo "Cadangan sebelum migrasi: $cad"
fi

for f in "${tertunda[@]}"; do
  n=$(basename "$f")
  echo "  menerapkan $n"
  { cat "$f"; printf "\n;\nINSERT INTO kyora_infra.migrasi(nama) VALUES ('%s') ON CONFLICT DO NOTHING;\n" "$n"; } \
    | q -1 -f - >/dev/null || { echo "GAGAL pada $n — berkas ini dibatalkan utuh."; exit 1; }
done
q -c "NOTIFY pgrst, 'reload schema'"
echo "Skema siap."
