-- ============================================================================================
--  Kyora — foto profil, label pemilik
--  Aman dijalankan berulang (semua pernyataan idempotent).
-- ============================================================================================
--
--  1) `users.google_avatar` — foto asli dari akun Google, diingat supaya tombol "hapus foto
--     profil" bisa mengembalikannya (bukan dikosongkan sampai tanpa foto).
--  2) Label pemilik aplikasi disamakan menjadi "Developer".
-- --------------------------------------------------------------------------------------------

ALTER TABLE public.users ADD COLUMN IF NOT EXISTS google_avatar text NOT NULL DEFAULT '';

-- Isi awal: kalau foto yang tersimpan memang foto Google, jadikan itu foto aslinya.
UPDATE public.users
   SET google_avatar = avatar_url
 WHERE google_avatar = ''
   AND avatar_url ILIKE '%googleusercontent.com%';

-- Pemilik aplikasi selalu berlabel "Developer".
UPDATE public.users
   SET tag = 'Developer'
 WHERE email IN ('gxyenndev@gmail.com', 'gxyenn5@gmail.com')
   AND (tag IS NULL OR tag = '');

-- Verifikasi:
--   SELECT email, tag, google_avatar FROM public.users WHERE tag = 'Developer';
