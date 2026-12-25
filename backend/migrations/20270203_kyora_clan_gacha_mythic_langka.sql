-- Kyora · Clan · Gacha: Mythic (tingkat tertinggi) dibuat sangat sulit didapat.
--   Peluang tarikan : Mythic 0,02% · Legendaris 5% · Epik 18% · Basic 76,98%
--   Pity Mythic     : 1000 tarikan (batas maksimum yang diizinkan tabel pengaturan)
-- Peluang tidak lagi ditampilkan di aplikasi. Aman dijalankan berulang.
SELECT pg_advisory_xact_lock(20270203);

ALTER TABLE public.clan_admin_settings ALTER COLUMN pity_mythic SET DEFAULT 1000;
UPDATE public.clan_admin_settings SET pity_mythic = 1000 WHERE id = 1 AND pity_mythic < 1000;

CREATE OR REPLACE FUNCTION public.kyora_clan_gacha_rarity(p_roll DOUBLE PRECISION, p_pity_leg INTEGER, p_pity_myth INTEGER)
RETURNS TEXT
LANGUAGE plpgsql STABLE AS $$
DECLARE
  v_pl INTEGER := 50;
  v_pm INTEGER := 1000;
BEGIN
  BEGIN
    SELECT coalesce(pity_legendary, 50), coalesce(pity_mythic, 1000) INTO v_pl, v_pm
    FROM public.clan_admin_settings WHERE id = 1;
  EXCEPTION WHEN OTHERS THEN
    v_pl := 50; v_pm := 1000;
  END;
  v_pl := coalesce(v_pl, 50);
  v_pm := coalesce(v_pm, 1000);
  IF coalesce(p_pity_myth, 0) >= v_pm - 1 THEN RETURN 'M'; END IF;
  IF coalesce(p_pity_leg, 0) >= v_pl - 1 THEN RETURN 'L'; END IF;
  IF p_roll < 0.0002 THEN RETURN 'M';
  ELSIF p_roll < 0.0502 THEN RETURN 'L';
  ELSIF p_roll < 0.2302 THEN RETURN 'E';
  ELSE RETURN 'C';
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.kyora_clan_gacha_rarity(DOUBLE PRECISION, INTEGER, INTEGER) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_gacha_rarity(DOUBLE PRECISION, INTEGER, INTEGER) TO service_role;

NOTIFY pgrst, 'reload schema';
