-- ============================================================================================
--  Kyora — backup data penting + Google Drive (panel Developer)
-- ============================================================================================
--  • `backup_drive_token`: refresh token Google Drive (scope drive.file) tersimpan
--    TERENKRIPSI AES-256-GCM oleh backend dengan kunci turunan env KYORA_BACKUP_SECRET.
--    Nilai polosnya tidak pernah masuk database, backup, atau balasan API.
--  • `backup_oauth_state`: nonce state OAuth sekali pakai (anti-CSRF + anti-replay),
--    berumur 10 menit; dibersihkan backend saat dipakai/kedaluwarsa.
--  • `backup_log`: catatan buat/restore/upload/unduh/hubung/putus Drive.
--  Backend juga membuat tabel ini sendiri saat runtime (jaring pengaman), jadi migrasi
--  ini aman diulang dan tidak mengubah data yang ada.
-- ============================================================================================

CREATE TABLE IF NOT EXISTS public.backup_drive_token (
  id                INTEGER PRIMARY KEY CHECK (id = 1),
  refresh_token_enc TEXT NOT NULL,
  email             TEXT NOT NULL DEFAULT '',
  folder_id         TEXT NOT NULL DEFAULT '',
  connected_by      TEXT NOT NULL DEFAULT '',
  updated_at        TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.backup_oauth_state (
  nonce      TEXT PRIMARY KEY,
  user_id    TEXT NOT NULL DEFAULT '',
  expires_at TIMESTAMPTZ NOT NULL
);
CREATE INDEX IF NOT EXISTS backup_oauth_state_expires_idx
  ON public.backup_oauth_state (expires_at);

CREATE TABLE IF NOT EXISTS public.backup_log (
  id         BIGSERIAL PRIMARY KEY,
  aksi       TEXT NOT NULL,
  oleh       TEXT NOT NULL DEFAULT '',
  rincian    JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS backup_log_created_idx
  ON public.backup_log (created_at DESC);

ALTER TABLE public.backup_drive_token ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.backup_oauth_state ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.backup_log ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS kyora_public_all ON public.backup_drive_token;
DROP POLICY IF EXISTS kyora_public_all ON public.backup_oauth_state;
DROP POLICY IF EXISTS kyora_public_all ON public.backup_log;
REVOKE ALL ON public.backup_drive_token FROM anon, authenticated;
REVOKE ALL ON public.backup_oauth_state FROM anon, authenticated;
REVOKE ALL ON public.backup_log FROM anon, authenticated;

NOTIFY pgrst, 'reload schema';
