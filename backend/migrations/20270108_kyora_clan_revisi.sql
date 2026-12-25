-- Kyora · Clan · Revisi: validasi syarat masuk di semua jalur, status suspend/hapus,
-- pengaturan ekonomi & gacha khusus admin, dan audit log tindakan administrator.
-- Aman dijalankan berulang. Tidak ada DROP/TRUNCATE/DELETE data pengguna.
SELECT pg_advisory_xact_lock(20270108);

-- ------------------------------------------------------- status clan & kolom moderasi ----
ALTER TABLE public.clans DROP CONSTRAINT IF EXISTS clans_status_check;
ALTER TABLE public.clans ADD CONSTRAINT clans_status_check
  CHECK (status IN ('active', 'suspended', 'disbanded', 'deleted'));

ALTER TABLE public.clans ADD COLUMN IF NOT EXISTS suspended_at TIMESTAMPTZ;
ALTER TABLE public.clans ADD COLUMN IF NOT EXISTS suspended_reason TEXT NOT NULL DEFAULT '';
ALTER TABLE public.clans ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ;
ALTER TABLE public.clans ADD COLUMN IF NOT EXISTS deleted_reason TEXT NOT NULL DEFAULT '';

-- ------------------------------------------------- pengaturan ekonomi & gacha admin ----
CREATE TABLE IF NOT EXISTS public.clan_admin_settings (
  id                  INTEGER PRIMARY KEY CHECK (id = 1),
  create_cost_kyrstal INTEGER NOT NULL DEFAULT 1000 CHECK (create_cost_kyrstal BETWEEN 0 AND 1000000),
  create_min_level    INTEGER NOT NULL DEFAULT 20 CHECK (create_min_level BETWEEN 1 AND 99999),
  daily_base_limit    INTEGER NOT NULL DEFAULT 100 CHECK (daily_base_limit BETWEEN 1 AND 100000),
  daily_grade_bonus   INTEGER NOT NULL DEFAULT 50 CHECK (daily_grade_bonus BETWEEN 0 AND 10000),
  gacha_cost_single   INTEGER NOT NULL DEFAULT 100 CHECK (gacha_cost_single BETWEEN 1 AND 1000000),
  gacha_cost_ten      INTEGER NOT NULL DEFAULT 900 CHECK (gacha_cost_ten BETWEEN 1 AND 10000000),
  pity_legendary      INTEGER NOT NULL DEFAULT 50 CHECK (pity_legendary BETWEEN 1 AND 1000),
  pity_mythic         INTEGER NOT NULL DEFAULT 100 CHECK (pity_mythic BETWEEN 1 AND 1000),
  updated_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
  CHECK (pity_mythic >= pity_legendary)
);
INSERT INTO public.clan_admin_settings (id) VALUES (1) ON CONFLICT (id) DO NOTHING;

