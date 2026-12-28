-- Kyora · Clan · Kuota jabatan tetap: Leader 1, Vice Leader 10, Admiral 15, Officer 20.
--
--  1. kyora_clan_role_quota tidak lagi naik mengikuti level clan.
--  2. Trigger batas Leader memakai batas 1 (hanya Pemilik); Leader berpindah
--     lewat transfer kepemimpinan, bukan diangkat sebagai Leader tambahan.
--  3. Clan yang sekarang kelebihan jabatan dirapikan otomatis: Pemilik tetap
--     Leader, Leader lain turun menjadi Vice Leader. Bila Vice/Admiral/Officer
--     ikut kelebihan kuota, yang paling akhir bergabung turun satu tingkat,
--     berjenjang sampai Member. Yang baru diturunkan diprioritaskan tetap di
--     tingkat barunya.
--  4. Transfer kepemimpinan: Pemilik lama turun ke tingkat tertinggi di bawah
--     Leader yang kuotanya belum penuh (Vice, lalu Admiral, Officer, Member).
--
-- Aman dijalankan berulang.
SELECT pg_advisory_xact_lock(20270214);

-- ---------------------------------------------------------- kuota per role ----
CREATE OR REPLACE FUNCTION public.kyora_clan_role_quota(p_level INTEGER, p_role TEXT)
RETURNS INTEGER LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE p_role
    WHEN 'leader'  THEN 1
    WHEN 'vice'    THEN 10
    WHEN 'admiral' THEN 15
    WHEN 'officer' THEN 20
    WHEN 'member'  THEN 2147483647
    ELSE 0
  END;
$$;

-- ------------------------------------------------ rapikan clan yang kelebihan ----
DROP TABLE IF EXISTS _kyora_turun_leader;
CREATE TEMP TABLE _kyora_turun_leader AS
WITH urut AS (
  SELECT m.clan_id, m.user_id,
         row_number() OVER (
           PARTITION BY m.clan_id
           ORDER BY (m.user_id = c.owner_id) DESC, m.joined_at ASC, m.user_id ASC
         ) AS no
  FROM public.clan_members m
  JOIN public.clans c ON c.id = m.clan_id
  WHERE m.role = 'leader'
)
SELECT clan_id, user_id FROM urut WHERE no > 1;

UPDATE public.clan_members m
SET role = 'vice'
FROM _kyora_turun_leader t
WHERE m.clan_id = t.clan_id AND m.user_id = t.user_id;

DROP TABLE IF EXISTS _kyora_turun_vice;
CREATE TEMP TABLE _kyora_turun_vice AS
WITH urut AS (
  SELECT m.clan_id, m.user_id,
         row_number() OVER (
           PARTITION BY m.clan_id
           ORDER BY (t.user_id IS NOT NULL) DESC, m.joined_at ASC, m.user_id ASC
         ) AS no
  FROM public.clan_members m
  LEFT JOIN _kyora_turun_leader t
    ON t.clan_id = m.clan_id AND t.user_id = m.user_id
  WHERE m.role = 'vice'
)
SELECT clan_id, user_id FROM urut
WHERE no > public.kyora_clan_role_quota(1, 'vice');

UPDATE public.clan_members m
SET role = 'admiral'
FROM _kyora_turun_vice t
WHERE m.clan_id = t.clan_id AND m.user_id = t.user_id;

DROP TABLE IF EXISTS _kyora_turun_admiral;
CREATE TEMP TABLE _kyora_turun_admiral AS
WITH urut AS (
  SELECT m.clan_id, m.user_id,
         row_number() OVER (
           PARTITION BY m.clan_id
           ORDER BY (t.user_id IS NOT NULL) DESC, m.joined_at ASC, m.user_id ASC
         ) AS no
  FROM public.clan_members m
  LEFT JOIN _kyora_turun_vice t
    ON t.clan_id = m.clan_id AND t.user_id = m.user_id
  WHERE m.role = 'admiral'
)
SELECT clan_id, user_id FROM urut
WHERE no > public.kyora_clan_role_quota(1, 'admiral');

UPDATE public.clan_members m
SET role = 'officer'
FROM _kyora_turun_admiral t
WHERE m.clan_id = t.clan_id AND m.user_id = t.user_id;

DROP TABLE IF EXISTS _kyora_turun_officer;
CREATE TEMP TABLE _kyora_turun_officer AS
WITH urut AS (
  SELECT m.clan_id, m.user_id,
         row_number() OVER (
           PARTITION BY m.clan_id
           ORDER BY (t.user_id IS NOT NULL) DESC, m.joined_at ASC, m.user_id ASC
         ) AS no
  FROM public.clan_members m
  LEFT JOIN _kyora_turun_admiral t
    ON t.clan_id = m.clan_id AND t.user_id = m.user_id
  WHERE m.role = 'officer'
)
SELECT clan_id, user_id FROM urut
WHERE no > public.kyora_clan_role_quota(1, 'officer');

