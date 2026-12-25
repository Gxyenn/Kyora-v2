-- Kyora: suara polling di channel Pengumuman (juga dibuat otomatis oleh edge function).
CREATE TABLE IF NOT EXISTS public.global_poll_votes (
  message_id text NOT NULL,
  user_id    text NOT NULL,
  option     smallint NOT NULL CHECK (option BETWEEN 0 AND 5),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (message_id, user_id)
);
ALTER TABLE public.global_poll_votes ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.global_poll_votes FROM anon, authenticated;
