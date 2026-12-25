-- ============================================================================================
--  Kyora v2 — migrasi
--  Chat antar-pengguna, Chat Global (room + channel pengumuman), sesi permanen,
--  dan kolom pendukung profil publik.
--  Aman dijalankan berulang (semua pernyataan idempotent).
-- ============================================================================================

-- ------------------------------------------------------------------- profil publik ----
-- `last_seen_at` dipakai kartu profil untuk menampilkan "terakhir dilihat".
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS last_seen_at timestamptz;
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS bio          TEXT NOT NULL DEFAULT '';

-- --------------------------------------------------------------------- chat global ----
-- Room/group global yang dikelola Developer dan otomatis tampil di semua pengguna.
--   kind = 'room'         → semua pengguna boleh menulis
--   kind = 'announcement' → hanya Developer yang boleh menulis (read-only bagi pengguna)
CREATE TABLE IF NOT EXISTS public.global_rooms (
    id           uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    slug         text        NOT NULL UNIQUE,
    name         text        NOT NULL,
    description  text        NOT NULL DEFAULT '',
    kind         text        NOT NULL DEFAULT 'room' CHECK (kind IN ('room', 'announcement')),
    icon         text        NOT NULL DEFAULT 'chat',
    sort_order   integer     NOT NULL DEFAULT 0,
    slow_seconds int NOT NULL DEFAULT 5,
    is_active    boolean     NOT NULL DEFAULT true,
    created_by   text        NOT NULL DEFAULT '',
    created_at   timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS global_rooms_active_idx ON public.global_rooms (is_active, sort_order, created_at);

-- Pesan di dalam room global. `deleted_at` dipakai untuk moderasi lunak: baris tetap ada
-- supaya balasan yang menunjuk ke pesan itu tidak menggantung, tetapi isinya disembunyikan.
CREATE TABLE IF NOT EXISTS public.global_messages (
    id         uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    room_id    uuid        NOT NULL REFERENCES public.global_rooms(id) ON DELETE CASCADE,
    user_id    text        REFERENCES public.users(id) ON DELETE SET NULL ON UPDATE CASCADE,
    body       text        NOT NULL CHECK (char_length(body) BETWEEN 1 AND 1000),
    reply_id   uuid        REFERENCES public.global_messages(id) ON DELETE SET NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz,
    deleted_at timestamptz,
    deleted_by text        NOT NULL DEFAULT ''
);
CREATE INDEX IF NOT EXISTS global_messages_room_idx ON public.global_messages (room_id, created_at DESC);
CREATE INDEX IF NOT EXISTS global_messages_user_idx ON public.global_messages (user_id, created_at DESC);

-- Penanda "sudah dibaca sampai kapan" per pengguna per room — dipakai untuk badge belum dibaca.
CREATE TABLE IF NOT EXISTS public.global_reads (
    user_id      text        NOT NULL,
    room_id      uuid        NOT NULL REFERENCES public.global_rooms(id) ON DELETE CASCADE,
    last_read_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (user_id, room_id)
);

ALTER TABLE public.global_rooms    ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.global_messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.global_reads    ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS kyora_public_all ON public.global_rooms;
DROP POLICY IF EXISTS kyora_public_all ON public.global_messages;
DROP POLICY IF EXISTS kyora_public_all ON public.global_reads;

REVOKE ALL ON public.global_rooms    FROM anon, authenticated;
REVOKE ALL ON public.global_messages FROM anon, authenticated;
REVOKE ALL ON public.global_reads    FROM anon, authenticated;

-- --------------------------------------------------- tekan "belum dibaca" untuk DM ----
-- `inbox.is_read` sudah per baris penerima, jadi tidak perlu kolom baru. Indeks kecil
-- mempercepat hitungan belum dibaca yang dipanggil tiap membuka Chat Manager.
CREATE INDEX IF NOT EXISTS inbox_unread_idx ON public.inbox (user_id, kind, is_read, created_at DESC);
CREATE INDEX IF NOT EXISTS inbox_sender_idx ON public.inbox (from_id, kind, created_at DESC);

-- ------------------------------------------------------------- sesi permanen ----
-- Sesi lama (30 hari) diperpanjang jauh ke depan; login hanya berakhir kalau pengguna
-- menekan Keluar atau akunnya diblokir.
UPDATE public.sessions SET expires_at = '2099-01-01T00:00:00Z'::timestamptz;

-- ------------------------------------------------------------ data awal room ----
INSERT INTO public.global_rooms (slug, name, description, kind, icon, sort_order, slow_seconds, created_by)
VALUES
    ('pengumuman', 'Pengumuman', 'Kabar resmi dari Developer Kyora. Hanya Developer yang bisa menulis di sini.', 'announcement', 'campaign', 0, 60, 'sistem'),
    ('global',     'Global Chat', 'Ruang ngobrol bersama semua pengguna Kyora.',                                  'room',         'chat',     1, 10, 'sistem')
ON CONFLICT (slug) DO NOTHING;

-- Room yang sudah ada disamakan jedanya ke 5 detik (jeda yang diminta untuk semua orang).
UPDATE public.global_rooms SET slow_seconds = 10 WHERE slug = 'global';

-- Verifikasi: semua tabel inti harus rls = true.
--
--     SELECT relname AS tabel, relrowsecurity AS rls FROM pg_class
--      WHERE relname IN ('users','bookmarks','history','episode_comments','app_settings',
--                        'inbox','sessions','bans','global_rooms','global_messages','global_reads')
--      ORDER BY relname;
