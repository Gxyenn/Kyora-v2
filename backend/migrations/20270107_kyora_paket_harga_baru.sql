-- ============================================================================================
--  Kyora — harga & daftar paket Premium (menggantikan daftar gaya Wibuku)
-- ============================================================================================
--    1 Minggu  (7 hari)   Rp5.000   · bonus 500 Kyrstal
--    1 Bulan   (30 hari)  Rp10.000  · bonus 1.000 Kyrstal
--    2 Bulan   (60 hari)  Rp16.000  · bonus 3.500 Kyrstal
--    4 Bulan   (120 hari) Rp30.000  · bonus 6.500 Kyrstal
--    6 Bulan   (180 hari) Rp45.000  · bonus 10.000 Kyrstal
--    1 Tahun   (365 hari) Rp65.000  · bonus 20.000 Kyrstal
--  Bonus Kyrstal dihitung di backend (BONUS_KYRSTAL_PREMIUM). Aman dijalankan berulang.
-- ============================================================================================

SELECT pg_advisory_xact_lock(20270107);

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
 WHERE id NOT IN ('1w', '1m', '2m', '4m', '6m', '1y');

INSERT INTO public.packages (id, name, price, duration_days, duration_label, sort_order, active)
VALUES
    ('1w', '1 Minggu', 5000,  7,   '7 hari',   1, true),
    ('1m', '1 Bulan',  10000, 30,  '30 hari',  2, true),
    ('2m', '2 Bulan',  16000, 60,  '60 hari',  3, true),
    ('4m', '4 Bulan',  30000, 120, '120 hari', 4, true),
    ('6m', '6 Bulan',  45000, 180, '180 hari', 5, true),
    ('1y', '1 Tahun',  65000, 365, '365 hari', 6, true)
ON CONFLICT (id) DO UPDATE
SET name = EXCLUDED.name,
    price = EXCLUDED.price,
    duration_days = EXCLUDED.duration_days,
    duration_label = EXCLUDED.duration_label,
    sort_order = EXCLUDED.sort_order,
    active = true,
    updated_at = now();

NOTIFY pgrst, 'reload schema';
