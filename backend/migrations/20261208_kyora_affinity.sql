-- Hubungan Afinitas Kyora: permintaan dua arah, batas relasi, dan preferensi profil.
SELECT pg_advisory_xact_lock(20261208);

ALTER TABLE public.users
  ADD COLUMN IF NOT EXISTS affinity_public BOOLEAN NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS affinity_requests_enabled BOOLEAN NOT NULL DEFAULT TRUE;

CREATE TABLE IF NOT EXISTS public.affinity_relationships (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  from_user_id TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  to_user_id TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  kind TEXT NOT NULL CHECK (kind IN ('partner', 'friend', 'sibling', 'trusted')),
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'accepted', 'declined', 'cancelled', 'ended')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  closed_at TIMESTAMPTZ,
  CHECK (from_user_id <> to_user_id)
);
CREATE INDEX IF NOT EXISTS affinity_from_idx ON public.affinity_relationships(from_user_id, status, created_at DESC);
CREATE INDEX IF NOT EXISTS affinity_to_idx ON public.affinity_relationships(to_user_id, status, created_at DESC);
CREATE UNIQUE INDEX IF NOT EXISTS affinity_open_pair_idx
  ON public.affinity_relationships (LEAST(from_user_id, to_user_id), GREATEST(from_user_id, to_user_id))
  WHERE status IN ('pending', 'accepted');
ALTER TABLE public.affinity_relationships ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.affinity_relationships FROM anon, authenticated;

CREATE OR REPLACE FUNCTION public.kyora_affinity_request(p_actor TEXT, p_target TEXT, p_kind TEXT)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_enabled BOOLEAN;
  v_last TIMESTAMPTZ;
  v_id UUID;
  v_limit INTEGER;
BEGIN
  IF p_actor = p_target THEN RETURN jsonb_build_object('ok', false, 'error', 'Kamu tidak bisa mengirim permintaan ke diri sendiri.'); END IF;
  IF p_kind IS NULL OR p_kind NOT IN ('partner', 'friend', 'sibling', 'trusted') THEN RETURN jsonb_build_object('ok', false, 'error', 'Jenis hubungan tidak dikenal.'); END IF;
  v_limit := CASE p_kind WHEN 'partner' THEN 1 ELSE 5 END;
  PERFORM id FROM public.users WHERE id IN (p_actor, p_target) ORDER BY id FOR UPDATE;
  IF (SELECT count(*) FROM public.users WHERE id IN (p_actor, p_target)) <> 2 THEN
    RETURN jsonb_build_object('ok', false, 'error', 'Akun tidak ditemukan.');
  END IF;
  SELECT affinity_requests_enabled INTO v_enabled FROM public.users WHERE id = p_target;
  IF NOT COALESCE(v_enabled, TRUE) THEN RETURN jsonb_build_object('ok', false, 'error', 'Pengguna ini sedang tidak menerima permintaan afinitas.'); END IF;
  IF EXISTS (SELECT 1 FROM public.affinity_relationships WHERE LEAST(from_user_id, to_user_id) = LEAST(p_actor, p_target) AND GREATEST(from_user_id, to_user_id) = GREATEST(p_actor, p_target) AND status IN ('pending', 'accepted')) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'Sudah ada permintaan atau hubungan aktif dengan pengguna ini.');
  END IF;
  SELECT max(closed_at) INTO v_last FROM public.affinity_relationships
    WHERE LEAST(from_user_id, to_user_id) = LEAST(p_actor, p_target)
      AND GREATEST(from_user_id, to_user_id) = GREATEST(p_actor, p_target)
      AND status IN ('declined', 'ended');
  IF v_last IS NOT NULL AND v_last > now() - interval '24 hours' THEN
    RETURN jsonb_build_object('ok', false, 'error', 'Tunggu 24 jam setelah penolakan atau hubungan berakhir untuk mengirim permintaan baru.');
  END IF;
  IF (SELECT count(*) FROM public.affinity_relationships WHERE status = 'accepted' AND kind = p_kind AND (from_user_id = p_actor OR to_user_id = p_actor)) >= v_limit
     OR (SELECT count(*) FROM public.affinity_relationships WHERE status = 'accepted' AND kind = p_kind AND (from_user_id = p_target OR to_user_id = p_target)) >= v_limit THEN
    RETURN jsonb_build_object('ok', false, 'error', 'Slot untuk jenis hubungan ini sudah penuh.');
  END IF;
  INSERT INTO public.affinity_relationships(from_user_id, to_user_id, kind)
    VALUES (p_actor, p_target, p_kind) RETURNING id INTO v_id;
  RETURN jsonb_build_object('ok', true, 'id', v_id);
EXCEPTION WHEN unique_violation THEN
  RETURN jsonb_build_object('ok', false, 'error', 'Sudah ada permintaan atau hubungan aktif dengan pengguna ini.');
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_affinity_decide(p_actor TEXT, p_id UUID, p_accept BOOLEAN)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_row public.affinity_relationships%ROWTYPE;
  v_limit INTEGER;
