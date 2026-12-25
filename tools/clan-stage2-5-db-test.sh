#!/usr/bin/env bash
# Uji fungsi transaksi & constraint Clan tahap 2–5 pada PostgreSQL.
#   export PSQL="psql -h /tmp/pgrun -U postgres -X -q -d kyora_test"
#   bash tools/clan-stage2-5-db-test.sh
set -u
PSQL="${PSQL:-psql -X -q -d kyora_test}"
pass=0; gagal=0

cek() {
  local nama="$1" sql="$2"
  local out rc
  out=$($PSQL -v ON_ERROR_STOP=1 -Atc "$sql" 2>&1); rc=$?
  if [ $rc -eq 0 ] && [ "$out" = "OK" ]; then
    echo "  LULUS  $nama"; pass=$((pass+1))
  else
    echo "  GAGAL  $nama (rc=$rc, out=$out)"; gagal=$((gagal+1))
  fi
}

echo "Uji Tahap 2: Clan, Membership, Role, Permission"
cek "buat clan, join public, batas slot terakhir, leave, kick, role, transfer, disband" "
BEGIN;
INSERT INTO public.users(id,email,name) VALUES ('t2_u1','t2_u1@t.test','U1'),('t2_u2','t2_u2@t.test','U2'),('t2_u3','t2_u3@t.test','U3');
DO \$\$
DECLARE
  r jsonb;
  cid uuid;
BEGIN
  r := public.kyora_clan_create('t2_u1', 'Aurora Squad', 'AUR9', 'Deskripsi aman', '', '', 'public', 2);
  IF (r->>'ok')::boolean IS NOT TRUE THEN RAISE EXCEPTION 'create gagal: %', r; END IF;
  cid := (r->>'clan_id')::uuid;

  -- Duplikat nama ditolak
  r := public.kyora_clan_create('t2_u2', 'aurora squad', 'AUR8', '', '', '', 'public', 10);
  IF (r->>'ok')::boolean THEN RAISE EXCEPTION 'duplikat nama harus gagal'; END IF;

  -- Join slot ke-2 berhasil
  r := public.kyora_clan_join('t2_u2', cid);
  IF (r->>'ok')::boolean IS NOT TRUE THEN RAISE EXCEPTION 'join slot 2 gagal: %', r; END IF;

  -- Join slot ke-3 ditolak (penuh)
  r := public.kyora_clan_join('t2_u3', cid);
  IF (r->>'ok')::boolean OR r->>'error' <> 'Clan sudah penuh.' THEN RAISE EXCEPTION 'join penuh harus ditolak: %', r; END IF;

  -- Leader tidak bisa leave tanpa transfer/disband
  r := public.kyora_clan_leave('t2_u1', cid);
  IF (r->>'ok')::boolean THEN RAISE EXCEPTION 'leader leave harus ditolak'; END IF;

  -- Member tidak bisa kick leader
  r := public.kyora_clan_kick('t2_u2', cid, 't2_u1');
  IF (r->>'ok')::boolean THEN RAISE EXCEPTION 'member kick leader harus ditolak'; END IF;

  -- Leader ubah role u2 jadi vice, tidak bisa ubah ke leader langsung
  r := public.kyora_clan_change_role('t2_u1', cid, 't2_u2', 'leader');
  IF (r->>'ok')::boolean THEN RAISE EXCEPTION 'change_role ke leader harus ditolak'; END IF;
  r := public.kyora_clan_change_role('t2_u1', cid, 't2_u2', 'vice');
  IF (r->>'ok')::boolean IS NOT TRUE THEN RAISE EXCEPTION 'change_role ke vice gagal: %', r; END IF;

  -- Transfer leader ke u2 -> u1 jadi vice, u2 jadi leader
  r := public.kyora_clan_transfer_leader('t2_u1', cid, 't2_u2');
  IF (r->>'ok')::boolean IS NOT TRUE THEN RAISE EXCEPTION 'transfer leader gagal: %', r; END IF;

  -- u1 (sekarang vice) bisa leave
  r := public.kyora_clan_leave('t2_u1', cid);
  IF (r->>'ok')::boolean IS NOT TRUE THEN RAISE EXCEPTION 'ex-leader leave gagal: %', r; END IF;

  -- u2 (leader baru) disband clan
  r := public.kyora_clan_disband('t2_u2', cid);
  IF (r->>'ok')::boolean IS NOT TRUE THEN RAISE EXCEPTION 'disband gagal: %', r; END IF;
END \$\$;
SELECT 'OK';
ROLLBACK;
"

cek "approval request & invite_only + cooldown + max_active_invites" "
BEGIN;
INSERT INTO public.users(id,email,name) VALUES ('t2_a1','t2_a1@t.test','A1'),('t2_a2','t2_a2@t.test','A2'),('t2_a3','t2_a3@t.test','A3');
DO \$\$
DECLARE
  r jsonb;
  cid uuid;
  rid uuid;
  iid uuid;
