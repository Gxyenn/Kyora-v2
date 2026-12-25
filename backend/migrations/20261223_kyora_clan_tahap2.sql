-- Kyora: Clan tahap 2 — matriks izin role & fungsi transaksi membership/clan.
-- Aman dijalankan berulang (idempoten). Tidak ada DROP/TRUNCATE/DELETE data pengguna.
SELECT pg_advisory_xact_lock(20261223);

-- ---------------------------------------------------------- matriks permission ----
INSERT INTO public.clan_role_permissions (role, permission) VALUES
  -- leader
  ('leader', 'edit_clan'),
  ('leader', 'edit_settings'),
  ('leader', 'disband_clan'),
  ('leader', 'transfer_leader'),
  ('leader', 'invite_member'),
  ('leader', 'review_requests'),
  ('leader', 'kick_member'),
  ('leader', 'change_role'),
  ('leader', 'post_announcement'),
  ('leader', 'pin_announcement'),
  ('leader', 'manage_wallet'),
  ('leader', 'buy_cosmetic'),
  ('leader', 'moderate_chat'),
  -- vice
  ('vice', 'edit_clan'),
  ('vice', 'edit_settings'),
  ('vice', 'invite_member'),
  ('vice', 'review_requests'),
  ('vice', 'kick_member'),
  ('vice', 'change_role'),
  ('vice', 'post_announcement'),
  ('vice', 'pin_announcement'),
  ('vice', 'manage_wallet'),
  ('vice', 'buy_cosmetic'),
  ('vice', 'moderate_chat'),
  -- admiral
  ('admiral', 'invite_member'),
  ('admiral', 'review_requests'),
  ('admiral', 'kick_member'),
  ('admiral', 'change_role'),
  ('admiral', 'post_announcement'),
  ('admiral', 'pin_announcement'),
  ('admiral', 'moderate_chat'),
  -- officer
  ('officer', 'invite_member'),
  ('officer', 'review_requests'),
  ('officer', 'kick_member'),
  ('officer', 'post_announcement'),
  ('officer', 'moderate_chat')
ON CONFLICT (role, permission) DO NOTHING;

-- -------------------------------------------------------- helper cek izin internal ----
CREATE OR REPLACE FUNCTION public.kyora_clan_has_perm(p_role TEXT, p_perm TEXT)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.clan_role_permissions
    WHERE role = p_role AND permission = p_perm
  );
$$;

-- ------------------------------------------------------------------- create clan ----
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

