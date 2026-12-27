-- Kyora — catatan sumber perolehan Premium + indeks bookmark per judul.
-- 1) `premium_events`: tiap perolehan Premium dicatat server (beli/gift/claim/panel/refund)
--    beserta status Premium SEBELUM peristiwa itu, supaya popup Unlock Premium benar lintas
--    perangkat (klaim di perangkat lain tidak dirayakan di sini; gift ke yang belum Premium
--    dirayakan; gift ke yang sudah Premium tidak; beli dirayakan). Id deterministik per
--    peristiwa (`beli:<id transaksi>`, `gift:<id gift>`, `claim:<id gift>:<user>`, …).
--    Backend juga membuat tabel ini sendiri saat runtime (SKEMA_PREMIUM), jadi migrasi ini
--    aman diulang dan tidak mengubah data yang ada.
-- 2) Indeks `bookmarks(anime_slug)`: kabar episode/chapter baru kini hanya dikirim ke user
--    yang mem-bookmark judul itu, jadi pencarian pengikut per slug harus cepat. (Di sqld
--    indeks yang sama dibuat backend lewat peta tabel di backend/server/sqld.ts.)

CREATE TABLE IF NOT EXISTS public.premium_events (
  id             TEXT PRIMARY KEY,
  user_id        TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  source         TEXT NOT NULL CHECK (source IN ('beli', 'gift', 'claim', 'panel', 'refund')),
  premium_before BOOLEAN NOT NULL DEFAULT false,
  premium_until  TIMESTAMPTZ,
  package_name   TEXT NOT NULL DEFAULT '',
  duration_days  INTEGER NOT NULL DEFAULT 0,
  from_id        TEXT NOT NULL DEFAULT '',
  created_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS premium_events_user_idx
  ON public.premium_events (user_id, created_at DESC);

ALTER TABLE public.premium_events ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS kyora_public_all ON public.premium_events;
REVOKE ALL ON public.premium_events FROM anon, authenticated;

CREATE INDEX IF NOT EXISTS bookmarks_slug_idx ON public.bookmarks (anime_slug);

NOTIFY pgrst, 'reload schema';
