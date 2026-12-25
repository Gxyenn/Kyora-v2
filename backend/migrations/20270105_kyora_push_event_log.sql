-- Kyora — idempotensi push & identitas perangkat.
-- 1) `device_tokens.device_id`: satu perangkat fisik hanya menyimpan satu token aktif per user,
--    sehingga rotasi token FCM tidak mengirim notifikasi ganda ke token lama + baru.
-- 2) `push_event_log` + `kyora_claim_push_event`: klaim atomik per event supaya cron/endpoint
--    yang berjalan ganda atau diulang tidak mengirim notifikasi yang sama dua kali.

ALTER TABLE IF EXISTS public.device_tokens
  ADD COLUMN IF NOT EXISTS device_id TEXT NOT NULL DEFAULT '';

CREATE TABLE IF NOT EXISTS public.push_event_log (
  event_key  text PRIMARY KEY,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS push_event_log_created_idx ON public.push_event_log (created_at);

ALTER TABLE public.push_event_log ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS kyora_public_all ON public.push_event_log;
REVOKE ALL ON public.push_event_log FROM anon, authenticated;

CREATE OR REPLACE FUNCTION public.kyora_claim_push_event(p_key TEXT)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  INSERT INTO public.push_event_log(event_key) VALUES (p_key) ON CONFLICT (event_key) DO NOTHING;
  IF FOUND THEN RETURN jsonb_build_object('claimed', true); END IF;
  RETURN jsonb_build_object('claimed', false);
END;
$$;

REVOKE ALL ON FUNCTION public.kyora_claim_push_event(TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_claim_push_event(TEXT) TO service_role;

NOTIFY pgrst, 'reload schema';
