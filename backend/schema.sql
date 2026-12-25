-- ============================================================================================
--  Kyora · Skema PostgreSQL
-- ============================================================================================
--  Di VPS diterapkan otomatis oleh vps/migrasi.sh.
--  Semua pernyataan idempoten, aman dijalankan ulang.
--
--  ────────────────────────────────────────────────────────────────────────────────────────────
--  KENAPA ADA BAGIAN "KUNCI AKSES" DI BAWAH
--  ────────────────────────────────────────────────────────────────────────────────────────────
--  PostgREST memaparkan seluruh tabel di schema `public` lewat REST API (PostgREST)
--  yang bisa diakses siapa pun yang memegang **anon key** — dan anon key itu memang dirancang
--  untuk disebar ke klien. Artinya, tanpa pengaman, tabel Kyora bisa dibaca/ditulis orang lain
--  langsung lewat REST, menembus backend.
--
--  Karena itu:
--    1. Row Level Security (RLS) diaktifkan di semua tabel.
--    2. TIDAK ada policy yang dibuat → default-nya MENOLAK semua akses dari anon/authenticated.
--    3. Hak akses anon & authenticated dicabut dari tabel-tabel ini.
--
--  Aplikasi Kyora hanya boleh bicara ke backend Node (backend/server.mjs) yang memakai
--  connection string (role `postgres`, pemilik tabel) — dan pemilik tabel otomatis melewati RLS.
-- ============================================================================================

