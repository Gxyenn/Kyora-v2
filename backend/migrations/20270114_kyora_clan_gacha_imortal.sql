-- Kyora · Clan · Tingkat Imortal (I) + tambahan emblem eksklusif (Serigala, Katana, Singa,
-- Phoenix, Naga Surgawi, Aurora Imortal) & warna eksklusif Imortal. Aman dijalankan berulang.
SELECT pg_advisory_xact_lock(20270114);

ALTER TABLE public.clan_gacha_items DROP CONSTRAINT IF EXISTS clan_gacha_items_rarity_check;
ALTER TABLE public.clan_gacha_items ADD CONSTRAINT clan_gacha_items_rarity_check
  CHECK (rarity IN ('C', 'R', 'E', 'L', 'M', 'I'));

ALTER TABLE public.clan_gacha_history DROP CONSTRAINT IF EXISTS clan_gacha_history_rarity_check;
ALTER TABLE public.clan_gacha_history ADD CONSTRAINT clan_gacha_history_rarity_check
  CHECK (rarity IN ('C', 'R', 'E', 'L', 'M', 'I'));

CREATE OR REPLACE FUNCTION public.kyora_clan_gacha_refund(p_rarity TEXT)
RETURNS BIGINT
LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE p_rarity
    WHEN 'C' THEN 10::BIGINT
    WHEN 'R' THEN 25::BIGINT
    WHEN 'E' THEN 60::BIGINT
    WHEN 'L' THEN 150::BIGINT
    WHEN 'M' THEN 400::BIGINT
    WHEN 'I' THEN 800::BIGINT
    ELSE 0::BIGINT
  END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_gacha_rarity(p_roll DOUBLE PRECISION, p_pity_leg INTEGER, p_pity_myth INTEGER)
RETURNS TEXT
LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
  IF coalesce(p_pity_myth, 0) >= 99 THEN RETURN 'M'; END IF;
  IF coalesce(p_pity_leg, 0) >= 49 THEN RETURN 'L'; END IF;
  IF p_roll < 0.59 THEN RETURN 'C';
  ELSIF p_roll < 0.84 THEN RETURN 'R';
  ELSIF p_roll < 0.945 THEN RETURN 'E';
  ELSIF p_roll < 0.985 THEN RETURN 'L';
  ELSIF p_roll < 0.996 THEN RETURN 'M';
  ELSE RETURN 'I';
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_gacha_guarantee(p_rarities TEXT[])
RETURNS TEXT[]
LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE
  v_out TEXT[] := p_rarities;
  v_has_rare BOOLEAN := false;
  v_r TEXT;
BEGIN
  FOREACH v_r IN ARRAY p_rarities LOOP
    IF v_r IN ('R','E','L','M','I') THEN v_has_rare := true; END IF;
  END LOOP;
  IF NOT v_has_rare AND array_length(v_out, 1) >= 1 THEN
    v_out[1] := 'R';
  END IF;
  RETURN v_out;
END;
$$;

INSERT INTO public.clan_gacha_items (id, kind, name, description, rarity, color_hex, symbol, icon, weight, is_active) VALUES
  ('emblem_r_5', 'emblem', 'Serigala Perak',        'Crest serigala pemburu malam penuh presisi.',       'R', '#60A5FA', 'serigala',       'serigala',       1, true),
  ('emblem_e_5', 'emblem', 'Katana Bulan Merah',    'Dua bilah katana bersilang di depan bulan darah.',  'E', '#F43F5E', 'katana',         'katana',         1, true),
  ('emblem_l_4', 'emblem', 'Singa Kerajaan',        'Surai singa emas lambang kekuasaan tertinggi.',     'L', '#F59E0B', 'singa',          'singa',          1, true),
  ('emblem_m_3', 'emblem', 'Phoenix Abadi',         'Kobaran api burung phoenix beranimasi menyala.',    'M', '#FB7185', 'phoenix',        'phoenix',        1, true),
  ('emblem_i_1', 'emblem', 'Aurora Imortal',        'Sayap kristal & halo prismatik berputar abadi.',    'I', '#7DF9FF', 'imortal_aurora', 'imortal_aurora', 1, true),
  ('emblem_i_2', 'emblem', 'Naga Surgawi Imortal',  'Naga surgawi cyan-emas dengan cincin bintang.',     'I', '#00E5FF', 'imortal_naga',   'imortal_naga',   1, true),
  ('warna_i_1',  'warna',  'Prismatik Imortal',     'Pita warna prismatik cyan-violet beranimasi.',      'I', '#00E5FF', 'warna',          'warna',          1, true),
  ('warna_i_2',  'warna',  'Celestial Cyan',        'Pita warna cahaya langit abadi beranimasi.',        'I', '#7DF9FF', 'warna',          'warna',          1, true)
ON CONFLICT (id) DO UPDATE SET
  name = EXCLUDED.name,
  description = EXCLUDED.description,
  rarity = EXCLUDED.rarity,
  color_hex = EXCLUDED.color_hex,
  symbol = EXCLUDED.symbol,
  icon = EXCLUDED.icon,
  weight = EXCLUDED.weight,
  is_active = EXCLUDED.is_active;

NOTIFY pgrst, 'reload schema';
