-- Kyora · Clan · Donasi bebas tanpa batas harian/maksimal & hadiah klaim harian naik seiring level clan.
-- Klaim harian tetap dibatasi 1x per hari (unique constraint pada clan_daily_claims).
-- Aman dijalankan berulang.
SELECT pg_advisory_xact_lock(20270111);

-- Hadiah dasar klaim harian naik terus seiring LV clan (Lv 1 = 10, +5 setiap naik level, tanpa cap 200).
CREATE OR REPLACE FUNCTION public.kyora_clan_claim_base(p_level INTEGER)
RETURNS BIGINT
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT (10::BIGINT + (greatest(coalesce(p_level, 1), 1) - 1) * 5::BIGINT);
$$;

-- Donasi Kyrstal ke clan: tanpa batasan harian dan tanpa batas maksimal (hanya cek >= 1 & saldo cukup).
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
  v_today_donated BIGINT;
  v_grade_after INTEGER;
BEGIN
  IF p_amount IS NULL OR p_amount < 1 THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Jumlah donasi minimal 1 Kyrstal.');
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

  SELECT coalesce(total_donated, 0) INTO v_total_donated
  FROM public.clan_member_contributions WHERE clan_id = p_clan_id AND user_id = p_actor;
  v_grade := public.kyora_clan_grade_for_donation(coalesce(v_total_donated, 0));
  SELECT coalesce(sum(amount), 0) INTO v_today_donated
  FROM public.clan_daily_donations
  WHERE clan_id = p_clan_id AND user_id = p_actor AND donation_date = v_today;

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
    'daily_limit', 0,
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

REVOKE ALL ON FUNCTION public.kyora_clan_claim_base(INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_donate(TEXT, UUID, BIGINT, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_claim_base(INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_donate(TEXT, UUID, BIGINT, TEXT, TEXT) TO service_role;

NOTIFY pgrst, 'reload schema';
