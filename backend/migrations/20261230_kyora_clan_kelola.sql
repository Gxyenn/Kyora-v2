-- Kyora · Clan · Fase 1: Kelola Clan & Member (kebijakan join, kuota role, notif transfer, indeks cari).
-- Aman dijalankan berulang. Tidak ada DROP/TRUNCATE/DELETE data pengguna.
SELECT pg_advisory_xact_lock(20261230);

-- ------------------------------------------------------- kebijakan join (join_policy) ----
-- Sumber kebenaran tetap `membership_type` (dipakai rute lama); `join_policy` disinkronkan
-- otomatis oleh trigger agar API dan UI bisa membaca nama yang sama dengan rencana fitur.
ALTER TABLE public.clans ADD COLUMN IF NOT EXISTS join_policy TEXT NOT NULL DEFAULT 'open';
DO $$ BEGIN
  ALTER TABLE public.clans ADD CONSTRAINT clans_join_policy_check
    CHECK (join_policy IN ('open', 'approval', 'invite'));
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

UPDATE public.clans
SET join_policy = CASE membership_type
  WHEN 'approval' THEN 'approval'
  WHEN 'invite_only' THEN 'invite'
  ELSE 'open'
END
WHERE join_policy IS DISTINCT FROM CASE membership_type
  WHEN 'approval' THEN 'approval'
  WHEN 'invite_only' THEN 'invite'
  ELSE 'open'
END;

CREATE OR REPLACE FUNCTION public.kyora_clan_sync_join_policy_trg()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.join_policy := CASE NEW.membership_type
    WHEN 'approval' THEN 'approval'
    WHEN 'invite_only' THEN 'invite'
    ELSE 'open'
  END;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_clan_sync_join_policy ON public.clans;
CREATE TRIGGER trg_clan_sync_join_policy
BEFORE INSERT OR UPDATE OF membership_type ON public.clans
FOR EACH ROW EXECUTE FUNCTION public.kyora_clan_sync_join_policy_trg();

-- ---------------------------------------------------------------- kuota role per level ----
-- vice = 1, admiral = 1 + level/10, officer = 2 + level/5, leader = 1, member = tanpa batas.
CREATE OR REPLACE FUNCTION public.kyora_clan_role_quota(p_level INTEGER, p_role TEXT)
RETURNS INTEGER
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT CASE p_role
    WHEN 'leader' THEN 1
    WHEN 'vice' THEN 1
    WHEN 'admiral' THEN 1 + greatest(coalesce(p_level, 1), 1) / 10
    WHEN 'officer' THEN 2 + greatest(coalesce(p_level, 1), 1) / 5
    WHEN 'member' THEN 2147483647
    ELSE 0
  END;
$$;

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
  v_level INTEGER;
  v_quota INTEGER;
  v_terisi INTEGER;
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

  IF v_target_role <> p_new_role THEN
    SELECT coalesce(level, 1) INTO v_level FROM public.clan_progression WHERE clan_id = p_clan_id;
    v_level := coalesce(v_level, 1);
    v_quota := public.kyora_clan_role_quota(v_level, p_new_role);
    SELECT count(*) INTO v_terisi
    FROM public.clan_members
    WHERE clan_id = p_clan_id AND role = p_new_role AND user_id <> p_target_id;
    IF v_terisi >= v_quota THEN
      RETURN jsonb_build_object('ok', false, 'status', 409,
        'error', format('Kuota role %s untuk clan Level %s sudah penuh (%s/%s).', p_new_role, v_level, v_terisi, v_quota));
    END IF;
  END IF;

  UPDATE public.clan_members SET role = p_new_role WHERE clan_id = p_clan_id AND user_id = p_target_id;

  INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata)
  VALUES (p_clan_id, p_actor, 'role_changed', p_target_id,
    format('Mengubah role %s menjadi %s.', v_target_role, p_new_role),
    jsonb_build_object('old_role', v_target_role, 'new_role', p_new_role));

  RETURN jsonb_build_object('ok', true, 'user_id', p_target_id, 'role', p_new_role);
END;
$$;

-- ------------------------------------------------------------------ notifikasi clan ----
CREATE TABLE IF NOT EXISTS public.clan_notifications (
  id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id    TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  clan_id    UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  type       TEXT NOT NULL CHECK (type ~ '^[a-z_]{3,40}$'),
  title      TEXT NOT NULL CHECK (char_length(btrim(title)) BETWEEN 1 AND 120),
  body       TEXT NOT NULL DEFAULT '' CHECK (char_length(body) <= 500),
  metadata   JSONB NOT NULL DEFAULT '{}'::jsonb,
  read_at    TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS clan_notifications_user_idx
  ON public.clan_notifications (user_id, read_at NULLS FIRST, created_at DESC, id DESC);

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
  v_clan_name TEXT;
BEGIN
  IF p_actor = p_target_id THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Tidak bisa transfer kepemimpinan ke diri sendiri.');
  END IF;

  SELECT name INTO v_clan_name FROM public.clans WHERE id = p_clan_id AND status = 'active' FOR UPDATE;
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

  INSERT INTO public.clan_notifications (user_id, clan_id, type, title, body, metadata)
  VALUES (
    p_target_id, p_clan_id, 'leader_transfer',
    'Kamu menjadi Leader clan',
    format('Kamu sekarang menjadi Leader clan %s.', v_clan_name),
    jsonb_build_object('previous_leader_id', p_actor, 'clan_name', v_clan_name)
  );

  INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata)
  VALUES (p_clan_id, p_actor, 'leader_transferred', p_target_id,
    format('Memindahkan kepemimpinan kepada %s.', p_target_id),
    jsonb_build_object('previous_leader_id', p_actor, 'new_leader_id', p_target_id));

  RETURN jsonb_build_object('ok', true, 'new_leader_id', p_target_id, 'previous_leader_role', 'vice');
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_mark_notifications_read(p_actor TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE v_count INTEGER;
BEGIN
  UPDATE public.clan_notifications SET read_at = now()
  WHERE user_id = p_actor AND read_at IS NULL;
  GET DIAGNOSTICS v_count = ROW_COUNT;
  RETURN jsonb_build_object('ok', true, 'updated', v_count);
END;
$$;

-- ------------------------------------------------------------------- indeks pencarian ----
CREATE INDEX IF NOT EXISTS clans_name_lower_idx ON public.clans (lower(name));
CREATE INDEX IF NOT EXISTS clans_tag_upper_idx ON public.clans (upper(tag));
CREATE INDEX IF NOT EXISTS clans_active_join_idx ON public.clans (status, membership_type, created_at DESC);
CREATE INDEX IF NOT EXISTS clan_members_clan_role_idx ON public.clan_members (clan_id, role);

-- -------------------------------------------------------------------- RLS & grant ----
ALTER TABLE public.clan_notifications ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.clan_notifications FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_notifications TO service_role;

REVOKE ALL ON FUNCTION public.kyora_clan_role_quota(INTEGER, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_role_quota(INTEGER, TEXT) TO service_role;
REVOKE ALL ON FUNCTION public.kyora_clan_change_role(TEXT, UUID, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_change_role(TEXT, UUID, TEXT, TEXT) TO service_role;
REVOKE ALL ON FUNCTION public.kyora_clan_transfer_leader(TEXT, UUID, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_transfer_leader(TEXT, UUID, TEXT) TO service_role;
REVOKE ALL ON FUNCTION public.kyora_clan_mark_notifications_read(TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_mark_notifications_read(TEXT) TO service_role;

NOTIFY pgrst, 'reload schema';
