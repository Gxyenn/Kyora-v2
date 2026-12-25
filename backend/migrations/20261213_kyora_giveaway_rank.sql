-- Peringkat Leaderboard Giveaway (top 3 pemberi gift/giveaway Premium terbanyak).
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS leader_giveaway_rank INTEGER NOT NULL DEFAULT 0;
