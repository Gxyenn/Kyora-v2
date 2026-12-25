-- ============================================================================================
--  Kyora · v2.5x — ID publik 1–9 digit
-- ============================================================================================
--  Kolom `public_id` adalah nomor pendek yang dipakai orang lain untuk mencari akun dan
--  membagikan profil. Sebelumnya nilainya berurutan (101, 102, …) sehingga mudah ditebak dan
--  tidak sesuai permintaan.
--
--  Aturan (dijaga juga oleh Edge Function `kyora`):
--    • hanya angka, 1–9 digit, tanpa nol di depan;
--    • pemilik asli = 99999;
--    • Developer mendapat nomor pendek di rentang 9–99998;
--    • pengguna biasa mendapat nomor acak 6–9 digit (kadang nomor cantik).
--
--  Aman dijalankan berulang: semua pernyataan idempotent.
-- ============================================================================================

-- Tipe yang dipakai di project Kyora adalah INTEGER. Angka 1–9 digit (maks 999.999.999)
-- masih masuk rentang int4, jadi tidak perlu bigint.
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS public_id integer;

-- Satu nomor hanya boleh dipakai satu akun.
CREATE UNIQUE INDEX IF NOT EXISTS users_public_id_key
  ON public.users (public_id)
  WHERE public_id IS NOT NULL;

-- ── Pemilik asli selalu 99999 ──────────────────────────────────────────────────────────────
-- Lepaskan dulu nomor itu dari baris lain (kalau ada) supaya indeks unik tidak menolak.
UPDATE public.users
   SET public_id = NULL
 WHERE public_id = 99999
   AND lower(email) <> 'gxyenndev@gmail.com';

UPDATE public.users
   SET public_id = 99999
 WHERE lower(email) = 'gxyenndev@gmail.com';

-- ── Developer lain: nomor pendek 99998, 99997, … (khusus yang punya akses panel) ──────────
WITH dev AS (
  SELECT id, row_number() OVER (ORDER BY created_at, id) AS urut
    FROM public.users
   WHERE lower(email) <> 'gxyenndev@gmail.com'
     AND (is_developer = true OR lower(coalesce(tag, '')) = 'developer')
)
UPDATE public.users u
   SET public_id = (99998 - d.urut)::integer
  FROM dev d
 WHERE u.id = d.id
   AND NOT EXISTS (
     SELECT 1 FROM public.users lain WHERE lain.public_id = (99998 - d.urut)::integer
   );

-- ── Pengguna biasa: nomor acak baru 6–9 digit ─────────────────────────────────────────────
-- Nomor lama (101, 102, …) dilepas lebih dulu supaya semuanya benar-benar acak dan tidak
-- berurutan. Nomor pemilik/Developer tidak disentuh.
UPDATE public.users
   SET public_id = NULL
 WHERE lower(email) <> 'gxyenndev@gmail.com'
   AND NOT (is_developer = true OR lower(coalesce(tag, '')) = 'developer');

DO $$
DECLARE
  baris RECORD;
  nomor integer;
BEGIN
  FOR baris IN SELECT id FROM public.users WHERE public_id IS NULL LOOP
    LOOP
      -- 6–9 digit: 100000 … 999999999.
      nomor := 100000 + floor(random() * (999999999 - 100000 + 1))::integer;
      EXIT WHEN NOT EXISTS (SELECT 1 FROM public.users WHERE public_id = nomor);
    END LOOP;
    UPDATE public.users SET public_id = nomor WHERE id = baris.id;
  END LOOP;
END $$;

-- Verifikasi:
--   SELECT email, role, is_developer, tag, public_id
--     FROM public.users ORDER BY created_at;
