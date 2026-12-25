-- Kyora: suka pada komentar (juga dibuat otomatis oleh edge function).
CREATE TABLE IF NOT EXISTS public.comment_likes (
  comment_id   text NOT NULL,
  user_id      text NOT NULL,
  episode_slug text NOT NULL,
  created_at   timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (comment_id, user_id)
);
CREATE INDEX IF NOT EXISTS comment_likes_episode_idx ON public.comment_likes (episode_slug);
ALTER TABLE public.comment_likes ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.comment_likes FROM anon, authenticated;
NOTIFY pgrst, 'reload schema';
