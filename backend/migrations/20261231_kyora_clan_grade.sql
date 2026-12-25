-- Kyora · Clan · Fase 2: Grade personal, donasi harian, klaim harian berbasis grade & role.
-- Aman dijalankan berulang. Tidak ada DROP/TRUNCATE/DELETE data pengguna.
SELECT pg_advisory_xact_lock(20261231);

-- Konstanta ekonomi mudah diubah di sini.
CREATE OR REPLACE FUNCTION public.kyora_clan_grade_for_donation(p_total BIGINT)
RETURNS INTEGER
LANGUAGE plpgsql
IMMUTABLE
AS $$
DECLARE
  v_total BIGINT := greatest(coalesce(p_total, 0), 0);
  v_grade INTEGER := 0;
BEGIN
  -- Grade n butuh 50 * n^2 Kyrstal kumulatif. Maksimal XXX (30).
  WHILE v_grade < 30 AND v_total >= (50::BIGINT * (v_grade + 1) * (v_grade + 1)) LOOP
    v_grade := v_grade + 1;
  END LOOP;
  RETURN v_grade;
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_role_bonus_pct(p_role TEXT)
RETURNS INTEGER
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT CASE p_role
    WHEN 'leader' THEN 20
    WHEN 'vice' THEN 15
    WHEN 'admiral' THEN 10
    WHEN 'officer' THEN 5
    ELSE 0
  END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_daily_limit(p_grade INTEGER)
RETURNS BIGINT
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT (100::BIGINT + 50::BIGINT * greatest(coalesce(p_grade, 0), 0));
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_claim_base(p_level INTEGER)
RETURNS BIGINT
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT least(10::BIGINT + (greatest(coalesce(p_level, 1), 1) - 1) * 5::BIGINT, 200::BIGINT);
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_claim_kyrstal(p_level INTEGER, p_grade INTEGER, p_role TEXT)
RETURNS BIGINT
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT ((public.kyora_clan_claim_base(p_level) * (100 + greatest(coalesce(p_grade, 0), 0) + public.kyora_clan_role_bonus_pct(p_role))) + 50) / 100;
$$;

-- ------------------------------------------------------ target harian clan ----
ALTER TABLE public.clans ADD COLUMN IF NOT EXISTS daily_target_pct INTEGER NOT NULL DEFAULT 0;
DO $$ BEGIN
  ALTER TABLE public.clans ADD CONSTRAINT clans_daily_target_pct_check CHECK (daily_target_pct BETWEEN 0 AND 100);
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

-- ------------------------------------------------------ tabel donasi harian ----
CREATE TABLE IF NOT EXISTS public.clan_daily_donations (
  clan_id       UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  user_id       TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  donation_date DATE NOT NULL DEFAULT ((now() AT TIME ZONE 'Asia/Jakarta')::date),
  amount        BIGINT NOT NULL CHECK (amount > 0),
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (clan_id, user_id, donation_date)
);
CREATE INDEX IF NOT EXISTS clan_daily_donations_clan_date_idx
  ON public.clan_daily_donations (clan_id, donation_date DESC, user_id);

