-- Kyora: Clan tahap 5 — chat, mute moderasi, announcement, dan activity log otomatis.
-- Aman dijalankan berulang (idempoten). Tidak ada DROP/TRUNCATE/DELETE data pengguna.
SELECT pg_advisory_xact_lock(20261226);

-- ---------------------------------------------------------- chat & moderasi ----
CREATE TABLE IF NOT EXISTS public.clan_chat_messages (
  id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  clan_id    UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  user_id    TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  body       TEXT NOT NULL CHECK (char_length(btrim(body)) BETWEEN 1 AND 1000),
  reply_id   UUID,
  deleted_by TEXT REFERENCES public.users(id) ON DELETE SET NULL ON UPDATE CASCADE,
  deleted_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS clan_chat_messages_clan_idx
  ON public.clan_chat_messages (clan_id, created_at DESC, id DESC);
CREATE INDEX IF NOT EXISTS clan_chat_messages_user_idx
  ON public.clan_chat_messages (user_id, created_at DESC);

CREATE TABLE IF NOT EXISTS public.clan_chat_mutes (
  clan_id    UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  user_id    TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  muted_by   TEXT REFERENCES public.users(id) ON DELETE SET NULL ON UPDATE CASCADE,
  reason     TEXT NOT NULL DEFAULT '' CHECK (char_length(reason) <= 200),
  muted_until TIMESTAMPTZ NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (clan_id, user_id)
);

-- --------------------------------------------------------------- announcements ----
CREATE TABLE IF NOT EXISTS public.clan_announcements (
  id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  clan_id    UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  author_id  TEXT REFERENCES public.users(id) ON DELETE SET NULL ON UPDATE CASCADE,
  title      TEXT NOT NULL CHECK (char_length(btrim(title)) BETWEEN 2 AND 100),
  body       TEXT NOT NULL CHECK (char_length(btrim(body)) BETWEEN 1 AND 2000),
  pinned     BOOLEAN NOT NULL DEFAULT false,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS clan_announcements_clan_idx
  ON public.clan_announcements (clan_id, pinned DESC, created_at DESC, id DESC);

-- ------------------------------------------------------------------ activity log ----
CREATE TABLE IF NOT EXISTS public.clan_activity (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  clan_id     UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  actor_id    TEXT REFERENCES public.users(id) ON DELETE SET NULL ON UPDATE CASCADE,
  action_type TEXT NOT NULL CHECK (action_type ~ '^[a-z_]{3,40}$'),
  target_id   TEXT,
  summary     TEXT NOT NULL CHECK (char_length(summary) <= 300),
  metadata    JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS clan_activity_clan_idx
  ON public.clan_activity (clan_id, created_at DESC, id DESC);
CREATE INDEX IF NOT EXISTS clan_activity_type_idx
  ON public.clan_activity (clan_id, action_type, created_at DESC, id DESC);

-- ------------------------------------------ trigger pencatatan activity otomatis ----
CREATE OR REPLACE FUNCTION public.kyora_clan_trg_activity_member()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata)
    VALUES (
      NEW.clan_id,
      NEW.user_id,
      CASE WHEN NEW.role = 'leader' THEN 'clan_created' ELSE 'member_joined' END,
      NEW.user_id,
      CASE WHEN NEW.role = 'leader' THEN 'Membuat clan baru.' ELSE 'Bergabung ke clan.' END,
      jsonb_build_object('role', NEW.role)
    );
    RETURN NEW;
  ELSIF TG_OP = 'UPDATE' AND NEW.role IS DISTINCT FROM OLD.role THEN
    INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata)
    VALUES (
      NEW.clan_id,
      NEW.user_id,
      'role_changed',
      NEW.user_id,
      format('Peran berubah dari %s menjadi %s.', OLD.role, NEW.role),
      jsonb_build_object('old_role', OLD.role, 'new_role', NEW.role)
    );
    RETURN NEW;
  ELSIF TG_OP = 'DELETE' THEN
    IF EXISTS (SELECT 1 FROM public.clans WHERE id = OLD.clan_id AND status = 'active') AND EXISTS (SELECT 1 FROM public.users WHERE id = OLD.user_id) THEN
      INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata)
      VALUES (
        OLD.clan_id,
        OLD.user_id,
        'member_left',
        OLD.user_id,
        'Keluar atau dikeluarkan dari clan.',
        jsonb_build_object('role', OLD.role)
      );
    END IF;
    RETURN OLD;
  END IF;
  RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_clan_activity_member ON public.clan_members;
CREATE TRIGGER trg_clan_activity_member
AFTER INSERT OR UPDATE OR DELETE ON public.clan_members
FOR EACH ROW EXECUTE FUNCTION public.kyora_clan_trg_activity_member();

CREATE OR REPLACE FUNCTION public.kyora_clan_trg_activity_ledger()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata)
  VALUES (
    NEW.clan_id,
    NEW.actor_id,
    CASE
      WHEN NEW.tx_type = 'donation' THEN 'wallet_donation'
      WHEN NEW.tx_type = 'level_up_reward' THEN 'level_up'
      WHEN NEW.tx_type = 'cosmetic_purchase' THEN 'cosmetic_bought'
      WHEN NEW.tx_type = 'season_reward' THEN 'season_reward'
      ELSE 'wallet_spend'
    END,
    NEW.id::text,
    CASE
      WHEN NEW.tx_type = 'donation' THEN format('Berdonasi %s Kyrstal ke clan.', NEW.amount)
      WHEN NEW.tx_type = 'level_up_reward' THEN format('%s (+%s Kyrstal).', NEW.note, NEW.amount)
      ELSE coalesce(nullif(NEW.note, ''), format('Transaksi wallet %s (%s Kyrstal).', NEW.tx_type, NEW.amount))
    END,
    jsonb_build_object('tx_type', NEW.tx_type, 'amount', NEW.amount)
  );
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_clan_activity_ledger ON public.clan_wallet_ledger;
CREATE TRIGGER trg_clan_activity_ledger
AFTER INSERT ON public.clan_wallet_ledger
FOR EACH ROW EXECUTE FUNCTION public.kyora_clan_trg_activity_ledger();

