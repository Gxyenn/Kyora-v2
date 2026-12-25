-- Kyora: fondasi database Clan (tahap 1). Hanya struktur data; belum ada rute atau fitur.
-- Aman dijalankan berulang (idempoten). Tidak ada DROP/TRUNCATE/DELETE data pengguna.
--
-- Isi tahap ini : clans, clan_roles, clan_role_permissions, clan_members,
--                 clan_join_requests, clan_invites, clan_settings.
-- Sengaja belum ada : XP/level, wallet, reward, leaderboard, chat, announcement, activity,
--                     kosmetik (tahap berikutnya menambah migrasinya sendiri, tanpa tabel ganda).
-- Konvensi ikut proyek: id pengguna TEXT -> public.users(id) ON DELETE/UPDATE CASCADE, RLS
-- menyala + REVOKE anon/authenticated (hanya service_role lewat backend), advisory lock di awal.
SELECT pg_advisory_xact_lock(20261222);

-- --------------------------------------------------------------------------------- clans ----
CREATE TABLE IF NOT EXISTS public.clans (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name            TEXT NOT NULL,
  tag             TEXT NOT NULL,
  description     TEXT NOT NULL DEFAULT '',
  logo_url        TEXT NOT NULL DEFAULT '',
  banner_url      TEXT NOT NULL DEFAULT '',
  membership_type TEXT NOT NULL DEFAULT 'public'
    CHECK (membership_type IN ('public', 'approval', 'invite_only')),
  max_members     INTEGER NOT NULL DEFAULT 30 CHECK (max_members BETWEEN 1 AND 200),
  status          TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'disbanded')),
  created_by      TEXT REFERENCES public.users(id) ON DELETE SET NULL ON UPDATE CASCADE,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  disbanded_at    TIMESTAMPTZ,
  CHECK (char_length(btrim(name)) BETWEEN 3 AND 24),
  CHECK (tag ~ '^[A-Za-z0-9]{2,5}$'),
  CHECK (char_length(description) <= 300)
);
-- Nama dan tag unik tanpa membedakan huruf besar/kecil. Clan bubar tidak memblokir nama lagi.
CREATE UNIQUE INDEX IF NOT EXISTS clans_name_uniq ON public.clans (lower(btrim(name))) WHERE status = 'active';
CREATE UNIQUE INDEX IF NOT EXISTS clans_tag_uniq  ON public.clans (upper(tag)) WHERE status = 'active';
CREATE INDEX IF NOT EXISTS clans_status_created_idx ON public.clans (status, created_at DESC);

-- ---------------------------------------------------------------------------------- roles ----
-- `rank` makin besar = makin berwenang. Dipakai aturan "tidak bisa kick/ubah role setara atau
-- di atas diri sendiri" di tahap 2. Isi tabel ini tetap (referensi), bukan data pengguna.
CREATE TABLE IF NOT EXISTS public.clan_roles (
  role       TEXT PRIMARY KEY,
  rank       INTEGER NOT NULL UNIQUE CHECK (rank > 0),
  label      TEXT NOT NULL
);
INSERT INTO public.clan_roles (role, rank, label) VALUES
  ('leader',  50, 'Leader'),
  ('vice',    40, 'Vice'),
  ('admiral', 30, 'Admiral'),
  ('officer', 20, 'Officer'),
  ('member',  10, 'Member')
ON CONFLICT (role) DO NOTHING;

-- Matriks izin per role. Strukturnya dibuat di sini; isi matriks ditetapkan di tahap 2.
CREATE TABLE IF NOT EXISTS public.clan_role_permissions (
  role       TEXT NOT NULL REFERENCES public.clan_roles(role) ON DELETE CASCADE ON UPDATE CASCADE,
  permission TEXT NOT NULL CHECK (permission ~ '^[a-z_]{3,40}$'),
  PRIMARY KEY (role, permission)
);

-- -------------------------------------------------------------------------------- members ----
CREATE TABLE IF NOT EXISTS public.clan_members (
  clan_id   UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  user_id   TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  role      TEXT NOT NULL DEFAULT 'member' REFERENCES public.clan_roles(role) ON UPDATE CASCADE,
  joined_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (clan_id, user_id)
);
-- Satu pengguna hanya boleh berada di satu clan.
CREATE UNIQUE INDEX IF NOT EXISTS clan_members_one_clan_idx ON public.clan_members (user_id);
-- Satu clan hanya punya satu Leader.
CREATE UNIQUE INDEX IF NOT EXISTS clan_members_one_leader_idx ON public.clan_members (clan_id) WHERE role = 'leader';
CREATE INDEX IF NOT EXISTS clan_members_clan_joined_idx ON public.clan_members (clan_id, joined_at, user_id);

