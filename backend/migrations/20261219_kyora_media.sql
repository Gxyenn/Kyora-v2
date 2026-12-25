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
