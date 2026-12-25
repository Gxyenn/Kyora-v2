-- Kyora · Clan · Gacha Clan disederhanakan menjadi 2 tingkat: Basic (C) & Epik Beranimasi (E),
-- dengan 100 Logo Basic, 50 Logo Epik Beranimasi, 30 Warna Basic, 20 Warna Epik Beranimasi,
-- serta refund duplikat tetap +20 Kyrstal ke Kas Clan. Aman dijalankan berulang.
SELECT pg_advisory_xact_lock(20270115);

-- Refund duplikat: selalu +20 Kyrstal ke Kas Clan.
CREATE OR REPLACE FUNCTION public.kyora_clan_gacha_refund(p_rarity TEXT)
RETURNS BIGINT
LANGUAGE sql IMMUTABLE AS $$
  SELECT 20::BIGINT;
$$;

-- Rarity gacha: hanya Basic ('C', 75%) dan Epik ('E', 25%). Pity Epik tiap 10 tarikan.
CREATE OR REPLACE FUNCTION public.kyora_clan_gacha_rarity(p_roll DOUBLE PRECISION, p_pity_leg INTEGER, p_pity_myth INTEGER)
RETURNS TEXT
LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
  IF coalesce(p_pity_leg, 0) >= 9 THEN RETURN 'E'; END IF;
  IF p_roll < 0.75 THEN RETURN 'C';
  ELSE RETURN 'E';
  END IF;
END;
$$;

-- Jaminan 10x pull: minimal 1 item Epik ('E').
CREATE OR REPLACE FUNCTION public.kyora_clan_gacha_guarantee(p_rarities TEXT[])
RETURNS TEXT[]
LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE
  v_out TEXT[] := p_rarities;
  v_has_epik BOOLEAN := false;
  v_r TEXT;
BEGIN
  FOREACH v_r IN ARRAY p_rarities LOOP
    IF v_r = 'E' THEN v_has_epik := true; END IF;
  END LOOP;
  IF NOT v_has_epik AND array_length(v_out, 1) >= 1 THEN
    v_out[1] := 'E';
  END IF;
  RETURN v_out;
END;
$$;

-- Nonaktifkan item gacha lama supaya kolam aktif bersih 100% hanya Basic & Epik baru.
UPDATE public.clan_gacha_items SET is_active = false;

-- 100 Logo Basic (emblem_b_001 .. emblem_b_100)
INSERT INTO public.clan_gacha_items (id, kind, name, description, rarity, color_hex, symbol, icon, weight, is_active)
SELECT
  format('emblem_b_%s', lpad(i::text, 3, '0')),
  'emblem',
  (ARRAY['Perisai','Roh','Bintang','Sabit','Pedang','Bara','Salib','Sayap','Kristal','Serigala','Katana','Singa'])[((i - 1) % 12) + 1]
    || ' ' ||
  (ARRAY['Fajar','Senja','Baja','Embun','Angin','Rimba','Samudra','Langit','Klasik'])[(((i - 1) / 12) % 9) + 1]
    || ' #' || i,
  'Logo Basic eksklusif gacha untuk identitas clan.',
  'C',
  (ARRAY['#60A5FA','#34D399','#94A3B8','#818CF8','#38BDF8','#FB7185','#2DD4BF','#FBBF24','#A78BFA','#F472B6'])[((i - 1) % 10) + 1],
  format('b_%s', lpad(i::text, 3, '0')),
  format('b_%s', lpad(i::text, 3, '0')),
  1,
  true
FROM generate_series(1, 100) AS s(i)
ON CONFLICT (id) DO UPDATE SET
  name = EXCLUDED.name, description = EXCLUDED.description, rarity = EXCLUDED.rarity,
  color_hex = EXCLUDED.color_hex, symbol = EXCLUDED.symbol, icon = EXCLUDED.icon,
  weight = EXCLUDED.weight, is_active = true;

-- 50 Logo Epik Beranimasi (emblem_e_001 .. emblem_e_050)
INSERT INTO public.clan_gacha_items (id, kind, name, description, rarity, color_hex, symbol, icon, weight, is_active)
SELECT
  format('emblem_e_%s', lpad(i::text, 3, '0')),
  'emblem',
  (ARRAY['Aurora','Naga Surgawi','Naga Api','Phoenix','Katana Bulan','Sayap Valkyrie','Mahkota Kaisar','Kristal Prisma','Serigala Alfa','Singa Surya'])[((i - 1) % 10) + 1]
    || ' ' ||
  (ARRAY['Astral','Kosmik','Abadi','Imperial','Mythos'])[(((i - 1) / 10) % 5) + 1]
    || ' #' || i,
  'Logo Epik beranimasi eksklusif gacha untuk seluruh anggota clan.',
  'E',
  (ARRAY['#7DF9FF','#00E5FF','#B06BFF','#F43F5E','#F59E0B','#EC4899','#7052E8','#22D3EE','#FB923C','#A855F7'])[((i - 1) % 10) + 1],
  format('e_%s', lpad(i::text, 3, '0')),
  format('e_%s', lpad(i::text, 3, '0')),
  1,
  true