-- ------------------------------------------------------------------- update clan ----
CREATE OR REPLACE FUNCTION public.kyora_clan_update(
  p_actor TEXT,
  p_clan_id UUID,
  p_name TEXT DEFAULT NULL,
  p_tag TEXT DEFAULT NULL,
  p_description TEXT DEFAULT NULL,
  p_logo_url TEXT DEFAULT NULL,
  p_banner_url TEXT DEFAULT NULL,
  p_membership_type TEXT DEFAULT NULL,
  p_max_members INTEGER DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_clan public.clans%ROWTYPE;
  v_role TEXT;
  v_count INTEGER;
  v_name TEXT;
  v_tag TEXT;
BEGIN
  SELECT * INTO v_clan FROM public.clans WHERE id = p_clan_id FOR UPDATE;
  IF NOT FOUND OR v_clan.status <> 'active' THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL OR NOT public.kyora_clan_has_perm(v_role, 'edit_clan') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin mengubah profil clan.');
  END IF;

  IF p_max_members IS NOT NULL THEN
    SELECT count(*) INTO v_count FROM public.clan_members WHERE clan_id = p_clan_id;
    IF p_max_members < v_count THEN
      RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Kapasitas maksimal tidak boleh lebih kecil dari jumlah anggota saat ini.');
    END IF;
  END IF;

  v_name := CASE WHEN p_name IS NOT NULL THEN btrim(p_name) ELSE v_clan.name END;
  v_tag := CASE WHEN p_tag IS NOT NULL THEN upper(btrim(p_tag)) ELSE v_clan.tag END;

  IF EXISTS (SELECT 1 FROM public.clans WHERE status = 'active' AND id <> p_clan_id AND lower(btrim(name)) = lower(v_name)) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Nama clan sudah dipakai.');
  END IF;

  IF EXISTS (SELECT 1 FROM public.clans WHERE status = 'active' AND id <> p_clan_id AND upper(tag) = v_tag) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Tag clan sudah dipakai.');
  END IF;

  UPDATE public.clans SET
    name = v_name,
    tag = v_tag,
    description = coalesce(p_description, description),
    logo_url = coalesce(p_logo_url, logo_url),
    banner_url = coalesce(p_banner_url, banner_url),
    membership_type = coalesce(p_membership_type, membership_type),
    max_members = coalesce(p_max_members, max_members),
    updated_at = now()
  WHERE id = p_clan_id;

  RETURN jsonb_build_object('ok', true, 'clan_id', p_clan_id);
EXCEPTION
  WHEN unique_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Nama atau tag clan sudah dipakai.');
  WHEN check_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Data pembaruan clan tidak valid.');
END;
$$;

-- --------------------------------------------------------------- update settings ----
CREATE OR REPLACE FUNCTION public.kyora_clan_update_settings(
  p_actor TEXT,
  p_clan_id UUID,
  p_invite_cooldown_seconds INTEGER DEFAULT NULL,
  p_max_active_invites INTEGER DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_role TEXT;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.clans WHERE id = p_clan_id AND status = 'active') THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL OR NOT public.kyora_clan_has_perm(v_role, 'edit_settings') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin mengubah pengaturan clan.');
  END IF;

  INSERT INTO public.clan_settings (clan_id) VALUES (p_clan_id) ON CONFLICT DO NOTHING;

  UPDATE public.clan_settings SET
    invite_cooldown_seconds = coalesce(p_invite_cooldown_seconds, invite_cooldown_seconds),
    max_active_invites = coalesce(p_max_active_invites, max_active_invites),
    updated_at = now()
  WHERE clan_id = p_clan_id;

  RETURN jsonb_build_object('ok', true, 'clan_id', p_clan_id);
EXCEPTION
  WHEN check_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Nilai pengaturan clan di luar batas.');
END;
$$;

-- ------------------------------------------------------------------- join public ----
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

  IF EXISTS (SELECT 1 FROM public.clan_members WHERE user_id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Kamu sudah tergabung di sebuah clan.');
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

-- ------------------------------------------------------------------ request join ----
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

  IF EXISTS (SELECT 1 FROM public.clan_members WHERE user_id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Kamu sudah tergabung di sebuah clan.');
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

-- ---------------------------------------------------------------- decide request ----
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

-- ---------------------------------------------------------------- cancel request ----
CREATE OR REPLACE FUNCTION public.kyora_clan_cancel_request(
  p_actor TEXT,
  p_request_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_req public.clan_join_requests%ROWTYPE;
BEGIN
  SELECT * INTO v_req FROM public.clan_join_requests WHERE id = p_request_id FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Permintaan bergabung tidak ditemukan.');
  END IF;

  IF v_req.user_id <> p_actor THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin membatalkan permintaan ini.');
  END IF;

  IF v_req.status <> 'pending' THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Permintaan ini sudah diproses.');
  END IF;

  UPDATE public.clan_join_requests
  SET status = 'cancelled', decided_at = now()
  WHERE id = p_request_id;

  RETURN jsonb_build_object('ok', true, 'status', 'cancelled');
END;
$$;

-- ----------------------------------------------------------------- invite member ----
CREATE OR REPLACE FUNCTION public.kyora_clan_invite(
  p_actor TEXT,
  p_clan_id UUID,
  p_invitee_id TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_clan public.clans%ROWTYPE;
  v_settings public.clan_settings%ROWTYPE;
  v_role TEXT;
  v_count INTEGER;
  v_active_invites INTEGER;
  v_last_invite TIMESTAMPTZ;
  v_sisa INTEGER;
  v_invite_id UUID;
BEGIN
  IF p_actor = p_invitee_id THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Tidak bisa mengundang diri sendiri.');
  END IF;

  SELECT * INTO v_clan FROM public.clans WHERE id = p_clan_id FOR UPDATE;
  IF NOT FOUND OR v_clan.status <> 'active' THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL OR NOT public.kyora_clan_has_perm(v_role, 'invite_member') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin mengundang anggota.');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.users WHERE id = p_invitee_id) THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Pengguna yang diundang tidak ditemukan.');
  END IF;

  IF EXISTS (SELECT 1 FROM public.clan_members WHERE user_id = p_invitee_id) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Pengguna tersebut sudah tergabung di sebuah clan.');
  END IF;

  SELECT count(*) INTO v_count FROM public.clan_members WHERE clan_id = p_clan_id;
  IF v_count >= v_clan.max_members THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Clan sudah penuh.');
  END IF;

  -- Kedaluwarsakan undangan lama lebih dulu.
  UPDATE public.clan_invites
  SET status = 'expired', responded_at = now()
  WHERE clan_id = p_clan_id AND status = 'pending' AND expires_at <= now();

  INSERT INTO public.clan_settings (clan_id) VALUES (p_clan_id) ON CONFLICT DO NOTHING;
  SELECT * INTO v_settings FROM public.clan_settings WHERE clan_id = p_clan_id;

  IF v_settings.invite_cooldown_seconds > 0 THEN
    SELECT max(created_at) INTO v_last_invite FROM public.clan_invites WHERE inviter_id = p_actor;
    IF v_last_invite IS NOT NULL AND v_last_invite + make_interval(secs => v_settings.invite_cooldown_seconds) > now() THEN
      v_sisa := ceil(extract(epoch FROM (v_last_invite + make_interval(secs => v_settings.invite_cooldown_seconds) - now())))::INTEGER;
      RETURN jsonb_build_object('ok', false, 'status', 429, 'error', format('Sabar ya — tunggu %s detik sebelum mengirim undangan lagi.', greatest(v_sisa, 1)));
    END IF;
  END IF;

  SELECT count(*) INTO v_active_invites
  FROM public.clan_invites
  WHERE clan_id = p_clan_id AND status = 'pending';

  IF v_active_invites >= v_settings.max_active_invites THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Batas undangan aktif clan sudah penuh.');
  END IF;

  INSERT INTO public.clan_invites (clan_id, inviter_id, invitee_id)
  VALUES (p_clan_id, p_actor, p_invitee_id)
  RETURNING id INTO v_invite_id;

  RETURN jsonb_build_object('ok', true, 'invite_id', v_invite_id, 'status', 'pending');
EXCEPTION
  WHEN unique_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Undangan untuk pengguna ini masih aktif.');
END;
$$;

-- ---------------------------------------------------------------- respond invite ----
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

-- ----------------------------------------------------------------- cancel invite ----
CREATE OR REPLACE FUNCTION public.kyora_clan_cancel_invite(
  p_actor TEXT,
  p_clan_id UUID,
  p_invite_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_role TEXT;
  v_inv public.clan_invites%ROWTYPE;
BEGIN
  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL OR NOT public.kyora_clan_has_perm(v_role, 'invite_member') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin membatalkan undangan.');
  END IF;

  SELECT * INTO v_inv FROM public.clan_invites WHERE id = p_invite_id AND clan_id = p_clan_id FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Undangan tidak ditemukan.');
  END IF;

  IF v_inv.status <> 'pending' THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Undangan ini sudah tidak aktif.');
  END IF;

  UPDATE public.clan_invites SET status = 'cancelled', responded_at = now() WHERE id = p_invite_id;
  RETURN jsonb_build_object('ok', true, 'status', 'cancelled');
END;
$$;

-- -------------------------------------------------------------------- leave clan ----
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

  DELETE FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  RETURN jsonb_build_object('ok', true, 'clan_id', p_clan_id);
END;
$$;

-- ------------------------------------------------------------------- kick member ----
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
  FROM public.clan_members m
  JOIN public.clan_roles r ON r.role = m.role
  WHERE m.clan_id = p_clan_id AND m.user_id = p_actor;

  IF v_actor_role IS NULL OR NOT public.kyora_clan_has_perm(v_actor_role, 'kick_member') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin mengeluarkan anggota.');
  END IF;

  SELECT m.role, r.rank INTO v_target_role, v_target_rank
  FROM public.clan_members m
  JOIN public.clan_roles r ON r.role = m.role
  WHERE m.clan_id = p_clan_id AND m.user_id = p_target_id FOR UPDATE;

  IF v_target_role IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Anggota tidak ditemukan di clan ini.');
  END IF;

  IF v_actor_rank <= v_target_rank THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Tidak bisa mengeluarkan anggota dengan role setara atau lebih tinggi.');
  END IF;

  DELETE FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_target_id;
  RETURN jsonb_build_object('ok', true, 'kicked_user_id', p_target_id);
END;
$$;

-- ------------------------------------------------------------------- change role ----
CREATE OR REPLACE FUNCTION public.kyora_clan_change_role(
  p_actor TEXT,
  p_clan_id UUID,
  p_target_id TEXT,
  p_new_role TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_actor_role TEXT;
  v_actor_rank INTEGER;
  v_target_role TEXT;
  v_target_rank INTEGER;
  v_new_rank INTEGER;
BEGIN
  IF p_actor = p_target_id THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Tidak bisa mengubah role diri sendiri.');
  END IF;

  IF p_new_role = 'leader' THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Gunakan fitur transfer kepemimpinan untuk menjadikan Leader.');
  END IF;

  SELECT rank INTO v_new_rank FROM public.clan_roles WHERE role = p_new_role;
  IF v_new_rank IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Role tidak valid.');
  END IF;

  PERFORM 1 FROM public.clans WHERE id = p_clan_id AND status = 'active' FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  SELECT m.role, r.rank INTO v_actor_role, v_actor_rank
  FROM public.clan_members m
  JOIN public.clan_roles r ON r.role = m.role
  WHERE m.clan_id = p_clan_id AND m.user_id = p_actor;

  IF v_actor_role IS NULL OR NOT public.kyora_clan_has_perm(v_actor_role, 'change_role') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin mengubah role anggota.');
  END IF;

  SELECT m.role, r.rank INTO v_target_role, v_target_rank
  FROM public.clan_members m
  JOIN public.clan_roles r ON r.role = m.role
  WHERE m.clan_id = p_clan_id AND m.user_id = p_target_id FOR UPDATE;

  IF v_target_role IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Anggota tidak ditemukan di clan ini.');
  END IF;

  IF v_actor_rank <= v_target_rank THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Tidak bisa mengubah role anggota yang setara atau lebih tinggi.');
  END IF;

  IF v_new_rank >= v_actor_rank THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Tidak bisa menaikkan role menjadi setara atau di atas dirimu.');
  END IF;

  UPDATE public.clan_members SET role = p_new_role WHERE clan_id = p_clan_id AND user_id = p_target_id;
  RETURN jsonb_build_object('ok', true, 'user_id', p_target_id, 'role', p_new_role);
END;
$$;

-- --------------------------------------------------------------- transfer leader ----
CREATE OR REPLACE FUNCTION public.kyora_clan_transfer_leader(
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
BEGIN
  IF p_actor = p_target_id THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Tidak bisa transfer kepemimpinan ke diri sendiri.');
  END IF;

  PERFORM 1 FROM public.clans WHERE id = p_clan_id AND status = 'active' FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  SELECT role INTO v_actor_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor FOR UPDATE;
  IF v_actor_role <> 'leader' OR NOT public.kyora_clan_has_perm(v_actor_role, 'transfer_leader') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Hanya Leader yang bisa mentransfer kepemimpinan.');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_target_id FOR UPDATE) THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Calon Leader bukan anggota clan ini.');
  END IF;

  -- Turunkan leader lama lebih dulu agar indeks unik satu leader tetap terpenuhi.
  UPDATE public.clan_members SET role = 'vice' WHERE clan_id = p_clan_id AND user_id = p_actor;
  UPDATE public.clan_members SET role = 'leader' WHERE clan_id = p_clan_id AND user_id = p_target_id;

  RETURN jsonb_build_object('ok', true, 'new_leader_id', p_target_id, 'previous_leader_role', 'vice');
END;
$$;

-- ------------------------------------------------------------------ disband clan ----
CREATE OR REPLACE FUNCTION public.kyora_clan_disband(
  p_actor TEXT,
  p_clan_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_actor_role TEXT;
BEGIN
  PERFORM 1 FROM public.clans WHERE id = p_clan_id AND status = 'active' FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  SELECT role INTO v_actor_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor FOR UPDATE;
  IF v_actor_role <> 'leader' OR NOT public.kyora_clan_has_perm(v_actor_role, 'disband_clan') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Hanya Leader yang bisa membubarkan clan.');
  END IF;

  UPDATE public.clans SET status = 'disbanded', disbanded_at = now(), updated_at = now() WHERE id = p_clan_id;
  UPDATE public.clan_join_requests SET status = 'cancelled', decided_at = now() WHERE clan_id = p_clan_id AND status = 'pending';
  UPDATE public.clan_invites SET status = 'cancelled', responded_at = now() WHERE clan_id = p_clan_id AND status = 'pending';
  DELETE FROM public.clan_members WHERE clan_id = p_clan_id;

  RETURN jsonb_build_object('ok', true, 'clan_id', p_clan_id, 'status', 'disbanded');
END;
$$;

REVOKE ALL ON FUNCTION public.kyora_clan_has_perm(TEXT, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_create(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_update(TEXT, UUID, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_update_settings(TEXT, UUID, INTEGER, INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_join(TEXT, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_request(TEXT, UUID, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_decide_request(TEXT, UUID, UUID, BOOLEAN) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_cancel_request(TEXT, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_invite(TEXT, UUID, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_respond_invite(TEXT, UUID, BOOLEAN) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_cancel_invite(TEXT, UUID, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_leave(TEXT, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_kick(TEXT, UUID, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_change_role(TEXT, UUID, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_transfer_leader(TEXT, UUID, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_disband(TEXT, UUID) FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.kyora_clan_has_perm(TEXT, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_create(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_update(TEXT, UUID, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_update_settings(TEXT, UUID, INTEGER, INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_join(TEXT, UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_request(TEXT, UUID, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_decide_request(TEXT, UUID, UUID, BOOLEAN) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_cancel_request(TEXT, UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_invite(TEXT, UUID, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_respond_invite(TEXT, UUID, BOOLEAN) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_cancel_invite(TEXT, UUID, UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_leave(TEXT, UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_kick(TEXT, UUID, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_change_role(TEXT, UUID, TEXT, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_transfer_leader(TEXT, UUID, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_disband(TEXT, UUID) TO service_role;

NOTIFY pgrst, 'reload schema';
