#!/bin/sh
# Dijalankan otomatis SEKALI saat database baru pertama kali dibuat.
# Membuat role yang dibutuhkan PostgREST (anon, authenticated, service_role) supaya
# PostgREST dan backend berjalan sama seperti sebelumnya.
set -e
psql -v ON_ERROR_STOP=1 -U postgres -d postgres <<SQL
CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE ROLE service_role NOLOGIN BYPASSRLS;
CREATE ROLE authenticator NOINHERIT LOGIN PASSWORD '${AUTHENTICATOR_PASSWORD}';
GRANT anon, authenticated, service_role TO authenticator;

GRANT USAGE ON SCHEMA public TO anon, authenticated, service_role;
GRANT ALL ON SCHEMA public TO service_role;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON TABLES TO service_role;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON SEQUENCES TO service_role;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON FUNCTIONS TO service_role;

-- Setiap kali skema berubah (backend membuat tabel/kolom baru sendiri), PostgREST diberi tahu
-- supaya langsung mengenali tabel baru itu.
CREATE SCHEMA IF NOT EXISTS kyora_infra;
CREATE OR REPLACE FUNCTION kyora_infra.pgrst_watch() RETURNS event_trigger
LANGUAGE plpgsql AS \$\$
BEGIN
  NOTIFY pgrst, 'reload schema';
END;
\$\$;
CREATE EVENT TRIGGER pgrst_watch ON ddl_command_end EXECUTE PROCEDURE kyora_infra.pgrst_watch();
SQL
