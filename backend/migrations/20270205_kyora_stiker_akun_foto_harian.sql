-- Kyora: koleksi stiker per akun (tersimpan di server) + kuota foto harian.
-- Aman dijalankan berulang (idempoten). Tidak menghapus data apa pun.
--
--  • public.user_stiker  : daftar URL stiker milik tiap akun, maks 30 per akun (dijaga backend).
--                          Sebelumnya koleksi hanya ada di SharedPreferences perangkat sehingga
--                          hilang saat data aplikasi dibersihkan atau pindah HP.
--  • public.foto_harian  : penghitung foto chat yang diunggah per akun per hari (hari WIB,
--                          reset 00:00 WIB). Maks 10 foto per hari (dijaga backend).

CREATE TABLE IF NOT EXISTS public.user_stiker (
    id         BIGSERIAL PRIMARY KEY,
    user_id    TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
    url        TEXT NOT NULL,
    -- Kunci perbandingan: UUID media server, atau alamat asli bila URL luar (mis. lama/proksi).
    kunci      TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT user_stiker_unik UNIQUE (user_id, kunci)
);

CREATE INDEX IF NOT EXISTS user_stiker_user_idx ON public.user_stiker (user_id, created_at DESC);

COMMENT ON TABLE public.user_stiker IS 'Koleksi stiker per akun (maks 30). URL disimpan di server, bukan cache perangkat.';

CREATE TABLE IF NOT EXISTS public.foto_harian (
    user_id TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
    hari    DATE NOT NULL,
    jumlah  INTEGER NOT NULL DEFAULT 0 CHECK (jumlah >= 0),
    PRIMARY KEY (user_id, hari)
);

COMMENT ON TABLE public.foto_harian IS 'Jumlah foto chat yang diunggah per akun per hari WIB. Maks 10/hari, reset 00:00 WIB.';

ALTER TABLE public.user_stiker ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.foto_harian ENABLE ROW LEVEL SECURITY;
