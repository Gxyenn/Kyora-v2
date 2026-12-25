-- Kyora 2.70.0: penanda pesan yang diedit. Aman dijalankan berulang.
ALTER TABLE IF EXISTS public.inbox           ADD COLUMN IF NOT EXISTS edited_at TIMESTAMPTZ;
ALTER TABLE IF EXISTS public.global_messages ADD COLUMN IF NOT EXISTS edited_at TIMESTAMPTZ;
