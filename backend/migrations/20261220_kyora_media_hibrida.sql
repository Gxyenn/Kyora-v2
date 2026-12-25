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
