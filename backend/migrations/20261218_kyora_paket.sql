-- ============================================================================================
--  Kyora — daftar paket Premium untuk panel VPS
-- ============================================================================================
--  Backend menyimpan daftar paket sebagai konstanta (PREMIUM_PACKAGES di
--  backend/server/index.ts) karena harga ikut menentukan QRIS dinamis. Tabel ini adalah
--  salinan baca-saja untuk panel VPS, supaya pratinjau paket bisa dibaca langsung dari
--  database tanpa menebak isi kode.
--
--  Sumber kebenaran tetap konstanta backend. Saat harga berubah di kode, perbarui juga
--  baris di sini lewat migrasi BARU (jangan mengubah berkas migrasi lama).
--
--  Aman dijalankan berulang: tidak ada data pengguna yang disentuh.
-- ============================================================================================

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

INSERT INTO public.packages (id, name, price, duration_days, duration_label, sort_order) VALUES
    ('1w', '1 Minggu', 5000,  7,   '1 Minggu', 1),
    ('1m', '1 Bulan',  10000, 30,  '1 Bulan',  2),
    ('2m', '2 Bulan',  15000, 60,  '2 Bulan',  3),
    ('4m', '4 Bulan',  30000, 120, '4 Bulan',  4),
    ('6m', '6 Bulan',  45000, 180, '6 Bulan',  5),
    ('1y', '1 Tahun',  65000, 365, '1 Tahun',  6)
ON CONFLICT (id) DO NOTHING;

NOTIFY pgrst, 'reload schema';

-- Verifikasi:
--   SELECT id, name, price, duration_days FROM public.packages ORDER BY sort_order;
