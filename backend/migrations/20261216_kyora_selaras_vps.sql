-- ============================================================================================
--  Kyora · Penyelarasan skema untuk server VPS tunggal (Postgres + PostgREST + sqld)
--
--  Latar belakang: backend menambahkan beberapa kolom/tabel langsung saat boot (bukan lewat
--  berkas migrasi), sehingga database yang dibuat dari backend/schema.sql + daftar migrasi
--  bisa berbeda dari database produksi yang sedang berjalan. Selisih itu membuat vps/migrasi.sh
--  "buta" terhadap bentuk tabel yang sebenarnya. Berkas ini menutup selisih tersebut.
--
--  Semua pernyataan idempotent dan aman dijalankan pada database yang sudah berisi data:
--    • kolom baru memakai ADD COLUMN IF NOT EXISTS;
--    • perubahan tipe hanya dikerjakan bila tipenya masih berbeda, dan memakai USING;
--    • konversi id UUID → BIGINT dibuat lewat DO + pemeriksaan information_schema.
--  Tidak ada baris yang dihapus.
-- ============================================================================================

SELECT pg_advisory_xact_lock(20261216);

-- ------------------------------------------------------------------------------ users --------
-- `activity_public` (sakelar "aktivitas publik" di halaman profil) selama ini hanya dibuat oleh
-- backend saat boot (backend/server/index.ts), jadi dump/migrasi tidak pernah tahu kolom ini ada.
-- Nilai bawaan TRUE = aktivitas terlihat, sama seperti perilaku backend.
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS activity_public BOOLEAN NOT NULL DEFAULT TRUE;

-- ------------------------------------------------------- skip_times / skip_seek_samples ------
-- Database produksi memakai id BIGINT + sequence, sedangkan repo membuatnya UUID.
-- Keduanya tidak bisa di-ALTER ... USING (tidak ada cast uuid → bigint), jadi id UUID diganti
-- dengan kolom BIGINT baru yang diisi berurutan, lalu kolom lama dibuang.
-- Id ini hanya dipakai internal (aplikasi mencari baris lewat anime_slug + episode_number),
-- jadi penomoran ulang aman.
DO $selaras$
DECLARE
  jenis text;
BEGIN
  -- ---------------------------------------------------------------- skip_times.id
  SELECT data_type INTO jenis FROM information_schema.columns
   WHERE table_schema = 'public' AND table_name = 'skip_times' AND column_name = 'id';

  IF jenis = 'uuid' THEN
    CREATE SEQUENCE IF NOT EXISTS public.skip_times_id_seq;
    ALTER TABLE public.skip_times DROP CONSTRAINT IF EXISTS skip_times_pkey;
    ALTER TABLE public.skip_times ALTER COLUMN id DROP DEFAULT;
    ALTER TABLE public.skip_times RENAME COLUMN id TO id_lama;
    ALTER TABLE public.skip_times ADD COLUMN id BIGINT;
    UPDATE public.skip_times SET id = nextval('public.skip_times_id_seq');
    ALTER TABLE public.skip_times ALTER COLUMN id SET DEFAULT nextval('public.skip_times_id_seq');
    ALTER TABLE public.skip_times ALTER COLUMN id SET NOT NULL;
    ALTER TABLE public.skip_times ADD CONSTRAINT skip_times_pkey PRIMARY KEY (id);
    ALTER TABLE public.skip_times DROP COLUMN id_lama;
    -- Baru setelah kolom lama dibuang: kalau tidak, sequence ikut terhapus bersama id_lama.
    ALTER SEQUENCE public.skip_times_id_seq OWNED BY public.skip_times.id;
    PERFORM setval('public.skip_times_id_seq',
                   GREATEST(COALESCE((SELECT max(id) FROM public.skip_times), 0), 1),
                   COALESCE((SELECT max(id) FROM public.skip_times), 0) > 0);
  END IF;

  -- ------------------------------------------------------- skip_seek_samples.id
  SELECT data_type INTO jenis FROM information_schema.columns
   WHERE table_schema = 'public' AND table_name = 'skip_seek_samples' AND column_name = 'id';

  IF jenis = 'uuid' THEN
    CREATE SEQUENCE IF NOT EXISTS public.skip_seek_samples_id_seq;
    ALTER TABLE public.skip_seek_samples DROP CONSTRAINT IF EXISTS skip_seek_samples_pkey;
    ALTER TABLE public.skip_seek_samples ALTER COLUMN id DROP DEFAULT;
    ALTER TABLE public.skip_seek_samples RENAME COLUMN id TO id_lama;
    ALTER TABLE public.skip_seek_samples ADD COLUMN id BIGINT;
    UPDATE public.skip_seek_samples SET id = nextval('public.skip_seek_samples_id_seq');
    ALTER TABLE public.skip_seek_samples ALTER COLUMN id SET DEFAULT nextval('public.skip_seek_samples_id_seq');
    ALTER TABLE public.skip_seek_samples ALTER COLUMN id SET NOT NULL;
    ALTER TABLE public.skip_seek_samples ADD CONSTRAINT skip_seek_samples_pkey PRIMARY KEY (id);
    ALTER TABLE public.skip_seek_samples DROP COLUMN id_lama;
    -- Baru setelah kolom lama dibuang: kalau tidak, sequence ikut terhapus bersama id_lama.
    ALTER SEQUENCE public.skip_seek_samples_id_seq OWNED BY public.skip_seek_samples.id;
    PERFORM setval('public.skip_seek_samples_id_seq',
                   GREATEST(COALESCE((SELECT max(id) FROM public.skip_seek_samples), 0), 1),
                   COALESCE((SELECT max(id) FROM public.skip_seek_samples), 0) > 0);
  END IF;
END
$selaras$;

-- Waktu intro/outro: produksi memakai REAL (float4), repo DOUBLE PRECISION (float8).
-- Diselaraskan ke REAL supaya skema hasil migrasi sama dengan database yang berjalan.
-- Nilainya detik dengan pecahan milidetik, jadi rentang float4 sudah lebih dari cukup.
DO $selaras$
DECLARE
  r record;
BEGIN
  FOR r IN
    SELECT table_name, column_name FROM information_schema.columns
     WHERE table_schema = 'public'
       AND table_name IN ('skip_times', 'skip_seek_samples')
       AND column_name IN ('op_start', 'op_end', 'ed_start', 'ed_end')
       AND data_type = 'double precision'
  LOOP
    EXECUTE format('ALTER TABLE public.%I ALTER COLUMN %I TYPE real USING %I::real',
                   r.table_name, r.column_name, r.column_name);
  END LOOP;
END
$selaras$;

-- --------------------------------------------------------------------------- catatan ---------
-- Tabel-tabel yang hanya ada di sqld (kyora_meta, premium_gifts, premium_gift_claims,
-- premium_hidden) TIDAK dibuat di sini: skemanya milik backend/server/sqld.ts dan dibuat
-- otomatis oleh sqld saat backend pertama menyala.
