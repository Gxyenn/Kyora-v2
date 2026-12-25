-- Kyora · Clan · syarat buat clan (Lv.20 + 1000 Kyrstal) dan cooldown 24 jam setelah keluar/di-kick.
-- Semua dicek dan dipotong di server dalam satu transaksi. Aman dijalankan berulang.
-- Jalankan SETELAH 20261228_kyora_clan_min_level.sql.

CREATE TABLE IF NOT EXISTS public.clan_leave_log (
  user_id text PRIMARY KEY REFERENCES public.users(id) ON DELETE CASCADE,
  left_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.clan_leave_log ENABLE ROW LEVEL SECURITY;

CREATE OR REPLACE FUNCTION public.kyora_clan_cooldown_sisa(p_user TEXT)
RETURNS INTEGER
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT coalesce(greatest(ceil(extract(epoch FROM (l.left_at + interval '24 hours' - now())))::INTEGER, 0), 0)
  FROM (SELECT 1) x LEFT JOIN public.clan_leave_log l ON l.user_id = p_user;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_cooldown_teks(p_user TEXT)
RETURNS TEXT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT (s / 3600) || ' jam ' || ((s % 3600) / 60) || ' menit'
  FROM (SELECT public.kyora_clan_cooldown_sisa(p_user) AS s) q;
$$;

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

  INSERT INTO public.clan_leave_log (user_id, left_at) VALUES (p_actor, now())
    ON CONFLICT (user_id) DO UPDATE SET left_at = now();
  DELETE FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  RETURN jsonb_build_object('ok', true, 'clan_id', p_clan_id);
END;
$$;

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

  INSERT INTO public.clan_leave_log (user_id, left_at) VALUES (p_target_id, now())
    ON CONFLICT (user_id) DO UPDATE SET left_at = now();
  DELETE FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_target_id;
  RETURN jsonb_build_object('ok', true, 'kicked_user_id', p_target_id);
END;
$$;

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

  IF public.kyora_clan_cooldown_sisa(p_actor) > 0 THEN
    RETURN jsonb_build_object('ok', false, 'status', 403,
      'error', 'Kamu baru keluar dari clan. Tunggu ' || public.kyora_clan_cooldown_teks(p_actor) || ' lagi sebelum bergabung/membuat clan.');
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

  IF public.kyora_clan_cooldown_sisa(p_actor) > 0 THEN
    RETURN jsonb_build_object('ok', false, 'status', 403,
      'error', 'Kamu baru keluar dari clan. Tunggu ' || public.kyora_clan_cooldown_teks(p_actor) || ' lagi sebelum bergabung/membuat clan.');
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

  IF public.kyora_clan_cooldown_sisa(p_actor) > 0 THEN
    RETURN jsonb_build_object('ok', false, 'status', 403,
      'error', 'Kamu baru keluar dari clan. Tunggu ' || public.kyora_clan_cooldown_teks(p_actor) || ' lagi sebelum bergabung/membuat clan.');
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
  c_biaya CONSTANT BIGINT := 1000;   -- Kyrstal
  c_level CONSTANT INTEGER := 20;    -- level akun minimal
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

  IF public.kyora_clan_cooldown_sisa(p_actor) > 0 THEN
    RETURN jsonb_build_object('ok', false, 'status', 403,
      'error', 'Kamu baru keluar dari clan. Tunggu ' || public.kyora_clan_cooldown_teks(p_actor) || ' lagi sebelum bergabung/membuat clan.');
  END IF;

  IF EXISTS (SELECT 1 FROM public.clans WHERE status = 'active' AND lower(btrim(name)) = lower(v_name)) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Nama clan sudah dipakai.');
  END IF;

  IF EXISTS (SELECT 1 FROM public.clans WHERE status = 'active' AND upper(tag) = v_tag) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Tag clan sudah dipakai.');
  END IF;

  IF public.kyora_user_level(p_actor) < c_level THEN
    RETURN jsonb_build_object('ok', false, 'status', 403,
      'error', 'Membuat clan butuh Level ' || c_level || '. Levelmu saat ini ' || public.kyora_user_level(p_actor) || '.');
  END IF;

  INSERT INTO public.user_kyrstal (user_id, saldo, total_didapat) VALUES (p_actor, 0, 0) ON CONFLICT DO NOTHING;
  SELECT saldo INTO v_saldo FROM public.user_kyrstal WHERE user_id = p_actor FOR UPDATE;
  IF coalesce(v_saldo, 0) < c_biaya THEN
    RETURN jsonb_build_object('ok', false, 'status', 409,
      'error', 'Membuat clan butuh ' || c_biaya || ' Kyrstal. Saldomu ' || coalesce(v_saldo, 0) || '.');
  END IF;
  UPDATE public.user_kyrstal SET saldo = saldo - c_biaya, updated_at = now() WHERE user_id = p_actor;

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

REVOKE ALL ON FUNCTION public.kyora_clan_cooldown_sisa(TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_cooldown_sisa(TEXT) TO service_role;
REVOKE ALL ON FUNCTION public.kyora_clan_cooldown_teks(TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_cooldown_teks(TEXT) TO service_role;
