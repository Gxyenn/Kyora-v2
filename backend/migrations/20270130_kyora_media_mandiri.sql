-- ============================================================================================
--  Kyora — media 100% di server sendiri (termasuk GIF & MP4) + siklus hidup pintar
-- ============================================================================================
--  Semua media baru (foto profil, GIF profil, background gambar/GIF/MP4, lampiran chat global,
--  chat pribadi/PB, chat clan, stiker PNG/GIF/MP4, logo/banner clan, foto masukan, ikon profil,
--  bukti bayar, dan QRIS) sekarang disimpan di server Kyora sendiri (`public.media`), tidak lagi
--  diunggah ke Imgur atau catbox.moe.
--
--  Perubahan skema:
--    1. Perluas CHECK `kind` untuk membedakan konteks media (`chat_global`, `chat_pb`,
--       `chat_clan`, `stiker`, `clan`, `feedback`, `ikon`, dll.) supaya pembersihan pintar bisa
--       bekerja tepat sasaran (mis. foto chat global yang sudah keluar jendela dibersihkan,
--       sedangkan chat PB & stiker tetap aman).
--    2. Perluas CHECK `mime` agar menerima `image/gif` dan `video/mp4`.
--    3. Lepas indeks unik `(user_id, sha256)` dan ganti dengan indeks biasa `(user_id, kind, sha256)`.
--       Tanpa ini, mengunggah foto yang sama di dua tempat (mis. avatar dan chat global, atau
--       draf yang dibatalkan dan pesan PB) akan berbagi satu baris UUID sehingga penghapusan di
--       satu tempat bisa ikut menghapus foto yang masih dipakai di tempat lain.
--
--  Aman dijalankan berulang (idempoten).
-- ============================================================================================

DO $media_mandiri$
DECLARE
  c record;
BEGIN
  -- Lepas constraint CHECK lama untuk kolom `kind` dan `mime` pada public.media.
  FOR c IN
    SELECT con.conname
      FROM pg_constraint con
      JOIN pg_class tbl ON tbl.oid = con.conrelid
      JOIN pg_namespace ns ON ns.oid = tbl.relnamespace
     WHERE ns.nspname = 'public'
       AND tbl.relname = 'media'
       AND con.contype = 'c'
       AND (
         pg_get_constraintdef(con.oid) LIKE '%kind%'
         OR pg_get_constraintdef(con.oid) LIKE '%mime%'
       )
  LOOP
    EXECUTE format('ALTER TABLE public.media DROP CONSTRAINT %I', c.conname);
  END LOOP;

  ALTER TABLE public.media
    ADD CONSTRAINT media_kind_check
    CHECK (kind IN (
      'avatar', 'background', 'bukti', 'qris',
      'chat_global', 'chat_pb', 'chat_clan',
      'stiker', 'clan', 'feedback', 'ikon', 'lain'
    ));

  ALTER TABLE public.media
    ADD CONSTRAINT media_mime_check
    CHECK (mime IN (
      'image/jpeg', 'image/png', 'image/webp', 'image/gif', 'video/mp4'
    ));
END
$media_mandiri$;

-- Lepas dedupe unik lintas jenis agar setiap unggahan chat/draf punya UUID terpisah.
DROP INDEX IF EXISTS public.media_user_sha_idx;
CREATE INDEX IF NOT EXISTS media_user_kind_sha_idx ON public.media (user_id, kind, sha256);
-- Mempercepat sapuan pembersihan per jenis (mis. chat_global luar jendela & draf yatim).
CREATE INDEX IF NOT EXISTS media_kind_created_idx ON public.media (kind, created_at ASC);

COMMENT ON TABLE  public.media      IS 'Biner media Kyora 100% di server sendiri (gambar, GIF, MP4) dengan pembersihan otomatis.';
COMMENT ON COLUMN public.media.kind IS 'avatar | background | bukti | qris | chat_global | chat_pb | chat_clan | stiker | clan | feedback | ikon | lain.';
COMMENT ON COLUMN public.media.mime IS 'image/jpeg | image/png | image/webp | image/gif | video/mp4.';

NOTIFY pgrst, 'reload schema';
