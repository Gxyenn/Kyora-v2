-- ============================================================================================
--  Kyora — limit gift & klaim Premium berbasis HARI (bukan jumlah kiriman)
-- ============================================================================================
--  Perubahan aturan (diputuskan pemilik):
--    • Gift ke user yang sama dibatasi TOTAL HARI Premium per jendela, bukan lagi pasangan
--      "berapa hari × berapa kali kirim". Kunci lamanya (`pribadi_per_user`) dihapus.
--    • Gift di Chat Global dan gift di Komentar punya setelan terpisah.
--    • Klaim ditutup bila sisa Premium penerima sudah mencapai `klaim_maks_jam` (0 = nonaktif).
--    • `reset_jam` dipakai untuk SEMUA jendela (gift, klaim); `jendela_pribadi_hari` diganti
--      nama menjadi `jendela_gift_hari`.
--
--  Nilai yang sudah ada TIDAK ditimpa: bawaan digabung di bawah nilai lama
--  (`bawaan || lama`), lalu kunci usang dibuang. Aman dijalankan berulang (idempoten).
-- ============================================================================================

SELECT pg_advisory_xact_lock(20261221);

INSERT INTO public.app_settings (key, value, updated_at)
VALUES (
  'gift_limits',
  '{
    "gift_maks_hari_per_user": 30,
    "jendela_gift_hari": 1,
    "gift_maks_hari_chat_global": 30,
    "gift_maks_hari_komentar": 30,
    "pribadi_hari": 30,
    "klaim_hari": 30,
    "klaim_maks_jam": 60,
    "reset_jam": 6,
    "jendela_klaim_hari": 1
  }'::jsonb,
  now()
)
ON CONFLICT (key) DO UPDATE
SET value = (
      '{
        "gift_maks_hari_per_user": 30,
        "jendela_gift_hari": 1,
        "gift_maks_hari_chat_global": 30,
        "gift_maks_hari_komentar": 30,
        "pribadi_hari": 30,
        "klaim_hari": 30,
        "klaim_maks_jam": 60,
        "reset_jam": 6,
        "jendela_klaim_hari": 1
      }'::jsonb
      || COALESCE(public.app_settings.value, '{}'::jsonb)
    )
    - 'pribadi_per_user'
    - 'jendela_pribadi_hari',
    updated_at = now();

NOTIFY pgrst, 'reload schema';

-- Verifikasi:
--   SELECT key, value FROM public.app_settings WHERE key = 'gift_limits';
--   -- gift_maks_hari_per_user, gift_maks_hari_chat_global, gift_maks_hari_komentar,
--   -- klaim_maks_jam, jendela_gift_hari harus ada; pribadi_per_user harus tidak ada.
