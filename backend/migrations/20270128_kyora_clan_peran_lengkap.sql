-- Kyora · Clan · Peran lengkap: Leader, Vice Leader, Admiral, Officer, Member.
--  • Vice Leader & Admiral aktif lagi (migrasi 20270121 meleburnya ke Officer).
--  • Matriks izin disesuaikan dengan layar "Role" di aplikasi:
--      Leader      : kontrol penuh, termasuk bubarkan clan.
--      Vice Leader : ubah identitas clan, atur Admiral/Officer/Member, review request join,
--                    kick role di bawahnya, buka nobar.
--      Admiral     : atur Officer & Member, review request join, kick role di bawahnya, kontrol nobar.
--      Officer     : review request join, kick Member, moderasi chat, mulai/kontrol nobar.
--      Member      : donasi, daily clan, chat & nobar (tanpa izin kelola).
--  • Kick & blacklist langsung berlaku untuk role di bawah pelaku (tanpa tinjauan Leader).
--  • Gacha/Summon dari Kas Clan: Leader & Vice Leader.
-- Aman dijalankan berulang.
SELECT pg_advisory_xact_lock(20270128);

-- ------------------------------------------------------------------- peran ----
-- Hentikan pemaksaan 'vice'/'admiral' -> 'officer' dari migrasi sebelumnya.
DROP TRIGGER IF EXISTS trg_clan_peran_sederhana ON public.clan_members;
DROP FUNCTION IF EXISTS public.kyora_clan_trg_peran_sederhana();

INSERT INTO public.clan_roles (role, rank, label) VALUES
  ('leader',  50, 'Leader'),
  ('vice',    40, 'Vice Leader'),
  ('admiral', 30, 'Admiral'),
  ('officer', 20, 'Officer'),
  ('member',  10, 'Member')
ON CONFLICT (role) DO UPDATE SET label = EXCLUDED.label;

-- ------------------------------------------------------------ matriks izin ----
DELETE FROM public.clan_role_permissions WHERE role IN ('leader', 'vice', 'admiral', 'officer', 'member');
INSERT INTO public.clan_role_permissions (role, permission) VALUES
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

  ('vice', 'edit_clan'),
  ('vice', 'review_requests'),
  ('vice', 'kick_member'),
  ('vice', 'change_role'),

  ('admiral', 'review_requests'),
  ('admiral', 'kick_member'),
  ('admiral', 'change_role'),

  ('officer', 'review_requests'),
  ('officer', 'kick_member'),
  ('officer', 'moderate_chat')
ON CONFLICT (role, permission) DO NOTHING;

-- ---------------------------------------------------------- kuota per role ----
CREATE OR REPLACE FUNCTION public.kyora_clan_role_quota(p_level INTEGER, p_role TEXT)
RETURNS INTEGER LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE p_role
    WHEN 'leader' THEN 1
    WHEN 'vice' THEN 1
    WHEN 'admiral' THEN 1 + greatest(coalesce(p_level, 1), 1) / 10
    WHEN 'officer' THEN 2 + greatest(coalesce(p_level, 1), 1) / 5
    WHEN 'member' THEN 2147483647
    ELSE 0
  END;
$$;

-- Bonus klaim daily per role (dikembalikan; sempat rusak karena peleburan role).
CREATE OR REPLACE FUNCTION public.kyora_clan_role_bonus_pct(p_role TEXT)
RETURNS INTEGER LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE p_role
    WHEN 'leader' THEN 20
    WHEN 'vice' THEN 15
    WHEN 'admiral' THEN 10
    WHEN 'officer' THEN 5
    ELSE 0
  END;
$$;

-- ----------------------------------------- gate role di fungsi gacha & Clan Hall ----
-- Migrasi 20270121 mengubah ('leader','vice') menjadi ('leader','officer') lewat regex.
--  • Fungsi gacha  -> Leader & Vice Leader
--  • Fungsi hall   -> Leader, Vice Leader, Admiral, Officer (host/kontrol nobar)
DO $$
DECLARE
  r RECORD;
  v_def TEXT;
