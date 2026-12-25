-- Kyora: Kyrstal (mata uang) & koleksi border gacha. Aman dijalankan berulang.
CREATE TABLE IF NOT EXISTS public.user_kyrstal (
  user_id       text PRIMARY KEY REFERENCES public.users(id) ON DELETE CASCADE,
  saldo         bigint NOT NULL DEFAULT 0,
  total_didapat bigint NOT NULL DEFAULT 0,
  pity          integer NOT NULL DEFAULT 0,
  updated_at    timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS public.user_borders (
  user_id    text NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  border_id  text NOT NULL,
  jumlah     integer NOT NULL DEFAULT 1,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, border_id)
);
CREATE TABLE IF NOT EXISTS public.kyrstal_bonus_premium (
  request_id text PRIMARY KEY,
  user_id    text NOT NULL,
  jumlah     integer NOT NULL,
  sumber     text NOT NULL DEFAULT 'beli',
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.kyrstal_bonus_premium ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.kyrstal_bonus_premium FROM anon, authenticated;
ALTER TABLE public.user_kyrstal ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_borders ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.user_kyrstal FROM anon, authenticated;
REVOKE ALL ON public.user_borders FROM anon, authenticated;
NOTIFY pgrst, 'reload schema';
