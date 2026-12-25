-- Kyora Premium & Panel TRX schema
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS premium_until TIMESTAMPTZ;
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS premium_started_at TIMESTAMPTZ;
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS premium_package TEXT NOT NULL DEFAULT '';

CREATE TABLE IF NOT EXISTS public.premium_requests (
  id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id          TEXT NOT NULL,
  proof_url        TEXT NOT NULL DEFAULT '',
  note             TEXT NOT NULL DEFAULT '',
  package_id       TEXT NOT NULL DEFAULT '1m',
  package_name     TEXT NOT NULL DEFAULT '1 Bulan',
  duration_days    INTEGER NOT NULL DEFAULT 30,
  amount           INTEGER NOT NULL DEFAULT 5000,
  status           TEXT NOT NULL DEFAULT 'pending',
  rejection_reason TEXT NOT NULL DEFAULT '',
  decided_by       TEXT NOT NULL DEFAULT '',
  checkout_id      TEXT NOT NULL DEFAULT '',
  created_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
  decided_at       TIMESTAMPTZ
);

ALTER TABLE public.premium_requests ADD COLUMN IF NOT EXISTS package_id TEXT NOT NULL DEFAULT '1m';
ALTER TABLE public.premium_requests ADD COLUMN IF NOT EXISTS package_name TEXT NOT NULL DEFAULT '1 Bulan';
ALTER TABLE public.premium_requests ADD COLUMN IF NOT EXISTS duration_days INTEGER NOT NULL DEFAULT 30;
ALTER TABLE public.premium_requests ADD COLUMN IF NOT EXISTS rejection_reason TEXT NOT NULL DEFAULT '';
ALTER TABLE public.premium_requests ADD COLUMN IF NOT EXISTS decided_by TEXT NOT NULL DEFAULT '';
ALTER TABLE public.premium_requests ADD COLUMN IF NOT EXISTS checkout_id TEXT NOT NULL DEFAULT '';

CREATE INDEX IF NOT EXISTS premium_requests_status_idx ON public.premium_requests (status, created_at DESC);
CREATE INDEX IF NOT EXISTS premium_requests_user_idx ON public.premium_requests (user_id, created_at DESC);
ALTER TABLE public.premium_requests ENABLE ROW LEVEL SECURITY;

CREATE TABLE IF NOT EXISTS public.premium_checkouts (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id       TEXT NOT NULL,
  package_id    TEXT NOT NULL,
  package_name  TEXT NOT NULL,
  duration_days INTEGER NOT NULL,
  amount        INTEGER NOT NULL,
  qris_payload  TEXT NOT NULL,
  status        TEXT NOT NULL DEFAULT 'created',
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS premium_checkouts_user_idx ON public.premium_checkouts (user_id, created_at DESC);
ALTER TABLE public.premium_checkouts ENABLE ROW LEVEL SECURITY;

-- Satu pengguna hanya boleh punya satu transaksi menunggu (menahan kiriman ganda bersamaan).
DO $$ BEGIN
  CREATE UNIQUE INDEX IF NOT EXISTS premium_requests_satu_pending_idx
    ON public.premium_requests (user_id) WHERE status = 'pending';
EXCEPTION WHEN unique_violation THEN
  RAISE NOTICE 'masih ada transaksi pending ganda, indeks unik dilewati';
END $$;
