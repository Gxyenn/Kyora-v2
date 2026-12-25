-- Kyora · Clan · Persetujuan bergabung dipulihkan.
--  1. Tipe keanggotaan kembali tiga: public (terbuka), approval (persetujuan), invite_only (undangan).
--     join_policy ikut tersinkron lewat trigger yang sudah ada (approval -> 'approval').
--  2. kyora_clan_request aktif lagi: user mengajukan, pengurus dengan izin review_requests
--     (Leader, Vice Leader, Admiral, Officer) menyetujui atau menolak lewat kyora_clan_decide_request.
--  3. User yang diblacklist tidak bisa mengajukan, tidak bisa disetujui, dan permintaan yang sedang
--     menunggu dibatalkan otomatis saat user diblacklist.
-- Aman dijalankan berulang.
SELECT pg_advisory_xact_lock(20270129);

-- ------------------------------------------------------- (1) tipe keanggotaan ----
DO $$
DECLARE r RECORD;
BEGIN
  FOR r IN
    SELECT c.conname FROM pg_constraint c
    WHERE c.conrelid = 'public.clans'::regclass AND c.contype = 'c'
      AND pg_get_constraintdef(c.oid) ILIKE '%membership_type%'
  LOOP
    EXECUTE format('ALTER TABLE public.clans DROP CONSTRAINT %I', r.conname);
  END LOOP;
END $$;
ALTER TABLE public.clans
  ADD CONSTRAINT clans_membership_type_check CHECK (membership_type IN ('public', 'approval', 'invite_only'));