-- --------------------------------------------------------------------------------- pengguna ----
-- `id` = Google subject (`sub`), stabil dan tidak berubah walau email berubah.
CREATE TABLE IF NOT EXISTS public.users (
    id          TEXT PRIMARY KEY,
    email       TEXT NOT NULL UNIQUE,
    name        TEXT NOT NULL DEFAULT '',
    avatar_url  TEXT NOT NULL DEFAULT '',
    username    TEXT NOT NULL DEFAULT '',
    role        TEXT NOT NULL DEFAULT 'member' CHECK (role IN ('admin', 'member')),
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- --------------------------------------------------------------------------------- bookmark ----
-- ON UPDATE CASCADE: kalau subject Google sebuah akun berpindah (lihat upsertUser di
-- server.mjs), seluruh bookmark-nya ikut pindah, bukan gagal karena constraint.
CREATE TABLE IF NOT EXISTS public.bookmarks (
    user_id         TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
    anime_slug      TEXT NOT NULL,
    title           TEXT NOT NULL DEFAULT '',
    poster          TEXT NOT NULL DEFAULT '',
    type            TEXT NOT NULL DEFAULT '',
    quality         TEXT NOT NULL DEFAULT '',
    status          TEXT NOT NULL DEFAULT '',
    score           TEXT NOT NULL DEFAULT '',
    episode         TEXT NOT NULL DEFAULT '',
    total_episodes  TEXT NOT NULL DEFAULT '',
    episode_slug    TEXT NOT NULL DEFAULT '',
    source          TEXT NOT NULL DEFAULT '',
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (user_id, anime_slug)
);
CREATE INDEX IF NOT EXISTS bookmarks_user_idx ON public.bookmarks (user_id, created_at DESC);

-- ---------------------------------------------------------------------------------- riwayat ----
CREATE TABLE IF NOT EXISTS public.history (
    user_id        TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
    episode_slug   TEXT NOT NULL,
    anime_slug     TEXT NOT NULL DEFAULT '',
    anime_title    TEXT NOT NULL DEFAULT '',
    episode_title  TEXT NOT NULL DEFAULT '',
    poster         TEXT NOT NULL DEFAULT '',
    position_ms    BIGINT NOT NULL DEFAULT 0,
    duration_ms    BIGINT NOT NULL DEFAULT 0,
    updated_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (user_id, episode_slug)
);
CREATE INDEX IF NOT EXISTS history_user_idx ON public.history (user_id, updated_at DESC);

-- --------------------------------------------------------------------------------- komentar ----
-- Balasan hanya satu tingkat: `parent_id` menunjuk komentar induk (NULL = komentar utama).
CREATE TABLE IF NOT EXISTS public.episode_comments (
    id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    episode_slug  TEXT NOT NULL,
    anime_slug    TEXT NOT NULL DEFAULT '',
    user_id       TEXT REFERENCES public.users(id) ON DELETE SET NULL ON UPDATE CASCADE,
    parent_id     UUID REFERENCES public.episode_comments(id) ON DELETE CASCADE,
    body          TEXT NOT NULL CHECK (char_length(body) BETWEEN 1 AND 2000),
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at    TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS comments_episode_idx ON public.episode_comments (episode_slug, created_at DESC);
CREATE INDEX IF NOT EXISTS comments_parent_idx ON public.episode_comments (parent_id);

-- ============================================================================================
--  KUNCI AKSES: matikan jalur REST publik sebelum ada yang sempat memakainya.
-- ============================================================================================

ALTER TABLE public.users            ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.bookmarks        ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.history          ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.episode_comments ENABLE ROW LEVEL SECURITY;

-- Tidak ada CREATE POLICY sama sekali → anon & authenticated tidak punya jalan masuk.
-- Bersihkan policy lama kalau berkas ini dijalankan ulang setelah eksperimen.
DROP POLICY IF EXISTS kyora_public_all ON public.users;
DROP POLICY IF EXISTS kyora_public_all ON public.bookmarks;
DROP POLICY IF EXISTS kyora_public_all ON public.history;
DROP POLICY IF EXISTS kyora_public_all ON public.episode_comments;

REVOKE ALL ON public.users            FROM anon, authenticated;
REVOKE ALL ON public.bookmarks        FROM anon, authenticated;
REVOKE ALL ON public.history          FROM anon, authenticated;
REVOKE ALL ON public.episode_comments FROM anon, authenticated;

-- Sequence/identity tidak dipakai (semua PK eksplisit), tetapi tetap dijaga kalau nanti ada.
REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM anon, authenticated;

-- ----------------------------------------------------------------------------------- admin ----
-- Admin ditentukan oleh daftar email di backend (ADMIN_EMAILS di server.mjs); backend juga
-- otomatis menaikkan role saat profil di-upsert. Baris berikut hanya untuk memperbaiki data lama:
--
--     UPDATE public.users SET role = 'admin' WHERE email = 'gxyenndev@gmail.com';

-- ============================================================================================
--  PENGATURAN APLIKASI
-- ============================================================================================
--  Berisi hal-hal yang diubah pemilik (Gxyenn) dari dalam aplikasi dan dibaca semua pengguna:
--  pengumuman, mode perawatan, tautan sosial, dan info versi terbaru.
--
--  Bentuk `value` (JSON):
--    maintenance : {"enabled": true, "title": "...", "message": "...", "until": 1790000000000}
--    broadcast   : {"enabled": true, "title": "...", "message": "...", "link": "https://...",
--                   "linkLabel": "Buka", "delaySeconds": 3}
--    social      : {"github": "...", "instagram": "...", "youtube": "...", "whatsapp": "..."}
--    update      : {"version": "1.1", "versionCode": 2, "url": "https://...apk",
--                   "notes": "...", "mandatory": true}
CREATE TABLE IF NOT EXISTS public.app_settings (
    key        TEXT PRIMARY KEY,
    value      JSONB NOT NULL DEFAULT '{}'::jsonb,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.app_settings ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS kyora_public_all ON public.app_settings;
REVOKE ALL ON public.app_settings FROM anon, authenticated;

-- Nilai awal supaya sisi aplikasi selalu menerima bentuk yang pasti.
INSERT INTO public.app_settings (key, value) VALUES
    ('maintenance', '{"enabled": false}'::jsonb),
    ('broadcast',   '{"enabled": false}'::jsonb),
    ('social',      '{}'::jsonb),
    ('update',      '{"version": "1.0", "versionCode": 1, "mandatory": false}'::jsonb),
    -- Tautan halaman Saweria untuk tombol Donate. Webhook Saweria sudah dicabut (2026-12),
    -- jadi tidak ada stream key/secret webhook yang perlu diisi di sini.
    ('donation',    '{"saweria_url": "https://saweria.co/Gxyenn"}'::jsonb)
ON CONFLICT (key) DO NOTHING;

-- ---------------------------------------------------------------------------- hierarki admin ----
-- `added_by` mencatat siapa yang mengangkat admin tersebut.
--
-- Bedanya penting: pemilik (gxyenndev@gmail.com, tanpa `added_by`) boleh mengangkat dan mencabut
-- admin. Admin yang diangkat pemilik **tidak** boleh mengangkat admin lain — jadi penyalahgunaan
-- wewenang tidak bisa menyebar.
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS added_by TEXT;

-- Waktu terakhir nama tampilan (username) diubah.
--
-- Dipakai untuk **jeda 1 jam antar pergantian nama**. Ditegakkan di server, bukan hanya di
-- aplikasi: kalau hanya di aplikasi, jeda itu bisa dilewati dengan mengirim permintaan langsung.
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS name_changed_at TIMESTAMPTZ;

-- Waktu terakhir **foto profil** dan **background kartu profil** diubah.
--
-- Sama seperti nama: masing-masing hanya boleh diganti **sekali per 24 jam per kolom**. Satu
-- kolom per field (bukan satu penanda gabungan) supaya mengganti background tidak ikut memakan
-- jatah foto, dan sebaliknya. Ditegakkan server; aplikasi hanya menampilkan sisa jedanya.
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS avatar_changed_at     TIMESTAMPTZ;
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS background_changed_at TIMESTAMPTZ;

-- Pemilik selalu admin, tidak bisa dicabut lewat aplikasi.
UPDATE public.users SET role = 'admin' WHERE email = 'gxyenndev@gmail.com';

-- --------------------------------------------------------------------------- pemeriksaan ------
-- Verifikasi setelah migrasi (harus rls = true semua):
--
--     SELECT relname AS tabel, relrowsecurity AS rls
--       FROM pg_class WHERE relname IN
--            ('users','bookmarks','history','episode_comments','app_settings') ORDER BY relname;

-- --------------------------------------------------------------------------- pemeriksaan ------
-- Verifikasi setelah migrasi (harus rls = true untuk keempat tabel):
--
--     SELECT relname AS tabel, relrowsecurity AS rls
--       FROM pg_class WHERE relname IN
--            ('users','bookmarks','history','episode_comments') ORDER BY relname;

-- ------------------------------------------------------------------------------------ inbox ----
-- Kotak masuk per pengguna: balasan komentar dan **chat dengan pemilik**.
--
-- Kenapa satu tabel untuk dua hal: keduanya sama-sama "pesan yang ditujukan ke satu orang", dan
-- keduanya ditampilkan di panel notifikasi yang sama. Bedanya hanya `kind` dan apakah `thread_key`
-- diisi:
--
--   • kind = 'reply' → pemberitahuan bahwa komentar kita dibalas. `thread_key` kosong karena
--     balasannya hidup di dalam halaman episode, bukan percakapan pribadi.
--   • kind = 'chat'  → percakapan pribadi pengguna ↔ pemilik. `thread_key` memuat pasangan id
--     yang diurutkan (`<id-kecil>|<id-besar>`), jadi kedua arah percakapan berada di kunci yang
--     sama dan bisa diambil sebagai satu percakapan utuh.
--
-- `from_id` disimpan supaya aplikasi tahu siapa lawan bicaranya tanpa perlu memanggil backend
-- berkali-kali. Penulis pesan (dari sisi backend) selalu ditentukan ID token, bukan kiriman klien.
CREATE TABLE IF NOT EXISTS public.inbox (
  id          uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id     text        NOT NULL,
  kind        text        NOT NULL DEFAULT 'system',
  thread_key  text        NOT NULL DEFAULT '',
  title       text        NOT NULL DEFAULT '',
  body        text        NOT NULL DEFAULT '',
  ref_id      text        NOT NULL DEFAULT '',
  ref_slug    text        NOT NULL DEFAULT '',
  from_id     text        NOT NULL DEFAULT '',
  from_name   text        NOT NULL DEFAULT '',
  from_avatar text        NOT NULL DEFAULT '',
  is_read     boolean     NOT NULL DEFAULT false,
  -- Balasan pesan: id pesan yang dibalas + cuplikannya. Cuplikan disimpan supaya aplikasi bisa
  -- menampilkan kutipannya tanpa perlu meminta pesan lama (yang mungkin sudah dihapus).
  reply_id    text        NOT NULL DEFAULT '',
  reply_preview text      NOT NULL DEFAULT '',
  -- Peran pengirim saat pesan dibuat ('admin'/'member'). Disimpan supaya aplikasi bisa
  -- menampilkan centang biru tanpa perlu memanggil backend lagi.
  from_role   text        NOT NULL DEFAULT '',
  created_at  timestamptz NOT NULL DEFAULT now()
);

-- Kolom yang ditambahkan setelah tabel ini pertama kali dibuat. `CREATE TABLE IF NOT EXISTS`
-- di atas TIDAK menambahkan kolom ke tabel yang sudah ada, jadi perubahan bentuk tabel harus
-- ditulis sebagai ALTER seperti ini.
ALTER TABLE public.inbox ADD COLUMN IF NOT EXISTS reply_id      TEXT NOT NULL DEFAULT '';
ALTER TABLE public.inbox ADD COLUMN IF NOT EXISTS reply_preview TEXT NOT NULL DEFAULT '';
ALTER TABLE public.inbox ADD COLUMN IF NOT EXISTS from_role     TEXT NOT NULL DEFAULT '';

CREATE INDEX IF NOT EXISTS inbox_user_idx   ON public.inbox (user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS inbox_thread_idx ON public.inbox (thread_key, created_at);

ALTER TABLE public.inbox ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS kyora_public_all ON public.inbox;
REVOKE ALL ON public.inbox FROM anon, authenticated;

-- --------------------------------------------------------------------------------- sessions ----
-- Token sesi jangka panjang (30 hari) untuk aplikasi.
--
-- Kenapa perlu: ID token Google hanya berlaku ±1 jam, sedangkan sesi aplikasi bertahan berhari-hari.
-- Sebelumnya aplikasi mengirim ID token yang sudah kedaluwarsa, dan backend menolaknya dengan
-- "Login Google diperlukan" — padahal pengguna jelas sudah login. Sekarang, sekali setelah login,
-- aplikasi menukar ID token itu dengan **token sesi** milik Kyora sendiri yang berlaku 30 hari,
-- sehingga tidak ada lagi permintaan yang gagal hanya karena token Google sudah tua.
CREATE TABLE IF NOT EXISTS public.sessions (
  token      text        PRIMARY KEY,
  user_id    text        NOT NULL,
  email      text        NOT NULL DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now(),
  expires_at timestamptz NOT NULL
);

CREATE INDEX IF NOT EXISTS sessions_user_idx ON public.sessions (user_id);

ALTER TABLE public.sessions ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.sessions FROM anon, authenticated;

-- Menandai akun admin yang boleh membuka panel Developer, plus label/tag tampilannya.
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS tag          TEXT NOT NULL DEFAULT '';
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS is_developer BOOLEAN NOT NULL DEFAULT false;

-- ------------------------------------------------------------------------------------- bans ----
-- Daftar pemblokiran (ban) yang diatur Developer.
--
-- `until_ms = 0` berarti permanen. Alasan wajib diisi supaya pengguna yang diblokir tahu sebabnya
-- ketika popup pemblokiran muncul di aplikasinya.
CREATE TABLE IF NOT EXISTS public.bans (
  user_id   text        PRIMARY KEY,
  email     text        NOT NULL DEFAULT '',
  name      text        NOT NULL DEFAULT '',
  reason    text        NOT NULL DEFAULT '',
  until_ms  bigint      NOT NULL DEFAULT 0,
  banned_by text        NOT NULL DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.bans ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.bans FROM anon, authenticated;

-- Pemilik selalu admin (dan sekarang ada dua akun pemilik).
UPDATE public.users SET role = 'admin' WHERE email IN ('gxyenndev@gmail.com', 'gxyenn5@gmail.com');

-- Verifikasi: harus rls = true semuanya.
--
--     SELECT relname AS tabel, relrowsecurity AS rls
--       FROM pg_class WHERE relname IN
--            ('users','bookmarks','history','episode_comments','app_settings','inbox')
--       ORDER BY relname;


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
    slow_seconds integer     NOT NULL DEFAULT 3,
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
    ('global',     'Global',     'Ruang ngobrol bersama semua pengguna Kyora.',                                    'room',         'chat',     1, 3,  'sistem')
ON CONFLICT (slug) DO NOTHING;

-- Verifikasi: semua tabel inti harus rls = true.
--
--     SELECT relname AS tabel, relrowsecurity AS rls FROM pg_class
--      WHERE relname IN ('users','bookmarks','history','episode_comments','app_settings',
--                        'inbox','sessions','bans','global_rooms','global_messages','global_reads')
--      ORDER BY relname;

-- ============================================================================================
--  Kyora v2.15 — notifikasi balasan & komentar Developer yang disematkan
--  Aman dijalankan berulang (semua pernyataan idempotent).
-- ============================================================================================

-- ------------------------------------------------------------------- perangkat (FCM) ----
-- Token notifikasi per perangkat. `enabled` = sakelar "Kabar episode baru" (siaran episode &
-- rilis); `reply_push` = sakelar "Notifikasi balasan" (komentar dibalas & pesan pribadi).
-- Dipisah supaya mematikan salah satu tidak ikut mematikan yang lain.
CREATE TABLE IF NOT EXISTS public.device_tokens (
    token      text        PRIMARY KEY,
    user_id    text        NOT NULL,
    email      text        NOT NULL DEFAULT '',
    platform   text        NOT NULL DEFAULT 'android',
    enabled    boolean     NOT NULL DEFAULT true,
    reply_push boolean     NOT NULL DEFAULT true,
    updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS device_tokens_user_idx ON public.device_tokens (user_id, enabled);

ALTER TABLE public.device_tokens ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS kyora_public_all ON public.device_tokens;
REVOKE ALL ON public.device_tokens FROM anon, authenticated;

-- ------------------------------------------------- komentar Developer yang disematkan ----
-- Komentar sematan **nyata** milik pemilik (bisa dibalas, memakai profil aslinya), bukan kartu
-- terpisah di aplikasi. Satu sematan per episode dijaga indeks unik parsial.
ALTER TABLE public.episode_comments ADD COLUMN IF NOT EXISTS pinned boolean NOT NULL DEFAULT false;
CREATE INDEX IF NOT EXISTS comments_pinned_idx ON public.episode_comments (episode_slug, pinned);
CREATE UNIQUE INDEX IF NOT EXISTS episode_comments_one_pinned
    ON public.episode_comments (episode_slug) WHERE pinned;

-- ------------------------------------------------ peringkat Leaderboard (bingkai & tag) ----
-- Pemegang top 1–3 di Leaderboard Level dan Leaderboard Donatur otomatis memakai bingkai dan
-- tag milik posisinya. Kolomnya berisi ANGKA peringkat (1..3; 0 = bukan top 3) yang dihitung
-- server setiap papan dimuat, jadi bila pengguna turun dari top 1 ke top 2, nilai kolomnya
-- berubah menjadi 2 dan bingkai/tag yang sedang dipakai ikut berganti menjadi versi top 2.
-- Kolom ini tidak pernah ditulis klien dan tidak pernah digabung ke `avatar_frame`, sehingga
-- tidak pernah bertumpuk atau tersangkut setelah posisi di papan lepas.
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS leader_level_rank INTEGER NOT NULL DEFAULT 0;
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS leader_donor_rank INTEGER NOT NULL DEFAULT 0;
