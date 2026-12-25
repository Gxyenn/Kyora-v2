-- ============================================================================================
--  Kyora · ID publik BERURUTAN sesuai urutan pendaftaran
-- ============================================================================================
--  Sebelumnya pengguna biasa mendapat ID acak 6–9 digit (lihat 20261007_kyora_public_id.sql).
--  Sekarang:
--    • pengguna biasa : 1, 2, 3, … sesuai urutan pendaftaran (bukan acak lagi);
--    • pemilik asli   : tetap 99999;
--    • Developer/admin: tetap nomor pendek 9–99998 seperti sebelumnya.
--
--  Nomor urut diambil dari SEQUENCE, jadi dua pendaftaran yang bersamaan tidak mungkin
--  mendapat nomor yang sama. Nomor yang sudah dipakai Developer dilewati.
--
--  Aman dijalankan berulang: semua pernyataan idempotent, dan penomoran ulang selalu
--  menghasilkan urutan yang sama (diurutkan menurut `created_at`).
-- ============================================================================================

-- ── 1. Sequence nomor urut ────────────────────────────────────────────────────────────────
CREATE SEQUENCE IF NOT EXISTS public.users_public_id_urut AS integer START WITH 1;

-- ── 2. Pemilik asli selalu 99999 ──────────────────────────────────────────────────────────
-- Lepaskan dulu nomor itu dari baris lain (kalau ada) supaya indeks unik tidak menolak.
UPDATE public.users
   SET public_id = NULL
 WHERE public_id = 99999
   AND lower(email) <> 'gxyenndev@gmail.com';

UPDATE public.users
   SET public_id = 99999
 WHERE lower(email) = 'gxyenndev@gmail.com';

-- ── 3. Developer / admin: pertahankan nomor pendek 9–99998 ────────────────────────────────
-- ID di luar rentang itu (mis. sisa nomor acak lama) dilepas lalu diganti nomor pendek.
UPDATE public.users
   SET public_id = NULL
 WHERE lower(email) <> 'gxyenndev@gmail.com'
   AND (is_developer = true OR lower(coalesce(tag, '')) = 'developer' OR role = 'admin')
   AND (public_id IS NULL OR public_id < 9 OR public_id > 99998);

DO $$
DECLARE
  baris RECORD;
  nomor integer;
BEGIN
  FOR baris IN
    SELECT id FROM public.users
     WHERE public_id IS NULL
       AND lower(email) <> 'gxyenndev@gmail.com'
       AND (is_developer = true OR lower(coalesce(tag, '')) = 'developer' OR role = 'admin')
     ORDER BY created_at, id
  LOOP
    nomor := 99998;
    WHILE EXISTS (SELECT 1 FROM public.users WHERE public_id = nomor) LOOP
      nomor := nomor - 1;
    END LOOP;
    UPDATE public.users SET public_id = nomor WHERE id = baris.id;
  END LOOP;
END $$;

-- ── 4. Pengguna biasa: nomor berurutan 1, 2, 3, … ─────────────────────────────────────────
-- Dilepas lebih dulu supaya penomoran ulang tidak bentrok dengan indeks unik.
UPDATE public.users
   SET public_id = NULL
 WHERE lower(email) <> 'gxyenndev@gmail.com'
   AND NOT (is_developer = true OR lower(coalesce(tag, '')) = 'developer' OR role = 'admin');

DO $$
DECLARE
  baris RECORD;
  nomor integer := 1;
BEGIN
  FOR baris IN
    SELECT id FROM public.users
     WHERE public_id IS NULL
       AND lower(email) <> 'gxyenndev@gmail.com'
       AND NOT (is_developer = true OR lower(coalesce(tag, '')) = 'developer' OR role = 'admin')
     ORDER BY created_at NULLS LAST, id
  LOOP
    -- Lewati nomor yang sudah dipakai Developer/pemilik.
    WHILE EXISTS (SELECT 1 FROM public.users WHERE public_id = nomor) LOOP
      nomor := nomor + 1;
    END LOOP;
    UPDATE public.users SET public_id = nomor WHERE id = baris.id;
    nomor := nomor + 1;
  END LOOP;
END $$;

-- Sequence dilanjutkan setelah nomor urut terakhir yang dipakai.
-- Hanya nomor pengguna biasa yang dihitung — nomor Developer (99996, 99997, …) tidak boleh
-- membuat nomor urut berikutnya melompat ke 100000.
SELECT setval(
  'public.users_public_id_urut',
  GREATEST(
    (
      SELECT COALESCE(MAX(public_id), 0)
        FROM public.users
       WHERE lower(email) <> 'gxyenndev@gmail.com'
         AND NOT (is_developer = true OR lower(coalesce(tag, '')) = 'developer' OR role = 'admin')
    ),
    0
  ) + 1,
  false
);

-- ── 5. Fungsi alokasi nomor (dipakai Edge Function `kyora`) ───────────────────────────────
CREATE OR REPLACE FUNCTION public.kyora_next_public_id()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  nomor integer;
BEGIN
  LOOP
    nomor := nextval('public.users_public_id_urut');
    EXIT WHEN NOT EXISTS (SELECT 1 FROM public.users WHERE public_id = nomor);
  END LOOP;
  RETURN nomor;
END;
$$;

REVOKE ALL ON FUNCTION public.kyora_next_public_id() FROM PUBLIC;
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    REVOKE ALL ON FUNCTION public.kyora_next_public_id() FROM anon;
  END IF;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    REVOKE ALL ON FUNCTION public.kyora_next_public_id() FROM authenticated;
  END IF;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'service_role') THEN
    GRANT EXECUTE ON FUNCTION public.kyora_next_public_id() TO service_role;
  END IF;
END $$;

-- Supaya fungsi baru langsung dikenal PostgREST.
NOTIFY pgrst, 'reload schema';

-- Verifikasi:
--   SELECT public_id, email, role, is_developer, tag
--     FROM public.users ORDER BY public_id NULLS LAST;
