-- Jeda ganti profil per kolom: nama, foto profil, dan background masing-masing 1× per 24 jam.
--
-- `name_changed_at` sudah ada sejak migrasi awal; dua kolom berikut menambahkan penanda untuk
-- foto dan background supaya mengganti salah satunya tidak memakai jatah field yang lain.
-- Idempoten — aman dijalankan berulang.
SELECT pg_advisory_xact_lock(20261211);

ALTER TABLE public.users ADD COLUMN IF NOT EXISTS avatar_changed_at     TIMESTAMPTZ;
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS background_changed_at TIMESTAMPTZ;

-- Perbaikan data lama: `name_changed_at` dulu dipakai untuk jeda 1 jam. Tidak ada yang perlu
-- diubah — nilai lama tetap valid dan hanya memperpanjang jeda ke 24 jam sejak perubahan terakhir.

-- Verifikasi:
--   SELECT column_name FROM information_schema.columns
--    WHERE table_name = 'users'
--      AND column_name IN ('name_changed_at','avatar_changed_at','background_changed_at');