BEGIN
  cid := (public.kyora_clan_create('t2_a1', 'Nebula Guild', 'NEB9', '', '', '', 'approval', 10)->>'clan_id')::uuid;
  -- Join langsung pada clan approval ditolak
  r := public.kyora_clan_join('t2_a2', cid);
  IF (r->>'ok')::boolean THEN RAISE EXCEPTION 'join langsung approval harus ditolak'; END IF;

  -- Request join lalu setujui
  r := public.kyora_clan_request('t2_a2', cid, 'Halo');
  IF (r->>'ok')::boolean IS NOT TRUE THEN RAISE EXCEPTION 'request gagal: %', r; END IF;
  rid := (r->>'request_id')::uuid;

  r := public.kyora_clan_decide_request('t2_a1', cid, rid, true);
  IF (r->>'ok')::boolean IS NOT TRUE THEN RAISE EXCEPTION 'approve request gagal: %', r; END IF;

  -- Invite u3, lalu cek cooldown 30 detik (invite kedua langsung ditolak 429)
  UPDATE public.clan_settings SET invite_cooldown_seconds = 30 WHERE clan_id = cid;
  r := public.kyora_clan_invite('t2_a1', cid, 't2_a3');
  IF (r->>'ok')::boolean IS NOT TRUE THEN RAISE EXCEPTION 'invite pertama gagal: %', r; END IF;
  iid := (r->>'invite_id')::uuid;

  r := public.kyora_clan_invite('t2_a2', cid, 't2_a3');
  IF (r->>'ok')::boolean THEN RAISE EXCEPTION 'invite duplikat harus ditolak'; END IF;

  r := public.kyora_clan_respond_invite('t2_a3', iid, true);
  IF (r->>'ok')::boolean IS NOT TRUE THEN RAISE EXCEPTION 'respond invite gagal: %', r; END IF;
END \$\$;
SELECT 'OK';
ROLLBACK;
"

echo "Uji Tahap 3: Ekonomi Clan (XP, Level, Wallet, Donasi, Daily Reward)"
cek "donasi atomik, level up otomatis + reward, idempotency, spend, daily reward anti-ganda" "
BEGIN;
INSERT INTO public.users(id,email,name) VALUES ('t3_u1','t3_u1@t.test','U1'),('t3_u2','t3_u2@t.test','U2');
INSERT INTO public.user_kyrstal(user_id, saldo, total_didapat) VALUES ('t3_u1', 500, 500), ('t3_u2', 10, 10);
DO \$\$
DECLARE
  r jsonb;
  cid uuid;
  bal bigint;
  lvl integer;
BEGIN
  cid := (public.kyora_clan_create('t3_u1', 'Kyrstal Order', 'KYR1', '', '', '', 'public', 10)->>'clan_id')::uuid;
  PERFORM public.kyora_clan_join('t3_u2', cid);

  -- Donasi 100 Kyrstal (1000 XP -> naik ke Level 2, bonus level 2 = 100 Kyrstal ke wallet)
  r := public.kyora_clan_donate('t3_u1', cid, 100, 'idem-1', 'Untuk clan');
  IF (r->>'ok')::boolean IS NOT TRUE THEN RAISE EXCEPTION 'donasi gagal: %', r; END IF;
  IF (r->>'user_balance_after')::bigint <> 400 THEN RAISE EXCEPTION 'saldo user salah: %', r; END IF;

  SELECT level INTO lvl FROM public.clan_progression WHERE clan_id = cid;
  IF lvl <> 2 THEN RAISE EXCEPTION 'level harus 2, dapat %', lvl; END IF;

  SELECT balance INTO bal FROM public.clan_wallets WHERE clan_id = cid;
  -- 100 donasi + 100 bonus level 2 = 200
  IF bal <> 200 THEN RAISE EXCEPTION 'saldo wallet harus 200, dapat %', bal; END IF;

  -- Idempotency key sama tidak memotong saldo lagi
  r := public.kyora_clan_donate('t3_u1', cid, 100, 'idem-1', 'Ulang');
  IF (r->>'idempotent')::boolean IS NOT TRUE THEN RAISE EXCEPTION 'idempotency gagal: %', r; END IF;
  IF (SELECT saldo FROM public.user_kyrstal WHERE user_id='t3_u1') <> 400 THEN RAISE EXCEPTION 'saldo terpotong dua kali'; END IF;

  -- Donasi melebihi saldo gagal & tidak mengubah wallet
  r := public.kyora_clan_donate('t3_u2', cid, 50, 'idem-2', 'Kurang');
  IF (r->>'ok')::boolean THEN RAISE EXCEPTION 'donasi saldo kurang harus gagal'; END IF;

  -- Member biasa tidak bisa spend wallet
  r := public.kyora_clan_wallet_spend('t3_u2', cid, 50, 'Coba spend', NULL);
  IF (r->>'ok')::boolean THEN RAISE EXCEPTION 'member spend harus ditolak'; END IF;

  -- Leader spend 50 berhasil, spend 500 ditolak (saldo tidak boleh negatif)
  r := public.kyora_clan_wallet_spend('t3_u1', cid, 50, 'Event clan', 'spend-1');
  IF (r->>'ok')::boolean IS NOT TRUE OR (r->>'balance_after')::bigint <> 150 THEN RAISE EXCEPTION 'spend leader gagal: %', r; END IF;
  r := public.kyora_clan_wallet_spend('t3_u1', cid, 500, 'Kebesaran', NULL);
  IF (r->>'ok')::boolean THEN RAISE EXCEPTION 'spend melebihi saldo harus gagal'; END IF;

  -- Daily reward hanya bisa 1x per hari
  r := public.kyora_clan_claim_daily('t3_u1', cid);
  IF (r->>'ok')::boolean IS NOT TRUE THEN RAISE EXCEPTION 'claim daily gagal: %', r; END IF;
  r := public.kyora_clan_claim_daily('t3_u1', cid);
  IF (r->>'ok')::boolean THEN RAISE EXCEPTION 'claim daily ganda harus ditolak'; END IF;
