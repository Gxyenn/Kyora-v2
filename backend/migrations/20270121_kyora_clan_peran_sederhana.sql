-- Kyora · Clan · Peran disederhanakan: hanya Leader, Officer, Member.
--  • Vice/Admiral dilebur menjadi Officer; label peran berbahasa Inggris.
--  • Officer punya hampir semua izin Leader, tetapi kick anggota harus lewat peninjauan Leader.
--  • Fitur Bubarkan Clan dihapus.
--  • Kapasitas anggota mengikuti level clan (level kecil = kapasitas kecil).
-- Aman dijalankan berulang.
SELECT pg_advisory_xact_lock(20270121);

-- ------------------------------------------------------------------- peran ----
UPDATE public.clan_members SET role = 'officer' WHERE role IN ('vice', 'admiral');
UPDATE public.clan_roles SET label = CASE role
  WHEN 'leader' THEN 'Leader' WHEN 'officer' THEN 'Officer' WHEN 'member' THEN 'Member' ELSE label END;

CREATE OR REPLACE FUNCTION public.kyora_clan_trg_peran_sederhana()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.role IN ('vice', 'admiral') THEN NEW.role := 'officer'; END IF;
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS trg_clan_peran_sederhana ON public.clan_members;
CREATE TRIGGER trg_clan_peran_sederhana
BEFORE INSERT OR UPDATE OF role ON public.clan_members
FOR EACH ROW EXECUTE FUNCTION public.kyora_clan_trg_peran_sederhana();

-- Matriks izin baru.
DELETE FROM public.clan_role_permissions WHERE role IN ('vice', 'admiral', 'officer');
DELETE FROM public.clan_role_permissions WHERE role = 'leader' AND permission = 'disband_clan';
INSERT INTO public.clan_role_permissions (role, permission) VALUES
  ('officer', 'edit_clan'),
  ('officer', 'edit_settings'),
  ('officer', 'invite_member'),
  ('officer', 'review_requests'),
  ('officer', 'kick_member'),
  ('officer', 'manage_wallet'),
  ('officer', 'buy_cosmetic'),
  ('officer', 'moderate_chat')
ON CONFLICT (role, permission) DO NOTHING;

-- Fungsi lama yang membatasi akses ke 'vice'/'admiral' sekarang berlaku untuk 'officer'
-- (gacha, hall, dsb). Fungsi inti peran/kick/disband ditulis ulang di bawah.
DO $$
DECLARE
  r RECORD;
BEGIN
  FOR r IN
    SELECT p.oid
    FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname LIKE 'kyora_clan_%'
      AND p.proname NOT IN ('kyora_clan_role_quota', 'kyora_clan_change_role', 'kyora_clan_kick', 'kyora_clan_disband')
      AND p.prokind = 'f'
      AND pg_get_functiondef(p.oid) ~ '''(vice|admiral)'''
  LOOP
    EXECUTE regexp_replace(pg_get_functiondef(r.oid), '''(vice|admiral)''', '''officer''', 'g');
  END LOOP;
END $$;

-- ---------------------------------------------------------- bubarkan dinonaktifkan ----
CREATE OR REPLACE FUNCTION public.kyora_clan_disband(p_actor TEXT, p_clan_id UUID)
RETURNS JSONB LANGUAGE sql IMMUTABLE AS $$
  SELECT jsonb_build_object('ok', false, 'status', 403, 'error', 'Fitur bubarkan clan sudah ditiadakan.');
$$;

-- ------------------------------------------------------- kick lewat peninjauan ----
CREATE TABLE IF NOT EXISTS public.clan_kick_requests (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  clan_id      UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  requester_id TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  target_id    TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  reason       TEXT NOT NULL DEFAULT '',
  status       TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'rejected')),
  decided_by   TEXT,
  decided_at   TIMESTAMPTZ,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX IF NOT EXISTS clan_kick_requests_pending_uq
  ON public.clan_kick_requests (clan_id, target_id) WHERE status = 'pending';
CREATE INDEX IF NOT EXISTS clan_kick_requests_clan_idx
  ON public.clan_kick_requests (clan_id, status, created_at DESC);
ALTER TABLE public.clan_kick_requests ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.clan_kick_requests FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_kick_requests TO service_role;

