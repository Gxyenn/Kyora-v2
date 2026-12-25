-- Kyora · Rombak gacha: Basic/Epik/Legendaris saja (20/20/10; clan 10/10/5 per jenis).
-- Item lama dihapus dari koleksi dan diganti Kyrstal. Border Mythic & Imortal tetap dimiliki.
-- Aman dijalankan berulang: kompensasi dihitung dari baris yang benar-benar terhapus.
SELECT pg_advisory_xact_lock(20270210);

CREATE SCHEMA IF NOT EXISTS kyora_infra;
CREATE TABLE IF NOT EXISTS kyora_infra.kompensasi_gacha (
  jenis   TEXT NOT NULL,
  pemilik TEXT NOT NULL,
  jumlah  BIGINT NOT NULL,
  item    INTEGER NOT NULL,
  waktu   TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ------------------------------------------------------- Border & Warna Nama (saldo user) ----
DO $$
BEGIN
  IF to_regclass('public.user_borders') IS NOT NULL THEN
    WITH hapus AS (
      DELETE FROM public.user_borders
      WHERE border_id !~ '^(k[bel][0-9]{3}|gm[0-9]{3}|gi[0-9]{3})$'
      RETURNING user_id, border_id
    ), nilai AS (
      SELECT user_id, count(*)::INTEGER AS item, sum(CASE
        WHEN border_id ~ '^gx' OR border_id IN ('naga','kaisar','void') THEN 2000
        WHEN border_id ~ '^ge' OR border_id IN ('emas','nyala','malaikat','iblis') THEN 600
        WHEN border_id ~ '^gs' OR border_id IN ('aurora','petir','orbit','es','perak') THEN 400
        WHEN border_id ~ '^gl' OR border_id IN ('samudra','sakura','segmen','kucing','cinta') THEN 300
        ELSE 200 END)::BIGINT AS jumlah
      FROM hapus GROUP BY user_id
    ), catat AS (
      INSERT INTO kyora_infra.kompensasi_gacha (jenis, pemilik, jumlah, item)
      SELECT 'border', n.user_id, n.jumlah, n.item FROM nilai n
      JOIN public.users u ON u.id = n.user_id WHERE u.is_developer IS NOT TRUE
      RETURNING pemilik, jumlah
    ), bayar AS (
      INSERT INTO public.user_kyrstal (user_id, saldo, total_didapat)
      SELECT pemilik, jumlah, jumlah FROM catat
      ON CONFLICT (user_id) DO UPDATE SET
        saldo = public.user_kyrstal.saldo + EXCLUDED.saldo,
        total_didapat = public.user_kyrstal.total_didapat + EXCLUDED.total_didapat,
        updated_at = now()
    )
    -- Lepas border terhapus yang sedang dipakai.
    UPDATE public.users u SET avatar_frame = coalesce((
      SELECT string_agg(t.x, ',' ORDER BY t.n)
      FROM unnest(string_to_array(u.avatar_frame, ',')) WITH ORDINALITY AS t(x, n)
      WHERE NOT EXISTS (SELECT 1 FROM hapus h WHERE h.user_id = u.id AND h.border_id = btrim(t.x))
    ), '')
    WHERE u.id IN (SELECT user_id FROM hapus);
  END IF;

  IF to_regclass('public.user_warna_nama') IS NOT NULL THEN
    WITH hapus AS (
      DELETE FROM public.user_warna_nama
      WHERE warna_id !~ '^v[bel][0-9]{3}$'
      RETURNING user_id, warna_id
    ), nilai AS (
      SELECT user_id, count(*)::INTEGER AS item, sum(CASE substr(warna_id, 1, 2)
        WHEN 'nm' THEN 5000 WHEN 'nx' THEN 2000 WHEN 'ne' THEN 600
        WHEN 'ns' THEN 400 WHEN 'nl' THEN 300 ELSE 200 END)::BIGINT AS jumlah
      FROM hapus GROUP BY user_id
    ), catat AS (
      INSERT INTO kyora_infra.kompensasi_gacha (jenis, pemilik, jumlah, item)
      SELECT 'warna_nama', n.user_id, n.jumlah, n.item FROM nilai n
      JOIN public.users u ON u.id = n.user_id WHERE u.is_developer IS NOT TRUE
      RETURNING pemilik, jumlah
    ), bayar AS (
      INSERT INTO public.user_kyrstal (user_id, saldo, total_didapat)
      SELECT pemilik, jumlah, jumlah FROM catat
      ON CONFLICT (user_id) DO UPDATE SET
        saldo = public.user_kyrstal.saldo + EXCLUDED.saldo,
        total_didapat = public.user_kyrstal.total_didapat + EXCLUDED.total_didapat,
        updated_at = now()
    )
    UPDATE public.users u SET avatar_frame = coalesce((
      SELECT string_agg(t.x, ',' ORDER BY t.n)
      FROM unnest(string_to_array(u.avatar_frame, ',')) WITH ORDINALITY AS t(x, n)
      WHERE NOT EXISTS (SELECT 1 FROM hapus h WHERE h.user_id = u.id AND 'nc=' || h.warna_id = btrim(t.x))
    ), '')
    WHERE u.id IN (SELECT user_id FROM hapus);
  END IF;
END $$;

-- ------------------------------------------------------------------- Clan (kas clan) ----
DELETE FROM public.clan_gacha_equipped WHERE item_id NOT LIKE 'g2\_%';

WITH hapus AS (
  DELETE FROM public.clan_gacha_inventory WHERE item_id NOT LIKE 'g2\_%'
  RETURNING clan_id, item_id
), nilai AS (
  SELECT h.clan_id, count(*)::INTEGER AS item, sum(CASE i.rarity
    WHEN 'I' THEN 5000 WHEN 'M' THEN 5000 WHEN 'L' THEN 2000
    WHEN 'E' THEN 600 WHEN 'R' THEN 300 ELSE 200 END)::BIGINT AS jumlah
  FROM hapus h
  JOIN public.clan_gacha_items i ON i.id = h.item_id
  JOIN public.clans c ON c.id = h.clan_id AND c.unlock_all IS NOT TRUE AND c.status = 'active'
  GROUP BY h.clan_id
), catat AS (
  INSERT INTO kyora_infra.kompensasi_gacha (jenis, pemilik, jumlah, item)
  SELECT 'clan', clan_id::TEXT, jumlah, item FROM nilai
), dompet AS (
  INSERT INTO public.clan_wallets (clan_id, balance, total_in)
  SELECT clan_id, jumlah, jumlah FROM nilai
  ON CONFLICT (clan_id) DO UPDATE SET
    balance = public.clan_wallets.balance + EXCLUDED.balance,
    total_in = public.clan_wallets.total_in + EXCLUDED.total_in,
    updated_at = now()
  RETURNING clan_id, balance
)
INSERT INTO public.clan_wallet_ledger (clan_id, tx_type, amount, balance_before, balance_after, note)
SELECT d.clan_id, 'gacha_refund', n.jumlah, d.balance - n.jumlah, d.balance, 'Kompensasi rombak gacha'
FROM dompet d JOIN nilai n USING (clan_id);

-- ------------------------------------------------------------------- Kolam clan baru ----
UPDATE public.clan_gacha_items SET is_active = false WHERE id NOT LIKE 'g2\_%';

-- 25 emblem + 25 warna (masing-masing 10 Basic, 10 Epik, 5 Legendaris), memakai gambar yang sudah ada.
INSERT INTO public.clan_gacha_items (id, kind, name, description, rarity, color_hex, symbol, icon, weight, is_active)
SELECT 'g2_' || s.id, s.kind, regexp_replace(s.name, ' #[0-9]+$', ''), s.description, s.rarity,
       s.color_hex, s.symbol, s.icon, 1, true
FROM public.clan_gacha_items s
JOIN (
  SELECT format('%s_%s', g.awalan, lpad(i::TEXT, 3, '0')) AS id
  FROM (VALUES ('emblem_b', 10), ('emblem_e', 10), ('emblem_l', 5),
               ('warna_b', 10), ('warna_e', 10), ('warna_l', 5)) AS g(awalan, n),
       generate_series(1, g.n) AS i
) pilih ON pilih.id = s.id
ON CONFLICT (id) DO UPDATE SET is_active = true;

-- Peluang: Basic 90% · Epik 9% · Legendaris 1% (pasti Legendaris di tarikan ke-200). Tanpa Mythic.
UPDATE public.clan_admin_settings SET pity_legendary = 200, pity_mythic = 1000 WHERE id = 1;

CREATE OR REPLACE FUNCTION public.kyora_clan_gacha_rarity(p_roll DOUBLE PRECISION, p_pity_leg INTEGER, p_pity_myth INTEGER)
RETURNS TEXT
LANGUAGE plpgsql STABLE AS $$
DECLARE
  v_pl INTEGER;
BEGIN
  SELECT pity_legendary INTO v_pl FROM public.clan_admin_settings WHERE id = 1;
  IF coalesce(p_pity_leg, 0) >= coalesce(v_pl, 200) - 1 THEN RETURN 'L'; END IF;
  IF p_roll < 0.01 THEN RETURN 'L';
  ELSIF p_roll < 0.10 THEN RETURN 'E';
  ELSE RETURN 'C';
  END IF;
END;
$$;

-- Tidak ada lagi jaminan Epik pada 10x.
CREATE OR REPLACE FUNCTION public.kyora_clan_gacha_guarantee(p_rarities TEXT[])
RETURNS TEXT[]
LANGUAGE sql IMMUTABLE AS $$ SELECT p_rarities; $$;

NOTIFY pgrst, 'reload schema';