UPDATE public.clan_members m
SET role = 'member'
FROM _kyora_turun_officer t
WHERE m.clan_id = t.clan_id AND m.user_id = t.user_id;

DROP TABLE _kyora_turun_leader, _kyora_turun_vice, _kyora_turun_admiral, _kyora_turun_officer;

-- ------------------------------------------------------------ trigger batas ----
CREATE OR REPLACE FUNCTION public.kyora_clan_trg_batas_leader()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE
  v_jumlah INTEGER;
BEGIN
  IF NEW.role = 'leader' THEN
    SELECT count(*) INTO v_jumlah FROM public.clan_members
    WHERE clan_id = NEW.clan_id AND role = 'leader' AND user_id <> NEW.user_id;
    IF v_jumlah >= 1 THEN
      RAISE EXCEPTION 'Slot Leader clan sudah penuh (maks 1).' USING ERRCODE = '23514';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS trg_clan_batas_leader ON public.clan_members;
CREATE TRIGGER trg_clan_batas_leader
BEFORE INSERT OR UPDATE OF role ON public.clan_members
FOR EACH ROW EXECUTE FUNCTION public.kyora_clan_trg_batas_leader();

-- ----------------------------------------------------------- transfer kepemimpinan ----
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
  v_clan public.clans%ROWTYPE;
  v_role TEXT;
  v_role_baru TEXT;
BEGIN
  IF p_actor = p_target_id THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Tidak bisa transfer kepemimpinan ke diri sendiri.');
  END IF;

  SELECT * INTO v_clan FROM public.clans WHERE id = p_clan_id AND status = 'active' FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;
  IF v_clan.owner_id IS DISTINCT FROM p_actor
     OR NOT public.kyora_clan_has_perm('leader', 'transfer_leader') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Hanya Pemilik clan yang bisa mentransfer kepemimpinan.');
  END IF;

  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_target_id FOR UPDATE;
  IF v_role IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Calon Leader bukan anggota clan ini.');
  END IF;

  -- Pemilik lama turun ke tingkat tertinggi di bawah Leader yang kuotanya
  -- belum penuh. Calon yang naik jadi Leader tidak dihitung, karena slot
  -- jabatan lamanya kosong.
  SELECT CASE
    WHEN (SELECT count(*) FROM public.clan_members
          WHERE clan_id = p_clan_id AND role = 'vice'
            AND user_id NOT IN (p_actor, p_target_id))
         < public.kyora_clan_role_quota(1, 'vice') THEN 'vice'
    WHEN (SELECT count(*) FROM public.clan_members
          WHERE clan_id = p_clan_id AND role = 'admiral'
            AND user_id NOT IN (p_actor, p_target_id))
         < public.kyora_clan_role_quota(1, 'admiral') THEN 'admiral'
    WHEN (SELECT count(*) FROM public.clan_members
          WHERE clan_id = p_clan_id AND role = 'officer'
            AND user_id NOT IN (p_actor, p_target_id))
         < public.kyora_clan_role_quota(1, 'officer') THEN 'officer'
    ELSE 'member'
  END INTO v_role_baru;

  UPDATE public.clan_members SET role = v_role_baru WHERE clan_id = p_clan_id AND user_id = p_actor;
  UPDATE public.clan_members SET role = 'leader' WHERE clan_id = p_clan_id AND user_id = p_target_id;
  UPDATE public.clans SET owner_id = p_target_id, updated_at = now() WHERE id = p_clan_id;

  INSERT INTO public.clan_notifications (user_id, clan_id, type, title, body, metadata)
  VALUES (
    p_target_id, p_clan_id, 'leader_transfer',
    'Kamu menjadi Leader clan',
    format('Kamu sekarang menjadi Pemilik clan %s.', v_clan.name),
    jsonb_build_object('previous_leader_id', p_actor, 'clan_name', v_clan.name)
  );

  INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata)
  VALUES (p_clan_id, p_actor, 'leader_transferred', p_target_id,
    format('Memindahkan kepemimpinan kepada %s.', p_target_id),
    jsonb_build_object('previous_leader_id', p_actor, 'new_leader_id', p_target_id));

  RETURN jsonb_build_object('ok', true, 'new_leader_id', p_target_id, 'previous_leader_role', v_role_baru);
END;
$$;

REVOKE ALL ON FUNCTION public.kyora_clan_transfer_leader(TEXT, UUID, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_transfer_leader(TEXT, UUID, TEXT) TO service_role;

NOTIFY pgrst, 'reload schema';
