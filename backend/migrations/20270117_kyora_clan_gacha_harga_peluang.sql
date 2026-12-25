-- Kyora · Clan · Gacha: harga naik (500 / 1x, 5.000 / 10x), peluang makin kecil di tingkat tinggi,
-- refund duplikat disesuaikan. Aman dijalankan berulang.
SELECT pg_advisory_xact_lock(20270117);

ALTER TABLE public.clan_admin_settings ALTER COLUMN gacha_cost_single SET DEFAULT 500;
ALTER TABLE public.clan_admin_settings ALTER COLUMN gacha_cost_ten SET DEFAULT 5000;
UPDATE public.clan_admin_settings SET gacha_cost_single = 500, gacha_cost_ten = 5000 WHERE id = 1;

-- Peluang per tarikan: Basic 76% · Epik 18% · Legendaris 5% · Mythic 1%.
CREATE OR REPLACE FUNCTION public.kyora_clan_gacha_rarity(p_roll DOUBLE PRECISION, p_pity_leg INTEGER, p_pity_myth INTEGER)
RETURNS TEXT
LANGUAGE plpgsql STABLE AS $$
DECLARE
  v_pl INTEGER := 50;
  v_pm INTEGER := 100;
BEGIN
  BEGIN
    SELECT coalesce(pity_legendary, 50), coalesce(pity_mythic, 100) INTO v_pl, v_pm
    FROM public.clan_admin_settings WHERE id = 1;
  EXCEPTION WHEN OTHERS THEN
    v_pl := 50; v_pm := 100;
  END;
  v_pl := coalesce(v_pl, 50);
  v_pm := coalesce(v_pm, 100);
  IF coalesce(p_pity_myth, 0) >= v_pm - 1 THEN RETURN 'M'; END IF;
  IF coalesce(p_pity_leg, 0) >= v_pl - 1 THEN RETURN 'L'; END IF;
  IF p_roll < 0.01 THEN RETURN 'M';
  ELSIF p_roll < 0.06 THEN RETURN 'L';
  ELSIF p_roll < 0.24 THEN RETURN 'E';
  ELSE RETURN 'C';
  END IF;
END;
$$;

-- Refund duplikat: Basic +50 · Epik +100 · Legendaris +300 · Mythic +800.
CREATE OR REPLACE FUNCTION public.kyora_clan_gacha_refund(p_rarity TEXT)
RETURNS BIGINT
LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE p_rarity WHEN 'M' THEN 800::BIGINT WHEN 'L' THEN 300::BIGINT WHEN 'E' THEN 100::BIGINT ELSE 50::BIGINT END;
$$;

REVOKE ALL ON FUNCTION public.kyora_clan_gacha_rarity(DOUBLE PRECISION, INTEGER, INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_gacha_refund(TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_gacha_rarity(DOUBLE PRECISION, INTEGER, INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_gacha_refund(TEXT) TO service_role;

NOTIFY pgrst, 'reload schema';
