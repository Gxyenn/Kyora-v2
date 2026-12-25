-- ============================================================================================
--  Kyora — pembayaran Premium lewat Midtrans (Snap) + jejak pencabutan Premium
-- ============================================================================================
--  Data transaksi Premium dibaca/ditulis lewat sqld (lihat backend/server/sqld.ts, tabel
--  `premium_midtrans` dan `premium_revokes` dibuat otomatis di sana). Migrasi ini menjaga
--  Postgres tetap berbentuk sama supaya panel, backup, dan pemulihan konsisten.
--  Semua pernyataan idempoten, tidak ada data yang dihapus.
--
--  premium_midtrans.status : pending | paid | failed | expired | refunded | revoked
--  premium_midtrans.order_id dipakai juga sebagai premium_requests.checkout_id, jadi satu pesanan
--  hanya bisa menghasilkan satu transaksi Premium (indeks unik premium_requests_checkout_unik).
-- ============================================================================================

CREATE TABLE IF NOT EXISTS public.premium_midtrans (
  order_id        TEXT PRIMARY KEY,
  user_id         TEXT NOT NULL,
  package_id      TEXT NOT NULL DEFAULT '',
  package_name    TEXT NOT NULL DEFAULT '',
  duration_days   INTEGER NOT NULL DEFAULT 0,
  amount          INTEGER NOT NULL DEFAULT 0,
  status          TEXT NOT NULL DEFAULT 'pending',
  midtrans_status TEXT NOT NULL DEFAULT '',
  payment_type    TEXT NOT NULL DEFAULT '',
  transaction_id  TEXT NOT NULL DEFAULT '',
  fraud_status    TEXT NOT NULL DEFAULT '',
  snap_token      TEXT NOT NULL DEFAULT '',
  redirect_url    TEXT NOT NULL DEFAULT '',
  revoke_note     TEXT NOT NULL DEFAULT '',
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  expires_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  paid_at         TIMESTAMPTZ,
  revoked_at      TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS premium_midtrans_user_idx   ON public.premium_midtrans (user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS premium_midtrans_status_idx ON public.premium_midtrans (status, created_at DESC);
ALTER TABLE public.premium_midtrans ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.premium_midtrans FROM anon, authenticated;

-- Jejak audit pencabutan Premium dari Panel Transaksi (jenis: penuh | sebagian).
CREATE TABLE IF NOT EXISTS public.premium_revokes (
  id         TEXT PRIMARY KEY,
  user_id    TEXT NOT NULL,
  oleh       TEXT NOT NULL DEFAULT '',
  alasan     TEXT NOT NULL DEFAULT '',
  order_id   TEXT NOT NULL DEFAULT '',
  jenis      TEXT NOT NULL DEFAULT 'penuh',
  hari       INTEGER NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS premium_revokes_user_idx ON public.premium_revokes (user_id, created_at DESC);
ALTER TABLE public.premium_revokes ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.premium_revokes FROM anon, authenticated;

NOTIFY pgrst, 'reload schema';