-- ------------------------------------------------------------------ donasi ----
CREATE OR REPLACE FUNCTION public.kyora_clan_donate(
  p_actor TEXT,
  p_clan_id UUID,
  p_amount BIGINT,
  p_idempotency_key TEXT DEFAULT NULL,
  p_note TEXT DEFAULT ''
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_idem TEXT := nullif(btrim(coalesce(p_idempotency_key, '')), '');
  v_existing public.clan_wallet_ledger%ROWTYPE;
  v_user_bal BIGINT;
  v_wallet public.clan_wallets%ROWTYPE;
  v_xp_gain BIGINT;
  v_prog_res JSONB;
  v_today DATE := (now() AT TIME ZONE 'Asia/Jakarta')::date;
  v_total_donated BIGINT;
  v_grade INTEGER;
  v_limit BIGINT;
  v_today_donated BIGINT;
  v_grade_after INTEGER;
BEGIN
  IF p_amount IS NULL OR p_amount < 1 OR p_amount > 100000 THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Jumlah donasi harus antara 1 hingga 100.000 Kyrstal.');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.clans WHERE id = p_clan_id AND status = 'active') THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Hanya anggota clan yang bisa berdonasi ke clan ini.');
  END IF;

  IF v_idem IS NOT NULL THEN
    SELECT * INTO v_existing FROM public.clan_wallet_ledger
    WHERE clan_id = p_clan_id AND idempotency_key = v_idem;
    IF FOUND THEN
      RETURN jsonb_build_object('ok', true, 'idempotent', true, 'ledger_id', v_existing.id, 'amount', v_existing.amount, 'balance_after', v_existing.balance_after);
    END IF;
  END IF;

  -- Batas donasi harian berdasarkan grade personal (kumulatif donasi sebelumnya).
  SELECT coalesce(total_donated, 0) INTO v_total_donated
  FROM public.clan_member_contributions WHERE clan_id = p_clan_id AND user_id = p_actor;
  v_grade := public.kyora_clan_grade_for_donation(coalesce(v_total_donated, 0));
  v_limit := public.kyora_clan_daily_limit(v_grade);
  SELECT coalesce(sum(amount), 0) INTO v_today_donated
  FROM public.clan_daily_donations
  WHERE clan_id = p_clan_id AND user_id = p_actor AND donation_date = v_today;
  IF coalesce(v_today_donated, 0) + p_amount > v_limit THEN
    RETURN jsonb_build_object('ok', false, 'status', 409,
      'error', format('Batas donasi harianmu %s Kyrstal (sudah %s hari ini). Naikkan grade dengan donasi berikutnya.', v_limit, coalesce(v_today_donated, 0)));
  END IF;

  -- Kunci baris saldo pengguna lebih dulu (urutan lock konsisten: user_kyrstal -> clan_wallets)
  INSERT INTO public.user_kyrstal (user_id, saldo, total_didapat) VALUES (p_actor, 0, 0) ON CONFLICT DO NOTHING;
  SELECT saldo INTO v_user_bal FROM public.user_kyrstal WHERE user_id = p_actor FOR UPDATE;
  IF coalesce(v_user_bal, 0) < p_amount THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Saldo Kyrstal kamu tidak mencukupi.');
  END IF;

  INSERT INTO public.clan_wallets (clan_id) VALUES (p_clan_id) ON CONFLICT DO NOTHING;
  SELECT * INTO v_wallet FROM public.clan_wallets WHERE clan_id = p_clan_id FOR UPDATE;

  UPDATE public.user_kyrstal
  SET saldo = saldo - p_amount, updated_at = now()
  WHERE user_id = p_actor;

  UPDATE public.clan_wallets
  SET balance = v_wallet.balance + p_amount,
      total_in = v_wallet.total_in + p_amount,
      updated_at = now()
  WHERE clan_id = p_clan_id;

  INSERT INTO public.clan_wallet_ledger (
    clan_id, tx_type, amount, actor_id, balance_before, balance_after, note, idempotency_key
  ) VALUES (
    p_clan_id, 'donation', p_amount, p_actor,
    v_wallet.balance, v_wallet.balance + p_amount,
    left(btrim(coalesce(p_note, '')), 200),
    v_idem
  );

  INSERT INTO public.clan_daily_donations (clan_id, user_id, donation_date, amount)
  VALUES (p_clan_id, p_actor, v_today, p_amount)
  ON CONFLICT (clan_id, user_id, donation_date) DO UPDATE SET
    amount = public.clan_daily_donations.amount + EXCLUDED.amount,
    updated_at = now();

  v_xp_gain := p_amount * 10;
  v_prog_res := public.kyora_clan_add_xp_internal(p_clan_id, p_actor, v_xp_gain, p_amount);
  v_grade_after := public.kyora_clan_grade_for_donation(coalesce(v_total_donated, 0) + p_amount);

  RETURN jsonb_build_object(
    'ok', true,
    'amount', p_amount,
    'xp_gained', v_xp_gain,
    'grade_before', v_grade,
    'grade_after', v_grade_after,
    'daily_limit', public.kyora_clan_daily_limit(v_grade_after),
    'today_donated', coalesce(v_today_donated, 0) + p_amount,
    'user_balance_after', v_user_bal - p_amount,
    'wallet_balance_after', (SELECT balance FROM public.clan_wallets WHERE clan_id = p_clan_id),
    'progression', v_prog_res
  );
