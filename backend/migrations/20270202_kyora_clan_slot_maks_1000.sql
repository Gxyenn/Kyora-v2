-- Kyora: batas pembelian slot anggota clan dinaikkan dari 100 menjadi 1000 slot tambahan.
-- Aman dijalankan berulang.
SELECT pg_advisory_xact_lock(20270202);

ALTER TABLE public.clans DROP CONSTRAINT IF EXISTS clans_extra_member_slots_chk;
ALTER TABLE public.clans ADD CONSTRAINT clans_extra_member_slots_chk CHECK (extra_member_slots BETWEEN 0 AND 1000);

CREATE OR REPLACE FUNCTION public.kyora_clan_buy_member_slots(
  p_actor TEXT,
  p_clan_id UUID,
  p_qty INTEGER DEFAULT 1
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_clan public.clans%ROWTYPE;
  v_role TEXT;
  v_harga CONSTANT BIGINT := 5000;
  v_biaya BIGINT;
  v_wallet public.clan_wallets%ROWTYPE;
  v_sesudah BIGINT;
  v_level INTEGER;
  v_extra_baru INTEGER;
  v_max_baru INTEGER;
BEGIN
  IF p_qty IS NULL OR p_qty < 1 OR p_qty > 1000 THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Jumlah slot harus 1–1000.');
  END IF;

  SELECT * INTO v_clan FROM public.clans WHERE id = p_clan_id AND status = 'active' FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL OR NOT public.kyora_clan_has_perm(v_role, 'manage_wallet') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Hanya Leader yang bisa membeli slot anggota.');
  END IF;

  v_extra_baru := v_clan.extra_member_slots + p_qty;
  IF v_extra_baru > 1000 THEN
    RETURN jsonb_build_object('ok', false, 'status', 409,
      'error', format('Slot tambahan maksimal 1000. Sekarang %s, sisa kuota beli %s.', v_clan.extra_member_slots, 1000 - v_clan.extra_member_slots));
  END IF;

  v_biaya := v_harga * p_qty;
  INSERT INTO public.clan_wallets (clan_id) VALUES (p_clan_id) ON CONFLICT DO NOTHING;
  SELECT * INTO v_wallet FROM public.clan_wallets WHERE clan_id = p_clan_id FOR UPDATE;
  IF v_wallet.balance < v_biaya THEN
    RETURN jsonb_build_object('ok', false, 'status', 409,
      'error', format('Kas clan kurang. Butuh %s Kyrstal untuk %s slot.', v_biaya, p_qty));
  END IF;

  v_sesudah := v_wallet.balance - v_biaya;
  UPDATE public.clan_wallets
  SET balance = v_sesudah, total_out = v_wallet.total_out + v_biaya, updated_at = now()
  WHERE clan_id = p_clan_id;

  INSERT INTO public.clan_wallet_ledger (clan_id, tx_type, amount, actor_id, balance_before, balance_after, note)
  VALUES (p_clan_id, 'member_slot', v_biaya, p_actor, v_wallet.balance, v_sesudah,
          format('Beli %s slot anggota', p_qty));

  SELECT coalesce(level, 1) INTO v_level FROM public.clan_progression WHERE clan_id = p_clan_id;
  v_max_baru := public.kyora_clan_max_members_for_level(coalesce(v_level, 1)) + v_extra_baru;
  UPDATE public.clans
  SET extra_member_slots = v_extra_baru, max_members = v_max_baru, updated_at = now()
  WHERE id = p_clan_id;

  INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata, category)
  VALUES (p_clan_id, p_actor, 'member_slot_bought', p_clan_id,
          format('Membeli %s slot anggota.', p_qty),
          jsonb_build_object('qty', p_qty, 'cost', v_biaya), 'pengaturan');

  RETURN jsonb_build_object('ok', true, 'qty', p_qty, 'cost', v_biaya, 'balance', v_sesudah,
                            'extra_member_slots', v_extra_baru, 'max_members', v_max_baru);
END;
$$;