BEGIN
  SELECT * INTO v_row FROM public.affinity_relationships WHERE id = p_id;
  IF NOT FOUND THEN RETURN jsonb_build_object('ok', false, 'error', 'Permintaan tidak ditemukan.'); END IF;
  PERFORM id FROM public.users WHERE id IN (v_row.from_user_id, v_row.to_user_id) ORDER BY id FOR UPDATE;
  SELECT * INTO v_row FROM public.affinity_relationships WHERE id = p_id FOR UPDATE;
  IF v_row.to_user_id <> p_actor OR v_row.status <> 'pending' THEN RETURN jsonb_build_object('ok', false, 'error', 'Permintaan ini sudah tidak tersedia.'); END IF;
  IF NOT p_accept THEN
    UPDATE public.affinity_relationships SET status = 'declined', updated_at = now(), closed_at = now() WHERE id = p_id;
    RETURN jsonb_build_object('ok', true, 'status', 'declined', 'other_id', v_row.from_user_id);
  END IF;
  v_limit := CASE v_row.kind WHEN 'partner' THEN 1 ELSE 5 END;
  IF (SELECT count(*) FROM public.affinity_relationships WHERE status = 'accepted' AND kind = v_row.kind AND (from_user_id = v_row.from_user_id OR to_user_id = v_row.from_user_id)) >= v_limit
     OR (SELECT count(*) FROM public.affinity_relationships WHERE status = 'accepted' AND kind = v_row.kind AND (from_user_id = v_row.to_user_id OR to_user_id = v_row.to_user_id)) >= v_limit THEN
    RETURN jsonb_build_object('ok', false, 'error', 'Slot untuk jenis hubungan ini sudah penuh.');
  END IF;
  UPDATE public.affinity_relationships SET status = 'accepted', updated_at = now(), closed_at = NULL WHERE id = p_id;
  RETURN jsonb_build_object('ok', true, 'status', 'accepted', 'other_id', v_row.from_user_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_affinity_cancel(p_actor TEXT, p_id UUID)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_other TEXT;
BEGIN
  UPDATE public.affinity_relationships SET status = 'cancelled', updated_at = now(), closed_at = now()
    WHERE id = p_id AND from_user_id = p_actor AND status = 'pending' RETURNING to_user_id INTO v_other;
  IF v_other IS NULL THEN RETURN jsonb_build_object('ok', false, 'error', 'Permintaan ini sudah tidak tersedia.'); END IF;
  RETURN jsonb_build_object('ok', true, 'status', 'cancelled', 'other_id', v_other);
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_affinity_end(p_actor TEXT, p_id UUID)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_row public.affinity_relationships%ROWTYPE;
BEGIN
  SELECT * INTO v_row FROM public.affinity_relationships WHERE id = p_id;
  IF NOT FOUND OR v_row.status <> 'accepted' OR p_actor NOT IN (v_row.from_user_id, v_row.to_user_id) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'Hubungan ini sudah tidak tersedia.');
  END IF;
  PERFORM id FROM public.users WHERE id IN (v_row.from_user_id, v_row.to_user_id) ORDER BY id FOR UPDATE;
  UPDATE public.affinity_relationships SET status = 'ended', updated_at = now(), closed_at = now()
    WHERE id = p_id AND status = 'accepted';
  IF NOT FOUND THEN RETURN jsonb_build_object('ok', false, 'error', 'Hubungan ini sudah tidak tersedia.'); END IF;
  RETURN jsonb_build_object('ok', true, 'status', 'ended', 'other_id', CASE WHEN p_actor = v_row.from_user_id THEN v_row.to_user_id ELSE v_row.from_user_id END);
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_affinity_preferences(p_actor TEXT, p_public BOOLEAN, p_requests BOOLEAN)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  UPDATE public.users SET affinity_public = p_public, affinity_requests_enabled = p_requests WHERE id = p_actor;
  IF NOT FOUND THEN RETURN jsonb_build_object('ok', false, 'error', 'Profil tidak ditemukan.'); END IF;
  RETURN jsonb_build_object('ok', true, 'public', p_public, 'requests_enabled', p_requests);
END;
$$;

REVOKE ALL ON FUNCTION public.kyora_affinity_request(TEXT, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_affinity_decide(TEXT, UUID, BOOLEAN) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_affinity_cancel(TEXT, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_affinity_end(TEXT, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_affinity_preferences(TEXT, BOOLEAN, BOOLEAN) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_affinity_request(TEXT, TEXT, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_affinity_decide(TEXT, UUID, BOOLEAN) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_affinity_cancel(TEXT, UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_affinity_end(TEXT, UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_affinity_preferences(TEXT, BOOLEAN, BOOLEAN) TO service_role;

NOTIFY pgrst, 'reload schema';