CREATE OR REPLACE FUNCTION public.kyora_clan_trg_activity_announcement()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata)
    VALUES (
      NEW.clan_id, NEW.author_id, 'announcement_posted', NEW.id::text,
      format('Membuat pengumuman: %s', NEW.title),
      jsonb_build_object('title', NEW.title)
    );
  ELSIF TG_OP = 'UPDATE' AND NEW.pinned IS DISTINCT FROM OLD.pinned THEN
    INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata)
    VALUES (
      NEW.clan_id, NEW.author_id,
      CASE WHEN NEW.pinned THEN 'announcement_pinned' ELSE 'announcement_unpinned' END,
      NEW.id::text,
      CASE WHEN NEW.pinned THEN format('Menyematkan pengumuman: %s', NEW.title)
           ELSE format('Melepas sematan pengumuman: %s', NEW.title) END,
      jsonb_build_object('title', NEW.title)
    );
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_clan_activity_announcement ON public.clan_announcements;
CREATE TRIGGER trg_clan_activity_announcement
AFTER INSERT OR UPDATE ON public.clan_announcements
FOR EACH ROW EXECUTE FUNCTION public.kyora_clan_trg_activity_announcement();

-- ------------------------------------------------------- RPC moderasi & pengumuman ----
CREATE OR REPLACE FUNCTION public.kyora_clan_mute_member(
  p_actor TEXT,
  p_clan_id UUID,
  p_target_id TEXT,
  p_minutes INTEGER DEFAULT 30,
  p_reason TEXT DEFAULT ''
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_actor_rank INTEGER;
  v_actor_role TEXT;
  v_target_rank INTEGER;
  v_until TIMESTAMPTZ;
BEGIN
  IF p_actor = p_target_id THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Tidak bisa membisukan diri sendiri.');
  END IF;

  IF p_minutes IS NULL OR p_minutes < 1 OR p_minutes > 43200 THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Durasi mute harus 1 menit hingga 30 hari.');
  END IF;

  SELECT m.role, r.rank INTO v_actor_role, v_actor_rank
  FROM public.clan_members m JOIN public.clan_roles r ON r.role = m.role
  WHERE m.clan_id = p_clan_id AND m.user_id = p_actor;

  IF v_actor_role IS NULL OR NOT public.kyora_clan_has_perm(v_actor_role, 'moderate_chat') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin memoderasi chat clan.');
  END IF;

  SELECT r.rank INTO v_target_rank
  FROM public.clan_members m JOIN public.clan_roles r ON r.role = m.role
  WHERE m.clan_id = p_clan_id AND m.user_id = p_target_id;

  IF v_target_rank IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Anggota tidak ditemukan.');
  END IF;

  IF v_actor_rank <= v_target_rank THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Tidak bisa membisukan anggota dengan role setara atau lebih tinggi.');
  END IF;

  v_until := now() + make_interval(mins => p_minutes);
  INSERT INTO public.clan_chat_mutes (clan_id, user_id, muted_by, reason, muted_until)
  VALUES (p_clan_id, p_target_id, p_actor, left(btrim(coalesce(p_reason, '')), 200), v_until)
  ON CONFLICT (clan_id, user_id) DO UPDATE SET
    muted_by = EXCLUDED.muted_by,
    reason = EXCLUDED.reason,
    muted_until = EXCLUDED.muted_until,
    created_at = now();

  INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata)
  VALUES (p_clan_id, p_actor, 'chat_muted', p_target_id, format('Membisukan anggota selama %s menit.', p_minutes), jsonb_build_object('minutes', p_minutes));

  RETURN jsonb_build_object('ok', true, 'user_id', p_target_id, 'muted_until', v_until);
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_unmute_member(
  p_actor TEXT,
  p_clan_id UUID,
  p_target_id TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_actor_role TEXT;
BEGIN
  SELECT role INTO v_actor_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_actor_role IS NULL OR NOT public.kyora_clan_has_perm(v_actor_role, 'moderate_chat') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin membuka mute anggota.');
  END IF;

  DELETE FROM public.clan_chat_mutes WHERE clan_id = p_clan_id AND user_id = p_target_id;
  RETURN jsonb_build_object('ok', true, 'user_id', p_target_id);
END;
$$;

-- ------------------------------------------------------------------- RLS & grant ----
ALTER TABLE public.clan_chat_messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_chat_mutes    ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_announcements ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_activity      ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.clan_chat_messages FROM anon, authenticated;
REVOKE ALL ON public.clan_chat_mutes    FROM anon, authenticated;
REVOKE ALL ON public.clan_announcements FROM anon, authenticated;
REVOKE ALL ON public.clan_activity      FROM anon, authenticated;

GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_chat_messages TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_chat_mutes    TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_announcements TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_activity      TO service_role;

REVOKE ALL ON FUNCTION public.kyora_clan_mute_member(TEXT, UUID, TEXT, INTEGER, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_unmute_member(TEXT, UUID, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_mute_member(TEXT, UUID, TEXT, INTEGER, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_unmute_member(TEXT, UUID, TEXT) TO service_role;

NOTIFY pgrst, 'reload schema';
