-- Gaya badge PREMIUM terpisah untuk Developer/admin yang juga membeli Premium.
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS premium_tag_style TEXT NOT NULL DEFAULT '';
