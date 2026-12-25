-- Kyora · Clan · Cooldown keluar/di-kick berlaku KHUSUS untuk clan yang sama.
-- Pengguna yang baru keluar atau di-kick tetap bebas bergabung ke clan lain atau membuat clan baru.
-- Aman dijalankan berulang.
SELECT pg_advisory_xact_lock(20270112);

CREATE TABLE IF NOT EXISTS public.clan_rejoin_cooldown (
  user_id TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  clan_id UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  left_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, clan_id)
);
ALTER TABLE public.clan_rejoin_cooldown ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.clan_rejoin_cooldown FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_rejoin_cooldown TO service_role;

CREATE OR REPLACE FUNCTION public.kyora_clan_rejoin_sisa(p_user TEXT, p_clan_id UUID)
RETURNS INTEGER
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT coalesce(greatest(ceil(extract(epoch FROM (l.left_at + interval '24 hours' - now())))::INTEGER, 0), 0)
  FROM (SELECT 1) x
  LEFT JOIN public.clan_rejoin_cooldown l ON l.user_id = p_user AND l.clan_id = p_clan_id;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_rejoin_teks(p_user TEXT, p_clan_id UUID)
RETURNS TEXT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT (s / 3600) || ' jam ' || ((s % 3600) / 60) || ' menit'
  FROM (SELECT public.kyora_clan_rejoin_sisa(p_user, p_clan_id) AS s) q;
$$;

