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
