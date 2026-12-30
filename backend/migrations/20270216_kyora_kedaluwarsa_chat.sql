-- ============================================================================================
--  Kyora — kedaluwarsa chat pribadi & foto chat (3 hari)
-- ============================================================================================
--  Pesan chat pribadi (inbox kind = 'chat') dan foto chat (media kind chat_global/chat_pb/
--  chat_clan) berumur lebih dari 3 hari dihapus permanen oleh backend
--  (sapuKedaluwarsaChat, dipanggil penjadwal cron). Migrasi ini hanya menambah indeks
--  pendukung sapuan itu; tidak menghapus data apa pun dengan sendirinya.
--  Aset penting (avatar/background profil, logo/banner clan, stiker koleksi) tidak
--  disentuh: jenis medianya berbeda dan rujukannya dicek sebelum penghapusan.
--
--  Aman dijalankan berulang (IF NOT EXISTS).
-- ============================================================================================

CREATE INDEX IF NOT EXISTS inbox_kind_created_idx
  ON public.inbox (kind, created_at ASC);
CREATE INDEX IF NOT EXISTS media_kind_created_idx
  ON public.media (kind, created_at ASC);

NOTIFY pgrst, 'reload schema';
