-- Kyora · Clan · (1) Perbaikan fungsi Leaderboard Clan agar tidak bergantung pada fungsi lain,
-- (2) Gacha Clan tingkat Legendaris (L) & Mythic (M) dengan Warna beranimasi mewah + Logo baru.
-- Basic (C) & Epik (E) tidak diubah. Aman dijalankan berulang.
SELECT pg_advisory_xact_lock(20270116);

-- ------------------------------------------------------------------ Leaderboard Clan ----
-- Versi mandiri: tidak memanggil kyora_clan_level_for_xp (penyebab "Fitur ini belum siap di
-- server" bila fungsi/kolom itu belum ada). Level periodik memakai level clan saat ini.
CREATE OR REPLACE FUNCTION public.kyora_clan_leaderboard(
  p_metric TEXT DEFAULT 'xp',
  p_period TEXT DEFAULT 'all',
  p_limit INTEGER DEFAULT 20,
  p_offset INTEGER DEFAULT 0
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_metric TEXT := CASE WHEN p_metric IN ('xp', 'level', 'activity') THEN p_metric ELSE 'xp' END;
  v_period TEXT := CASE WHEN p_period IN ('weekly', 'monthly', 'all') THEN p_period ELSE 'all' END;
  v_limit INTEGER := least(greatest(coalesce(p_limit, 20), 1), 50);
  v_offset INTEGER := greatest(coalesce(p_offset, 0), 0);
  v_since TIMESTAMPTZ := CASE
    WHEN v_period = 'weekly'  THEN now() - interval '7 days'
    WHEN v_period = 'monthly' THEN now() - interval '30 days'
    ELSE '-infinity'::timestamptz
  END;
  v_items JSONB;
  v_total INTEGER;
BEGIN
  SELECT count(*) INTO v_total FROM public.clans WHERE status = 'active';

  WITH skor AS (
    SELECT
      c.id AS clan_id,
      c.name,
      c.tag,
      c.logo_url,
      c.membership_type,
      coalesce(p.level, 1) AS level,
      coalesce(p.xp, 0)::BIGINT AS total_xp,
      (SELECT count(*) FROM public.clan_members m WHERE m.clan_id = c.id)::INTEGER AS member_count,
      per.period_xp,
      per.period_activity,
      CASE
        WHEN v_metric = 'level' THEN coalesce(p.level, 1)::BIGINT
        WHEN v_metric = 'xp' AND v_period = 'all' THEN coalesce(p.xp, 0)::BIGINT
        WHEN v_metric = 'xp' THEN per.period_xp
        ELSE per.period_activity
      END AS score
    FROM public.clans c
    LEFT JOIN public.clan_progression p ON p.clan_id = c.id
    CROSS JOIN LATERAL (
      SELECT
        (coalesce((SELECT sum(l.amount * 10) FROM public.clan_wallet_ledger l
                   WHERE l.clan_id = c.id AND l.tx_type = 'donation' AND l.created_at >= v_since), 0)
         + coalesce((SELECT sum(d.reward_xp) FROM public.clan_daily_claims d
                   WHERE d.clan_id = c.id AND d.created_at >= v_since), 0))::BIGINT AS period_xp,
        ((SELECT count(*) FROM public.clan_wallet_ledger l
            WHERE l.clan_id = c.id AND l.tx_type = 'donation' AND l.created_at >= v_since)
         + (SELECT count(*) FROM public.clan_daily_claims d
            WHERE d.clan_id = c.id AND d.created_at >= v_since))::BIGINT AS period_activity
    ) per
    WHERE c.status = 'active'
  ),
  ranked AS (
    SELECT
      row_number() OVER (ORDER BY score DESC, level DESC, total_xp DESC, clan_id ASC)::INTEGER AS rank,
      *
    FROM skor
  )
  SELECT coalesce(jsonb_agg(row_to_json(r)), '[]'::jsonb) INTO v_items
  FROM (
    SELECT * FROM ranked ORDER BY rank ASC LIMIT v_limit OFFSET v_offset
  ) r;

  RETURN jsonb_build_object(
    'ok', true, 'metric', v_metric, 'period', v_period,
    'total', v_total, 'limit', v_limit, 'offset', v_offset, 'items', v_items
  );
END;
$$;

REVOKE ALL ON FUNCTION public.kyora_clan_leaderboard(TEXT, TEXT, INTEGER, INTEGER) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_leaderboard(TEXT, TEXT, INTEGER, INTEGER) TO service_role;

-- ------------------------------------------------------------ Gacha: aturan 4 tingkat ----
-- Peluang per tarikan: Basic 60% · Epik 28% · Legendaris 9% · Mythic 3%.
-- Pity: Legendaris dijamin pada tarikan ke-N (pity_legendary), Mythic pada tarikan ke-N (pity_mythic).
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
  IF p_roll < 0.03 THEN RETURN 'M';
  ELSIF p_roll < 0.12 THEN RETURN 'L';
  ELSIF p_roll < 0.40 THEN RETURN 'E';
  ELSE RETURN 'C';
  END IF;
END;
$$;

-- Jaminan 10x: minimal 1 item Epik atau lebih tinggi.
CREATE OR REPLACE FUNCTION public.kyora_clan_gacha_guarantee(p_rarities TEXT[])
RETURNS TEXT[]
LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE
  v_out TEXT[] := p_rarities;
  v_ok BOOLEAN := false;
  v_r TEXT;
BEGIN
  FOREACH v_r IN ARRAY p_rarities LOOP
    IF v_r IN ('E', 'L', 'M') THEN v_ok := true; END IF;
  END LOOP;
  IF NOT v_ok AND array_length(v_out, 1) >= 1 THEN
    v_out[1] := 'E';
  END IF;
  RETURN v_out;
END;
$$;

-- Refund duplikat: Basic & Epik +20 Kyrstal (tetap), Legendaris +60, Mythic +150.
CREATE OR REPLACE FUNCTION public.kyora_clan_gacha_refund(p_rarity TEXT)
RETURNS BIGINT
LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE p_rarity WHEN 'M' THEN 150::BIGINT WHEN 'L' THEN 60::BIGINT ELSE 20::BIGINT END;
$$;

REVOKE ALL ON FUNCTION public.kyora_clan_gacha_rarity(DOUBLE PRECISION, INTEGER, INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_gacha_guarantee(TEXT[]) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_gacha_refund(TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_gacha_rarity(DOUBLE PRECISION, INTEGER, INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_gacha_guarantee(TEXT[]) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_gacha_refund(TEXT) TO service_role;

-- ----------------------------------------------------------------- Katalog Legendaris ----
-- Warna Legendaris (12): gradien emas/permata beranimasi (gaya digambar aplikasi berdasar kode hex).
INSERT INTO public.clan_gacha_items (id, kind, name, description, rarity, color_hex, symbol, icon, weight, is_active) VALUES
  ('warna_l_001', 'warna', 'Emas Imperial',     'Pita emas kerajaan dengan kilau mengalir.',            'L', '#FFC933', 'warna', 'warna', 1, true),
  ('warna_l_002', 'warna', 'Surya Terbit',      'Gradasi emas ke jingga ke merah delima saat fajar.',   'L', '#FFA726', 'warna', 'warna', 1, true),
  ('warna_l_003', 'warna', 'Safir Kerajaan',    'Biru safir pekat dengan kilau es berjalan.',           'L', '#3D7BFF', 'warna', 'warna', 1, true),
  ('warna_l_004', 'warna', 'Zamrud Dewa',       'Hijau zamrud bercahaya dengan pendar emas.',           'L', '#1FD18B', 'warna', 'warna', 1, true),
  ('warna_l_005', 'warna', 'Ruby Agung',        'Merah ruby membara dengan denyut cahaya.',             'L', '#FF3355', 'warna', 'warna', 1, true),
  ('warna_l_006', 'warna', 'Amethyst Raja',     'Ungu kecubung berkilau bergelombang.',                 'L', '#A66BFF', 'warna', 'warna', 1, true),
  ('warna_l_007', 'warna', 'Platinum Arktik',   'Perak platinum dingin dengan kilat salju.',            'L', '#CFE3FF', 'warna', 'warna', 1, true),
  ('warna_l_008', 'warna', 'Rose Gold Mewah',   'Emas merah muda lembut berpendar.',                    'L', '#F4A58A', 'warna', 'warna', 1, true),
  ('warna_l_009', 'warna', 'Aurora Utara',      'Pita aurora hijau-toska-ungu yang mengalir.',          'L', '#3CF2C5', 'warna', 'warna', 1, true),
  ('warna_l_010', 'warna', 'Obsidian Emas',     'Hitam obsidian dengan urat emas bercahaya.',           'L', '#D9A441', 'warna', 'warna', 1, true),
  ('warna_l_011', 'warna', 'Mutiara Samudra',   'Kilau mutiara biru laut yang berombak.',               'L', '#6FE3F2', 'warna', 'warna', 1, true),
  ('warna_l_012', 'warna', 'Senja Kerajaan',    'Jingga senja menuju magenta dan ungu istana.',         'L', '#FF7A59', 'warna', 'warna', 1, true)
ON CONFLICT (id) DO UPDATE SET
  name = EXCLUDED.name, description = EXCLUDED.description, rarity = EXCLUDED.rarity,
  color_hex = EXCLUDED.color_hex, symbol = EXCLUDED.symbol, icon = EXCLUDED.icon,
  weight = EXCLUDED.weight, is_active = true;

-- Logo Legendaris (20): emblem beranimasi dengan cincin emas berputar (l_001 .. l_020).
INSERT INTO public.clan_gacha_items (id, kind, name, description, rarity, color_hex, symbol, icon, weight, is_active)
SELECT
  format('emblem_l_%s', lpad(i::text, 3, '0')),
  'emblem',
  (ARRAY['Naga Emas','Phoenix Surya','Mahkota Kaisar','Sayap Seraphim','Katana Fajar',
         'Singa Agung','Serigala Bulan','Kristal Surgawi','Pedang Suci','Salib Kerajaan'])[((i - 1) % 10) + 1]
    || ' ' || (ARRAY['Legenda','Abadi'])[(((i - 1) / 10) % 2) + 1] || ' #' || i,
  'Logo Legendaris beranimasi dengan cincin emas berputar untuk seluruh anggota clan.',
  'L',
  (ARRAY['#FFC53D','#FFB300','#FBBF24','#FDE047','#F59E0B'])[((i - 1) % 5) + 1],
  format('l_%s', lpad(i::text, 3, '0')),
  format('l_%s', lpad(i::text, 3, '0')),
  1,
  true
FROM generate_series(1, 20) AS s(i)
ON CONFLICT (id) DO UPDATE SET
  name = EXCLUDED.name, description = EXCLUDED.description, rarity = EXCLUDED.rarity,
  color_hex = EXCLUDED.color_hex, symbol = EXCLUDED.symbol, icon = EXCLUDED.icon,
  weight = EXCLUDED.weight, is_active = true;

-- ------------------------------------------------------------------- Katalog Mythic ----
-- Warna Mythic (8): gradien kosmik berlapis, aliran cepat + denyut cahaya.
INSERT INTO public.clan_gacha_items (id, kind, name, description, rarity, color_hex, symbol, icon, weight, is_active) VALUES
  ('warna_m_001', 'warna', 'Nebula Kosmik',     'Violet-magenta-sian nebula yang berputar pelan.',      'M', '#7B2FFF', 'warna', 'warna', 1, true),
  ('warna_m_002', 'warna', 'Naga Api',          'Hitam arang, merah lava, dan emas membara.',           'M', '#FF4D2E', 'warna', 'warna', 1, true),
  ('warna_m_003', 'warna', 'Galaksi Pelangi',   'Spektrum pelangi galaksi yang mengalir tanpa henti.',  'M', '#FF4DA6', 'warna', 'warna', 1, true),
  ('warna_m_004', 'warna', 'Cahaya Surgawi',    'Putih suci, emas, dan sian dengan denyut cahaya.',     'M', '#FFF1A8', 'warna', 'warna', 1, true),
  ('warna_m_005', 'warna', 'Inti Plasma',       'Sian-biru-magenta plasma bertenaga tinggi.',           'M', '#00F0FF', 'warna', 'warna', 1, true),
  ('warna_m_006', 'warna', 'Gerhana Emas',      'Korona emas menyala di balik bayangan gerhana.',       'M', '#FFB000', 'warna', 'warna', 1, true),
  ('warna_m_007', 'warna', 'Kristal Prisma',    'Pecahan cahaya prisma dengan kilau pelangi.',          'M', '#B8F2FF', 'warna', 'warna', 1, true),
  ('warna_m_008', 'warna', 'Phoenix Abadi',     'Merah-jingga-kuning-putih api phoenix yang bangkit.',  'M', '#FF6B35', 'warna', 'warna', 1, true)
ON CONFLICT (id) DO UPDATE SET
  name = EXCLUDED.name, description = EXCLUDED.description, rarity = EXCLUDED.rarity,
  color_hex = EXCLUDED.color_hex, symbol = EXCLUDED.symbol, icon = EXCLUDED.icon,
  weight = EXCLUDED.weight, is_active = true;

-- Logo Mythic (12): aura berdenyut + dua cincin berputar + kilau bintang (m_001 .. m_012).
INSERT INTO public.clan_gacha_items (id, kind, name, description, rarity, color_hex, symbol, icon, weight, is_active)
SELECT
  format('emblem_m_%s', lpad(i::text, 3, '0')),
  'emblem',
  (ARRAY['Naga Surgawi','Phoenix Kosmik','Mahkota Dewata','Aurora Semesta','Katana Gerhana','Singa Galaksi'])[((i - 1) % 6) + 1]
    || ' ' || (ARRAY['Mythic','Transenden'])[(((i - 1) / 6) % 2) + 1] || ' #' || i,
  'Logo Mythic dengan aura kosmik berdenyut dan cincin ganda berputar untuk seluruh anggota clan.',
  'M',
  (ARRAY['#FF4D6D','#FB7185','#E11D48','#C026D3','#7B2FFF','#FF6B35'])[((i - 1) % 6) + 1],
  format('m_%s', lpad(i::text, 3, '0')),
  format('m_%s', lpad(i::text, 3, '0')),
  1,
  true
FROM generate_series(1, 12) AS s(i)
ON CONFLICT (id) DO UPDATE SET
  name = EXCLUDED.name, description = EXCLUDED.description, rarity = EXCLUDED.rarity,
  color_hex = EXCLUDED.color_hex, symbol = EXCLUDED.symbol, icon = EXCLUDED.icon,
  weight = EXCLUDED.weight, is_active = true;

NOTIFY pgrst, 'reload schema';