BEGIN
  FOR r IN
    SELECT p.oid, p.proname
    FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname LIKE 'kyora_clan_%'
      AND p.prokind = 'f'
      AND pg_get_functiondef(p.oid) LIKE '%NOT IN (''leader'', ''officer'')%'
  LOOP
    v_def := pg_get_functiondef(r.oid);
    IF r.proname LIKE '%gacha%' THEN
      v_def := replace(v_def, 'NOT IN (''leader'', ''officer'')', 'NOT IN (''leader'', ''vice'')');
      v_def := replace(v_def, 'Hanya Leader atau Officer', 'Hanya Leader atau Vice Leader');
    ELSIF r.proname LIKE '%hall%' THEN
      v_def := replace(v_def, 'NOT IN (''leader'', ''officer'')', 'NOT IN (''leader'', ''vice'', ''admiral'', ''officer'')');
      v_def := replace(v_def, 'Hanya Leader atau Vice yang menjadi host Clan Hall.', 'Hanya Leader, Vice Leader, Admiral, atau Officer yang bisa mengatur nobar.');
    ELSE
      RAISE NOTICE 'Fungsi % masih memakai gate (leader, officer); periksa manual.', r.proname;
      CONTINUE;
    END IF;
    EXECUTE v_def;
  END LOOP;
END $$;

-- ------------------------------------------------------------- bubarkan clan ----
CREATE OR REPLACE FUNCTION public.kyora_clan_disband(p_actor TEXT, p_clan_id UUID)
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
  IF v_actor_role IS DISTINCT FROM 'leader' OR NOT public.kyora_clan_has_perm(v_actor_role, 'disband_clan') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Hanya Leader yang bisa membubarkan clan.');
  END IF;

  UPDATE public.clans SET status = 'disbanded', disbanded_at = now(), updated_at = now() WHERE id = p_clan_id;
  UPDATE public.clan_join_requests SET status = 'cancelled', decided_at = now() WHERE clan_id = p_clan_id AND status = 'pending';
  UPDATE public.clan_invites SET status = 'cancelled', responded_at = now() WHERE clan_id = p_clan_id AND status = 'pending';
  DELETE FROM public.clan_members WHERE clan_id = p_clan_id;

  RETURN jsonb_build_object('ok', true, 'clan_id', p_clan_id, 'status', 'disbanded');
END;
$$;

-- ------------------------------------------------------ kick langsung per peringkat ----
CREATE OR REPLACE FUNCTION public.kyora_clan_kick(p_actor TEXT, p_clan_id UUID, p_target_id TEXT)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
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

  PERFORM public.kyora_clan_do_kick(p_clan_id, p_actor, p_target_id, v_target_role);
  RETURN jsonb_build_object('ok', true, 'kicked_user_id', p_target_id);
END;
$$;

-- ------------------------------------------------------- blacklist per peringkat ----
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

  -- Batalkan undangan aktif ke user ini dari clan ini.
  UPDATE public.clan_invites SET status = 'cancelled', responded_at = now()
  WHERE clan_id = p_clan_id AND invitee_id = p_target_id AND status = 'pending';

  INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata, category)
  VALUES (p_clan_id, p_actor, 'member_kicked', p_target_id,
    'Pengguna diblacklist dari clan.', jsonb_build_object('blacklist', true), 'member');

  RETURN jsonb_build_object('ok', true, 'user_id', p_target_id);
END;
$$;

REVOKE ALL ON FUNCTION public.kyora_clan_kick(TEXT, UUID, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_disband(TEXT, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_blacklist_add(TEXT, UUID, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_kick(TEXT, UUID, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_disband(TEXT, UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_blacklist_add(TEXT, UUID, TEXT, TEXT) TO service_role;

NOTIFY pgrst, 'reload schema';
