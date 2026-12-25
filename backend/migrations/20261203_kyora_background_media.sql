-- ============================================================================================
--  Kyora — background profil: tipe media
--
--  background_type: 'image' | 'gif' | 'video'
--  Dipakai aplikasi untuk memilih cara menampilkan:
--    image → gambar statis, gif → animasi, video → diputar tanpa suara & berulang.
--
--  Aman dijalankan berulang.
-- ============================================================================================

ALTER TABLE public.users
    ADD COLUMN IF NOT EXISTS background_type TEXT NOT NULL DEFAULT 'image';

-- Background lama semuanya gambar statis.
UPDATE public.users SET background_type = 'image'
 WHERE background_url <> '' AND (background_type IS NULL OR background_type = '');

-- Verifikasi:
--   SELECT public_id, background_type, background_url FROM public.users
--    WHERE background_url <> '' LIMIT 20;
