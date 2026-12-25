-- Kyora · Reset gacha: hapus Border Basic/Epik/Legendaris, semua Warna Nama, dan semua hadiah
-- gacha clan; diganti Kyrstal. Border Mythic & Imortal tetap. Lalu pasang kolam clan baru (25 + 25).
-- Dijalankan sekali oleh migrasi.sh (tercatat di kyora_infra.migrasi). JANGAN dijalankan ulang:
-- koleksi hasil spin baru akan ikut terhapus.
SELECT pg_advisory_xact_lock(20270211);

-- ------------------------------------------------------- Border & Warna Nama (saldo user) ----
DO $$
BEGIN
  IF to_regclass('public.user_borders') IS NOT NULL THEN
    WITH hapus AS (
      DELETE FROM public.user_borders
      WHERE border_id !~ '^(gm|gi)[0-9]{3}$'
      RETURNING user_id, border_id
    ), nilai AS (
      SELECT user_id, count(*)::INTEGER AS item, sum(CASE substr(border_id, 1, 2)
        WHEN 'kl' THEN 2000 WHEN 'ke' THEN 600 ELSE 200 END)::BIGINT AS jumlah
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
      RETURNING user_id, warna_id
    ), nilai AS (
      SELECT user_id, count(*)::INTEGER AS item, sum(CASE substr(warna_id, 1, 2)
        WHEN 'vl' THEN 2000 WHEN 've' THEN 600 ELSE 200 END)::BIGINT AS jumlah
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
DELETE FROM public.clan_gacha_equipped;

WITH hapus AS (
  DELETE FROM public.clan_gacha_inventory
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
SELECT d.clan_id, 'gacha_refund', n.jumlah, d.balance - n.jumlah, d.balance, 'Kompensasi reset gacha'
FROM dompet d JOIN nilai n USING (clan_id);

-- ------------------------------------------------------------------- Kolam clan baru ----
UPDATE public.clan_gacha_items SET is_active = false WHERE id NOT LIKE 'g3\_%';

INSERT INTO public.clan_gacha_items (id, kind, name, description, rarity, color_hex, symbol, icon, weight, is_active) VALUES
  ('g3_emblem_b_01', 'emblem', 'Daun Muda', 'Emblem Daun Muda.', 'C', '#5CC98A', 'b_101', 'b_101', 1, true),
  ('g3_emblem_b_02', 'emblem', 'Tetes Embun', 'Emblem Tetes Embun.', 'C', '#5BB4F0', 'b_102', 'b_102', 1, true),
  ('g3_emblem_b_03', 'emblem', 'Puncak Gunung', 'Emblem Puncak Gunung.', 'C', '#8FA3BF', 'b_103', 'b_103', 1, true),
  ('g3_emblem_b_04', 'emblem', 'Gulung Ombak', 'Emblem Gulung Ombak.', 'C', '#3FC4C9', 'b_104', 'b_104', 1, true),
  ('g3_emblem_b_05', 'emblem', 'Kilat', 'Emblem Kilat.', 'C', '#F5C542', 'b_105', 'b_105', 1, true),
  ('g3_emblem_b_06', 'emblem', 'Surya Pagi', 'Emblem Surya Pagi.', 'C', '#FF9F5A', 'b_106', 'b_106', 1, true),
  ('g3_emblem_b_07', 'emblem', 'Jangkar', 'Emblem Jangkar.', 'C', '#6C8CFF', 'b_107', 'b_107', 1, true),
  ('g3_emblem_b_08', 'emblem', 'Anak Kunci', 'Emblem Anak Kunci.', 'C', '#D6A35C', 'b_108', 'b_108', 1, true),
  ('g3_emblem_b_09', 'emblem', 'Mata Panah', 'Emblem Mata Panah.', 'C', '#FF6B6B', 'b_109', 'b_109', 1, true),
  ('g3_emblem_b_10', 'emblem', 'Semanggi', 'Emblem Semanggi.', 'C', '#7ED957', 'b_110', 'b_110', 1, true),
  ('g3_warna_b_01', 'warna', 'Biru Fajar', 'Warna Biru Fajar.', 'C', '#4F8FD9', 'warna', 'warna', 1, true),
  ('g3_warna_b_02', 'warna', 'Hijau Lumut', 'Warna Hijau Lumut.', 'C', '#6B8F3A', 'warna', 'warna', 1, true),
  ('g3_warna_b_03', 'warna', 'Merah Bata', 'Warna Merah Bata.', 'C', '#B5533C', 'warna', 'warna', 1, true),
  ('g3_warna_b_04', 'warna', 'Kuning Pasir', 'Warna Kuning Pasir.', 'C', '#C9A24A', 'warna', 'warna', 1, true),
  ('g3_warna_b_05', 'warna', 'Abu Batu', 'Warna Abu Batu.', 'C', '#6B7280', 'warna', 'warna', 1, true),
  ('g3_warna_b_06', 'warna', 'Ungu Terong', 'Warna Ungu Terong.', 'C', '#6D4C8F', 'warna', 'warna', 1, true),
  ('g3_warna_b_07', 'warna', 'Toska Teluk', 'Warna Toska Teluk.', 'C', '#2F8F8A', 'warna', 'warna', 1, true),
  ('g3_warna_b_08', 'warna', 'Merah Delima', 'Warna Merah Delima.', 'C', '#A8324A', 'warna', 'warna', 1, true),
  ('g3_warna_b_09', 'warna', 'Cokelat Kopi', 'Warna Cokelat Kopi.', 'C', '#7A5238', 'warna', 'warna', 1, true),
  ('g3_warna_b_10', 'warna', 'Biru Dongker', 'Warna Biru Dongker.', 'C', '#2E4374', 'warna', 'warna', 1, true),
  ('g3_emblem_e_01', 'emblem', 'Mata Pengawas', 'Emblem Mata Pengawas.', 'E', '#B06BFF', 'e_101', 'e_101', 1, true),
  ('g3_emblem_e_02', 'emblem', 'Tengkorak', 'Emblem Tengkorak.', 'E', '#C9D1E8', 'e_102', 'e_102', 1, true),
  ('g3_emblem_e_03', 'emblem', 'Rubah Api', 'Emblem Rubah Api.', 'E', '#FF8A3D', 'e_103', 'e_103', 1, true),
  ('g3_emblem_e_04', 'emblem', 'Burung Hantu', 'Emblem Burung Hantu.', 'E', '#C99A6B', 'e_104', 'e_104', 1, true),
  ('g3_emblem_e_05', 'emblem', 'Jam Pasir', 'Emblem Jam Pasir.', 'E', '#E8C36A', 'e_105', 'e_105', 1, true),
  ('g3_emblem_e_06', 'emblem', 'Mata Angin', 'Emblem Mata Angin.', 'E', '#4FD6D0', 'e_106', 'e_106', 1, true),
  ('g3_emblem_e_07', 'emblem', 'Teratai', 'Emblem Teratai.', 'E', '#FF8FC7', 'e_107', 'e_107', 1, true),
  ('g3_emblem_e_08', 'emblem', 'Kupu Malam', 'Emblem Kupu Malam.', 'E', '#8C8CFF', 'e_108', 'e_108', 1, true),
  ('g3_emblem_e_09', 'emblem', 'Gerbang Torii', 'Emblem Gerbang Torii.', 'E', '#F2545B', 'e_109', 'e_109', 1, true),
  ('g3_emblem_e_10', 'emblem', 'Kristal Kembar', 'Emblem Kristal Kembar.', 'E', '#7CF0FF', 'e_110', 'e_110', 1, true),
  ('g3_warna_e_01', 'warna', 'Neon Lemon', 'Warna Neon Lemon.', 'E', '#B6E62E', 'warna', 'warna', 1, true),
  ('g3_warna_e_02', 'warna', 'Koral Menyala', 'Warna Koral Menyala.', 'E', '#FF6F61', 'warna', 'warna', 1, true),
  ('g3_warna_e_03', 'warna', 'Biru Listrik', 'Warna Biru Listrik.', 'E', '#2979FF', 'warna', 'warna', 1, true),
  ('g3_warna_e_04', 'warna', 'Ungu Plasma', 'Warna Ungu Plasma.', 'E', '#9B30FF', 'warna', 'warna', 1, true),
  ('g3_warna_e_05', 'warna', 'Hijau Racun', 'Warna Hijau Racun.', 'E', '#39D353', 'warna', 'warna', 1, true),
  ('g3_warna_e_06', 'warna', 'Merah Muda Neon', 'Warna Merah Muda Neon.', 'E', '#FF2E93', 'warna', 'warna', 1, true),
  ('g3_warna_e_07', 'warna', 'Jingga Lahar', 'Warna Jingga Lahar.', 'E', '#FF6A13', 'warna', 'warna', 1, true),
  ('g3_warna_e_08', 'warna', 'Sian Laser', 'Warna Sian Laser.', 'E', '#00CFE8', 'warna', 'warna', 1, true),
  ('g3_warna_e_09', 'warna', 'Magenta Senja', 'Warna Magenta Senja.', 'E', '#C2339B', 'warna', 'warna', 1, true),
  ('g3_warna_e_10', 'warna', 'Lapis Lazuli', 'Warna Lapis Lazuli.', 'E', '#3454D1', 'warna', 'warna', 1, true),
  ('g3_emblem_l_01', 'emblem', 'Trisula Laut', 'Emblem Trisula Laut.', 'L', '#FFC933', 'l_101', 'l_101', 1, true),
  ('g3_emblem_l_02', 'emblem', 'Phoenix Fajar', 'Emblem Phoenix Fajar.', 'L', '#FF7A3D', 'l_102', 'l_102', 1, true),
  ('g3_emblem_l_03', 'emblem', 'Gerhana Abadi', 'Emblem Gerhana Abadi.', 'L', '#FFD84D', 'l_103', 'l_103', 1, true),
  ('g3_emblem_l_04', 'emblem', 'Mahkota Raja', 'Emblem Mahkota Raja.', 'L', '#FFC933', 'l_104', 'l_104', 1, true),
  ('g3_emblem_l_05', 'emblem', 'Bintang Sembilan', 'Emblem Bintang Sembilan.', 'L', '#FF5FA2', 'l_105', 'l_105', 1, true),
  ('g3_warna_l_01', 'warna', 'Matahari Kembar', 'Warna Matahari Kembar.', 'L', '#FFBF00', 'warna', 'warna', 1, true),
  ('g3_warna_l_02', 'warna', 'Samudra Bintang', 'Warna Samudra Bintang.', 'L', '#1565FF', 'warna', 'warna', 1, true),
  ('g3_warna_l_03', 'warna', 'Darah Naga', 'Warna Darah Naga.', 'L', '#D6002A', 'warna', 'warna', 1, true),
  ('g3_warna_l_04', 'warna', 'Zamrud Raja', 'Warna Zamrud Raja.', 'L', '#00B87A', 'warna', 'warna', 1, true),
  ('g3_warna_l_05', 'warna', 'Galaksi Ungu', 'Warna Galaksi Ungu.', 'L', '#8A2BE2', 'warna', 'warna', 1, true)
ON CONFLICT (id) DO UPDATE SET is_active = true;

NOTIFY pgrst, 'reload schema';
