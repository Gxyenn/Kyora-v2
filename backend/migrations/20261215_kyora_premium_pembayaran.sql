-- Perbaikan alur pembayaran Premium (QRIS dinamis + webhook DANA).
--
-- Tabel transaksi Premium memang dibaca/ditulis lewat Turso (lihat
-- backend/server/sqld.ts), migrasi ini menjaga Supabase tetap punya bentuk yang
-- sama: indeks pengaman approve ganda, indeks pencocokan nominal, dan tabel audit notifikasi.
-- Semua pernyataan idempoten (aman dijalankan berulang), tidak ada tabel/data yang dijatuhkan.

-- 1) Satu checkout hanya boleh menghasilkan satu transaksi Premium.
--    Inilah pengaman terakhir idempotensi: webhook DANA yang dikirim dua kali tidak bisa
--    membuat dua transaksi untuk checkout yang sama.
DO $$ BEGIN
  CREATE UNIQUE INDEX IF NOT EXISTS premium_requests_checkout_unik
    ON public.premium_requests (checkout_id)
    WHERE checkout_id <> '';
EXCEPTION WHEN unique_violation THEN
  RAISE NOTICE 'masih ada checkout_id ganda, indeks unik dilewati';
END $$;

-- 2) Webhook DANA mencocokkan pembayaran lewat nominal + waktu, jadi keduanya diindeks.
CREATE INDEX IF NOT EXISTS premium_checkouts_amount_idx
  ON public.premium_checkouts (amount, created_at DESC);

-- 3) Audit notifikasi DANA: nominal yang terbaca, hasil pencocokan, dan cuplikan teks.
--    Dipakai untuk menjawab "kenapa pembayaran tidak masuk" tanpa menebak.
CREATE TABLE IF NOT EXISTS public.premium_payment_log (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  nominal     INTEGER NOT NULL DEFAULT 0,
  hasil       TEXT NOT NULL DEFAULT '',
  checkout_id TEXT NOT NULL DEFAULT '',
  teks        TEXT NOT NULL DEFAULT '',
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS premium_payment_log_created_idx
  ON public.premium_payment_log (created_at DESC);

ALTER TABLE public.premium_payment_log ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.premium_payment_log FROM anon, authenticated;
