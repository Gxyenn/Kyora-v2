-- Kyora · Clan · Badge level & undangan:
--  1. Style badge baru terbuka tiap kelipatan 50 level (Lv 1 / 50 / 100 / 150 / 200); level maksimal jadi 250.
--     Di dalam satu style, peringkat badge (I–V) naik tiap 10 level (dihitung di sisi klien & API).
--  2. Batas maksimal undangan aktif dihapus (kolom dibiarkan demi kompatibilitas, nilainya tidak dipakai).
-- Aman dijalankan berulang.
SELECT pg_advisory_xact_lock(20270119);

CREATE OR REPLACE FUNCTION public.kyora_clan_level_for_xp(p_xp BIGINT)
RETURNS INTEGER LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE
  v_lvl INTEGER := 1;
  v_xp BIGINT := greatest(coalesce(p_xp, 0), 0);
BEGIN
  WHILE v_lvl < 250 AND v_xp >= (500::BIGINT * v_lvl * (v_lvl + 1)) LOOP
    v_lvl := v_lvl + 1;
  END LOOP;
  RETURN v_lvl;
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_badge_tier(p_level INTEGER)
RETURNS TEXT LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE
    WHEN coalesce(p_level, 1) >= 200 THEN 'mahkota'
    WHEN coalesce(p_level, 1) >= 150 THEN 'kristal'
    WHEN coalesce(p_level, 1) >= 100 THEN 'bintang'
    WHEN coalesce(p_level, 1) >= 50 THEN 'perisai'
    ELSE 'bulat'
  END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_invite(
  p_actor TEXT,
  p_clan_id UUID,
  p_invitee_id TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_clan public.clans%ROWTYPE;
  v_settings public.clan_settings%ROWTYPE;
  v_role TEXT;
  v_count INTEGER;
  v_last_invite TIMESTAMPTZ;
  v_sisa INTEGER;
  v_invite_id UUID;
BEGIN
  IF p_actor = p_invitee_id THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Tidak bisa mengundang diri sendiri.');
  END IF;

  SELECT * INTO v_clan FROM public.clans WHERE id = p_clan_id FOR UPDATE;
  IF NOT FOUND OR v_clan.status <> 'active' THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL OR NOT public.kyora_clan_has_perm(v_role, 'invite_member') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin mengundang anggota.');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.users WHERE id = p_invitee_id) THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Pengguna yang diundang tidak ditemukan.');
  END IF;

  IF EXISTS (SELECT 1 FROM public.clan_members WHERE user_id = p_invitee_id) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Pengguna tersebut sudah tergabung di sebuah clan.');
  END IF;

  SELECT count(*) INTO v_count FROM public.clan_members WHERE clan_id = p_clan_id;
  IF v_count >= v_clan.max_members THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Clan sudah penuh.');
  END IF;

  -- Kedaluwarsakan undangan lama lebih dulu.
  UPDATE public.clan_invites
  SET status = 'expired', responded_at = now()
  WHERE clan_id = p_clan_id AND status = 'pending' AND expires_at <= now();

  INSERT INTO public.clan_settings (clan_id) VALUES (p_clan_id) ON CONFLICT DO NOTHING;
  SELECT * INTO v_settings FROM public.clan_settings WHERE clan_id = p_clan_id;

  IF v_settings.invite_cooldown_seconds > 0 THEN
    SELECT max(created_at) INTO v_last_invite FROM public.clan_invites WHERE inviter_id = p_actor;
    IF v_last_invite IS NOT NULL AND v_last_invite + make_interval(secs => v_settings.invite_cooldown_seconds) > now() THEN
      v_sisa := ceil(extract(epoch FROM (v_last_invite + make_interval(secs => v_settings.invite_cooldown_seconds) - now())))::INTEGER;
      RETURN jsonb_build_object('ok', false, 'status', 429, 'error', format('Sabar ya — tunggu %s detik sebelum mengirim undangan lagi.', greatest(v_sisa, 1)));
    END IF;
  END IF;

  INSERT INTO public.clan_invites (clan_id, inviter_id, invitee_id)
  VALUES (p_clan_id, p_actor, p_invitee_id)
  RETURNING id INTO v_invite_id;

  RETURN jsonb_build_object('ok', true, 'invite_id', v_invite_id, 'status', 'pending');
EXCEPTION
  WHEN unique_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Undangan untuk pengguna ini masih aktif.');
END;
$$;