-- ------------------------------------------------------------------------------- requests ----
CREATE TABLE IF NOT EXISTS public.clan_join_requests (
  id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  clan_id    UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  user_id    TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  status     TEXT NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'approved', 'rejected', 'cancelled')),
  message    TEXT NOT NULL DEFAULT '' CHECK (char_length(message) <= 200),
  decided_by TEXT REFERENCES public.users(id) ON DELETE SET NULL ON UPDATE CASCADE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  decided_at TIMESTAMPTZ
);
-- Satu permintaan terbuka per (clan, pengguna): mencegah spam request.
CREATE UNIQUE INDEX IF NOT EXISTS clan_join_requests_open_idx
  ON public.clan_join_requests (clan_id, user_id) WHERE status = 'pending';
CREATE INDEX IF NOT EXISTS clan_join_requests_clan_idx ON public.clan_join_requests (clan_id, status, created_at DESC, id);
CREATE INDEX IF NOT EXISTS clan_join_requests_user_idx ON public.clan_join_requests (user_id, status, created_at DESC);

-- --------------------------------------------------------------------------------- invites ----
CREATE TABLE IF NOT EXISTS public.clan_invites (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  clan_id      UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  inviter_id   TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  invitee_id   TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  status       TEXT NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'accepted', 'declined', 'cancelled', 'expired')),
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  expires_at   TIMESTAMPTZ NOT NULL DEFAULT (now() + interval '7 days'),
  responded_at TIMESTAMPTZ,
  CHECK (inviter_id <> invitee_id)
);
CREATE UNIQUE INDEX IF NOT EXISTS clan_invites_open_idx
  ON public.clan_invites (clan_id, invitee_id) WHERE status = 'pending';
CREATE INDEX IF NOT EXISTS clan_invites_invitee_idx ON public.clan_invites (invitee_id, status, created_at DESC);
CREATE INDEX IF NOT EXISTS clan_invites_clan_idx ON public.clan_invites (clan_id, status, created_at DESC, id);
-- Batas invite aktif per pengirim dan cooldown dicek di tahap 2 memakai indeks ini.
CREATE INDEX IF NOT EXISTS clan_invites_inviter_idx ON public.clan_invites (inviter_id, created_at DESC);

-- -------------------------------------------------------------------------------- settings ----
-- Pengaturan per clan yang bisa diubah pengurus. Baris dibuat bersamaan dengan clan (tahap 2).
CREATE TABLE IF NOT EXISTS public.clan_settings (
  clan_id                 UUID PRIMARY KEY REFERENCES public.clans(id) ON DELETE CASCADE,
  invite_cooldown_seconds INTEGER NOT NULL DEFAULT 30 CHECK (invite_cooldown_seconds BETWEEN 0 AND 3600),
  max_active_invites      INTEGER NOT NULL DEFAULT 20 CHECK (max_active_invites BETWEEN 1 AND 100),
  updated_at              TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ------------------------------------------------------------------------------ akses data ----
ALTER TABLE public.clans                  ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_roles             ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_role_permissions  ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_members           ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_join_requests     ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_invites           ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_settings          ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.clans                 FROM anon, authenticated;
REVOKE ALL ON public.clan_roles            FROM anon, authenticated;
REVOKE ALL ON public.clan_role_permissions FROM anon, authenticated;
REVOKE ALL ON public.clan_members          FROM anon, authenticated;
REVOKE ALL ON public.clan_join_requests    FROM anon, authenticated;
REVOKE ALL ON public.clan_invites          FROM anon, authenticated;
REVOKE ALL ON public.clan_settings         FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clans                 TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_roles            TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_role_permissions TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_members          TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_join_requests    TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_invites          TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_settings         TO service_role;

NOTIFY pgrst, 'reload schema';

-- Verifikasi:
--   SELECT role, rank FROM public.clan_roles ORDER BY rank DESC;   -- 5 baris, leader teratas
--   SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_name LIKE 'clan%'; -- 7