EXCEPTION
  WHEN unique_violation THEN
    IF v_idem IS NOT NULL THEN
      SELECT * INTO v_existing FROM public.clan_wallet_ledger
      WHERE clan_id = p_clan_id AND idempotency_key = v_idem;
      IF FOUND THEN
        RETURN jsonb_build_object('ok', true, 'idempotent', true, 'ledger_id', v_existing.id, 'balance_after', v_existing.balance_after);
      END IF;
    END IF;
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Transaksi bentrok, silakan coba lagi.');
END;
$$;

-- ----------------------------------------------------------- klaim harian ----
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

  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu bukan anggota clan ini.');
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

-- -------------------------------------------------- status & preview klaim ----
CREATE OR REPLACE FUNCTION public.kyora_clan_daily_status(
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
  v_target_pct INTEGER;
  v_total_donated BIGINT;
  v_grade INTEGER;
  v_role_bonus INTEGER;
  v_base BIGINT;
  v_reward BIGINT;
  v_limit BIGINT;
  v_today_donated BIGINT;
  v_target BIGINT;
  v_next_threshold BIGINT;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.clans WHERE id = p_clan_id AND status = 'active') THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;
  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu bukan anggota clan ini.');
  END IF;

  SELECT coalesce(level, 1), coalesce(daily_target_pct, 0) INTO v_level, v_target_pct
  FROM public.clan_progression p JOIN public.clans c ON c.id = p.clan_id
  WHERE p.clan_id = p_clan_id;
  v_level := coalesce(v_level, 1);
  v_target_pct := coalesce(v_target_pct, 0);

  SELECT coalesce(total_donated, 0) INTO v_total_donated
  FROM public.clan_member_contributions WHERE clan_id = p_clan_id AND user_id = p_actor;
  v_total_donated := coalesce(v_total_donated, 0);
  v_grade := public.kyora_clan_grade_for_donation(v_total_donated);
  v_role_bonus := public.kyora_clan_role_bonus_pct(v_role);
  v_base := public.kyora_clan_claim_base(v_level);
  v_reward := public.kyora_clan_claim_kyrstal(v_level, v_grade, v_role);
  v_limit := public.kyora_clan_daily_limit(v_grade);
  SELECT coalesce(sum(amount), 0) INTO v_today_donated
  FROM public.clan_daily_donations WHERE clan_id = p_clan_id AND user_id = p_actor AND donation_date = v_today;
  v_target := CASE WHEN v_target_pct > 0 THEN ceil(v_reward * v_target_pct / 100.0)::BIGINT ELSE 0 END;
  v_next_threshold := CASE WHEN v_grade < 30 THEN 50::BIGINT * (v_grade + 1) * (v_grade + 1) ELSE NULL END;

  RETURN jsonb_build_object(
    'ok', true,
    'claim_date', v_today,
    'clan_level', v_level,
    'role', v_role,
    'base_kyrstal', v_base,
    'grade', v_grade,
    'grade_bonus_pct', v_grade,
    'role_bonus_pct', v_role_bonus,
    'reward_kyrstal', v_reward,
    'reward_xp', 50 + (v_level - 1) * 10,
    'daily_limit', v_limit,
    'today_donated', v_today_donated,
    'total_donated', v_total_donated,
    'next_grade_threshold', v_next_threshold,
    'daily_target_pct', v_target_pct,
    'target_kyrstal', v_target,
    'target_met', v_target = 0 OR v_today_donated >= v_target
  );
END;
$$;

-- ------------------------------------------------------------ target harian ----
CREATE OR REPLACE FUNCTION public.kyora_clan_set_daily_target(
  p_actor TEXT,
  p_clan_id UUID,
  p_pct INTEGER
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_role TEXT;
BEGIN
  IF p_pct IS NULL OR p_pct < 0 OR p_pct > 100 THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Target harian harus 0–100 persen.');
  END IF;
  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS DISTINCT FROM 'leader' THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Hanya Leader yang bisa mengatur target harian clan.');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.clans WHERE id = p_clan_id AND status = 'active') THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;
  UPDATE public.clans SET daily_target_pct = p_pct, updated_at = now() WHERE id = p_clan_id;
  INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata)
  VALUES (p_clan_id, p_actor, 'recruitment_changed', p_clan_id,
    format('Mengatur target donasi harian menjadi %s%%.', p_pct), jsonb_build_object('daily_target_pct', p_pct));
  RETURN jsonb_build_object('ok', true, 'clan_id', p_clan_id, 'daily_target_pct', p_pct);
