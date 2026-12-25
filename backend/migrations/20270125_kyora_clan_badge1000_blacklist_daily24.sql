-- Kyora · Clan · Badge sampai Lv 1000, Blacklist clan, Klaim harian baru bergabung 24 jam.
--  1. Badge: 20 style (satu style baru tiap 50 level, Lv 1 – Lv 1000); peringkat I–V naik tiap 10 level.
--  2. Blacklist per clan: Leader/Officer bisa blacklist user; user yang diblacklist tidak bisa gabung
--     (langsung / lewat undangan) dan tidak bisa diundang sampai blacklist dicabut.
--  3. Klaim harian: anggota baru harus menunggu 24 jam sejak bergabung.
--  4. Kapasitas anggota & kuota officer ikut naik seiring level (disinkronkan ulang untuk semua clan).
-- Aman dijalankan berulang.
SELECT pg_advisory_xact_lock(20270125);

-- ------------------------------------------------------------ 1. badge 20 style ----
CREATE OR REPLACE FUNCTION public.kyora_clan_badge_tier(p_level INTEGER)
RETURNS TEXT LANGUAGE sql IMMUTABLE AS $$
  SELECT (ARRAY[
    'bulat', 'perisai', 'bintang', 'kristal', 'mahkota',
    'safir', 'zamrud', 'rubi', 'topaz', 'opal',
    'kobalt', 'giok', 'amber', 'obsidian', 'aurora',
    'nova', 'galaksi', 'petir', 'fajar', 'abadi'
  ])[least(20, greatest(1, coalesce(p_level, 1)) / 50 + 1)];
$$;

-- ------------------------------------------------------------- 2. blacklist ----
CREATE TABLE IF NOT EXISTS public.clan_blacklist (
  clan_id    UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  user_id    TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  reason     TEXT NOT NULL DEFAULT '',
  banned_by  TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (clan_id, user_id)
);
CREATE INDEX IF NOT EXISTS clan_blacklist_user_idx ON public.clan_blacklist (user_id);
ALTER TABLE public.clan_blacklist ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.clan_blacklist FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_blacklist TO service_role;

CREATE OR REPLACE FUNCTION public.kyora_clan_is_blacklisted(p_clan_id UUID, p_user_id TEXT)
RETURNS BOOLEAN LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (SELECT 1 FROM public.clan_blacklist WHERE clan_id = p_clan_id AND user_id = p_user_id);
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_blacklist_add(
  p_actor TEXT,
  p_clan_id UUID,
  p_target_id TEXT,
  p_reason TEXT DEFAULT ''
)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_actor_role TEXT;
  v_target_role TEXT;
