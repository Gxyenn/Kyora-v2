-- ROLLBACK MANUAL untuk 20261222_kyora_clan_fondasi.sql. JANGAN dijalankan otomatis.
-- Menghapus SEMUA data clan (clan, anggota, request, invite, pengaturan). Cadangkan dulu
-- (vps/backup.sh). Dipakai hanya bila migrasi tahap 1 perlu dibatalkan. Tahap berikutnya yang
-- sudah menambah tabel clan_* harus di-rollback lebih dulu.
BEGIN;
DROP TABLE IF EXISTS public.clan_settings;
DROP TABLE IF EXISTS public.clan_invites;
DROP TABLE IF EXISTS public.clan_join_requests;
DROP TABLE IF EXISTS public.clan_members;
DROP TABLE IF EXISTS public.clan_role_permissions;
DROP TABLE IF EXISTS public.clan_roles;
DROP TABLE IF EXISTS public.clans;
DELETE FROM kyora_infra.migrasi WHERE nama = '20261222_kyora_clan_fondasi.sql';
NOTIFY pgrst, 'reload schema';
COMMIT;
