-- Permintaan pertemanan dan penegakan akses chat/Afinitas.
SELECT pg_advisory_xact_lock(20261209);

CREATE TABLE IF NOT EXISTS public.friendships (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  requester_id TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  addressee_id TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  status TEXT NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'accepted', 'declined', 'cancelled', 'removed')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  closed_at TIMESTAMPTZ,
  CHECK (requester_id <> addressee_id)
);
CREATE INDEX IF NOT EXISTS friendships_requester_idx ON public.friendships(requester_id, status, created_at DESC);
CREATE INDEX IF NOT EXISTS friendships_addressee_idx ON public.friendships(addressee_id, status, created_at DESC);
CREATE UNIQUE INDEX IF NOT EXISTS friendships_open_pair_idx
  ON public.friendships (LEAST(requester_id, addressee_id), GREATEST(requester_id, addressee_id))
  WHERE status IN ('pending', 'accepted');
ALTER TABLE public.friendships ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.friendships FROM anon, authenticated;

CREATE OR REPLACE FUNCTION public.kyora_friend_request(p_actor TEXT, p_target TEXT)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_id UUID;
BEGIN
  IF p_actor = p_target THEN RETURN jsonb_build_object('ok', false, 'error', 'Kamu tidak bisa berteman dengan akun sendiri.'); END IF;
  PERFORM id FROM public.users WHERE id IN (p_actor, p_target) ORDER BY id FOR UPDATE;
  IF (SELECT count(*) FROM public.users WHERE id IN (p_actor, p_target)) <> 2 THEN
    RETURN jsonb_build_object('ok', false, 'error', 'Akun tidak ditemukan.');
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.friendships
    WHERE LEAST(requester_id, addressee_id) = LEAST(p_actor, p_target)
      AND GREATEST(requester_id, addressee_id) = GREATEST(p_actor, p_target)
      AND status IN ('pending', 'accepted')
  ) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'Permintaan teman atau pertemanan sudah ada.');
  END IF;
  INSERT INTO public.friendships(requester_id, addressee_id)
    VALUES (p_actor, p_target) RETURNING id INTO v_id;
  RETURN jsonb_build_object('ok', true, 'id', v_id);
EXCEPTION WHEN unique_violation THEN
  RETURN jsonb_build_object('ok', false, 'error', 'Permintaan teman atau pertemanan sudah ada.');
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_friend_decision(p_actor TEXT, p_id UUID, p_accept BOOLEAN)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_row public.friendships%ROWTYPE;
BEGIN
  SELECT * INTO v_row FROM public.friendships WHERE id = p_id;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'error', 'Permintaan teman ini sudah tidak tersedia.');
  END IF;
  IF v_row.addressee_id <> p_actor OR v_row.status <> 'pending' THEN
    RETURN jsonb_build_object('ok', false, 'error', 'Permintaan teman ini sudah tidak tersedia.');
  END IF;
  PERFORM id FROM public.users WHERE id IN (v_row.requester_id, v_row.addressee_id) ORDER BY id FOR UPDATE;
  SELECT * INTO v_row FROM public.friendships WHERE id = p_id FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'error', 'Permintaan teman ini sudah tidak tersedia.');
  END IF;
  IF v_row.addressee_id <> p_actor OR v_row.status <> 'pending' THEN
    RETURN jsonb_build_object('ok', false, 'error', 'Permintaan teman ini sudah tidak tersedia.');
  END IF;
  UPDATE public.friendships SET status = CASE WHEN p_accept THEN 'accepted' ELSE 'declined' END,
    updated_at = now(), closed_at = CASE WHEN p_accept THEN NULL ELSE now() END WHERE id = p_id;
  RETURN jsonb_build_object('ok', true, 'status', CASE WHEN p_accept THEN 'accepted' ELSE 'declined' END,
    'other_id', v_row.requester_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_friend_cancel(p_actor TEXT, p_id UUID)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_other TEXT;
BEGIN
  UPDATE public.friendships SET status = 'cancelled', updated_at = now(), closed_at = now()
    WHERE id = p_id AND requester_id = p_actor AND status = 'pending' RETURNING addressee_id INTO v_other;
  IF v_other IS NULL THEN RETURN jsonb_build_object('ok', false, 'error', 'Permintaan teman ini sudah tidak tersedia.'); END IF;
  RETURN jsonb_build_object('ok', true, 'other_id', v_other);
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_friend_remove(p_actor TEXT, p_id UUID)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_row public.friendships%ROWTYPE; v_other TEXT;
BEGIN
  SELECT * INTO v_row FROM public.friendships WHERE id = p_id;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'error', 'Pertemanan ini sudah tidak tersedia.');
  END IF;
  IF v_row.status <> 'accepted' OR p_actor NOT IN (v_row.requester_id, v_row.addressee_id) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'Pertemanan ini sudah tidak tersedia.');
  END IF;
  PERFORM id FROM public.users WHERE id IN (v_row.requester_id, v_row.addressee_id) ORDER BY id FOR UPDATE;
  SELECT * INTO v_row FROM public.friendships WHERE id = p_id FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'error', 'Pertemanan ini sudah tidak tersedia.');
  END IF;
  IF v_row.status <> 'accepted' OR p_actor NOT IN (v_row.requester_id, v_row.addressee_id) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'Pertemanan ini sudah tidak tersedia.');
  END IF;
  UPDATE public.friendships SET status = 'removed', updated_at = now(), closed_at = now()
    WHERE id = p_id AND status = 'accepted'
    RETURNING CASE WHEN requester_id = p_actor THEN addressee_id ELSE requester_id END INTO v_other;
  IF v_other IS NULL THEN RETURN jsonb_build_object('ok', false, 'error', 'Pertemanan ini sudah tidak tersedia.'); END IF;
  RETURN jsonb_build_object('ok', true, 'other_id', v_other);
