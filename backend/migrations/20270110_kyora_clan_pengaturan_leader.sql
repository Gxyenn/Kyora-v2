-- Pengaturan clan (ubah profil, kebijakan join, level minimal, pengaturan undangan,
-- identitas, papan pengumuman) hanya dapat diubah oleh Ketua (leader).
-- Wakil tetap boleh mengelola anggota (undang, tinjau permintaan, ubah role, kick, moderasi chat).
SELECT pg_advisory_xact_lock(20270110);

DELETE FROM public.clan_role_permissions
WHERE role = 'vice'
  AND permission IN ('edit_clan', 'edit_settings');

-- Pastikan leader tetap memegang kedua izin tersebut.
INSERT INTO public.clan_role_permissions (role, permission) VALUES
  ('leader', 'edit_clan'),
  ('leader', 'edit_settings')
ON CONFLICT (role, permission) DO NOTHING;

NOTIFY pgrst, 'reload schema';
