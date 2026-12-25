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
