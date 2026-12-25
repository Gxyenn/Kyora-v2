-- ============================================================================================
--  Kyora · SQL PENUH + DATA DASAR (basic)
-- ============================================================================================
--  BERKAS HASIL GABUNGAN — JANGAN DIEDIT TANGAN.
--  Sumber: backend/schema.sql + backend/migrations/*.sql sesuai urutan vps/migrasi.sh,
--  ditambah data dasar yang memang dipakai aplikasi (app_settings, room Chat Global, paket).
--
--  Cara pakai (database Kosong):
--      psql -v ON_ERROR_STOP=1 -1 -f sql/penuh-basic.sql
--  Di VPS, jalankan lewat panel: Database & Backup -> Run SQL, atau:
--      ./vps/sql-jalan.sh
--
--  Berkas ini mencatat dirinya ke kyora_infra.migrasi, sehingga vps/migrasi.sh tahu bahwa
--  skema dasar sudah terpasang dan tidak menjalankan ulang migrasi lama (yang bisa menomori
--  ulang public_id pengguna).
--
--  Tidak ada perintah DROP TABLE / DELETE. Aman untuk database kosong; untuk database yang
--  sudah berisi data, gunakan sql-jalan.sh yang melewati baseline ini.
-- ============================================================================================

-- Peran Supabase dibuat bila belum ada, supaya REVOKE/GRANT di bawah tidak gagal di Postgres
-- kosong. Di VPS, peran ini biasanya sudah dibuat oleh vps/init/00-roles.sh.
DO $peran$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    CREATE ROLE anon NOLOGIN;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    CREATE ROLE authenticated NOLOGIN;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'service_role') THEN
    CREATE ROLE service_role NOLOGIN BYPASSRLS;
  END IF;
END
$peran$;

GRANT USAGE ON SCHEMA public TO anon, authenticated, service_role;

-- Pencatat berkas SQL yang sudah diterapkan (dipakai vps/sql-jalan.sh).
CREATE TABLE IF NOT EXISTS public.skema_terpasang (
    nama            TEXT PRIMARY KEY,
    checksum        TEXT NOT NULL DEFAULT '',
    keterangan      TEXT NOT NULL DEFAULT '',
    diterapkan_pada TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE SCHEMA IF NOT EXISTS kyora_infra;
CREATE TABLE IF NOT EXISTS kyora_infra.migrasi (
    nama  TEXT PRIMARY KEY,
    waktu TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ============================================================================================
--  BAGIAN 1 — SKEMA DASAR
-- ============================================================================================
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


-- ============================================================================================
--  BAGIAN 2 — MIGRASI (urutan sama dengan vps/migrasi.sh)
-- ============================================================================================

-- --------------------------------------------------------------------------- 20260926_kyora_v2.sql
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

-- --------------------------------------------------------------------------- 20260928_kyora_reply_push_pinned.sql
-- ============================================================================================
--  Kyora — notifikasi balasan & komentar Developer yang disematkan
--  Aman dijalankan berulang (semua pernyataan idempotent).
-- ============================================================================================
--
--  1) `device_tokens.reply_push` — sakelar "Notifikasi balasan" (komentar dibalas & pesan
--     pribadi). Terpisah dari `enabled` yang mengatur siaran episode/rilis, supaya mematikan
--     salah satu tidak ikut mematikan yang lain.
--
--  2) `episode_comments.pinned` — komentar Developer yang disematkan menjadi **komentar nyata**
--     milik pemilik, sehingga bisa dibalas, memakai profil aslinya, dan tidak lagi tampil
--     sebagai kartu/popup terpisah. Satu sematan per episode dijaga indeks unik parsial.
-- --------------------------------------------------------------------------------------------

ALTER TABLE public.device_tokens
    ADD COLUMN IF NOT EXISTS reply_push boolean NOT NULL DEFAULT true;

ALTER TABLE public.episode_comments
    ADD COLUMN IF NOT EXISTS pinned boolean NOT NULL DEFAULT false;

CREATE INDEX IF NOT EXISTS comments_pinned_idx
    ON public.episode_comments (episode_slug, pinned);

-- Satu komentar sematan per episode (bukan per beberapa baris kalau ada permintaan bersamaan).
CREATE UNIQUE INDEX IF NOT EXISTS episode_comments_one_pinned
    ON public.episode_comments (episode_slug)
    WHERE pinned;

-- Verifikasi:
--   SELECT episode_slug, pinned FROM public.episode_comments WHERE pinned LIMIT 10;

-- --------------------------------------------------------------------------- 20260929_kyora_avatar_owner.sql
-- ============================================================================================
--  Kyora — foto profil, label pemilik
--  Aman dijalankan berulang (semua pernyataan idempotent).
-- ============================================================================================
--
--  1) `users.google_avatar` — foto asli dari akun Google, diingat supaya tombol "hapus foto
--     profil" bisa mengembalikannya (bukan dikosongkan sampai tanpa foto).
--  2) Label pemilik aplikasi disamakan menjadi "Developer".
-- --------------------------------------------------------------------------------------------

ALTER TABLE public.users ADD COLUMN IF NOT EXISTS google_avatar text NOT NULL DEFAULT '';

-- Isi awal: kalau foto yang tersimpan memang foto Google, jadikan itu foto aslinya.
UPDATE public.users
   SET google_avatar = avatar_url
 WHERE google_avatar = ''
   AND avatar_url ILIKE '%googleusercontent.com%';

-- Pemilik aplikasi selalu berlabel "Developer".
UPDATE public.users
   SET tag = 'Developer'
 WHERE email IN ('gxyenndev@gmail.com', 'gxyenn5@gmail.com')
   AND (tag IS NULL OR tag = '');

-- Verifikasi:
--   SELECT email, tag, google_avatar FROM public.users WHERE tag = 'Developer';

-- --------------------------------------------------------------------------- 20261007_kyora_public_id.sql
-- ============================================================================================
--  Kyora · v2.5x — ID publik 1–9 digit
-- ============================================================================================
--  Kolom `public_id` adalah nomor pendek yang dipakai orang lain untuk mencari akun dan
--  membagikan profil. Sebelumnya nilainya berurutan (101, 102, …) sehingga mudah ditebak dan
--  tidak sesuai permintaan.
--
--  Aturan (dijaga juga oleh Edge Function `kyora`):
--    • hanya angka, 1–9 digit, tanpa nol di depan;
--    • pemilik asli = 99999;
--    • Developer mendapat nomor pendek di rentang 9–99998;
--    • pengguna biasa mendapat nomor acak 6–9 digit (kadang nomor cantik).
--
--  Aman dijalankan berulang: semua pernyataan idempotent.
-- ============================================================================================

-- Tipe yang dipakai di project Kyora adalah INTEGER. Angka 1–9 digit (maks 999.999.999)
-- masih masuk rentang int4, jadi tidak perlu bigint.
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS public_id integer;

-- Satu nomor hanya boleh dipakai satu akun.
CREATE UNIQUE INDEX IF NOT EXISTS users_public_id_key
  ON public.users (public_id)
  WHERE public_id IS NOT NULL;

-- ── Pemilik asli selalu 99999 ──────────────────────────────────────────────────────────────
-- Lepaskan dulu nomor itu dari baris lain (kalau ada) supaya indeks unik tidak menolak.
UPDATE public.users
   SET public_id = NULL
 WHERE public_id = 99999
   AND lower(email) <> 'gxyenndev@gmail.com';

UPDATE public.users
   SET public_id = 99999
 WHERE lower(email) = 'gxyenndev@gmail.com';

-- ── Developer lain: nomor pendek 99998, 99997, … (khusus yang punya akses panel) ──────────
WITH dev AS (
  SELECT id, row_number() OVER (ORDER BY created_at, id) AS urut
    FROM public.users
   WHERE lower(email) <> 'gxyenndev@gmail.com'
     AND (is_developer = true OR lower(coalesce(tag, '')) = 'developer')
)
UPDATE public.users u
   SET public_id = (99998 - d.urut)::integer
  FROM dev d
 WHERE u.id = d.id
   AND NOT EXISTS (
     SELECT 1 FROM public.users lain WHERE lain.public_id = (99998 - d.urut)::integer
   );

-- ── Pengguna biasa: nomor acak baru 6–9 digit ─────────────────────────────────────────────
-- Nomor lama (101, 102, …) dilepas lebih dulu supaya semuanya benar-benar acak dan tidak
-- berurutan. Nomor pemilik/Developer tidak disentuh.
UPDATE public.users
   SET public_id = NULL
 WHERE lower(email) <> 'gxyenndev@gmail.com'
   AND NOT (is_developer = true OR lower(coalesce(tag, '')) = 'developer');

DO $$
DECLARE
  baris RECORD;
  nomor integer;
BEGIN
  FOR baris IN SELECT id FROM public.users WHERE public_id IS NULL LOOP
    LOOP
      -- 6–9 digit: 100000 … 999999999.
      nomor := 100000 + floor(random() * (999999999 - 100000 + 1))::integer;
      EXIT WHEN NOT EXISTS (SELECT 1 FROM public.users WHERE public_id = nomor);
    END LOOP;
    UPDATE public.users SET public_id = nomor WHERE id = baris.id;
  END LOOP;
END $$;

-- Verifikasi:
--   SELECT email, role, is_developer, tag, public_id
--     FROM public.users ORDER BY created_at;

-- --------------------------------------------------------------------------- 20261203_kyora_profile_background.sql
-- ============================================================================================
--  Kyora — background profil
--
--  Semua pengguna boleh memasang foto latar di kartu profilnya. Fotonya diunggah lewat
--  layanan gambar (Imgur) dan hanya URL-nya yang disimpan di sini.
--
--  background_blur = true  → aplikasi menampilkan latar dengan efek blur.
--  background_url  = ''    → tanpa background (gradien tema bawaan).
--
--  Aman dijalankan berulang.
-- ============================================================================================

ALTER TABLE public.users ADD COLUMN IF NOT EXISTS background_url  TEXT    NOT NULL DEFAULT '';
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS background_blur BOOLEAN NOT NULL DEFAULT false;

-- Verifikasi:
--   SELECT id, username, background_url, background_blur FROM public.users
--    WHERE background_url <> '' LIMIT 20;

-- --------------------------------------------------------------------------- 20261203_kyora_background_media.sql
-- ============================================================================================
--  Kyora — background profil: tipe media
--
--  background_type: 'image' | 'gif' | 'video'
--  Dipakai aplikasi untuk memilih cara menampilkan:
--    image → gambar statis, gif → animasi, video → diputar tanpa suara & berulang.
--
--  Aman dijalankan berulang.
-- ============================================================================================

ALTER TABLE public.users
    ADD COLUMN IF NOT EXISTS background_type TEXT NOT NULL DEFAULT 'image';

-- Background lama semuanya gambar statis.
UPDATE public.users SET background_type = 'image'
 WHERE background_url <> '' AND (background_type IS NULL OR background_type = '');

-- Verifikasi:
--   SELECT public_id, background_type, background_url FROM public.users
--    WHERE background_url <> '' LIMIT 20;

-- --------------------------------------------------------------------------- 20261203_kyora_background_transform.sql
-- ============================================================================================
--  Kyora — background: pengaturan tampilan (zoom & posisi)
--
--  Dipakai terutama untuk GIF/MP4 yang tidak dipotong (agar animasinya utuh):
--    background_scale  : 1.0 = normal, sampai 3.0 = diperbesar
--    background_shift_x/y : geser tampilan, -0.5 .. 0.5 dari lebar/tinggi area
--
--  Aman dijalankan berulang.
-- ============================================================================================

ALTER TABLE public.users ADD COLUMN IF NOT EXISTS background_scale   DOUBLE PRECISION NOT NULL DEFAULT 1;
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS background_shift_x DOUBLE PRECISION NOT NULL DEFAULT 0;
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS background_shift_y DOUBLE PRECISION NOT NULL DEFAULT 0;

-- Verifikasi:
--   SELECT public_id, background_type, background_scale, background_shift_x, background_shift_y
--     FROM public.users WHERE background_url <> '' LIMIT 20;

-- --------------------------------------------------------------------------- 20261203_kyora_public_id_berurutan.sql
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

-- --------------------------------------------------------------------------- 20261203_kyora_staff_requests.sql
-- ============================================================================================
--  Kyora — permintaan persetujuan Developer
--
--  Admin (bukan Developer utama) tidak lagi langsung mengangkat admin atau memblokir akun.
--  Tindakannya dicatat di sini sebagai `pending`, lalu muncul di Panel Developer untuk
--  disetujui atau ditolak. Developer utama (pemilik) tetap berlaku langsung.
--
--  Aman dijalankan berulang (idempotent).
-- ============================================================================================

CREATE TABLE IF NOT EXISTS public.staff_requests (
    id                uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    -- admin  : angkat admin (payload: tag, name, admin_tag_style)
    -- ban    : blokir akun   (payload: until_ms, reason)
    -- unban  : cabut blokir  (payload: {})
    kind              text        NOT NULL CHECK (kind IN ('admin', 'ban', 'unban')),
    target_id         text        NOT NULL,
    target_name       text        NOT NULL DEFAULT '',
    target_email      text        NOT NULL DEFAULT '',
    target_public_id  text        NOT NULL DEFAULT '',
    target_avatar     text        NOT NULL DEFAULT '',
    reason            text        NOT NULL DEFAULT '',
    payload           jsonb       NOT NULL DEFAULT '{}'::jsonb,
    requested_by      text        NOT NULL,
    requested_by_name text        NOT NULL DEFAULT '',
    status            text        NOT NULL DEFAULT 'pending'
                      CHECK (status IN ('pending', 'approved', 'rejected')),
    decided_by        text        NOT NULL DEFAULT '',
    decided_at        timestamptz,
    created_at        timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS staff_requests_pending_idx
    ON public.staff_requests (status, created_at DESC);
CREATE INDEX IF NOT EXISTS staff_requests_target_idx
    ON public.staff_requests (kind, target_id, status);

-- Tidak ada akses langsung dari klien: seluruh operasi lewat Edge Function (service role).
ALTER TABLE public.staff_requests ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS kyora_staff_requests_all ON public.staff_requests;
REVOKE ALL ON public.staff_requests FROM anon, authenticated;

-- Verifikasi:
--   SELECT status, kind, target_name, requested_by_name, created_at
--     FROM public.staff_requests ORDER BY created_at DESC LIMIT 20;

-- --------------------------------------------------------------------------- 20261206_kyora_saweria_donations.sql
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

-- --------------------------------------------------------------------------- 20261206_kyora_donation_link.sql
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

-- --------------------------------------------------------------------------- 20261206_kyora_user_xp.sql
-- Kyora: level & XP pengguna. Aman dijalankan berulang.
CREATE TABLE IF NOT EXISTS public.user_xp (
  user_id    text PRIMARY KEY REFERENCES public.users(id) ON DELETE CASCADE,
  xp         bigint NOT NULL DEFAULT 0,
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.user_xp ENABLE ROW LEVEL SECURITY;

-- Menambah XP dari detik tontonan: 100 XP per menit. Detik yang diakui tidak boleh melebihi
-- waktu nyata sejak klaim terakhir (maks 6 jam), jadi permintaan beruntun tidak menghasilkan XP.
CREATE OR REPLACE FUNCTION public.kyora_add_xp(p_user text, p_seconds integer)
RETURNS TABLE (total bigint, gained integer)
LANGUAGE plpgsql
AS $$
DECLARE
  terakhir timestamptz;
  detik    integer;
  tambah   integer;
BEGIN
  INSERT INTO public.user_xp (user_id, updated_at)
  VALUES (p_user, now() - interval '1 hour')
  ON CONFLICT (user_id) DO NOTHING;

  SELECT x.updated_at INTO terakhir FROM public.user_xp x WHERE x.user_id = p_user FOR UPDATE;

  detik := GREATEST(0, LEAST(p_seconds, floor(extract(epoch FROM now() - terakhir))::integer + 2, 21600));
  tambah := round(detik * 100 / 60.0)::integer;

  RETURN QUERY
    UPDATE public.user_xp x
       SET xp = x.xp + tambah, updated_at = now()
     WHERE x.user_id = p_user
    RETURNING x.xp, tambah;
END;
$$;

REVOKE ALL ON FUNCTION public.kyora_add_xp(text, integer) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_add_xp(text, integer) TO service_role;

-- --------------------------------------------------------------------------- 20261207_kyora_donation_setting.sql
-- ============================================================================
--  Kyora — setelan donasi (donation.saweria_url)
--  Tanggal: 2026-12-07
--
--  Kenapa perlu: dialog Donate hanya membuka tautan kalau `app_settings.donation`
--  berisi `saweria_url` yang diawali http/https. Tanpa baris ini, dialog selalu
--  menampilkan "Donasi belum dibuka" meskipun webhook dan secret sudah benar.
--
--  Nilai di sini hanya TAUTAN Halaman Saweria (yang dibuka donatur), bukan
--  stream key dan bukan URL widget alert. Stream key tetap disimpan sebagai
--  secret `SAWERIA_WEBHOOK_TOKEN` di Edge Functions, tidak pernah masuk repo.
--
--  Sifat migrasi: hanya MENGISI kalau `saweria_url` masih kosong. Kalau nanti
--  diubah lewat Panel Developer / `PUT /settings`, deploy berikutnya TIDAK
--  menimpanya.
-- ============================================================================

INSERT INTO public.app_settings (key, value, updated_at)
VALUES (
  'donation',
  jsonb_build_object('saweria_url', 'https://saweria.co/Gxyenn'),
  now()
)
ON CONFLICT (key) DO UPDATE
SET value = COALESCE(public.app_settings.value, '{}'::jsonb)
            || jsonb_build_object('saweria_url', 'https://saweria.co/Gxyenn'),
    updated_at = now()
WHERE COALESCE(public.app_settings.value ->> 'saweria_url', '') = '';

-- Cek hasilnya:
--   SELECT key, value FROM public.app_settings WHERE key = 'donation';
-- Harus: {"saweria_url": "https://saweria.co/Gxyenn"}

-- --------------------------------------------------------------------------- 20261207_kyora_leader_rank.sql
-- Peringkat papan skor (Leaderboard) untuk Bingkai & Tag peringkat.
--
-- Pemegang top 1–3 di Leaderboard Level maupun Leaderboard Donatur otomatis memakai bingkai
-- dan tag milik posisinya selama ia berada di posisi itu. Nilainya ANGKA peringkat (1..3),
-- bukan gaya beku — jadi bila pemegang turun dari top 1 ke top 2, bingkai/tag yang sedang
-- dipakai berubah sendiri menjadi versi top 2. Keluar dari top 3 → kembali 0 dan bingkai
-- pilihan sendiri tampil lagi.
--
-- Kolom ini dihitung SERVER (lihat `perbaruiPeringkatPapan` di Edge Function), tidak pernah
-- ditulis klien, dan tidak pernah digabung ke `avatar_frame` sehingga tidak pernah bertumpuk.
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS leader_level_rank INTEGER NOT NULL DEFAULT 0;
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS leader_donor_rank INTEGER NOT NULL DEFAULT 0;

NOTIFY pgrst, 'reload schema';

-- --------------------------------------------------------------------------- 20261208_kyora_affinity.sql
-- Hubungan Afinitas Kyora: permintaan dua arah, batas relasi, dan preferensi profil.
SELECT pg_advisory_xact_lock(20261208);

ALTER TABLE public.users
  ADD COLUMN IF NOT EXISTS affinity_public BOOLEAN NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS affinity_requests_enabled BOOLEAN NOT NULL DEFAULT TRUE;

CREATE TABLE IF NOT EXISTS public.affinity_relationships (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  from_user_id TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  to_user_id TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  kind TEXT NOT NULL CHECK (kind IN ('partner', 'friend', 'sibling', 'trusted')),
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'accepted', 'declined', 'cancelled', 'ended')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  closed_at TIMESTAMPTZ,
  CHECK (from_user_id <> to_user_id)
);
CREATE INDEX IF NOT EXISTS affinity_from_idx ON public.affinity_relationships(from_user_id, status, created_at DESC);
CREATE INDEX IF NOT EXISTS affinity_to_idx ON public.affinity_relationships(to_user_id, status, created_at DESC);
CREATE UNIQUE INDEX IF NOT EXISTS affinity_open_pair_idx
  ON public.affinity_relationships (LEAST(from_user_id, to_user_id), GREATEST(from_user_id, to_user_id))
  WHERE status IN ('pending', 'accepted');
ALTER TABLE public.affinity_relationships ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.affinity_relationships FROM anon, authenticated;

CREATE OR REPLACE FUNCTION public.kyora_affinity_request(p_actor TEXT, p_target TEXT, p_kind TEXT)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_enabled BOOLEAN;
  v_last TIMESTAMPTZ;
  v_id UUID;
  v_limit INTEGER;
BEGIN
  IF p_actor = p_target THEN RETURN jsonb_build_object('ok', false, 'error', 'Kamu tidak bisa mengirim permintaan ke diri sendiri.'); END IF;
  IF p_kind IS NULL OR p_kind NOT IN ('partner', 'friend', 'sibling', 'trusted') THEN RETURN jsonb_build_object('ok', false, 'error', 'Jenis hubungan tidak dikenal.'); END IF;
  v_limit := CASE p_kind WHEN 'partner' THEN 1 ELSE 5 END;
  PERFORM id FROM public.users WHERE id IN (p_actor, p_target) ORDER BY id FOR UPDATE;
  IF (SELECT count(*) FROM public.users WHERE id IN (p_actor, p_target)) <> 2 THEN
    RETURN jsonb_build_object('ok', false, 'error', 'Akun tidak ditemukan.');
  END IF;
  SELECT affinity_requests_enabled INTO v_enabled FROM public.users WHERE id = p_target;
  IF NOT COALESCE(v_enabled, TRUE) THEN RETURN jsonb_build_object('ok', false, 'error', 'Pengguna ini sedang tidak menerima permintaan afinitas.'); END IF;
  IF EXISTS (SELECT 1 FROM public.affinity_relationships WHERE LEAST(from_user_id, to_user_id) = LEAST(p_actor, p_target) AND GREATEST(from_user_id, to_user_id) = GREATEST(p_actor, p_target) AND status IN ('pending', 'accepted')) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'Sudah ada permintaan atau hubungan aktif dengan pengguna ini.');
  END IF;
  SELECT max(closed_at) INTO v_last FROM public.affinity_relationships
    WHERE LEAST(from_user_id, to_user_id) = LEAST(p_actor, p_target)
      AND GREATEST(from_user_id, to_user_id) = GREATEST(p_actor, p_target)
      AND status IN ('declined', 'ended');
  IF v_last IS NOT NULL AND v_last > now() - interval '24 hours' THEN
    RETURN jsonb_build_object('ok', false, 'error', 'Tunggu 24 jam setelah penolakan atau hubungan berakhir untuk mengirim permintaan baru.');
  END IF;
  IF (SELECT count(*) FROM public.affinity_relationships WHERE status = 'accepted' AND kind = p_kind AND (from_user_id = p_actor OR to_user_id = p_actor)) >= v_limit
     OR (SELECT count(*) FROM public.affinity_relationships WHERE status = 'accepted' AND kind = p_kind AND (from_user_id = p_target OR to_user_id = p_target)) >= v_limit THEN
    RETURN jsonb_build_object('ok', false, 'error', 'Slot untuk jenis hubungan ini sudah penuh.');
  END IF;
  INSERT INTO public.affinity_relationships(from_user_id, to_user_id, kind)
    VALUES (p_actor, p_target, p_kind) RETURNING id INTO v_id;
  RETURN jsonb_build_object('ok', true, 'id', v_id);
EXCEPTION WHEN unique_violation THEN
  RETURN jsonb_build_object('ok', false, 'error', 'Sudah ada permintaan atau hubungan aktif dengan pengguna ini.');
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_affinity_decide(p_actor TEXT, p_id UUID, p_accept BOOLEAN)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_row public.affinity_relationships%ROWTYPE;
  v_limit INTEGER;
BEGIN
  SELECT * INTO v_row FROM public.affinity_relationships WHERE id = p_id;
  IF NOT FOUND THEN RETURN jsonb_build_object('ok', false, 'error', 'Permintaan tidak ditemukan.'); END IF;
  PERFORM id FROM public.users WHERE id IN (v_row.from_user_id, v_row.to_user_id) ORDER BY id FOR UPDATE;
  SELECT * INTO v_row FROM public.affinity_relationships WHERE id = p_id FOR UPDATE;
  IF v_row.to_user_id <> p_actor OR v_row.status <> 'pending' THEN RETURN jsonb_build_object('ok', false, 'error', 'Permintaan ini sudah tidak tersedia.'); END IF;
  IF NOT p_accept THEN
    UPDATE public.affinity_relationships SET status = 'declined', updated_at = now(), closed_at = now() WHERE id = p_id;
    RETURN jsonb_build_object('ok', true, 'status', 'declined', 'other_id', v_row.from_user_id);
  END IF;
  v_limit := CASE v_row.kind WHEN 'partner' THEN 1 ELSE 5 END;
  IF (SELECT count(*) FROM public.affinity_relationships WHERE status = 'accepted' AND kind = v_row.kind AND (from_user_id = v_row.from_user_id OR to_user_id = v_row.from_user_id)) >= v_limit
     OR (SELECT count(*) FROM public.affinity_relationships WHERE status = 'accepted' AND kind = v_row.kind AND (from_user_id = v_row.to_user_id OR to_user_id = v_row.to_user_id)) >= v_limit THEN
    RETURN jsonb_build_object('ok', false, 'error', 'Slot untuk jenis hubungan ini sudah penuh.');
  END IF;
  UPDATE public.affinity_relationships SET status = 'accepted', updated_at = now(), closed_at = NULL WHERE id = p_id;
  RETURN jsonb_build_object('ok', true, 'status', 'accepted', 'other_id', v_row.from_user_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_affinity_cancel(p_actor TEXT, p_id UUID)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_other TEXT;
BEGIN
  UPDATE public.affinity_relationships SET status = 'cancelled', updated_at = now(), closed_at = now()
    WHERE id = p_id AND from_user_id = p_actor AND status = 'pending' RETURNING to_user_id INTO v_other;
  IF v_other IS NULL THEN RETURN jsonb_build_object('ok', false, 'error', 'Permintaan ini sudah tidak tersedia.'); END IF;
  RETURN jsonb_build_object('ok', true, 'status', 'cancelled', 'other_id', v_other);
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_affinity_end(p_actor TEXT, p_id UUID)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_row public.affinity_relationships%ROWTYPE;
BEGIN
  SELECT * INTO v_row FROM public.affinity_relationships WHERE id = p_id;
  IF NOT FOUND OR v_row.status <> 'accepted' OR p_actor NOT IN (v_row.from_user_id, v_row.to_user_id) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'Hubungan ini sudah tidak tersedia.');
  END IF;
  PERFORM id FROM public.users WHERE id IN (v_row.from_user_id, v_row.to_user_id) ORDER BY id FOR UPDATE;
  UPDATE public.affinity_relationships SET status = 'ended', updated_at = now(), closed_at = now()
    WHERE id = p_id AND status = 'accepted';
  IF NOT FOUND THEN RETURN jsonb_build_object('ok', false, 'error', 'Hubungan ini sudah tidak tersedia.'); END IF;
  RETURN jsonb_build_object('ok', true, 'status', 'ended', 'other_id', CASE WHEN p_actor = v_row.from_user_id THEN v_row.to_user_id ELSE v_row.from_user_id END);
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_affinity_preferences(p_actor TEXT, p_public BOOLEAN, p_requests BOOLEAN)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  UPDATE public.users SET affinity_public = p_public, affinity_requests_enabled = p_requests WHERE id = p_actor;
  IF NOT FOUND THEN RETURN jsonb_build_object('ok', false, 'error', 'Profil tidak ditemukan.'); END IF;
  RETURN jsonb_build_object('ok', true, 'public', p_public, 'requests_enabled', p_requests);
END;
$$;

REVOKE ALL ON FUNCTION public.kyora_affinity_request(TEXT, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_affinity_decide(TEXT, UUID, BOOLEAN) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_affinity_cancel(TEXT, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_affinity_end(TEXT, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_affinity_preferences(TEXT, BOOLEAN, BOOLEAN) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_affinity_request(TEXT, TEXT, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_affinity_decide(TEXT, UUID, BOOLEAN) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_affinity_cancel(TEXT, UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_affinity_end(TEXT, UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_affinity_preferences(TEXT, BOOLEAN, BOOLEAN) TO service_role;

NOTIFY pgrst, 'reload schema';

-- --------------------------------------------------------------------------- 20261208_kyora_edit_pesan.sql
-- Kyora 2.70.0: penanda pesan yang diedit. Aman dijalankan berulang.
ALTER TABLE IF EXISTS public.inbox           ADD COLUMN IF NOT EXISTS edited_at TIMESTAMPTZ;
ALTER TABLE IF EXISTS public.global_messages ADD COLUMN IF NOT EXISTS edited_at TIMESTAMPTZ;

-- --------------------------------------------------------------------------- 20261208_kyora_schema_sync.sql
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

-- --------------------------------------------------------------------------- 20261006_kyora_skip_durasi.sql
-- ============================================================================================
--  Kyora · v2.41 — lewati intro: durasi episode dari AniList
-- ============================================================================================
--  AniSkip mewajibkan `episodeLength` dan menolak permintaan yang panjangnya jauh dari panjang
--  asli episode. Sebelumnya aplikasi selalu mengirim 1440 detik; akibatnya anime berdurasi 12
--  menit (mis. Isekai Quartet) selalu tampil "tidak ada data" — padahal AniSkip punya datanya.
--
--  Kolom `durasi` menyimpan panjang episode resmi (detik) dari AniList, dipakai sebagai
--  panjang cadangan sebelum pemutar tahu durasi sebenarnya. 0 berarti "sudah dicek, AniList
--  tidak memberi durasi".
-- ============================================================================================

ALTER TABLE public.anime_mal ADD COLUMN IF NOT EXISTS durasi INTEGER;

-- --------------------------------------------------------------------------- 20261209_kyora_friendships.sql
-- Permintaan pertemanan dan penegakan akses chat/Afinitas.
SELECT pg_advisory_xact_lock(20261209);

CREATE TABLE IF NOT EXISTS public.friendships (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  requester_id TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  addressee_id TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  status TEXT NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'accepted', 'declined', 'cancelled', 'removed')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  closed_at TIMESTAMPTZ,
  CHECK (requester_id <> addressee_id)
);
CREATE INDEX IF NOT EXISTS friendships_requester_idx ON public.friendships(requester_id, status, created_at DESC);
CREATE INDEX IF NOT EXISTS friendships_addressee_idx ON public.friendships(addressee_id, status, created_at DESC);
CREATE UNIQUE INDEX IF NOT EXISTS friendships_open_pair_idx
  ON public.friendships (LEAST(requester_id, addressee_id), GREATEST(requester_id, addressee_id))
  WHERE status IN ('pending', 'accepted');
ALTER TABLE public.friendships ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.friendships FROM anon, authenticated;

CREATE OR REPLACE FUNCTION public.kyora_friend_request(p_actor TEXT, p_target TEXT)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_id UUID;
BEGIN
  IF p_actor = p_target THEN RETURN jsonb_build_object('ok', false, 'error', 'Kamu tidak bisa berteman dengan akun sendiri.'); END IF;
  PERFORM id FROM public.users WHERE id IN (p_actor, p_target) ORDER BY id FOR UPDATE;
  IF (SELECT count(*) FROM public.users WHERE id IN (p_actor, p_target)) <> 2 THEN
    RETURN jsonb_build_object('ok', false, 'error', 'Akun tidak ditemukan.');
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.friendships
    WHERE LEAST(requester_id, addressee_id) = LEAST(p_actor, p_target)
      AND GREATEST(requester_id, addressee_id) = GREATEST(p_actor, p_target)
      AND status IN ('pending', 'accepted')
  ) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'Permintaan teman atau pertemanan sudah ada.');
  END IF;
  INSERT INTO public.friendships(requester_id, addressee_id)
    VALUES (p_actor, p_target) RETURNING id INTO v_id;
  RETURN jsonb_build_object('ok', true, 'id', v_id);
EXCEPTION WHEN unique_violation THEN
  RETURN jsonb_build_object('ok', false, 'error', 'Permintaan teman atau pertemanan sudah ada.');
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_friend_decision(p_actor TEXT, p_id UUID, p_accept BOOLEAN)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_row public.friendships%ROWTYPE;
BEGIN
  SELECT * INTO v_row FROM public.friendships WHERE id = p_id;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'error', 'Permintaan teman ini sudah tidak tersedia.');
  END IF;
  IF v_row.addressee_id <> p_actor OR v_row.status <> 'pending' THEN
    RETURN jsonb_build_object('ok', false, 'error', 'Permintaan teman ini sudah tidak tersedia.');
  END IF;
  PERFORM id FROM public.users WHERE id IN (v_row.requester_id, v_row.addressee_id) ORDER BY id FOR UPDATE;
  SELECT * INTO v_row FROM public.friendships WHERE id = p_id FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'error', 'Permintaan teman ini sudah tidak tersedia.');
  END IF;
  IF v_row.addressee_id <> p_actor OR v_row.status <> 'pending' THEN
    RETURN jsonb_build_object('ok', false, 'error', 'Permintaan teman ini sudah tidak tersedia.');
  END IF;
  UPDATE public.friendships SET status = CASE WHEN p_accept THEN 'accepted' ELSE 'declined' END,
    updated_at = now(), closed_at = CASE WHEN p_accept THEN NULL ELSE now() END WHERE id = p_id;
  RETURN jsonb_build_object('ok', true, 'status', CASE WHEN p_accept THEN 'accepted' ELSE 'declined' END,
    'other_id', v_row.requester_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_friend_cancel(p_actor TEXT, p_id UUID)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_other TEXT;
BEGIN
  UPDATE public.friendships SET status = 'cancelled', updated_at = now(), closed_at = now()
    WHERE id = p_id AND requester_id = p_actor AND status = 'pending' RETURNING addressee_id INTO v_other;
  IF v_other IS NULL THEN RETURN jsonb_build_object('ok', false, 'error', 'Permintaan teman ini sudah tidak tersedia.'); END IF;
  RETURN jsonb_build_object('ok', true, 'other_id', v_other);
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_friend_remove(p_actor TEXT, p_id UUID)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_row public.friendships%ROWTYPE; v_other TEXT;
BEGIN
  SELECT * INTO v_row FROM public.friendships WHERE id = p_id;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'error', 'Pertemanan ini sudah tidak tersedia.');
  END IF;
  IF v_row.status <> 'accepted' OR p_actor NOT IN (v_row.requester_id, v_row.addressee_id) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'Pertemanan ini sudah tidak tersedia.');
  END IF;
  PERFORM id FROM public.users WHERE id IN (v_row.requester_id, v_row.addressee_id) ORDER BY id FOR UPDATE;
  SELECT * INTO v_row FROM public.friendships WHERE id = p_id FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'error', 'Pertemanan ini sudah tidak tersedia.');
  END IF;
  IF v_row.status <> 'accepted' OR p_actor NOT IN (v_row.requester_id, v_row.addressee_id) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'Pertemanan ini sudah tidak tersedia.');
  END IF;
  UPDATE public.friendships SET status = 'removed', updated_at = now(), closed_at = now()
    WHERE id = p_id AND status = 'accepted'
    RETURNING CASE WHEN requester_id = p_actor THEN addressee_id ELSE requester_id END INTO v_other;
  IF v_other IS NULL THEN RETURN jsonb_build_object('ok', false, 'error', 'Pertemanan ini sudah tidak tersedia.'); END IF;
  RETURN jsonb_build_object('ok', true, 'other_id', v_other);
END;
$$;

-- Cek di database juga, supaya permintaan Afinitas tidak bisa dibuat lewat jalur selain aplikasi.
CREATE OR REPLACE FUNCTION public.kyora_affinity_requires_friend()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  PERFORM id FROM public.users WHERE id IN (NEW.from_user_id, NEW.to_user_id) ORDER BY id FOR SHARE;
  IF NEW.status IN ('pending', 'accepted') AND NOT EXISTS (
    SELECT 1 FROM public.friendships
    WHERE status = 'accepted'
      AND LEAST(requester_id, addressee_id) = LEAST(NEW.from_user_id, NEW.to_user_id)
      AND GREATEST(requester_id, addressee_id) = GREATEST(NEW.from_user_id, NEW.to_user_id)
  ) THEN
    RAISE EXCEPTION 'Berteman dulu sebelum meminta atau menerima Afinitas.';
  END IF;
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS affinity_requires_friend ON public.affinity_relationships;
CREATE TRIGGER affinity_requires_friend
  BEFORE INSERT OR UPDATE OF status ON public.affinity_relationships
  FOR EACH ROW EXECUTE FUNCTION public.kyora_affinity_requires_friend();

-- Chat DM juga dilindungi di database dan diserialkan dengan proses hapus teman.
CREATE OR REPLACE FUNCTION public.kyora_chat_requires_friend()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NEW.kind = 'chat' THEN
    PERFORM id FROM public.users WHERE id IN (NEW.user_id, NEW.from_id) ORDER BY id FOR SHARE;
    IF NOT EXISTS (
      SELECT 1 FROM public.friendships WHERE status = 'accepted'
        AND LEAST(requester_id, addressee_id) = LEAST(NEW.user_id, NEW.from_id)
        AND GREATEST(requester_id, addressee_id) = GREATEST(NEW.user_id, NEW.from_id)
    ) THEN
      RAISE EXCEPTION 'Tambahkan pengguna ini sebagai teman sebelum mengirim chat pribadi.';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS chat_requires_friend ON public.inbox;
CREATE TRIGGER chat_requires_friend BEFORE INSERT OR UPDATE OF body ON public.inbox
  FOR EACH ROW EXECUTE FUNCTION public.kyora_chat_requires_friend();

REVOKE ALL ON FUNCTION public.kyora_friend_request(TEXT, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_friend_decision(TEXT, UUID, BOOLEAN) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_friend_cancel(TEXT, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_friend_remove(TEXT, UUID) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_friend_request(TEXT, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_friend_decision(TEXT, UUID, BOOLEAN) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_friend_cancel(TEXT, UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_friend_remove(TEXT, UUID) TO service_role;
NOTIFY pgrst, 'reload schema';

-- --------------------------------------------------------------------------- 20261210_kyora_comment_likes.sql
-- Kyora: suka pada komentar (juga dibuat otomatis oleh edge function).
CREATE TABLE IF NOT EXISTS public.comment_likes (
  comment_id   text NOT NULL,
  user_id      text NOT NULL,
  episode_slug text NOT NULL,
  created_at   timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (comment_id, user_id)
);
CREATE INDEX IF NOT EXISTS comment_likes_episode_idx ON public.comment_likes (episode_slug);
ALTER TABLE public.comment_likes ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.comment_likes FROM anon, authenticated;
NOTIFY pgrst, 'reload schema';

-- --------------------------------------------------------------------------- 20261210_kyora_poll_votes.sql
-- Kyora: suara polling di channel Pengumuman (juga dibuat otomatis oleh edge function).
CREATE TABLE IF NOT EXISTS public.global_poll_votes (
  message_id text NOT NULL,
  user_id    text NOT NULL,
  option     smallint NOT NULL CHECK (option BETWEEN 0 AND 5),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (message_id, user_id)
);
ALTER TABLE public.global_poll_votes ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.global_poll_votes FROM anon, authenticated;

-- --------------------------------------------------------------------------- 20261211_kyora_premium_trx.sql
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

-- --------------------------------------------------------------------------- 20261211_kyora_profile_cooldown.sql
-- Jeda ganti profil per kolom: nama, foto profil, dan background masing-masing 1× per 24 jam.
--
-- `name_changed_at` sudah ada sejak migrasi awal; dua kolom berikut menambahkan penanda untuk
-- foto dan background supaya mengganti salah satunya tidak memakai jatah field yang lain.
-- Idempoten — aman dijalankan berulang.
SELECT pg_advisory_xact_lock(20261211);

ALTER TABLE public.users ADD COLUMN IF NOT EXISTS avatar_changed_at     TIMESTAMPTZ;
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS background_changed_at TIMESTAMPTZ;

-- Perbaikan data lama: `name_changed_at` dulu dipakai untuk jeda 1 jam. Tidak ada yang perlu
-- diubah — nilai lama tetap valid dan hanya memperpanjang jeda ke 24 jam sejak perubahan terakhir.

-- Verifikasi:
--   SELECT column_name FROM information_schema.columns
--    WHERE table_name = 'users'
--      AND column_name IN ('name_changed_at','avatar_changed_at','background_changed_at');

-- --------------------------------------------------------------------------- 20261213_kyora_giveaway_rank.sql
-- Peringkat Leaderboard Giveaway (top 3 pemberi gift/giveaway Premium terbanyak).
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS leader_giveaway_rank INTEGER NOT NULL DEFAULT 0;

-- --------------------------------------------------------------------------- 20261213_kyora_premium_tag_style.sql
-- Gaya badge PREMIUM terpisah untuk Developer/admin yang juga membeli Premium.
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS premium_tag_style TEXT NOT NULL DEFAULT '';

-- --------------------------------------------------------------------------- 20261214_kyora_kyrstal.sql
-- Kyora: Kyrstal (mata uang) & koleksi border gacha. Aman dijalankan berulang.
CREATE TABLE IF NOT EXISTS public.user_kyrstal (
  user_id       text PRIMARY KEY REFERENCES public.users(id) ON DELETE CASCADE,
  saldo         bigint NOT NULL DEFAULT 0,
  total_didapat bigint NOT NULL DEFAULT 0,
  pity          integer NOT NULL DEFAULT 0,
  updated_at    timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS public.user_borders (
  user_id    text NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  border_id  text NOT NULL,
  jumlah     integer NOT NULL DEFAULT 1,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, border_id)
);
CREATE TABLE IF NOT EXISTS public.kyrstal_bonus_premium (
  request_id text PRIMARY KEY,
  user_id    text NOT NULL,
  jumlah     integer NOT NULL,
  sumber     text NOT NULL DEFAULT 'beli',
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.kyrstal_bonus_premium ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.kyrstal_bonus_premium FROM anon, authenticated;
ALTER TABLE public.user_kyrstal ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_borders ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.user_kyrstal FROM anon, authenticated;
REVOKE ALL ON public.user_borders FROM anon, authenticated;
NOTIFY pgrst, 'reload schema';

-- --------------------------------------------------------------------------- 20261215_kyora_premium_pembayaran.sql
-- Perbaikan alur pembayaran Premium (QRIS dinamis + webhook DANA).
--
-- Tabel transaksi Premium memang dibaca/ditulis lewat Turso (lihat
-- supabase/functions/kyora/turso.ts), migrasi ini menjaga Supabase tetap punya bentuk yang
-- sama: indeks pengaman approve ganda, indeks pencocokan nominal, dan tabel audit notifikasi.
-- Semua pernyataan idempoten (aman dijalankan berulang), tidak ada tabel/data yang dijatuhkan.

-- 1) Satu checkout hanya boleh menghasilkan satu transaksi Premium.
--    Inilah pengaman terakhir idempotensi: webhook DANA yang dikirim dua kali tidak bisa
--    membuat dua transaksi untuk checkout yang sama.
DO $$ BEGIN
  CREATE UNIQUE INDEX IF NOT EXISTS premium_requests_checkout_unik
    ON public.premium_requests (checkout_id)
    WHERE checkout_id <> '';
EXCEPTION WHEN unique_violation THEN
  RAISE NOTICE 'masih ada checkout_id ganda, indeks unik dilewati';
END $$;

-- 2) Webhook DANA mencocokkan pembayaran lewat nominal + waktu, jadi keduanya diindeks.
CREATE INDEX IF NOT EXISTS premium_checkouts_amount_idx
  ON public.premium_checkouts (amount, created_at DESC);

-- 3) Audit notifikasi DANA: nominal yang terbaca, hasil pencocokan, dan cuplikan teks.
--    Dipakai untuk menjawab "kenapa pembayaran tidak masuk" tanpa menebak.
CREATE TABLE IF NOT EXISTS public.premium_payment_log (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  nominal     INTEGER NOT NULL DEFAULT 0,
  hasil       TEXT NOT NULL DEFAULT '',
  checkout_id TEXT NOT NULL DEFAULT '',
  teks        TEXT NOT NULL DEFAULT '',
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS premium_payment_log_created_idx
  ON public.premium_payment_log (created_at DESC);

ALTER TABLE public.premium_payment_log ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.premium_payment_log FROM anon, authenticated;

-- --------------------------------------------------------------------------- 20261216_kyora_selaras_vps.sql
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
-- premium_hidden) TIDAK dibuat di sini: skemanya milik backend/server/turso.ts dan dibuat
-- otomatis oleh sqld saat backend pertama menyala.

-- --------------------------------------------------------------------------- 20261217_kyora_premium_manual.sql
-- Premium manual: pembeli mengunggah bukti bayar, Developer Utama menyetujui/menolak.
--
-- Tabel `premium_requests` dibaca/ditulis lewat sqld (Turso lokal) untuk data transaksi, tetapi
-- Supabase/Postgres tetap dibuat berbentuk sama supaya panel, backup, dan pemulihan konsisten.
-- Semua pernyataan idempoten (aman dijalankan berulang), tidak ada data yang dihapus.

ALTER TABLE public.premium_requests ADD COLUMN IF NOT EXISTS proof_url TEXT NOT NULL DEFAULT '';
ALTER TABLE public.premium_requests ADD COLUMN IF NOT EXISTS note TEXT NOT NULL DEFAULT '';
ALTER TABLE public.premium_requests ADD COLUMN IF NOT EXISTS status TEXT NOT NULL DEFAULT 'pending';
ALTER TABLE public.premium_requests ADD COLUMN IF NOT EXISTS rejection_reason TEXT NOT NULL DEFAULT '';
ALTER TABLE public.premium_requests ADD COLUMN IF NOT EXISTS decided_by TEXT NOT NULL DEFAULT '';
ALTER TABLE public.premium_requests ADD COLUMN IF NOT EXISTS checkout_id TEXT NOT NULL DEFAULT '';
ALTER TABLE public.premium_requests ADD COLUMN IF NOT EXISTS decided_at TIMESTAMPTZ;

-- Antrean verifikasi & riwayat per pengguna.
CREATE INDEX IF NOT EXISTS premium_requests_status_idx
  ON public.premium_requests (status, created_at DESC);
CREATE INDEX IF NOT EXISTS premium_requests_user_idx
  ON public.premium_requests (user_id, created_at DESC);

-- Bukti bayar yang sama tidak boleh dipakai dua kali.
CREATE INDEX IF NOT EXISTS premium_requests_proof_idx
  ON public.premium_requests (proof_url)
  WHERE proof_url <> '';

-- Satu pengguna hanya boleh punya satu pengajuan menunggu.
DO $$ BEGIN
  CREATE UNIQUE INDEX IF NOT EXISTS premium_requests_satu_pending_idx
    ON public.premium_requests (user_id) WHERE status = 'pending';
EXCEPTION WHEN unique_violation THEN
  RAISE NOTICE 'masih ada transaksi pending ganda, indeks unik dilewati';
END $$;

ALTER TABLE public.premium_requests ENABLE ROW LEVEL SECURITY;

-- --------------------------------------------------------------------------- 20261218_kyora_paket.sql
-- ============================================================================================
--  Kyora — daftar paket Premium untuk panel VPS
-- ============================================================================================
--  Backend menyimpan daftar paket sebagai konstanta (PREMIUM_PACKAGES di
--  backend/server/index.ts) karena harga ikut menentukan QRIS dinamis. Tabel ini adalah
--  salinan baca-saja untuk panel VPS, supaya pratinjau paket bisa dibaca langsung dari
--  database tanpa menebak isi kode.
--
--  Sumber kebenaran tetap konstanta backend. Saat harga berubah di kode, perbarui juga
--  baris di sini lewat migrasi BARU (jangan mengubah berkas migrasi lama).
--
--  Aman dijalankan berulang: tidak ada data pengguna yang disentuh.
-- ============================================================================================

CREATE TABLE IF NOT EXISTS public.packages (
    id             TEXT PRIMARY KEY,
    name           TEXT NOT NULL,
    price          INTEGER NOT NULL CHECK (price > 0),
    duration_days  INTEGER NOT NULL CHECK (duration_days > 0),
    duration_label TEXT NOT NULL DEFAULT '',
    active         BOOLEAN NOT NULL DEFAULT true,
    sort_order     INTEGER NOT NULL DEFAULT 0,
    updated_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.packages ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.packages FROM anon, authenticated;

INSERT INTO public.packages (id, name, price, duration_days, duration_label, sort_order) VALUES
    ('1w', '1 Minggu', 5000,  7,   '1 Minggu', 1),
    ('1m', '1 Bulan',  10000, 30,  '1 Bulan',  2),
    ('2m', '2 Bulan',  15000, 60,  '2 Bulan',  3),
    ('4m', '4 Bulan',  30000, 120, '4 Bulan',  4),
    ('6m', '6 Bulan',  45000, 180, '6 Bulan',  5),
    ('1y', '1 Tahun',  65000, 365, '1 Tahun',  6)
ON CONFLICT (id) DO NOTHING;

NOTIFY pgrst, 'reload schema';

-- Verifikasi:
--   SELECT id, name, price, duration_days FROM public.packages ORDER BY sort_order;


-- ============================================================================================
--  BAGIAN 3 — DATA DASAR (BASIC)
-- ============================================================================================
--  Sebagian besar data dasar sudah dibuat oleh schema.sql/migrasi (app_settings + 2 room
--  Chat Global). Di bawah ini hanya penegasan idempoten supaya database kosong selalu punya
--  bentuk yang dipakai aplikasi.
-- ============================================================================================

INSERT INTO public.app_settings (key, value) VALUES
    ('maintenance', '{"enabled": false}'::jsonb),
    ('broadcast',   '{"enabled": false}'::jsonb),
    ('social',      '{}'::jsonb),
    ('update',      '{"version": "1.0", "versionCode": 1, "mandatory": false}'::jsonb),
    -- Limit gift & klaim Premium (lihat migrasi 20261221). Semua kunci berbasis HARI Premium.
    ('gift_limits', '{"gift_maks_hari_per_user": 30, "jendela_gift_hari": 1,
                      "gift_maks_hari_chat_global": 30, "gift_maks_hari_komentar": 30,
                      "pribadi_hari": 30, "klaim_hari": 30, "klaim_maks_jam": 60,
                      "reset_jam": 6, "jendela_klaim_hari": 1}'::jsonb)
ON CONFLICT (key) DO NOTHING;

INSERT INTO public.global_rooms (slug, name, description, kind, icon, sort_order, slow_seconds, created_by)
VALUES
    ('pengumuman', 'Pengumuman', 'Kabar resmi dari Developer Kyora. Hanya Developer yang bisa menulis di sini.', 'announcement', 'campaign', 0, 60, 'sistem'),
    ('global',     'Global',     'Ruang ngobrol bersama semua pengguna Kyora.',                                  'room',         'chat',     1, 3,  'sistem')
ON CONFLICT (slug) DO NOTHING;


-- ============================================================================================
--  BAGIAN 3b — MEDIA DI DATABASE SENDIRI (migrasi 20261219)
--  Disalin dari backend/migrations/20261219_kyora_media.sql.
-- ============================================================================================

-- ============================================================================================
--  Kyora — media di database sendiri
-- ============================================================================================
--  Foto profil, background profil, dan bukti bayar Premium tidak lagi disimpan sebagai URL ke
--  layanan gambar publik (Imgur/catbox.moe). Binernya disimpan di tabel ini, dan yang dipakai
--  di seluruh aplikasi hanya tautan internal `/media/<id>`.
--
--  Catatan penting:
--    • `id` UUID acak — tautan tidak bisa ditebak, karena `GET /media/<id>` memang publik
--      (dipakai <img> dan Coil yang tidak mengirim token).
--    • `data` NOT NULL: baris tanpa biner tidak pernah dibuat.
--    • `sha256` dipakai sebagai ETag dan untuk dedupe per pengguna: mengunggah gambar yang
--      sama dua kali tidak menambah kuota.
--    • `ukuran` = panjang biner dalam byte (dijaga CHECK agar tidak bisa berbeda dari `data`).
--    • Baris ikut terhapus bila akun pengguna dihapus (ON DELETE CASCADE).
--
--  Aman dijalankan berulang (IF NOT EXISTS).
-- ============================================================================================

CREATE TABLE IF NOT EXISTS public.media (
    id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id    TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
    kind       TEXT NOT NULL CHECK (kind IN ('avatar', 'background', 'bukti', 'lain')),
    mime       TEXT NOT NULL CHECK (mime IN ('image/jpeg', 'image/png', 'image/webp')),
    ukuran     INTEGER NOT NULL CHECK (ukuran > 0),
    sha256     TEXT NOT NULL,
    data       BYTEA NOT NULL,
    lebar      INTEGER,
    tinggi     INTEGER,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT media_ukuran_cocok CHECK (octet_length(data) = ukuran)
);

COMMENT ON TABLE  public.media            IS 'Biner media Kyora (avatar, background, bukti bayar) — pengganti URL Imgur/catbox.';
COMMENT ON COLUMN public.media.id         IS 'UUID acak; dipakai sebagai tautan publik /media/<id> dan tidak boleh ditebak.';
COMMENT ON COLUMN public.media.user_id    IS 'Pemilik media (public.users.id, yaitu sub Google).';
COMMENT ON COLUMN public.media.kind       IS 'avatar | background | bukti | lain.';
COMMENT ON COLUMN public.media.mime       IS 'Tipe MIME tersimpan; hanya JPEG, PNG, atau WebP.';
COMMENT ON COLUMN public.media.ukuran     IS 'Panjang biner dalam byte.';
COMMENT ON COLUMN public.media.sha256     IS 'SHA-256 heksadesimal biner; dipakai sebagai ETag dan kunci dedupe per pengguna.';
COMMENT ON COLUMN public.media.data       IS 'Isi berkas (bytea). Database ikut tumbuh; lihat DOKUMENTASI.md soal perkiraan ruang.';
COMMENT ON COLUMN public.media.lebar      IS 'Lebar piksel bila bisa dibaca dari header gambar.';
COMMENT ON COLUMN public.media.tinggi     IS 'Tinggi piksel bila bisa dibaca dari header gambar.';
COMMENT ON COLUMN public.media.created_at IS 'Waktu unggah.';

-- Daftar media milik satu pengguna menurut jenisnya (dipakai kuota & panel).
CREATE INDEX IF NOT EXISTS media_user_kind_idx ON public.media (user_id, kind, created_at DESC);
-- Dedupe: satu pengguna tidak menyimpan biner yang sama dua kali.
CREATE UNIQUE INDEX IF NOT EXISTS media_user_sha_idx ON public.media (user_id, sha256);
-- Pembersihan media yatim & statistik.
CREATE INDEX IF NOT EXISTS media_created_idx ON public.media (created_at DESC);

ALTER TABLE public.media ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.media FROM anon, authenticated;

NOTIFY pgrst, 'reload schema';

-- Verifikasi:
--   SELECT kind, count(*), pg_size_pretty(sum(ukuran)::bigint) FROM public.media GROUP BY kind;

-- ============================================================================================
--  MIGRASI 20261220 — kebijakan media hibrida (kind 'qris')
-- ============================================================================================
-- ============================================================================================
--  Kyora — kebijakan media hibrida
-- ============================================================================================
--  Keputusan pemilik (final):
--    • Database (`public.media`): avatar, bukti transfer/TRX, dan gambar QRIS statis.
--    • Layanan luar (Imgur → catbox.moe): chat global, gift, background profil, stiker.
--
--  Migrasi ini hanya MENAMBAH jenis `qris` ke CHECK yang sudah ada. Jenis `background` dan
--  `lain` sengaja tetap diizinkan di tingkat skema supaya baris warisan (hasil commit 4a0412f)
--  tidak membuat migrasi gagal sebelum dipindahkan dengan `vps/media-pindah.sh`. Backend tetap
--  menolak unggahan baru untuk kedua jenis itu lewat satu fungsi kebijakan (`tujuanMedia`).
--
--  Aman dijalankan berulang (idempoten).
-- ============================================================================================

DO $media$
DECLARE
  nama_check text;
BEGIN
  -- Nama constraint dibuat otomatis oleh Postgres saat tabel dibuat pada 20261219.
  SELECT c.conname INTO nama_check
    FROM pg_constraint c
    JOIN pg_class t ON t.oid = c.conrelid
    JOIN pg_namespace n ON n.oid = t.relnamespace
   WHERE n.nspname = 'public' AND t.relname = 'media' AND c.contype = 'c'
     AND pg_get_constraintdef(c.oid) LIKE '%kind%'
   LIMIT 1;

  IF nama_check IS NOT NULL THEN
    EXECUTE format('ALTER TABLE public.media DROP CONSTRAINT %I', nama_check);
  END IF;

  ALTER TABLE public.media
    ADD CONSTRAINT media_kind_check
    CHECK (kind IN ('avatar', 'bukti', 'qris', 'background', 'lain'));
END
$media$;

COMMENT ON TABLE  public.media      IS 'Biner media Kyora: avatar, bukti bayar, dan gambar QRIS. Media lain (chat/gift/background/stiker) di layanan luar.';
COMMENT ON COLUMN public.media.kind IS 'avatar | bukti | qris (aktif). background | lain hanya baris warisan yang menunggu vps/media-pindah.sh.';

NOTIFY pgrst, 'reload schema';

-- Verifikasi:
--   SELECT kind, count(*) FROM public.media GROUP BY kind ORDER BY kind;
--   SELECT conname, pg_get_constraintdef(oid) FROM pg_constraint
--    WHERE conrelid = 'public.media'::regclass AND contype = 'c';



-- ============================================================================================
--  MIGRASI 20261221 — limit gift & klaim Premium berbasis hari
--  Disalin apa adanya dari backend/migrations/20261221_kyora_limit_gift.sql.
-- ============================================================================================
-- ============================================================================================
--  Kyora — limit gift & klaim Premium berbasis HARI (bukan jumlah kiriman)
-- ============================================================================================
--  Perubahan aturan (diputuskan pemilik):
--    • Gift ke user yang sama dibatasi TOTAL HARI Premium per jendela, bukan lagi pasangan
--      "berapa hari × berapa kali kirim". Kunci lamanya (`pribadi_per_user`) dihapus.
--    • Gift di Chat Global dan gift di Komentar punya setelan terpisah.
--    • Klaim ditutup bila sisa Premium penerima sudah mencapai `klaim_maks_jam` (0 = nonaktif).
--    • `reset_jam` dipakai untuk SEMUA jendela (gift, klaim); `jendela_pribadi_hari` diganti
--      nama menjadi `jendela_gift_hari`.
--
--  Nilai yang sudah ada TIDAK ditimpa: bawaan digabung di bawah nilai lama
--  (`bawaan || lama`), lalu kunci usang dibuang. Aman dijalankan berulang (idempoten).
-- ============================================================================================

SELECT pg_advisory_xact_lock(20261221);

INSERT INTO public.app_settings (key, value, updated_at)
VALUES (
  'gift_limits',
  '{
    "gift_maks_hari_per_user": 30,
    "jendela_gift_hari": 1,
    "gift_maks_hari_chat_global": 30,
    "gift_maks_hari_komentar": 30,
    "pribadi_hari": 30,
    "klaim_hari": 30,
    "klaim_maks_jam": 60,
    "reset_jam": 6,
    "jendela_klaim_hari": 1
  }'::jsonb,
  now()
)
ON CONFLICT (key) DO UPDATE
SET value = (
      '{
        "gift_maks_hari_per_user": 30,
        "jendela_gift_hari": 1,
        "gift_maks_hari_chat_global": 30,
        "gift_maks_hari_komentar": 30,
        "pribadi_hari": 30,
        "klaim_hari": 30,
        "klaim_maks_jam": 60,
        "reset_jam": 6,
        "jendela_klaim_hari": 1
      }'::jsonb
      || COALESCE(public.app_settings.value, '{}'::jsonb)
    )
    - 'pribadi_per_user'
    - 'jendela_pribadi_hari',
    updated_at = now();

NOTIFY pgrst, 'reload schema';

-- Verifikasi:
--   SELECT key, value FROM public.app_settings WHERE key = 'gift_limits';
--   -- gift_maks_hari_per_user, gift_maks_hari_chat_global, gift_maks_hari_komentar,
--   -- klaim_maks_jam, jendela_gift_hari harus ada; pribadi_per_user harus tidak ada.


-- ============================================================================================
--  BAGIAN 3b — 20261222_kyora_clan_fondasi.sql
-- ============================================================================================
-- Kyora: fondasi database Clan (tahap 1). Hanya struktur data; belum ada rute atau fitur.
-- Aman dijalankan berulang (idempoten). Tidak ada DROP/TRUNCATE/DELETE data pengguna.
--
-- Isi tahap ini : clans, clan_roles, clan_role_permissions, clan_members,
--                 clan_join_requests, clan_invites, clan_settings.
-- Sengaja belum ada : XP/level, wallet, reward, leaderboard, chat, announcement, activity,
--                     kosmetik (tahap berikutnya menambah migrasinya sendiri, tanpa tabel ganda).
-- Konvensi ikut proyek: id pengguna TEXT -> public.users(id) ON DELETE/UPDATE CASCADE, RLS
-- menyala + REVOKE anon/authenticated (hanya service_role lewat backend), advisory lock di awal.
SELECT pg_advisory_xact_lock(20261222);

-- --------------------------------------------------------------------------------- clans ----
CREATE TABLE IF NOT EXISTS public.clans (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name            TEXT NOT NULL,
  tag             TEXT NOT NULL,
  description     TEXT NOT NULL DEFAULT '',
  logo_url        TEXT NOT NULL DEFAULT '',
  banner_url      TEXT NOT NULL DEFAULT '',
  membership_type TEXT NOT NULL DEFAULT 'public'
    CHECK (membership_type IN ('public', 'approval', 'invite_only')),
  max_members     INTEGER NOT NULL DEFAULT 30 CHECK (max_members BETWEEN 1 AND 200),
  status          TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'disbanded')),
  created_by      TEXT REFERENCES public.users(id) ON DELETE SET NULL ON UPDATE CASCADE,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  disbanded_at    TIMESTAMPTZ,
  CHECK (char_length(btrim(name)) BETWEEN 3 AND 24),
  CHECK (tag ~ '^[A-Za-z0-9]{2,5}$'),
  CHECK (char_length(description) <= 300)
);
-- Nama dan tag unik tanpa membedakan huruf besar/kecil. Clan bubar tidak memblokir nama lagi.
CREATE UNIQUE INDEX IF NOT EXISTS clans_name_uniq ON public.clans (lower(btrim(name))) WHERE status = 'active';
CREATE UNIQUE INDEX IF NOT EXISTS clans_tag_uniq  ON public.clans (upper(tag)) WHERE status = 'active';
CREATE INDEX IF NOT EXISTS clans_status_created_idx ON public.clans (status, created_at DESC);

-- ---------------------------------------------------------------------------------- roles ----
-- `rank` makin besar = makin berwenang. Dipakai aturan "tidak bisa kick/ubah role setara atau
-- di atas diri sendiri" di tahap 2. Isi tabel ini tetap (referensi), bukan data pengguna.
CREATE TABLE IF NOT EXISTS public.clan_roles (
  role       TEXT PRIMARY KEY,
  rank       INTEGER NOT NULL UNIQUE CHECK (rank > 0),
  label      TEXT NOT NULL
);
INSERT INTO public.clan_roles (role, rank, label) VALUES
  ('leader',  50, 'Leader'),
  ('vice',    40, 'Vice'),
  ('admiral', 30, 'Admiral'),
  ('officer', 20, 'Officer'),
  ('member',  10, 'Member')
ON CONFLICT (role) DO NOTHING;

-- Matriks izin per role. Strukturnya dibuat di sini; isi matriks ditetapkan di tahap 2.
CREATE TABLE IF NOT EXISTS public.clan_role_permissions (
  role       TEXT NOT NULL REFERENCES public.clan_roles(role) ON DELETE CASCADE ON UPDATE CASCADE,
  permission TEXT NOT NULL CHECK (permission ~ '^[a-z_]{3,40}$'),
  PRIMARY KEY (role, permission)
);

-- -------------------------------------------------------------------------------- members ----
CREATE TABLE IF NOT EXISTS public.clan_members (
  clan_id   UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  user_id   TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  role      TEXT NOT NULL DEFAULT 'member' REFERENCES public.clan_roles(role) ON UPDATE CASCADE,
  joined_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (clan_id, user_id)
);
-- Satu pengguna hanya boleh berada di satu clan.
CREATE UNIQUE INDEX IF NOT EXISTS clan_members_one_clan_idx ON public.clan_members (user_id);
-- Satu clan hanya punya satu Leader.
CREATE UNIQUE INDEX IF NOT EXISTS clan_members_one_leader_idx ON public.clan_members (clan_id) WHERE role = 'leader';
CREATE INDEX IF NOT EXISTS clan_members_clan_joined_idx ON public.clan_members (clan_id, joined_at, user_id);

-- ------------------------------------------------------------------------------- requests ----
CREATE TABLE IF NOT EXISTS public.clan_join_requests (
  id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  clan_id    UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  user_id    TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  status     TEXT NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'approved', 'rejected', 'cancelled')),
  message    TEXT NOT NULL DEFAULT '' CHECK (char_length(message) <= 200),
  decided_by TEXT REFERENCES public.users(id) ON DELETE SET NULL ON UPDATE CASCADE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  decided_at TIMESTAMPTZ
);
-- Satu permintaan terbuka per (clan, pengguna): mencegah spam request.
CREATE UNIQUE INDEX IF NOT EXISTS clan_join_requests_open_idx
  ON public.clan_join_requests (clan_id, user_id) WHERE status = 'pending';
CREATE INDEX IF NOT EXISTS clan_join_requests_clan_idx ON public.clan_join_requests (clan_id, status, created_at DESC, id);
CREATE INDEX IF NOT EXISTS clan_join_requests_user_idx ON public.clan_join_requests (user_id, status, created_at DESC);

-- --------------------------------------------------------------------------------- invites ----
CREATE TABLE IF NOT EXISTS public.clan_invites (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  clan_id      UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  inviter_id   TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  invitee_id   TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  status       TEXT NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'accepted', 'declined', 'cancelled', 'expired')),
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  expires_at   TIMESTAMPTZ NOT NULL DEFAULT (now() + interval '7 days'),
  responded_at TIMESTAMPTZ,
  CHECK (inviter_id <> invitee_id)
);
CREATE UNIQUE INDEX IF NOT EXISTS clan_invites_open_idx
  ON public.clan_invites (clan_id, invitee_id) WHERE status = 'pending';
CREATE INDEX IF NOT EXISTS clan_invites_invitee_idx ON public.clan_invites (invitee_id, status, created_at DESC);
CREATE INDEX IF NOT EXISTS clan_invites_clan_idx ON public.clan_invites (clan_id, status, created_at DESC, id);
-- Batas invite aktif per pengirim dan cooldown dicek di tahap 2 memakai indeks ini.
CREATE INDEX IF NOT EXISTS clan_invites_inviter_idx ON public.clan_invites (inviter_id, created_at DESC);

-- -------------------------------------------------------------------------------- settings ----
-- Pengaturan per clan yang bisa diubah pengurus. Baris dibuat bersamaan dengan clan (tahap 2).
CREATE TABLE IF NOT EXISTS public.clan_settings (
  clan_id                 UUID PRIMARY KEY REFERENCES public.clans(id) ON DELETE CASCADE,
  invite_cooldown_seconds INTEGER NOT NULL DEFAULT 30 CHECK (invite_cooldown_seconds BETWEEN 0 AND 3600),
  max_active_invites      INTEGER NOT NULL DEFAULT 20 CHECK (max_active_invites BETWEEN 1 AND 100),
  updated_at              TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ------------------------------------------------------------------------------ akses data ----
ALTER TABLE public.clans                  ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_roles             ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_role_permissions  ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_members           ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_join_requests     ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_invites           ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_settings          ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.clans                 FROM anon, authenticated;
REVOKE ALL ON public.clan_roles            FROM anon, authenticated;
REVOKE ALL ON public.clan_role_permissions FROM anon, authenticated;
REVOKE ALL ON public.clan_members          FROM anon, authenticated;
REVOKE ALL ON public.clan_join_requests    FROM anon, authenticated;
REVOKE ALL ON public.clan_invites          FROM anon, authenticated;
REVOKE ALL ON public.clan_settings         FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clans                 TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_roles            TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_role_permissions TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_members          TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_join_requests    TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_invites          TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_settings         TO service_role;

NOTIFY pgrst, 'reload schema';

-- Verifikasi:
--   SELECT role, rank FROM public.clan_roles ORDER BY rank DESC;   -- 5 baris, leader teratas
--   SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_name LIKE 'clan%'; -- 7


-- ============================================================================================
--  BAGIAN 4 — CATAT MIGRASI SUDAH TERPASANG
-- ============================================================================================
--  Supaya vps/migrasi.sh tidak menjalankan ulang berkas lama di database yang baru dibuat
--  dari berkas ini. Nama harus sama dengan basename berkas di backend/.
-- ============================================================================================

-- === 20261223_kyora_clan_tahap2.sql ===
-- Kyora: Clan tahap 2 — matriks izin role & fungsi transaksi membership/clan.
-- Aman dijalankan berulang (idempoten). Tidak ada DROP/TRUNCATE/DELETE data pengguna.
SELECT pg_advisory_xact_lock(20261223);

-- ---------------------------------------------------------- matriks permission ----
INSERT INTO public.clan_role_permissions (role, permission) VALUES
  -- leader
  ('leader', 'edit_clan'),
  ('leader', 'edit_settings'),
  ('leader', 'disband_clan'),
  ('leader', 'transfer_leader'),
  ('leader', 'invite_member'),
  ('leader', 'review_requests'),
  ('leader', 'kick_member'),
  ('leader', 'change_role'),
  ('leader', 'post_announcement'),
  ('leader', 'pin_announcement'),
  ('leader', 'manage_wallet'),
  ('leader', 'buy_cosmetic'),
  ('leader', 'moderate_chat'),
  -- vice
  ('vice', 'edit_clan'),
  ('vice', 'edit_settings'),
  ('vice', 'invite_member'),
  ('vice', 'review_requests'),
  ('vice', 'kick_member'),
  ('vice', 'change_role'),
  ('vice', 'post_announcement'),
  ('vice', 'pin_announcement'),
  ('vice', 'manage_wallet'),
  ('vice', 'buy_cosmetic'),
  ('vice', 'moderate_chat'),
  -- admiral
  ('admiral', 'invite_member'),
  ('admiral', 'review_requests'),
  ('admiral', 'kick_member'),
  ('admiral', 'change_role'),
  ('admiral', 'post_announcement'),
  ('admiral', 'pin_announcement'),
  ('admiral', 'moderate_chat'),
  -- officer
  ('officer', 'invite_member'),
  ('officer', 'review_requests'),
  ('officer', 'kick_member'),
  ('officer', 'post_announcement'),
  ('officer', 'moderate_chat')
ON CONFLICT (role, permission) DO NOTHING;

-- -------------------------------------------------------- helper cek izin internal ----
CREATE OR REPLACE FUNCTION public.kyora_clan_has_perm(p_role TEXT, p_perm TEXT)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.clan_role_permissions
    WHERE role = p_role AND permission = p_perm
  );
$$;

-- ------------------------------------------------------------------- create clan ----
CREATE OR REPLACE FUNCTION public.kyora_clan_create(
  p_actor TEXT,
  p_name TEXT,
  p_tag TEXT,
  p_description TEXT DEFAULT '',
  p_logo_url TEXT DEFAULT '',
  p_banner_url TEXT DEFAULT '',
  p_membership_type TEXT DEFAULT 'public',
  p_max_members INTEGER DEFAULT 30
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_clan_id UUID;
  v_name TEXT := btrim(coalesce(p_name, ''));
  v_tag TEXT := upper(btrim(coalesce(p_tag, '')));
BEGIN
  IF p_actor IS NULL OR btrim(p_actor) = '' THEN
    RETURN jsonb_build_object('ok', false, 'status', 401, 'error', 'Login Google diperlukan');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.users WHERE id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Akun pengguna tidak ditemukan.');
  END IF;

  IF EXISTS (SELECT 1 FROM public.clan_members WHERE user_id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Kamu sudah tergabung di sebuah clan.');
  END IF;

  IF EXISTS (SELECT 1 FROM public.clans WHERE status = 'active' AND lower(btrim(name)) = lower(v_name)) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Nama clan sudah dipakai.');
  END IF;

  IF EXISTS (SELECT 1 FROM public.clans WHERE status = 'active' AND upper(tag) = v_tag) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Tag clan sudah dipakai.');
  END IF;

  INSERT INTO public.clans (
    name, tag, description, logo_url, banner_url, membership_type, max_members, created_by
  ) VALUES (
    v_name,
    v_tag,
    coalesce(p_description, ''),
    coalesce(p_logo_url, ''),
    coalesce(p_banner_url, ''),
    coalesce(p_membership_type, 'public'),
    coalesce(p_max_members, 30),
    p_actor
  )
  RETURNING id INTO v_clan_id;

  INSERT INTO public.clan_settings (clan_id) VALUES (v_clan_id);

  INSERT INTO public.clan_members (clan_id, user_id, role)
  VALUES (v_clan_id, p_actor, 'leader');

  RETURN jsonb_build_object('ok', true, 'clan_id', v_clan_id);
EXCEPTION
  WHEN unique_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Nama, tag, atau keanggotaan clan bentrok.');
  WHEN check_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Data clan tidak memenuhi batas validasi.');
END;
$$;

-- ------------------------------------------------------------------- update clan ----
CREATE OR REPLACE FUNCTION public.kyora_clan_update(
  p_actor TEXT,
  p_clan_id UUID,
  p_name TEXT DEFAULT NULL,
  p_tag TEXT DEFAULT NULL,
  p_description TEXT DEFAULT NULL,
  p_logo_url TEXT DEFAULT NULL,
  p_banner_url TEXT DEFAULT NULL,
  p_membership_type TEXT DEFAULT NULL,
  p_max_members INTEGER DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_clan public.clans%ROWTYPE;
  v_role TEXT;
  v_count INTEGER;
  v_name TEXT;
  v_tag TEXT;
BEGIN
  SELECT * INTO v_clan FROM public.clans WHERE id = p_clan_id FOR UPDATE;
  IF NOT FOUND OR v_clan.status <> 'active' THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL OR NOT public.kyora_clan_has_perm(v_role, 'edit_clan') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin mengubah profil clan.');
  END IF;

  IF p_max_members IS NOT NULL THEN
    SELECT count(*) INTO v_count FROM public.clan_members WHERE clan_id = p_clan_id;
    IF p_max_members < v_count THEN
      RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Kapasitas maksimal tidak boleh lebih kecil dari jumlah anggota saat ini.');
    END IF;
  END IF;

  v_name := CASE WHEN p_name IS NOT NULL THEN btrim(p_name) ELSE v_clan.name END;
  v_tag := CASE WHEN p_tag IS NOT NULL THEN upper(btrim(p_tag)) ELSE v_clan.tag END;

  IF EXISTS (SELECT 1 FROM public.clans WHERE status = 'active' AND id <> p_clan_id AND lower(btrim(name)) = lower(v_name)) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Nama clan sudah dipakai.');
  END IF;

  IF EXISTS (SELECT 1 FROM public.clans WHERE status = 'active' AND id <> p_clan_id AND upper(tag) = v_tag) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Tag clan sudah dipakai.');
  END IF;

  UPDATE public.clans SET
    name = v_name,
    tag = v_tag,
    description = coalesce(p_description, description),
    logo_url = coalesce(p_logo_url, logo_url),
    banner_url = coalesce(p_banner_url, banner_url),
    membership_type = coalesce(p_membership_type, membership_type),
    max_members = coalesce(p_max_members, max_members),
    updated_at = now()
  WHERE id = p_clan_id;

  RETURN jsonb_build_object('ok', true, 'clan_id', p_clan_id);
EXCEPTION
  WHEN unique_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Nama atau tag clan sudah dipakai.');
  WHEN check_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Data pembaruan clan tidak valid.');
END;
$$;

-- --------------------------------------------------------------- update settings ----
CREATE OR REPLACE FUNCTION public.kyora_clan_update_settings(
  p_actor TEXT,
  p_clan_id UUID,
  p_invite_cooldown_seconds INTEGER DEFAULT NULL,
  p_max_active_invites INTEGER DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_role TEXT;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.clans WHERE id = p_clan_id AND status = 'active') THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL OR NOT public.kyora_clan_has_perm(v_role, 'edit_settings') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin mengubah pengaturan clan.');
  END IF;

  INSERT INTO public.clan_settings (clan_id) VALUES (p_clan_id) ON CONFLICT DO NOTHING;

  UPDATE public.clan_settings SET
    invite_cooldown_seconds = coalesce(p_invite_cooldown_seconds, invite_cooldown_seconds),
    max_active_invites = coalesce(p_max_active_invites, max_active_invites),
    updated_at = now()
  WHERE clan_id = p_clan_id;

  RETURN jsonb_build_object('ok', true, 'clan_id', p_clan_id);
EXCEPTION
  WHEN check_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Nilai pengaturan clan di luar batas.');
END;
$$;

-- ------------------------------------------------------------------- join public ----
CREATE OR REPLACE FUNCTION public.kyora_clan_join(
  p_actor TEXT,
  p_clan_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_clan public.clans%ROWTYPE;
  v_count INTEGER;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.users WHERE id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Akun pengguna tidak ditemukan.');
  END IF;

  SELECT * INTO v_clan FROM public.clans WHERE id = p_clan_id FOR UPDATE;
  IF NOT FOUND OR v_clan.status <> 'active' THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  IF v_clan.membership_type <> 'public' THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Clan ini tidak terbuka untuk gabung langsung.');
  END IF;

  IF EXISTS (SELECT 1 FROM public.clan_members WHERE user_id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Kamu sudah tergabung di sebuah clan.');
  END IF;

  SELECT count(*) INTO v_count FROM public.clan_members WHERE clan_id = p_clan_id;
  IF v_count >= v_clan.max_members THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Clan sudah penuh.');
  END IF;

  INSERT INTO public.clan_members (clan_id, user_id, role) VALUES (p_clan_id, p_actor, 'member');

  UPDATE public.clan_join_requests
  SET status = 'cancelled', decided_at = now()
  WHERE user_id = p_actor AND status = 'pending';

  UPDATE public.clan_invites
  SET status = 'cancelled', responded_at = now()
  WHERE invitee_id = p_actor AND status = 'pending';

  RETURN jsonb_build_object('ok', true, 'clan_id', p_clan_id, 'role', 'member');
EXCEPTION
  WHEN unique_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Kamu sudah tergabung di sebuah clan.');
END;
$$;

-- ------------------------------------------------------------------ request join ----
CREATE OR REPLACE FUNCTION public.kyora_clan_request(
  p_actor TEXT,
  p_clan_id UUID,
  p_message TEXT DEFAULT ''
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_clan public.clans%ROWTYPE;
  v_count INTEGER;
  v_req_id UUID;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.users WHERE id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Akun pengguna tidak ditemukan.');
  END IF;

  SELECT * INTO v_clan FROM public.clans WHERE id = p_clan_id FOR UPDATE;
  IF NOT FOUND OR v_clan.status <> 'active' THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  IF v_clan.membership_type <> 'approval' THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Clan ini tidak menerima permintaan bergabung.');
  END IF;

  IF EXISTS (SELECT 1 FROM public.clan_members WHERE user_id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Kamu sudah tergabung di sebuah clan.');
  END IF;

  SELECT count(*) INTO v_count FROM public.clan_members WHERE clan_id = p_clan_id;
  IF v_count >= v_clan.max_members THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Clan sudah penuh.');
  END IF;

  INSERT INTO public.clan_join_requests (clan_id, user_id, message)
  VALUES (p_clan_id, p_actor, coalesce(p_message, ''))
  RETURNING id INTO v_req_id;

  RETURN jsonb_build_object('ok', true, 'request_id', v_req_id, 'status', 'pending');
EXCEPTION
  WHEN unique_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Permintaan bergabung ke clan ini masih menunggu persetujuan.');
  WHEN check_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Pesan permintaan maksimal 200 karakter.');
END;
$$;

-- ---------------------------------------------------------------- decide request ----
CREATE OR REPLACE FUNCTION public.kyora_clan_decide_request(
  p_actor TEXT,
  p_clan_id UUID,
  p_request_id UUID,
  p_approve BOOLEAN
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_clan public.clans%ROWTYPE;
  v_role TEXT;
  v_req public.clan_join_requests%ROWTYPE;
  v_count INTEGER;
BEGIN
  SELECT * INTO v_clan FROM public.clans WHERE id = p_clan_id FOR UPDATE;
  IF NOT FOUND OR v_clan.status <> 'active' THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL OR NOT public.kyora_clan_has_perm(v_role, 'review_requests') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin memproses permintaan bergabung.');
  END IF;

  SELECT * INTO v_req FROM public.clan_join_requests
  WHERE id = p_request_id AND clan_id = p_clan_id FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Permintaan bergabung tidak ditemukan.');
  END IF;

  IF v_req.status <> 'pending' THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Permintaan bergabung ini sudah diproses.');
  END IF;

  IF p_approve THEN
    IF EXISTS (SELECT 1 FROM public.clan_members WHERE user_id = v_req.user_id) THEN
      RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Pengguna tersebut sudah bergabung di clan lain.');
    END IF;

    SELECT count(*) INTO v_count FROM public.clan_members WHERE clan_id = p_clan_id;
    IF v_count >= v_clan.max_members THEN
      RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Clan sudah penuh.');
    END IF;

    INSERT INTO public.clan_members (clan_id, user_id, role) VALUES (p_clan_id, v_req.user_id, 'member');
    UPDATE public.clan_join_requests
    SET status = 'approved', decided_by = p_actor, decided_at = now()
    WHERE id = p_request_id;

    UPDATE public.clan_join_requests
    SET status = 'cancelled', decided_at = now()
    WHERE user_id = v_req.user_id AND id <> p_request_id AND status = 'pending';

    UPDATE public.clan_invites
    SET status = 'cancelled', responded_at = now()
    WHERE invitee_id = v_req.user_id AND status = 'pending';

    RETURN jsonb_build_object('ok', true, 'status', 'approved', 'user_id', v_req.user_id);
  ELSE
    UPDATE public.clan_join_requests
    SET status = 'rejected', decided_by = p_actor, decided_at = now()
    WHERE id = p_request_id;

    RETURN jsonb_build_object('ok', true, 'status', 'rejected', 'user_id', v_req.user_id);
  END IF;
END;
$$;

-- ---------------------------------------------------------------- cancel request ----
CREATE OR REPLACE FUNCTION public.kyora_clan_cancel_request(
  p_actor TEXT,
  p_request_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_req public.clan_join_requests%ROWTYPE;
BEGIN
  SELECT * INTO v_req FROM public.clan_join_requests WHERE id = p_request_id FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Permintaan bergabung tidak ditemukan.');
  END IF;

  IF v_req.user_id <> p_actor THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin membatalkan permintaan ini.');
  END IF;

  IF v_req.status <> 'pending' THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Permintaan ini sudah diproses.');
  END IF;

  UPDATE public.clan_join_requests
  SET status = 'cancelled', decided_at = now()
  WHERE id = p_request_id;

  RETURN jsonb_build_object('ok', true, 'status', 'cancelled');
END;
$$;

-- ----------------------------------------------------------------- invite member ----
CREATE OR REPLACE FUNCTION public.kyora_clan_invite(
  p_actor TEXT,
  p_clan_id UUID,
  p_invitee_id TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_clan public.clans%ROWTYPE;
  v_settings public.clan_settings%ROWTYPE;
  v_role TEXT;
  v_count INTEGER;
  v_active_invites INTEGER;
  v_last_invite TIMESTAMPTZ;
  v_sisa INTEGER;
  v_invite_id UUID;
BEGIN
  IF p_actor = p_invitee_id THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Tidak bisa mengundang diri sendiri.');
  END IF;

  SELECT * INTO v_clan FROM public.clans WHERE id = p_clan_id FOR UPDATE;
  IF NOT FOUND OR v_clan.status <> 'active' THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL OR NOT public.kyora_clan_has_perm(v_role, 'invite_member') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin mengundang anggota.');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.users WHERE id = p_invitee_id) THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Pengguna yang diundang tidak ditemukan.');
  END IF;

  IF EXISTS (SELECT 1 FROM public.clan_members WHERE user_id = p_invitee_id) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Pengguna tersebut sudah tergabung di sebuah clan.');
  END IF;

  SELECT count(*) INTO v_count FROM public.clan_members WHERE clan_id = p_clan_id;
  IF v_count >= v_clan.max_members THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Clan sudah penuh.');
  END IF;

  -- Kedaluwarsakan undangan lama lebih dulu.
  UPDATE public.clan_invites
  SET status = 'expired', responded_at = now()
  WHERE clan_id = p_clan_id AND status = 'pending' AND expires_at <= now();

  INSERT INTO public.clan_settings (clan_id) VALUES (p_clan_id) ON CONFLICT DO NOTHING;
  SELECT * INTO v_settings FROM public.clan_settings WHERE clan_id = p_clan_id;

  IF v_settings.invite_cooldown_seconds > 0 THEN
    SELECT max(created_at) INTO v_last_invite FROM public.clan_invites WHERE inviter_id = p_actor;
    IF v_last_invite IS NOT NULL AND v_last_invite + make_interval(secs => v_settings.invite_cooldown_seconds) > now() THEN
      v_sisa := ceil(extract(epoch FROM (v_last_invite + make_interval(secs => v_settings.invite_cooldown_seconds) - now())))::INTEGER;
      RETURN jsonb_build_object('ok', false, 'status', 429, 'error', format('Sabar ya — tunggu %s detik sebelum mengirim undangan lagi.', greatest(v_sisa, 1)));
    END IF;
  END IF;

  INSERT INTO public.clan_invites (clan_id, inviter_id, invitee_id)
  VALUES (p_clan_id, p_actor, p_invitee_id)
  RETURNING id INTO v_invite_id;

  RETURN jsonb_build_object('ok', true, 'invite_id', v_invite_id, 'status', 'pending');
EXCEPTION
  WHEN unique_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Undangan untuk pengguna ini masih aktif.');
END;
$$;

-- ---------------------------------------------------------------- respond invite ----
CREATE OR REPLACE FUNCTION public.kyora_clan_respond_invite(
  p_actor TEXT,
  p_invite_id UUID,
  p_accept BOOLEAN
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_inv public.clan_invites%ROWTYPE;
  v_clan public.clans%ROWTYPE;
  v_count INTEGER;
BEGIN
  SELECT * INTO v_inv FROM public.clan_invites WHERE id = p_invite_id FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Undangan tidak ditemukan.');
  END IF;

  IF v_inv.invitee_id <> p_actor THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Undangan ini bukan untuk kamu.');
  END IF;

  IF v_inv.status <> 'pending' THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Undangan ini sudah tidak berlaku.');
  END IF;

  IF v_inv.expires_at <= now() THEN
    UPDATE public.clan_invites SET status = 'expired', responded_at = now() WHERE id = p_invite_id;
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Undangan sudah kedaluwarsa.');
  END IF;

  IF NOT p_accept THEN
    UPDATE public.clan_invites SET status = 'declined', responded_at = now() WHERE id = p_invite_id;
    RETURN jsonb_build_object('ok', true, 'status', 'declined', 'clan_id', v_inv.clan_id);
  END IF;

  SELECT * INTO v_clan FROM public.clans WHERE id = v_inv.clan_id FOR UPDATE;
  IF NOT FOUND OR v_clan.status <> 'active' THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan sudah tidak aktif.');
  END IF;

  IF EXISTS (SELECT 1 FROM public.clan_members WHERE user_id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Kamu sudah tergabung di sebuah clan.');
  END IF;

  SELECT count(*) INTO v_count FROM public.clan_members WHERE clan_id = v_inv.clan_id;
  IF v_count >= v_clan.max_members THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Clan sudah penuh.');
  END IF;

  INSERT INTO public.clan_members (clan_id, user_id, role) VALUES (v_inv.clan_id, p_actor, 'member');
  UPDATE public.clan_invites SET status = 'accepted', responded_at = now() WHERE id = p_invite_id;

  UPDATE public.clan_join_requests
  SET status = 'cancelled', decided_at = now()
  WHERE user_id = p_actor AND status = 'pending';

  UPDATE public.clan_invites
  SET status = 'cancelled', responded_at = now()
  WHERE invitee_id = p_actor AND id <> p_invite_id AND status = 'pending';

  RETURN jsonb_build_object('ok', true, 'status', 'accepted', 'clan_id', v_inv.clan_id);
END;
$$;

-- ----------------------------------------------------------------- cancel invite ----
CREATE OR REPLACE FUNCTION public.kyora_clan_cancel_invite(
  p_actor TEXT,
  p_clan_id UUID,
  p_invite_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_role TEXT;
  v_inv public.clan_invites%ROWTYPE;
BEGIN
  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL OR NOT public.kyora_clan_has_perm(v_role, 'invite_member') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin membatalkan undangan.');
  END IF;

  SELECT * INTO v_inv FROM public.clan_invites WHERE id = p_invite_id AND clan_id = p_clan_id FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Undangan tidak ditemukan.');
  END IF;

  IF v_inv.status <> 'pending' THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Undangan ini sudah tidak aktif.');
  END IF;

  UPDATE public.clan_invites SET status = 'cancelled', responded_at = now() WHERE id = p_invite_id;
  RETURN jsonb_build_object('ok', true, 'status', 'cancelled');
END;
$$;

-- -------------------------------------------------------------------- leave clan ----
CREATE OR REPLACE FUNCTION public.kyora_clan_leave(
  p_actor TEXT,
  p_clan_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_role TEXT;
BEGIN
  PERFORM 1 FROM public.clans WHERE id = p_clan_id AND status = 'active' FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor FOR UPDATE;
  IF v_role IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Kamu bukan anggota clan ini.');
  END IF;

  IF v_role = 'leader' THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Leader tidak bisa keluar tanpa transfer kepemimpinan atau membubarkan clan.');
  END IF;

  DELETE FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  RETURN jsonb_build_object('ok', true, 'clan_id', p_clan_id);
END;
$$;

-- ------------------------------------------------------------------- kick member ----
CREATE OR REPLACE FUNCTION public.kyora_clan_kick(
  p_actor TEXT,
  p_clan_id UUID,
  p_target_id TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_actor_role TEXT;
  v_target_role TEXT;
  v_actor_rank INTEGER;
  v_target_rank INTEGER;
BEGIN
  IF p_actor = p_target_id THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Tidak bisa mengeluarkan diri sendiri.');
  END IF;

  PERFORM 1 FROM public.clans WHERE id = p_clan_id AND status = 'active' FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  SELECT m.role, r.rank INTO v_actor_role, v_actor_rank
  FROM public.clan_members m
  JOIN public.clan_roles r ON r.role = m.role
  WHERE m.clan_id = p_clan_id AND m.user_id = p_actor;

  IF v_actor_role IS NULL OR NOT public.kyora_clan_has_perm(v_actor_role, 'kick_member') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin mengeluarkan anggota.');
  END IF;

  SELECT m.role, r.rank INTO v_target_role, v_target_rank
  FROM public.clan_members m
  JOIN public.clan_roles r ON r.role = m.role
  WHERE m.clan_id = p_clan_id AND m.user_id = p_target_id FOR UPDATE;

  IF v_target_role IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Anggota tidak ditemukan di clan ini.');
  END IF;

  IF v_actor_rank <= v_target_rank THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Tidak bisa mengeluarkan anggota dengan role setara atau lebih tinggi.');
  END IF;

  DELETE FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_target_id;
  RETURN jsonb_build_object('ok', true, 'kicked_user_id', p_target_id);
END;
$$;

-- ------------------------------------------------------------------- change role ----
CREATE OR REPLACE FUNCTION public.kyora_clan_change_role(
  p_actor TEXT,
  p_clan_id UUID,
  p_target_id TEXT,
  p_new_role TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_actor_role TEXT;
  v_actor_rank INTEGER;
  v_target_role TEXT;
  v_target_rank INTEGER;
  v_new_rank INTEGER;
BEGIN
  IF p_actor = p_target_id THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Tidak bisa mengubah role diri sendiri.');
  END IF;

  IF p_new_role = 'leader' THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Gunakan fitur transfer kepemimpinan untuk menjadikan Leader.');
  END IF;

  SELECT rank INTO v_new_rank FROM public.clan_roles WHERE role = p_new_role;
  IF v_new_rank IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Role tidak valid.');
  END IF;

  PERFORM 1 FROM public.clans WHERE id = p_clan_id AND status = 'active' FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  SELECT m.role, r.rank INTO v_actor_role, v_actor_rank
  FROM public.clan_members m
  JOIN public.clan_roles r ON r.role = m.role
  WHERE m.clan_id = p_clan_id AND m.user_id = p_actor;

  IF v_actor_role IS NULL OR NOT public.kyora_clan_has_perm(v_actor_role, 'change_role') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin mengubah role anggota.');
  END IF;

  SELECT m.role, r.rank INTO v_target_role, v_target_rank
  FROM public.clan_members m
  JOIN public.clan_roles r ON r.role = m.role
  WHERE m.clan_id = p_clan_id AND m.user_id = p_target_id FOR UPDATE;

  IF v_target_role IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Anggota tidak ditemukan di clan ini.');
  END IF;

  IF v_actor_rank <= v_target_rank THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Tidak bisa mengubah role anggota yang setara atau lebih tinggi.');
  END IF;

  IF v_new_rank >= v_actor_rank THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Tidak bisa menaikkan role menjadi setara atau di atas dirimu.');
  END IF;

  UPDATE public.clan_members SET role = p_new_role WHERE clan_id = p_clan_id AND user_id = p_target_id;
  RETURN jsonb_build_object('ok', true, 'user_id', p_target_id, 'role', p_new_role);
END;
$$;

-- --------------------------------------------------------------- transfer leader ----
CREATE OR REPLACE FUNCTION public.kyora_clan_transfer_leader(
  p_actor TEXT,
  p_clan_id UUID,
  p_target_id TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_actor_role TEXT;
BEGIN
  IF p_actor = p_target_id THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Tidak bisa transfer kepemimpinan ke diri sendiri.');
  END IF;

  PERFORM 1 FROM public.clans WHERE id = p_clan_id AND status = 'active' FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  SELECT role INTO v_actor_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor FOR UPDATE;
  IF v_actor_role <> 'leader' OR NOT public.kyora_clan_has_perm(v_actor_role, 'transfer_leader') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Hanya Leader yang bisa mentransfer kepemimpinan.');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_target_id FOR UPDATE) THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Calon Leader bukan anggota clan ini.');
  END IF;

  -- Turunkan leader lama lebih dulu agar indeks unik satu leader tetap terpenuhi.
  UPDATE public.clan_members SET role = 'vice' WHERE clan_id = p_clan_id AND user_id = p_actor;
  UPDATE public.clan_members SET role = 'leader' WHERE clan_id = p_clan_id AND user_id = p_target_id;

  RETURN jsonb_build_object('ok', true, 'new_leader_id', p_target_id, 'previous_leader_role', 'vice');
END;
$$;

-- ------------------------------------------------------------------ disband clan ----
CREATE OR REPLACE FUNCTION public.kyora_clan_disband(
  p_actor TEXT,
  p_clan_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_actor_role TEXT;
BEGIN
  PERFORM 1 FROM public.clans WHERE id = p_clan_id AND status = 'active' FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  SELECT role INTO v_actor_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor FOR UPDATE;
  IF v_actor_role <> 'leader' OR NOT public.kyora_clan_has_perm(v_actor_role, 'disband_clan') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Hanya Leader yang bisa membubarkan clan.');
  END IF;

  UPDATE public.clans SET status = 'disbanded', disbanded_at = now(), updated_at = now() WHERE id = p_clan_id;
  UPDATE public.clan_join_requests SET status = 'cancelled', decided_at = now() WHERE clan_id = p_clan_id AND status = 'pending';
  UPDATE public.clan_invites SET status = 'cancelled', responded_at = now() WHERE clan_id = p_clan_id AND status = 'pending';
  DELETE FROM public.clan_members WHERE clan_id = p_clan_id;

  RETURN jsonb_build_object('ok', true, 'clan_id', p_clan_id, 'status', 'disbanded');
END;
$$;

REVOKE ALL ON FUNCTION public.kyora_clan_has_perm(TEXT, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_create(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_update(TEXT, UUID, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_update_settings(TEXT, UUID, INTEGER, INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_join(TEXT, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_request(TEXT, UUID, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_decide_request(TEXT, UUID, UUID, BOOLEAN) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_cancel_request(TEXT, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_invite(TEXT, UUID, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_respond_invite(TEXT, UUID, BOOLEAN) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_cancel_invite(TEXT, UUID, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_leave(TEXT, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_kick(TEXT, UUID, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_change_role(TEXT, UUID, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_transfer_leader(TEXT, UUID, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_disband(TEXT, UUID) FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.kyora_clan_has_perm(TEXT, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_create(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_update(TEXT, UUID, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_update_settings(TEXT, UUID, INTEGER, INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_join(TEXT, UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_request(TEXT, UUID, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_decide_request(TEXT, UUID, UUID, BOOLEAN) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_cancel_request(TEXT, UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_invite(TEXT, UUID, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_respond_invite(TEXT, UUID, BOOLEAN) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_cancel_invite(TEXT, UUID, UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_leave(TEXT, UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_kick(TEXT, UUID, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_change_role(TEXT, UUID, TEXT, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_transfer_leader(TEXT, UUID, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_disband(TEXT, UUID) TO service_role;

NOTIFY pgrst, 'reload schema';

-- === 20261224_kyora_clan_tahap3.sql ===
-- Kyora: Clan tahap 3 — ekonomi clan (XP, level, kontribusi, wallet, ledger, daily reward).
-- Aman dijalankan berulang (idempoten). Tidak ada DROP/TRUNCATE/DELETE data pengguna.
SELECT pg_advisory_xact_lock(20261224);

-- ---------------------------------------------------------- progression & wallet ----
CREATE TABLE IF NOT EXISTS public.clan_progression (
  clan_id    UUID PRIMARY KEY REFERENCES public.clans(id) ON DELETE CASCADE,
  xp         BIGINT NOT NULL DEFAULT 0 CHECK (xp >= 0),
  level      INTEGER NOT NULL DEFAULT 1 CHECK (level BETWEEN 1 AND 100),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.clan_wallets (
  clan_id    UUID PRIMARY KEY REFERENCES public.clans(id) ON DELETE CASCADE,
  balance    BIGINT NOT NULL DEFAULT 0 CHECK (balance >= 0),
  total_in   BIGINT NOT NULL DEFAULT 0 CHECK (total_in >= 0),
  total_out  BIGINT NOT NULL DEFAULT 0 CHECK (total_out >= 0),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.clan_wallet_ledger (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  clan_id         UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  tx_type         TEXT NOT NULL CHECK (tx_type IN ('donation', 'spend', 'level_up_reward', 'season_reward', 'cosmetic_purchase')),
  amount          BIGINT NOT NULL CHECK (amount > 0),
  actor_id        TEXT REFERENCES public.users(id) ON DELETE SET NULL ON UPDATE CASCADE,
  balance_before  BIGINT NOT NULL CHECK (balance_before >= 0),
  balance_after   BIGINT NOT NULL CHECK (balance_after >= 0),
  note            TEXT NOT NULL DEFAULT '' CHECK (char_length(note) <= 200),
  idempotency_key TEXT,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX IF NOT EXISTS clan_wallet_ledger_idem_idx
  ON public.clan_wallet_ledger (clan_id, idempotency_key) WHERE idempotency_key IS NOT NULL;
CREATE INDEX IF NOT EXISTS clan_wallet_ledger_clan_idx
  ON public.clan_wallet_ledger (clan_id, created_at DESC, id DESC);

-- --------------------------------------------------------- kontribusi & klaim harian ----
CREATE TABLE IF NOT EXISTS public.clan_member_contributions (
  clan_id         UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  user_id         TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  total_xp        BIGINT NOT NULL DEFAULT 0 CHECK (total_xp >= 0),
  daily_xp        BIGINT NOT NULL DEFAULT 0 CHECK (daily_xp >= 0),
  total_donated   BIGINT NOT NULL DEFAULT 0 CHECK (total_donated >= 0),
  daily_donated   BIGINT NOT NULL DEFAULT 0 CHECK (daily_donated >= 0),
  last_daily_date DATE NOT NULL DEFAULT (now() AT TIME ZONE 'Asia/Jakarta')::date,
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (clan_id, user_id)
);
CREATE INDEX IF NOT EXISTS clan_contrib_clan_xp_idx
  ON public.clan_member_contributions (clan_id, total_xp DESC, user_id);

CREATE TABLE IF NOT EXISTS public.clan_daily_claims (
  user_id        TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  claim_date     DATE NOT NULL,
  clan_id        UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  reward_kyrstal BIGINT NOT NULL CHECK (reward_kyrstal >= 0),
  reward_xp      BIGINT NOT NULL CHECK (reward_xp >= 0),
  created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, claim_date)
);

CREATE TABLE IF NOT EXISTS public.clan_level_rewards (
  clan_id        UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  level          INTEGER NOT NULL CHECK (level >= 2),
  reward_kyrstal BIGINT NOT NULL CHECK (reward_kyrstal > 0),
  granted_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (clan_id, level)
);

-- Backfill clan yang sudah ada sebelum migrasi tahap 3
INSERT INTO public.clan_progression (clan_id)
SELECT id FROM public.clans ON CONFLICT DO NOTHING;

INSERT INTO public.clan_wallets (clan_id)
SELECT id FROM public.clans ON CONFLICT DO NOTHING;

-- Pastikan setiap clan baru otomatis punya baris progression & wallet
CREATE OR REPLACE FUNCTION public.kyora_clan_init_ekonomi_trg()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.clan_progression (clan_id) VALUES (NEW.id) ON CONFLICT DO NOTHING;
  INSERT INTO public.clan_wallets (clan_id) VALUES (NEW.id) ON CONFLICT DO NOTHING;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_clan_init_ekonomi ON public.clans;
CREATE TRIGGER trg_clan_init_ekonomi
AFTER INSERT ON public.clans
FOR EACH ROW EXECUTE FUNCTION public.kyora_clan_init_ekonomi_trg();

-- --------------------------------------------------------------- kurva level clan ----
-- Level L butuh kumulatif XP = 500 * (L - 1) * L:
-- L1=0, L2=1000, L3=3000, L4=6000, L5=10000, ..., max L50.
CREATE OR REPLACE FUNCTION public.kyora_clan_level_for_xp(p_xp BIGINT)
RETURNS INTEGER
LANGUAGE plpgsql
IMMUTABLE
AS $$
DECLARE
  v_lvl INTEGER := 1;
  v_xp BIGINT := greatest(coalesce(p_xp, 0), 0);
BEGIN
  WHILE v_lvl < 250 AND v_xp >= (500::BIGINT * v_lvl * (v_lvl + 1)) LOOP
    v_lvl := v_lvl + 1;
  END LOOP;
  RETURN v_lvl;
END;
$$;

-- ------------------------------------------------ internal add XP + level up reward ----
CREATE OR REPLACE FUNCTION public.kyora_clan_add_xp_internal(
  p_clan_id UUID,
  p_user_id TEXT,
  p_xp BIGINT,
  p_donated BIGINT DEFAULT 0
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_today DATE := (now() AT TIME ZONE 'Asia/Jakarta')::date;
  v_prog public.clan_progression%ROWTYPE;
  v_new_xp BIGINT;
  v_old_level INTEGER;
  v_new_level INTEGER;
  v_lvl INTEGER;
  v_lvl_reward BIGINT;
  v_wallet public.clan_wallets%ROWTYPE;
  v_reward_total BIGINT := 0;
BEGIN
  INSERT INTO public.clan_progression (clan_id) VALUES (p_clan_id) ON CONFLICT DO NOTHING;
  INSERT INTO public.clan_wallets (clan_id) VALUES (p_clan_id) ON CONFLICT DO NOTHING;

  SELECT * INTO v_prog FROM public.clan_progression WHERE clan_id = p_clan_id FOR UPDATE;
  v_old_level := v_prog.level;
  v_new_xp := v_prog.xp + greatest(coalesce(p_xp, 0), 0);
  v_new_level := public.kyora_clan_level_for_xp(v_new_xp);

  UPDATE public.clan_progression
  SET xp = v_new_xp, level = v_new_level, updated_at = now()
  WHERE clan_id = p_clan_id;

  IF p_user_id IS NOT NULL THEN
    INSERT INTO public.clan_member_contributions (
      clan_id, user_id, total_xp, daily_xp, total_donated, daily_donated, last_daily_date
    ) VALUES (
      p_clan_id, p_user_id, greatest(p_xp, 0), greatest(p_xp, 0), greatest(p_donated, 0), greatest(p_donated, 0), v_today
    )
    ON CONFLICT (clan_id, user_id) DO UPDATE SET
      total_xp = public.clan_member_contributions.total_xp + greatest(p_xp, 0),
      daily_xp = CASE
        WHEN public.clan_member_contributions.last_daily_date = v_today
          THEN public.clan_member_contributions.daily_xp + greatest(p_xp, 0)
        ELSE greatest(p_xp, 0)
      END,
      total_donated = public.clan_member_contributions.total_donated + greatest(p_donated, 0),
      daily_donated = CASE
        WHEN public.clan_member_contributions.last_daily_date = v_today
          THEN public.clan_member_contributions.daily_donated + greatest(p_donated, 0)
        ELSE greatest(p_donated, 0)
      END,
      last_daily_date = v_today,
      updated_at = now();
  END IF;

  IF v_new_level > v_old_level THEN
    SELECT * INTO v_wallet FROM public.clan_wallets WHERE clan_id = p_clan_id FOR UPDATE;
    FOR v_lvl IN (v_old_level + 1)..v_new_level LOOP
      v_lvl_reward := 50::BIGINT * v_lvl;
      INSERT INTO public.clan_level_rewards (clan_id, level, reward_kyrstal)
      VALUES (p_clan_id, v_lvl, v_lvl_reward)
      ON CONFLICT (clan_id, level) DO NOTHING;

      IF FOUND THEN
        INSERT INTO public.clan_wallet_ledger (
          clan_id, tx_type, amount, actor_id, balance_before, balance_after, note
        ) VALUES (
          p_clan_id, 'level_up_reward', v_lvl_reward, p_user_id,
          v_wallet.balance, v_wallet.balance + v_lvl_reward,
          format('Bonus naik ke Level %s', v_lvl)
        );
        v_wallet.balance := v_wallet.balance + v_lvl_reward;
        v_wallet.total_in := v_wallet.total_in + v_lvl_reward;
        v_reward_total := v_reward_total + v_lvl_reward;
      END IF;
    END LOOP;

    IF v_reward_total > 0 THEN
      UPDATE public.clan_wallets
      SET balance = v_wallet.balance, total_in = v_wallet.total_in, updated_at = now()
      WHERE clan_id = p_clan_id;
    END IF;
  END IF;

  RETURN jsonb_build_object(
    'xp', v_new_xp,
    'old_level', v_old_level,
    'new_level', v_new_level,
    'leveled_up', v_new_level > v_old_level,
    'level_up_reward', v_reward_total
  );
END;
$$;

-- ---------------------------------------------------------------------- donasi clan ----
CREATE OR REPLACE FUNCTION public.kyora_clan_donate(
  p_actor TEXT,
  p_clan_id UUID,
  p_amount BIGINT,
  p_idempotency_key TEXT DEFAULT NULL,
  p_note TEXT DEFAULT ''
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_idem TEXT := nullif(btrim(coalesce(p_idempotency_key, '')), '');
  v_existing public.clan_wallet_ledger%ROWTYPE;
  v_user_bal BIGINT;
  v_wallet public.clan_wallets%ROWTYPE;
  v_xp_gain BIGINT;
  v_prog_res JSONB;
BEGIN
  IF p_amount IS NULL OR p_amount < 1 OR p_amount > 100000 THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Jumlah donasi harus antara 1 hingga 100.000 Kyrstal.');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.clans WHERE id = p_clan_id AND status = 'active') THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Hanya anggota clan yang bisa berdonasi ke clan ini.');
  END IF;

  IF v_idem IS NOT NULL THEN
    SELECT * INTO v_existing FROM public.clan_wallet_ledger
    WHERE clan_id = p_clan_id AND idempotency_key = v_idem;
    IF FOUND THEN
      RETURN jsonb_build_object(
        'ok', true,
        'idempotent', true,
        'ledger_id', v_existing.id,
        'amount', v_existing.amount,
        'balance_after', v_existing.balance_after
      );
    END IF;
  END IF;

  -- Kunci baris saldo pengguna lebih dulu (urutan lock konsisten: user_kyrstal -> clan_wallets)
  INSERT INTO public.user_kyrstal (user_id, saldo, total_didapat) VALUES (p_actor, 0, 0) ON CONFLICT DO NOTHING;
  SELECT saldo INTO v_user_bal FROM public.user_kyrstal WHERE user_id = p_actor FOR UPDATE;
  IF coalesce(v_user_bal, 0) < p_amount THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Saldo Kyrstal kamu tidak mencukupi.');
  END IF;

  INSERT INTO public.clan_wallets (clan_id) VALUES (p_clan_id) ON CONFLICT DO NOTHING;
  SELECT * INTO v_wallet FROM public.clan_wallets WHERE clan_id = p_clan_id FOR UPDATE;

  UPDATE public.user_kyrstal
  SET saldo = saldo - p_amount, updated_at = now()
  WHERE user_id = p_actor;

  UPDATE public.clan_wallets
  SET balance = v_wallet.balance + p_amount,
      total_in = v_wallet.total_in + p_amount,
      updated_at = now()
  WHERE clan_id = p_clan_id;

  INSERT INTO public.clan_wallet_ledger (
    clan_id, tx_type, amount, actor_id, balance_before, balance_after, note, idempotency_key
  ) VALUES (
    p_clan_id, 'donation', p_amount, p_actor,
    v_wallet.balance, v_wallet.balance + p_amount,
    left(btrim(coalesce(p_note, '')), 200),
    v_idem
  );

  v_xp_gain := p_amount * 10;
  v_prog_res := public.kyora_clan_add_xp_internal(p_clan_id, p_actor, v_xp_gain, p_amount);

  RETURN jsonb_build_object(
    'ok', true,
    'amount', p_amount,
    'xp_gained', v_xp_gain,
    'user_balance_after', v_user_bal - p_amount,
    'wallet_balance_after', (SELECT balance FROM public.clan_wallets WHERE clan_id = p_clan_id),
    'progression', v_prog_res
  );
EXCEPTION
  WHEN unique_violation THEN
    IF v_idem IS NOT NULL THEN
      SELECT * INTO v_existing FROM public.clan_wallet_ledger
      WHERE clan_id = p_clan_id AND idempotency_key = v_idem;
      IF FOUND THEN
        RETURN jsonb_build_object('ok', true, 'idempotent', true, 'ledger_id', v_existing.id, 'balance_after', v_existing.balance_after);
      END IF;
    END IF;
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Transaksi bentrok, silakan coba lagi.');
END;
$$;

-- ------------------------------------------------------------------ wallet spend ----
CREATE OR REPLACE FUNCTION public.kyora_clan_wallet_spend(
  p_actor TEXT,
  p_clan_id UUID,
  p_amount BIGINT,
  p_note TEXT,
  p_idempotency_key TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_role TEXT;
  v_idem TEXT := nullif(btrim(coalesce(p_idempotency_key, '')), '');
  v_existing public.clan_wallet_ledger%ROWTYPE;
  v_wallet public.clan_wallets%ROWTYPE;
  v_note TEXT := left(btrim(coalesce(p_note, '')), 200);
BEGIN
  IF p_amount IS NULL OR p_amount < 1 OR p_amount > 1000000 THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Jumlah pengeluaran wallet tidak valid.');
  END IF;

  IF v_note = '' THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Catatan pengeluaran wallet wajib diisi.');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.clans WHERE id = p_clan_id AND status = 'active') THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL OR NOT public.kyora_clan_has_perm(v_role, 'manage_wallet') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin menggunakan wallet clan.');
  END IF;

  IF v_idem IS NOT NULL THEN
    SELECT * INTO v_existing FROM public.clan_wallet_ledger
    WHERE clan_id = p_clan_id AND idempotency_key = v_idem;
    IF FOUND THEN
      RETURN jsonb_build_object('ok', true, 'idempotent', true, 'ledger_id', v_existing.id, 'balance_after', v_existing.balance_after);
    END IF;
  END IF;

  SELECT * INTO v_wallet FROM public.clan_wallets WHERE clan_id = p_clan_id FOR UPDATE;
  IF NOT FOUND OR v_wallet.balance < p_amount THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Saldo wallet clan tidak mencukupi.');
  END IF;

  UPDATE public.clan_wallets
  SET balance = v_wallet.balance - p_amount,
      total_out = v_wallet.total_out + p_amount,
      updated_at = now()
  WHERE clan_id = p_clan_id;

  INSERT INTO public.clan_wallet_ledger (
    clan_id, tx_type, amount, actor_id, balance_before, balance_after, note, idempotency_key
  ) VALUES (
    p_clan_id, 'spend', p_amount, p_actor,
    v_wallet.balance, v_wallet.balance - p_amount,
    v_note, v_idem
  );

  RETURN jsonb_build_object(
    'ok', true,
    'amount', p_amount,
    'balance_before', v_wallet.balance,
    'balance_after', v_wallet.balance - p_amount
  );
END;
$$;

-- ------------------------------------------------------------------ daily reward ----
CREATE OR REPLACE FUNCTION public.kyora_clan_claim_daily(
  p_actor TEXT,
  p_clan_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_today DATE := (now() AT TIME ZONE 'Asia/Jakarta')::date;
  v_level INTEGER;
  v_reward_kyrstal BIGINT;
  v_reward_xp BIGINT;
  v_prog_res JSONB;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.clans WHERE id = p_clan_id AND status = 'active') THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu bukan anggota clan ini.');
  END IF;

  SELECT level INTO v_level FROM public.clan_progression WHERE clan_id = p_clan_id;
  v_level := coalesce(v_level, 1);
  v_reward_kyrstal := least(10 + (v_level - 1) * 5, 200);
  v_reward_xp := 50 + (v_level - 1) * 10;

  -- Unique PK (user_id, claim_date) menjamin mustahil klaim ganda paralel.
  INSERT INTO public.clan_daily_claims (
    user_id, claim_date, clan_id, reward_kyrstal, reward_xp
  ) VALUES (
    p_actor, v_today, p_clan_id, v_reward_kyrstal, v_reward_xp
  );

  INSERT INTO public.user_kyrstal (user_id, saldo, total_didapat)
  VALUES (p_actor, v_reward_kyrstal, v_reward_kyrstal)
  ON CONFLICT (user_id) DO UPDATE SET
    saldo = public.user_kyrstal.saldo + v_reward_kyrstal,
    total_didapat = public.user_kyrstal.total_didapat + v_reward_kyrstal,
    updated_at = now();

  v_prog_res := public.kyora_clan_add_xp_internal(p_clan_id, p_actor, v_reward_xp, 0);

  RETURN jsonb_build_object(
    'ok', true,
    'claim_date', v_today,
    'reward_kyrstal', v_reward_kyrstal,
    'reward_xp', v_reward_xp,
    'progression', v_prog_res
  );
EXCEPTION
  WHEN unique_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Hadiah harian clan hari ini sudah diklaim.');
END;
$$;

-- ------------------------------------------------------------------- RLS & grant ----
ALTER TABLE public.clan_progression          ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_wallets              ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_wallet_ledger        ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_member_contributions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_daily_claims         ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_level_rewards        ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.clan_progression          FROM anon, authenticated;
REVOKE ALL ON public.clan_wallets              FROM anon, authenticated;
REVOKE ALL ON public.clan_wallet_ledger        FROM anon, authenticated;
REVOKE ALL ON public.clan_member_contributions FROM anon, authenticated;
REVOKE ALL ON public.clan_daily_claims         FROM anon, authenticated;
REVOKE ALL ON public.clan_level_rewards        FROM anon, authenticated;

GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_progression          TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_wallets              TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_wallet_ledger        TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_member_contributions TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_daily_claims         TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_level_rewards        TO service_role;

REVOKE ALL ON FUNCTION public.kyora_clan_level_for_xp(BIGINT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_add_xp_internal(UUID, TEXT, BIGINT, BIGINT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_donate(TEXT, UUID, BIGINT, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_wallet_spend(TEXT, UUID, BIGINT, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_claim_daily(TEXT, UUID) FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.kyora_clan_level_for_xp(BIGINT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_add_xp_internal(UUID, TEXT, BIGINT, BIGINT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_donate(TEXT, UUID, BIGINT, TEXT, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_wallet_spend(TEXT, UUID, BIGINT, TEXT, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_claim_daily(TEXT, UUID) TO service_role;

NOTIFY pgrst, 'reload schema';

-- === 20261225_kyora_clan_tahap4.sql ===
-- Kyora: Clan tahap 4 — leaderboard, season, dan kosmetik clan.
-- Aman dijalankan berulang (idempoten). Tidak ada DROP/TRUNCATE/DELETE data pengguna.
SELECT pg_advisory_xact_lock(20261225);

-- ---------------------------------------------------------------------- seasons ----
CREATE TABLE IF NOT EXISTS public.clan_seasons (
  id                     UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name                   TEXT NOT NULL,
  starts_at              TIMESTAMPTZ NOT NULL,
  ends_at                TIMESTAMPTZ NOT NULL,
  status                 TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'closed')),
  rewards_distributed_at TIMESTAMPTZ,
  created_at             TIMESTAMPTZ NOT NULL DEFAULT now(),
  CHECK (ends_at > starts_at)
);
CREATE UNIQUE INDEX IF NOT EXISTS clan_seasons_one_active_idx
  ON public.clan_seasons (status) WHERE status = 'active';

CREATE TABLE IF NOT EXISTS public.clan_season_standings (
  season_id      UUID NOT NULL REFERENCES public.clan_seasons(id) ON DELETE CASCADE,
  clan_id        UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  xp             BIGINT NOT NULL DEFAULT 0 CHECK (xp >= 0),
  activity_score BIGINT NOT NULL DEFAULT 0 CHECK (activity_score >= 0),
  rank           INTEGER,
  reward_kyrstal BIGINT NOT NULL DEFAULT 0 CHECK (reward_kyrstal >= 0),
  rewarded_at    TIMESTAMPTZ,
  PRIMARY KEY (season_id, clan_id)
);
CREATE INDEX IF NOT EXISTS clan_season_standings_rank_idx
  ON public.clan_season_standings (season_id, xp DESC, activity_score DESC, clan_id);

-- Seed season perdana bila belum ada season sama sekali
INSERT INTO public.clan_seasons (name, starts_at, ends_at, status)
SELECT
  'Season 1: Dawn of Aurora',
  date_trunc('month', now() AT TIME ZONE 'Asia/Jakarta') AT TIME ZONE 'Asia/Jakarta',
  (date_trunc('month', now() AT TIME ZONE 'Asia/Jakarta') + interval '1 month') AT TIME ZONE 'Asia/Jakarta',
  'active'
WHERE NOT EXISTS (SELECT 1 FROM public.clan_seasons);

-- --------------------------------------------------------------------- cosmetics ----
CREATE TABLE IF NOT EXISTS public.clan_cosmetics (
  id             TEXT PRIMARY KEY,
  kind           TEXT NOT NULL CHECK (kind IN ('badge', 'banner', 'logo')),
  name           TEXT NOT NULL,
  description    TEXT NOT NULL DEFAULT '',
  asset_url      TEXT NOT NULL DEFAULT '',
  unlock_type    TEXT NOT NULL CHECK (unlock_type IN ('level', 'season', 'wallet')),
  required_level INTEGER NOT NULL DEFAULT 1 CHECK (required_level >= 1),
  price_kyrstal  BIGINT NOT NULL DEFAULT 0 CHECK (price_kyrstal >= 0),
  is_active      BOOLEAN NOT NULL DEFAULT true,
  created_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.clan_owned_cosmetics (
  clan_id      UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  cosmetic_id  TEXT NOT NULL REFERENCES public.clan_cosmetics(id) ON DELETE CASCADE,
  acquired_via TEXT NOT NULL CHECK (acquired_via IN ('wallet', 'level', 'season')),
  acquired_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (clan_id, cosmetic_id)
);

CREATE TABLE IF NOT EXISTS public.clan_equipped_cosmetics (
  clan_id     UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  kind        TEXT NOT NULL CHECK (kind IN ('badge', 'banner', 'logo')),
  cosmetic_id TEXT NOT NULL REFERENCES public.clan_cosmetics(id) ON DELETE CASCADE,
  equipped_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (clan_id, kind)
);

-- Seed katalog kosmetik bawaan Kyora
INSERT INTO public.clan_cosmetics (id, kind, name, description, asset_url, unlock_type, required_level, price_kyrstal) VALUES
  ('badge_aurora_spark',   'badge',  'Aurora Spark',   'Lencana kristal fajar untuk clan aktif.', '', 'wallet', 1, 100),
  ('badge_midnight_crest', 'badge',  'Midnight Crest', 'Lencana malam ungu bagi clan Level 3.',  '', 'level',  3, 0),
  ('badge_season_victor',  'badge',  'Season Victor',  'Lencana eksklusif juara Season.',        '', 'season', 1, 0),
  ('banner_cosmic_nebula', 'banner', 'Cosmic Nebula',  'Banner aurora kosmik untuk profil clan.', 'https://cdn.kyora.local/clan/banner-nebula.webp', 'wallet', 1, 250),
  ('banner_eclipse_violet','banner', 'Eclipse Violet', 'Banner gerhana ungu eksklusif Level 5.',  'https://cdn.kyora.local/clan/banner-eclipse.webp', 'level', 5, 0),
  ('logo_crystal_sigil',   'logo',   'Crystal Sigil',  'Logo segi-enam kristal khas Kyora.',     'https://cdn.kyora.local/clan/logo-sigil.webp',   'wallet', 1, 150)
ON CONFLICT (id) DO NOTHING;

-- ------------------------------------------------------- indeks bantu leaderboard ----
CREATE INDEX IF NOT EXISTS clan_progression_xp_idx ON public.clan_progression (xp DESC, level DESC, clan_id);
CREATE INDEX IF NOT EXISTS clan_progression_lvl_idx ON public.clan_progression (level DESC, xp DESC, clan_id);

-- ---------------------------------------------------------------- leaderboard RPC ----
-- Akun staf (developer/pemilik/admin/moderator) & clan buatannya tidak ikut papan peringkat.
CREATE OR REPLACE FUNCTION public.kyora_akun_staf(p_user_id TEXT)
RETURNS BOOLEAN LANGUAGE sql STABLE AS $$
  SELECT coalesce((
    SELECT u.is_developer IS TRUE
        OR lower(coalesce(u.role, '')) = 'admin'
        OR lower(btrim(coalesce(u.tag, ''))) IN ('developer', 'moderator', 'admin', 'owner', 'staff', 'staf')
    FROM public.users u WHERE u.id = p_user_id
  ), false);
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_staf(p_clan_id UUID)
RETURNS BOOLEAN LANGUAGE sql STABLE AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.clans c WHERE c.id = p_clan_id AND public.kyora_akun_staf(c.created_by)
  ) OR EXISTS (
    SELECT 1 FROM public.clan_members m
    WHERE m.clan_id = p_clan_id AND m.role = 'leader' AND public.kyora_akun_staf(m.user_id)
  );
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_leaderboard(
  p_metric TEXT DEFAULT 'xp',
  p_period TEXT DEFAULT 'all',
  p_limit INTEGER DEFAULT 20,
  p_offset INTEGER DEFAULT 0
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_metric TEXT := CASE WHEN p_metric IN ('xp', 'level', 'activity') THEN p_metric ELSE 'xp' END;
  v_period TEXT := CASE WHEN p_period IN ('weekly', 'monthly', 'all') THEN p_period ELSE 'all' END;
  v_limit INTEGER := least(greatest(coalesce(p_limit, 20), 1), 50);
  v_offset INTEGER := greatest(coalesce(p_offset, 0), 0);
  v_since TIMESTAMPTZ := CASE
    WHEN v_period = 'weekly'  THEN now() - interval '7 days'
    WHEN v_period = 'monthly' THEN now() - interval '30 days'
    ELSE '-infinity'::timestamptz
  END;
  v_items JSONB;
  v_total INTEGER;
BEGIN
  SELECT count(*) INTO v_total FROM public.clans WHERE status = 'active' AND NOT public.kyora_clan_staf(id);

  WITH skor AS (
    SELECT
      c.id AS clan_id,
      c.name,
      c.tag,
      c.logo_url,
      c.membership_type,
      coalesce(p.level, 1) AS level,
      coalesce(p.xp, 0) AS total_xp,
      (SELECT count(*) FROM public.clan_members m WHERE m.clan_id = c.id)::INTEGER AS member_count,
      CASE
        WHEN v_period = 'all' AND v_metric = 'xp' THEN coalesce(p.xp, 0)
        WHEN v_period = 'all' AND v_metric = 'level' THEN coalesce(p.level, 1)
        WHEN v_period = 'all' AND v_metric = 'activity' THEN
          coalesce((SELECT sum(mc.total_xp) FROM public.clan_member_contributions mc WHERE mc.clan_id = c.id), 0)
        WHEN v_metric = 'activity' THEN
          coalesce((SELECT count(*) FROM public.clan_wallet_ledger l WHERE l.clan_id = c.id AND l.created_at >= v_since), 0)
        ELSE
          coalesce((SELECT sum(l.amount * 10) FROM public.clan_wallet_ledger l WHERE l.clan_id = c.id AND l.tx_type = 'donation' AND l.created_at >= v_since), 0)
      END AS score
    FROM public.clans c
    LEFT JOIN public.clan_progression p ON p.clan_id = c.id
    WHERE c.status = 'active' AND NOT public.kyora_clan_staf(c.id)
  ),
  ranked AS (
    SELECT
      row_number() OVER (ORDER BY score DESC, level DESC, total_xp DESC, clan_id ASC)::INTEGER AS rank,
      *
    FROM skor
  )
  SELECT coalesce(jsonb_agg(row_to_json(r)), '[]'::jsonb) INTO v_items
  FROM (
    SELECT * FROM ranked ORDER BY rank ASC LIMIT v_limit OFFSET v_offset
  ) r;

  RETURN jsonb_build_object(
    'ok', true,
    'metric', v_metric,
    'period', v_period,
    'total', v_total,
    'limit', v_limit,
    'offset', v_offset,
    'items', v_items
  );
END;
$$;

-- ---------------------------------------------------------- tutup season & reward ----
CREATE OR REPLACE FUNCTION public.kyora_clan_close_season(
  p_season_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_season public.clan_seasons%ROWTYPE;
  v_rec RECORD;
  v_rank INTEGER := 0;
  v_reward BIGINT;
  v_wallet public.clan_wallets%ROWTYPE;
  v_distributed INTEGER := 0;
BEGIN
  SELECT * INTO v_season FROM public.clan_seasons WHERE id = p_season_id FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Season tidak ditemukan.');
  END IF;

  IF v_season.rewards_distributed_at IS NOT NULL THEN
    RETURN jsonb_build_object('ok', true, 'already_distributed', true, 'season_id', p_season_id);
  END IF;

  FOR v_rec IN (
    SELECT
      c.id AS clan_id,
      coalesce(p.xp, 0) AS xp,
      coalesce((SELECT count(*) FROM public.clan_wallet_ledger l WHERE l.clan_id = c.id AND l.created_at >= v_season.starts_at AND l.created_at <= v_season.ends_at), 0) AS activity_score
    FROM public.clans c
    LEFT JOIN public.clan_progression p ON p.clan_id = c.id
    WHERE c.status = 'active'
    ORDER BY coalesce(p.xp, 0) DESC, activity_score DESC, c.id ASC
  ) LOOP
    v_rank := v_rank + 1;
    v_reward := CASE
      WHEN v_rank = 1 THEN 500
      WHEN v_rank = 2 THEN 300
      WHEN v_rank = 3 THEN 200
      WHEN v_rank <= 10 THEN 50
      ELSE 0
    END;

    INSERT INTO public.clan_season_standings (
      season_id, clan_id, xp, activity_score, rank, reward_kyrstal, rewarded_at
    ) VALUES (
      p_season_id, v_rec.clan_id, v_rec.xp, v_rec.activity_score, v_rank, v_reward,
      CASE WHEN v_reward > 0 THEN now() ELSE NULL END
    )
    ON CONFLICT (season_id, clan_id) DO NOTHING;

    IF v_reward > 0 THEN
      SELECT * INTO v_wallet FROM public.clan_wallets WHERE clan_id = v_rec.clan_id FOR UPDATE;
      UPDATE public.clan_wallets
      SET balance = v_wallet.balance + v_reward,
          total_in = v_wallet.total_in + v_reward,
          updated_at = now()
      WHERE clan_id = v_rec.clan_id;

      INSERT INTO public.clan_wallet_ledger (
        clan_id, tx_type, amount, actor_id, balance_before, balance_after, note
      ) VALUES (
        v_rec.clan_id, 'season_reward', v_reward, NULL,
        v_wallet.balance, v_wallet.balance + v_reward,
        format('Hadiah %s peringkat #%s', v_season.name, v_rank)
      );

      IF v_rank <= 3 THEN
        INSERT INTO public.clan_owned_cosmetics (clan_id, cosmetic_id, acquired_via)
        VALUES (v_rec.clan_id, 'badge_season_victor', 'season')
        ON CONFLICT DO NOTHING;
      END IF;

      v_distributed := v_distributed + 1;
    END IF;
  END LOOP;

  UPDATE public.clan_seasons
  SET status = 'closed', rewards_distributed_at = now()
  WHERE id = p_season_id;

  RETURN jsonb_build_object(
    'ok', true,
    'season_id', p_season_id,
    'ranked_clans', v_rank,
    'rewarded_clans', v_distributed
  );
END;
$$;

-- ---------------------------------------------------------- beli & pakai kosmetik ----
CREATE OR REPLACE FUNCTION public.kyora_clan_buy_cosmetic(
  p_actor TEXT,
  p_clan_id UUID,
  p_cosmetic_id TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_role TEXT;
  v_cos public.clan_cosmetics%ROWTYPE;
  v_prog public.clan_progression%ROWTYPE;
  v_wallet public.clan_wallets%ROWTYPE;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.clans WHERE id = p_clan_id AND status = 'active') THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL OR NOT public.kyora_clan_has_perm(v_role, 'buy_cosmetic') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin membeli kosmetik clan.');
  END IF;

  SELECT * INTO v_cos FROM public.clan_cosmetics WHERE id = p_cosmetic_id AND is_active = true;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Kosmetik tidak ditemukan.');
  END IF;

  IF EXISTS (SELECT 1 FROM public.clan_owned_cosmetics WHERE clan_id = p_clan_id AND cosmetic_id = p_cosmetic_id) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Kosmetik ini sudah dimiliki clan.');
  END IF;

  IF v_cos.unlock_type = 'season' THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kosmetik ini hanya diperoleh dari hadiah Season.');
  END IF;

  SELECT * INTO v_prog FROM public.clan_progression WHERE clan_id = p_clan_id;
  IF coalesce(v_prog.level, 1) < v_cos.required_level THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', format('Membutuhkan Clan Level %s.', v_cos.required_level));
  END IF;

  IF v_cos.unlock_type = 'wallet' AND v_cos.price_kyrstal > 0 THEN
    SELECT * INTO v_wallet FROM public.clan_wallets WHERE clan_id = p_clan_id FOR UPDATE;
    IF NOT FOUND OR v_wallet.balance < v_cos.price_kyrstal THEN
      RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Saldo wallet clan tidak mencukupi.');
    END IF;

    UPDATE public.clan_wallets
    SET balance = v_wallet.balance - v_cos.price_kyrstal,
        total_out = v_wallet.total_out + v_cos.price_kyrstal,
        updated_at = now()
    WHERE clan_id = p_clan_id;

    INSERT INTO public.clan_wallet_ledger (
      clan_id, tx_type, amount, actor_id, balance_before, balance_after, note
    ) VALUES (
      p_clan_id, 'cosmetic_purchase', v_cos.price_kyrstal, p_actor,
      v_wallet.balance, v_wallet.balance - v_cos.price_kyrstal,
      format('Beli kosmetik: %s', v_cos.name)
    );
  END IF;

  INSERT INTO public.clan_owned_cosmetics (clan_id, cosmetic_id, acquired_via)
  VALUES (p_clan_id, p_cosmetic_id, v_cos.unlock_type);

  RETURN jsonb_build_object('ok', true, 'cosmetic_id', p_cosmetic_id, 'acquired_via', v_cos.unlock_type);
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_equip_cosmetic(
  p_actor TEXT,
  p_clan_id UUID,
  p_cosmetic_id TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_role TEXT;
  v_cos public.clan_cosmetics%ROWTYPE;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.clans WHERE id = p_clan_id AND status = 'active') THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL OR NOT public.kyora_clan_has_perm(v_role, 'edit_clan') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin memasang kosmetik clan.');
  END IF;

  SELECT * INTO v_cos FROM public.clan_cosmetics WHERE id = p_cosmetic_id;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Kosmetik tidak ditemukan.');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.clan_owned_cosmetics WHERE clan_id = p_clan_id AND cosmetic_id = p_cosmetic_id) THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Clan belum memiliki kosmetik ini.');
  END IF;

  INSERT INTO public.clan_equipped_cosmetics (clan_id, kind, cosmetic_id, equipped_at)
  VALUES (p_clan_id, v_cos.kind, p_cosmetic_id, now())
  ON CONFLICT (clan_id, kind) DO UPDATE SET
    cosmetic_id = EXCLUDED.cosmetic_id,
    equipped_at = now();

  IF v_cos.kind = 'banner' AND v_cos.asset_url <> '' THEN
    UPDATE public.clans SET banner_url = v_cos.asset_url, updated_at = now() WHERE id = p_clan_id;
  ELSIF v_cos.kind = 'logo' AND v_cos.asset_url <> '' THEN
    UPDATE public.clans SET logo_url = v_cos.asset_url, updated_at = now() WHERE id = p_clan_id;
  END IF;

  RETURN jsonb_build_object('ok', true, 'kind', v_cos.kind, 'cosmetic_id', p_cosmetic_id);
END;
$$;

-- ------------------------------------------------------------------- RLS & grant ----
ALTER TABLE public.clan_seasons            ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_season_standings   ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_cosmetics          ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_owned_cosmetics    ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_equipped_cosmetics ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.clan_seasons            FROM anon, authenticated;
REVOKE ALL ON public.clan_season_standings   FROM anon, authenticated;
REVOKE ALL ON public.clan_cosmetics          FROM anon, authenticated;
REVOKE ALL ON public.clan_owned_cosmetics    FROM anon, authenticated;
REVOKE ALL ON public.clan_equipped_cosmetics FROM anon, authenticated;

GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_seasons            TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_season_standings   TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_cosmetics          TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_owned_cosmetics    TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_equipped_cosmetics TO service_role;

REVOKE ALL ON FUNCTION public.kyora_clan_leaderboard(TEXT, TEXT, INTEGER, INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_close_season(UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_buy_cosmetic(TEXT, UUID, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_equip_cosmetic(TEXT, UUID, TEXT) FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.kyora_clan_leaderboard(TEXT, TEXT, INTEGER, INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_close_season(UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_buy_cosmetic(TEXT, UUID, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_equip_cosmetic(TEXT, UUID, TEXT) TO service_role;

NOTIFY pgrst, 'reload schema';

-- === 20261226_kyora_clan_tahap5.sql ===
-- Kyora: Clan tahap 5 — chat, mute moderasi, announcement, dan activity log otomatis.
-- Aman dijalankan berulang (idempoten). Tidak ada DROP/TRUNCATE/DELETE data pengguna.
SELECT pg_advisory_xact_lock(20261226);

-- ---------------------------------------------------------- chat & moderasi ----
CREATE TABLE IF NOT EXISTS public.clan_chat_messages (
  id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  clan_id    UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  user_id    TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  body       TEXT NOT NULL CHECK (char_length(btrim(body)) BETWEEN 1 AND 1000),
  reply_id   UUID,
  deleted_by TEXT REFERENCES public.users(id) ON DELETE SET NULL ON UPDATE CASCADE,
  deleted_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS clan_chat_messages_clan_idx
  ON public.clan_chat_messages (clan_id, created_at DESC, id DESC);
CREATE INDEX IF NOT EXISTS clan_chat_messages_user_idx
  ON public.clan_chat_messages (user_id, created_at DESC);

CREATE TABLE IF NOT EXISTS public.clan_chat_mutes (
  clan_id    UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  user_id    TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  muted_by   TEXT REFERENCES public.users(id) ON DELETE SET NULL ON UPDATE CASCADE,
  reason     TEXT NOT NULL DEFAULT '' CHECK (char_length(reason) <= 200),
  muted_until TIMESTAMPTZ NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (clan_id, user_id)
);

-- --------------------------------------------------------------- announcements ----
CREATE TABLE IF NOT EXISTS public.clan_announcements (
  id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  clan_id    UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  author_id  TEXT REFERENCES public.users(id) ON DELETE SET NULL ON UPDATE CASCADE,
  title      TEXT NOT NULL CHECK (char_length(btrim(title)) BETWEEN 2 AND 100),
  body       TEXT NOT NULL CHECK (char_length(btrim(body)) BETWEEN 1 AND 2000),
  pinned     BOOLEAN NOT NULL DEFAULT false,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS clan_announcements_clan_idx
  ON public.clan_announcements (clan_id, pinned DESC, created_at DESC, id DESC);

-- ------------------------------------------------------------------ activity log ----
CREATE TABLE IF NOT EXISTS public.clan_activity (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  clan_id     UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  actor_id    TEXT REFERENCES public.users(id) ON DELETE SET NULL ON UPDATE CASCADE,
  action_type TEXT NOT NULL CHECK (action_type ~ '^[a-z_]{3,40}$'),
  target_id   TEXT,
  summary     TEXT NOT NULL CHECK (char_length(summary) <= 300),
  metadata    JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS clan_activity_clan_idx
  ON public.clan_activity (clan_id, created_at DESC, id DESC);
CREATE INDEX IF NOT EXISTS clan_activity_type_idx
  ON public.clan_activity (clan_id, action_type, created_at DESC, id DESC);

-- ------------------------------------------ trigger pencatatan activity otomatis ----
CREATE OR REPLACE FUNCTION public.kyora_clan_trg_activity_member()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata)
    VALUES (
      NEW.clan_id,
      NEW.user_id,
      CASE WHEN NEW.role = 'leader' THEN 'clan_created' ELSE 'member_joined' END,
      NEW.user_id,
      CASE WHEN NEW.role = 'leader' THEN 'Membuat clan baru.' ELSE 'Bergabung ke clan.' END,
      jsonb_build_object('role', NEW.role)
    );
    RETURN NEW;
  ELSIF TG_OP = 'UPDATE' AND NEW.role IS DISTINCT FROM OLD.role THEN
    INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata)
    VALUES (
      NEW.clan_id,
      NEW.user_id,
      'role_changed',
      NEW.user_id,
      format('Peran berubah dari %s menjadi %s.', OLD.role, NEW.role),
      jsonb_build_object('old_role', OLD.role, 'new_role', NEW.role)
    );
    RETURN NEW;
  ELSIF TG_OP = 'DELETE' THEN
    IF EXISTS (SELECT 1 FROM public.clans WHERE id = OLD.clan_id AND status = 'active') AND EXISTS (SELECT 1 FROM public.users WHERE id = OLD.user_id) THEN
      INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata)
      VALUES (
        OLD.clan_id,
        OLD.user_id,
        'member_left',
        OLD.user_id,
        'Keluar atau dikeluarkan dari clan.',
        jsonb_build_object('role', OLD.role)
      );
    END IF;
    RETURN OLD;
  END IF;
  RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_clan_activity_member ON public.clan_members;
CREATE TRIGGER trg_clan_activity_member
AFTER INSERT OR UPDATE OR DELETE ON public.clan_members
FOR EACH ROW EXECUTE FUNCTION public.kyora_clan_trg_activity_member();

CREATE OR REPLACE FUNCTION public.kyora_clan_trg_activity_ledger()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata)
  VALUES (
    NEW.clan_id,
    NEW.actor_id,
    CASE
      WHEN NEW.tx_type = 'donation' THEN 'wallet_donation'
      WHEN NEW.tx_type = 'level_up_reward' THEN 'level_up'
      WHEN NEW.tx_type = 'cosmetic_purchase' THEN 'cosmetic_bought'
      WHEN NEW.tx_type = 'season_reward' THEN 'season_reward'
      ELSE 'wallet_spend'
    END,
    NEW.id::text,
    CASE
      WHEN NEW.tx_type = 'donation' THEN format('Berdonasi %s Kyrstal ke clan.', NEW.amount)
      WHEN NEW.tx_type = 'level_up_reward' THEN format('%s (+%s Kyrstal).', NEW.note, NEW.amount)
      ELSE coalesce(nullif(NEW.note, ''), format('Transaksi wallet %s (%s Kyrstal).', NEW.tx_type, NEW.amount))
    END,
    jsonb_build_object('tx_type', NEW.tx_type, 'amount', NEW.amount)
  );
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_clan_activity_ledger ON public.clan_wallet_ledger;
CREATE TRIGGER trg_clan_activity_ledger
AFTER INSERT ON public.clan_wallet_ledger
FOR EACH ROW EXECUTE FUNCTION public.kyora_clan_trg_activity_ledger();

CREATE OR REPLACE FUNCTION public.kyora_clan_trg_activity_announcement()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata)
    VALUES (
      NEW.clan_id, NEW.author_id, 'announcement_posted', NEW.id::text,
      format('Membuat pengumuman: %s', NEW.title),
      jsonb_build_object('title', NEW.title)
    );
  ELSIF TG_OP = 'UPDATE' AND NEW.pinned IS DISTINCT FROM OLD.pinned THEN
    INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata)
    VALUES (
      NEW.clan_id, NEW.author_id,
      CASE WHEN NEW.pinned THEN 'announcement_pinned' ELSE 'announcement_unpinned' END,
      NEW.id::text,
      CASE WHEN NEW.pinned THEN format('Menyematkan pengumuman: %s', NEW.title)
           ELSE format('Melepas sematan pengumuman: %s', NEW.title) END,
      jsonb_build_object('title', NEW.title)
    );
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_clan_activity_announcement ON public.clan_announcements;
CREATE TRIGGER trg_clan_activity_announcement
AFTER INSERT OR UPDATE ON public.clan_announcements
FOR EACH ROW EXECUTE FUNCTION public.kyora_clan_trg_activity_announcement();

-- ------------------------------------------------------- RPC moderasi & pengumuman ----
CREATE OR REPLACE FUNCTION public.kyora_clan_mute_member(
  p_actor TEXT,
  p_clan_id UUID,
  p_target_id TEXT,
  p_minutes INTEGER DEFAULT 30,
  p_reason TEXT DEFAULT ''
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_actor_rank INTEGER;
  v_actor_role TEXT;
  v_target_rank INTEGER;
  v_until TIMESTAMPTZ;
BEGIN
  IF p_actor = p_target_id THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Tidak bisa membisukan diri sendiri.');
  END IF;

  IF p_minutes IS NULL OR p_minutes < 1 OR p_minutes > 43200 THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Durasi mute harus 1 menit hingga 30 hari.');
  END IF;

  SELECT m.role, r.rank INTO v_actor_role, v_actor_rank
  FROM public.clan_members m JOIN public.clan_roles r ON r.role = m.role
  WHERE m.clan_id = p_clan_id AND m.user_id = p_actor;

  IF v_actor_role IS NULL OR NOT public.kyora_clan_has_perm(v_actor_role, 'moderate_chat') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin memoderasi chat clan.');
  END IF;

  SELECT r.rank INTO v_target_rank
  FROM public.clan_members m JOIN public.clan_roles r ON r.role = m.role
  WHERE m.clan_id = p_clan_id AND m.user_id = p_target_id;

  IF v_target_rank IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Anggota tidak ditemukan.');
  END IF;

  IF v_actor_rank <= v_target_rank THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Tidak bisa membisukan anggota dengan role setara atau lebih tinggi.');
  END IF;

  v_until := now() + make_interval(mins => p_minutes);
  INSERT INTO public.clan_chat_mutes (clan_id, user_id, muted_by, reason, muted_until)
  VALUES (p_clan_id, p_target_id, p_actor, left(btrim(coalesce(p_reason, '')), 200), v_until)
  ON CONFLICT (clan_id, user_id) DO UPDATE SET
    muted_by = EXCLUDED.muted_by,
    reason = EXCLUDED.reason,
    muted_until = EXCLUDED.muted_until,
    created_at = now();

  INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata)
  VALUES (p_clan_id, p_actor, 'chat_muted', p_target_id, format('Membisukan anggota selama %s menit.', p_minutes), jsonb_build_object('minutes', p_minutes));

  RETURN jsonb_build_object('ok', true, 'user_id', p_target_id, 'muted_until', v_until);
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_unmute_member(
  p_actor TEXT,
  p_clan_id UUID,
  p_target_id TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_actor_role TEXT;
BEGIN
  SELECT role INTO v_actor_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_actor_role IS NULL OR NOT public.kyora_clan_has_perm(v_actor_role, 'moderate_chat') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin membuka mute anggota.');
  END IF;

  DELETE FROM public.clan_chat_mutes WHERE clan_id = p_clan_id AND user_id = p_target_id;
  RETURN jsonb_build_object('ok', true, 'user_id', p_target_id);
END;
$$;

-- ------------------------------------------------------------------- RLS & grant ----
ALTER TABLE public.clan_chat_messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_chat_mutes    ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_announcements ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_activity      ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.clan_chat_messages FROM anon, authenticated;
REVOKE ALL ON public.clan_chat_mutes    FROM anon, authenticated;
REVOKE ALL ON public.clan_announcements FROM anon, authenticated;
REVOKE ALL ON public.clan_activity      FROM anon, authenticated;

GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_chat_messages TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_chat_mutes    TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_announcements TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_activity      TO service_role;

REVOKE ALL ON FUNCTION public.kyora_clan_mute_member(TEXT, UUID, TEXT, INTEGER, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_unmute_member(TEXT, UUID, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_mute_member(TEXT, UUID, TEXT, INTEGER, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_unmute_member(TEXT, UUID, TEXT) TO service_role;

NOTIFY pgrst, 'reload schema';


-- === 20261227_kyora_clan_peringkat.sql ===
-- Kyora · Clan · perbaikan rumus peringkat (XP periode + aktivitas)
CREATE OR REPLACE FUNCTION public.kyora_clan_leaderboard(
  p_metric TEXT DEFAULT 'xp',
  p_period TEXT DEFAULT 'all',
  p_limit INTEGER DEFAULT 20,
  p_offset INTEGER DEFAULT 0
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_metric TEXT := CASE WHEN p_metric IN ('xp', 'level', 'activity') THEN p_metric ELSE 'xp' END;
  v_period TEXT := CASE WHEN p_period IN ('weekly', 'monthly', 'all') THEN p_period ELSE 'all' END;
  v_limit INTEGER := least(greatest(coalesce(p_limit, 20), 1), 50);
  v_offset INTEGER := greatest(coalesce(p_offset, 0), 0);
  v_since TIMESTAMPTZ := CASE
    WHEN v_period = 'weekly'  THEN now() - interval '7 days'
    WHEN v_period = 'monthly' THEN now() - interval '30 days'
    ELSE '-infinity'::timestamptz
  END;
  v_items JSONB;
  v_total INTEGER;
BEGIN
  SELECT count(*) INTO v_total FROM public.clans WHERE status = 'active';

  WITH skor AS (
    SELECT
      c.id AS clan_id,
      c.name,
      c.tag,
      c.logo_url,
      c.membership_type,
      coalesce(p.level, 1) AS level,
      coalesce(p.xp, 0) AS total_xp,
      (SELECT count(*) FROM public.clan_members m WHERE m.clan_id = c.id)::INTEGER AS member_count,
      CASE
        WHEN v_metric = 'level' THEN coalesce(p.level, 1)
        WHEN v_metric = 'xp' AND v_period = 'all' THEN coalesce(p.xp, 0)
        -- XP per periode = donasi (1 Kyrstal = 10 XP) + klaim harian.
        WHEN v_metric = 'xp' THEN
          coalesce((SELECT sum(l.amount * 10) FROM public.clan_wallet_ledger l
                    WHERE l.clan_id = c.id AND l.tx_type = 'donation' AND l.created_at >= v_since), 0)
          + coalesce((SELECT sum(d.reward_xp) FROM public.clan_daily_claims d
                    WHERE d.clan_id = c.id AND d.created_at >= v_since), 0)
        -- Aktivitas = jumlah donasi + jumlah klaim harian, sama artinya di semua periode.
        ELSE
          (SELECT count(*) FROM public.clan_wallet_ledger l
             WHERE l.clan_id = c.id AND l.tx_type = 'donation' AND l.created_at >= v_since)
          + (SELECT count(*) FROM public.clan_daily_claims d
             WHERE d.clan_id = c.id AND d.created_at >= v_since)
      END AS score
    FROM public.clans c
    LEFT JOIN public.clan_progression p ON p.clan_id = c.id
    WHERE c.status = 'active'
  ),
  ranked AS (
    SELECT
      row_number() OVER (ORDER BY score DESC, level DESC, total_xp DESC, clan_id ASC)::INTEGER AS rank,
      *
    FROM skor
  )
  SELECT coalesce(jsonb_agg(row_to_json(r)), '[]'::jsonb) INTO v_items
  FROM (
    SELECT * FROM ranked ORDER BY rank ASC LIMIT v_limit OFFSET v_offset
  ) r;

  RETURN jsonb_build_object(
    'ok', true,
    'metric', v_metric,
    'period', v_period,
    'total', v_total,
    'limit', v_limit,
    'offset', v_offset,
    'items', v_items
  );
END;
$$;


-- === 20261228_kyora_clan_min_level.sql ===
-- Kyora · Clan · syarat masuk wajib: level minimal.
-- Dicek di server pada join langsung DAN permintaan bergabung, jadi tidak bisa dilewati lewat klien.
-- Level pengguna = 1 + XP / 1000 (sama dengan aplikasi). Aman dijalankan berulang.

ALTER TABLE public.clans ADD COLUMN IF NOT EXISTS min_level INTEGER NOT NULL DEFAULT 1;
DO $$ BEGIN
  ALTER TABLE public.clans ADD CONSTRAINT clans_min_level_check CHECK (min_level BETWEEN 1 AND 99999);
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

CREATE OR REPLACE FUNCTION public.kyora_user_level(p_user TEXT)
RETURNS INTEGER
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT (1 + coalesce((SELECT xp FROM public.user_xp WHERE user_id = p_user), 0) / 1000)::INTEGER;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_set_min_level(
  p_actor TEXT,
  p_clan_id UUID,
  p_min_level INTEGER
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_role TEXT;
BEGIN
  IF p_min_level IS NULL OR p_min_level < 1 OR p_min_level > 99999 THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Level minimal harus 1–99999.');
  END IF;
  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL OR NOT public.kyora_clan_has_perm(v_role, 'edit_clan') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin mengubah syarat masuk clan.');
  END IF;
  UPDATE public.clans SET min_level = p_min_level, updated_at = now() WHERE id = p_clan_id AND status = 'active';
  RETURN jsonb_build_object('ok', true, 'clan_id', p_clan_id, 'min_level', p_min_level);
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_join(
  p_actor TEXT,
  p_clan_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_clan public.clans%ROWTYPE;
  v_count INTEGER;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.users WHERE id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Akun pengguna tidak ditemukan.');
  END IF;

  SELECT * INTO v_clan FROM public.clans WHERE id = p_clan_id FOR UPDATE;
  IF NOT FOUND OR v_clan.status <> 'active' THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  IF v_clan.membership_type <> 'public' THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Clan ini tidak terbuka untuk gabung langsung.');
  END IF;

  IF coalesce(v_clan.min_level, 1) > public.kyora_user_level(p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 403,
      'error', 'Syarat masuk: minimal Level ' || v_clan.min_level || '. Levelmu saat ini ' || public.kyora_user_level(p_actor) || '.');
  END IF;

  IF EXISTS (SELECT 1 FROM public.clan_members WHERE user_id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Kamu sudah tergabung di sebuah clan.');
  END IF;

  SELECT count(*) INTO v_count FROM public.clan_members WHERE clan_id = p_clan_id;
  IF v_count >= v_clan.max_members THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Clan sudah penuh.');
  END IF;

  INSERT INTO public.clan_members (clan_id, user_id, role) VALUES (p_clan_id, p_actor, 'member');

  UPDATE public.clan_join_requests
  SET status = 'cancelled', decided_at = now()
  WHERE user_id = p_actor AND status = 'pending';

  UPDATE public.clan_invites
  SET status = 'cancelled', responded_at = now()
  WHERE invitee_id = p_actor AND status = 'pending';

  RETURN jsonb_build_object('ok', true, 'clan_id', p_clan_id, 'role', 'member');
EXCEPTION
  WHEN unique_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Kamu sudah tergabung di sebuah clan.');
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_request(
  p_actor TEXT,
  p_clan_id UUID,
  p_message TEXT DEFAULT ''
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_clan public.clans%ROWTYPE;
  v_count INTEGER;
  v_req_id UUID;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.users WHERE id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Akun pengguna tidak ditemukan.');
  END IF;

  SELECT * INTO v_clan FROM public.clans WHERE id = p_clan_id FOR UPDATE;
  IF NOT FOUND OR v_clan.status <> 'active' THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  IF v_clan.membership_type <> 'approval' THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Clan ini tidak menerima permintaan bergabung.');
  END IF;

  IF coalesce(v_clan.min_level, 1) > public.kyora_user_level(p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 403,
      'error', 'Syarat masuk: minimal Level ' || v_clan.min_level || '. Levelmu saat ini ' || public.kyora_user_level(p_actor) || '.');
  END IF;

  IF EXISTS (SELECT 1 FROM public.clan_members WHERE user_id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Kamu sudah tergabung di sebuah clan.');
  END IF;

  SELECT count(*) INTO v_count FROM public.clan_members WHERE clan_id = p_clan_id;
  IF v_count >= v_clan.max_members THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Clan sudah penuh.');
  END IF;

  INSERT INTO public.clan_join_requests (clan_id, user_id, message)
  VALUES (p_clan_id, p_actor, coalesce(p_message, ''))
  RETURNING id INTO v_req_id;

  RETURN jsonb_build_object('ok', true, 'request_id', v_req_id, 'status', 'pending');
EXCEPTION
  WHEN unique_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Permintaan bergabung ke clan ini masih menunggu persetujuan.');
  WHEN check_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Pesan permintaan maksimal 200 karakter.');
END;
$$;


-- === 20261229_kyora_clan_syarat_buat_cooldown.sql ===
-- Kyora · Clan · syarat buat clan (Lv.20 + 1000 Kyrstal) dan cooldown 24 jam setelah keluar/di-kick.
-- Semua dicek dan dipotong di server dalam satu transaksi. Aman dijalankan berulang.
-- Jalankan SETELAH 20261228_kyora_clan_min_level.sql.

CREATE TABLE IF NOT EXISTS public.clan_leave_log (
  user_id text PRIMARY KEY REFERENCES public.users(id) ON DELETE CASCADE,
  left_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.clan_leave_log ENABLE ROW LEVEL SECURITY;

CREATE OR REPLACE FUNCTION public.kyora_clan_cooldown_sisa(p_user TEXT)
RETURNS INTEGER
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT coalesce(greatest(ceil(extract(epoch FROM (l.left_at + interval '24 hours' - now())))::INTEGER, 0), 0)
  FROM (SELECT 1) x LEFT JOIN public.clan_leave_log l ON l.user_id = p_user;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_cooldown_teks(p_user TEXT)
RETURNS TEXT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT (s / 3600) || ' jam ' || ((s % 3600) / 60) || ' menit'
  FROM (SELECT public.kyora_clan_cooldown_sisa(p_user) AS s) q;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_leave(
  p_actor TEXT,
  p_clan_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_role TEXT;
BEGIN
  PERFORM 1 FROM public.clans WHERE id = p_clan_id AND status = 'active' FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor FOR UPDATE;
  IF v_role IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Kamu bukan anggota clan ini.');
  END IF;

  IF v_role = 'leader' THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Leader tidak bisa keluar tanpa transfer kepemimpinan atau membubarkan clan.');
  END IF;

  INSERT INTO public.clan_leave_log (user_id, left_at) VALUES (p_actor, now())
    ON CONFLICT (user_id) DO UPDATE SET left_at = now();
  DELETE FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  RETURN jsonb_build_object('ok', true, 'clan_id', p_clan_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_kick(
  p_actor TEXT,
  p_clan_id UUID,
  p_target_id TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_actor_role TEXT;
  v_target_role TEXT;
  v_actor_rank INTEGER;
  v_target_rank INTEGER;
BEGIN
  IF p_actor = p_target_id THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Tidak bisa mengeluarkan diri sendiri.');
  END IF;

  PERFORM 1 FROM public.clans WHERE id = p_clan_id AND status = 'active' FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  SELECT m.role, r.rank INTO v_actor_role, v_actor_rank
  FROM public.clan_members m
  JOIN public.clan_roles r ON r.role = m.role
  WHERE m.clan_id = p_clan_id AND m.user_id = p_actor;

  IF v_actor_role IS NULL OR NOT public.kyora_clan_has_perm(v_actor_role, 'kick_member') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin mengeluarkan anggota.');
  END IF;

  SELECT m.role, r.rank INTO v_target_role, v_target_rank
  FROM public.clan_members m
  JOIN public.clan_roles r ON r.role = m.role
  WHERE m.clan_id = p_clan_id AND m.user_id = p_target_id FOR UPDATE;

  IF v_target_role IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Anggota tidak ditemukan di clan ini.');
  END IF;

  IF v_actor_rank <= v_target_rank THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Tidak bisa mengeluarkan anggota dengan role setara atau lebih tinggi.');
  END IF;

  INSERT INTO public.clan_leave_log (user_id, left_at) VALUES (p_target_id, now())
    ON CONFLICT (user_id) DO UPDATE SET left_at = now();
  DELETE FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_target_id;
  RETURN jsonb_build_object('ok', true, 'kicked_user_id', p_target_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_join(
  p_actor TEXT,
  p_clan_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_clan public.clans%ROWTYPE;
  v_count INTEGER;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.users WHERE id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Akun pengguna tidak ditemukan.');
  END IF;

  SELECT * INTO v_clan FROM public.clans WHERE id = p_clan_id FOR UPDATE;
  IF NOT FOUND OR v_clan.status <> 'active' THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  IF v_clan.membership_type <> 'public' THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Clan ini tidak terbuka untuk gabung langsung.');
  END IF;

  IF coalesce(v_clan.min_level, 1) > public.kyora_user_level(p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 403,
      'error', 'Syarat masuk: minimal Level ' || v_clan.min_level || '. Levelmu saat ini ' || public.kyora_user_level(p_actor) || '.');
  END IF;

  IF EXISTS (SELECT 1 FROM public.clan_members WHERE user_id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Kamu sudah tergabung di sebuah clan.');
  END IF;

  IF public.kyora_clan_cooldown_sisa(p_actor) > 0 THEN
    RETURN jsonb_build_object('ok', false, 'status', 403,
      'error', 'Kamu baru keluar dari clan. Tunggu ' || public.kyora_clan_cooldown_teks(p_actor) || ' lagi sebelum bergabung/membuat clan.');
  END IF;

  SELECT count(*) INTO v_count FROM public.clan_members WHERE clan_id = p_clan_id;
  IF v_count >= v_clan.max_members THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Clan sudah penuh.');
  END IF;

  INSERT INTO public.clan_members (clan_id, user_id, role) VALUES (p_clan_id, p_actor, 'member');

  UPDATE public.clan_join_requests
  SET status = 'cancelled', decided_at = now()
  WHERE user_id = p_actor AND status = 'pending';

  UPDATE public.clan_invites
  SET status = 'cancelled', responded_at = now()
  WHERE invitee_id = p_actor AND status = 'pending';

  RETURN jsonb_build_object('ok', true, 'clan_id', p_clan_id, 'role', 'member');
EXCEPTION
  WHEN unique_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Kamu sudah tergabung di sebuah clan.');
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_request(
  p_actor TEXT,
  p_clan_id UUID,
  p_message TEXT DEFAULT ''
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_clan public.clans%ROWTYPE;
  v_count INTEGER;
  v_req_id UUID;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.users WHERE id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Akun pengguna tidak ditemukan.');
  END IF;

  SELECT * INTO v_clan FROM public.clans WHERE id = p_clan_id FOR UPDATE;
  IF NOT FOUND OR v_clan.status <> 'active' THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  IF v_clan.membership_type <> 'approval' THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Clan ini tidak menerima permintaan bergabung.');
  END IF;

  IF coalesce(v_clan.min_level, 1) > public.kyora_user_level(p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 403,
      'error', 'Syarat masuk: minimal Level ' || v_clan.min_level || '. Levelmu saat ini ' || public.kyora_user_level(p_actor) || '.');
  END IF;

  IF EXISTS (SELECT 1 FROM public.clan_members WHERE user_id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Kamu sudah tergabung di sebuah clan.');
  END IF;

  IF public.kyora_clan_cooldown_sisa(p_actor) > 0 THEN
    RETURN jsonb_build_object('ok', false, 'status', 403,
      'error', 'Kamu baru keluar dari clan. Tunggu ' || public.kyora_clan_cooldown_teks(p_actor) || ' lagi sebelum bergabung/membuat clan.');
  END IF;

  SELECT count(*) INTO v_count FROM public.clan_members WHERE clan_id = p_clan_id;
  IF v_count >= v_clan.max_members THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Clan sudah penuh.');
  END IF;

  INSERT INTO public.clan_join_requests (clan_id, user_id, message)
  VALUES (p_clan_id, p_actor, coalesce(p_message, ''))
  RETURNING id INTO v_req_id;

  RETURN jsonb_build_object('ok', true, 'request_id', v_req_id, 'status', 'pending');
EXCEPTION
  WHEN unique_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Permintaan bergabung ke clan ini masih menunggu persetujuan.');
  WHEN check_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Pesan permintaan maksimal 200 karakter.');
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_respond_invite(
  p_actor TEXT,
  p_invite_id UUID,
  p_accept BOOLEAN
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_inv public.clan_invites%ROWTYPE;
  v_clan public.clans%ROWTYPE;
  v_count INTEGER;
BEGIN
  SELECT * INTO v_inv FROM public.clan_invites WHERE id = p_invite_id FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Undangan tidak ditemukan.');
  END IF;

  IF v_inv.invitee_id <> p_actor THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Undangan ini bukan untuk kamu.');
  END IF;

  IF v_inv.status <> 'pending' THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Undangan ini sudah tidak berlaku.');
  END IF;

  IF v_inv.expires_at <= now() THEN
    UPDATE public.clan_invites SET status = 'expired', responded_at = now() WHERE id = p_invite_id;
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Undangan sudah kedaluwarsa.');
  END IF;

  IF NOT p_accept THEN
    UPDATE public.clan_invites SET status = 'declined', responded_at = now() WHERE id = p_invite_id;
    RETURN jsonb_build_object('ok', true, 'status', 'declined', 'clan_id', v_inv.clan_id);
  END IF;

  SELECT * INTO v_clan FROM public.clans WHERE id = v_inv.clan_id FOR UPDATE;
  IF NOT FOUND OR v_clan.status <> 'active' THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan sudah tidak aktif.');
  END IF;

  IF EXISTS (SELECT 1 FROM public.clan_members WHERE user_id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Kamu sudah tergabung di sebuah clan.');
  END IF;

  IF public.kyora_clan_cooldown_sisa(p_actor) > 0 THEN
    RETURN jsonb_build_object('ok', false, 'status', 403,
      'error', 'Kamu baru keluar dari clan. Tunggu ' || public.kyora_clan_cooldown_teks(p_actor) || ' lagi sebelum bergabung/membuat clan.');
  END IF;

  SELECT count(*) INTO v_count FROM public.clan_members WHERE clan_id = v_inv.clan_id;
  IF v_count >= v_clan.max_members THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Clan sudah penuh.');
  END IF;

  INSERT INTO public.clan_members (clan_id, user_id, role) VALUES (v_inv.clan_id, p_actor, 'member');
  UPDATE public.clan_invites SET status = 'accepted', responded_at = now() WHERE id = p_invite_id;

  UPDATE public.clan_join_requests
  SET status = 'cancelled', decided_at = now()
  WHERE user_id = p_actor AND status = 'pending';

  UPDATE public.clan_invites
  SET status = 'cancelled', responded_at = now()
  WHERE invitee_id = p_actor AND id <> p_invite_id AND status = 'pending';

  RETURN jsonb_build_object('ok', true, 'status', 'accepted', 'clan_id', v_inv.clan_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_create(
  p_actor TEXT,
  p_name TEXT,
  p_tag TEXT,
  p_description TEXT DEFAULT '',
  p_logo_url TEXT DEFAULT '',
  p_banner_url TEXT DEFAULT '',
  p_membership_type TEXT DEFAULT 'public',
  p_max_members INTEGER DEFAULT 30
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_clan_id UUID;
  v_name TEXT := btrim(coalesce(p_name, ''));
  v_tag TEXT := upper(btrim(coalesce(p_tag, '')));
  v_saldo BIGINT;
  c_biaya CONSTANT BIGINT := 1000;   -- Kyrstal
  c_level CONSTANT INTEGER := 20;    -- level akun minimal
BEGIN
  IF p_actor IS NULL OR btrim(p_actor) = '' THEN
    RETURN jsonb_build_object('ok', false, 'status', 401, 'error', 'Login Google diperlukan');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.users WHERE id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Akun pengguna tidak ditemukan.');
  END IF;

  IF EXISTS (SELECT 1 FROM public.clan_members WHERE user_id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Kamu sudah tergabung di sebuah clan.');
  END IF;

  IF public.kyora_clan_cooldown_sisa(p_actor) > 0 THEN
    RETURN jsonb_build_object('ok', false, 'status', 403,
      'error', 'Kamu baru keluar dari clan. Tunggu ' || public.kyora_clan_cooldown_teks(p_actor) || ' lagi sebelum bergabung/membuat clan.');
  END IF;

  IF EXISTS (SELECT 1 FROM public.clans WHERE status = 'active' AND lower(btrim(name)) = lower(v_name)) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Nama clan sudah dipakai.');
  END IF;

  IF EXISTS (SELECT 1 FROM public.clans WHERE status = 'active' AND upper(tag) = v_tag) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Tag clan sudah dipakai.');
  END IF;

  IF public.kyora_user_level(p_actor) < c_level THEN
    RETURN jsonb_build_object('ok', false, 'status', 403,
      'error', 'Membuat clan butuh Level ' || c_level || '. Levelmu saat ini ' || public.kyora_user_level(p_actor) || '.');
  END IF;

  INSERT INTO public.user_kyrstal (user_id, saldo, total_didapat) VALUES (p_actor, 0, 0) ON CONFLICT DO NOTHING;
  SELECT saldo INTO v_saldo FROM public.user_kyrstal WHERE user_id = p_actor FOR UPDATE;
  IF coalesce(v_saldo, 0) < c_biaya THEN
    RETURN jsonb_build_object('ok', false, 'status', 409,
      'error', 'Membuat clan butuh ' || c_biaya || ' Kyrstal. Saldomu ' || coalesce(v_saldo, 0) || '.');
  END IF;
  UPDATE public.user_kyrstal SET saldo = saldo - c_biaya, updated_at = now() WHERE user_id = p_actor;

  INSERT INTO public.clans (
    name, tag, description, logo_url, banner_url, membership_type, max_members, created_by
  ) VALUES (
    v_name,
    v_tag,
    coalesce(p_description, ''),
    coalesce(p_logo_url, ''),
    coalesce(p_banner_url, ''),
    coalesce(p_membership_type, 'public'),
    coalesce(p_max_members, 30),
    p_actor
  )
  RETURNING id INTO v_clan_id;

  INSERT INTO public.clan_settings (clan_id) VALUES (v_clan_id);

  INSERT INTO public.clan_members (clan_id, user_id, role)
  VALUES (v_clan_id, p_actor, 'leader');

  RETURN jsonb_build_object('ok', true, 'clan_id', v_clan_id);
EXCEPTION
  WHEN unique_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Nama, tag, atau keanggotaan clan bentrok.');
  WHEN check_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Data clan tidak memenuhi batas validasi.');
END;
$$;

REVOKE ALL ON FUNCTION public.kyora_clan_cooldown_sisa(TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_cooldown_sisa(TEXT) TO service_role;
REVOKE ALL ON FUNCTION public.kyora_clan_cooldown_teks(TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_cooldown_teks(TEXT) TO service_role;


-- === 20261230_kyora_clan_kelola.sql ===
-- Kyora · Clan · Fase 1: Kelola Clan & Member (kebijakan join, kuota role, notif transfer, indeks cari).
-- Aman dijalankan berulang. Tidak ada DROP/TRUNCATE/DELETE data pengguna.
SELECT pg_advisory_xact_lock(20261230);

-- ------------------------------------------------------- kebijakan join (join_policy) ----
-- Sumber kebenaran tetap `membership_type` (dipakai rute lama); `join_policy` disinkronkan
-- otomatis oleh trigger agar API dan UI bisa membaca nama yang sama dengan rencana fitur.
ALTER TABLE public.clans ADD COLUMN IF NOT EXISTS join_policy TEXT NOT NULL DEFAULT 'open';
DO $$ BEGIN
  ALTER TABLE public.clans ADD CONSTRAINT clans_join_policy_check
    CHECK (join_policy IN ('open', 'approval', 'invite'));
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

UPDATE public.clans
SET join_policy = CASE membership_type
  WHEN 'approval' THEN 'approval'
  WHEN 'invite_only' THEN 'invite'
  ELSE 'open'
END
WHERE join_policy IS DISTINCT FROM CASE membership_type
  WHEN 'approval' THEN 'approval'
  WHEN 'invite_only' THEN 'invite'
  ELSE 'open'
END;

CREATE OR REPLACE FUNCTION public.kyora_clan_sync_join_policy_trg()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.join_policy := CASE NEW.membership_type
    WHEN 'approval' THEN 'approval'
    WHEN 'invite_only' THEN 'invite'
    ELSE 'open'
  END;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_clan_sync_join_policy ON public.clans;
CREATE TRIGGER trg_clan_sync_join_policy
BEFORE INSERT OR UPDATE OF membership_type ON public.clans
FOR EACH ROW EXECUTE FUNCTION public.kyora_clan_sync_join_policy_trg();

-- ---------------------------------------------------------------- kuota role per level ----
-- vice = 1, admiral = 1 + level/10, officer = 2 + level/5, leader = 1, member = tanpa batas.
CREATE OR REPLACE FUNCTION public.kyora_clan_role_quota(p_level INTEGER, p_role TEXT)
RETURNS INTEGER
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT CASE p_role
    WHEN 'leader' THEN 1
    WHEN 'vice' THEN 1
    WHEN 'admiral' THEN 1 + greatest(coalesce(p_level, 1), 1) / 10
    WHEN 'officer' THEN 2 + greatest(coalesce(p_level, 1), 1) / 5
    WHEN 'member' THEN 2147483647
    ELSE 0
  END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_change_role(
  p_actor TEXT,
  p_clan_id UUID,
  p_target_id TEXT,
  p_new_role TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_actor_role TEXT;
  v_actor_rank INTEGER;
  v_target_role TEXT;
  v_target_rank INTEGER;
  v_new_rank INTEGER;
  v_level INTEGER;
  v_quota INTEGER;
  v_terisi INTEGER;
BEGIN
  IF p_actor = p_target_id THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Tidak bisa mengubah role diri sendiri.');
  END IF;

  IF p_new_role = 'leader' THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Gunakan fitur transfer kepemimpinan untuk menjadikan Leader.');
  END IF;

  SELECT rank INTO v_new_rank FROM public.clan_roles WHERE role = p_new_role;
  IF v_new_rank IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Role tidak valid.');
  END IF;

  PERFORM 1 FROM public.clans WHERE id = p_clan_id AND status = 'active' FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  SELECT m.role, r.rank INTO v_actor_role, v_actor_rank
  FROM public.clan_members m
  JOIN public.clan_roles r ON r.role = m.role
  WHERE m.clan_id = p_clan_id AND m.user_id = p_actor;

  IF v_actor_role IS NULL OR NOT public.kyora_clan_has_perm(v_actor_role, 'change_role') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin mengubah role anggota.');
  END IF;

  SELECT m.role, r.rank INTO v_target_role, v_target_rank
  FROM public.clan_members m
  JOIN public.clan_roles r ON r.role = m.role
  WHERE m.clan_id = p_clan_id AND m.user_id = p_target_id FOR UPDATE;

  IF v_target_role IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Anggota tidak ditemukan di clan ini.');
  END IF;

  IF v_actor_rank <= v_target_rank THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Tidak bisa mengubah role anggota yang setara atau lebih tinggi.');
  END IF;

  IF v_new_rank >= v_actor_rank THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Tidak bisa menaikkan role menjadi setara atau di atas dirimu.');
  END IF;

  IF v_target_role <> p_new_role THEN
    SELECT coalesce(level, 1) INTO v_level FROM public.clan_progression WHERE clan_id = p_clan_id;
    v_level := coalesce(v_level, 1);
    v_quota := public.kyora_clan_role_quota(v_level, p_new_role);
    SELECT count(*) INTO v_terisi
    FROM public.clan_members
    WHERE clan_id = p_clan_id AND role = p_new_role AND user_id <> p_target_id;
    IF v_terisi >= v_quota THEN
      RETURN jsonb_build_object('ok', false, 'status', 409,
        'error', format('Kuota role %s untuk clan Level %s sudah penuh (%s/%s).', p_new_role, v_level, v_terisi, v_quota));
    END IF;
  END IF;

  UPDATE public.clan_members SET role = p_new_role WHERE clan_id = p_clan_id AND user_id = p_target_id;

  INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata)
  VALUES (p_clan_id, p_actor, 'role_changed', p_target_id,
    format('Mengubah role %s menjadi %s.', v_target_role, p_new_role),
    jsonb_build_object('old_role', v_target_role, 'new_role', p_new_role));

  RETURN jsonb_build_object('ok', true, 'user_id', p_target_id, 'role', p_new_role);
END;
$$;

-- ------------------------------------------------------------------ notifikasi clan ----
CREATE TABLE IF NOT EXISTS public.clan_notifications (
  id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id    TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  clan_id    UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  type       TEXT NOT NULL CHECK (type ~ '^[a-z_]{3,40}$'),
  title      TEXT NOT NULL CHECK (char_length(btrim(title)) BETWEEN 1 AND 120),
  body       TEXT NOT NULL DEFAULT '' CHECK (char_length(body) <= 500),
  metadata   JSONB NOT NULL DEFAULT '{}'::jsonb,
  read_at    TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS clan_notifications_user_idx
  ON public.clan_notifications (user_id, read_at NULLS FIRST, created_at DESC, id DESC);

CREATE OR REPLACE FUNCTION public.kyora_clan_transfer_leader(
  p_actor TEXT,
  p_clan_id UUID,
  p_target_id TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_actor_role TEXT;
  v_clan_name TEXT;
BEGIN
  IF p_actor = p_target_id THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Tidak bisa transfer kepemimpinan ke diri sendiri.');
  END IF;

  SELECT name INTO v_clan_name FROM public.clans WHERE id = p_clan_id AND status = 'active' FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  SELECT role INTO v_actor_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor FOR UPDATE;
  IF v_actor_role <> 'leader' OR NOT public.kyora_clan_has_perm(v_actor_role, 'transfer_leader') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Hanya Leader yang bisa mentransfer kepemimpinan.');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_target_id FOR UPDATE) THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Calon Leader bukan anggota clan ini.');
  END IF;

  -- Turunkan leader lama lebih dulu agar indeks unik satu leader tetap terpenuhi.
  UPDATE public.clan_members SET role = 'vice' WHERE clan_id = p_clan_id AND user_id = p_actor;
  UPDATE public.clan_members SET role = 'leader' WHERE clan_id = p_clan_id AND user_id = p_target_id;

  INSERT INTO public.clan_notifications (user_id, clan_id, type, title, body, metadata)
  VALUES (
    p_target_id, p_clan_id, 'leader_transfer',
    'Kamu menjadi Leader clan',
    format('Kamu sekarang menjadi Leader clan %s.', v_clan_name),
    jsonb_build_object('previous_leader_id', p_actor, 'clan_name', v_clan_name)
  );

  INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata)
  VALUES (p_clan_id, p_actor, 'leader_transferred', p_target_id,
    format('Memindahkan kepemimpinan kepada %s.', p_target_id),
    jsonb_build_object('previous_leader_id', p_actor, 'new_leader_id', p_target_id));

  RETURN jsonb_build_object('ok', true, 'new_leader_id', p_target_id, 'previous_leader_role', 'vice');
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_mark_notifications_read(p_actor TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE v_count INTEGER;
BEGIN
  UPDATE public.clan_notifications SET read_at = now()
  WHERE user_id = p_actor AND read_at IS NULL;
  GET DIAGNOSTICS v_count = ROW_COUNT;
  RETURN jsonb_build_object('ok', true, 'updated', v_count);
END;
$$;

-- ------------------------------------------------------------------- indeks pencarian ----
CREATE INDEX IF NOT EXISTS clans_name_lower_idx ON public.clans (lower(name));
CREATE INDEX IF NOT EXISTS clans_tag_upper_idx ON public.clans (upper(tag));
CREATE INDEX IF NOT EXISTS clans_active_join_idx ON public.clans (status, membership_type, created_at DESC);
CREATE INDEX IF NOT EXISTS clan_members_clan_role_idx ON public.clan_members (clan_id, role);

-- -------------------------------------------------------------------- RLS & grant ----
ALTER TABLE public.clan_notifications ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.clan_notifications FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_notifications TO service_role;

REVOKE ALL ON FUNCTION public.kyora_clan_role_quota(INTEGER, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_role_quota(INTEGER, TEXT) TO service_role;
REVOKE ALL ON FUNCTION public.kyora_clan_change_role(TEXT, UUID, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_change_role(TEXT, UUID, TEXT, TEXT) TO service_role;
REVOKE ALL ON FUNCTION public.kyora_clan_transfer_leader(TEXT, UUID, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_transfer_leader(TEXT, UUID, TEXT) TO service_role;
REVOKE ALL ON FUNCTION public.kyora_clan_mark_notifications_read(TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_mark_notifications_read(TEXT) TO service_role;

NOTIFY pgrst, 'reload schema';


-- === 20261231_kyora_clan_grade.sql ===
-- Kyora · Clan · Fase 2: Grade personal, donasi harian, klaim harian berbasis grade & role.
-- Aman dijalankan berulang. Tidak ada DROP/TRUNCATE/DELETE data pengguna.
SELECT pg_advisory_xact_lock(20261231);

-- Konstanta ekonomi mudah diubah di sini.
CREATE OR REPLACE FUNCTION public.kyora_clan_grade_for_donation(p_total BIGINT)
RETURNS INTEGER
LANGUAGE plpgsql
IMMUTABLE
AS $$
DECLARE
  v_total BIGINT := greatest(coalesce(p_total, 0), 0);
  v_grade INTEGER := 0;
BEGIN
  -- Grade n butuh 50 * n^2 Kyrstal kumulatif. Maksimal XXX (30).
  WHILE v_grade < 30 AND v_total >= (50::BIGINT * (v_grade + 1) * (v_grade + 1)) LOOP
    v_grade := v_grade + 1;
  END LOOP;
  RETURN v_grade;
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_role_bonus_pct(p_role TEXT)
RETURNS INTEGER
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT CASE p_role
    WHEN 'leader' THEN 20
    WHEN 'vice' THEN 15
    WHEN 'admiral' THEN 10
    WHEN 'officer' THEN 5
    ELSE 0
  END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_daily_limit(p_grade INTEGER)
RETURNS BIGINT
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT (100::BIGINT + 50::BIGINT * greatest(coalesce(p_grade, 0), 0));
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_claim_base(p_level INTEGER)
RETURNS BIGINT
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT least(10::BIGINT + (greatest(coalesce(p_level, 1), 1) - 1) * 5::BIGINT, 200::BIGINT);
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_claim_kyrstal(p_level INTEGER, p_grade INTEGER, p_role TEXT)
RETURNS BIGINT
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT ((public.kyora_clan_claim_base(p_level) * (100 + greatest(coalesce(p_grade, 0), 0) + public.kyora_clan_role_bonus_pct(p_role))) + 50) / 100;
$$;

-- ------------------------------------------------------ target harian clan ----
ALTER TABLE public.clans ADD COLUMN IF NOT EXISTS daily_target_pct INTEGER NOT NULL DEFAULT 0;
DO $$ BEGIN
  ALTER TABLE public.clans ADD CONSTRAINT clans_daily_target_pct_check CHECK (daily_target_pct BETWEEN 0 AND 100);
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

-- ------------------------------------------------------ tabel donasi harian ----
CREATE TABLE IF NOT EXISTS public.clan_daily_donations (
  clan_id       UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  user_id       TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  donation_date DATE NOT NULL DEFAULT ((now() AT TIME ZONE 'Asia/Jakarta')::date),
  amount        BIGINT NOT NULL CHECK (amount > 0),
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (clan_id, user_id, donation_date)
);
CREATE INDEX IF NOT EXISTS clan_daily_donations_clan_date_idx
  ON public.clan_daily_donations (clan_id, donation_date DESC, user_id);

-- ------------------------------------------------------------------ donasi ----
CREATE OR REPLACE FUNCTION public.kyora_clan_donate(
  p_actor TEXT,
  p_clan_id UUID,
  p_amount BIGINT,
  p_idempotency_key TEXT DEFAULT NULL,
  p_note TEXT DEFAULT ''
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_idem TEXT := nullif(btrim(coalesce(p_idempotency_key, '')), '');
  v_existing public.clan_wallet_ledger%ROWTYPE;
  v_user_bal BIGINT;
  v_wallet public.clan_wallets%ROWTYPE;
  v_xp_gain BIGINT;
  v_prog_res JSONB;
  v_today DATE := (now() AT TIME ZONE 'Asia/Jakarta')::date;
  v_total_donated BIGINT;
  v_grade INTEGER;
  v_limit BIGINT;
  v_today_donated BIGINT;
  v_grade_after INTEGER;
BEGIN
  IF p_amount IS NULL OR p_amount < 1 OR p_amount > 100000 THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Jumlah donasi harus antara 1 hingga 100.000 Kyrstal.');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.clans WHERE id = p_clan_id AND status = 'active') THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Hanya anggota clan yang bisa berdonasi ke clan ini.');
  END IF;

  IF v_idem IS NOT NULL THEN
    SELECT * INTO v_existing FROM public.clan_wallet_ledger
    WHERE clan_id = p_clan_id AND idempotency_key = v_idem;
    IF FOUND THEN
      RETURN jsonb_build_object('ok', true, 'idempotent', true, 'ledger_id', v_existing.id, 'amount', v_existing.amount, 'balance_after', v_existing.balance_after);
    END IF;
  END IF;

  -- Batas donasi harian berdasarkan grade personal (kumulatif donasi sebelumnya).
  SELECT coalesce(total_donated, 0) INTO v_total_donated
  FROM public.clan_member_contributions WHERE clan_id = p_clan_id AND user_id = p_actor;
  v_grade := public.kyora_clan_grade_for_donation(coalesce(v_total_donated, 0));
  v_limit := public.kyora_clan_daily_limit(v_grade);
  SELECT coalesce(sum(amount), 0) INTO v_today_donated
  FROM public.clan_daily_donations
  WHERE clan_id = p_clan_id AND user_id = p_actor AND donation_date = v_today;
  IF coalesce(v_today_donated, 0) + p_amount > v_limit THEN
    RETURN jsonb_build_object('ok', false, 'status', 409,
      'error', format('Batas donasi harianmu %s Kyrstal (sudah %s hari ini). Naikkan grade dengan donasi berikutnya.', v_limit, coalesce(v_today_donated, 0)));
  END IF;

  -- Kunci baris saldo pengguna lebih dulu (urutan lock konsisten: user_kyrstal -> clan_wallets)
  INSERT INTO public.user_kyrstal (user_id, saldo, total_didapat) VALUES (p_actor, 0, 0) ON CONFLICT DO NOTHING;
  SELECT saldo INTO v_user_bal FROM public.user_kyrstal WHERE user_id = p_actor FOR UPDATE;
  IF coalesce(v_user_bal, 0) < p_amount THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Saldo Kyrstal kamu tidak mencukupi.');
  END IF;

  INSERT INTO public.clan_wallets (clan_id) VALUES (p_clan_id) ON CONFLICT DO NOTHING;
  SELECT * INTO v_wallet FROM public.clan_wallets WHERE clan_id = p_clan_id FOR UPDATE;

  UPDATE public.user_kyrstal
  SET saldo = saldo - p_amount, updated_at = now()
  WHERE user_id = p_actor;

  UPDATE public.clan_wallets
  SET balance = v_wallet.balance + p_amount,
      total_in = v_wallet.total_in + p_amount,
      updated_at = now()
  WHERE clan_id = p_clan_id;

  INSERT INTO public.clan_wallet_ledger (
    clan_id, tx_type, amount, actor_id, balance_before, balance_after, note, idempotency_key
  ) VALUES (
    p_clan_id, 'donation', p_amount, p_actor,
    v_wallet.balance, v_wallet.balance + p_amount,
    left(btrim(coalesce(p_note, '')), 200),
    v_idem
  );

  INSERT INTO public.clan_daily_donations (clan_id, user_id, donation_date, amount)
  VALUES (p_clan_id, p_actor, v_today, p_amount)
  ON CONFLICT (clan_id, user_id, donation_date) DO UPDATE SET
    amount = public.clan_daily_donations.amount + EXCLUDED.amount,
    updated_at = now();

  v_xp_gain := p_amount * 10;
  v_prog_res := public.kyora_clan_add_xp_internal(p_clan_id, p_actor, v_xp_gain, p_amount);
  v_grade_after := public.kyora_clan_grade_for_donation(coalesce(v_total_donated, 0) + p_amount);

  RETURN jsonb_build_object(
    'ok', true,
    'amount', p_amount,
    'xp_gained', v_xp_gain,
    'grade_before', v_grade,
    'grade_after', v_grade_after,
    'daily_limit', public.kyora_clan_daily_limit(v_grade_after),
    'today_donated', coalesce(v_today_donated, 0) + p_amount,
    'user_balance_after', v_user_bal - p_amount,
    'wallet_balance_after', (SELECT balance FROM public.clan_wallets WHERE clan_id = p_clan_id),
    'progression', v_prog_res
  );
EXCEPTION
  WHEN unique_violation THEN
    IF v_idem IS NOT NULL THEN
      SELECT * INTO v_existing FROM public.clan_wallet_ledger
      WHERE clan_id = p_clan_id AND idempotency_key = v_idem;
      IF FOUND THEN
        RETURN jsonb_build_object('ok', true, 'idempotent', true, 'ledger_id', v_existing.id, 'balance_after', v_existing.balance_after);
      END IF;
    END IF;
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Transaksi bentrok, silakan coba lagi.');
END;
$$;

-- ----------------------------------------------------------- klaim harian ----
CREATE OR REPLACE FUNCTION public.kyora_clan_claim_daily(
  p_actor TEXT,
  p_clan_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_today DATE := (now() AT TIME ZONE 'Asia/Jakarta')::date;
  v_level INTEGER;
  v_role TEXT;
  v_total_donated BIGINT;
  v_grade INTEGER;
  v_role_bonus INTEGER;
  v_base BIGINT;
  v_reward_kyrstal BIGINT;
  v_reward_xp BIGINT;
  v_prog_res JSONB;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.clans WHERE id = p_clan_id AND status = 'active') THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu bukan anggota clan ini.');
  END IF;

  SELECT level INTO v_level FROM public.clan_progression WHERE clan_id = p_clan_id;
  v_level := coalesce(v_level, 1);
  SELECT coalesce(total_donated, 0) INTO v_total_donated
  FROM public.clan_member_contributions WHERE clan_id = p_clan_id AND user_id = p_actor;
  v_grade := public.kyora_clan_grade_for_donation(coalesce(v_total_donated, 0));
  v_role_bonus := public.kyora_clan_role_bonus_pct(v_role);
  v_base := public.kyora_clan_claim_base(v_level);
  v_reward_kyrstal := public.kyora_clan_claim_kyrstal(v_level, v_grade, v_role);
  v_reward_xp := 50 + (v_level - 1) * 10;

  INSERT INTO public.clan_daily_claims (
    user_id, claim_date, clan_id, reward_kyrstal, reward_xp
  ) VALUES (
    p_actor, v_today, p_clan_id, v_reward_kyrstal, v_reward_xp
  );

  INSERT INTO public.user_kyrstal (user_id, saldo, total_didapat)
  VALUES (p_actor, v_reward_kyrstal, v_reward_kyrstal)
  ON CONFLICT (user_id) DO UPDATE SET
    saldo = public.user_kyrstal.saldo + v_reward_kyrstal,
    total_didapat = public.user_kyrstal.total_didapat + v_reward_kyrstal,
    updated_at = now();

  v_prog_res := public.kyora_clan_add_xp_internal(p_clan_id, p_actor, v_reward_xp, 0);

  RETURN jsonb_build_object(
    'ok', true,
    'claim_date', v_today,
    'base_kyrstal', v_base,
    'grade', v_grade,
    'grade_bonus_pct', v_grade,
    'role_bonus_pct', v_role_bonus,
    'reward_kyrstal', v_reward_kyrstal,
    'reward_xp', v_reward_xp,
    'progression', v_prog_res
  );
EXCEPTION
  WHEN unique_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Hadiah harian clan hari ini sudah diklaim.');
END;
$$;

-- -------------------------------------------------- status & preview klaim ----
CREATE OR REPLACE FUNCTION public.kyora_clan_daily_status(
  p_actor TEXT,
  p_clan_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_today DATE := (now() AT TIME ZONE 'Asia/Jakarta')::date;
  v_level INTEGER;
  v_role TEXT;
  v_target_pct INTEGER;
  v_total_donated BIGINT;
  v_grade INTEGER;
  v_role_bonus INTEGER;
  v_base BIGINT;
  v_reward BIGINT;
  v_limit BIGINT;
  v_today_donated BIGINT;
  v_target BIGINT;
  v_next_threshold BIGINT;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.clans WHERE id = p_clan_id AND status = 'active') THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;
  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu bukan anggota clan ini.');
  END IF;

  SELECT coalesce(level, 1), coalesce(daily_target_pct, 0) INTO v_level, v_target_pct
  FROM public.clan_progression p JOIN public.clans c ON c.id = p.clan_id
  WHERE p.clan_id = p_clan_id;
  v_level := coalesce(v_level, 1);
  v_target_pct := coalesce(v_target_pct, 0);

  SELECT coalesce(total_donated, 0) INTO v_total_donated
  FROM public.clan_member_contributions WHERE clan_id = p_clan_id AND user_id = p_actor;
  v_total_donated := coalesce(v_total_donated, 0);
  v_grade := public.kyora_clan_grade_for_donation(v_total_donated);
  v_role_bonus := public.kyora_clan_role_bonus_pct(v_role);
  v_base := public.kyora_clan_claim_base(v_level);
  v_reward := public.kyora_clan_claim_kyrstal(v_level, v_grade, v_role);
  v_limit := public.kyora_clan_daily_limit(v_grade);
  SELECT coalesce(sum(amount), 0) INTO v_today_donated
  FROM public.clan_daily_donations WHERE clan_id = p_clan_id AND user_id = p_actor AND donation_date = v_today;
  v_target := CASE WHEN v_target_pct > 0 THEN ceil(v_reward * v_target_pct / 100.0)::BIGINT ELSE 0 END;
  v_next_threshold := CASE WHEN v_grade < 30 THEN 50::BIGINT * (v_grade + 1) * (v_grade + 1) ELSE NULL END;

  RETURN jsonb_build_object(
    'ok', true,
    'claim_date', v_today,
    'clan_level', v_level,
    'role', v_role,
    'base_kyrstal', v_base,
    'grade', v_grade,
    'grade_bonus_pct', v_grade,
    'role_bonus_pct', v_role_bonus,
    'reward_kyrstal', v_reward,
    'reward_xp', 50 + (v_level - 1) * 10,
    'daily_limit', v_limit,
    'today_donated', v_today_donated,
    'total_donated', v_total_donated,
    'next_grade_threshold', v_next_threshold,
    'daily_target_pct', v_target_pct,
    'target_kyrstal', v_target,
    'target_met', v_target = 0 OR v_today_donated >= v_target
  );
END;
$$;

-- ------------------------------------------------------------ target harian ----
CREATE OR REPLACE FUNCTION public.kyora_clan_set_daily_target(
  p_actor TEXT,
  p_clan_id UUID,
  p_pct INTEGER
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_role TEXT;
BEGIN
  IF p_pct IS NULL OR p_pct < 0 OR p_pct > 100 THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Target harian harus 0–100 persen.');
  END IF;
  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS DISTINCT FROM 'leader' THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Hanya Leader yang bisa mengatur target harian clan.');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.clans WHERE id = p_clan_id AND status = 'active') THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;
  UPDATE public.clans SET daily_target_pct = p_pct, updated_at = now() WHERE id = p_clan_id;
  INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata)
  VALUES (p_clan_id, p_actor, 'recruitment_changed', p_clan_id,
    format('Mengatur target donasi harian menjadi %s%%.', p_pct), jsonb_build_object('daily_target_pct', p_pct));
  RETURN jsonb_build_object('ok', true, 'clan_id', p_clan_id, 'daily_target_pct', p_pct);
END;
$$;

-- --------------------------------------------------------- laporan donasi ----
CREATE OR REPLACE FUNCTION public.kyora_clan_donations_report(p_clan_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_items JSONB;
  v_target_pct INTEGER;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.clans WHERE id = p_clan_id AND status = 'active') THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;
  SELECT coalesce(daily_target_pct, 0) INTO v_target_pct FROM public.clans WHERE id = p_clan_id;
  WITH member_data AS (
    SELECT
      m.user_id,
      m.role,
      u.name,
      u.username,
      u.avatar_url,
      coalesce(mc.total_donated, 0) AS total_donated,
      coalesce((SELECT sum(d.amount) FROM public.clan_daily_donations d
                WHERE d.clan_id = p_clan_id AND d.user_id = m.user_id
                  AND d.donation_date = (now() AT TIME ZONE 'Asia/Jakarta')::date), 0) AS today_donated,
      coalesce((SELECT sum(d.amount) FROM public.clan_daily_donations d
                WHERE d.clan_id = p_clan_id AND d.user_id = m.user_id
                  AND d.donation_date >= ((now() AT TIME ZONE 'Asia/Jakarta')::date - 6)), 0) AS week_donated
    FROM public.clan_members m
    LEFT JOIN public.users u ON u.id = m.user_id
    LEFT JOIN public.clan_member_contributions mc ON mc.clan_id = m.clan_id AND mc.user_id = m.user_id
    WHERE m.clan_id = p_clan_id
  )
  SELECT coalesce(jsonb_agg(jsonb_build_object(
    'user_id', md.user_id,
    'name', coalesce(md.name, 'Pengguna'),
    'username', md.username,
    'avatar_url', coalesce(md.avatar_url, ''),
    'role', md.role,
    'grade', public.kyora_clan_grade_for_donation(md.total_donated),
    'today_donated', md.today_donated,
    'week_donated', md.week_donated,
    'total_donated', md.total_donated,
    'target_kyrstal', CASE WHEN v_target_pct > 0 THEN
      ceil(public.kyora_clan_claim_kyrstal(
        coalesce((SELECT level FROM public.clan_progression WHERE clan_id = p_clan_id), 1),
        public.kyora_clan_grade_for_donation(md.total_donated),
        md.role
      ) * v_target_pct / 100.0)::BIGINT ELSE 0 END,
    'target_met', (v_target_pct = 0 OR md.today_donated >= ceil(public.kyora_clan_claim_kyrstal(
        coalesce((SELECT level FROM public.clan_progression WHERE clan_id = p_clan_id), 1),
        public.kyora_clan_grade_for_donation(md.total_donated),
        md.role
      ) * v_target_pct / 100.0)::BIGINT)
  ) ORDER BY md.role ASC, md.user_id ASC), '[]'::jsonb) INTO v_items
  FROM member_data md;
  RETURN jsonb_build_object('ok', true, 'clan_id', p_clan_id, 'daily_target_pct', v_target_pct, 'items', v_items);
END;
$$;

-- -------------------------------------------------------------------- RLS ----
ALTER TABLE public.clan_daily_donations ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.clan_daily_donations FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_daily_donations TO service_role;

REVOKE ALL ON FUNCTION public.kyora_clan_grade_for_donation(BIGINT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_role_bonus_pct(TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_daily_limit(INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_claim_base(INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_claim_kyrstal(INTEGER, INTEGER, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_donate(TEXT, UUID, BIGINT, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_claim_daily(TEXT, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_daily_status(TEXT, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_set_daily_target(TEXT, UUID, INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_donations_report(UUID) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_grade_for_donation(BIGINT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_role_bonus_pct(TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_daily_limit(INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_claim_base(INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_claim_kyrstal(INTEGER, INTEGER, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_donate(TEXT, UUID, BIGINT, TEXT, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_claim_daily(TEXT, UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_daily_status(TEXT, UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_set_daily_target(TEXT, UUID, INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_donations_report(UUID) TO service_role;

NOTIFY pgrst, 'reload schema';


-- === 20270101_kyora_clan_gacha.sql ===
-- Kyora · Clan · Fase 3: Gacha Emblem/Warna, pity, refund duplikat, tier bentuk badge.
-- Aman dijalankan berulang. Tidak ada DROP/TRUNCATE/DELETE data pengguna.
SELECT pg_advisory_xact_lock(20270101);

-- --------------------------------------------------------------- katalog gacha ----
CREATE TABLE IF NOT EXISTS public.clan_gacha_items (
  id          TEXT PRIMARY KEY,
  kind        TEXT NOT NULL CHECK (kind IN ('emblem', 'warna')),
  name        TEXT NOT NULL,
  description TEXT NOT NULL DEFAULT '',
  rarity      TEXT NOT NULL CHECK (rarity IN ('C', 'R', 'E', 'L', 'M')),
  color_hex   TEXT NOT NULL DEFAULT '#8B5CF6' CHECK (color_hex ~ '^#[0-9A-Fa-f]{6}$'),
  symbol      TEXT NOT NULL DEFAULT '',
  is_active   BOOLEAN NOT NULL DEFAULT true,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS clan_gacha_items_rarity_idx ON public.clan_gacha_items (rarity, kind, id);

INSERT INTO public.clan_gacha_items (id, kind, name, description, rarity, color_hex, symbol, is_active) VALUES
  ('emblem_c_1', 'emblem', 'Emblem Biru Senja', 'Emblem Umum untuk identitas clan.', 'C', '#8B5CF6', 'perisai', true),
  ('emblem_c_2', 'emblem', 'Emblem Hijau Daun', 'Emblem Umum untuk identitas clan.', 'C', '#8B5CF6', 'perisai', true),
  ('emblem_c_3', 'emblem', 'Emblem Abu Kristal', 'Emblem Umum untuk identitas clan.', 'C', '#8B5CF6', 'perisai', true),
  ('warna_c_1', 'warna', 'Warna Biru Senja', 'Warna Umum untuk identitas clan.', 'C', '#64748B', 'warna', true),
  ('warna_c_2', 'warna', 'Warna Hijau Daun', 'Warna Umum untuk identitas clan.', 'C', '#64748B', 'warna', true),
  ('warna_c_3', 'warna', 'Warna Abu Kristal', 'Warna Umum untuk identitas clan.', 'C', '#64748B', 'warna', true),
  ('emblem_r_1', 'emblem', 'Emblem Ungu Nebula', 'Emblem Langka untuk identitas clan.', 'R', '#8B5CF6', 'perisai', true),
  ('emblem_r_2', 'emblem', 'Emblem Merah Bara', 'Emblem Langka untuk identitas clan.', 'R', '#8B5CF6', 'perisai', true),
  ('emblem_r_3', 'emblem', 'Emblem Teal Aurora', 'Emblem Langka untuk identitas clan.', 'R', '#8B5CF6', 'perisai', true),
  ('warna_r_1', 'warna', 'Warna Ungu Nebula', 'Warna Langka untuk identitas clan.', 'R', '#38BDF8', 'warna', true),
  ('warna_r_2', 'warna', 'Warna Merah Bara', 'Warna Langka untuk identitas clan.', 'R', '#38BDF8', 'warna', true),
  ('warna_r_3', 'warna', 'Warna Teal Aurora', 'Warna Langka untuk identitas clan.', 'R', '#38BDF8', 'warna', true),
  ('emblem_e_1', 'emblem', 'Emblem Emas Fajar', 'Emblem Epik untuk identitas clan.', 'E', '#8B5CF6', 'perisai', true),
  ('emblem_e_2', 'emblem', 'Emblem Magenta Komet', 'Emblem Epik untuk identitas clan.', 'E', '#8B5CF6', 'perisai', true),
  ('emblem_e_3', 'emblem', 'Emblem Sian Es', 'Emblem Epik untuk identitas clan.', 'E', '#8B5CF6', 'perisai', true),
  ('warna_e_1', 'warna', 'Warna Emas Fajar', 'Warna Epik untuk identitas clan.', 'E', '#A855F7', 'warna', true),
  ('warna_e_2', 'warna', 'Warna Magenta Komet', 'Warna Epik untuk identitas clan.', 'E', '#A855F7', 'warna', true),
  ('warna_e_3', 'warna', 'Warna Sian Es', 'Warna Epik untuk identitas clan.', 'E', '#A855F7', 'warna', true),
  ('emblem_l_1', 'emblem', 'Emblem Violet Badai', 'Emblem Legendaris untuk identitas clan.', 'L', '#8B5CF6', 'perisai', true),
  ('emblem_l_2', 'emblem', 'Emblem Pelangi Prisma', 'Emblem Legendaris untuk identitas clan.', 'L', '#8B5CF6', 'perisai', true),
  ('warna_l_1', 'warna', 'Warna Violet Badai', 'Warna Legendaris untuk identitas clan.', 'L', '#F5C451', 'warna', true),
  ('warna_l_2', 'warna', 'Warna Pelangi Prisma', 'Warna Legendaris untuk identitas clan.', 'L', '#F5C451', 'warna', true),
  ('emblem_m_1', 'emblem', 'Emblem Hitam Kosmik', 'Emblem Mythic untuk identitas clan.', 'M', '#8B5CF6', 'perisai', true),
  ('warna_m_1', 'warna', 'Warna Hitam Kosmik', 'Warna Mythic untuk identitas clan.', 'M', '#F43F5E', 'warna', true)
ON CONFLICT (id) DO NOTHING;

CREATE TABLE IF NOT EXISTS public.clan_gacha_inventory (
  clan_id     UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  item_id     TEXT NOT NULL REFERENCES public.clan_gacha_items(id) ON DELETE CASCADE,
  acquired_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (clan_id, item_id)
);

CREATE TABLE IF NOT EXISTS public.clan_gacha_equipped (
  clan_id     UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  kind        TEXT NOT NULL CHECK (kind IN ('emblem', 'warna')),
  item_id     TEXT NOT NULL REFERENCES public.clan_gacha_items(id) ON DELETE CASCADE,
  equipped_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (clan_id, kind)
);

CREATE TABLE IF NOT EXISTS public.clan_gacha_pity (
  clan_id               UUID PRIMARY KEY REFERENCES public.clans(id) ON DELETE CASCADE,
  pulls_since_legendary INTEGER NOT NULL DEFAULT 0 CHECK (pulls_since_legendary >= 0),
  pulls_since_mythic    INTEGER NOT NULL DEFAULT 0 CHECK (pulls_since_mythic >= 0),
  total_pulls           BIGINT NOT NULL DEFAULT 0 CHECK (total_pulls >= 0),
  updated_at            TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.clan_gacha_history (
  id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  clan_id        UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  actor_id       TEXT REFERENCES public.users(id) ON DELETE SET NULL ON UPDATE CASCADE,
  item_id        TEXT NOT NULL REFERENCES public.clan_gacha_items(id) ON DELETE CASCADE,
  rarity         TEXT NOT NULL CHECK (rarity IN ('C', 'R', 'E', 'L', 'M')),
  is_duplicate   BOOLEAN NOT NULL DEFAULT false,
  refund_kyrstal BIGINT NOT NULL DEFAULT 0 CHECK (refund_kyrstal >= 0),
  batch_size     INTEGER NOT NULL DEFAULT 1,
  batch_index    INTEGER NOT NULL DEFAULT 1,
  created_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS clan_gacha_history_clan_idx
  ON public.clan_gacha_history (clan_id, created_at DESC, id DESC);

-- Perluas jenis transaksi ledger wallet clan untuk gacha & identitas.
ALTER TABLE public.clan_wallet_ledger DROP CONSTRAINT IF EXISTS clan_wallet_ledger_tx_type_check;
ALTER TABLE public.clan_wallet_ledger ADD CONSTRAINT clan_wallet_ledger_tx_type_check
  CHECK (tx_type IN ('donation', 'spend', 'level_up_reward', 'season_reward', 'cosmetic_purchase', 'gacha_pull', 'gacha_refund', 'identity_change'));

-- ------------------------------------------------------------- konstanta gacha ----
CREATE OR REPLACE FUNCTION public.kyora_clan_gacha_cost(p_count INTEGER)
RETURNS BIGINT
LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE p_count WHEN 10 THEN 900::BIGINT ELSE 100::BIGINT END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_gacha_refund(p_rarity TEXT)
RETURNS BIGINT
LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE p_rarity WHEN 'C' THEN 10::BIGINT WHEN 'R' THEN 25::BIGINT WHEN 'E' THEN 60::BIGINT
    WHEN 'L' THEN 150::BIGINT WHEN 'M' THEN 400::BIGINT ELSE 0::BIGINT END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_gacha_rarity(p_roll DOUBLE PRECISION, p_pity_leg INTEGER, p_pity_myth INTEGER)
RETURNS TEXT
LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
  -- Pity: Mythic di pull ke-100, Legendary di pull ke-50 (counter = pull sejak hit terakhir).
  IF coalesce(p_pity_myth, 0) >= 99 THEN RETURN 'M'; END IF;
  IF coalesce(p_pity_leg, 0) >= 49 THEN RETURN 'L'; END IF;
  IF p_roll < 0.60 THEN RETURN 'C';
  ELSIF p_roll < 0.85 THEN RETURN 'R';
  ELSIF p_roll < 0.95 THEN RETURN 'E';
  ELSIF p_roll < 0.99 THEN RETURN 'L';
  ELSE RETURN 'M';
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_badge_tier(p_level INTEGER)
RETURNS TEXT
LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE
    WHEN coalesce(p_level, 1) >= 200 THEN 'mahkota'
    WHEN coalesce(p_level, 1) >= 150 THEN 'kristal'
    WHEN coalesce(p_level, 1) >= 100 THEN 'bintang'
    WHEN coalesce(p_level, 1) >= 50 THEN 'perisai'
    ELSE 'bulat'
  END;
$$;

-- ------------------------------------------------------------------ gacha pull ----
CREATE OR REPLACE FUNCTION public.kyora_clan_gacha_guarantee(p_rarities TEXT[])
RETURNS TEXT[]
LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE
  v_out TEXT[] := p_rarities;
  v_has_rare BOOLEAN := false;
  v_r TEXT;
BEGIN
  FOREACH v_r IN ARRAY p_rarities LOOP
    IF v_r IN ('R','E','L','M') THEN v_has_rare := true; END IF;
  END LOOP;
  IF NOT v_has_rare AND array_length(v_out, 1) >= 1 THEN
    v_out[1] := 'R';
  END IF;
  RETURN v_out;
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_gacha_pull(
  p_actor TEXT,
  p_clan_id UUID,
  p_count INTEGER DEFAULT 1
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_role TEXT;
  v_count INTEGER := coalesce(p_count, 1);
  v_cost BIGINT;
  v_wallet public.clan_wallets%ROWTYPE;
  v_pity public.clan_gacha_pity%ROWTYPE;
  v_leg INTEGER;
  v_myth INTEGER;
  v_rarities TEXT[] := ARRAY[]::TEXT[];
  v_roll DOUBLE PRECISION;
  v_rarity TEXT;
  v_has_rare BOOLEAN := false;
  v_item public.clan_gacha_items%ROWTYPE;
  v_dup BOOLEAN;
  v_refund BIGINT;
  v_refund_total BIGINT := 0;
  v_results JSONB := '[]'::jsonb;
  v_guarantee BOOLEAN := false;
  v_i INTEGER;
  v_balance_after BIGINT;
BEGIN
  IF v_count NOT IN (1, 10) THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Jumlah pull harus 1 atau 10.');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.clans WHERE id = p_clan_id AND status = 'active') THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;
  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL OR v_role NOT IN ('leader', 'vice') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Hanya Leader atau Vice yang bisa membuka gacha clan.');
  END IF;

  v_cost := public.kyora_clan_gacha_cost(v_count);
  SELECT * INTO v_wallet FROM public.clan_wallets WHERE clan_id = p_clan_id FOR UPDATE;
  IF NOT FOUND OR v_wallet.balance < v_cost THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Saldo kas clan tidak mencukupi untuk gacha.');
  END IF;

  INSERT INTO public.clan_gacha_pity (clan_id) VALUES (p_clan_id) ON CONFLICT DO NOTHING;
  SELECT * INTO v_pity FROM public.clan_gacha_pity WHERE clan_id = p_clan_id FOR UPDATE;
  v_leg := v_pity.pulls_since_legendary;
  v_myth := v_pity.pulls_since_mythic;

  -- Tentukan rarity semua pull lebih dulu supaya jaminan 10x bisa diterapkan bersih.
  FOR v_i IN 1..v_count LOOP
    v_roll := random();
    v_rarity := public.kyora_clan_gacha_rarity(v_roll, v_leg, v_myth);
    v_rarities := array_append(v_rarities, v_rarity);
    IF v_rarity IN ('R','E','L','M') THEN v_has_rare := true; END IF;
    IF v_rarity = 'M' THEN v_leg := 0; v_myth := 0;
    ELSIF v_rarity = 'L' THEN v_leg := 0; v_myth := v_myth + 1;
    ELSE v_leg := v_leg + 1; v_myth := v_myth + 1; END IF;
  END LOOP;

  IF v_count = 10 THEN
    -- Jaminan 10x: minimal 1 Rare+ (ubah pull pertama jadi R bila semua Common).
    v_rarities := public.kyora_clan_gacha_guarantee(v_rarities);
    IF NOT v_has_rare THEN v_guarantee := true; END IF;
  END IF;

  UPDATE public.clan_wallets
  SET balance = v_wallet.balance - v_cost,
      total_out = v_wallet.total_out + v_cost,
      updated_at = now()
  WHERE clan_id = p_clan_id;
  v_balance_after := v_wallet.balance - v_cost;

  INSERT INTO public.clan_wallet_ledger (
    clan_id, tx_type, amount, actor_id, balance_before, balance_after, note
  ) VALUES (
    p_clan_id, 'gacha_pull', v_cost, p_actor, v_wallet.balance, v_balance_after,
    format('Gacha emblem/warna %sx', v_count)
  );

  FOR v_i IN 1..v_count LOOP
    SELECT * INTO v_item FROM public.clan_gacha_items
    WHERE rarity = v_rarities[v_i] AND is_active = true
    ORDER BY random() LIMIT 1;
    IF NOT FOUND THEN
      SELECT * INTO v_item FROM public.clan_gacha_items WHERE is_active = true ORDER BY random() LIMIT 1;
    END IF;
    v_dup := EXISTS (SELECT 1 FROM public.clan_gacha_inventory WHERE clan_id = p_clan_id AND item_id = v_item.id);
    v_refund := 0;
    IF v_dup THEN
      v_refund := public.kyora_clan_gacha_refund(v_item.rarity);
      v_refund_total := v_refund_total + v_refund;
    ELSE
      INSERT INTO public.clan_gacha_inventory (clan_id, item_id) VALUES (p_clan_id, v_item.id);
    END IF;
    INSERT INTO public.clan_gacha_history (
      clan_id, actor_id, item_id, rarity, is_duplicate, refund_kyrstal, batch_size, batch_index
    ) VALUES (
      p_clan_id, p_actor, v_item.id, v_item.rarity, v_dup, v_refund, v_count, v_i
    );
    v_results := v_results || jsonb_build_array(jsonb_build_object(
      'item_id', v_item.id, 'name', v_item.name, 'kind', v_item.kind,
      'rarity', v_item.rarity, 'color_hex', v_item.color_hex, 'symbol', v_item.symbol,
      'is_duplicate', v_dup, 'refund_kyrstal', v_refund
    ));
  END LOOP;

  IF v_refund_total > 0 THEN
    UPDATE public.clan_wallets
    SET balance = balance + v_refund_total,
        total_in = total_in + v_refund_total,
        updated_at = now()
    WHERE clan_id = p_clan_id;
    INSERT INTO public.clan_wallet_ledger (
      clan_id, tx_type, amount, actor_id, balance_before, balance_after, note
    ) VALUES (
      p_clan_id, 'gacha_refund', v_refund_total, p_actor,
      v_balance_after, v_balance_after + v_refund_total, 'Refund duplikat gacha'
    );
    v_balance_after := v_balance_after + v_refund_total;
  END IF;

  UPDATE public.clan_gacha_pity
  SET pulls_since_legendary = v_leg,
      pulls_since_mythic = v_myth,
      total_pulls = total_pulls + v_count,
      updated_at = now()
  WHERE clan_id = p_clan_id;

  RETURN jsonb_build_object(
    'ok', true, 'count', v_count, 'cost', v_cost, 'results', v_results,
    'refund_total', v_refund_total, 'balance_after', v_balance_after,
    'guarantee_triggered', v_guarantee,
    'pity', jsonb_build_object(
      'pulls_since_legendary', v_leg,
      'pulls_since_mythic', v_myth,
      'total_pulls', v_pity.total_pulls + v_count
    )
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_gacha_equip(
  p_actor TEXT,
  p_clan_id UUID,
  p_item_id TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_role TEXT;
  v_item public.clan_gacha_items%ROWTYPE;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.clans WHERE id = p_clan_id AND status = 'active') THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;
  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL OR v_role NOT IN ('leader', 'vice') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Hanya Leader atau Vice yang bisa memasang emblem/warna clan.');
  END IF;
  SELECT * INTO v_item FROM public.clan_gacha_items WHERE id = p_item_id AND is_active = true;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Item gacha tidak ditemukan.');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.clan_gacha_inventory WHERE clan_id = p_clan_id AND item_id = p_item_id) THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Clan belum memiliki item ini.');
  END IF;
  INSERT INTO public.clan_gacha_equipped (clan_id, kind, item_id)
  VALUES (p_clan_id, v_item.kind, p_item_id)
  ON CONFLICT (clan_id, kind) DO UPDATE SET item_id = EXCLUDED.item_id, equipped_at = now();
  RETURN jsonb_build_object('ok', true, 'kind', v_item.kind, 'item_id', p_item_id);
END;
$$;

-- -------------------------------------------------------------------- RLS ----
ALTER TABLE public.clan_gacha_items     ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_gacha_inventory ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_gacha_equipped  ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_gacha_pity      ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_gacha_history   ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.clan_gacha_items     FROM anon, authenticated;
REVOKE ALL ON public.clan_gacha_inventory FROM anon, authenticated;
REVOKE ALL ON public.clan_gacha_equipped  FROM anon, authenticated;
REVOKE ALL ON public.clan_gacha_pity      FROM anon, authenticated;
REVOKE ALL ON public.clan_gacha_history   FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_gacha_items     TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_gacha_inventory TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_gacha_equipped  TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_gacha_pity      TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_gacha_history   TO service_role;

REVOKE ALL ON FUNCTION public.kyora_clan_gacha_cost(INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_gacha_refund(TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_gacha_rarity(DOUBLE PRECISION, INTEGER, INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_badge_tier(INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_gacha_guarantee(TEXT[]) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_gacha_pull(TEXT, UUID, INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_gacha_equip(TEXT, UUID, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_gacha_cost(INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_gacha_refund(TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_gacha_rarity(DOUBLE PRECISION, INTEGER, INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_badge_tier(INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_gacha_guarantee(TEXT[]) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_gacha_pull(TEXT, UUID, INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_gacha_equip(TEXT, UUID, TEXT) TO service_role;

NOTIFY pgrst, 'reload schema';


-- === 20270102_kyora_clan_identitas.sql ===
-- Kyora · Clan · Fase 4: identitas (nama/tag berbayar + cooldown + review), kategori log,
-- papan pengumuman (bulletin). Aman dijalankan berulang. Tidak ada DROP/TRUNCATE/DELETE data pengguna.
SELECT pg_advisory_xact_lock(20270102);

-- ------------------------------------------------------------ kolom identitas ----
ALTER TABLE public.clans ADD COLUMN IF NOT EXISTS name_changed_at TIMESTAMPTZ;
ALTER TABLE public.clans ADD COLUMN IF NOT EXISTS tag_changed_at TIMESTAMPTZ;
ALTER TABLE public.clans ADD COLUMN IF NOT EXISTS name_review_status TEXT NOT NULL DEFAULT 'none';
ALTER TABLE public.clans ADD COLUMN IF NOT EXISTS tag_review_status TEXT NOT NULL DEFAULT 'none';
DO $$ BEGIN
  ALTER TABLE public.clans ADD CONSTRAINT clans_name_review_status_check
    CHECK (name_review_status IN ('none', 'pending', 'approved', 'rejected'));
EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN
  ALTER TABLE public.clans ADD CONSTRAINT clans_tag_review_status_check
    CHECK (tag_review_status IN ('none', 'pending', 'approved', 'rejected'));
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

ALTER TABLE public.clans ADD COLUMN IF NOT EXISTS bulletin_text TEXT NOT NULL DEFAULT '';
ALTER TABLE public.clans ADD COLUMN IF NOT EXISTS bulletin_pinned BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE public.clans ADD COLUMN IF NOT EXISTS bulletin_updated_by TEXT REFERENCES public.users(id) ON DELETE SET NULL ON UPDATE CASCADE;
ALTER TABLE public.clans ADD COLUMN IF NOT EXISTS bulletin_updated_at TIMESTAMPTZ;
DO $$ BEGIN
  ALTER TABLE public.clans ADD CONSTRAINT clans_bulletin_text_check CHECK (char_length(bulletin_text) <= 1000);
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

CREATE TABLE IF NOT EXISTS public.clan_identity_reviews (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  clan_id       UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  actor_id      TEXT REFERENCES public.users(id) ON DELETE SET NULL ON UPDATE CASCADE,
  kind          TEXT NOT NULL CHECK (kind IN ('name', 'tag')),
  old_value     TEXT NOT NULL,
  new_value     TEXT NOT NULL,
  status        TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'rejected')),
  cost_kyrstal  BIGINT NOT NULL DEFAULT 0 CHECK (cost_kyrstal >= 0),
  reviewed_by   TEXT REFERENCES public.users(id) ON DELETE SET NULL ON UPDATE CASCADE,
  reviewed_at   TIMESTAMPTZ,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS clan_identity_reviews_clan_idx
  ON public.clan_identity_reviews (clan_id, status, created_at DESC, id DESC);

-- -------------------------------------------------------- kategori activity ----
ALTER TABLE public.clan_activity ADD COLUMN IF NOT EXISTS category TEXT NOT NULL DEFAULT 'umum';
DO $$ BEGIN
  ALTER TABLE public.clan_activity ADD CONSTRAINT clan_activity_category_check
    CHECK (category IN ('umum', 'ekonomi', 'member', 'pengaturan'));
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

UPDATE public.clan_activity SET category = CASE
  WHEN action_type IN ('wallet_donation','wallet_spend','level_up','cosmetic_bought','season_reward') THEN 'ekonomi'
  WHEN action_type IN ('member_joined','member_left','member_kicked','role_changed','leader_transferred','request_created','request_approved','request_rejected') THEN 'member'
  WHEN action_type IN ('identity_changed','tag_changed','announcement_posted','announcement_pinned','announcement_unpinned','bulletin_updated','recruitment_changed','chat_muted') THEN 'pengaturan'
  ELSE 'umum'
END
WHERE category = 'umum';

CREATE OR REPLACE FUNCTION public.kyora_clan_trg_activity_member()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata, category)
    VALUES (
      NEW.clan_id, NEW.user_id,
      CASE WHEN NEW.role = 'leader' THEN 'clan_created' ELSE 'member_joined' END,
      NEW.user_id,
      CASE WHEN NEW.role = 'leader' THEN 'Membuat clan baru.' ELSE 'Bergabung ke clan.' END,
      jsonb_build_object('role', NEW.role),
      CASE WHEN NEW.role = 'leader' THEN 'umum' ELSE 'member' END
    );
    RETURN NEW;
  ELSIF TG_OP = 'UPDATE' AND NEW.role IS DISTINCT FROM OLD.role THEN
    INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata, category)
    VALUES (NEW.clan_id, NEW.user_id, 'role_changed', NEW.user_id,
      format('Peran berubah dari %s menjadi %s.', OLD.role, NEW.role),
      jsonb_build_object('old_role', OLD.role, 'new_role', NEW.role), 'member');
    RETURN NEW;
  ELSIF TG_OP = 'DELETE' THEN
    IF EXISTS (SELECT 1 FROM public.clans WHERE id = OLD.clan_id AND status = 'active') AND EXISTS (SELECT 1 FROM public.users WHERE id = OLD.user_id) THEN
      INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata, category)
      VALUES (OLD.clan_id, OLD.user_id, 'member_left', OLD.user_id,
        'Keluar dari clan.', jsonb_build_object('role', OLD.role), 'member');
    END IF;
    RETURN OLD;
  END IF;
  RETURN NULL;
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_trg_activity_ledger()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata, category)
  VALUES (
    NEW.clan_id, NEW.actor_id,
    CASE
      WHEN NEW.tx_type = 'donation' THEN 'wallet_donation'
      WHEN NEW.tx_type = 'level_up_reward' THEN 'level_up'
      WHEN NEW.tx_type = 'cosmetic_purchase' THEN 'cosmetic_bought'
      WHEN NEW.tx_type = 'season_reward' THEN 'season_reward'
      WHEN NEW.tx_type = 'gacha_pull' THEN 'wallet_spend'
      WHEN NEW.tx_type = 'gacha_refund' THEN 'wallet_refund'
      WHEN NEW.tx_type = 'identity_change' THEN 'identity_fee'
      ELSE 'wallet_spend'
    END,
    NEW.id::text,
    CASE
      WHEN NEW.tx_type = 'donation' THEN format('Berdonasi %s Kyrstal ke clan.', NEW.amount)
      WHEN NEW.tx_type = 'level_up_reward' THEN format('%s (+%s Kyrstal).', NEW.note, NEW.amount)
      ELSE coalesce(nullif(NEW.note, ''), format('Transaksi wallet %s (%s Kyrstal).', NEW.tx_type, NEW.amount))
    END,
    jsonb_build_object('tx_type', NEW.tx_type, 'amount', NEW.amount),
    'ekonomi'
  );
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_trg_activity_announcement()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata, category)
    VALUES (NEW.clan_id, NEW.author_id, 'announcement_posted', NEW.id::text,
      format('Membuat pengumuman: %s', NEW.title), jsonb_build_object('title', NEW.title), 'pengaturan');
  ELSIF TG_OP = 'UPDATE' AND NEW.pinned IS DISTINCT FROM OLD.pinned THEN
    INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata, category)
    VALUES (NEW.clan_id, NEW.author_id,
      CASE WHEN NEW.pinned THEN 'announcement_pinned' ELSE 'announcement_unpinned' END,
      NEW.id::text,
      CASE WHEN NEW.pinned THEN format('Menyematkan pengumuman: %s', NEW.title)
           ELSE format('Melepas sematan pengumuman: %s', NEW.title) END,
      jsonb_build_object('title', NEW.title), 'pengaturan');
  END IF;
  RETURN NEW;
END;
$$;

-- Trigger log permintaan bergabung (MINTA JOIN / DITERIMA / DITOLAK)
CREATE OR REPLACE FUNCTION public.kyora_clan_trg_activity_request()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata, category)
    VALUES (NEW.clan_id, NEW.user_id, 'request_created', NEW.user_id,
      'Mengajukan bergabung ke clan.', jsonb_build_object('request_id', NEW.id, 'message', NEW.message), 'member');
  ELSIF TG_OP = 'UPDATE' AND OLD.status = 'pending' AND NEW.status IN ('approved', 'rejected') THEN
    INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata, category)
    VALUES (NEW.clan_id, NEW.decided_by,
      CASE WHEN NEW.status = 'approved' THEN 'request_approved' ELSE 'request_rejected' END,
      NEW.user_id,
      CASE WHEN NEW.status = 'approved' THEN 'Menerima permintaan bergabung.' ELSE 'Menolak permintaan bergabung.' END,
      jsonb_build_object('request_id', NEW.id), 'member');
  END IF;
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS trg_clan_activity_request ON public.clan_join_requests;
CREATE TRIGGER trg_clan_activity_request
AFTER INSERT OR UPDATE OF status ON public.clan_join_requests
FOR EACH ROW EXECUTE FUNCTION public.kyora_clan_trg_activity_request();

-- Kick: tambah log DIKELUARKAN dengan aktor pengurus.
CREATE OR REPLACE FUNCTION public.kyora_clan_kick(
  p_actor TEXT,
  p_clan_id UUID,
  p_target_id TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_actor_role TEXT;
  v_target_role TEXT;
  v_actor_rank INTEGER;
  v_target_rank INTEGER;
BEGIN
  IF p_actor = p_target_id THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Tidak bisa mengeluarkan diri sendiri.');
  END IF;
  PERFORM 1 FROM public.clans WHERE id = p_clan_id AND status = 'active' FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;
  SELECT m.role, r.rank INTO v_actor_role, v_actor_rank
  FROM public.clan_members m JOIN public.clan_roles r ON r.role = m.role
  WHERE m.clan_id = p_clan_id AND m.user_id = p_actor;
  IF v_actor_role IS NULL OR NOT public.kyora_clan_has_perm(v_actor_role, 'kick_member') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin mengeluarkan anggota.');
  END IF;
  SELECT m.role, r.rank INTO v_target_role, v_target_rank
  FROM public.clan_members m JOIN public.clan_roles r ON r.role = m.role
  WHERE m.clan_id = p_clan_id AND m.user_id = p_target_id FOR UPDATE;
  IF v_target_role IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Anggota tidak ditemukan di clan ini.');
  END IF;
  IF v_actor_rank <= v_target_rank THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Tidak bisa mengeluarkan anggota dengan role setara atau lebih tinggi.');
  END IF;
  INSERT INTO public.clan_leave_log (user_id, left_at) VALUES (p_target_id, now())
    ON CONFLICT (user_id) DO UPDATE SET left_at = now();
  DELETE FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_target_id;
  INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata, category)
  VALUES (p_clan_id, p_actor, 'member_kicked', p_target_id,
    'Dikeluarkan dari clan oleh pengurus.', jsonb_build_object('role', v_target_role), 'member');
  RETURN jsonb_build_object('ok', true, 'kicked_user_id', p_target_id);
END;
$$;

-- ------------------------------------------------------------- identitas RPC ----
CREATE OR REPLACE FUNCTION public.kyora_clan_identity_check(
  p_clan_id UUID DEFAULT NULL,
  p_name TEXT DEFAULT NULL,
  p_tag TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_name TEXT := nullif(btrim(coalesce(p_name, '')), '');
  v_tag TEXT := upper(nullif(btrim(coalesce(p_tag, '')), ''));
  v_name_ok BOOLEAN := true;
  v_tag_ok BOOLEAN := true;
  v_name_reason TEXT := NULL;
  v_tag_reason TEXT := NULL;
BEGIN
  IF v_name IS NOT NULL THEN
    IF char_length(v_name) < 3 OR char_length(v_name) > 24 OR v_name !~ '^[A-Za-z0-9 _.-]+$' THEN
      v_name_ok := false; v_name_reason := 'Nama clan harus 3–24 karakter huruf/angka/spasi/titik/strip.';
    ELSIF EXISTS (SELECT 1 FROM public.clans WHERE status = 'active' AND id IS DISTINCT FROM p_clan_id AND lower(btrim(name)) = lower(v_name)) THEN
      v_name_ok := false; v_name_reason := 'Nama clan sudah dipakai.';
    END IF;
  END IF;
  IF v_tag IS NOT NULL THEN
    IF v_tag !~ '^[A-Za-z0-9]{2,5}$' THEN
      v_tag_ok := false; v_tag_reason := 'Tag clan harus 2–5 karakter huruf atau angka.';
    ELSIF EXISTS (SELECT 1 FROM public.clans WHERE status = 'active' AND id IS DISTINCT FROM p_clan_id AND upper(tag) = v_tag) THEN
      v_tag_ok := false; v_tag_reason := 'Tag clan sudah dipakai.';
    END IF;
  END IF;
  RETURN jsonb_build_object('ok', true, 'name_available', v_name_ok, 'tag_available', v_tag_ok,
    'name_reason', v_name_reason, 'tag_reason', v_tag_reason);
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_change_identity(
  p_actor TEXT,
  p_clan_id UUID,
  p_name TEXT DEFAULT NULL,
  p_tag TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_clan public.clans%ROWTYPE;
  v_role TEXT;
  v_name TEXT := nullif(btrim(coalesce(p_name, '')), '');
  v_tag TEXT := upper(nullif(btrim(coalesce(p_tag, '')), ''));
  v_new_name TEXT;
  v_new_tag TEXT;
  v_cost_name CONSTANT BIGINT := 500;
  v_cost_tag CONSTANT BIGINT := 300;
  v_total_cost BIGINT := 0;
  v_wallet public.clan_wallets%ROWTYPE;
  v_sisa_detik INTEGER;
  v_balance_after BIGINT;
BEGIN
  SELECT * INTO v_clan FROM public.clans WHERE id = p_clan_id AND status = 'active' FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;
  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL OR NOT public.kyora_clan_has_perm(v_role, 'edit_clan') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin mengubah identitas clan.');
  END IF;

  IF v_name IS NOT NULL THEN
    IF v_name = v_clan.name THEN v_name := NULL;
    ELSIF char_length(v_name) < 3 OR char_length(v_name) > 24 OR v_name !~ '^[A-Za-z0-9 _.-]+$' THEN
      RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Nama clan harus 3–24 karakter huruf/angka/spasi/titik/strip.');
    END IF;
  END IF;
  IF v_tag IS NOT NULL THEN
    IF v_tag = upper(v_clan.tag) THEN v_tag := NULL;
    ELSIF v_tag !~ '^[A-Za-z0-9]{2,5}$' THEN
      RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Tag clan harus 2–5 karakter huruf atau angka.');
    END IF;
  END IF;
  IF v_name IS NULL AND v_tag IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Tidak ada perubahan identitas.');
  END IF;

  IF v_name IS NOT NULL AND v_clan.name_changed_at IS NOT NULL AND v_clan.name_changed_at + interval '30 days' > now() THEN
    v_sisa_detik := ceil(extract(epoch FROM (v_clan.name_changed_at + interval '30 days' - now())))::INTEGER;
    RETURN jsonb_build_object('ok', false, 'status', 429,
      'error', format('Nama clan hanya bisa diganti setiap 30 hari. Sisa %s hari.', ceil(v_sisa_detik / 86400.0)::INTEGER));
  END IF;
  IF v_tag IS NOT NULL AND v_clan.tag_changed_at IS NOT NULL AND v_clan.tag_changed_at + interval '30 days' > now() THEN
    v_sisa_detik := ceil(extract(epoch FROM (v_clan.tag_changed_at + interval '30 days' - now())))::INTEGER;
    RETURN jsonb_build_object('ok', false, 'status', 429,
      'error', format('Tag clan hanya bisa diganti setiap 30 hari. Sisa %s hari.', ceil(v_sisa_detik / 86400.0)::INTEGER));
  END IF;

  IF v_name IS NOT NULL AND EXISTS (SELECT 1 FROM public.clans WHERE status='active' AND id <> p_clan_id AND lower(btrim(name)) = lower(v_name)) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Nama clan sudah dipakai.');
  END IF;
  IF v_tag IS NOT NULL AND EXISTS (SELECT 1 FROM public.clans WHERE status='active' AND id <> p_clan_id AND upper(tag) = v_tag) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Tag clan sudah dipakai.');
  END IF;

  IF v_name IS NOT NULL THEN v_total_cost := v_total_cost + v_cost_name; END IF;
  IF v_tag IS NOT NULL THEN v_total_cost := v_total_cost + v_cost_tag; END IF;

  INSERT INTO public.clan_wallets (clan_id) VALUES (p_clan_id) ON CONFLICT DO NOTHING;
  SELECT * INTO v_wallet FROM public.clan_wallets WHERE clan_id = p_clan_id FOR UPDATE;
  IF v_wallet.balance < v_total_cost THEN
    RETURN jsonb_build_object('ok', false, 'status', 409,
      'error', format('Saldo kas clan tidak mencukupi. Butuh %s Kyrstal.', v_total_cost));
  END IF;

  UPDATE public.clan_wallets
  SET balance = v_wallet.balance - v_total_cost,
      total_out = v_wallet.total_out + v_total_cost,
      updated_at = now()
  WHERE clan_id = p_clan_id;
  v_balance_after := v_wallet.balance - v_total_cost;

  INSERT INTO public.clan_wallet_ledger (
    clan_id, tx_type, amount, actor_id, balance_before, balance_after, note
  ) VALUES (
    p_clan_id, 'identity_change', v_total_cost, p_actor,
    v_wallet.balance, v_balance_after,
    concat_ws(' + ', CASE WHEN v_name IS NOT NULL THEN 'Ganti nama' END, CASE WHEN v_tag IS NOT NULL THEN 'Ganti tag' END)
  );

  v_new_name := coalesce(v_name, v_clan.name);
  v_new_tag := coalesce(v_tag, v_clan.tag);

  UPDATE public.clans SET
    name = v_new_name,
    tag = v_new_tag,
    name_changed_at = CASE WHEN v_name IS NOT NULL THEN now() ELSE name_changed_at END,
    tag_changed_at = CASE WHEN v_tag IS NOT NULL THEN now() ELSE tag_changed_at END,
    name_review_status = CASE WHEN v_name IS NOT NULL THEN 'pending' ELSE name_review_status END,
    tag_review_status = CASE WHEN v_tag IS NOT NULL THEN 'pending' ELSE tag_review_status END,
    updated_at = now()
  WHERE id = p_clan_id;

  IF v_name IS NOT NULL THEN
    INSERT INTO public.clan_identity_reviews (clan_id, actor_id, kind, old_value, new_value, cost_kyrstal)
    VALUES (p_clan_id, p_actor, 'name', v_clan.name, v_name, v_cost_name);
    INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata, category)
    VALUES (p_clan_id, p_actor, 'identity_changed', p_clan_id,
      format('Mengganti nama clan menjadi %s.', v_name),
      jsonb_build_object('old_name', v_clan.name, 'new_name', v_name), 'pengaturan');
  END IF;
  IF v_tag IS NOT NULL THEN
    INSERT INTO public.clan_identity_reviews (clan_id, actor_id, kind, old_value, new_value, cost_kyrstal)
    VALUES (p_clan_id, p_actor, 'tag', v_clan.tag, v_tag, v_cost_tag);
    INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata, category)
    VALUES (p_clan_id, p_actor, 'tag_changed', p_clan_id,
      format('Mengganti tag clan menjadi %s.', v_tag),
      jsonb_build_object('old_tag', v_clan.tag, 'new_tag', v_tag), 'pengaturan');
  END IF;

  RETURN jsonb_build_object(
    'ok', true, 'clan_id', p_clan_id, 'name', v_new_name, 'tag', v_new_tag,
    'cost_total', v_total_cost, 'balance_after', v_balance_after,
    'name_review_status', CASE WHEN v_name IS NOT NULL THEN 'pending' ELSE v_clan.name_review_status END,
    'tag_review_status', CASE WHEN v_tag IS NOT NULL THEN 'pending' ELSE v_clan.tag_review_status END
  );
EXCEPTION
  WHEN unique_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Nama atau tag clan sudah dipakai.');
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_review_identity(
  p_actor TEXT,
  p_review_id UUID,
  p_approve BOOLEAN
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_is_admin BOOLEAN;
  v_rev public.clan_identity_reviews%ROWTYPE;
  v_status TEXT := CASE WHEN p_approve THEN 'approved' ELSE 'rejected' END;
BEGIN
  SELECT (role = 'admin' OR coalesce(is_developer, false)) INTO v_is_admin FROM public.users WHERE id = p_actor;
  IF coalesce(v_is_admin, false) IS NOT TRUE THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Hanya admin yang bisa meninjau identitas clan.');
  END IF;
  SELECT * INTO v_rev FROM public.clan_identity_reviews WHERE id = p_review_id FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Antrian review tidak ditemukan.');
  END IF;
  IF v_rev.status <> 'pending' THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Review ini sudah diproses.');
  END IF;
  UPDATE public.clan_identity_reviews
  SET status = v_status, reviewed_by = p_actor, reviewed_at = now()
  WHERE id = p_review_id;
  IF v_rev.kind = 'name' THEN
    UPDATE public.clans SET name_review_status = v_status, updated_at = now() WHERE id = v_rev.clan_id;
  ELSE
    UPDATE public.clans SET tag_review_status = v_status, updated_at = now() WHERE id = v_rev.clan_id;
  END IF;
  RETURN jsonb_build_object('ok', true, 'review_id', p_review_id, 'status', v_status);
END;
$$;

-- -------------------------------------------------------------- bulletin RPC ----
CREATE OR REPLACE FUNCTION public.kyora_clan_set_bulletin(
  p_actor TEXT,
  p_clan_id UUID,
  p_text TEXT,
  p_pinned BOOLEAN DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_role TEXT;
  v_text TEXT := btrim(coalesce(p_text, ''));
BEGIN
  IF char_length(v_text) > 1000 THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Papan pengumuman maksimal 1000 karakter.');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.clans WHERE id = p_clan_id AND status = 'active') THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;
  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL OR NOT public.kyora_clan_has_perm(v_role, 'post_announcement') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Hanya Officer ke atas yang bisa mengubah papan pengumuman.');
  END IF;
  UPDATE public.clans SET
    bulletin_text = v_text,
    bulletin_pinned = coalesce(p_pinned, bulletin_pinned),
    bulletin_updated_by = p_actor,
    bulletin_updated_at = now(),
    updated_at = now()
  WHERE id = p_clan_id;
  INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata, category)
  VALUES (p_clan_id, p_actor, 'bulletin_updated', p_clan_id,
    CASE WHEN v_text = '' THEN 'Mengosongkan papan pengumuman.' ELSE 'Memperbarui papan pengumuman clan.' END,
    jsonb_build_object('pinned', coalesce(p_pinned, false)), 'pengaturan');
  RETURN jsonb_build_object('ok', true, 'bulletin_text', v_text,
    'bulletin_pinned', (SELECT bulletin_pinned FROM public.clans WHERE id = p_clan_id));
END;
$$;

-- -------------------------------------------------------------------- RLS ----
ALTER TABLE public.clan_identity_reviews ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.clan_identity_reviews FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_identity_reviews TO service_role;

REVOKE ALL ON FUNCTION public.kyora_clan_identity_check(UUID, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_change_identity(TEXT, UUID, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_review_identity(TEXT, UUID, BOOLEAN) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_set_bulletin(TEXT, UUID, TEXT, BOOLEAN) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_identity_check(UUID, TEXT, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_change_identity(TEXT, UUID, TEXT, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_review_identity(TEXT, UUID, BOOLEAN) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_set_bulletin(TEXT, UUID, TEXT, BOOLEAN) TO service_role;

NOTIFY pgrst, 'reload schema';


-- === 20270103_kyora_clan_hall.sql ===
-- Kyora · Clan · Fase 5: Clan Hall (nobar) — state room, penonton, chat ringkas, sinkron via polling.
-- Catatan audit: backend Kyora belum punya WebSocket/SSE; pola realtime yang ada adalah polling
-- (chat global/clan). Karena itu state room disimpan di server dan klien melakukan polling.
-- Aman dijalankan berulang. Tidak ada DROP/TRUNCATE/DELETE data pengguna.
SELECT pg_advisory_xact_lock(20270103);

CREATE TABLE IF NOT EXISTS public.clan_hall_rooms (
  clan_id          UUID PRIMARY KEY REFERENCES public.clans(id) ON DELETE CASCADE,
  anime_slug       TEXT NOT NULL DEFAULT '' CHECK (char_length(anime_slug) <= 200),
  anime_title      TEXT NOT NULL DEFAULT '' CHECK (char_length(anime_title) <= 200),
  episode_slug     TEXT NOT NULL DEFAULT '' CHECK (char_length(episode_slug) <= 200),
  episode_title    TEXT NOT NULL DEFAULT '' CHECK (char_length(episode_title) <= 200),
  position_seconds DOUBLE PRECISION NOT NULL DEFAULT 0 CHECK (position_seconds >= 0 AND position_seconds <= 86400),
  is_playing       BOOLEAN NOT NULL DEFAULT false,
  host_id          TEXT REFERENCES public.users(id) ON DELETE SET NULL ON UPDATE CASCADE,
  updated_by       TEXT REFERENCES public.users(id) ON DELETE SET NULL ON UPDATE CASCADE,
  updated_at       TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.clan_hall_viewers (
  clan_id      UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  user_id      TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  last_seen_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (clan_id, user_id)
);
CREATE INDEX IF NOT EXISTS clan_hall_viewers_clan_idx
  ON public.clan_hall_viewers (clan_id, last_seen_at DESC);

CREATE TABLE IF NOT EXISTS public.clan_hall_messages (
  id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  clan_id    UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  user_id    TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  body       TEXT NOT NULL CHECK (char_length(btrim(body)) BETWEEN 1 AND 300),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS clan_hall_messages_clan_idx
  ON public.clan_hall_messages (clan_id, created_at DESC, id DESC);

-- ------------------------------------------------------------- update state room ----
CREATE OR REPLACE FUNCTION public.kyora_clan_hall_update(
  p_actor TEXT,
  p_clan_id UUID,
  p_anime_slug TEXT DEFAULT '',
  p_anime_title TEXT DEFAULT '',
  p_episode_slug TEXT DEFAULT '',
  p_episode_title TEXT DEFAULT '',
  p_position_seconds DOUBLE PRECISION DEFAULT 0,
  p_is_playing BOOLEAN DEFAULT false
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_role TEXT;
  v_room public.clan_hall_rooms%ROWTYPE;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.clans WHERE id = p_clan_id AND status = 'active') THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;
  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Hanya anggota clan yang bisa mengatur Clan Hall.');
  END IF;
  IF v_role NOT IN ('leader', 'vice') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Hanya Leader atau Vice yang menjadi host Clan Hall.');
  END IF;
  IF coalesce(p_position_seconds, 0) < 0 OR coalesce(p_position_seconds, 0) > 86400 THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Posisi pemutaran tidak valid.');
  END IF;
  IF char_length(coalesce(p_anime_slug, '')) > 200 OR char_length(coalesce(p_episode_slug, '')) > 200
     OR char_length(coalesce(p_anime_title, '')) > 200 OR char_length(coalesce(p_episode_title, '')) > 200 THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Judul tontonan terlalu panjang.');
  END IF;

  INSERT INTO public.clan_hall_rooms (
    clan_id, anime_slug, anime_title, episode_slug, episode_title,
    position_seconds, is_playing, host_id, updated_by, updated_at
  ) VALUES (
    p_clan_id, coalesce(p_anime_slug, ''), coalesce(p_anime_title, ''),
    coalesce(p_episode_slug, ''), coalesce(p_episode_title, ''),
    coalesce(p_position_seconds, 0), coalesce(p_is_playing, false), p_actor, p_actor, now()
  )
  ON CONFLICT (clan_id) DO UPDATE SET
    anime_slug = EXCLUDED.anime_slug,
    anime_title = EXCLUDED.anime_title,
    episode_slug = EXCLUDED.episode_slug,
    episode_title = EXCLUDED.episode_title,
    position_seconds = EXCLUDED.position_seconds,
    is_playing = EXCLUDED.is_playing,
    host_id = p_actor,
    updated_by = p_actor,
    updated_at = now()
  RETURNING * INTO v_room;

  RETURN jsonb_build_object('ok', true, 'room', row_to_json(v_room)::jsonb);
END;
$$;

-- ------------------------------------------------------------------- heartbeat ----
CREATE OR REPLACE FUNCTION public.kyora_clan_hall_heartbeat(
  p_actor TEXT,
  p_clan_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.clans WHERE id = p_clan_id AND status = 'active') THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Hanya anggota clan yang bisa masuk Clan Hall.');
  END IF;
  INSERT INTO public.clan_hall_viewers (clan_id, user_id, last_seen_at)
  VALUES (p_clan_id, p_actor, now())
  ON CONFLICT (clan_id, user_id) DO UPDATE SET last_seen_at = now();
  RETURN jsonb_build_object('ok', true);
END;
$$;

-- ---------------------------------------------------------------- chat ringkas ----
CREATE OR REPLACE FUNCTION public.kyora_clan_hall_chat_send(
  p_actor TEXT,
  p_clan_id UUID,
  p_body TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_body TEXT := btrim(coalesce(p_body, ''));
  v_last TIMESTAMPTZ;
  v_id UUID;
  v_created TIMESTAMPTZ;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.clans WHERE id = p_clan_id AND status = 'active') THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Hanya anggota clan yang bisa mengirim chat Hall.');
  END IF;
  IF char_length(v_body) < 1 OR char_length(v_body) > 300 THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Pesan Hall harus 1–300 karakter.');
  END IF;
  SELECT max(created_at) INTO v_last FROM public.clan_hall_messages WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_last IS NOT NULL AND v_last > now() - interval '1 second' THEN
    RETURN jsonb_build_object('ok', false, 'status', 429, 'error', 'Sabar ya — tunggu sebentar sebelum mengirim pesan Hall lagi.');
  END IF;
  INSERT INTO public.clan_hall_messages (clan_id, user_id, body)
  VALUES (p_clan_id, p_actor, v_body)
  RETURNING id, created_at INTO v_id, v_created;
  RETURN jsonb_build_object('ok', true, 'id', v_id, 'body', v_body, 'created_at', v_created);
END;
$$;

-- -------------------------------------------------------------------- RLS ----
ALTER TABLE public.clan_hall_rooms    ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_hall_viewers  ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_hall_messages ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.clan_hall_rooms    FROM anon, authenticated;
REVOKE ALL ON public.clan_hall_viewers  FROM anon, authenticated;
REVOKE ALL ON public.clan_hall_messages FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_hall_rooms    TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_hall_viewers  TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_hall_messages TO service_role;

REVOKE ALL ON FUNCTION public.kyora_clan_hall_update(TEXT, UUID, TEXT, TEXT, TEXT, TEXT, DOUBLE PRECISION, BOOLEAN) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_hall_heartbeat(TEXT, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_hall_chat_send(TEXT, UUID, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_hall_update(TEXT, UUID, TEXT, TEXT, TEXT, TEXT, DOUBLE PRECISION, BOOLEAN) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_hall_heartbeat(TEXT, UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_hall_chat_send(TEXT, UUID, TEXT) TO service_role;

NOTIFY pgrst, 'reload schema';
-- ============================================================================================
-- === 20270104_kyora_premium_wibuku.sql ===
-- ============================================================================================
-- ============================================================================================
--  Kyora — selaraskan paket & limit Premium dengan Wibuku
-- ============================================================================================
--  Hasil riset halaman https://premium.wibuku.app (16 Des 2026):
--    • Paket: 1 Bulan/30 hari Rp12.000, 3 Bulan/90 hari Rp30.000, 6 Bulan/180 hari Rp55.000,
--      12 Bulan/360 hari Rp99.000, 60 Bulan/1800 hari Rp475.000, 120 Bulan/3600 hari Rp900.000,
--      240 Bulan/7200 hari Rp1.700.000, 360 Bulan/10800 hari Rp2.600.000.
--    • Ulasan Play Store (11 Nov 2026) menyebut klaim Premium di komentar dibatasi 7 hari.
--  Karena itu bawaan limit gift/klaim diselaraskan: jendela 7 hari, klaim/gift maks 7 hari,
--  sisa Premium maksimum untuk menerima klaim/gift 30 hari (paket 1 Bulan), reset jam 06.00 WIB.
--  Aman dijalankan berulang (idempoten). Hanya menyentuh setelan & tabel konfigurasi paket.
-- ============================================================================================

SELECT pg_advisory_xact_lock(20270104);

INSERT INTO public.app_settings (key, value, updated_at)
VALUES (
  'gift_limits',
  jsonb_build_object(
    'jendela_gift_hari', 7,
    'pribadi_hari', 7,
    'gift_maks_hari_chat_global', 7,
    'gift_maks_hari_komentar', 7,
    'klaim_hari', 7,
    'premium_maks_hari', 30,
    'reset_jam', 6
  ),
  now()
)
ON CONFLICT (key) DO UPDATE
SET value = jsonb_build_object(
      'jendela_gift_hari', 7,
      'pribadi_hari', 7,
      'gift_maks_hari_chat_global', 7,
      'gift_maks_hari_komentar', 7,
      'klaim_hari', 7,
      'premium_maks_hari', 30,
      'reset_jam', 6
    ),
    updated_at = now();

CREATE TABLE IF NOT EXISTS public.packages (
    id             TEXT PRIMARY KEY,
    name           TEXT NOT NULL,
    price          INTEGER NOT NULL CHECK (price > 0),
    duration_days  INTEGER NOT NULL CHECK (duration_days > 0),
    duration_label TEXT NOT NULL DEFAULT '',
    active         BOOLEAN NOT NULL DEFAULT true,
    sort_order     INTEGER NOT NULL DEFAULT 0,
    updated_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.packages ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.packages FROM anon, authenticated;

DELETE FROM public.packages
 WHERE id NOT IN ('1m', '3m', '6m', '12m', '60m', '120m', '240m', '360m');

INSERT INTO public.packages (id, name, price, duration_days, duration_label, sort_order, active)
VALUES
    ('1m',   '1 Bulan',   12000,   30,    '30 hari',    1, true),
    ('3m',   '3 Bulan',   30000,   90,    '90 hari',    2, true),
    ('6m',   '6 Bulan',   55000,   180,   '180 hari',   3, true),
    ('12m',  '12 Bulan',  99000,   360,   '360 hari',   4, true),
    ('60m',  '60 Bulan',  475000,  1800,  '1800 hari',  5, true),
    ('120m', '120 Bulan', 900000,  3600,  '3600 hari',  6, true),
    ('240m', '240 Bulan', 1700000, 7200,  '7200 hari',  7, true),
    ('360m', '360 Bulan', 2600000, 10800, '10800 hari', 8, true)
ON CONFLICT (id) DO UPDATE
SET name = EXCLUDED.name,
    price = EXCLUDED.price,
    duration_days = EXCLUDED.duration_days,
    duration_label = EXCLUDED.duration_label,
    sort_order = EXCLUDED.sort_order,
    active = true,
    updated_at = now();

NOTIFY pgrst, 'reload schema';

-- Verifikasi:
--   SELECT key, value FROM public.app_settings WHERE key = 'gift_limits';
--   SELECT id, name, price, duration_days FROM public.packages ORDER BY sort_order;


INSERT INTO kyora_infra.migrasi (nama) VALUES
    ('schema.sql'),
    ('20260926_kyora_v2.sql'),
    ('20260928_kyora_reply_push_pinned.sql'),
    ('20260929_kyora_avatar_owner.sql'),
    ('20261007_kyora_public_id.sql'),
    ('20261203_kyora_profile_background.sql'),
    ('20261203_kyora_background_media.sql'),
    ('20261203_kyora_background_transform.sql'),
    ('20261203_kyora_public_id_berurutan.sql'),
    ('20261203_kyora_staff_requests.sql'),
    ('20261206_kyora_saweria_donations.sql'),
    ('20261206_kyora_donation_link.sql'),
    ('20261206_kyora_user_xp.sql'),
    ('20261207_kyora_donation_setting.sql'),
    ('20261207_kyora_leader_rank.sql'),
    ('20261208_kyora_affinity.sql'),
    ('20261208_kyora_edit_pesan.sql'),
    ('20261208_kyora_schema_sync.sql'),
    ('20261006_kyora_skip_durasi.sql'),
    ('20261209_kyora_friendships.sql'),
    ('20261210_kyora_comment_likes.sql'),
    ('20261210_kyora_poll_votes.sql'),
    ('20261211_kyora_premium_trx.sql'),
    ('20261211_kyora_profile_cooldown.sql'),
    ('20261213_kyora_giveaway_rank.sql'),
    ('20261213_kyora_premium_tag_style.sql'),
    ('20261214_kyora_kyrstal.sql'),
    ('20261215_kyora_premium_pembayaran.sql'),
    ('20261216_kyora_selaras_vps.sql'),
    ('20261217_kyora_premium_manual.sql'),
    ('20261218_kyora_paket.sql'),
    ('20261219_kyora_media.sql'),
    ('20261220_kyora_media_hibrida.sql'),
    ('20261221_kyora_limit_gift.sql'),
    ('20261222_kyora_clan_fondasi.sql'),
    ('20261223_kyora_clan_tahap2.sql'),
    ('20261224_kyora_clan_tahap3.sql'),
    ('20261225_kyora_clan_tahap4.sql'),
    ('20261226_kyora_clan_tahap5.sql'),
    ('20261227_kyora_clan_peringkat.sql'),
    ('20261228_kyora_clan_min_level.sql'),
    ('20261229_kyora_clan_syarat_buat_cooldown.sql'),
    ('20261230_kyora_clan_kelola.sql'),
    ('20261231_kyora_clan_grade.sql'),
    ('20270101_kyora_clan_gacha.sql'),
    ('20270102_kyora_clan_identitas.sql'),
    ('20270103_kyora_clan_hall.sql'),
    ('20270104_kyora_premium_wibuku.sql'),
    ('20270108_kyora_clan_revisi.sql')
ON CONFLICT (nama) DO NOTHING;

NOTIFY pgrst, 'reload schema';

-- Verifikasi cepat:
--   SELECT count(*) FROM public.skema_terpasang;
--   SELECT nama FROM kyora_infra.migrasi ORDER BY nama;
--   SELECT id, name, price, duration_days FROM public.packages ORDER BY sort_order;

-- Kyora · Clan · perbaikan rumus peringkat (XP periode + aktivitas)
CREATE OR REPLACE FUNCTION public.kyora_clan_leaderboard(
  p_metric TEXT DEFAULT 'xp',
  p_period TEXT DEFAULT 'all',
  p_limit INTEGER DEFAULT 20,
  p_offset INTEGER DEFAULT 0
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_metric TEXT := CASE WHEN p_metric IN ('xp', 'level', 'activity') THEN p_metric ELSE 'xp' END;
  v_period TEXT := CASE WHEN p_period IN ('weekly', 'monthly', 'all') THEN p_period ELSE 'all' END;
  v_limit INTEGER := least(greatest(coalesce(p_limit, 20), 1), 50);
  v_offset INTEGER := greatest(coalesce(p_offset, 0), 0);
  v_since TIMESTAMPTZ := CASE
    WHEN v_period = 'weekly'  THEN now() - interval '7 days'
    WHEN v_period = 'monthly' THEN now() - interval '30 days'
    ELSE '-infinity'::timestamptz
  END;
  v_items JSONB;
  v_total INTEGER;
BEGIN
  SELECT count(*) INTO v_total FROM public.clans WHERE status = 'active';

  WITH skor AS (
    SELECT
      c.id AS clan_id,
      c.name,
      c.tag,
      c.logo_url,
      c.membership_type,
      coalesce(p.level, 1) AS level,
      coalesce(p.xp, 0) AS total_xp,
      (SELECT count(*) FROM public.clan_members m WHERE m.clan_id = c.id)::INTEGER AS member_count,
      CASE
        WHEN v_metric = 'level' THEN coalesce(p.level, 1)
        WHEN v_metric = 'xp' AND v_period = 'all' THEN coalesce(p.xp, 0)
        -- XP per periode = donasi (1 Kyrstal = 10 XP) + klaim harian.
        WHEN v_metric = 'xp' THEN
          coalesce((SELECT sum(l.amount * 10) FROM public.clan_wallet_ledger l
                    WHERE l.clan_id = c.id AND l.tx_type = 'donation' AND l.created_at >= v_since), 0)
          + coalesce((SELECT sum(d.reward_xp) FROM public.clan_daily_claims d
                    WHERE d.clan_id = c.id AND d.created_at >= v_since), 0)
        -- Aktivitas = jumlah donasi + jumlah klaim harian, sama artinya di semua periode.
        ELSE
          (SELECT count(*) FROM public.clan_wallet_ledger l
             WHERE l.clan_id = c.id AND l.tx_type = 'donation' AND l.created_at >= v_since)
          + (SELECT count(*) FROM public.clan_daily_claims d
             WHERE d.clan_id = c.id AND d.created_at >= v_since)
      END AS score
    FROM public.clans c
    LEFT JOIN public.clan_progression p ON p.clan_id = c.id
    WHERE c.status = 'active'
  ),
  ranked AS (
    SELECT
      row_number() OVER (ORDER BY score DESC, level DESC, total_xp DESC, clan_id ASC)::INTEGER AS rank,
      *
    FROM skor
  )
  SELECT coalesce(jsonb_agg(row_to_json(r)), '[]'::jsonb) INTO v_items
  FROM (
    SELECT * FROM ranked ORDER BY rank ASC LIMIT v_limit OFFSET v_offset
  ) r;

  RETURN jsonb_build_object(
    'ok', true,
    'metric', v_metric,
    'period', v_period,
    'total', v_total,
    'limit', v_limit,
    'offset', v_offset,
    'items', v_items
  );
END;
$$;


-- === 20270108_kyora_clan_revisi.sql ===
-- Kyora · Clan · Revisi: validasi syarat masuk di semua jalur, status suspend/hapus,
-- pengaturan ekonomi & gacha khusus admin, dan audit log tindakan administrator.
-- Aman dijalankan berulang. Tidak ada DROP/TRUNCATE/DELETE data pengguna.
SELECT pg_advisory_xact_lock(20270108);

-- ------------------------------------------------------- status clan & kolom moderasi ----
ALTER TABLE public.clans DROP CONSTRAINT IF EXISTS clans_status_check;
ALTER TABLE public.clans ADD CONSTRAINT clans_status_check
  CHECK (status IN ('active', 'suspended', 'disbanded', 'deleted'));

ALTER TABLE public.clans ADD COLUMN IF NOT EXISTS suspended_at TIMESTAMPTZ;
ALTER TABLE public.clans ADD COLUMN IF NOT EXISTS suspended_reason TEXT NOT NULL DEFAULT '';
ALTER TABLE public.clans ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ;
ALTER TABLE public.clans ADD COLUMN IF NOT EXISTS deleted_reason TEXT NOT NULL DEFAULT '';

-- ------------------------------------------------- pengaturan ekonomi & gacha admin ----
CREATE TABLE IF NOT EXISTS public.clan_admin_settings (
  id                  INTEGER PRIMARY KEY CHECK (id = 1),
  create_cost_kyrstal INTEGER NOT NULL DEFAULT 1000 CHECK (create_cost_kyrstal BETWEEN 0 AND 1000000),
  create_min_level    INTEGER NOT NULL DEFAULT 20 CHECK (create_min_level BETWEEN 1 AND 99999),
  daily_base_limit    INTEGER NOT NULL DEFAULT 100 CHECK (daily_base_limit BETWEEN 1 AND 100000),
  daily_grade_bonus   INTEGER NOT NULL DEFAULT 50 CHECK (daily_grade_bonus BETWEEN 0 AND 10000),
  gacha_cost_single   INTEGER NOT NULL DEFAULT 100 CHECK (gacha_cost_single BETWEEN 1 AND 1000000),
  gacha_cost_ten      INTEGER NOT NULL DEFAULT 900 CHECK (gacha_cost_ten BETWEEN 1 AND 10000000),
  pity_legendary      INTEGER NOT NULL DEFAULT 50 CHECK (pity_legendary BETWEEN 1 AND 1000),
  pity_mythic         INTEGER NOT NULL DEFAULT 100 CHECK (pity_mythic BETWEEN 1 AND 1000),
  updated_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
  CHECK (pity_mythic >= pity_legendary)
);
INSERT INTO public.clan_admin_settings (id) VALUES (1) ON CONFLICT (id) DO NOTHING;

-- ------------------------------------------------------------------- audit log admin ----
CREATE TABLE IF NOT EXISTS public.clan_admin_audit (
  id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  actor      TEXT NOT NULL DEFAULT 'panel',
  action     TEXT NOT NULL,
  clan_id    UUID REFERENCES public.clans(id) ON DELETE SET NULL,
  clan_name  TEXT NOT NULL DEFAULT '',
  reason     TEXT NOT NULL DEFAULT '',
  metadata   JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS clan_admin_audit_created_idx
  ON public.clan_admin_audit (created_at DESC, id DESC);
CREATE INDEX IF NOT EXISTS clan_admin_audit_clan_idx
  ON public.clan_admin_audit (clan_id, created_at DESC);

-- ------------------------------------------- fungsi ekonomi membaca pengaturan admin ----
CREATE OR REPLACE FUNCTION public.kyora_clan_daily_limit(p_grade INTEGER)
RETURNS BIGINT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT coalesce((SELECT daily_base_limit FROM public.clan_admin_settings WHERE id = 1), 100)::BIGINT
       + coalesce((SELECT daily_grade_bonus FROM public.clan_admin_settings WHERE id = 1), 50)::BIGINT
         * greatest(coalesce(p_grade, 0), 0);
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_gacha_cost(p_count INTEGER)
RETURNS BIGINT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT CASE WHEN p_count = 10
    THEN coalesce((SELECT gacha_cost_ten FROM public.clan_admin_settings WHERE id = 1), 900)::BIGINT
    ELSE coalesce((SELECT gacha_cost_single FROM public.clan_admin_settings WHERE id = 1), 100)::BIGINT
  END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_gacha_rarity(p_roll DOUBLE PRECISION, p_pity_leg INTEGER, p_pity_myth INTEGER)
RETURNS TEXT
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_leg INTEGER := greatest(coalesce((SELECT pity_legendary FROM public.clan_admin_settings WHERE id = 1), 50), 1);
  v_myth INTEGER := greatest(coalesce((SELECT pity_mythic FROM public.clan_admin_settings WHERE id = 1), 100), 1);
BEGIN
  -- Pity: Mythic di pull ke-N, Legendary di pull ke-N (counter = pull sejak hit terakhir).
  IF coalesce(p_pity_myth, 0) >= v_myth - 1 THEN RETURN 'M'; END IF;
  IF coalesce(p_pity_leg, 0) >= v_leg - 1 THEN RETURN 'L'; END IF;
  IF p_roll < 0.60 THEN RETURN 'C';
  ELSIF p_roll < 0.85 THEN RETURN 'R';
  ELSIF p_roll < 0.95 THEN RETURN 'E';
  ELSIF p_roll < 0.99 THEN RETURN 'L';
  ELSE RETURN 'M';
  END IF;
END;
$$;

-- ------------------------------------------------ create clan membaca pengaturan admin ----
CREATE OR REPLACE FUNCTION public.kyora_clan_create(
  p_actor TEXT,
  p_name TEXT,
  p_tag TEXT,
  p_description TEXT DEFAULT '',
  p_logo_url TEXT DEFAULT '',
  p_banner_url TEXT DEFAULT '',
  p_membership_type TEXT DEFAULT 'public',
  p_max_members INTEGER DEFAULT 30
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_clan_id UUID;
  v_name TEXT := btrim(coalesce(p_name, ''));
  v_tag TEXT := upper(btrim(coalesce(p_tag, '')));
  v_saldo BIGINT;
  v_biaya BIGINT;
  v_level_min INTEGER;
BEGIN
  IF p_actor IS NULL OR btrim(p_actor) = '' THEN
    RETURN jsonb_build_object('ok', false, 'status', 401, 'error', 'Login Google diperlukan');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.users WHERE id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Akun pengguna tidak ditemukan.');
  END IF;

  IF EXISTS (SELECT 1 FROM public.clan_members WHERE user_id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Kamu sudah tergabung di sebuah clan.');
  END IF;

  IF public.kyora_clan_cooldown_sisa(p_actor) > 0 THEN
    RETURN jsonb_build_object('ok', false, 'status', 403,
      'error', 'Kamu baru keluar dari clan. Tunggu ' || public.kyora_clan_cooldown_teks(p_actor) || ' lagi sebelum bergabung/membuat clan.');
  END IF;

  IF EXISTS (SELECT 1 FROM public.clans WHERE status = 'active' AND lower(btrim(name)) = lower(v_name)) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Nama clan sudah dipakai.');
  END IF;

  IF EXISTS (SELECT 1 FROM public.clans WHERE status = 'active' AND upper(tag) = v_tag) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Tag clan sudah dipakai.');
  END IF;

  SELECT coalesce((SELECT create_cost_kyrstal FROM public.clan_admin_settings WHERE id = 1), 1000),
         coalesce((SELECT create_min_level FROM public.clan_admin_settings WHERE id = 1), 20)
    INTO v_biaya, v_level_min;

  IF public.kyora_user_level(p_actor) < v_level_min THEN
    RETURN jsonb_build_object('ok', false, 'status', 403,
      'error', 'Membuat clan butuh Level ' || v_level_min || '. Levelmu saat ini ' || public.kyora_user_level(p_actor) || '.');
  END IF;

  INSERT INTO public.user_kyrstal (user_id, saldo, total_didapat) VALUES (p_actor, 0, 0) ON CONFLICT DO NOTHING;
  SELECT saldo INTO v_saldo FROM public.user_kyrstal WHERE user_id = p_actor FOR UPDATE;
  IF coalesce(v_saldo, 0) < v_biaya THEN
    RETURN jsonb_build_object('ok', false, 'status', 409,
      'error', 'Membuat clan butuh ' || v_biaya || ' Kyrstal. Saldomu ' || coalesce(v_saldo, 0) || '.');
  END IF;
  IF v_biaya > 0 THEN
    UPDATE public.user_kyrstal SET saldo = saldo - v_biaya, updated_at = now() WHERE user_id = p_actor;
  END IF;

  INSERT INTO public.clans (
    name, tag, description, logo_url, banner_url, membership_type, max_members, created_by
  ) VALUES (
    v_name,
    v_tag,
    coalesce(p_description, ''),
    coalesce(p_logo_url, ''),
    coalesce(p_banner_url, ''),
    coalesce(p_membership_type, 'public'),
    coalesce(p_max_members, 30),
    p_actor
  )
  RETURNING id INTO v_clan_id;

  INSERT INTO public.clan_settings (clan_id) VALUES (v_clan_id);

  INSERT INTO public.clan_members (clan_id, user_id, role)
  VALUES (v_clan_id, p_actor, 'leader');

  RETURN jsonb_build_object('ok', true, 'clan_id', v_clan_id);
EXCEPTION
  WHEN unique_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Nama, tag, atau keanggotaan clan bentrok.');
  WHEN check_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Data clan tidak memenuhi batas validasi.');
END;
$$;

-- -------------------------------------- approve request: cek level minimal & cooldown ----
CREATE OR REPLACE FUNCTION public.kyora_clan_decide_request(
  p_actor TEXT,
  p_clan_id UUID,
  p_request_id UUID,
  p_approve BOOLEAN
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_clan public.clans%ROWTYPE;
  v_role TEXT;
  v_req public.clan_join_requests%ROWTYPE;
  v_count INTEGER;
BEGIN
  SELECT * INTO v_clan FROM public.clans WHERE id = p_clan_id FOR UPDATE;
  IF NOT FOUND OR v_clan.status <> 'active' THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL OR NOT public.kyora_clan_has_perm(v_role, 'review_requests') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin memproses permintaan bergabung.');
  END IF;

  SELECT * INTO v_req FROM public.clan_join_requests
  WHERE id = p_request_id AND clan_id = p_clan_id FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Permintaan bergabung tidak ditemukan.');
  END IF;

  IF v_req.status <> 'pending' THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Permintaan bergabung ini sudah diproses.');
  END IF;

  IF p_approve THEN
    IF EXISTS (SELECT 1 FROM public.clan_members WHERE user_id = v_req.user_id) THEN
      RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Pengguna tersebut sudah bergabung di clan lain.');
    END IF;

    IF coalesce(v_clan.min_level, 1) > public.kyora_user_level(v_req.user_id) THEN
      RETURN jsonb_build_object('ok', false, 'status', 409,
        'error', 'Calon anggota belum memenuhi syarat minimal Level ' || v_clan.min_level || '.');
    END IF;

    IF public.kyora_clan_cooldown_sisa(v_req.user_id) > 0 THEN
      RETURN jsonb_build_object('ok', false, 'status', 409,
        'error', 'Calon anggota masih dalam jeda 24 jam setelah keluar dari clan.');
    END IF;

    SELECT count(*) INTO v_count FROM public.clan_members WHERE clan_id = p_clan_id;
    IF v_count >= v_clan.max_members THEN
      RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Clan sudah penuh.');
    END IF;

    INSERT INTO public.clan_members (clan_id, user_id, role) VALUES (p_clan_id, v_req.user_id, 'member');
    UPDATE public.clan_join_requests
    SET status = 'approved', decided_by = p_actor, decided_at = now()
    WHERE id = p_request_id;

    UPDATE public.clan_join_requests
    SET status = 'cancelled', decided_at = now()
    WHERE user_id = v_req.user_id AND id <> p_request_id AND status = 'pending';

    UPDATE public.clan_invites
    SET status = 'cancelled', responded_at = now()
    WHERE invitee_id = v_req.user_id AND status = 'pending';

    RETURN jsonb_build_object('ok', true, 'status', 'approved', 'user_id', v_req.user_id);
  ELSE
    UPDATE public.clan_join_requests
    SET status = 'rejected', decided_by = p_actor, decided_at = now()
    WHERE id = p_request_id;

    RETURN jsonb_build_object('ok', true, 'status', 'rejected', 'user_id', v_req.user_id);
  END IF;
END;
$$;

-- --------------------------------------- terima undangan: cek level minimal clan ----
CREATE OR REPLACE FUNCTION public.kyora_clan_respond_invite(
  p_actor TEXT,
  p_invite_id UUID,
  p_accept BOOLEAN
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_inv public.clan_invites%ROWTYPE;
  v_clan public.clans%ROWTYPE;
  v_count INTEGER;
BEGIN
  SELECT * INTO v_inv FROM public.clan_invites WHERE id = p_invite_id FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Undangan tidak ditemukan.');
  END IF;

  IF v_inv.invitee_id <> p_actor THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Undangan ini bukan untuk kamu.');
  END IF;

  IF v_inv.status <> 'pending' THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Undangan ini sudah tidak berlaku.');
  END IF;

  IF v_inv.expires_at <= now() THEN
    UPDATE public.clan_invites SET status = 'expired', responded_at = now() WHERE id = p_invite_id;
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Undangan sudah kedaluwarsa.');
  END IF;

  IF NOT p_accept THEN
    UPDATE public.clan_invites SET status = 'declined', responded_at = now() WHERE id = p_invite_id;
    RETURN jsonb_build_object('ok', true, 'status', 'declined', 'clan_id', v_inv.clan_id);
  END IF;

  SELECT * INTO v_clan FROM public.clans WHERE id = v_inv.clan_id FOR UPDATE;
  IF NOT FOUND OR v_clan.status <> 'active' THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan sudah tidak aktif.');
  END IF;

  IF EXISTS (SELECT 1 FROM public.clan_members WHERE user_id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Kamu sudah tergabung di sebuah clan.');
  END IF;

  IF coalesce(v_clan.min_level, 1) > public.kyora_user_level(p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 403,
      'error', 'Syarat masuk: minimal Level ' || v_clan.min_level || '. Levelmu saat ini ' || public.kyora_user_level(p_actor) || '.');
  END IF;

  IF public.kyora_clan_cooldown_sisa(p_actor) > 0 THEN
    RETURN jsonb_build_object('ok', false, 'status', 403,
      'error', 'Kamu baru keluar dari clan. Tunggu ' || public.kyora_clan_cooldown_teks(p_actor) || ' lagi sebelum bergabung/membuat clan.');
  END IF;

  SELECT count(*) INTO v_count FROM public.clan_members WHERE clan_id = v_inv.clan_id;
  IF v_count >= v_clan.max_members THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Clan sudah penuh.');
  END IF;

  INSERT INTO public.clan_members (clan_id, user_id, role) VALUES (v_inv.clan_id, p_actor, 'member');
  UPDATE public.clan_invites SET status = 'accepted', responded_at = now() WHERE id = p_invite_id;

  UPDATE public.clan_join_requests
  SET status = 'cancelled', decided_at = now()
  WHERE user_id = p_actor AND status = 'pending';

  UPDATE public.clan_invites
  SET status = 'cancelled', responded_at = now()
  WHERE invitee_id = p_actor AND id <> p_invite_id AND status = 'pending';

  RETURN jsonb_build_object('ok', true, 'status', 'accepted', 'clan_id', v_inv.clan_id);
END;
$$;

-- ------------------------------------------------------------ statistik untuk panel ----
CREATE OR REPLACE FUNCTION public.kyora_clan_admin_stats()
RETURNS JSONB
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT jsonb_build_object(
    'total_clans', (SELECT count(*) FROM public.clans),
    'active_clans', (SELECT count(*) FROM public.clans WHERE status = 'active'),
    'suspended_clans', (SELECT count(*) FROM public.clans WHERE status = 'suspended'),
    'deleted_clans', (SELECT count(*) FROM public.clans WHERE status = 'deleted'),
    'total_members', (SELECT count(*) FROM public.clan_members),
    'total_wallet_balance', coalesce((SELECT sum(balance) FROM public.clan_wallets), 0),
    'total_donations', coalesce((SELECT sum(amount) FROM public.clan_wallet_ledger WHERE tx_type = 'donation'), 0),
    'total_gacha_pulls', coalesce((SELECT sum(total_pulls) FROM public.clan_gacha_pity), 0),
    'pending_requests', coalesce((SELECT count(*) FROM public.clan_join_requests WHERE status = 'pending'), 0)
  );
$$;

-- --------------------------------------------------------------- aksi admin clan ----
CREATE OR REPLACE FUNCTION public.kyora_clan_admin_action(
  p_actor TEXT,
  p_action TEXT,
  p_clan_id UUID,
  p_reason TEXT DEFAULT '',
  p_payload JSONB DEFAULT '{}'::jsonb
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_clan public.clans%ROWTYPE;
  v_actor TEXT := coalesce(nullif(btrim(coalesce(p_actor, '')), ''), 'panel');
  v_reason TEXT := btrim(coalesce(p_reason, ''));
  v_removed INTEGER := 0;
  v_action TEXT;
BEGIN
  IF p_action NOT IN ('suspend', 'activate', 'delete') THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Aksi admin clan tidak dikenal.');
  END IF;

  SELECT * INTO v_clan FROM public.clans WHERE id = p_clan_id FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  IF p_action = 'suspend' THEN
    IF v_clan.status <> 'active' THEN
      RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Hanya clan aktif yang bisa di-suspend.');
    END IF;
    IF v_reason = '' THEN
      RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Alasan suspend wajib diisi.');
    END IF;
    UPDATE public.clans
    SET status = 'suspended', suspended_at = now(), suspended_reason = v_reason, updated_at = now()
    WHERE id = p_clan_id;
    INSERT INTO public.clan_leave_log (user_id, left_at)
    SELECT user_id, now() FROM public.clan_members WHERE clan_id = p_clan_id
    ON CONFLICT (user_id) DO UPDATE SET left_at = now();
    DELETE FROM public.clan_members WHERE clan_id = p_clan_id;
    GET DIAGNOSTICS v_removed = ROW_COUNT;
    UPDATE public.clan_join_requests SET status = 'cancelled', decided_at = now()
    WHERE clan_id = p_clan_id AND status = 'pending';
    UPDATE public.clan_invites SET status = 'cancelled', responded_at = now()
    WHERE clan_id = p_clan_id AND status = 'pending';
    v_action := 'suspend_clan';
  ELSIF p_action = 'activate' THEN
    IF v_clan.status = 'deleted' THEN
      RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Clan yang sudah dihapus tidak bisa diaktifkan.');
    END IF;
    IF v_clan.status = 'active' THEN
      RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Clan sudah aktif.');
    END IF;
    UPDATE public.clans
    SET status = 'active', suspended_at = NULL, suspended_reason = '', updated_at = now()
    WHERE id = p_clan_id;
    v_action := 'activate_clan';
  ELSE
    IF v_clan.status = 'deleted' THEN
      RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Clan sudah dihapus.');
    END IF;
    IF v_reason = '' THEN
      RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Alasan hapus clan wajib diisi.');
    END IF;
    UPDATE public.clans
    SET status = 'deleted', deleted_at = now(), deleted_reason = v_reason,
        suspended_at = NULL, suspended_reason = '', updated_at = now()
    WHERE id = p_clan_id;
    INSERT INTO public.clan_leave_log (user_id, left_at)
    SELECT user_id, now() FROM public.clan_members WHERE clan_id = p_clan_id
    ON CONFLICT (user_id) DO UPDATE SET left_at = now();
    DELETE FROM public.clan_members WHERE clan_id = p_clan_id;
    GET DIAGNOSTICS v_removed = ROW_COUNT;
    UPDATE public.clan_join_requests SET status = 'cancelled', decided_at = now()
    WHERE clan_id = p_clan_id AND status = 'pending';
    UPDATE public.clan_invites SET status = 'cancelled', responded_at = now()
    WHERE clan_id = p_clan_id AND status = 'pending';
    v_action := 'delete_clan';
  END IF;

  INSERT INTO public.clan_admin_audit (actor, action, clan_id, clan_name, reason, metadata)
  VALUES (v_actor, v_action, p_clan_id, v_clan.name, v_reason,
    jsonb_build_object('previous_status', v_clan.status, 'members_removed', v_removed, 'payload', coalesce(p_payload, '{}'::jsonb)));

  RETURN jsonb_build_object('ok', true, 'clan_id', p_clan_id, 'status',
    CASE WHEN p_action = 'suspend' THEN 'suspended' WHEN p_action = 'delete' THEN 'deleted' ELSE 'active' END,
    'members_removed', v_removed);
END;
$$;

-- ----------------------------------------------------- pengaturan ekonomi & gacha ----
CREATE OR REPLACE FUNCTION public.kyora_clan_admin_update_settings(
  p_actor TEXT,
  p_settings JSONB
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_old public.clan_admin_settings%ROWTYPE;
  v_new public.clan_admin_settings%ROWTYPE;
  v_actor TEXT := coalesce(nullif(btrim(coalesce(p_actor, '')), ''), 'panel');
BEGIN
  IF p_settings IS NULL OR jsonb_typeof(p_settings) <> 'object' THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Data pengaturan tidak valid.');
  END IF;

  SELECT * INTO v_old FROM public.clan_admin_settings WHERE id = 1 FOR UPDATE;
  IF NOT FOUND THEN
    INSERT INTO public.clan_admin_settings (id) VALUES (1) ON CONFLICT DO NOTHING;
    SELECT * INTO v_old FROM public.clan_admin_settings WHERE id = 1 FOR UPDATE;
  END IF;

  BEGIN
    v_new := v_old;
    IF p_settings ? 'create_cost_kyrstal' THEN v_new.create_cost_kyrstal := (p_settings->>'create_cost_kyrstal')::INTEGER; END IF;
    IF p_settings ? 'create_min_level' THEN v_new.create_min_level := (p_settings->>'create_min_level')::INTEGER; END IF;
    IF p_settings ? 'daily_base_limit' THEN v_new.daily_base_limit := (p_settings->>'daily_base_limit')::INTEGER; END IF;
    IF p_settings ? 'daily_grade_bonus' THEN v_new.daily_grade_bonus := (p_settings->>'daily_grade_bonus')::INTEGER; END IF;
    IF p_settings ? 'gacha_cost_single' THEN v_new.gacha_cost_single := (p_settings->>'gacha_cost_single')::INTEGER; END IF;
    IF p_settings ? 'gacha_cost_ten' THEN v_new.gacha_cost_ten := (p_settings->>'gacha_cost_ten')::INTEGER; END IF;
    IF p_settings ? 'pity_legendary' THEN v_new.pity_legendary := (p_settings->>'pity_legendary')::INTEGER; END IF;
    IF p_settings ? 'pity_mythic' THEN v_new.pity_mythic := (p_settings->>'pity_mythic')::INTEGER; END IF;
  EXCEPTION WHEN invalid_text_representation OR numeric_value_out_of_range THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Nilai pengaturan harus berupa angka yang valid.');
  END;

  IF v_new.create_cost_kyrstal < 0 OR v_new.create_cost_kyrstal > 1000000
     OR v_new.create_min_level < 1 OR v_new.create_min_level > 99999
     OR v_new.daily_base_limit < 1 OR v_new.daily_base_limit > 100000
     OR v_new.daily_grade_bonus < 0 OR v_new.daily_grade_bonus > 10000
     OR v_new.gacha_cost_single < 1 OR v_new.gacha_cost_single > 1000000
     OR v_new.gacha_cost_ten < 1 OR v_new.gacha_cost_ten > 10000000
     OR v_new.pity_legendary < 1 OR v_new.pity_legendary > 1000
     OR v_new.pity_mythic < 1 OR v_new.pity_mythic > 1000
     OR v_new.pity_mythic < v_new.pity_legendary THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Nilai pengaturan di luar batas (pity Mythic harus >= pity Legendary).');
  END IF;

  UPDATE public.clan_admin_settings SET
    create_cost_kyrstal = v_new.create_cost_kyrstal,
    create_min_level = v_new.create_min_level,
    daily_base_limit = v_new.daily_base_limit,
    daily_grade_bonus = v_new.daily_grade_bonus,
    gacha_cost_single = v_new.gacha_cost_single,
    gacha_cost_ten = v_new.gacha_cost_ten,
    pity_legendary = v_new.pity_legendary,
    pity_mythic = v_new.pity_mythic,
    updated_at = now()
  WHERE id = 1;

  INSERT INTO public.clan_admin_audit (actor, action, clan_name, reason, metadata)
  VALUES (v_actor, 'update_settings', 'Pengaturan Global', 'Mengubah pengaturan ekonomi & gacha',
    jsonb_build_object(
      'old', jsonb_build_object(
        'create_cost_kyrstal', v_old.create_cost_kyrstal, 'create_min_level', v_old.create_min_level,
        'daily_base_limit', v_old.daily_base_limit, 'daily_grade_bonus', v_old.daily_grade_bonus,
        'gacha_cost_single', v_old.gacha_cost_single, 'gacha_cost_ten', v_old.gacha_cost_ten,
        'pity_legendary', v_old.pity_legendary, 'pity_mythic', v_old.pity_mythic),
      'new', jsonb_build_object(
        'create_cost_kyrstal', v_new.create_cost_kyrstal, 'create_min_level', v_new.create_min_level,
        'daily_base_limit', v_new.daily_base_limit, 'daily_grade_bonus', v_new.daily_grade_bonus,
        'gacha_cost_single', v_new.gacha_cost_single, 'gacha_cost_ten', v_new.gacha_cost_ten,
        'pity_legendary', v_new.pity_legendary, 'pity_mythic', v_new.pity_mythic)));

  RETURN jsonb_build_object('ok', true, 'settings', jsonb_build_object(
    'create_cost_kyrstal', v_new.create_cost_kyrstal,
    'create_min_level', v_new.create_min_level,
    'daily_base_limit', v_new.daily_base_limit,
    'daily_grade_bonus', v_new.daily_grade_bonus,
    'gacha_cost_single', v_new.gacha_cost_single,
    'gacha_cost_ten', v_new.gacha_cost_ten,
    'pity_legendary', v_new.pity_legendary,
    'pity_mythic', v_new.pity_mythic));
END;
$$;

-- ------------------------------------------------ peringkat period-aware (level & XP) ----
CREATE OR REPLACE FUNCTION public.kyora_clan_leaderboard(
  p_metric TEXT DEFAULT 'xp',
  p_period TEXT DEFAULT 'all',
  p_limit INTEGER DEFAULT 20,
  p_offset INTEGER DEFAULT 0
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_metric TEXT := CASE WHEN p_metric IN ('xp', 'level', 'activity') THEN p_metric ELSE 'xp' END;
  v_period TEXT := CASE WHEN p_period IN ('weekly', 'monthly', 'all') THEN p_period ELSE 'all' END;
  v_limit INTEGER := least(greatest(coalesce(p_limit, 20), 1), 50);
  v_offset INTEGER := greatest(coalesce(p_offset, 0), 0);
  v_since TIMESTAMPTZ := CASE
    WHEN v_period = 'weekly'  THEN now() - interval '7 days'
    WHEN v_period = 'monthly' THEN now() - interval '30 days'
    ELSE '-infinity'::timestamptz
  END;
  v_items JSONB;
  v_total INTEGER;
BEGIN
  SELECT count(*) INTO v_total FROM public.clans WHERE status = 'active';

  WITH skor AS (
    SELECT
      c.id AS clan_id,
      c.name,
      c.tag,
      c.logo_url,
      c.membership_type,
      coalesce(p.level, 1) AS level,
      coalesce(p.xp, 0) AS total_xp,
      (SELECT count(*) FROM public.clan_members m WHERE m.clan_id = c.id)::INTEGER AS member_count,
      per.period_xp,
      per.period_activity,
      CASE
        WHEN v_metric = 'level' AND v_period = 'all' THEN coalesce(p.level, 1)
        WHEN v_metric = 'level' THEN public.kyora_clan_level_for_xp(greatest(coalesce(p.xp, 0) - per.period_xp, 0))
        WHEN v_metric = 'xp' AND v_period = 'all' THEN coalesce(p.xp, 0)
        WHEN v_metric = 'xp' THEN per.period_xp
        ELSE per.period_activity
      END AS score
    FROM public.clans c
    LEFT JOIN public.clan_progression p ON p.clan_id = c.id
    CROSS JOIN LATERAL (
      SELECT
        coalesce((SELECT sum(l.amount * 10) FROM public.clan_wallet_ledger l
                  WHERE l.clan_id = c.id AND l.tx_type = 'donation' AND l.created_at >= v_since), 0)
        + coalesce((SELECT sum(d.reward_xp) FROM public.clan_daily_claims d
                  WHERE d.clan_id = c.id AND d.created_at >= v_since), 0) AS period_xp,
        (SELECT count(*) FROM public.clan_wallet_ledger l
           WHERE l.clan_id = c.id AND l.tx_type = 'donation' AND l.created_at >= v_since)
        + (SELECT count(*) FROM public.clan_daily_claims d
           WHERE d.clan_id = c.id AND d.created_at >= v_since) AS period_activity
    ) per
    WHERE c.status = 'active'
  ),
  ranked AS (
    SELECT
      row_number() OVER (ORDER BY score DESC, level DESC, total_xp DESC, clan_id ASC)::INTEGER AS rank,
      *
    FROM skor
  )
  SELECT coalesce(jsonb_agg(row_to_json(r)), '[]'::jsonb) INTO v_items
  FROM (
    SELECT * FROM ranked ORDER BY rank ASC LIMIT v_limit OFFSET v_offset
  ) r;

  RETURN jsonb_build_object(
    'ok', true,
    'metric', v_metric,
    'period', v_period,
    'total', v_total,
    'limit', v_limit,
    'offset', v_offset,
    'items', v_items
  );
END;
$$;

-- -------------------------------------------------------------------- RLS & grant ----
ALTER TABLE public.clan_admin_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_admin_audit ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.clan_admin_settings FROM anon, authenticated;
REVOKE ALL ON public.clan_admin_audit FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_admin_settings TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_admin_audit TO service_role;

REVOKE ALL ON FUNCTION public.kyora_clan_daily_limit(INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_gacha_cost(INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_gacha_rarity(DOUBLE PRECISION, INTEGER, INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_create(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_decide_request(TEXT, UUID, UUID, BOOLEAN) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_respond_invite(TEXT, UUID, BOOLEAN) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_admin_stats() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_admin_action(TEXT, TEXT, UUID, TEXT, JSONB) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_admin_update_settings(TEXT, JSONB) FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.kyora_clan_daily_limit(INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_gacha_cost(INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_gacha_rarity(DOUBLE PRECISION, INTEGER, INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_create(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_decide_request(TEXT, UUID, UUID, BOOLEAN) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_respond_invite(TEXT, UUID, BOOLEAN) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_admin_stats() TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_admin_action(TEXT, TEXT, UUID, TEXT, JSONB) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_admin_update_settings(TEXT, JSONB) TO service_role;

NOTIFY pgrst, 'reload schema';

-- === 20270109_kyora_clan_gacha_katalog.sql ===
-- Kyora · Clan · Katalog item gacha: bobot item, ikon, nama item tersimpan di riwayat,
-- dan pemilihan item berbobot per rarity. Pity Legendary 50 & Mythic 100 tetap.
-- Aman dijalankan berulang. Tidak ada DROP/TRUNCATE/DELETE data pengguna.
SELECT pg_advisory_xact_lock(20270109);

-- --------------------------------------------------- kolom katalog & riwayat ----
ALTER TABLE public.clan_gacha_items ADD COLUMN IF NOT EXISTS weight INTEGER NOT NULL DEFAULT 1;
ALTER TABLE public.clan_gacha_items ADD COLUMN IF NOT EXISTS icon TEXT NOT NULL DEFAULT '';
DO $$ BEGIN
  ALTER TABLE public.clan_gacha_items ADD CONSTRAINT clan_gacha_items_weight_check
    CHECK (weight BETWEEN 1 AND 1000);
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

ALTER TABLE public.clan_gacha_history ADD COLUMN IF NOT EXISTS item_name TEXT NOT NULL DEFAULT '';

UPDATE public.clan_gacha_items
SET icon = CASE kind WHEN 'warna' THEN 'warna' ELSE 'perisai' END
WHERE icon = '';

UPDATE public.clan_gacha_history h
SET item_name = i.name
FROM public.clan_gacha_items i
WHERE h.item_id = i.id AND h.item_name = '';

-- --------------------------------------------------- tambahan item katalog ----
INSERT INTO public.clan_gacha_items (id, kind, name, description, rarity, color_hex, symbol, icon, weight, is_active) VALUES
  ('emblem_c_4', 'emblem', 'Emblem Aurora Pucat', 'Emblem Umum untuk identitas clan.', 'C', '#94A3B8', 'perisai', 'perisai', 1, true),
  ('warna_c_4',  'warna',  'Warna Aurora Pucat',  'Warna Umum untuk identitas clan.',  'C', '#94A3B8', 'warna',   'warna',   1, true),
  ('emblem_r_4', 'emblem', 'Emblem Sinar Lembayung', 'Emblem Langka untuk identitas clan.', 'R', '#38BDF8', 'bintang', 'bintang', 1, true),
  ('warna_r_4',  'warna',  'Warna Sinar Lembayung',  'Warna Langka untuk identitas clan.',  'R', '#38BDF8', 'warna',   'warna',   1, true),
  ('emblem_e_4', 'emblem', 'Emblem Nebula Ungu', 'Emblem Epik untuk identitas clan.', 'E', '#A855F7', 'kristal', 'kristal', 1, true),
  ('warna_e_4',  'warna',  'Warna Nebula Ungu',  'Warna Epik untuk identitas clan.',  'E', '#A855F7', 'warna',   'warna',   1, true),
  ('emblem_l_3', 'emblem', 'Emblem Aurora Emas', 'Emblem Legendaris untuk identitas clan.', 'L', '#F5C451', 'mahkota', 'mahkota', 1, true),
  ('warna_l_3',  'warna',  'Warna Aurora Emas',  'Warna Legendaris untuk identitas clan.',  'L', '#F5C451', 'warna',   'warna',   1, true),
  ('emblem_m_2', 'emblem', 'Emblem Singularitas', 'Emblem Mythic untuk identitas clan.', 'M', '#F43F5E', 'mahkota', 'mahkota', 1, true),
  ('warna_m_2',  'warna',  'Warna Singularitas',  'Warna Mythic untuk identitas clan.',  'M', '#F43F5E', 'warna',   'warna',   1, true)
ON CONFLICT (id) DO NOTHING;

-- --------------------------------------------------- gacha pull berbobot ----
CREATE OR REPLACE FUNCTION public.kyora_clan_gacha_pull(
  p_actor TEXT,
  p_clan_id UUID,
  p_count INTEGER DEFAULT 1
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_role TEXT;
  v_count INTEGER := coalesce(p_count, 1);
  v_cost BIGINT;
  v_wallet public.clan_wallets%ROWTYPE;
  v_pity public.clan_gacha_pity%ROWTYPE;
  v_leg INTEGER;
  v_myth INTEGER;
  v_rarities TEXT[] := ARRAY[]::TEXT[];
  v_roll DOUBLE PRECISION;
  v_rarity TEXT;
  v_has_rare BOOLEAN := false;
  v_item public.clan_gacha_items%ROWTYPE;
  v_dup BOOLEAN;
  v_refund BIGINT;
  v_refund_total BIGINT := 0;
  v_results JSONB := '[]'::jsonb;
  v_guarantee BOOLEAN := false;
  v_i INTEGER;
  v_balance_after BIGINT;
BEGIN
  IF v_count NOT IN (1, 10) THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Jumlah pull harus 1 atau 10.');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.clans WHERE id = p_clan_id AND status = 'active') THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;
  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL OR v_role NOT IN ('leader', 'vice') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Hanya Leader atau Vice yang bisa membuka gacha clan.');
  END IF;

  v_cost := public.kyora_clan_gacha_cost(v_count);
  SELECT * INTO v_wallet FROM public.clan_wallets WHERE clan_id = p_clan_id FOR UPDATE;
  IF NOT FOUND OR v_wallet.balance < v_cost THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Saldo kas clan tidak mencukupi untuk gacha.');
  END IF;

  INSERT INTO public.clan_gacha_pity (clan_id) VALUES (p_clan_id) ON CONFLICT DO NOTHING;
  SELECT * INTO v_pity FROM public.clan_gacha_pity WHERE clan_id = p_clan_id FOR UPDATE;
  v_leg := v_pity.pulls_since_legendary;
  v_myth := v_pity.pulls_since_mythic;

  -- Tentukan rarity semua pull lebih dulu supaya jaminan 10x bisa diterapkan bersih.
  FOR v_i IN 1..v_count LOOP
    v_roll := random();
    v_rarity := public.kyora_clan_gacha_rarity(v_roll, v_leg, v_myth);
    v_rarities := array_append(v_rarities, v_rarity);
    IF v_rarity IN ('R','E','L','M') THEN v_has_rare := true; END IF;
    IF v_rarity = 'M' THEN v_leg := 0; v_myth := 0;
    ELSIF v_rarity = 'L' THEN v_leg := 0; v_myth := v_myth + 1;
    ELSE v_leg := v_leg + 1; v_myth := v_myth + 1; END IF;
  END LOOP;

  IF v_count = 10 THEN
    -- Jaminan 10x: minimal 1 Rare+ (ubah pull pertama jadi R bila semua Common).
    v_rarities := public.kyora_clan_gacha_guarantee(v_rarities);
    IF NOT v_has_rare THEN v_guarantee := true; END IF;
  END IF;

  UPDATE public.clan_wallets
  SET balance = v_wallet.balance - v_cost,
      total_out = v_wallet.total_out + v_cost,
      updated_at = now()
  WHERE clan_id = p_clan_id;
  v_balance_after := v_wallet.balance - v_cost;

  INSERT INTO public.clan_wallet_ledger (
    clan_id, tx_type, amount, actor_id, balance_before, balance_after, note
  ) VALUES (
    p_clan_id, 'gacha_pull', v_cost, p_actor, v_wallet.balance, v_balance_after,
    format('Gacha item %sx', v_count)
  );

  FOR v_i IN 1..v_count LOOP
    -- Pilih item aktif pada rarity terpilih dengan bobot (weight) masing-masing item.
    SELECT * INTO v_item FROM public.clan_gacha_items
    WHERE rarity = v_rarities[v_i] AND is_active = true
    ORDER BY pow(random(), 1.0 / greatest(coalesce(weight, 1), 1)) DESC
    LIMIT 1;
    IF NOT FOUND THEN
      SELECT * INTO v_item FROM public.clan_gacha_items WHERE is_active = true ORDER BY random() LIMIT 1;
    END IF;
    v_dup := EXISTS (SELECT 1 FROM public.clan_gacha_inventory WHERE clan_id = p_clan_id AND item_id = v_item.id);
    v_refund := 0;
    IF v_dup THEN
      v_refund := public.kyora_clan_gacha_refund(v_item.rarity);
      v_refund_total := v_refund_total + v_refund;
    ELSE
      INSERT INTO public.clan_gacha_inventory (clan_id, item_id) VALUES (p_clan_id, v_item.id);
    END IF;
    INSERT INTO public.clan_gacha_history (
      clan_id, actor_id, item_id, item_name, rarity, is_duplicate, refund_kyrstal, batch_size, batch_index
    ) VALUES (
      p_clan_id, p_actor, v_item.id, v_item.name, v_item.rarity, v_dup, v_refund, v_count, v_i
    );
    v_results := v_results || jsonb_build_array(jsonb_build_object(
      'item_id', v_item.id, 'name', v_item.name, 'kind', v_item.kind,
      'rarity', v_item.rarity, 'color_hex', v_item.color_hex, 'symbol', v_item.symbol,
      'icon', coalesce(nullif(v_item.icon, ''), CASE v_item.kind WHEN 'warna' THEN 'warna' ELSE 'perisai' END),
      'weight', coalesce(v_item.weight, 1),
      'is_duplicate', v_dup, 'refund_kyrstal', v_refund
    ));
  END LOOP;

  IF v_refund_total > 0 THEN
    UPDATE public.clan_wallets
    SET balance = balance + v_refund_total,
        total_in = total_in + v_refund_total,
        updated_at = now()
    WHERE clan_id = p_clan_id;
    INSERT INTO public.clan_wallet_ledger (
      clan_id, tx_type, amount, actor_id, balance_before, balance_after, note
    ) VALUES (
      p_clan_id, 'gacha_refund', v_refund_total, p_actor,
      v_balance_after, v_balance_after + v_refund_total, 'Refund duplikat gacha'
    );
    v_balance_after := v_balance_after + v_refund_total;
  END IF;

  UPDATE public.clan_gacha_pity
  SET pulls_since_legendary = v_leg,
      pulls_since_mythic = v_myth,
      total_pulls = total_pulls + v_count,
      updated_at = now()
  WHERE clan_id = p_clan_id;

  RETURN jsonb_build_object(
    'ok', true, 'count', v_count, 'cost', v_cost, 'results', v_results,
    'refund_total', v_refund_total, 'balance_after', v_balance_after,
    'guarantee_triggered', v_guarantee,
    'pity', jsonb_build_object(
      'pulls_since_legendary', v_leg,
      'pulls_since_mythic', v_myth,
      'total_pulls', v_pity.total_pulls + v_count
    )
  );
END;
$$;

REVOKE ALL ON FUNCTION public.kyora_clan_gacha_pull(TEXT, UUID, INTEGER) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_gacha_pull(TEXT, UUID, INTEGER) TO service_role;

NOTIFY pgrst, 'reload schema';


-- ------------------------------------------------------------------------------------------------
-- 20270110_kyora_clan_pengaturan_leader.sql
-- Pengaturan clan hanya dapat diubah oleh Ketua (leader).
-- ------------------------------------------------------------------------------------------------
SELECT pg_advisory_xact_lock(20270110);
DELETE FROM public.clan_role_permissions
WHERE role = 'vice'
  AND permission IN ('edit_clan', 'edit_settings');
INSERT INTO public.clan_role_permissions (role, permission) VALUES
  ('leader', 'edit_clan'),
  ('leader', 'edit_settings')
ON CONFLICT (role, permission) DO NOTHING;
INSERT INTO kyora_infra.migrasi(nama) VALUES ('20270110_kyora_clan_pengaturan_leader.sql') ON CONFLICT DO NOTHING;
NOTIFY pgrst, 'reload schema';
