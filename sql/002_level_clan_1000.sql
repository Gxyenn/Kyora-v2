-- Level clan mentok di 1000 (sebelumnya kolom dibatasi 100 dan fungsi XP berhenti di 250).
ALTER TABLE public.clan_progression DROP CONSTRAINT IF EXISTS clan_progression_level_check;
ALTER TABLE public.clan_progression ADD CONSTRAINT clan_progression_level_check CHECK (level BETWEEN 1 AND 1000);

CREATE OR REPLACE FUNCTION public.kyora_clan_level_for_xp(p_xp BIGINT)
RETURNS INTEGER
LANGUAGE plpgsql
IMMUTABLE
AS $$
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

-- Clan yang XP-nya sudah melewati batas lama ikut dinaikkan.
UPDATE public.clan_progression
   SET level = public.kyora_clan_level_for_xp(xp)
 WHERE level < public.kyora_clan_level_for_xp(xp);
