-- Kyora · Clan · Fase 3: Gacha Emblem/Warna, pity, refund duplikat, tier bentuk badge.
-- Aman dijalankan berulang. Tidak ada DROP/TRUNCATE/DELETE data pengguna.
SELECT pg_advisory_xact_lock(20270101);

-- --------------------------------------------------------------- katalog gacha ----
CREATE TABLE IF NOT EXISTS public.clan_gacha_items (
  id          TEXT PRIMARY KEY,
  kind        TEXT NOT NULL CHECK (kind IN ('emblem', 'warna')),
  name        TEXT NOT NULL,
  description TEXT NOT NULL DEFAULT '',
  rarity      TEXT NOT NULL CHECK (rarity IN ('C', 'R', 'E', 'L', 'M')),
  color_hex   TEXT NOT NULL DEFAULT '#8B5CF6' CHECK (color_hex ~ '^#[0-9A-Fa-f]{6}$'),
  symbol      TEXT NOT NULL DEFAULT '',
  is_active   BOOLEAN NOT NULL DEFAULT true,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS clan_gacha_items_rarity_idx ON public.clan_gacha_items (rarity, kind, id);

INSERT INTO public.clan_gacha_items (id, kind, name, description, rarity, color_hex, symbol, is_active) VALUES
  ('emblem_c_1', 'emblem', 'Emblem Biru Senja', 'Emblem Umum untuk identitas clan.', 'C', '#8B5CF6', 'perisai', true),
  ('emblem_c_2', 'emblem', 'Emblem Hijau Daun', 'Emblem Umum untuk identitas clan.', 'C', '#8B5CF6', 'perisai', true),
  ('emblem_c_3', 'emblem', 'Emblem Abu Kristal', 'Emblem Umum untuk identitas clan.', 'C', '#8B5CF6', 'perisai', true),
  ('warna_c_1', 'warna', 'Warna Biru Senja', 'Warna Umum untuk identitas clan.', 'C', '#64748B', 'warna', true),
  ('warna_c_2', 'warna', 'Warna Hijau Daun', 'Warna Umum untuk identitas clan.', 'C', '#64748B', 'warna', true),
  ('warna_c_3', 'warna', 'Warna Abu Kristal', 'Warna Umum untuk identitas clan.', 'C', '#64748B', 'warna', true),
  ('emblem_r_1', 'emblem', 'Emblem Ungu Nebula', 'Emblem Langka untuk identitas clan.', 'R', '#8B5CF6', 'perisai', true),
  ('emblem_r_2', 'emblem', 'Emblem Merah Bara', 'Emblem Langka untuk identitas clan.', 'R', '#8B5CF6', 'perisai', true),
  ('emblem_r_3', 'emblem', 'Emblem Teal Aurora', 'Emblem Langka untuk identitas clan.', 'R', '#8B5CF6', 'perisai', true),
  ('warna_r_1', 'warna', 'Warna Ungu Nebula', 'Warna Langka untuk identitas clan.', 'R', '#38BDF8', 'warna', true),
  ('warna_r_2', 'warna', 'Warna Merah Bara', 'Warna Langka untuk identitas clan.', 'R', '#38BDF8', 'warna', true),
  ('warna_r_3', 'warna', 'Warna Teal Aurora', 'Warna Langka untuk identitas clan.', 'R', '#38BDF8', 'warna', true),
  ('emblem_e_1', 'emblem', 'Emblem Emas Fajar', 'Emblem Epik untuk identitas clan.', 'E', '#8B5CF6', 'perisai', true),
  ('emblem_e_2', 'emblem', 'Emblem Magenta Komet', 'Emblem Epik untuk identitas clan.', 'E', '#8B5CF6', 'perisai', true),
  ('emblem_e_3', 'emblem', 'Emblem Sian Es', 'Emblem Epik untuk identitas clan.', 'E', '#8B5CF6', 'perisai', true),
  ('warna_e_1', 'warna', 'Warna Emas Fajar', 'Warna Epik untuk identitas clan.', 'E', '#A855F7', 'warna', true),
  ('warna_e_2', 'warna', 'Warna Magenta Komet', 'Warna Epik untuk identitas clan.', 'E', '#A855F7', 'warna', true),
  ('warna_e_3', 'warna', 'Warna Sian Es', 'Warna Epik untuk identitas clan.', 'E', '#A855F7', 'warna', true),
  ('emblem_l_1', 'emblem', 'Emblem Violet Badai', 'Emblem Legendaris untuk identitas clan.', 'L', '#8B5CF6', 'perisai', true),
  ('emblem_l_2', 'emblem', 'Emblem Pelangi Prisma', 'Emblem Legendaris untuk identitas clan.', 'L', '#8B5CF6', 'perisai', true),
  ('warna_l_1', 'warna', 'Warna Violet Badai', 'Warna Legendaris untuk identitas clan.', 'L', '#F5C451', 'warna', true),
  ('warna_l_2', 'warna', 'Warna Pelangi Prisma', 'Warna Legendaris untuk identitas clan.', 'L', '#F5C451', 'warna', true),
  ('emblem_m_1', 'emblem', 'Emblem Hitam Kosmik', 'Emblem Mythic untuk identitas clan.', 'M', '#8B5CF6', 'perisai', true),
  ('warna_m_1', 'warna', 'Warna Hitam Kosmik', 'Warna Mythic untuk identitas clan.', 'M', '#F43F5E', 'warna', true)
ON CONFLICT (id) DO NOTHING;

CREATE TABLE IF NOT EXISTS public.clan_gacha_inventory (
  clan_id     UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  item_id     TEXT NOT NULL REFERENCES public.clan_gacha_items(id) ON DELETE CASCADE,
  acquired_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (clan_id, item_id)
);

CREATE TABLE IF NOT EXISTS public.clan_gacha_equipped (
  clan_id     UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  kind        TEXT NOT NULL CHECK (kind IN ('emblem', 'warna')),
  item_id     TEXT NOT NULL REFERENCES public.clan_gacha_items(id) ON DELETE CASCADE,
  equipped_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (clan_id, kind)
);

CREATE TABLE IF NOT EXISTS public.clan_gacha_pity (
  clan_id               UUID PRIMARY KEY REFERENCES public.clans(id) ON DELETE CASCADE,
  pulls_since_legendary INTEGER NOT NULL DEFAULT 0 CHECK (pulls_since_legendary >= 0),
  pulls_since_mythic    INTEGER NOT NULL DEFAULT 0 CHECK (pulls_since_mythic >= 0),
  total_pulls           BIGINT NOT NULL DEFAULT 0 CHECK (total_pulls >= 0),
  updated_at            TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.clan_gacha_history (
  id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  clan_id        UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  actor_id       TEXT REFERENCES public.users(id) ON DELETE SET NULL ON UPDATE CASCADE,
  item_id        TEXT NOT NULL REFERENCES public.clan_gacha_items(id) ON DELETE CASCADE,
  rarity         TEXT NOT NULL CHECK (rarity IN ('C', 'R', 'E', 'L', 'M')),
  is_duplicate   BOOLEAN NOT NULL DEFAULT false,
  refund_kyrstal BIGINT NOT NULL DEFAULT 0 CHECK (refund_kyrstal >= 0),
  batch_size     INTEGER NOT NULL DEFAULT 1,
  batch_index    INTEGER NOT NULL DEFAULT 1,
  created_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS clan_gacha_history_clan_idx
  ON public.clan_gacha_history (clan_id, created_at DESC, id DESC);

-- Perluas jenis transaksi ledger wallet clan untuk gacha & identitas.
ALTER TABLE public.clan_wallet_ledger DROP CONSTRAINT IF EXISTS clan_wallet_ledger_tx_type_check;
ALTER TABLE public.clan_wallet_ledger ADD CONSTRAINT clan_wallet_ledger_tx_type_check
  CHECK (tx_type IN ('donation', 'spend', 'level_up_reward', 'season_reward', 'cosmetic_purchase', 'gacha_pull', 'gacha_refund', 'identity_change'));

-- ------------------------------------------------------------- konstanta gacha ----
CREATE OR REPLACE FUNCTION public.kyora_clan_gacha_cost(p_count INTEGER)
RETURNS BIGINT
LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE p_count WHEN 10 THEN 900::BIGINT ELSE 100::BIGINT END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_gacha_refund(p_rarity TEXT)
RETURNS BIGINT
LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE p_rarity WHEN 'C' THEN 10::BIGINT WHEN 'R' THEN 25::BIGINT WHEN 'E' THEN 60::BIGINT
    WHEN 'L' THEN 150::BIGINT WHEN 'M' THEN 400::BIGINT ELSE 0::BIGINT END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_gacha_rarity(p_roll DOUBLE PRECISION, p_pity_leg INTEGER, p_pity_myth INTEGER)
RETURNS TEXT
LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
  -- Pity: Mythic di pull ke-100, Legendary di pull ke-50 (counter = pull sejak hit terakhir).
  IF coalesce(p_pity_myth, 0) >= 99 THEN RETURN 'M'; END IF;
  IF coalesce(p_pity_leg, 0) >= 49 THEN RETURN 'L'; END IF;
  IF p_roll < 0.60 THEN RETURN 'C';
  ELSIF p_roll < 0.85 THEN RETURN 'R';
  ELSIF p_roll < 0.95 THEN RETURN 'E';
  ELSIF p_roll < 0.99 THEN RETURN 'L';
  ELSE RETURN 'M';
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_badge_tier(p_level INTEGER)
RETURNS TEXT
LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE
    WHEN coalesce(p_level, 1) >= 50 THEN 'mahkota'
    WHEN coalesce(p_level, 1) >= 35 THEN 'kristal'
    WHEN coalesce(p_level, 1) >= 20 THEN 'bintang'
    WHEN coalesce(p_level, 1) >= 10 THEN 'perisai'
    ELSE 'bulat'
  END;
$$;

-- ------------------------------------------------------------------ gacha pull ----
CREATE OR REPLACE FUNCTION public.kyora_clan_gacha_guarantee(p_rarities TEXT[])
RETURNS TEXT[]
LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE
  v_out TEXT[] := p_rarities;
  v_has_rare BOOLEAN := false;
  v_r TEXT;
BEGIN
  FOREACH v_r IN ARRAY p_rarities LOOP
    IF v_r IN ('R','E','L','M') THEN v_has_rare := true; END IF;
  END LOOP;
  IF NOT v_has_rare AND array_length(v_out, 1) >= 1 THEN
    v_out[1] := 'R';
  END IF;
  RETURN v_out;
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_gacha_pull(
  p_actor TEXT,
  p_clan_id UUID,
  p_count INTEGER DEFAULT 1
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_role TEXT;
  v_count INTEGER := coalesce(p_count, 1);
  v_cost BIGINT;
  v_wallet public.clan_wallets%ROWTYPE;
  v_pity public.clan_gacha_pity%ROWTYPE;
  v_leg INTEGER;
  v_myth INTEGER;
  v_rarities TEXT[] := ARRAY[]::TEXT[];
  v_roll DOUBLE PRECISION;
  v_rarity TEXT;
  v_has_rare BOOLEAN := false;
  v_item public.clan_gacha_items%ROWTYPE;
  v_dup BOOLEAN;
  v_refund BIGINT;
  v_refund_total BIGINT := 0;
  v_results JSONB := '[]'::jsonb;
  v_guarantee BOOLEAN := false;
  v_i INTEGER;
  v_balance_after BIGINT;
BEGIN
  IF v_count NOT IN (1, 10) THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Jumlah pull harus 1 atau 10.');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.clans WHERE id = p_clan_id AND status = 'active') THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;
  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL OR v_role NOT IN ('leader', 'vice') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Hanya Leader atau Vice yang bisa membuka gacha clan.');
  END IF;

  v_cost := public.kyora_clan_gacha_cost(v_count);
  SELECT * INTO v_wallet FROM public.clan_wallets WHERE clan_id = p_clan_id FOR UPDATE;
  IF NOT FOUND OR v_wallet.balance < v_cost THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Saldo kas clan tidak mencukupi untuk gacha.');
  END IF;

  INSERT INTO public.clan_gacha_pity (clan_id) VALUES (p_clan_id) ON CONFLICT DO NOTHING;
  SELECT * INTO v_pity FROM public.clan_gacha_pity WHERE clan_id = p_clan_id FOR UPDATE;
  v_leg := v_pity.pulls_since_legendary;
  v_myth := v_pity.pulls_since_mythic;

  -- Tentukan rarity semua pull lebih dulu supaya jaminan 10x bisa diterapkan bersih.
  FOR v_i IN 1..v_count LOOP
    v_roll := random();
    v_rarity := public.kyora_clan_gacha_rarity(v_roll, v_leg, v_myth);
    v_rarities := array_append(v_rarities, v_rarity);
    IF v_rarity IN ('R','E','L','M') THEN v_has_rare := true; END IF;
    IF v_rarity = 'M' THEN v_leg := 0; v_myth := 0;
    ELSIF v_rarity = 'L' THEN v_leg := 0; v_myth := v_myth + 1;
    ELSE v_leg := v_leg + 1; v_myth := v_myth + 1; END IF;
  END LOOP;

  IF v_count = 10 THEN
    -- Jaminan 10x: minimal 1 Rare+ (ubah pull pertama jadi R bila semua Common).
    v_rarities := public.kyora_clan_gacha_guarantee(v_rarities);
    IF NOT v_has_rare THEN v_guarantee := true; END IF;
  END IF;

  UPDATE public.clan_wallets
  SET balance = v_wallet.balance - v_cost,
      total_out = v_wallet.total_out + v_cost,
      updated_at = now()
  WHERE clan_id = p_clan_id;
  v_balance_after := v_wallet.balance - v_cost;

  INSERT INTO public.clan_wallet_ledger (
    clan_id, tx_type, amount, actor_id, balance_before, balance_after, note
  ) VALUES (
    p_clan_id, 'gacha_pull', v_cost, p_actor, v_wallet.balance, v_balance_after,
    format('Gacha emblem/warna %sx', v_count)
  );

  FOR v_i IN 1..v_count LOOP
    SELECT * INTO v_item FROM public.clan_gacha_items
    WHERE rarity = v_rarities[v_i] AND is_active = true
    ORDER BY random() LIMIT 1;
    IF NOT FOUND THEN
      SELECT * INTO v_item FROM public.clan_gacha_items WHERE is_active = true ORDER BY random() LIMIT 1;
    END IF;
    v_dup := EXISTS (SELECT 1 FROM public.clan_gacha_inventory WHERE clan_id = p_clan_id AND item_id = v_item.id);
    v_refund := 0;
    IF v_dup THEN
      v_refund := public.kyora_clan_gacha_refund(v_item.rarity);
      v_refund_total := v_refund_total + v_refund;
    ELSE
      INSERT INTO public.clan_gacha_inventory (clan_id, item_id) VALUES (p_clan_id, v_item.id);
    END IF;
    INSERT INTO public.clan_gacha_history (
      clan_id, actor_id, item_id, rarity, is_duplicate, refund_kyrstal, batch_size, batch_index
    ) VALUES (
      p_clan_id, p_actor, v_item.id, v_item.rarity, v_dup, v_refund, v_count, v_i
    );
    v_results := v_results || jsonb_build_array(jsonb_build_object(
      'item_id', v_item.id, 'name', v_item.name, 'kind', v_item.kind,
      'rarity', v_item.rarity, 'color_hex', v_item.color_hex, 'symbol', v_item.symbol,
      'is_duplicate', v_dup, 'refund_kyrstal', v_refund
    ));
  END LOOP;

  IF v_refund_total > 0 THEN
    UPDATE public.clan_wallets
    SET balance = balance + v_refund_total,
        total_in = total_in + v_refund_total,
        updated_at = now()
    WHERE clan_id = p_clan_id;
    INSERT INTO public.clan_wallet_ledger (
      clan_id, tx_type, amount, actor_id, balance_before, balance_after, note
    ) VALUES (
      p_clan_id, 'gacha_refund', v_refund_total, p_actor,
      v_balance_after, v_balance_after + v_refund_total, 'Refund duplikat gacha'
    );
    v_balance_after := v_balance_after + v_refund_total;
  END IF;

  UPDATE public.clan_gacha_pity
  SET pulls_since_legendary = v_leg,
      pulls_since_mythic = v_myth,
      total_pulls = total_pulls + v_count,
      updated_at = now()
  WHERE clan_id = p_clan_id;

  RETURN jsonb_build_object(
    'ok', true, 'count', v_count, 'cost', v_cost, 'results', v_results,
    'refund_total', v_refund_total, 'balance_after', v_balance_after,
    'guarantee_triggered', v_guarantee,
    'pity', jsonb_build_object(
      'pulls_since_legendary', v_leg,
      'pulls_since_mythic', v_myth,
      'total_pulls', v_pity.total_pulls + v_count
    )
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_gacha_equip(
  p_actor TEXT,
  p_clan_id UUID,
  p_item_id TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_role TEXT;
  v_item public.clan_gacha_items%ROWTYPE;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.clans WHERE id = p_clan_id AND status = 'active') THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;
  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL OR v_role NOT IN ('leader', 'vice') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Hanya Leader atau Vice yang bisa memasang emblem/warna clan.');
  END IF;
  SELECT * INTO v_item FROM public.clan_gacha_items WHERE id = p_item_id AND is_active = true;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Item gacha tidak ditemukan.');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.clan_gacha_inventory WHERE clan_id = p_clan_id AND item_id = p_item_id) THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Clan belum memiliki item ini.');
  END IF;
  INSERT INTO public.clan_gacha_equipped (clan_id, kind, item_id)
  VALUES (p_clan_id, v_item.kind, p_item_id)
  ON CONFLICT (clan_id, kind) DO UPDATE SET item_id = EXCLUDED.item_id, equipped_at = now();
  RETURN jsonb_build_object('ok', true, 'kind', v_item.kind, 'item_id', p_item_id);
END;
$$;

-- -------------------------------------------------------------------- RLS ----
ALTER TABLE public.clan_gacha_items     ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_gacha_inventory ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_gacha_equipped  ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_gacha_pity      ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_gacha_history   ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.clan_gacha_items     FROM anon, authenticated;
REVOKE ALL ON public.clan_gacha_inventory FROM anon, authenticated;
REVOKE ALL ON public.clan_gacha_equipped  FROM anon, authenticated;
REVOKE ALL ON public.clan_gacha_pity      FROM anon, authenticated;
REVOKE ALL ON public.clan_gacha_history   FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_gacha_items     TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_gacha_inventory TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_gacha_equipped  TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_gacha_pity      TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_gacha_history   TO service_role;

REVOKE ALL ON FUNCTION public.kyora_clan_gacha_cost(INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_gacha_refund(TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_gacha_rarity(DOUBLE PRECISION, INTEGER, INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_badge_tier(INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_gacha_guarantee(TEXT[]) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_gacha_pull(TEXT, UUID, INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_gacha_equip(TEXT, UUID, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_gacha_cost(INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_gacha_refund(TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_gacha_rarity(DOUBLE PRECISION, INTEGER, INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_badge_tier(INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_gacha_guarantee(TEXT[]) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_gacha_pull(TEXT, UUID, INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_gacha_equip(TEXT, UUID, TEXT) TO service_role;

NOTIFY pgrst, 'reload schema';