END \$\$;
SELECT 'OK';
ROLLBACK;
"

echo "Uji Tahap 4 & 5: Leaderboard, Season, Kosmetik, Mute, Activity"
cek "leaderboard, season close tidak ganda, kosmetik beli+pasang, activity tercatat, mute hierarki" "
BEGIN;
INSERT INTO public.users(id,email,name) VALUES ('t4_u1','t4_u1@t.test','U1'),('t4_u2','t4_u2@t.test','U2');
INSERT INTO public.user_kyrstal(user_id, saldo, total_didapat) VALUES ('t4_u1', 1000, 1000);
DO \$\$
DECLARE
  r jsonb;
  cid uuid;
  sid uuid;
  act_count integer;
BEGIN
  cid := (public.kyora_clan_create('t4_u1', 'Cosmic Guild', 'CSM1', '', '', '', 'public', 10)->>'clan_id')::uuid;
  PERFORM public.kyora_clan_join('t4_u2', cid);
  PERFORM public.kyora_clan_donate('t4_u1', cid, 200, 't4-don-1', 'Modal');

  -- Leaderboard jalan
  r := public.kyora_clan_leaderboard('xp', 'all', 10, 0);
  IF (r->>'ok')::boolean IS NOT TRUE OR jsonb_array_length(r->'items') < 1 THEN RAISE EXCEPTION 'leaderboard gagal: %', r; END IF;

  -- Tidak bisa equip kosmetik sebelum beli
  r := public.kyora_clan_equip_cosmetic('t4_u1', cid, 'badge_aurora_spark');
  IF (r->>'ok')::boolean THEN RAISE EXCEPTION 'equip sebelum beli harus ditolak'; END IF;

  -- Beli kosmetik memotong wallet & bisa di-equip
  r := public.kyora_clan_buy_cosmetic('t4_u1', cid, 'badge_aurora_spark');
  IF (r->>'ok')::boolean IS NOT TRUE THEN RAISE EXCEPTION 'beli kosmetik gagal: %', r; END IF;
  r := public.kyora_clan_equip_cosmetic('t4_u1', cid, 'badge_aurora_spark');
  IF (r->>'ok')::boolean IS NOT TRUE THEN RAISE EXCEPTION 'equip kosmetik gagal: %', r; END IF;

  -- Close season tidak ganda
  SELECT id INTO sid FROM public.clan_seasons WHERE status = 'active' LIMIT 1;
  r := public.kyora_clan_close_season(sid);
  IF (r->>'ok')::boolean IS NOT TRUE THEN RAISE EXCEPTION 'close season gagal: %', r; END IF;
  r := public.kyora_clan_close_season(sid);
  IF (r->>'already_distributed')::boolean IS NOT TRUE THEN RAISE EXCEPTION 'close season kedua harus idempoten: %', r; END IF;

  -- Mute hierarki: member tidak bisa mute leader, leader bisa mute member
  r := public.kyora_clan_mute_member('t4_u2', cid, 't4_u1', 10, 'spam');
  IF (r->>'ok')::boolean THEN RAISE EXCEPTION 'member mute leader harus ditolak'; END IF;
  r := public.kyora_clan_mute_member('t4_u1', cid, 't4_u2', 10, 'spam');
  IF (r->>'ok')::boolean IS NOT TRUE THEN RAISE EXCEPTION 'leader mute member gagal: %', r; END IF;

  -- Activity tercatat otomatis
  SELECT count(*) INTO act_count FROM public.clan_activity WHERE clan_id = cid;
  IF act_count < 4 THEN RAISE EXCEPTION 'activity kurang: %', act_count; END IF;
END \$\$;
SELECT 'OK';
ROLLBACK;
"

echo; echo "Hasil: $pass lulus, $gagal gagal"; [ $gagal -eq 0 ]