CREATE OR REPLACE FUNCTION public.kyora_clan_do_kick(p_clan_id UUID, p_actor TEXT, p_target_id TEXT, p_target_role TEXT)
RETURNS VOID LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  INSERT INTO public.clan_rejoin_cooldown (user_id, clan_id, left_at) VALUES (p_target_id, p_clan_id, now())
    ON CONFLICT (user_id, clan_id) DO UPDATE SET left_at = now();
  DELETE FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_target_id;
  INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata, category)
  VALUES (p_clan_id, p_actor, 'member_kicked', p_target_id,
    'Dikeluarkan dari clan.', jsonb_build_object('role', p_target_role), 'member');
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_kick(p_actor TEXT, p_clan_id UUID, p_target_id TEXT)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_actor_role TEXT;
  v_target_role TEXT;
  v_actor_rank INTEGER;
  v_target_rank INTEGER;
  v_req UUID;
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

  IF v_actor_role = 'officer' THEN
    INSERT INTO public.clan_kick_requests (clan_id, requester_id, target_id)
    VALUES (p_clan_id, p_actor, p_target_id)
    ON CONFLICT (clan_id, target_id) WHERE status = 'pending' DO NOTHING
    RETURNING id INTO v_req;
    IF v_req IS NULL THEN
      RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Permintaan kick untuk anggota ini sudah menunggu peninjauan Leader.');
    END IF;
    INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata, category)
    VALUES (p_clan_id, p_actor, 'kick_requested', p_target_id,
      'Mengajukan kick anggota untuk ditinjau Leader.', jsonb_build_object('request_id', v_req), 'member');
    RETURN jsonb_build_object('ok', true, 'pending', true, 'request_id', v_req);
  END IF;

  PERFORM public.kyora_clan_do_kick(p_clan_id, p_actor, p_target_id, v_target_role);
  RETURN jsonb_build_object('ok', true, 'kicked_user_id', p_target_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_kick_review(p_actor TEXT, p_clan_id UUID, p_request_id UUID, p_approve BOOLEAN)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_role TEXT;
  v_req public.clan_kick_requests%ROWTYPE;
  v_target_role TEXT;
BEGIN
  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS DISTINCT FROM 'leader' THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Hanya Leader yang bisa meninjau permintaan kick.');
  END IF;
  SELECT * INTO v_req FROM public.clan_kick_requests
  WHERE id = p_request_id AND clan_id = p_clan_id FOR UPDATE;
  IF NOT FOUND OR v_req.status <> 'pending' THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Permintaan tidak ditemukan atau sudah diproses.');
  END IF;
  IF p_approve THEN
    SELECT role INTO v_target_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = v_req.target_id;
    IF v_target_role IS NOT NULL AND v_target_role <> 'leader' THEN
      PERFORM public.kyora_clan_do_kick(p_clan_id, p_actor, v_req.target_id, v_target_role);
    END IF;
  END IF;
  UPDATE public.clan_kick_requests
  SET status = CASE WHEN p_approve THEN 'approved' ELSE 'rejected' END, decided_by = p_actor, decided_at = now()
  WHERE id = p_request_id;
  RETURN jsonb_build_object('ok', true, 'approved', p_approve);
END;
$$;

-- --------------------------------------------------- kapasitas anggota per level ----
CREATE OR REPLACE FUNCTION public.kyora_clan_max_members_for_level(p_level INTEGER)
RETURNS INTEGER LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE
    WHEN coalesce(p_level, 1) >= 200 THEN 100
    WHEN coalesce(p_level, 1) >= 150 THEN 80
    WHEN coalesce(p_level, 1) >= 100 THEN 65
    WHEN coalesce(p_level, 1) >= 50 THEN 50
    WHEN coalesce(p_level, 1) >= 35 THEN 40
    WHEN coalesce(p_level, 1) >= 20 THEN 30
    WHEN coalesce(p_level, 1) >= 10 THEN 20
    WHEN coalesce(p_level, 1) >= 5 THEN 15
    ELSE 10
  END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_trg_cap_members()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_level INTEGER;
BEGIN
  SELECT coalesce(level, 1) INTO v_level FROM public.clan_progression WHERE clan_id = NEW.id;
  NEW.max_members := least(NEW.max_members, public.kyora_clan_max_members_for_level(coalesce(v_level, 1)));
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS trg_clan_cap_members ON public.clans;
CREATE TRIGGER trg_clan_cap_members
BEFORE INSERT OR UPDATE OF max_members ON public.clans
FOR EACH ROW EXECUTE FUNCTION public.kyora_clan_trg_cap_members();

CREATE OR REPLACE FUNCTION public.kyora_clan_trg_sync_kapasitas()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  UPDATE public.clans SET max_members = public.kyora_clan_max_members_for_level(NEW.level)
  WHERE id = NEW.clan_id;
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS trg_clan_sync_kapasitas ON public.clan_progression;
CREATE TRIGGER trg_clan_sync_kapasitas
AFTER INSERT OR UPDATE OF level ON public.clan_progression
FOR EACH ROW EXECUTE FUNCTION public.kyora_clan_trg_sync_kapasitas();

ALTER TABLE public.clans ALTER COLUMN max_members SET DEFAULT 10;
UPDATE public.clans c
SET max_members = public.kyora_clan_max_members_for_level(coalesce((SELECT p.level FROM public.clan_progression p WHERE p.clan_id = c.id), 1));

REVOKE ALL ON FUNCTION public.kyora_clan_do_kick(UUID, TEXT, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_kick(TEXT, UUID, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_kick_review(TEXT, UUID, UUID, BOOLEAN) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_disband(TEXT, UUID) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_do_kick(UUID, TEXT, TEXT, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_kick(TEXT, UUID, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_kick_review(TEXT, UUID, UUID, BOOLEAN) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_disband(TEXT, UUID) TO service_role;

-- Kuota peran: hanya leader, officer, member.
CREATE OR REPLACE FUNCTION public.kyora_clan_role_quota(p_level INTEGER, p_role TEXT)
RETURNS INTEGER LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE p_role
    WHEN 'leader' THEN 1
    WHEN 'officer' THEN 2 + greatest(0, coalesce(p_level, 1) / 5)
    WHEN 'member' THEN 2147483647
    ELSE 0
  END;
$$;

NOTIFY pgrst, 'reload schema';