-- ------------------------------------------------------------------- audit log admin ----
CREATE TABLE IF NOT EXISTS public.clan_admin_audit (
  id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  actor      TEXT NOT NULL DEFAULT 'panel',
  action     TEXT NOT NULL,
  clan_id    UUID REFERENCES public.clans(id) ON DELETE SET NULL,
  clan_name  TEXT NOT NULL DEFAULT '',
  reason     TEXT NOT NULL DEFAULT '',
  metadata   JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS clan_admin_audit_created_idx
  ON public.clan_admin_audit (created_at DESC, id DESC);
CREATE INDEX IF NOT EXISTS clan_admin_audit_clan_idx
  ON public.clan_admin_audit (clan_id, created_at DESC);

-- ------------------------------------------- fungsi ekonomi membaca pengaturan admin ----
CREATE OR REPLACE FUNCTION public.kyora_clan_daily_limit(p_grade INTEGER)
RETURNS BIGINT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT coalesce((SELECT daily_base_limit FROM public.clan_admin_settings WHERE id = 1), 100)::BIGINT
       + coalesce((SELECT daily_grade_bonus FROM public.clan_admin_settings WHERE id = 1), 50)::BIGINT
         * greatest(coalesce(p_grade, 0), 0);
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_gacha_cost(p_count INTEGER)
RETURNS BIGINT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT CASE WHEN p_count = 10
    THEN coalesce((SELECT gacha_cost_ten FROM public.clan_admin_settings WHERE id = 1), 900)::BIGINT
    ELSE coalesce((SELECT gacha_cost_single FROM public.clan_admin_settings WHERE id = 1), 100)::BIGINT
  END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_gacha_rarity(p_roll DOUBLE PRECISION, p_pity_leg INTEGER, p_pity_myth INTEGER)
RETURNS TEXT
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_leg INTEGER := greatest(coalesce((SELECT pity_legendary FROM public.clan_admin_settings WHERE id = 1), 50), 1);
  v_myth INTEGER := greatest(coalesce((SELECT pity_mythic FROM public.clan_admin_settings WHERE id = 1), 100), 1);
BEGIN
  -- Pity: Mythic di pull ke-N, Legendary di pull ke-N (counter = pull sejak hit terakhir).
  IF coalesce(p_pity_myth, 0) >= v_myth - 1 THEN RETURN 'M'; END IF;
  IF coalesce(p_pity_leg, 0) >= v_leg - 1 THEN RETURN 'L'; END IF;
  IF p_roll < 0.60 THEN RETURN 'C';
  ELSIF p_roll < 0.85 THEN RETURN 'R';
  ELSIF p_roll < 0.95 THEN RETURN 'E';
  ELSIF p_roll < 0.99 THEN RETURN 'L';
  ELSE RETURN 'M';
  END IF;
END;
$$;

-- ------------------------------------------------ create clan membaca pengaturan admin ----
CREATE OR REPLACE FUNCTION public.kyora_clan_create(
  p_actor TEXT,
  p_name TEXT,
  p_tag TEXT,
  p_description TEXT DEFAULT '',
  p_logo_url TEXT DEFAULT '',
  p_banner_url TEXT DEFAULT '',
  p_membership_type TEXT DEFAULT 'public',
  p_max_members INTEGER DEFAULT 30
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_clan_id UUID;
  v_name TEXT := btrim(coalesce(p_name, ''));
  v_tag TEXT := upper(btrim(coalesce(p_tag, '')));
  v_saldo BIGINT;
  v_biaya BIGINT;
  v_level_min INTEGER;
BEGIN
  IF p_actor IS NULL OR btrim(p_actor) = '' THEN
    RETURN jsonb_build_object('ok', false, 'status', 401, 'error', 'Login Google diperlukan');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.users WHERE id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Akun pengguna tidak ditemukan.');
  END IF;

  IF EXISTS (SELECT 1 FROM public.clan_members WHERE user_id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Kamu sudah tergabung di sebuah clan.');
  END IF;

  IF public.kyora_clan_cooldown_sisa(p_actor) > 0 THEN
    RETURN jsonb_build_object('ok', false, 'status', 403,
      'error', 'Kamu baru keluar dari clan. Tunggu ' || public.kyora_clan_cooldown_teks(p_actor) || ' lagi sebelum bergabung/membuat clan.');
  END IF;

  IF EXISTS (SELECT 1 FROM public.clans WHERE status = 'active' AND lower(btrim(name)) = lower(v_name)) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Nama clan sudah dipakai.');
  END IF;

  IF EXISTS (SELECT 1 FROM public.clans WHERE status = 'active' AND upper(tag) = v_tag) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Tag clan sudah dipakai.');
  END IF;

  SELECT coalesce((SELECT create_cost_kyrstal FROM public.clan_admin_settings WHERE id = 1), 1000),
         coalesce((SELECT create_min_level FROM public.clan_admin_settings WHERE id = 1), 20)
    INTO v_biaya, v_level_min;

  IF public.kyora_user_level(p_actor) < v_level_min THEN
    RETURN jsonb_build_object('ok', false, 'status', 403,
      'error', 'Membuat clan butuh Level ' || v_level_min || '. Levelmu saat ini ' || public.kyora_user_level(p_actor) || '.');
  END IF;

  INSERT INTO public.user_kyrstal (user_id, saldo, total_didapat) VALUES (p_actor, 0, 0) ON CONFLICT DO NOTHING;
  SELECT saldo INTO v_saldo FROM public.user_kyrstal WHERE user_id = p_actor FOR UPDATE;
  IF coalesce(v_saldo, 0) < v_biaya THEN
    RETURN jsonb_build_object('ok', false, 'status', 409,
      'error', 'Membuat clan butuh ' || v_biaya || ' Kyrstal. Saldomu ' || coalesce(v_saldo, 0) || '.');
  END IF;
  IF v_biaya > 0 THEN
    UPDATE public.user_kyrstal SET saldo = saldo - v_biaya, updated_at = now() WHERE user_id = p_actor;
  END IF;

  INSERT INTO public.clans (
    name, tag, description, logo_url, banner_url, membership_type, max_members, created_by
  ) VALUES (
    v_name,
    v_tag,
    coalesce(p_description, ''),
    coalesce(p_logo_url, ''),
    coalesce(p_banner_url, ''),
    coalesce(p_membership_type, 'public'),
    coalesce(p_max_members, 30),
    p_actor
  )
  RETURNING id INTO v_clan_id;

  INSERT INTO public.clan_settings (clan_id) VALUES (v_clan_id);

  INSERT INTO public.clan_members (clan_id, user_id, role)
  VALUES (v_clan_id, p_actor, 'leader');

  RETURN jsonb_build_object('ok', true, 'clan_id', v_clan_id);
EXCEPTION
  WHEN unique_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Nama, tag, atau keanggotaan clan bentrok.');
  WHEN check_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Data clan tidak memenuhi batas validasi.');
END;
$$;

-- -------------------------------------- approve request: cek level minimal & cooldown ----
CREATE OR REPLACE FUNCTION public.kyora_clan_decide_request(
  p_actor TEXT,
  p_clan_id UUID,
  p_request_id UUID,
  p_approve BOOLEAN
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_clan public.clans%ROWTYPE;
  v_role TEXT;
  v_req public.clan_join_requests%ROWTYPE;
  v_count INTEGER;
BEGIN
  SELECT * INTO v_clan FROM public.clans WHERE id = p_clan_id FOR UPDATE;
  IF NOT FOUND OR v_clan.status <> 'active' THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL OR NOT public.kyora_clan_has_perm(v_role, 'review_requests') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin memproses permintaan bergabung.');
  END IF;

  SELECT * INTO v_req FROM public.clan_join_requests
  WHERE id = p_request_id AND clan_id = p_clan_id FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Permintaan bergabung tidak ditemukan.');
  END IF;

  IF v_req.status <> 'pending' THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Permintaan bergabung ini sudah diproses.');
  END IF;

  IF p_approve THEN
    IF EXISTS (SELECT 1 FROM public.clan_members WHERE user_id = v_req.user_id) THEN
      RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Pengguna tersebut sudah bergabung di clan lain.');
    END IF;

    IF coalesce(v_clan.min_level, 1) > public.kyora_user_level(v_req.user_id) THEN
      RETURN jsonb_build_object('ok', false, 'status', 409,
        'error', 'Calon anggota belum memenuhi syarat minimal Level ' || v_clan.min_level || '.');
    END IF;

    IF public.kyora_clan_cooldown_sisa(v_req.user_id) > 0 THEN
      RETURN jsonb_build_object('ok', false, 'status', 409,
        'error', 'Calon anggota masih dalam jeda 24 jam setelah keluar dari clan.');
    END IF;

    SELECT count(*) INTO v_count FROM public.clan_members WHERE clan_id = p_clan_id;
    IF v_count >= v_clan.max_members THEN
      RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Clan sudah penuh.');
    END IF;

    INSERT INTO public.clan_members (clan_id, user_id, role) VALUES (p_clan_id, v_req.user_id, 'member');
    UPDATE public.clan_join_requests
    SET status = 'approved', decided_by = p_actor, decided_at = now()
    WHERE id = p_request_id;

    UPDATE public.clan_join_requests
    SET status = 'cancelled', decided_at = now()
    WHERE user_id = v_req.user_id AND id <> p_request_id AND status = 'pending';

    UPDATE public.clan_invites
    SET status = 'cancelled', responded_at = now()
    WHERE invitee_id = v_req.user_id AND status = 'pending';

    RETURN jsonb_build_object('ok', true, 'status', 'approved', 'user_id', v_req.user_id);
  ELSE
    UPDATE public.clan_join_requests
    SET status = 'rejected', decided_by = p_actor, decided_at = now()
    WHERE id = p_request_id;

    RETURN jsonb_build_object('ok', true, 'status', 'rejected', 'user_id', v_req.user_id);
  END IF;
END;
$$;

-- --------------------------------------- terima undangan: cek level minimal clan ----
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

  IF EXISTS (SELECT 1 FROM public.clan_members WHERE user_id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Kamu sudah tergabung di sebuah clan.');
  END IF;

  IF coalesce(v_clan.min_level, 1) > public.kyora_user_level(p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 403,
      'error', 'Syarat masuk: minimal Level ' || v_clan.min_level || '. Levelmu saat ini ' || public.kyora_user_level(p_actor) || '.');
  END IF;

  IF public.kyora_clan_cooldown_sisa(p_actor) > 0 THEN
    RETURN jsonb_build_object('ok', false, 'status', 403,
      'error', 'Kamu baru keluar dari clan. Tunggu ' || public.kyora_clan_cooldown_teks(p_actor) || ' lagi sebelum bergabung/membuat clan.');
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

-- ------------------------------------------------------------ statistik untuk panel ----
CREATE OR REPLACE FUNCTION public.kyora_clan_admin_stats()
RETURNS JSONB
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT jsonb_build_object(
    'total_clans', (SELECT count(*) FROM public.clans),
    'active_clans', (SELECT count(*) FROM public.clans WHERE status = 'active'),
    'suspended_clans', (SELECT count(*) FROM public.clans WHERE status = 'suspended'),
    'deleted_clans', (SELECT count(*) FROM public.clans WHERE status = 'deleted'),
    'total_members', (SELECT count(*) FROM public.clan_members),
    'total_wallet_balance', coalesce((SELECT sum(balance) FROM public.clan_wallets), 0),
    'total_donations', coalesce((SELECT sum(amount) FROM public.clan_wallet_ledger WHERE tx_type = 'donation'), 0),
    'total_gacha_pulls', coalesce((SELECT sum(total_pulls) FROM public.clan_gacha_pity), 0),
    'pending_requests', coalesce((SELECT count(*) FROM public.clan_join_requests WHERE status = 'pending'), 0)
  );
$$;

-- --------------------------------------------------------------- aksi admin clan ----
CREATE OR REPLACE FUNCTION public.kyora_clan_admin_action(
  p_actor TEXT,
  p_action TEXT,
  p_clan_id UUID,
  p_reason TEXT DEFAULT '',
  p_payload JSONB DEFAULT '{}'::jsonb
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_clan public.clans%ROWTYPE;
  v_actor TEXT := coalesce(nullif(btrim(coalesce(p_actor, '')), ''), 'panel');
  v_reason TEXT := btrim(coalesce(p_reason, ''));
  v_removed INTEGER := 0;
  v_action TEXT;
BEGIN
  IF p_action NOT IN ('suspend', 'activate', 'delete') THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Aksi admin clan tidak dikenal.');
  END IF;

  SELECT * INTO v_clan FROM public.clans WHERE id = p_clan_id FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  IF p_action = 'suspend' THEN
    IF v_clan.status <> 'active' THEN
      RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Hanya clan aktif yang bisa di-suspend.');
    END IF;
    IF v_reason = '' THEN
      RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Alasan suspend wajib diisi.');
    END IF;
    UPDATE public.clans
    SET status = 'suspended', suspended_at = now(), suspended_reason = v_reason, updated_at = now()
    WHERE id = p_clan_id;
    INSERT INTO public.clan_leave_log (user_id, left_at)
    SELECT user_id, now() FROM public.clan_members WHERE clan_id = p_clan_id
    ON CONFLICT (user_id) DO UPDATE SET left_at = now();
    DELETE FROM public.clan_members WHERE clan_id = p_clan_id;
    GET DIAGNOSTICS v_removed = ROW_COUNT;
    UPDATE public.clan_join_requests SET status = 'cancelled', decided_at = now()
    WHERE clan_id = p_clan_id AND status = 'pending';
    UPDATE public.clan_invites SET status = 'cancelled', responded_at = now()
    WHERE clan_id = p_clan_id AND status = 'pending';
    v_action := 'suspend_clan';
  ELSIF p_action = 'activate' THEN
    IF v_clan.status = 'deleted' THEN
      RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Clan yang sudah dihapus tidak bisa diaktifkan.');
    END IF;
    IF v_clan.status = 'active' THEN
      RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Clan sudah aktif.');
    END IF;
    UPDATE public.clans
    SET status = 'active', suspended_at = NULL, suspended_reason = '', updated_at = now()
    WHERE id = p_clan_id;
    v_action := 'activate_clan';
  ELSE
    IF v_clan.status = 'deleted' THEN
      RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Clan sudah dihapus.');
    END IF;
    IF v_reason = '' THEN
      RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Alasan hapus clan wajib diisi.');
    END IF;
    UPDATE public.clans
    SET status = 'deleted', deleted_at = now(), deleted_reason = v_reason,
        suspended_at = NULL, suspended_reason = '', updated_at = now()
    WHERE id = p_clan_id;
    INSERT INTO public.clan_leave_log (user_id, left_at)
    SELECT user_id, now() FROM public.clan_members WHERE clan_id = p_clan_id
    ON CONFLICT (user_id) DO UPDATE SET left_at = now();
    DELETE FROM public.clan_members WHERE clan_id = p_clan_id;
    GET DIAGNOSTICS v_removed = ROW_COUNT;
    UPDATE public.clan_join_requests SET status = 'cancelled', decided_at = now()
    WHERE clan_id = p_clan_id AND status = 'pending';
    UPDATE public.clan_invites SET status = 'cancelled', responded_at = now()
    WHERE clan_id = p_clan_id AND status = 'pending';
    v_action := 'delete_clan';
  END IF;

  INSERT INTO public.clan_admin_audit (actor, action, clan_id, clan_name, reason, metadata)
  VALUES (v_actor, v_action, p_clan_id, v_clan.name, v_reason,
    jsonb_build_object('previous_status', v_clan.status, 'members_removed', v_removed, 'payload', coalesce(p_payload, '{}'::jsonb)));

  RETURN jsonb_build_object('ok', true, 'clan_id', p_clan_id, 'status',
    CASE WHEN p_action = 'suspend' THEN 'suspended' WHEN p_action = 'delete' THEN 'deleted' ELSE 'active' END,
    'members_removed', v_removed);
END;
$$;

-- ----------------------------------------------------- pengaturan ekonomi & gacha ----
CREATE OR REPLACE FUNCTION public.kyora_clan_admin_update_settings(
  p_actor TEXT,
  p_settings JSONB
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_old public.clan_admin_settings%ROWTYPE;
  v_new public.clan_admin_settings%ROWTYPE;
  v_actor TEXT := coalesce(nullif(btrim(coalesce(p_actor, '')), ''), 'panel');
BEGIN
  IF p_settings IS NULL OR jsonb_typeof(p_settings) <> 'object' THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Data pengaturan tidak valid.');
  END IF;

  SELECT * INTO v_old FROM public.clan_admin_settings WHERE id = 1 FOR UPDATE;
  IF NOT FOUND THEN
    INSERT INTO public.clan_admin_settings (id) VALUES (1) ON CONFLICT DO NOTHING;
    SELECT * INTO v_old FROM public.clan_admin_settings WHERE id = 1 FOR UPDATE;
  END IF;

  BEGIN
    v_new := v_old;
    IF p_settings ? 'create_cost_kyrstal' THEN v_new.create_cost_kyrstal := (p_settings->>'create_cost_kyrstal')::INTEGER; END IF;
    IF p_settings ? 'create_min_level' THEN v_new.create_min_level := (p_settings->>'create_min_level')::INTEGER; END IF;
    IF p_settings ? 'daily_base_limit' THEN v_new.daily_base_limit := (p_settings->>'daily_base_limit')::INTEGER; END IF;
    IF p_settings ? 'daily_grade_bonus' THEN v_new.daily_grade_bonus := (p_settings->>'daily_grade_bonus')::INTEGER; END IF;
    IF p_settings ? 'gacha_cost_single' THEN v_new.gacha_cost_single := (p_settings->>'gacha_cost_single')::INTEGER; END IF;
    IF p_settings ? 'gacha_cost_ten' THEN v_new.gacha_cost_ten := (p_settings->>'gacha_cost_ten')::INTEGER; END IF;
    IF p_settings ? 'pity_legendary' THEN v_new.pity_legendary := (p_settings->>'pity_legendary')::INTEGER; END IF;
    IF p_settings ? 'pity_mythic' THEN v_new.pity_mythic := (p_settings->>'pity_mythic')::INTEGER; END IF;
  EXCEPTION WHEN invalid_text_representation OR numeric_value_out_of_range THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Nilai pengaturan harus berupa angka yang valid.');
  END;

  IF v_new.create_cost_kyrstal < 0 OR v_new.create_cost_kyrstal > 1000000
     OR v_new.create_min_level < 1 OR v_new.create_min_level > 99999
     OR v_new.daily_base_limit < 1 OR v_new.daily_base_limit > 100000
     OR v_new.daily_grade_bonus < 0 OR v_new.daily_grade_bonus > 10000
     OR v_new.gacha_cost_single < 1 OR v_new.gacha_cost_single > 1000000
     OR v_new.gacha_cost_ten < 1 OR v_new.gacha_cost_ten > 10000000
     OR v_new.pity_legendary < 1 OR v_new.pity_legendary > 1000
     OR v_new.pity_mythic < 1 OR v_new.pity_mythic > 1000
     OR v_new.pity_mythic < v_new.pity_legendary THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Nilai pengaturan di luar batas (pity Mythic harus >= pity Legendary).');
  END IF;

  UPDATE public.clan_admin_settings SET
    create_cost_kyrstal = v_new.create_cost_kyrstal,
    create_min_level = v_new.create_min_level,
    daily_base_limit = v_new.daily_base_limit,
    daily_grade_bonus = v_new.daily_grade_bonus,
    gacha_cost_single = v_new.gacha_cost_single,
    gacha_cost_ten = v_new.gacha_cost_ten,
    pity_legendary = v_new.pity_legendary,
    pity_mythic = v_new.pity_mythic,
    updated_at = now()
  WHERE id = 1;

  INSERT INTO public.clan_admin_audit (actor, action, clan_name, reason, metadata)
  VALUES (v_actor, 'update_settings', 'Pengaturan Global', 'Mengubah pengaturan ekonomi & gacha',
    jsonb_build_object(
      'old', jsonb_build_object(
        'create_cost_kyrstal', v_old.create_cost_kyrstal, 'create_min_level', v_old.create_min_level,
        'daily_base_limit', v_old.daily_base_limit, 'daily_grade_bonus', v_old.daily_grade_bonus,
        'gacha_cost_single', v_old.gacha_cost_single, 'gacha_cost_ten', v_old.gacha_cost_ten,
        'pity_legendary', v_old.pity_legendary, 'pity_mythic', v_old.pity_mythic),
      'new', jsonb_build_object(
        'create_cost_kyrstal', v_new.create_cost_kyrstal, 'create_min_level', v_new.create_min_level,
        'daily_base_limit', v_new.daily_base_limit, 'daily_grade_bonus', v_new.daily_grade_bonus,
        'gacha_cost_single', v_new.gacha_cost_single, 'gacha_cost_ten', v_new.gacha_cost_ten,
        'pity_legendary', v_new.pity_legendary, 'pity_mythic', v_new.pity_mythic)));

  RETURN jsonb_build_object('ok', true, 'settings', jsonb_build_object(
    'create_cost_kyrstal', v_new.create_cost_kyrstal,
    'create_min_level', v_new.create_min_level,
    'daily_base_limit', v_new.daily_base_limit,
    'daily_grade_bonus', v_new.daily_grade_bonus,
    'gacha_cost_single', v_new.gacha_cost_single,
    'gacha_cost_ten', v_new.gacha_cost_ten,
    'pity_legendary', v_new.pity_legendary,
    'pity_mythic', v_new.pity_mythic));
END;
$$;

-- ------------------------------------------------ peringkat period-aware (level & XP) ----
CREATE OR REPLACE FUNCTION public.kyora_clan_leaderboard(
  p_metric TEXT DEFAULT 'xp',
  p_period TEXT DEFAULT 'all',
  p_limit INTEGER DEFAULT 20,
  p_offset INTEGER DEFAULT 0
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_metric TEXT := CASE WHEN p_metric IN ('xp', 'level', 'activity') THEN p_metric ELSE 'xp' END;
  v_period TEXT := CASE WHEN p_period IN ('weekly', 'monthly', 'all') THEN p_period ELSE 'all' END;
  v_limit INTEGER := least(greatest(coalesce(p_limit, 20), 1), 50);
  v_offset INTEGER := greatest(coalesce(p_offset, 0), 0);
  v_since TIMESTAMPTZ := CASE
    WHEN v_period = 'weekly'  THEN now() - interval '7 days'
    WHEN v_period = 'monthly' THEN now() - interval '30 days'
    ELSE '-infinity'::timestamptz
  END;
  v_items JSONB;
  v_total INTEGER;
BEGIN
  SELECT count(*) INTO v_total FROM public.clans WHERE status = 'active';

  WITH skor AS (
    SELECT
      c.id AS clan_id,
      c.name,
      c.tag,
      c.logo_url,
      c.membership_type,
      coalesce(p.level, 1) AS level,
      coalesce(p.xp, 0) AS total_xp,
      (SELECT count(*) FROM public.clan_members m WHERE m.clan_id = c.id)::INTEGER AS member_count,
      per.period_xp,
      per.period_activity,
      CASE
        WHEN v_metric = 'level' AND v_period = 'all' THEN coalesce(p.level, 1)
        WHEN v_metric = 'level' THEN public.kyora_clan_level_for_xp(greatest(coalesce(p.xp, 0) - per.period_xp, 0))
        WHEN v_metric = 'xp' AND v_period = 'all' THEN coalesce(p.xp, 0)
        WHEN v_metric = 'xp' THEN per.period_xp
        ELSE per.period_activity
      END AS score
    FROM public.clans c
    LEFT JOIN public.clan_progression p ON p.clan_id = c.id
    CROSS JOIN LATERAL (
      SELECT
        coalesce((SELECT sum(l.amount * 10) FROM public.clan_wallet_ledger l
                  WHERE l.clan_id = c.id AND l.tx_type = 'donation' AND l.created_at >= v_since), 0)
        + coalesce((SELECT sum(d.reward_xp) FROM public.clan_daily_claims d
                  WHERE d.clan_id = c.id AND d.created_at >= v_since), 0) AS period_xp,
        (SELECT count(*) FROM public.clan_wallet_ledger l
           WHERE l.clan_id = c.id AND l.tx_type = 'donation' AND l.created_at >= v_since)
        + (SELECT count(*) FROM public.clan_daily_claims d
           WHERE d.clan_id = c.id AND d.created_at >= v_since) AS period_activity
    ) per
    WHERE c.status = 'active'
  ),
  ranked AS (
    SELECT
      row_number() OVER (ORDER BY score DESC, level DESC, total_xp DESC, clan_id ASC)::INTEGER AS rank,
      *
    FROM skor
  )
  SELECT coalesce(jsonb_agg(row_to_json(r)), '[]'::jsonb) INTO v_items
  FROM (
    SELECT * FROM ranked ORDER BY rank ASC LIMIT v_limit OFFSET v_offset
  ) r;

  RETURN jsonb_build_object(
    'ok', true,
    'metric', v_metric,
    'period', v_period,
    'total', v_total,
    'limit', v_limit,
    'offset', v_offset,
    'items', v_items
  );
END;
$$;

-- -------------------------------------------------------------------- RLS & grant ----
ALTER TABLE public.clan_admin_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_admin_audit ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.clan_admin_settings FROM anon, authenticated;
REVOKE ALL ON public.clan_admin_audit FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_admin_settings TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_admin_audit TO service_role;

REVOKE ALL ON FUNCTION public.kyora_clan_daily_limit(INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_gacha_cost(INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_gacha_rarity(DOUBLE PRECISION, INTEGER, INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_create(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_decide_request(TEXT, UUID, UUID, BOOLEAN) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_respond_invite(TEXT, UUID, BOOLEAN) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_admin_stats() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_admin_action(TEXT, TEXT, UUID, TEXT, JSONB) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_admin_update_settings(TEXT, JSONB) FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.kyora_clan_daily_limit(INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_gacha_cost(INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_gacha_rarity(DOUBLE PRECISION, INTEGER, INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_create(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_decide_request(TEXT, UUID, UUID, BOOLEAN) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_respond_invite(TEXT, UUID, BOOLEAN) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_admin_stats() TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_admin_action(TEXT, TEXT, UUID, TEXT, JSONB) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_admin_update_settings(TEXT, JSONB) TO service_role;

NOTIFY pgrst, 'reload schema';
