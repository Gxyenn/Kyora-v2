-- Kyora: Kyrstal hasil menonton dinaikkan menjadi 250 per level (sebelumnya 40).
-- Hanya mengubah kyrstal_per_level; level_per_hari_gift dan kunci lain di reward_level tetap.
-- Aman dijalankan berulang. Berlaku di backend dalam ≤15 detik.
SELECT pg_advisory_xact_lock(20270204);

INSERT INTO public.app_settings (key, value, updated_at)
VALUES ('reward_level', jsonb_build_object('kyrstal_per_level', 250), now())
ON CONFLICT (key) DO UPDATE
  SET value = COALESCE(public.app_settings.value, '{}'::jsonb) || jsonb_build_object('kyrstal_per_level', 250),
      updated_at = now();

NOTIFY pgrst, 'reload schema';
