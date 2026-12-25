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
