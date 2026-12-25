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
