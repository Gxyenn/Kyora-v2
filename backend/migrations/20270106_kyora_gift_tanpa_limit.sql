-- ============================================================================================
--  Kyora — pengiriman gift tanpa kuota, batas klaim berdiri sendiri
-- ============================================================================================
--    • Gift pribadi: bebas hari & jumlah kirim, tanpa bonus LV/Kyrstal.
--    • Giveaway Chat Global & Komentar: maks 30 hari per orang, bebas jumlah kirim.
--    • Batas klaim hanya menghitung klaim giveaway; dinaikkan ke 30 hari supaya giveaway
--      30 hari bisa diklaim.
--  Aman dijalankan berulang (idempoten).
-- ============================================================================================

SELECT pg_advisory_xact_lock(20270106);

UPDATE public.app_settings
   SET value = (value - 'pribadi_hari' - 'gift_maks_hari_chat_global' - 'gift_maks_hari_komentar'
                      - 'gift_maks_hari_per_user')
               || '{"klaim_hari": 30}'::jsonb,
       updated_at = now()
 WHERE key = 'gift_limits';

NOTIFY pgrst, 'reload schema';
