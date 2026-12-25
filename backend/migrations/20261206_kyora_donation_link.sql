-- ============================================================================================
--  Kyora — penautan donasi Saweria ke akun Kyora
--  Aman dijalankan berulang (semua pernyataan idempotent).
-- ============================================================================================
--
--  Aturan produk:
--    Donasi hanya dianggap milik seorang pengguna bila DUA hal cocok:
--      1. kolom nama/username pada form Saweria berisi ID Kyora (public_id), dan
--      2. email donatur Saweria sama dengan email akun Kyora (case-insensitive, trim).
--    Hanya donasi dengan `link_status = 'verified'` yang tampil di leaderboard publik.
--    Donasi lain tetap disimpan di `saweria_donations` (tidak dibuang) untuk moderasi.
--
--  Kolom:
--    user_id      — id akun Kyora pemilik donasi (NULL bila tidak tertaut)
--    link_status  — 'verified' (tertaut) | 'none' (belum/tidak tertaut)
--    link_source  — keterangan cara penautan, mis. 'backfill' atau 'webhook:name+email'
-- --------------------------------------------------------------------------------------------

ALTER TABLE public.saweria_donations
  ADD COLUMN IF NOT EXISTS user_id     text,
  ADD COLUMN IF NOT EXISTS link_status text NOT NULL DEFAULT 'none',
  ADD COLUMN IF NOT EXISTS link_source text NOT NULL DEFAULT '';

CREATE INDEX IF NOT EXISTS saweria_donations_user_idx
  ON public.saweria_donations (user_id);

-- --------------------------------------------------------------------------------------------
--  Backfill baris lama.
--  Nama dinormalisasi: buang '#', kata "ID" (huruf besar/kecil), dan semua spasi; hasilnya
--  harus berupa angka murni yang sama dengan public_id seorang pengguna. Email donatur harus
--  sama (case-insensitive, trim) dengan email akun tersebut.
-- --------------------------------------------------------------------------------------------
WITH kandidat AS (
  SELECT d.id,
         nullif(regexp_replace(
           regexp_replace(
             regexp_replace(coalesce(d.donor_name, ''), '#', '', 'g'),
             '[Ii][Dd]', '', 'g'
           ),
           '\s+', '', 'g'
         ), '') AS id_kyora,
         lower(btrim(coalesce(d.donor_email, ''))) AS email_donatur
    FROM public.saweria_donations d
   WHERE d.link_status <> 'verified'
),
cocok AS (
  SELECT k.id, u.id AS user_id
    FROM kandidat k
    JOIN public.users u
      ON u.public_id IS NOT NULL
     AND u.public_id::text = k.id_kyora
   WHERE k.id_kyora ~ '^[0-9]{1,9}$'
     AND k.email_donatur <> ''
     AND lower(btrim(coalesce(u.email, ''))) = k.email_donatur
)
UPDATE public.saweria_donations d
   SET user_id     = c.user_id,
       link_status = 'verified',
       link_source = 'backfill',
       updated_at  = now()
  FROM cocok c
 WHERE d.id = c.id;

-- --------------------------------------------------------------------------------------------
--  Leaderboard donatur — versi baru.
--  HANYA baris tertaut (link_status = 'verified'), yang tidak disembunyikan, dan terverifikasi.
--  p_period: 'all' (bawaan) | 'month' | 'week'
--
--  Tipe kembalian berubah (ada `last_donation_id`), jadi fungsi lama harus dibuang lebih dulu;
--  CREATE OR REPLACE tidak boleh mengubah daftar kolom hasil.
-- --------------------------------------------------------------------------------------------
DROP FUNCTION IF EXISTS public.kyora_donation_leaderboard(text);

CREATE FUNCTION public.kyora_donation_leaderboard(p_period text DEFAULT 'all')
RETURNS TABLE (
  rank             bigint,
  donor_key        text,
  donor_name       text,
  total            bigint,
  donation_count   bigint,
  last_donation_at timestamptz,
  last_message     text,
  user_id          text,
  avatar_url       text,
  public_id        integer,
  last_donation_id text
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  WITH dasar AS (
    SELECT d.*
      FROM public.saweria_donations d
     WHERE d.link_status = 'verified'
       AND d.user_id IS NOT NULL
       AND d.hidden = false
       AND d.verified = true
       AND CASE lower(coalesce(p_period, 'all'))
             WHEN 'week'  THEN d.created_at >= date_trunc('week', now())
             WHEN 'month' THEN d.created_at >= date_trunc('month', now())
             ELSE true
           END
  ),
  agregat AS (
    SELECT d.user_id                                         AS uid,
           sum(d.amount)::bigint                             AS total,
           count(*)::bigint                                  AS jumlah,
           max(d.created_at)                                 AS terakhir,
           (array_agg(d.message    ORDER BY d.created_at DESC))[1] AS pesan,
           (array_agg(d.id         ORDER BY d.created_at DESC))[1] AS id_terakhir
      FROM dasar d
     GROUP BY d.user_id
  ),
  berperingkat AS (
    SELECT row_number() OVER (ORDER BY a.total DESC, a.terakhir ASC, a.uid ASC) AS peringkat,
           a.*
      FROM agregat a
  )
  SELECT b.peringkat,
         b.uid                                             AS donor_key,
         COALESCE(
           nullif(btrim(u.username), ''),
           nullif(btrim(u.name), ''),
           'Donatur'
         )                                                 AS donor_name,
         b.total,
         b.jumlah,
         b.terakhir,
         COALESCE(b.pesan, '')                             AS last_message,
         b.uid                                             AS user_id,
         u.avatar_url,
         u.public_id,
         b.id_terakhir                                     AS last_donation_id
    FROM berperingkat b
    LEFT JOIN public.users u ON u.id = b.uid
   ORDER BY b.peringkat
   LIMIT 100;
$$;

REVOKE ALL ON FUNCTION public.kyora_donation_leaderboard(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_donation_leaderboard(text) TO service_role;

NOTIFY pgrst, 'reload schema';

-- Verifikasi:
--   SELECT * FROM public.kyora_donation_leaderboard('all');
--   SELECT * FROM public.saweria_donations WHERE link_status = 'verified';
