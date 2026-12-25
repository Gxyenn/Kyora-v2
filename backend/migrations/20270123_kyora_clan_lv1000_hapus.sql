-- Kyora · Clan · Level Maksimal 1000, Kapasitas Anggota Bertahap per Level, & Fitur Hapus/Bubarkan Clan.
--  1. Level maksimal clan dinaikkan dari 250 ke 1000 (CHECK constraint clan_progression & clans diperluas).
--  2. Kapasitas maksimal anggota otomatis mengikuti level clan: kecil di level awal (10 anggota),
--     bertambah +1 setiap kenaikan 5 level hingga 210 anggota di Lv.1000.
--  3. Fitur Hapus / Bubarkan Clan diaktifkan kembali khusus untuk Leader.
-- Aman dijalankan berulang.
SELECT pg_advisory_xact_lock(20270123);

-- ----------------------------------------- perluas CHECK constraint level & max_members ----
DO $$
DECLARE
  r RECORD;
BEGIN
  FOR r IN
    SELECT c.conname
    FROM pg_constraint c
    JOIN pg_class t ON t.oid = c.conrelid
    JOIN pg_namespace n ON n.oid = t.relnamespace
    WHERE n.nspname = 'public'
      AND t.relname = 'clan_progression'
      AND c.contype = 'c'
      AND pg_get_constraintdef(c.oid) ILIKE '%level%'
  LOOP
    EXECUTE format('ALTER TABLE public.clan_progression DROP CONSTRAINT IF EXISTS %I', r.conname);
  END LOOP;

  FOR r IN
    SELECT c.conname
    FROM pg_constraint c
    JOIN pg_class t ON t.oid = c.conrelid
    JOIN pg_namespace n ON n.oid = t.relnamespace
    WHERE n.nspname = 'public'
      AND t.relname = 'clans'
      AND c.contype = 'c'
      AND pg_get_constraintdef(c.oid) ILIKE '%max_members%'
  LOOP
    EXECUTE format('ALTER TABLE public.clans DROP CONSTRAINT IF EXISTS %I', r.conname);
  END LOOP;
END $$;

ALTER TABLE public.clan_progression
  ADD CONSTRAINT clan_progression_level_1000_chk CHECK (level BETWEEN 1 AND 1000);

ALTER TABLE public.clans
  ADD CONSTRAINT clans_max_members_500_chk CHECK (max_members BETWEEN 1 AND 500);

-- --------------------------------------------------------- kurva level hingga 1000 ----
CREATE OR REPLACE FUNCTION public.kyora_clan_level_for_xp(p_xp BIGINT)
RETURNS INTEGER LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE
  v_lvl INTEGER := 1;
  v_xp BIGINT := greatest(coalesce(p_xp, 0), 0);
BEGIN
  WHILE v_lvl < 1000 AND v_xp >= (500::BIGINT * v_lvl * (v_lvl + 1)) LOOP
    v_lvl := v_lvl + 1;
  END LOOP;
  RETURN v_lvl;
END;
$$;

-- --------------------------------------------------- kapasitas anggota per level (1..1000) ----
-- Level kecil kapasitas kecil (10 di Lv.1–4), naik +1 setiap 5 level hingga 210 di Lv.1000.
CREATE OR REPLACE FUNCTION public.kyora_clan_max_members_for_level(p_level INTEGER)
RETURNS INTEGER LANGUAGE sql IMMUTABLE AS $$
  SELECT 10 + (least(greatest(coalesce(p_level, 1), 1), 1000) / 5);
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_trg_cap_members()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_level INTEGER;
BEGIN
  SELECT coalesce(level, 1) INTO v_level FROM public.clan_progression WHERE clan_id = NEW.id;
  NEW.max_members := public.kyora_clan_max_members_for_level(coalesce(v_level, 1));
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

-- Sinkronkan ulang level clan (jika XP sudah melewati batas 250 lama) dan kapasitas anggota.
UPDATE public.clan_progression
SET level = public.kyora_clan_level_for_xp(xp)
WHERE level <> public.kyora_clan_level_for_xp(xp);

ALTER TABLE public.clans ALTER COLUMN max_members SET DEFAULT 10;
UPDATE public.clans c
SET max_members = public.kyora_clan_max_members_for_level(
  coalesce((SELECT p.level FROM public.clan_progression p WHERE p.clan_id = c.id), 1)
);

-- --------------------------------------------------- aktifkan kembali Hapus / Bubarkan Clan ----
INSERT INTO public.clan_role_permissions (role, permission)
VALUES ('leader', 'disband_clan')
ON CONFLICT (role, permission) DO NOTHING;

CREATE OR REPLACE FUNCTION public.kyora_clan_disband(p_actor TEXT, p_clan_id UUID)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_actor_role TEXT;
BEGIN
  PERFORM 1 FROM public.clans WHERE id = p_clan_id AND status = 'active' FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  SELECT role INTO v_actor_role
  FROM public.clan_members
  WHERE clan_id = p_clan_id AND user_id = p_actor
  FOR UPDATE;

  IF v_actor_role IS DISTINCT FROM 'leader' THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Hanya Leader yang bisa menghapus clan.');
  END IF;

  UPDATE public.clans
  SET status = 'disbanded', disbanded_at = now(), updated_at = now()
  WHERE id = p_clan_id;

  UPDATE public.clan_join_requests
  SET status = 'cancelled', decided_at = now()
  WHERE clan_id = p_clan_id AND status = 'pending';

  UPDATE public.clan_invites
  SET status = 'cancelled', responded_at = now()
  WHERE clan_id = p_clan_id AND status = 'pending';

  UPDATE public.clan_kick_requests
  SET status = 'rejected', decided_by = p_actor, decided_at = now()
  WHERE clan_id = p_clan_id AND status = 'pending';

  DELETE FROM public.clan_members WHERE clan_id = p_clan_id;

  INSERT INTO public.clan_activity (clan_id, actor_id, action_type, summary, metadata, category)
  VALUES (p_clan_id, p_actor, 'clan_disbanded', 'Clan dihapus oleh Leader.', '{}'::jsonb, 'settings');

  RETURN jsonb_build_object('ok', true, 'clan_id', p_clan_id, 'status', 'disbanded');
END;
$$;

REVOKE ALL ON FUNCTION public.kyora_clan_level_for_xp(BIGINT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_max_members_for_level(INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_disband(TEXT, UUID) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_level_for_xp(BIGINT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_max_members_for_level(INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_disband(TEXT, UUID) TO service_role;

NOTIFY pgrst, 'reload schema';