-- Keluar clan: catat cooldown khusus untuk clan ini saja.
CREATE OR REPLACE FUNCTION public.kyora_clan_leave(
  p_actor TEXT,
  p_clan_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_role TEXT;
BEGIN
  PERFORM 1 FROM public.clans WHERE id = p_clan_id AND status = 'active' FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor FOR UPDATE;
  IF v_role IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Kamu bukan anggota clan ini.');
  END IF;

  IF v_role = 'leader' THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Leader tidak bisa keluar tanpa transfer kepemimpinan atau membubarkan clan.');
  END IF;

  INSERT INTO public.clan_rejoin_cooldown (user_id, clan_id, left_at) VALUES (p_actor, p_clan_id, now())
    ON CONFLICT (user_id, clan_id) DO UPDATE SET left_at = now();
  DELETE FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  RETURN jsonb_build_object('ok', true, 'clan_id', p_clan_id);
END;
$$;

-- Kick anggota: catat cooldown khusus untuk clan ini saja.
CREATE OR REPLACE FUNCTION public.kyora_clan_kick(
  p_actor TEXT,
  p_clan_id UUID,
  p_target_id TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_actor_role TEXT;
  v_target_role TEXT;
  v_actor_rank INTEGER;
  v_target_rank INTEGER;
BEGIN
  IF p_actor = p_target_id THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Tidak bisa mengeluarkan diri sendiri.');
  END IF;
  PERFORM 1 FROM public.clans WHERE id = p_clan_id AND status = 'active' FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;
  SELECT m.role, r.rank INTO v_actor_role, v_actor_rank
  FROM public.clan_members m JOIN public.clan_roles r ON r.role = m.role
  WHERE m.clan_id = p_clan_id AND m.user_id = p_actor;
  IF v_actor_role IS NULL OR NOT public.kyora_clan_has_perm(v_actor_role, 'kick_member') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin mengeluarkan anggota.');
  END IF;
  SELECT m.role, r.rank INTO v_target_role, v_target_rank
  FROM public.clan_members m JOIN public.clan_roles r ON r.role = m.role
  WHERE m.clan_id = p_clan_id AND m.user_id = p_target_id FOR UPDATE;
  IF v_target_role IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Anggota tidak ditemukan di clan ini.');
  END IF;
  IF v_actor_rank <= v_target_rank THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Tidak bisa mengeluarkan anggota dengan role setara atau lebih tinggi.');
  END IF;
  INSERT INTO public.clan_rejoin_cooldown (user_id, clan_id, left_at) VALUES (p_target_id, p_clan_id, now())
    ON CONFLICT (user_id, clan_id) DO UPDATE SET left_at = now();
  DELETE FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_target_id;
  INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata, category)
  VALUES (p_clan_id, p_actor, 'member_kicked', p_target_id,
    'Dikeluarkan dari clan oleh pengurus.', jsonb_build_object('role', v_target_role), 'member');
  RETURN jsonb_build_object('ok', true, 'kicked_user_id', p_target_id);
END;
$$;

-- Gabung langsung: hanya cek cooldown untuk clan yang sama.
CREATE OR REPLACE FUNCTION public.kyora_clan_join(
  p_actor TEXT,
  p_clan_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_clan public.clans%ROWTYPE;
  v_count INTEGER;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.users WHERE id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Akun pengguna tidak ditemukan.');
  END IF;

  SELECT * INTO v_clan FROM public.clans WHERE id = p_clan_id FOR UPDATE;
  IF NOT FOUND OR v_clan.status <> 'active' THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  IF v_clan.membership_type <> 'public' THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Clan ini tidak terbuka untuk gabung langsung.');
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

  INSERT INTO public.clan_members (clan_id, user_id, role) VALUES (p_clan_id, p_actor, 'member');

  UPDATE public.clan_join_requests
  SET status = 'cancelled', decided_at = now()
  WHERE user_id = p_actor AND status = 'pending';

  UPDATE public.clan_invites
  SET status = 'cancelled', responded_at = now()
  WHERE invitee_id = p_actor AND status = 'pending';

  RETURN jsonb_build_object('ok', true, 'clan_id', p_clan_id, 'role', 'member');
EXCEPTION
  WHEN unique_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Kamu sudah tergabung di sebuah clan.');
END;
$$;

-- Permintaan bergabung: hanya cek cooldown untuk clan yang sama.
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
  VALUES (p_clan_id, p_actor, coalesce(p_message, ''))
  RETURNING id INTO v_req_id;

  RETURN jsonb_build_object('ok', true, 'request_id', v_req_id, 'status', 'pending');
EXCEPTION
  WHEN unique_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Permintaan bergabung ke clan ini masih menunggu persetujuan.');
  WHEN check_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Pesan permintaan maksimal 200 karakter.');
END;
$$;

-- Approve permintaan bergabung: hanya cek cooldown untuk clan yang sama.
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

-- Terima undangan: hanya cek cooldown untuk clan yang sama.
CREATE OR REPLACE FUNCTION public.kyora_clan_respond_invite(
  p_actor TEXT,
  p_invite_id UUID,
  p_accept BOOLEAN
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_inv public.clan_invites%ROWTYPE;
  v_clan public.clans%ROWTYPE;
  v_count INTEGER;
BEGIN
  SELECT * INTO v_inv FROM public.clan_invites WHERE id = p_invite_id FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Undangan tidak ditemukan.');
  END IF;

  IF v_inv.invitee_id <> p_actor THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Undangan ini bukan untuk kamu.');
  END IF;

  IF v_inv.status <> 'pending' THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Undangan ini sudah tidak berlaku.');
  END IF;

  IF v_inv.expires_at <= now() THEN
    UPDATE public.clan_invites SET status = 'expired', responded_at = now() WHERE id = p_invite_id;
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Undangan sudah kedaluwarsa.');
  END IF;

  IF NOT p_accept THEN
    UPDATE public.clan_invites SET status = 'declined', responded_at = now() WHERE id = p_invite_id;
    RETURN jsonb_build_object('ok', true, 'status', 'declined', 'clan_id', v_inv.clan_id);
  END IF;

  SELECT * INTO v_clan FROM public.clans WHERE id = v_inv.clan_id FOR UPDATE;
  IF NOT FOUND OR v_clan.status <> 'active' THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan sudah tidak aktif.');
  END IF;

  IF EXISTS (SELECT 1 FROM public.clan_members WHERE user_id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Kamu sudah tergabung di sebuah clan.');
  END IF;

  IF coalesce(v_clan.min_level, 1) > public.kyora_user_level(p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 403,
      'error', 'Syarat masuk: minimal Level ' || v_clan.min_level || '. Levelmu saat ini ' || public.kyora_user_level(p_actor) || '.');
  END IF;

  IF public.kyora_clan_rejoin_sisa(p_actor, v_inv.clan_id) > 0 THEN
    RETURN jsonb_build_object('ok', false, 'status', 403,
      'error', 'Kamu baru keluar/dikeluarkan dari clan ini. Tunggu ' || public.kyora_clan_rejoin_teks(p_actor, v_inv.clan_id) || ' lagi untuk bergabung kembali ke clan ini.');
  END IF;

  SELECT count(*) INTO v_count FROM public.clan_members WHERE clan_id = v_inv.clan_id;
  IF v_count >= v_clan.max_members THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Clan sudah penuh.');
  END IF;

  INSERT INTO public.clan_members (clan_id, user_id, role) VALUES (v_inv.clan_id, p_actor, 'member');
  UPDATE public.clan_invites SET status = 'accepted', responded_at = now() WHERE id = p_invite_id;

  UPDATE public.clan_join_requests
  SET status = 'cancelled', decided_at = now()
  WHERE user_id = p_actor AND status = 'pending';

  UPDATE public.clan_invites
  SET status = 'cancelled', responded_at = now()
  WHERE invitee_id = p_actor AND id <> p_invite_id AND status = 'pending';

  RETURN jsonb_build_object('ok', true, 'status', 'accepted', 'clan_id', v_inv.clan_id);
END;
$$;

-- Buat clan baru: tidak diblokir oleh cooldown keluar/di-kick dari clan sebelumnya.
CREATE OR REPLACE FUNCTION public.kyora_clan_create(
  p_actor TEXT,
  p_name TEXT,
  p_tag TEXT,
  p_description TEXT DEFAULT '',
  p_logo_url TEXT DEFAULT '',
  p_banner_url TEXT DEFAULT '',
  p_membership_type TEXT DEFAULT 'public',
  p_max_members INTEGER DEFAULT 30
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_clan_id UUID;
  v_name TEXT := btrim(coalesce(p_name, ''));
  v_tag TEXT := upper(btrim(coalesce(p_tag, '')));
  v_saldo BIGINT;
  v_biaya BIGINT;
  v_level_min INTEGER;
BEGIN
  IF p_actor IS NULL OR btrim(p_actor) = '' THEN
    RETURN jsonb_build_object('ok', false, 'status', 401, 'error', 'Login Google diperlukan');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.users WHERE id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Akun pengguna tidak ditemukan.');
  END IF;

  IF EXISTS (SELECT 1 FROM public.clan_members WHERE user_id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Kamu sudah tergabung di sebuah clan.');
  END IF;

  IF EXISTS (SELECT 1 FROM public.clans WHERE status = 'active' AND lower(btrim(name)) = lower(v_name)) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Nama clan sudah dipakai.');
  END IF;

  IF EXISTS (SELECT 1 FROM public.clans WHERE status = 'active' AND upper(tag) = v_tag) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Tag clan sudah dipakai.');
  END IF;

  SELECT coalesce((SELECT create_cost_kyrstal FROM public.clan_admin_settings WHERE id = 1), 1000),
         coalesce((SELECT create_min_level FROM public.clan_admin_settings WHERE id = 1), 20)
    INTO v_biaya, v_level_min;

  IF public.kyora_user_level(p_actor) < v_level_min THEN
    RETURN jsonb_build_object('ok', false, 'status', 403,
      'error', 'Membuat clan butuh Level ' || v_level_min || '. Levelmu saat ini ' || public.kyora_user_level(p_actor) || '.');
  END IF;

  INSERT INTO public.user_kyrstal (user_id, saldo, total_didapat) VALUES (p_actor, 0, 0) ON CONFLICT DO NOTHING;
  SELECT saldo INTO v_saldo FROM public.user_kyrstal WHERE user_id = p_actor FOR UPDATE;
  IF coalesce(v_saldo, 0) < v_biaya THEN
    RETURN jsonb_build_object('ok', false, 'status', 409,
      'error', 'Membuat clan butuh ' || v_biaya || ' Kyrstal. Saldomu ' || coalesce(v_saldo, 0) || '.');
  END IF;
  IF v_biaya > 0 THEN
    UPDATE public.user_kyrstal SET saldo = saldo - v_biaya, updated_at = now() WHERE user_id = p_actor;
  END IF;

  INSERT INTO public.clans (
    name, tag, description, logo_url, banner_url, membership_type, max_members, created_by
  ) VALUES (
    v_name,
    v_tag,
    coalesce(p_description, ''),
    coalesce(p_logo_url, ''),
    coalesce(p_banner_url, ''),
    coalesce(p_membership_type, 'public'),
    coalesce(p_max_members, 30),
    p_actor
  )
  RETURNING id INTO v_clan_id;

  INSERT INTO public.clan_settings (clan_id) VALUES (v_clan_id);

  INSERT INTO public.clan_members (clan_id, user_id, role)
  VALUES (v_clan_id, p_actor, 'leader');

  RETURN jsonb_build_object('ok', true, 'clan_id', v_clan_id);
EXCEPTION
  WHEN unique_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Nama, tag, atau keanggotaan clan bentrok.');
  WHEN check_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Data clan tidak memenuhi batas validasi.');
END;
$$;

REVOKE ALL ON FUNCTION public.kyora_clan_rejoin_sisa(TEXT, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_rejoin_teks(TEXT, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_leave(TEXT, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_kick(TEXT, UUID, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_join(TEXT, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_request(TEXT, UUID, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_decide_request(TEXT, UUID, UUID, BOOLEAN) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_respond_invite(TEXT, UUID, BOOLEAN) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_create(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, INTEGER) FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.kyora_clan_rejoin_sisa(TEXT, UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_rejoin_teks(TEXT, UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_leave(TEXT, UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_kick(TEXT, UUID, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_join(TEXT, UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_request(TEXT, UUID, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_decide_request(TEXT, UUID, UUID, BOOLEAN) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_respond_invite(TEXT, UUID, BOOLEAN) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_create(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, INTEGER) TO service_role;

NOTIFY pgrst, 'reload schema';
