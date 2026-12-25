-- Premium manual: pembeli mengunggah bukti bayar, Developer Utama menyetujui/menolak.
--
-- Tabel `premium_requests` dibaca/ditulis lewat sqld (Turso lokal) untuk data transaksi, tetapi
-- Supabase/Postgres tetap dibuat berbentuk sama supaya panel, backup, dan pemulihan konsisten.
-- Semua pernyataan idempoten (aman dijalankan berulang), tidak ada data yang dihapus.

ALTER TABLE public.premium_requests ADD COLUMN IF NOT EXISTS proof_url TEXT NOT NULL DEFAULT '';
ALTER TABLE public.premium_requests ADD COLUMN IF NOT EXISTS note TEXT NOT NULL DEFAULT '';
ALTER TABLE public.premium_requests ADD COLUMN IF NOT EXISTS status TEXT NOT NULL DEFAULT 'pending';
ALTER TABLE public.premium_requests ADD COLUMN IF NOT EXISTS rejection_reason TEXT NOT NULL DEFAULT '';
ALTER TABLE public.premium_requests ADD COLUMN IF NOT EXISTS decided_by TEXT NOT NULL DEFAULT '';
ALTER TABLE public.premium_requests ADD COLUMN IF NOT EXISTS checkout_id TEXT NOT NULL DEFAULT '';
ALTER TABLE public.premium_requests ADD COLUMN IF NOT EXISTS decided_at TIMESTAMPTZ;

-- Antrean verifikasi & riwayat per pengguna.
CREATE INDEX IF NOT EXISTS premium_requests_status_idx
  ON public.premium_requests (status, created_at DESC);
CREATE INDEX IF NOT EXISTS premium_requests_user_idx
  ON public.premium_requests (user_id, created_at DESC);

-- Bukti bayar yang sama tidak boleh dipakai dua kali.
CREATE INDEX IF NOT EXISTS premium_requests_proof_idx
  ON public.premium_requests (proof_url)
  WHERE proof_url <> '';

-- Satu pengguna hanya boleh punya satu pengajuan menunggu.
DO $$ BEGIN
  CREATE UNIQUE INDEX IF NOT EXISTS premium_requests_satu_pending_idx
    ON public.premium_requests (user_id) WHERE status = 'pending';
EXCEPTION WHEN unique_violation THEN
  RAISE NOTICE 'masih ada transaksi pending ganda, indeks unik dilewati';
END $$;

ALTER TABLE public.premium_requests ENABLE ROW LEVEL SECURITY;