-- ------------------------------------------------------------ (2) ajukan gabung ----
CREATE OR REPLACE FUNCTION public.kyora_clan_request(
  p_actor TEXT,
  p_clan_id UUID,
  p_message TEXT DEFAULT ''
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_clan public.clans%ROWTYPE;
  v_count INTEGER;
  v_req_id UUID;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.users WHERE id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Akun pengguna tidak ditemukan.');
  END IF;

  SELECT * INTO v_clan FROM public.clans WHERE id = p_clan_id FOR UPDATE;
  IF NOT FOUND OR v_clan.status <> 'active' THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  IF public.kyora_clan_is_blacklisted(p_clan_id, p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 403,
      'error', 'Kamu diblacklist dari clan ini dan tidak bisa mengajukan bergabung.');
  END IF;

  IF v_clan.membership_type <> 'approval' THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Clan ini tidak menerima permintaan bergabung.');
  END IF;

  IF coalesce(v_clan.min_level, 1) > public.kyora_user_level(p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 403,
      'error', 'Syarat masuk: minimal Level ' || v_clan.min_level || '. Levelmu saat ini ' || public.kyora_user_level(p_actor) || '.');
  END IF;

  IF EXISTS (SELECT 1 FROM public.clan_members WHERE user_id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Kamu sudah tergabung di sebuah clan.');
  END IF;

  IF public.kyora_clan_rejoin_sisa(p_actor, p_clan_id) > 0 THEN
    RETURN jsonb_build_object('ok', false, 'status', 403,
      'error', 'Kamu baru keluar/dikeluarkan dari clan ini. Tunggu ' || public.kyora_clan_rejoin_teks(p_actor, p_clan_id) || ' lagi untuk bergabung kembali ke clan ini.');
  END IF;

  SELECT count(*) INTO v_count FROM public.clan_members WHERE clan_id = p_clan_id;
  IF v_count >= v_clan.max_members THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Clan sudah penuh.');
  END IF;

  INSERT INTO public.clan_join_requests (clan_id, user_id, message)
  VALUES (p_clan_id, p_actor, left(btrim(coalesce(p_message, '')), 200))
  RETURNING id INTO v_req_id;

  RETURN jsonb_build_object('ok', true, 'request_id', v_req_id, 'status', 'pending');
EXCEPTION
  WHEN unique_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Permintaan bergabung ke clan ini masih menunggu persetujuan.');
  WHEN check_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Pesan permintaan maksimal 200 karakter.');
END;
$$;

-- ------------------------------------------------- setujui / tolak permintaan ----
-- Izin: review_requests (Leader, Vice Leader, Admiral, Officer). Menolak tidak mengecek syarat;
-- menyetujui mengecek ulang blacklist, level, jeda, dan kapasitas.
CREATE OR REPLACE FUNCTION public.kyora_clan_decide_request(
  p_actor TEXT,
  p_clan_id UUID,
  p_request_id UUID,
  p_approve BOOLEAN
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_clan public.clans%ROWTYPE;
  v_role TEXT;
  v_req public.clan_join_requests%ROWTYPE;
  v_count INTEGER;
BEGIN
  SELECT * INTO v_clan FROM public.clans WHERE id = p_clan_id FOR UPDATE;
  IF NOT FOUND OR v_clan.status <> 'active' THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL OR NOT public.kyora_clan_has_perm(v_role, 'review_requests') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin memproses permintaan bergabung.');
  END IF;

  SELECT * INTO v_req FROM public.clan_join_requests
  WHERE id = p_request_id AND clan_id = p_clan_id FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Permintaan bergabung tidak ditemukan.');
  END IF;

  IF v_req.status <> 'pending' THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Permintaan bergabung ini sudah diproses.');
  END IF;

  IF p_approve THEN
    IF public.kyora_clan_is_blacklisted(p_clan_id, v_req.user_id) THEN
      RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Pengguna tersebut ada di blacklist clan ini.');
    END IF;

    IF EXISTS (SELECT 1 FROM public.clan_members WHERE user_id = v_req.user_id) THEN
      RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Pengguna tersebut sudah bergabung di clan lain.');
    END IF;

    IF coalesce(v_clan.min_level, 1) > public.kyora_user_level(v_req.user_id) THEN
      RETURN jsonb_build_object('ok', false, 'status', 409,
        'error', 'Calon anggota belum memenuhi syarat minimal Level ' || v_clan.min_level || '.');
    END IF;

    IF public.kyora_clan_rejoin_sisa(v_req.user_id, p_clan_id) > 0 THEN
      RETURN jsonb_build_object('ok', false, 'status', 409,
        'error', 'Calon anggota masih dalam jeda 24 jam setelah keluar/dikeluarkan dari clan ini.');
    END IF;

    SELECT count(*) INTO v_count FROM public.clan_members WHERE clan_id = p_clan_id;
    IF v_count >= v_clan.max_members THEN
      RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Clan sudah penuh.');
    END IF;

    INSERT INTO public.clan_members (clan_id, user_id, role) VALUES (p_clan_id, v_req.user_id, 'member');
    UPDATE public.clan_join_requests
    SET status = 'approved', decided_by = p_actor, decided_at = now()
    WHERE id = p_request_id;

    UPDATE public.clan_join_requests
    SET status = 'cancelled', decided_at = now()
    WHERE user_id = v_req.user_id AND id <> p_request_id AND status = 'pending';

    UPDATE public.clan_invites
    SET status = 'cancelled', responded_at = now()
    WHERE invitee_id = v_req.user_id AND status = 'pending';

    RETURN jsonb_build_object('ok', true, 'status', 'approved', 'user_id', v_req.user_id);
  ELSE
    UPDATE public.clan_join_requests
    SET status = 'rejected', decided_by = p_actor, decided_at = now()
    WHERE id = p_request_id;

    RETURN jsonb_build_object('ok', true, 'status', 'rejected', 'user_id', v_req.user_id);
  END IF;
END;
$$;

-- ------------------------------------ (3) blacklist membatalkan permintaan gabung ----
CREATE OR REPLACE FUNCTION public.kyora_clan_blacklist_add(
  p_actor TEXT,
  p_clan_id UUID,
  p_target_id TEXT,
  p_reason TEXT DEFAULT ''
)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_actor_role TEXT;
  v_actor_rank INTEGER;
  v_target_role TEXT;
  v_target_rank INTEGER;
BEGIN
  IF p_actor = p_target_id THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Tidak bisa memblacklist diri sendiri.');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.clans WHERE id = p_clan_id AND status = 'active') THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.users WHERE id = p_target_id) THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Pengguna tidak ditemukan.');
  END IF;

  SELECT m.role, r.rank INTO v_actor_role, v_actor_rank
  FROM public.clan_members m JOIN public.clan_roles r ON r.role = m.role
  WHERE m.clan_id = p_clan_id AND m.user_id = p_actor;
  IF v_actor_role IS NULL OR NOT public.kyora_clan_has_perm(v_actor_role, 'kick_member') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin memblacklist pengguna.');
  END IF;

  SELECT m.role, r.rank INTO v_target_role, v_target_rank
  FROM public.clan_members m JOIN public.clan_roles r ON r.role = m.role
  WHERE m.clan_id = p_clan_id AND m.user_id = p_target_id FOR UPDATE;
  IF v_target_role = 'leader' THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Leader tidak bisa diblacklist.');
  END IF;
  IF v_target_role IS NOT NULL AND v_actor_rank <= v_target_rank THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Tidak bisa memblacklist anggota dengan role setara atau lebih tinggi.');
  END IF;

  INSERT INTO public.clan_blacklist (clan_id, user_id, reason, banned_by)
  VALUES (p_clan_id, p_target_id, left(btrim(coalesce(p_reason, '')), 200), p_actor)
  ON CONFLICT (clan_id, user_id) DO UPDATE SET
    reason = EXCLUDED.reason, banned_by = EXCLUDED.banned_by, created_at = now();

  -- Bila masih anggota: keluarkan dari clan.
  IF v_target_role IS NOT NULL THEN
    PERFORM public.kyora_clan_do_kick(p_clan_id, p_actor, p_target_id, v_target_role);
  END IF;

  -- Batalkan undangan dan permintaan gabung yang masih menunggu dari/ke clan ini.
  UPDATE public.clan_invites SET status = 'cancelled', responded_at = now()
  WHERE clan_id = p_clan_id AND invitee_id = p_target_id AND status = 'pending';

  UPDATE public.clan_join_requests SET status = 'cancelled', decided_at = now()
  WHERE clan_id = p_clan_id AND user_id = p_target_id AND status = 'pending';

  INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata, category)
  VALUES (p_clan_id, p_actor, 'member_kicked', p_target_id,
    'Pengguna diblacklist dari clan.', jsonb_build_object('blacklist', true), 'member');

  RETURN jsonb_build_object('ok', true, 'user_id', p_target_id);
END;
$$;

REVOKE ALL ON FUNCTION public.kyora_clan_request(TEXT, UUID, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_decide_request(TEXT, UUID, UUID, BOOLEAN) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_blacklist_add(TEXT, UUID, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_request(TEXT, UUID, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_decide_request(TEXT, UUID, UUID, BOOLEAN) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_blacklist_add(TEXT, UUID, TEXT, TEXT) TO service_role;

NOTIFY pgrst, 'reload schema';