END;
$$;

-- --------------------------------------------------------- laporan donasi ----
CREATE OR REPLACE FUNCTION public.kyora_clan_donations_report(p_clan_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_items JSONB;
  v_target_pct INTEGER;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.clans WHERE id = p_clan_id AND status = 'active') THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;
  SELECT coalesce(daily_target_pct, 0) INTO v_target_pct FROM public.clans WHERE id = p_clan_id;
  WITH member_data AS (
    SELECT
      m.user_id,
      m.role,
      u.name,
      u.username,
      u.avatar_url,
      coalesce(mc.total_donated, 0) AS total_donated,
      coalesce((SELECT sum(d.amount) FROM public.clan_daily_donations d
                WHERE d.clan_id = p_clan_id AND d.user_id = m.user_id
                  AND d.donation_date = (now() AT TIME ZONE 'Asia/Jakarta')::date), 0) AS today_donated,
      coalesce((SELECT sum(d.amount) FROM public.clan_daily_donations d
                WHERE d.clan_id = p_clan_id AND d.user_id = m.user_id
                  AND d.donation_date >= ((now() AT TIME ZONE 'Asia/Jakarta')::date - 6)), 0) AS week_donated
    FROM public.clan_members m
    LEFT JOIN public.users u ON u.id = m.user_id
    LEFT JOIN public.clan_member_contributions mc ON mc.clan_id = m.clan_id AND mc.user_id = m.user_id
    WHERE m.clan_id = p_clan_id
  )
  SELECT coalesce(jsonb_agg(jsonb_build_object(
    'user_id', md.user_id,
    'name', coalesce(md.name, 'Pengguna'),
    'username', md.username,
    'avatar_url', coalesce(md.avatar_url, ''),
    'role', md.role,
    'grade', public.kyora_clan_grade_for_donation(md.total_donated),
    'today_donated', md.today_donated,
    'week_donated', md.week_donated,
    'total_donated', md.total_donated,
    'target_kyrstal', CASE WHEN v_target_pct > 0 THEN
      ceil(public.kyora_clan_claim_kyrstal(
        coalesce((SELECT level FROM public.clan_progression WHERE clan_id = p_clan_id), 1),
        public.kyora_clan_grade_for_donation(md.total_donated),
        md.role
      ) * v_target_pct / 100.0)::BIGINT ELSE 0 END,
    'target_met', (v_target_pct = 0 OR md.today_donated >= ceil(public.kyora_clan_claim_kyrstal(
        coalesce((SELECT level FROM public.clan_progression WHERE clan_id = p_clan_id), 1),
        public.kyora_clan_grade_for_donation(md.total_donated),
        md.role
      ) * v_target_pct / 100.0)::BIGINT)
  ) ORDER BY md.role ASC, md.user_id ASC), '[]'::jsonb) INTO v_items
  FROM member_data md;
  RETURN jsonb_build_object('ok', true, 'clan_id', p_clan_id, 'daily_target_pct', v_target_pct, 'items', v_items);
END;
$$;

-- -------------------------------------------------------------------- RLS ----
ALTER TABLE public.clan_daily_donations ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.clan_daily_donations FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_daily_donations TO service_role;

REVOKE ALL ON FUNCTION public.kyora_clan_grade_for_donation(BIGINT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_role_bonus_pct(TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_daily_limit(INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_claim_base(INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_claim_kyrstal(INTEGER, INTEGER, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_donate(TEXT, UUID, BIGINT, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_claim_daily(TEXT, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_daily_status(TEXT, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_set_daily_target(TEXT, UUID, INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_donations_report(UUID) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_grade_for_donation(BIGINT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_role_bonus_pct(TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_daily_limit(INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_claim_base(INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_claim_kyrstal(INTEGER, INTEGER, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_donate(TEXT, UUID, BIGINT, TEXT, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_claim_daily(TEXT, UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_daily_status(TEXT, UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_set_daily_target(TEXT, UUID, INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_donations_report(UUID) TO service_role;

NOTIFY pgrst, 'reload schema';
