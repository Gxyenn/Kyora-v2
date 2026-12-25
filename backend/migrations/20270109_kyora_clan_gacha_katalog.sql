-- Kyora · Clan · Katalog item gacha: bobot item, ikon, nama item tersimpan di riwayat,
-- dan pemilihan item berbobot per rarity. Pity Legendary 50 & Mythic 100 tetap.
-- Aman dijalankan berulang. Tidak ada DROP/TRUNCATE/DELETE data pengguna.
SELECT pg_advisory_xact_lock(20270109);

-- --------------------------------------------------- kolom katalog & riwayat ----
ALTER TABLE public.clan_gacha_items ADD COLUMN IF NOT EXISTS weight INTEGER NOT NULL DEFAULT 1;
ALTER TABLE public.clan_gacha_items ADD COLUMN IF NOT EXISTS icon TEXT NOT NULL DEFAULT '';
DO $$ BEGIN
  ALTER TABLE public.clan_gacha_items ADD CONSTRAINT clan_gacha_items_weight_check
    CHECK (weight BETWEEN 1 AND 1000);
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

ALTER TABLE public.clan_gacha_history ADD COLUMN IF NOT EXISTS item_name TEXT NOT NULL DEFAULT '';

UPDATE public.clan_gacha_items
SET icon = CASE kind WHEN 'warna' THEN 'warna' ELSE 'perisai' END
WHERE icon = '';

UPDATE public.clan_gacha_history h
SET item_name = i.name
FROM public.clan_gacha_items i
WHERE h.item_id = i.id AND h.item_name = '';

-- --------------------------------------------------- tambahan item katalog ----
INSERT INTO public.clan_gacha_items (id, kind, name, description, rarity, color_hex, symbol, icon, weight, is_active) VALUES
  ('emblem_c_4', 'emblem', 'Emblem Aurora Pucat', 'Emblem Umum untuk identitas clan.', 'C', '#94A3B8', 'perisai', 'perisai', 1, true),
  ('warna_c_4',  'warna',  'Warna Aurora Pucat',  'Warna Umum untuk identitas clan.',  'C', '#94A3B8', 'warna',   'warna',   1, true),
  ('emblem_r_4', 'emblem', 'Emblem Sinar Lembayung', 'Emblem Langka untuk identitas clan.', 'R', '#38BDF8', 'bintang', 'bintang', 1, true),
  ('warna_r_4',  'warna',  'Warna Sinar Lembayung',  'Warna Langka untuk identitas clan.',  'R', '#38BDF8', 'warna',   'warna',   1, true),
  ('emblem_e_4', 'emblem', 'Emblem Nebula Ungu', 'Emblem Epik untuk identitas clan.', 'E', '#A855F7', 'kristal', 'kristal', 1, true),
  ('warna_e_4',  'warna',  'Warna Nebula Ungu',  'Warna Epik untuk identitas clan.',  'E', '#A855F7', 'warna',   'warna',   1, true),
  ('emblem_l_3', 'emblem', 'Emblem Aurora Emas', 'Emblem Legendaris untuk identitas clan.', 'L', '#F5C451', 'mahkota', 'mahkota', 1, true),
  ('warna_l_3',  'warna',  'Warna Aurora Emas',  'Warna Legendaris untuk identitas clan.',  'L', '#F5C451', 'warna',   'warna',   1, true),
  ('emblem_m_2', 'emblem', 'Emblem Singularitas', 'Emblem Mythic untuk identitas clan.', 'M', '#F43F5E', 'mahkota', 'mahkota', 1, true),
  ('warna_m_2',  'warna',  'Warna Singularitas',  'Warna Mythic untuk identitas clan.',  'M', '#F43F5E', 'warna',   'warna',   1, true)
ON CONFLICT (id) DO NOTHING;

-- --------------------------------------------------- gacha pull berbobot ----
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
    format('Gacha item %sx', v_count)
  );

  FOR v_i IN 1..v_count LOOP
    -- Pilih item aktif pada rarity terpilih dengan bobot (weight) masing-masing item.
    SELECT * INTO v_item FROM public.clan_gacha_items
    WHERE rarity = v_rarities[v_i] AND is_active = true
    ORDER BY pow(random(), 1.0 / greatest(coalesce(weight, 1), 1)) DESC
    LIMIT 1;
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
      clan_id, actor_id, item_id, item_name, rarity, is_duplicate, refund_kyrstal, batch_size, batch_index
    ) VALUES (
      p_clan_id, p_actor, v_item.id, v_item.name, v_item.rarity, v_dup, v_refund, v_count, v_i
    );
    v_results := v_results || jsonb_build_array(jsonb_build_object(
      'item_id', v_item.id, 'name', v_item.name, 'kind', v_item.kind,
      'rarity', v_item.rarity, 'color_hex', v_item.color_hex, 'symbol', v_item.symbol,
      'icon', coalesce(nullif(v_item.icon, ''), CASE v_item.kind WHEN 'warna' THEN 'warna' ELSE 'perisai' END),
      'weight', coalesce(v_item.weight, 1),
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

REVOKE ALL ON FUNCTION public.kyora_clan_gacha_pull(TEXT, UUID, INTEGER) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_gacha_pull(TEXT, UUID, INTEGER) TO service_role;

NOTIFY pgrst, 'reload schema';
