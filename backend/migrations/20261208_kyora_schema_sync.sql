-- ============================================================================================
--  Kyora · Sinkronisasi skema penuh Edge Function <-> PostgreSQL
--  Aman dijalankan berulang (semua pernyataan idempotent).
-- ============================================================================================

SELECT pg_advisory_xact_lock(20261208);

-- 1. Kolom gaya lencana & bingkai avatar pada tabel users.
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS dev_tag_style   TEXT NOT NULL DEFAULT '';
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS admin_tag_style TEXT NOT NULL DEFAULT '';
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS avatar_frame    TEXT NOT NULL DEFAULT '';

-- 2. Tabel pemetaan MAL/AniList & data skip intro/outro + sampel lompatan pengguna.
CREATE TABLE IF NOT EXISTS public.anime_mal (
    anime_slug TEXT        PRIMARY KEY,
    mal_id     INTEGER,
    durasi     INTEGER,
    judul      TEXT        NOT NULL DEFAULT '',
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
ALTER TABLE public.anime_mal ADD COLUMN IF NOT EXISTS durasi INTEGER;

CREATE TABLE IF NOT EXISTS public.skip_times (
    id             UUID             PRIMARY KEY DEFAULT gen_random_uuid(),
    anime_slug     TEXT             NOT NULL,
    episode_number TEXT             NOT NULL DEFAULT '',
    op_start       DOUBLE PRECISION,
    op_end         DOUBLE PRECISION,
    ed_start       DOUBLE PRECISION,
    ed_end         DOUBLE PRECISION,
    sumber         TEXT             NOT NULL DEFAULT 'aniskip',
    updated_at     TIMESTAMPTZ      NOT NULL DEFAULT now(),
    UNIQUE (anime_slug, episode_number)
);
CREATE INDEX IF NOT EXISTS skip_times_slug_idx ON public.skip_times (anime_slug, episode_number);

CREATE TABLE IF NOT EXISTS public.skip_seek_samples (
    id             UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    anime_slug     TEXT        NOT NULL,
    episode_number TEXT        NOT NULL DEFAULT '',
    dari           INTEGER     NOT NULL,
    ke             INTEGER     NOT NULL,
    user_id        TEXT        NOT NULL DEFAULT '',
    created_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS skip_seek_samples_ep_idx ON public.skip_seek_samples (anime_slug, episode_number, created_at DESC);

ALTER TABLE public.anime_mal         ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.skip_times        ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.skip_seek_samples ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.anime_mal         FROM anon, authenticated;
REVOKE ALL ON public.skip_times        FROM anon, authenticated;
REVOKE ALL ON public.skip_seek_samples FROM anon, authenticated;

-- 3. Perlebar batas panjang pesan Global Chat agar multi-foto (#imgs ... + caption) aman.
DO $$
DECLARE c_name text;
BEGIN
  SELECT conname INTO c_name
  FROM pg_constraint
  WHERE conrelid = 'public.global_messages'::regclass
    AND contype = 'c'
    AND pg_get_constraintdef(oid) ILIKE '%body%';
  IF c_name IS NOT NULL THEN
    EXECUTE format('ALTER TABLE public.global_messages DROP CONSTRAINT %I', c_name);
  END IF;
  ALTER TABLE public.global_messages
    ADD CONSTRAINT global_messages_body_check CHECK (char_length(body) BETWEEN 1 AND 2000);
EXCEPTION WHEN undefined_table THEN
  NULL;
END $$;

-- 4. Tutup akses langsung client pada tabel user_xp bila sudah ada.
DO $$
BEGIN
  REVOKE ALL ON public.user_xp FROM anon, authenticated;
EXCEPTION WHEN undefined_table THEN
  NULL;
END $$;

NOTIFY pgrst, 'reload schema';