BEGIN
  IF p_actor = p_target_id THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Tidak bisa memblacklist diri sendiri.');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.clans WHERE id = p_clan_id AND status = 'active') THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.users WHERE id = p_target_id) THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Pengguna tidak ditemukan.');
  END IF;

  SELECT role INTO v_actor_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_actor_role IS NULL OR NOT public.kyora_clan_has_perm(v_actor_role, 'kick_member') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin memblacklist pengguna.');
  END IF;

  SELECT role INTO v_target_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_target_id FOR UPDATE;
  IF v_target_role = 'leader' THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Leader tidak bisa diblacklist.');
  END IF;
  IF v_target_role = 'officer' AND v_actor_role <> 'leader' THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Officer hanya bisa diblacklist oleh Leader.');
  END IF;

  INSERT INTO public.clan_blacklist (clan_id, user_id, reason, banned_by)
  VALUES (p_clan_id, p_target_id, left(btrim(coalesce(p_reason, '')), 200), p_actor)
  ON CONFLICT (clan_id, user_id) DO UPDATE SET
    reason = EXCLUDED.reason, banned_by = EXCLUDED.banned_by, created_at = now();

  -- Bila masih anggota: keluarkan dari clan.
  IF v_target_role IS NOT NULL THEN
    PERFORM public.kyora_clan_do_kick(p_clan_id, p_actor, p_target_id, v_target_role);
  END IF;

  -- Batalkan undangan aktif ke user ini dari clan ini.
  UPDATE public.clan_invites SET status = 'cancelled', responded_at = now()
  WHERE clan_id = p_clan_id AND invitee_id = p_target_id AND status = 'pending';

  INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata, category)
  VALUES (p_clan_id, p_actor, 'member_kicked', p_target_id,
    'Pengguna diblacklist dari clan.', jsonb_build_object('blacklist', true), 'member');

  RETURN jsonb_build_object('ok', true, 'user_id', p_target_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_blacklist_remove(
  p_actor TEXT,
  p_clan_id UUID,
  p_target_id TEXT
)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_actor_role TEXT;
BEGIN
  SELECT role INTO v_actor_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_actor_role IS NULL OR NOT public.kyora_clan_has_perm(v_actor_role, 'kick_member') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin mencabut blacklist.');
  END IF;
  DELETE FROM public.clan_blacklist WHERE clan_id = p_clan_id AND user_id = p_target_id;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Pengguna tidak ada di blacklist.');
  END IF;
  RETURN jsonb_build_object('ok', true, 'user_id', p_target_id);
END;
$$;

-- Jaring pengaman: apa pun jalur masuknya, user yang diblacklist tidak bisa jadi anggota.
CREATE OR REPLACE FUNCTION public.kyora_clan_trg_blacklist_guard()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF EXISTS (SELECT 1 FROM public.clan_blacklist WHERE clan_id = NEW.clan_id AND user_id = NEW.user_id)
     AND NEW.role <> 'leader' THEN
    RAISE EXCEPTION 'Kamu diblacklist dari clan ini dan tidak bisa bergabung sampai blacklist dicabut.';
  END IF;
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS trg_clan_blacklist_guard ON public.clan_members;
CREATE TRIGGER trg_clan_blacklist_guard
BEFORE INSERT ON public.clan_members
FOR EACH ROW EXECUTE FUNCTION public.kyora_clan_trg_blacklist_guard();

-- Gabung langsung: cek blacklist.
CREATE OR REPLACE FUNCTION public.kyora_clan_join(
  p_actor TEXT,
  p_clan_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_clan public.clans%ROWTYPE;
  v_count INTEGER;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.users WHERE id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Akun pengguna tidak ditemukan.');
  END IF;

  SELECT * INTO v_clan FROM public.clans WHERE id = p_clan_id FOR UPDATE;
  IF NOT FOUND OR v_clan.status <> 'active' THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  IF public.kyora_clan_is_blacklisted(p_clan_id, p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 403,
      'error', 'Kamu diblacklist dari clan ini dan tidak bisa bergabung sampai blacklist dicabut.');
  END IF;

  IF v_clan.membership_type <> 'public' THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Clan ini tidak terbuka untuk gabung langsung.');
  END IF;

  IF coalesce(v_clan.min_level, 1) > public.kyora_user_level(p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 403,
      'error', 'Syarat masuk: minimal Level ' || v_clan.min_level || '. Levelmu saat ini ' || public.kyora_user_level(p_actor) || '.');
  END IF;

  IF EXISTS (SELECT 1 FROM public.clan_members WHERE user_id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Kamu sudah tergabung di sebuah clan.');
  END IF;

  IF public.kyora_clan_rejoin_sisa(p_actor, p_clan_id) > 0 THEN
    RETURN jsonb_build_object('ok', false, 'status', 403,
      'error', 'Kamu baru keluar/dikeluarkan dari clan ini. Tunggu ' || public.kyora_clan_rejoin_teks(p_actor, p_clan_id) || ' lagi untuk bergabung kembali ke clan ini.');
  END IF;

  SELECT count(*) INTO v_count FROM public.clan_members WHERE clan_id = p_clan_id;
  IF v_count >= v_clan.max_members THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Clan sudah penuh.');
  END IF;

  INSERT INTO public.clan_members (clan_id, user_id, role) VALUES (p_clan_id, p_actor, 'member');

  UPDATE public.clan_join_requests
  SET status = 'cancelled', decided_at = now()
  WHERE user_id = p_actor AND status = 'pending';

  UPDATE public.clan_invites
  SET status = 'cancelled', responded_at = now()
  WHERE invitee_id = p_actor AND status = 'pending';

  RETURN jsonb_build_object('ok', true, 'clan_id', p_clan_id, 'role', 'member');
EXCEPTION
  WHEN unique_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Kamu sudah tergabung di sebuah clan.');
END;
$$;

-- Terima undangan: cek blacklist.
CREATE OR REPLACE FUNCTION public.kyora_clan_respond_invite(
  p_actor TEXT,
  p_invite_id UUID,
  p_accept BOOLEAN
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_inv public.clan_invites%ROWTYPE;
  v_clan public.clans%ROWTYPE;
  v_count INTEGER;
BEGIN
  SELECT * INTO v_inv FROM public.clan_invites WHERE id = p_invite_id FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Undangan tidak ditemukan.');
  END IF;

  IF v_inv.invitee_id <> p_actor THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Undangan ini bukan untuk kamu.');
  END IF;

  IF v_inv.status <> 'pending' THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Undangan ini sudah tidak berlaku.');
  END IF;

  IF v_inv.expires_at <= now() THEN
    UPDATE public.clan_invites SET status = 'expired', responded_at = now() WHERE id = p_invite_id;
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Undangan sudah kedaluwarsa.');
  END IF;

  IF NOT p_accept THEN
    UPDATE public.clan_invites SET status = 'declined', responded_at = now() WHERE id = p_invite_id;
    RETURN jsonb_build_object('ok', true, 'status', 'declined', 'clan_id', v_inv.clan_id);
  END IF;

  SELECT * INTO v_clan FROM public.clans WHERE id = v_inv.clan_id FOR UPDATE;
  IF NOT FOUND OR v_clan.status <> 'active' THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan sudah tidak aktif.');
  END IF;

  IF public.kyora_clan_is_blacklisted(v_inv.clan_id, p_actor) THEN
    UPDATE public.clan_invites SET status = 'cancelled', responded_at = now() WHERE id = p_invite_id;
    RETURN jsonb_build_object('ok', false, 'status', 403,
      'error', 'Kamu diblacklist dari clan ini dan tidak bisa bergabung sampai blacklist dicabut.');
  END IF;

  IF EXISTS (SELECT 1 FROM public.clan_members WHERE user_id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Kamu sudah tergabung di sebuah clan.');
  END IF;

  IF coalesce(v_clan.min_level, 1) > public.kyora_user_level(p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 403,
      'error', 'Syarat masuk: minimal Level ' || v_clan.min_level || '. Levelmu saat ini ' || public.kyora_user_level(p_actor) || '.');
  END IF;

  IF public.kyora_clan_rejoin_sisa(p_actor, v_inv.clan_id) > 0 THEN
    RETURN jsonb_build_object('ok', false, 'status', 403,
      'error', 'Kamu baru keluar/dikeluarkan dari clan ini. Tunggu ' || public.kyora_clan_rejoin_teks(p_actor, v_inv.clan_id) || ' lagi untuk bergabung kembali ke clan ini.');
  END IF;

  SELECT count(*) INTO v_count FROM public.clan_members WHERE clan_id = v_inv.clan_id;
  IF v_count >= v_clan.max_members THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Clan sudah penuh.');
  END IF;

  INSERT INTO public.clan_members (clan_id, user_id, role) VALUES (v_inv.clan_id, p_actor, 'member');
  UPDATE public.clan_invites SET status = 'accepted', responded_at = now() WHERE id = p_invite_id;

  UPDATE public.clan_join_requests
  SET status = 'cancelled', decided_at = now()
  WHERE user_id = p_actor AND status = 'pending';

  UPDATE public.clan_invites
  SET status = 'cancelled', responded_at = now()
  WHERE invitee_id = p_actor AND id <> p_invite_id AND status = 'pending';

  RETURN jsonb_build_object('ok', true, 'status', 'accepted', 'clan_id', v_inv.clan_id);
END;
$$;

-- Undang: tidak bisa mengundang user yang diblacklist.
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

  IF public.kyora_clan_is_blacklisted(p_clan_id, p_invitee_id) THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Pengguna ini diblacklist dari clan. Cabut blacklist dulu untuk mengundang.');
  END IF;

  IF EXISTS (SELECT 1 FROM public.clan_members WHERE user_id = p_invitee_id) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Pengguna tersebut sudah tergabung di sebuah clan.');
  END IF;

  SELECT count(*) INTO v_count FROM public.clan_members WHERE clan_id = p_clan_id;
  IF v_count >= v_clan.max_members THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Clan sudah penuh.');
  END IF;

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

-- -------------------------------------------- 3. klaim harian: tunggu 24 jam ----
CREATE OR REPLACE FUNCTION public.kyora_clan_claim_daily(
  p_actor TEXT,
  p_clan_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_today DATE := (now() AT TIME ZONE 'Asia/Jakarta')::date;
  v_level INTEGER;
  v_role TEXT;
  v_joined TIMESTAMPTZ;
  v_sisa INTEGER;
  v_menit INTEGER;
  v_total_donated BIGINT;
  v_grade INTEGER;
  v_role_bonus INTEGER;
  v_base BIGINT;
  v_reward_kyrstal BIGINT;
  v_reward_xp BIGINT;
  v_prog_res JSONB;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.clans WHERE id = p_clan_id AND status = 'active') THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  SELECT role, joined_at INTO v_role, v_joined
  FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu bukan anggota clan ini.');
  END IF;

  -- Anggota baru harus menunggu 24 jam sejak bergabung.
  IF v_joined + interval '24 hours' > now() THEN
    v_sisa := ceil(extract(epoch FROM (v_joined + interval '24 hours' - now())))::INTEGER;
    v_menit := ceil(v_sisa / 60.0)::INTEGER;
    RETURN jsonb_build_object('ok', false, 'status', 403,
      'error', format('Kamu baru bergabung. Hadiah harian bisa diklaim %s jam %s menit lagi.',
        v_menit / 60, v_menit % 60),
      'wait_seconds', v_sisa);
  END IF;

  SELECT level INTO v_level FROM public.clan_progression WHERE clan_id = p_clan_id;
  v_level := coalesce(v_level, 1);
  SELECT coalesce(total_donated, 0) INTO v_total_donated
  FROM public.clan_member_contributions WHERE clan_id = p_clan_id AND user_id = p_actor;
  v_grade := public.kyora_clan_grade_for_donation(coalesce(v_total_donated, 0));
  v_role_bonus := public.kyora_clan_role_bonus_pct(v_role);
  v_base := public.kyora_clan_claim_base(v_level);
  v_reward_kyrstal := public.kyora_clan_claim_kyrstal(v_level, v_grade, v_role);
  v_reward_xp := 50 + (v_level - 1) * 10;

  INSERT INTO public.clan_daily_claims (
    user_id, claim_date, clan_id, reward_kyrstal, reward_xp
  ) VALUES (
    p_actor, v_today, p_clan_id, v_reward_kyrstal, v_reward_xp
  );

  INSERT INTO public.user_kyrstal (user_id, saldo, total_didapat)
  VALUES (p_actor, v_reward_kyrstal, v_reward_kyrstal)
  ON CONFLICT (user_id) DO UPDATE SET
    saldo = public.user_kyrstal.saldo + v_reward_kyrstal,
    total_didapat = public.user_kyrstal.total_didapat + v_reward_kyrstal,
    updated_at = now();

  v_prog_res := public.kyora_clan_add_xp_internal(p_clan_id, p_actor, v_reward_xp, 0);

  RETURN jsonb_build_object(
    'ok', true,
    'claim_date', v_today,
    'base_kyrstal', v_base,
    'grade', v_grade,
    'grade_bonus_pct', v_grade,
    'role_bonus_pct', v_role_bonus,
    'reward_kyrstal', v_reward_kyrstal,
    'reward_xp', v_reward_xp,
    'progression', v_prog_res
  );
EXCEPTION
  WHEN unique_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Hadiah harian clan hari ini sudah diklaim.');
END;
$$;

-- ------------------- 4. kapasitas anggota & kuota officer ikut level (sinkron ulang) ----
UPDATE public.clans c
SET max_members = public.kyora_clan_max_members_for_level(
  coalesce((SELECT p.level FROM public.clan_progression p WHERE p.clan_id = c.id), 1)
)
WHERE c.max_members IS DISTINCT FROM public.kyora_clan_max_members_for_level(
  coalesce((SELECT p.level FROM public.clan_progression p WHERE p.clan_id = c.id), 1)
);

REVOKE ALL ON FUNCTION public.kyora_clan_is_blacklisted(UUID, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_blacklist_add(TEXT, UUID, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_blacklist_remove(TEXT, UUID, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_join(TEXT, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_respond_invite(TEXT, UUID, BOOLEAN) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_invite(TEXT, UUID, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_claim_daily(TEXT, UUID) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_is_blacklisted(UUID, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_blacklist_add(TEXT, UUID, TEXT, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_blacklist_remove(TEXT, UUID, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_join(TEXT, UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_respond_invite(TEXT, UUID, BOOLEAN) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_invite(TEXT, UUID, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_claim_daily(TEXT, UUID) TO service_role;

NOTIFY pgrst, 'reload schema';