FROM generate_series(1, 50) AS s(i)
ON CONFLICT (id) DO UPDATE SET
  name = EXCLUDED.name, description = EXCLUDED.description, rarity = EXCLUDED.rarity,
  color_hex = EXCLUDED.color_hex, symbol = EXCLUDED.symbol, icon = EXCLUDED.icon,
  weight = EXCLUDED.weight, is_active = true;

-- 30 Warna Basic (warna_b_001 .. warna_b_030)
INSERT INTO public.clan_gacha_items (id, kind, name, description, rarity, color_hex, symbol, icon, weight, is_active)
SELECT
  format('warna_b_%s', lpad(i::text, 3, '0')),
  'warna',
  'Warna Basic ' ||
  (ARRAY['Samudra','Zamrud','Baja','Indigo','Langit','Bara','Toska','Kobalt','Safir','Plum',
         'Batu','Koral','Limau','Jingga','Marun','Perak','Malam','Hutan','Pasir','Ceri',
         'Awan','Laguna','Rusia','Lila','Zaitun','Tembaga','Besi','Mint','Mawar','Denim'])[i],
  'Warna pita badge Basic untuk identitas clan.',
  'C',
  (ARRAY['#2563EB','#059669','#475569','#4F46E5','#0284C7','#DC2626','#0D9488','#1D4ED8','#1E40AF','#6D28D9',
         '#64748B','#E11D48','#65A30D','#EA580C','#991B1B','#94A3B8','#334155','#15803D','#B45309','#BE185D',
         '#0369A1','#0F766E','#4338CA','#7E22CE','#4D7C0F','#C2410C','#52525B','#10B981','#F43F5E','#3B82F6'])[i],
  'warna',
  'warna',
  1,
  true
FROM generate_series(1, 30) AS s(i)
ON CONFLICT (id) DO UPDATE SET
  name = EXCLUDED.name, description = EXCLUDED.description, rarity = EXCLUDED.rarity,
  color_hex = EXCLUDED.color_hex, symbol = EXCLUDED.symbol, icon = EXCLUDED.icon,
  weight = EXCLUDED.weight, is_active = true;

-- 20 Warna Epik Beranimasi (warna_e_001 .. warna_e_020)
INSERT INTO public.clan_gacha_items (id, kind, name, description, rarity, color_hex, symbol, icon, weight, is_active)
SELECT
  format('warna_e_%s', lpad(i::text, 3, '0')),
  'warna',
  'Warna Epik ' ||
  (ARRAY['Prismatik Cyan','Aurora Surgawi','Violet Kyora','Crimson Naga','Emas Kaisar',
         'Magenta Komet','Nebula Ungu','Sian Glasial','Obsidian Emas','Phoenix Api',
         'Royal Sapphire','Amethyst Pekat','Sakura Neon','Emerald Cahaya','Solar Flare',
         'Galaksi Biru','Ruby Bintang','Plasma Violet','Es Abadi','Mahkota Emas'])[i],
  'Warna pita badge Epik dengan efek kilau gradien beranimasi.',
  'E',
  (ARRAY['#00E5FF','#7DF9FF','#7052E8','#BE123C','#D97706',
         '#DB2777','#9333EA','#0891B2','#581C87','#F43F5E',
         '#1E40AF','#7E22CE','#EC4899','#10B981','#F59E0B',
         '#3B82F6','#E11D48','#A855F7','#06B6D4','#EAB308'])[i],
  'warna',
  'warna',
  1,
  true
FROM generate_series(1, 20) AS s(i)
ON CONFLICT (id) DO UPDATE SET
  name = EXCLUDED.name, description = EXCLUDED.description, rarity = EXCLUDED.rarity,
  color_hex = EXCLUDED.color_hex, symbol = EXCLUDED.symbol, icon = EXCLUDED.icon,
  weight = EXCLUDED.weight, is_active = true;

NOTIFY pgrst, 'reload schema';
