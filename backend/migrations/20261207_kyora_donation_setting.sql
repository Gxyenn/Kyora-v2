-- ============================================================================
--  Kyora — setelan donasi (donation.saweria_url)
--  Tanggal: 2026-12-07
--
--  Kenapa perlu: dialog Donate hanya membuka tautan kalau `app_settings.donation`
--  berisi `saweria_url` yang diawali http/https. Tanpa baris ini, dialog selalu
--  menampilkan "Donasi belum dibuka" meskipun webhook dan secret sudah benar.
--
--  Nilai di sini hanya TAUTAN Halaman Saweria (yang dibuka donatur), bukan
--  stream key dan bukan URL widget alert. Stream key tetap disimpan sebagai
--  secret `SAWERIA_WEBHOOK_TOKEN` di Edge Functions, tidak pernah masuk repo.
--
--  Sifat migrasi: hanya MENGISI kalau `saweria_url` masih kosong. Kalau nanti
--  diubah lewat Panel Developer / `PUT /settings`, deploy berikutnya TIDAK
--  menimpanya.
-- ============================================================================

INSERT INTO public.app_settings (key, value, updated_at)
VALUES (
  'donation',
  jsonb_build_object('saweria_url', 'https://saweria.co/Gxyenn'),
  now()
)
ON CONFLICT (key) DO UPDATE
SET value = COALESCE(public.app_settings.value, '{}'::jsonb)
            || jsonb_build_object('saweria_url', 'https://saweria.co/Gxyenn'),
    updated_at = now()
WHERE COALESCE(public.app_settings.value ->> 'saweria_url', '') = '';

-- Cek hasilnya:
--   SELECT key, value FROM public.app_settings WHERE key = 'donation';
-- Harus: {"saweria_url": "https://saweria.co/Gxyenn"}
