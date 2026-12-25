-- Kyora · Legendaris makin langka di gacha clan: 1% -> 0,3%, jaminan 200 -> 500 tarikan.
UPDATE public.clan_admin_settings SET pity_legendary = 500 WHERE id = 1;

CREATE OR REPLACE FUNCTION public.kyora_clan_gacha_rarity(p_roll DOUBLE PRECISION, p_pity_leg INTEGER, p_pity_myth INTEGER)
RETURNS TEXT
LANGUAGE plpgsql STABLE AS $$
DECLARE
  v_pl INTEGER;
BEGIN
  SELECT pity_legendary INTO v_pl FROM public.clan_admin_settings WHERE id = 1;
  IF coalesce(p_pity_leg, 0) >= coalesce(v_pl, 500) - 1 THEN RETURN 'L'; END IF;
  IF p_roll < 0.003 THEN RETURN 'L';
  ELSIF p_roll < 0.093 THEN RETURN 'E';
  ELSE RETURN 'C';
  END IF;
END;
$$;

NOTIFY pgrst, 'reload schema';
