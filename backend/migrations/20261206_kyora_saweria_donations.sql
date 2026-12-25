-- ============================================================================================
--  Kyora — donasi Saweria & leaderboard donatur
--  Aman dijalankan berulang (semua pernyataan idempotent).
-- ============================================================================================
--
--  Tabel `saweria_donations` menyimpan donasi yang masuk lewat webhook Saweria. Kolom
--  `external_id` (ID transaksi Saweria) unik supaya pengiriman ulang webhook tidak menambah
--  total donasi dua kali. Baris mentah tetap disimpan di `raw` untuk keperluan penyelidikan.
-- --------------------------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.saweria_donations (
  id           text        PRIMARY KEY DEFAULT (gen_random_uuid()::text),
  external_id  text        NOT NULL UNIQUE,
  donor_name   text        NOT NULL DEFAULT '',
  donor_email  text        NOT NULL DEFAULT '',
  amount       bigint      NOT NULL DEFAULT 0 CHECK (amount >= 0),
  message      text        NOT NULL DEFAULT '',
  created_at   timestamptz NOT NULL DEFAULT now(),
  verified     boolean     NOT NULL DEFAULT true,
  hidden       boolean     NOT NULL DEFAULT false,
  raw          jsonb       NOT NULL DEFAULT '{}'::jsonb,
  updated_at   timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS saweria_donations_created_idx
  ON public.saweria_donations (created_at DESC);
CREATE INDEX IF NOT EXISTS saweria_donations_donor_idx
  ON public.saweria_donations (lower(donor_name));
CREATE INDEX IF NOT EXISTS saweria_donations_visible_idx
  ON public.saweria_donations (hidden, created_at DESC);

ALTER TABLE public.saweria_donations ENABLE ROW LEVEL SECURITY;

-- Hanya backend (service_role) yang boleh membaca/menulis. Tidak ada policy untuk anon atau
-- authenticated: RLS tanpa policy berarti akses ditolak untuk keduanya.
REVOKE ALL ON public.saweria_donations FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.saweria_donations TO service_role;

-- --------------------------------------------------------------------------------------------
--  Leaderboard donatur.
--  p_period: 'all' (bawaan) | 'month' | 'week'
--  Mengagregasi total donasi per donatur (nama dinormalisasi huruf kecil + spasi tepi),
--  mengurutkan total terbesar, memberi peringkat, dan membatasi 100 baris.
--  Donatur dipetakan ke akun Kyora bila nama/username/email-nya cocok (opsional).
-- --------------------------------------------------------------------------------------------
-- Tipe kembalian berubah di migrasi berikutnya; hapus fungsi (bukan data) supaya bisa diulang.
DROP FUNCTION IF EXISTS public.kyora_donation_leaderboard(text);
CREATE OR REPLACE FUNCTION public.kyora_donation_leaderboard(p_period text DEFAULT 'all')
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
  public_id        integer
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  WITH dasar AS (
    SELECT d.*
      FROM public.saweria_donations d
     WHERE d.hidden = false
       AND d.verified = true
       AND CASE lower(coalesce(p_period, 'all'))
             WHEN 'week'  THEN d.created_at >= date_trunc('week', now())
             WHEN 'month' THEN d.created_at >= date_trunc('month', now())
             ELSE true
           END
  ),
  agregat AS (
    SELECT lower(btrim(d.donor_name))                        AS kunci,
           (array_agg(d.donor_name ORDER BY d.created_at DESC))[1] AS nama,
           sum(d.amount)::bigint                             AS total,
           count(*)::bigint                                  AS jumlah,
           max(d.created_at)                                 AS terakhir,
           (array_agg(d.message ORDER BY d.created_at DESC))[1] AS pesan
      FROM dasar d
     GROUP BY lower(btrim(d.donor_name))
  ),
  berperingkat AS (
    SELECT row_number() OVER (ORDER BY total DESC, terakhir ASC, nama ASC) AS peringkat,
           a.*
      FROM agregat a
  )
  SELECT b.peringkat,
         b.kunci,
         b.nama,
         b.total,
         b.jumlah,
         b.terakhir,
         b.pesan,
         u.id,
         u.avatar_url,
         u.public_id
    FROM berperingkat b
    LEFT JOIN LATERAL (
      SELECT x.id, x.avatar_url, x.public_id
        FROM public.users x
       WHERE lower(btrim(coalesce(nullif(x.username, ''), nullif(x.name, ''), x.email))) = b.kunci
          OR lower(btrim(x.email)) = b.kunci
          OR (x.public_id IS NOT NULL AND x.public_id::text = b.kunci)
       LIMIT 1
    ) u ON true
   ORDER BY b.peringkat
   LIMIT 100;
$$;

REVOKE ALL ON FUNCTION public.kyora_donation_leaderboard(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_donation_leaderboard(text) TO service_role;

NOTIFY pgrst, 'reload schema';

-- Verifikasi:
--   SELECT * FROM public.kyora_donation_leaderboard('all');
