-- Kyora · Clan · Chat Clan bisa diedit (penanda "diedit" seperti Chat Global).
-- Aman dijalankan berulang.
SELECT pg_advisory_xact_lock(20270127);

ALTER TABLE public.clan_chat_messages ADD COLUMN IF NOT EXISTS edited_at TIMESTAMPTZ;

NOTIFY pgrst, 'reload schema';