END;
$$;

-- Cek di database juga, supaya permintaan Afinitas tidak bisa dibuat lewat jalur selain aplikasi.
CREATE OR REPLACE FUNCTION public.kyora_affinity_requires_friend()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  PERFORM id FROM public.users WHERE id IN (NEW.from_user_id, NEW.to_user_id) ORDER BY id FOR SHARE;
  IF NEW.status IN ('pending', 'accepted') AND NOT EXISTS (
    SELECT 1 FROM public.friendships
    WHERE status = 'accepted'
      AND LEAST(requester_id, addressee_id) = LEAST(NEW.from_user_id, NEW.to_user_id)
      AND GREATEST(requester_id, addressee_id) = GREATEST(NEW.from_user_id, NEW.to_user_id)
  ) THEN
    RAISE EXCEPTION 'Berteman dulu sebelum meminta atau menerima Afinitas.';
  END IF;
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS affinity_requires_friend ON public.affinity_relationships;
CREATE TRIGGER affinity_requires_friend
  BEFORE INSERT OR UPDATE OF status ON public.affinity_relationships
  FOR EACH ROW EXECUTE FUNCTION public.kyora_affinity_requires_friend();

-- Chat DM juga dilindungi di database dan diserialkan dengan proses hapus teman.
CREATE OR REPLACE FUNCTION public.kyora_chat_requires_friend()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NEW.kind = 'chat' THEN
    PERFORM id FROM public.users WHERE id IN (NEW.user_id, NEW.from_id) ORDER BY id FOR SHARE;
    IF NOT EXISTS (
      SELECT 1 FROM public.friendships WHERE status = 'accepted'
        AND LEAST(requester_id, addressee_id) = LEAST(NEW.user_id, NEW.from_id)
        AND GREATEST(requester_id, addressee_id) = GREATEST(NEW.user_id, NEW.from_id)
    ) THEN
      RAISE EXCEPTION 'Tambahkan pengguna ini sebagai teman sebelum mengirim chat pribadi.';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS chat_requires_friend ON public.inbox;
CREATE TRIGGER chat_requires_friend BEFORE INSERT OR UPDATE OF body ON public.inbox
  FOR EACH ROW EXECUTE FUNCTION public.kyora_chat_requires_friend();

REVOKE ALL ON FUNCTION public.kyora_friend_request(TEXT, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_friend_decision(TEXT, UUID, BOOLEAN) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_friend_cancel(TEXT, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_friend_remove(TEXT, UUID) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_friend_request(TEXT, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_friend_decision(TEXT, UUID, BOOLEAN) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_friend_cancel(TEXT, UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_friend_remove(TEXT, UUID) TO service_role;
NOTIFY pgrst, 'reload schema';
