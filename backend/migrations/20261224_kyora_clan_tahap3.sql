-- Kyora: Clan tahap 3 — ekonomi clan (XP, level, kontribusi, wallet, ledger, daily reward).
-- Aman dijalankan berulang (idempoten). Tidak ada DROP/TRUNCATE/DELETE data pengguna.
SELECT pg_advisory_xact_lock(20261224);

-- ---------------------------------------------------------- progression & wallet ----
CREATE TABLE IF NOT EXISTS public.clan_progression (
  clan_id    UUID PRIMARY KEY REFERENCES public.clans(id) ON DELETE CASCADE,
  xp         BIGINT NOT NULL DEFAULT 0 CHECK (xp >= 0),
  level      INTEGER NOT NULL DEFAULT 1 CHECK (level BETWEEN 1 AND 100),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.clan_wallets (
  clan_id    UUID PRIMARY KEY REFERENCES public.clans(id) ON DELETE CASCADE,
  balance    BIGINT NOT NULL DEFAULT 0 CHECK (balance >= 0),
  total_in   BIGINT NOT NULL DEFAULT 0 CHECK (total_in >= 0),
  total_out  BIGINT NOT NULL DEFAULT 0 CHECK (total_out >= 0),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.clan_wallet_ledger (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  clan_id         UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  tx_type         TEXT NOT NULL CHECK (tx_type IN ('donation', 'spend', 'level_up_reward', 'season_reward', 'cosmetic_purchase')),
  amount          BIGINT NOT NULL CHECK (amount > 0),
  actor_id        TEXT REFERENCES public.users(id) ON DELETE SET NULL ON UPDATE CASCADE,
  balance_before  BIGINT NOT NULL CHECK (balance_before >= 0),
  balance_after   BIGINT NOT NULL CHECK (balance_after >= 0),
  note            TEXT NOT NULL DEFAULT '' CHECK (char_length(note) <= 200),
  idempotency_key TEXT,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX IF NOT EXISTS clan_wallet_ledger_idem_idx
  ON public.clan_wallet_ledger (clan_id, idempotency_key) WHERE idempotency_key IS NOT NULL;
CREATE INDEX IF NOT EXISTS clan_wallet_ledger_clan_idx
  ON public.clan_wallet_ledger (clan_id, created_at DESC, id DESC);

-- --------------------------------------------------------- kontribusi & klaim harian ----
CREATE TABLE IF NOT EXISTS public.clan_member_contributions (
  clan_id         UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  user_id         TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  total_xp        BIGINT NOT NULL DEFAULT 0 CHECK (total_xp >= 0),
  daily_xp        BIGINT NOT NULL DEFAULT 0 CHECK (daily_xp >= 0),
  total_donated   BIGINT NOT NULL DEFAULT 0 CHECK (total_donated >= 0),
  daily_donated   BIGINT NOT NULL DEFAULT 0 CHECK (daily_donated >= 0),
  last_daily_date DATE NOT NULL DEFAULT (now() AT TIME ZONE 'Asia/Jakarta')::date,
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (clan_id, user_id)
);
CREATE INDEX IF NOT EXISTS clan_contrib_clan_xp_idx
  ON public.clan_member_contributions (clan_id, total_xp DESC, user_id);

CREATE TABLE IF NOT EXISTS public.clan_daily_claims (
  user_id        TEXT NOT NULL REFERENCES public.users(id) ON DELETE CASCADE ON UPDATE CASCADE,
  claim_date     DATE NOT NULL,
  clan_id        UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  reward_kyrstal BIGINT NOT NULL CHECK (reward_kyrstal >= 0),
  reward_xp      BIGINT NOT NULL CHECK (reward_xp >= 0),
  created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, claim_date)
);

CREATE TABLE IF NOT EXISTS public.clan_level_rewards (
  clan_id        UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  level          INTEGER NOT NULL CHECK (level >= 2),
  reward_kyrstal BIGINT NOT NULL CHECK (reward_kyrstal > 0),
  granted_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (clan_id, level)
);

-- Backfill clan yang sudah ada sebelum migrasi tahap 3
INSERT INTO public.clan_progression (clan_id)
SELECT id FROM public.clans ON CONFLICT DO NOTHING;

INSERT INTO public.clan_wallets (clan_id)
SELECT id FROM public.clans ON CONFLICT DO NOTHING;

-- Pastikan setiap clan baru otomatis punya baris progression & wallet
CREATE OR REPLACE FUNCTION public.kyora_clan_init_ekonomi_trg()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.clan_progression (clan_id) VALUES (NEW.id) ON CONFLICT DO NOTHING;
  INSERT INTO public.clan_wallets (clan_id) VALUES (NEW.id) ON CONFLICT DO NOTHING;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_clan_init_ekonomi ON public.clans;
CREATE TRIGGER trg_clan_init_ekonomi
AFTER INSERT ON public.clans
FOR EACH ROW EXECUTE FUNCTION public.kyora_clan_init_ekonomi_trg();

-- --------------------------------------------------------------- kurva level clan ----
-- Level L butuh kumulatif XP = 500 * (L - 1) * L:
-- L1=0, L2=1000, L3=3000, L4=6000, L5=10000, ..., max L50.
CREATE OR REPLACE FUNCTION public.kyora_clan_level_for_xp(p_xp BIGINT)
RETURNS INTEGER
LANGUAGE plpgsql
IMMUTABLE
AS $$
DECLARE
  v_lvl INTEGER := 1;
  v_xp BIGINT := greatest(coalesce(p_xp, 0), 0);
BEGIN
  WHILE v_lvl < 50 AND v_xp >= (500::BIGINT * v_lvl * (v_lvl + 1)) LOOP
    v_lvl := v_lvl + 1;
  END LOOP;
  RETURN v_lvl;
END;
$$;

-- ------------------------------------------------ internal add XP + level up reward ----
CREATE OR REPLACE FUNCTION public.kyora_clan_add_xp_internal(
  p_clan_id UUID,
  p_user_id TEXT,
  p_xp BIGINT,
  p_donated BIGINT DEFAULT 0
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_today DATE := (now() AT TIME ZONE 'Asia/Jakarta')::date;
  v_prog public.clan_progression%ROWTYPE;
  v_new_xp BIGINT;
  v_old_level INTEGER;
  v_new_level INTEGER;
  v_lvl INTEGER;
  v_lvl_reward BIGINT;
  v_wallet public.clan_wallets%ROWTYPE;
  v_reward_total BIGINT := 0;
BEGIN
  INSERT INTO public.clan_progression (clan_id) VALUES (p_clan_id) ON CONFLICT DO NOTHING;
  INSERT INTO public.clan_wallets (clan_id) VALUES (p_clan_id) ON CONFLICT DO NOTHING;

  SELECT * INTO v_prog FROM public.clan_progression WHERE clan_id = p_clan_id FOR UPDATE;
  v_old_level := v_prog.level;
  v_new_xp := v_prog.xp + greatest(coalesce(p_xp, 0), 0);
  v_new_level := public.kyora_clan_level_for_xp(v_new_xp);

  UPDATE public.clan_progression
  SET xp = v_new_xp, level = v_new_level, updated_at = now()
  WHERE clan_id = p_clan_id;

  IF p_user_id IS NOT NULL THEN
    INSERT INTO public.clan_member_contributions (
      clan_id, user_id, total_xp, daily_xp, total_donated, daily_donated, last_daily_date
    ) VALUES (
      p_clan_id, p_user_id, greatest(p_xp, 0), greatest(p_xp, 0), greatest(p_donated, 0), greatest(p_donated, 0), v_today
    )
    ON CONFLICT (clan_id, user_id) DO UPDATE SET
      total_xp = public.clan_member_contributions.total_xp + greatest(p_xp, 0),
      daily_xp = CASE
        WHEN public.clan_member_contributions.last_daily_date = v_today
          THEN public.clan_member_contributions.daily_xp + greatest(p_xp, 0)
        ELSE greatest(p_xp, 0)
      END,
      total_donated = public.clan_member_contributions.total_donated + greatest(p_donated, 0),
      daily_donated = CASE
        WHEN public.clan_member_contributions.last_daily_date = v_today
          THEN public.clan_member_contributions.daily_donated + greatest(p_donated, 0)
        ELSE greatest(p_donated, 0)
      END,
      last_daily_date = v_today,
      updated_at = now();
  END IF;

  IF v_new_level > v_old_level THEN
    SELECT * INTO v_wallet FROM public.clan_wallets WHERE clan_id = p_clan_id FOR UPDATE;
    FOR v_lvl IN (v_old_level + 1)..v_new_level LOOP
      v_lvl_reward := 50::BIGINT * v_lvl;
      INSERT INTO public.clan_level_rewards (clan_id, level, reward_kyrstal)
      VALUES (p_clan_id, v_lvl, v_lvl_reward)
      ON CONFLICT (clan_id, level) DO NOTHING;

      IF FOUND THEN
        INSERT INTO public.clan_wallet_ledger (
          clan_id, tx_type, amount, actor_id, balance_before, balance_after, note
        ) VALUES (
          p_clan_id, 'level_up_reward', v_lvl_reward, p_user_id,
          v_wallet.balance, v_wallet.balance + v_lvl_reward,
          format('Bonus naik ke Level %s', v_lvl)
        );
        v_wallet.balance := v_wallet.balance + v_lvl_reward;
        v_wallet.total_in := v_wallet.total_in + v_lvl_reward;
        v_reward_total := v_reward_total + v_lvl_reward;
      END IF;
    END LOOP;

    IF v_reward_total > 0 THEN
      UPDATE public.clan_wallets
      SET balance = v_wallet.balance, total_in = v_wallet.total_in, updated_at = now()
      WHERE clan_id = p_clan_id;
    END IF;
  END IF;

  RETURN jsonb_build_object(
    'xp', v_new_xp,
    'old_level', v_old_level,
    'new_level', v_new_level,
    'leveled_up', v_new_level > v_old_level,
    'level_up_reward', v_reward_total
  );
END;
$$;

-- ---------------------------------------------------------------------- donasi clan ----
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
      RETURN jsonb_build_object(
        'ok', true,
        'idempotent', true,
        'ledger_id', v_existing.id,
        'amount', v_existing.amount,
        'balance_after', v_existing.balance_after
      );
    END IF;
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

  v_xp_gain := p_amount * 10;
  v_prog_res := public.kyora_clan_add_xp_internal(p_clan_id, p_actor, v_xp_gain, p_amount);

  RETURN jsonb_build_object(
    'ok', true,
    'amount', p_amount,
    'xp_gained', v_xp_gain,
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

-- ------------------------------------------------------------------ wallet spend ----
CREATE OR REPLACE FUNCTION public.kyora_clan_wallet_spend(
  p_actor TEXT,
  p_clan_id UUID,
  p_amount BIGINT,
  p_note TEXT,
  p_idempotency_key TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_role TEXT;
  v_idem TEXT := nullif(btrim(coalesce(p_idempotency_key, '')), '');
  v_existing public.clan_wallet_ledger%ROWTYPE;
  v_wallet public.clan_wallets%ROWTYPE;
  v_note TEXT := left(btrim(coalesce(p_note, '')), 200);
BEGIN
  IF p_amount IS NULL OR p_amount < 1 OR p_amount > 1000000 THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Jumlah pengeluaran wallet tidak valid.');
  END IF;

  IF v_note = '' THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Catatan pengeluaran wallet wajib diisi.');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.clans WHERE id = p_clan_id AND status = 'active') THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL OR NOT public.kyora_clan_has_perm(v_role, 'manage_wallet') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin menggunakan wallet clan.');
  END IF;

  IF v_idem IS NOT NULL THEN
    SELECT * INTO v_existing FROM public.clan_wallet_ledger
    WHERE clan_id = p_clan_id AND idempotency_key = v_idem;
    IF FOUND THEN
      RETURN jsonb_build_object('ok', true, 'idempotent', true, 'ledger_id', v_existing.id, 'balance_after', v_existing.balance_after);
    END IF;
  END IF;

  SELECT * INTO v_wallet FROM public.clan_wallets WHERE clan_id = p_clan_id FOR UPDATE;
  IF NOT FOUND OR v_wallet.balance < p_amount THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Saldo wallet clan tidak mencukupi.');
  END IF;

  UPDATE public.clan_wallets
  SET balance = v_wallet.balance - p_amount,
      total_out = v_wallet.total_out + p_amount,
      updated_at = now()
  WHERE clan_id = p_clan_id;

  INSERT INTO public.clan_wallet_ledger (
    clan_id, tx_type, amount, actor_id, balance_before, balance_after, note, idempotency_key
  ) VALUES (
    p_clan_id, 'spend', p_amount, p_actor,
    v_wallet.balance, v_wallet.balance - p_amount,
    v_note, v_idem
  );

  RETURN jsonb_build_object(
    'ok', true,
    'amount', p_amount,
    'balance_before', v_wallet.balance,
    'balance_after', v_wallet.balance - p_amount
  );
END;
$$;

-- ------------------------------------------------------------------ daily reward ----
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
  v_reward_kyrstal BIGINT;
  v_reward_xp BIGINT;
  v_prog_res JSONB;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.clans WHERE id = p_clan_id AND status = 'active') THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor) THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu bukan anggota clan ini.');
  END IF;

  SELECT level INTO v_level FROM public.clan_progression WHERE clan_id = p_clan_id;
  v_level := coalesce(v_level, 1);
  v_reward_kyrstal := least(10 + (v_level - 1) * 5, 200);
  v_reward_xp := 50 + (v_level - 1) * 10;

  -- Unique PK (user_id, claim_date) menjamin mustahil klaim ganda paralel.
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
    'reward_kyrstal', v_reward_kyrstal,
    'reward_xp', v_reward_xp,
    'progression', v_prog_res
  );
EXCEPTION
  WHEN unique_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Hadiah harian clan hari ini sudah diklaim.');
END;
$$;

-- ------------------------------------------------------------------- RLS & grant ----
ALTER TABLE public.clan_progression          ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_wallets              ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_wallet_ledger        ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_member_contributions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_daily_claims         ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_level_rewards        ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.clan_progression          FROM anon, authenticated;
REVOKE ALL ON public.clan_wallets              FROM anon, authenticated;
REVOKE ALL ON public.clan_wallet_ledger        FROM anon, authenticated;
REVOKE ALL ON public.clan_member_contributions FROM anon, authenticated;
REVOKE ALL ON public.clan_daily_claims         FROM anon, authenticated;
REVOKE ALL ON public.clan_level_rewards        FROM anon, authenticated;

GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_progression          TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_wallets              TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_wallet_ledger        TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_member_contributions TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_daily_claims         TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_level_rewards        TO service_role;

REVOKE ALL ON FUNCTION public.kyora_clan_level_for_xp(BIGINT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_add_xp_internal(UUID, TEXT, BIGINT, BIGINT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_donate(TEXT, UUID, BIGINT, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_wallet_spend(TEXT, UUID, BIGINT, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_claim_daily(TEXT, UUID) FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.kyora_clan_level_for_xp(BIGINT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_add_xp_internal(UUID, TEXT, BIGINT, BIGINT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_donate(TEXT, UUID, BIGINT, TEXT, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_wallet_spend(TEXT, UUID, BIGINT, TEXT, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_claim_daily(TEXT, UUID) TO service_role;

NOTIFY pgrst, 'reload schema';
