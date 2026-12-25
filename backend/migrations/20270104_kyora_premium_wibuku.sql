-- ============================================================================================
--  Kyora — selaraskan paket & limit Premium dengan Wibuku
-- ============================================================================================
--  Hasil riset halaman https://premium.wibuku.app (16 Des 2026):
--    • Paket: 1 Bulan/30 hari Rp12.000, 3 Bulan/90 hari Rp30.000, 6 Bulan/180 hari Rp55.000,
--      12 Bulan/360 hari Rp99.000, 60 Bulan/1800 hari Rp475.000, 120 Bulan/3600 hari Rp900.000,
--      240 Bulan/7200 hari Rp1.700.000, 360 Bulan/10800 hari Rp2.600.000.
--    • Ulasan Play Store (11 Nov 2026) menyebut klaim Premium di komentar dibatasi 7 hari.
--  Karena itu bawaan limit gift/klaim diselaraskan: jendela 7 hari, klaim/gift maks 7 hari,
--  sisa Premium maksimum untuk menerima klaim/gift 30 hari (paket 1 Bulan), reset jam 06.00 WIB.
--  Aman dijalankan berulang (idempoten). Hanya menyentuh setelan & tabel konfigurasi paket.
-- ============================================================================================

SELECT pg_advisory_xact_lock(20270104);

INSERT INTO public.app_settings (key, value, updated_at)
VALUES (
  'gift_limits',
  jsonb_build_object(
    'jendela_gift_hari', 7,
    'pribadi_hari', 7,
    'gift_maks_hari_chat_global', 7,
    'gift_maks_hari_komentar', 7,
    'klaim_hari', 7,
    'premium_maks_hari', 30,
    'reset_jam', 6
  ),
  now()
)
ON CONFLICT (key) DO UPDATE
SET value = jsonb_build_object(
      'jendela_gift_hari', 7,
      'pribadi_hari', 7,
      'gift_maks_hari_chat_global', 7,
      'gift_maks_hari_komentar', 7,
      'klaim_hari', 7,
      'premium_maks_hari', 30,
      'reset_jam', 6
    ),
    updated_at = now();

CREATE TABLE IF NOT EXISTS public.packages (
    id             TEXT PRIMARY KEY,
    name           TEXT NOT NULL,
    price          INTEGER NOT NULL CHECK (price > 0),
    duration_days  INTEGER NOT NULL CHECK (duration_days > 0),
    duration_label TEXT NOT NULL DEFAULT '',
    active         BOOLEAN NOT NULL DEFAULT true,
    sort_order     INTEGER NOT NULL DEFAULT 0,
    updated_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.packages ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.packages FROM anon, authenticated;

DELETE FROM public.packages
 WHERE id NOT IN ('1m', '3m', '6m', '12m', '60m', '120m', '240m', '360m');

INSERT INTO public.packages (id, name, price, duration_days, duration_label, sort_order, active)
VALUES
    ('1m',   '1 Bulan',   12000,   30,    '30 hari',    1, true),
    ('3m',   '3 Bulan',   30000,   90,    '90 hari',    2, true),
    ('6m',   '6 Bulan',   55000,   180,   '180 hari',   3, true),
    ('12m',  '12 Bulan',  99000,   360,   '360 hari',   4, true),
    ('60m',  '60 Bulan',  475000,  1800,  '1800 hari',  5, true),
    ('120m', '120 Bulan', 900000,  3600,  '3600 hari',  6, true),
    ('240m', '240 Bulan', 1700000, 7200,  '7200 hari',  7, true),
    ('360m', '360 Bulan', 2600000, 10800, '10800 hari', 8, true)
ON CONFLICT (id) DO UPDATE
SET name = EXCLUDED.name,
    price = EXCLUDED.price,
    duration_days = EXCLUDED.duration_days,
    duration_label = EXCLUDED.duration_label,
    sort_order = EXCLUDED.sort_order,
    active = true,
    updated_at = now();

NOTIFY pgrst, 'reload schema';

-- Verifikasi:
--   SELECT key, value FROM public.app_settings WHERE key = 'gift_limits';
--   SELECT id, name, price, duration_days FROM public.packages ORDER BY sort_order;
