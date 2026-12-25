-- Kyora · Clan · Fase 5: Clan Hall (nobar) — state room, penonton, chat ringkas, sinkron via polling.
-- Catatan audit: backend Kyora belum punya WebSocket/SSE; pola realtime yang ada adalah polling
-- (chat global/clan). Karena itu state room disimpan di server dan klien melakukan polling.
-- Aman dijalankan berulang. Tidak ada DROP/TRUNCATE/DELETE data pengguna.
SELECT pg_advisory_xact_lock(20270103);

CREATE TABLE IF NOT EXISTS public.clan_hall_rooms (
  clan_id          UUID PRIMARY KEY REFERENCES public.clans(id) ON DELETE CASCADE,
  anime_slug       TEXT NOT NULL DEFAULT '' CHECK (char_length(anime_slug) <= 200),
  anime_title      TEXT NOT NULL DEFAULT '' CHECK (char_length(anime_title) <= 200),
  episode_slug     TEXT NOT NULL DEFAULT '' CHECK (char_length(episode_slug) <= 200),
  episode_title    TEXT NOT NULL DEFAULT '' CHECK (char_length(episode_title) <= 200),
  position_seconds DOUBLE PRECISION NOT NULL DEFAULT 0 CHECK (position_seconds >= 0 AND position_seconds <= 86400),
  is_playing       BOOLEAN NOT NULL DEFAULT false,
  host_id          TEXT REFERENCES public.users(id) ON DELETE SET NULL ON UPDATE CASCADE,
  updated_by       TEXT REFERENCES public.users(id) ON DELETE SET NULL ON UPDATE CASCADE,
  updated_at       TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.clan_hall_viewers (
  clan_id      UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  user_id      TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  last_seen_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (clan_id, user_id)
);
CREATE INDEX IF NOT EXISTS clan_hall_viewers_clan_idx
  ON public.clan_hall_viewers (clan_id, last_seen_at DESC);

CREATE TABLE IF NOT EXISTS public.clan_hall_messages (
  id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  clan_id    UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  user_id    TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  body       TEXT NOT NULL CHECK (char_length(btrim(body)) BETWEEN 1 AND 300),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS clan_hall_messages_clan_idx
  ON public.clan_hall_messages (clan_id, created_at DESC, id DESC);

-- ------------------------------------------------------------- update state room ----
CREATE OR REPLACE FUNCTION public.kyora_clan_hall_update(
  p_actor TEXT,
  p_clan_id UUID,
  p_anime_slug TEXT DEFAULT '',
  p_anime_title TEXT DEFAULT '',
  p_episode_slug TEXT DEFAULT '',
  p_episode_title TEXT DEFAULT '',
  p_position_seconds DOUBLE PRECISION DEFAULT 0,
  p_is_playing BOOLEAN DEFAULT false
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_role TEXT;
  v_room public.clan_hall_rooms%ROWTYPE;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.clans WHERE id = p_clan_id AND status = 'active') THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;
  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Hanya anggota clan yang bisa mengatur Clan Hall.');
  END IF;
  IF v_role NOT IN ('leader', 'vice') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Hanya Leader atau Vice yang menjadi host Clan Hall.');
  END IF;
  IF coalesce(p_position_seconds, 0) < 0 OR coalesce(p_position_seconds, 0) > 86400 THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Posisi pemutaran tidak valid.');
  END IF;
  IF char_length(coalesce(p_anime_slug, '')) > 200 OR char_length(coalesce(p_episode_slug, '')) > 200
     OR char_length(coalesce(p_anime_title, '')) > 200 OR char_length(coalesce(p_episode_title, '')) > 200 THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Judul tontonan terlalu panjang.');
  END IF;

  INSERT INTO public.clan_hall_rooms (
    clan_id, anime_slug, anime_title, episode_slug, episode_title,
    position_seconds, is_playing, host_id, updated_by, updated_at
  ) VALUES (
    p_clan_id, coalesce(p_anime_slug, ''), coalesce(p_anime_title, ''),
    coalesce(p_episode_slug, ''), coalesce(p_episode_title, ''),
    coalesce(p_position_seconds, 0), coalesce(p_is_playing, false), p_actor, p_actor, now()
  )
  ON CONFLICT (clan_id) DO UPDATE SET
    anime_slug = EXCLUDED.anime_slug,
    anime_title = EXCLUDED.anime_title,
    episode_slug = EXCLUDED.episode_slug,
    episode_title = EXCLUDED.episode_title,
    position_seconds = EXCLUDED.position_seconds,
    is_playing = EXCLUDED.is_playing,
    host_id = p_actor,
    updated_by = p_actor,
    updated_at = now()
  RETURNING * INTO v_room;

  RETURN jsonb_build_object('ok', true, 'room', row_to_json(v_room)::jsonb);
END;
$$;

-- ------------------------------------------------------------------- heartbeat ----
CREATE OR REPLACE FUNCTION public.kyora_clan_hall_heartbeat(
  p_actor TEXT,
  p_clan_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.clans WHERE id = p_clan_id AND status = 'active') THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Hanya anggota clan yang bisa masuk Clan Hall.');
  END IF;
  INSERT INTO public.clan_hall_viewers (clan_id, user_id, last_seen_at)
  VALUES (p_clan_id, p_actor, now())
  ON CONFLICT (clan_id, user_id) DO UPDATE SET last_seen_at = now();
  RETURN jsonb_build_object('ok', true);
END;
$$;

-- ---------------------------------------------------------------- chat ringkas ----
CREATE OR REPLACE FUNCTION public.kyora_clan_hall_chat_send(
  p_actor TEXT,
  p_clan_id UUID,
  p_body TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_body TEXT := btrim(coalesce(p_body, ''));
  v_last TIMESTAMPTZ;
  v_id UUID;
  v_created TIMESTAMPTZ;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.clans WHERE id = p_clan_id AND status = 'active') THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Hanya anggota clan yang bisa mengirim chat Hall.');
  END IF;
  IF char_length(v_body) < 1 OR char_length(v_body) > 300 THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Pesan Hall harus 1–300 karakter.');
  END IF;
  SELECT max(created_at) INTO v_last FROM public.clan_hall_messages WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_last IS NOT NULL AND v_last > now() - interval '1 second' THEN
    RETURN jsonb_build_object('ok', false, 'status', 429, 'error', 'Sabar ya — tunggu sebentar sebelum mengirim pesan Hall lagi.');
  END IF;
  INSERT INTO public.clan_hall_messages (clan_id, user_id, body)
  VALUES (p_clan_id, p_actor, v_body)
  RETURNING id, created_at INTO v_id, v_created;
  RETURN jsonb_build_object('ok', true, 'id', v_id, 'body', v_body, 'created_at', v_created);
END;
$$;

-- -------------------------------------------------------------------- RLS ----
ALTER TABLE public.clan_hall_rooms    ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_hall_viewers  ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_hall_messages ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.clan_hall_rooms    FROM anon, authenticated;
REVOKE ALL ON public.clan_hall_viewers  FROM anon, authenticated;
REVOKE ALL ON public.clan_hall_messages FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_hall_rooms    TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_hall_viewers  TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_hall_messages TO service_role;

REVOKE ALL ON FUNCTION public.kyora_clan_hall_update(TEXT, UUID, TEXT, TEXT, TEXT, TEXT, DOUBLE PRECISION, BOOLEAN) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_hall_heartbeat(TEXT, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_hall_chat_send(TEXT, UUID, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_hall_update(TEXT, UUID, TEXT, TEXT, TEXT, TEXT, DOUBLE PRECISION, BOOLEAN) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_hall_heartbeat(TEXT, UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_hall_chat_send(TEXT, UUID, TEXT) TO service_role;

NOTIFY pgrst, 'reload schema';
