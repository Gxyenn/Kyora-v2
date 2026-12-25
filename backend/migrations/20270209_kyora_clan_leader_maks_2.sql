-- Kyora · Clan · Slot Leader dibatasi 2 per clan: 1 Pemilik + 1 Leader tambahan.
--
--  1. Trigger batas Leader (INSERT/UPDATE role) memakai batas 2, bukan 4.
--  2. kyora_clan_role_quota('leader') = 2, supaya /clan/:id/levels dan change_role selaras.
--  3. Clan yang sekarang punya lebih dari 2 Leader dirapikan: Pemilik dan Leader yang paling dulu
--     bergabung tetap Leader, sisanya diturunkan menjadi Vice.
--
-- Aman dijalankan berulang.
SELECT pg_advisory_xact_lock(20270209);

-- ------------------------------------------------ rapikan clan yang kelebihan ----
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
UPDATE public.clan_members m
SET role = 'vice'
FROM urut u
WHERE m.clan_id = u.clan_id AND m.user_id = u.user_id AND u.no > 2;

-- ------------------------------------------------------------ trigger batas ----
CREATE OR REPLACE FUNCTION public.kyora_clan_trg_batas_leader()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE
  v_jumlah INTEGER;
BEGIN
  IF NEW.role = 'leader' THEN
    SELECT count(*) INTO v_jumlah FROM public.clan_members
    WHERE clan_id = NEW.clan_id AND role = 'leader' AND user_id <> NEW.user_id;
    IF v_jumlah >= 2 THEN
      RAISE EXCEPTION 'Slot Leader clan sudah penuh (maks 2).' USING ERRCODE = '23514';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS trg_clan_batas_leader ON public.clan_members;
CREATE TRIGGER trg_clan_batas_leader
BEFORE INSERT OR UPDATE OF role ON public.clan_members
FOR EACH ROW EXECUTE FUNCTION public.kyora_clan_trg_batas_leader();

-- ---------------------------------------------------------- kuota per role ----
CREATE OR REPLACE FUNCTION public.kyora_clan_role_quota(p_level INTEGER, p_role TEXT)
RETURNS INTEGER LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE p_role
    WHEN 'leader'  THEN 2
    WHEN 'vice'    THEN 1 + least(greatest(coalesce(p_level, 1), 1), 1000) / 50
    WHEN 'admiral' THEN 1 + least(greatest(coalesce(p_level, 1), 1), 1000) / 10
    WHEN 'officer' THEN 2 + least(greatest(coalesce(p_level, 1), 1), 1000) / 5
    WHEN 'member'  THEN 2147483647
    ELSE 0
  END;
$$;

NOTIFY pgrst, 'reload schema';
