-- ============================================================================================
--  Kyora — background profil
--
--  Semua pengguna boleh memasang foto latar di kartu profilnya. Fotonya diunggah lewat
--  layanan gambar (Imgur) dan hanya URL-nya yang disimpan di sini.
--
--  background_blur = true  → aplikasi menampilkan latar dengan efek blur.
--  background_url  = ''    → tanpa background (gradien tema bawaan).
--
--  Aman dijalankan berulang.
-- ============================================================================================

ALTER TABLE public.users ADD COLUMN IF NOT EXISTS background_url  TEXT    NOT NULL DEFAULT '';
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS background_blur BOOLEAN NOT NULL DEFAULT false;

-- Verifikasi:
--   SELECT id, username, background_url, background_blur FROM public.users
--    WHERE background_url <> '' LIMIT 20;
