-- Fitur tag @username di Chat Global & Chat Clan.
--
-- `handle` = nama tag unik (huruf kecil, angka, titik, garis bawah; 3–20 karakter).
-- Semua akun lama BELUM punya handle (NULL) → harus mengatur ulang nama tag dulu; selama NULL
-- akun itu tidak bisa di-tag. Setelah diatur, handle baru boleh diganti lagi setelah 7 hari
-- (`handle_changed_at`, dicek server). Idempoten — aman dijalankan berulang.
SELECT pg_advisory_xact_lock(20270208);

ALTER TABLE public.users ADD COLUMN IF NOT EXISTS handle            TEXT;
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS handle_changed_at TIMESTAMPTZ;

CREATE UNIQUE INDEX IF NOT EXISTS users_handle_lower_idx
  ON public.users (lower(handle)) WHERE handle IS NOT NULL;

NOTIFY pgrst, 'reload schema';

-- Verifikasi:
--   SELECT id, handle, handle_changed_at FROM public.users WHERE handle IS NOT NULL LIMIT 10;

-- Bio profil (maks 160 karakter, dicek server) — tampil di halaman profil.
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS bio TEXT NOT NULL DEFAULT '';
NOTIFY pgrst, 'reload schema';
