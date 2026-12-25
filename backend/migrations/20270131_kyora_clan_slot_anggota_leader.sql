-- Kyora · Clan · Slot anggota berbayar, 4 slot Leader, kuota role per level, matriks izin selaras.
--  1. Beli slot anggota: 5.000 Kyrstal dari kas clan per 1 slot (maks 100 slot tambahan).
--     Kapasitas efektif = kapasitas level + slot tambahan.
--  2. Slot Leader = 4 per clan: 1 Pemilik (owner_id) + 3 Leader tambahan. Hanya Pemilik yang bisa
--     mengangkat/menurunkan Leader tambahan, transfer kepemimpinan, dan menghapus clan.
--  3. Kuota role per level: Leader 4 · Vice 1 + lv/50 · Admiral 1 + lv/10 · Officer 2 + lv/5.
--  4. Matriks izin dibuat berjenjang (role di atas ⊇ role di bawah) dan sama dengan permission.ts.
-- Aman dijalankan berulang.
SELECT pg_advisory_xact_lock(20270131);

-- -------------------------------------------------------------- kolom baru ----
ALTER TABLE public.clans ADD COLUMN IF NOT EXISTS owner_id TEXT;
ALTER TABLE public.clans ADD COLUMN IF NOT EXISTS extra_member_slots INTEGER NOT NULL DEFAULT 0;
ALTER TABLE public.clans DROP CONSTRAINT IF EXISTS clans_extra_member_slots_chk;
ALTER TABLE public.clans ADD CONSTRAINT clans_extra_member_slots_chk CHECK (extra_member_slots BETWEEN 0 AND 100);

-- Pemilik = Leader yang ada sekarang (satu-satunya sebelum migrasi ini).
UPDATE public.clans c
SET owner_id = (
  SELECT m.user_id FROM public.clan_members m
  WHERE m.clan_id = c.id AND m.role = 'leader'
  ORDER BY m.joined_at ASC LIMIT 1
)
WHERE c.owner_id IS NULL;

-- Indeks "satu leader" diganti batas 4 slot (ditegakkan di change_role + trigger di bawah).
DROP INDEX IF EXISTS public.clan_members_one_leader_idx;

CREATE OR REPLACE FUNCTION public.kyora_clan_trg_batas_leader()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE
  v_jumlah INTEGER;
BEGIN
  IF NEW.role = 'leader' THEN
    SELECT count(*) INTO v_jumlah FROM public.clan_members
    WHERE clan_id = NEW.clan_id AND role = 'leader' AND user_id <> NEW.user_id;
    IF v_jumlah >= 4 THEN
      RAISE EXCEPTION 'Slot Leader clan sudah penuh (maks 4).' USING ERRCODE = '23514';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS trg_clan_batas_leader ON public.clan_members;
CREATE TRIGGER trg_clan_batas_leader
BEFORE INSERT OR UPDATE OF role ON public.clan_members
FOR EACH ROW EXECUTE FUNCTION public.kyora_clan_trg_batas_leader();

-- ------------------------------------------------------------- tipe ledger ----
ALTER TABLE public.clan_wallet_ledger DROP CONSTRAINT IF EXISTS clan_wallet_ledger_tx_type_check;
ALTER TABLE public.clan_wallet_ledger ADD CONSTRAINT clan_wallet_ledger_tx_type_check
  CHECK (tx_type IN ('donation', 'spend', 'level_up_reward', 'season_reward', 'cosmetic_purchase',
                     'gacha_pull', 'gacha_refund', 'identity_change', 'member_slot'));

-- ---------------------------------------------------------- kuota per role ----
CREATE OR REPLACE FUNCTION public.kyora_clan_role_quota(p_level INTEGER, p_role TEXT)
RETURNS INTEGER LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE p_role
    WHEN 'leader'  THEN 4
    WHEN 'vice'    THEN 1 + least(greatest(coalesce(p_level, 1), 1), 1000) / 50
    WHEN 'admiral' THEN 1 + least(greatest(coalesce(p_level, 1), 1), 1000) / 10
    WHEN 'officer' THEN 2 + least(greatest(coalesce(p_level, 1), 1), 1000) / 5
    WHEN 'member'  THEN 2147483647
    ELSE 0
  END;
$$;

-- ----------------------------------------------- kapasitas = level + slot beli ----
CREATE OR REPLACE FUNCTION public.kyora_clan_trg_cap_members()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_level INTEGER;
BEGIN
  SELECT coalesce(level, 1) INTO v_level FROM public.clan_progression WHERE clan_id = NEW.id;
  NEW.max_members := least(
    NEW.max_members,
    public.kyora_clan_max_members_for_level(coalesce(v_level, 1)) + coalesce(NEW.extra_member_slots, 0)
  );
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS trg_clan_cap_members ON public.clans;
CREATE TRIGGER trg_clan_cap_members
BEFORE INSERT OR UPDATE OF max_members, extra_member_slots ON public.clans
FOR EACH ROW EXECUTE FUNCTION public.kyora_clan_trg_cap_members();

CREATE OR REPLACE FUNCTION public.kyora_clan_trg_sync_kapasitas()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  UPDATE public.clans
  SET max_members = public.kyora_clan_max_members_for_level(NEW.level) + extra_member_slots
  WHERE id = NEW.clan_id;
  RETURN NEW;
END;
$$;

UPDATE public.clans c
SET max_members = public.kyora_clan_max_members_for_level(
      coalesce((SELECT p.level FROM public.clan_progression p WHERE p.clan_id = c.id), 1)
    ) + c.extra_member_slots;

-- ------------------------------------------------------------ beli slot anggota ----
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
  IF p_qty IS NULL OR p_qty < 1 OR p_qty > 100 THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Jumlah slot harus 1–100.');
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
  IF v_extra_baru > 100 THEN
    RETURN jsonb_build_object('ok', false, 'status', 409,
      'error', format('Slot tambahan maksimal 100. Sekarang %s, sisa kuota beli %s.', v_clan.extra_member_slots, 100 - v_clan.extra_member_slots));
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

-- ------------------------------------------------------------- matriks izin ----
DELETE FROM public.clan_role_permissions WHERE role IN ('leader', 'vice', 'admiral', 'officer', 'member');
INSERT INTO public.clan_role_permissions (role, permission) VALUES
  ('leader', 'edit_clan'), ('leader', 'edit_settings'), ('leader', 'disband_clan'),
  ('leader', 'transfer_leader'), ('leader', 'invite_member'), ('leader', 'review_requests'),
  ('leader', 'kick_member'), ('leader', 'change_role'), ('leader', 'post_announcement'),
  ('leader', 'pin_announcement'), ('leader', 'manage_wallet'), ('leader', 'buy_cosmetic'),
  ('leader', 'moderate_chat'),

  ('vice', 'edit_clan'), ('vice', 'invite_member'), ('vice', 'review_requests'),
  ('vice', 'kick_member'), ('vice', 'change_role'), ('vice', 'post_announcement'),
  ('vice', 'pin_announcement'), ('vice', 'moderate_chat'),

  ('admiral', 'invite_member'), ('admiral', 'review_requests'), ('admiral', 'kick_member'),
  ('admiral', 'change_role'), ('admiral', 'post_announcement'), ('admiral', 'pin_announcement'),
  ('admiral', 'moderate_chat'),

  ('officer', 'invite_member'), ('officer', 'review_requests'), ('officer', 'kick_member'),
  ('officer', 'post_announcement'), ('officer', 'moderate_chat')
ON CONFLICT (role, permission) DO NOTHING;

-- ------------------------------------------------------------------ ganti role ----
CREATE OR REPLACE FUNCTION public.kyora_clan_change_role(
  p_actor TEXT,
  p_clan_id UUID,
  p_target_id TEXT,
  p_new_role TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_clan public.clans%ROWTYPE;
  v_actor_role TEXT;
  v_actor_rank INTEGER;
  v_target_role TEXT;
  v_target_rank INTEGER;
  v_new_rank INTEGER;
  v_level INTEGER;
  v_quota INTEGER;
  v_terisi INTEGER;
  v_pemilik BOOLEAN;
BEGIN
  IF p_actor = p_target_id THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Tidak bisa mengubah role diri sendiri.');
  END IF;

  SELECT rank INTO v_new_rank FROM public.clan_roles WHERE role = p_new_role;
  IF v_new_rank IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Role tidak valid.');
  END IF;

  SELECT * INTO v_clan FROM public.clans WHERE id = p_clan_id AND status = 'active' FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;
  v_pemilik := v_clan.owner_id IS NOT DISTINCT FROM p_actor;

  SELECT m.role, r.rank INTO v_actor_role, v_actor_rank
  FROM public.clan_members m JOIN public.clan_roles r ON r.role = m.role
  WHERE m.clan_id = p_clan_id AND m.user_id = p_actor;

  IF v_actor_role IS NULL OR NOT public.kyora_clan_has_perm(v_actor_role, 'change_role') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin mengubah role anggota.');
  END IF;

  IF p_new_role = 'leader' AND NOT v_pemilik THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Hanya Pemilik clan yang bisa mengangkat Leader.');
  END IF;

  SELECT m.role, r.rank INTO v_target_role, v_target_rank
  FROM public.clan_members m JOIN public.clan_roles r ON r.role = m.role
  WHERE m.clan_id = p_clan_id AND m.user_id = p_target_id FOR UPDATE;

  IF v_target_role IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Anggota tidak ditemukan di clan ini.');
  END IF;

  IF v_clan.owner_id IS NOT DISTINCT FROM p_target_id THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Role Pemilik clan hanya bisa berpindah lewat transfer kepemimpinan.');
  END IF;

  -- Pemilik boleh mengatur Leader tambahan (peringkat setara); role lain wajib di bawah pelaku.
  IF v_actor_rank <= v_target_rank AND NOT (v_pemilik AND v_target_role = 'leader') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Tidak bisa mengubah role anggota yang setara atau lebih tinggi.');
  END IF;
  IF v_new_rank >= v_actor_rank AND NOT (v_pemilik AND p_new_role = 'leader') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Tidak bisa menaikkan role menjadi setara atau di atas dirimu.');
  END IF;

  IF v_target_role <> p_new_role THEN
    SELECT coalesce(level, 1) INTO v_level FROM public.clan_progression WHERE clan_id = p_clan_id;
    v_level := coalesce(v_level, 1);
    v_quota := public.kyora_clan_role_quota(v_level, p_new_role);
    SELECT count(*) INTO v_terisi
    FROM public.clan_members
    WHERE clan_id = p_clan_id AND role = p_new_role AND user_id <> p_target_id;
    IF v_terisi >= v_quota THEN
      RETURN jsonb_build_object('ok', false, 'status', 409,
        'error', CASE WHEN p_new_role = 'leader'
          THEN format('Slot Leader sudah penuh (%s/%s).', v_terisi, v_quota)
          ELSE format('Kuota role %s untuk clan Level %s sudah penuh (%s/%s).', p_new_role, v_level, v_terisi, v_quota) END);
    END IF;
  END IF;

  UPDATE public.clan_members SET role = p_new_role WHERE clan_id = p_clan_id AND user_id = p_target_id;

  INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata)
  VALUES (p_clan_id, p_actor, 'role_changed', p_target_id,
    format('Mengubah role %s menjadi %s.', v_target_role, p_new_role),
    jsonb_build_object('old_role', v_target_role, 'new_role', p_new_role));

  RETURN jsonb_build_object('ok', true, 'user_id', p_target_id, 'role', p_new_role);
END;
$$;

-- ----------------------------------------------------------- transfer kepemimpinan ----
CREATE OR REPLACE FUNCTION public.kyora_clan_transfer_leader(
  p_actor TEXT,
  p_clan_id UUID,
  p_target_id TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_clan public.clans%ROWTYPE;
  v_role TEXT;
BEGIN
  IF p_actor = p_target_id THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Tidak bisa transfer kepemimpinan ke diri sendiri.');
  END IF;

  SELECT * INTO v_clan FROM public.clans WHERE id = p_clan_id AND status = 'active' FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;
  IF v_clan.owner_id IS DISTINCT FROM p_actor
     OR NOT public.kyora_clan_has_perm('leader', 'transfer_leader') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Hanya Pemilik clan yang bisa mentransfer kepemimpinan.');
  END IF;

  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_target_id FOR UPDATE;
  IF v_role IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Calon Leader bukan anggota clan ini.');
  END IF;

  -- Pemilik lama turun ke Vice; calon jadi Leader + Pemilik baru (slot Leader dijaga trigger).
  UPDATE public.clan_members SET role = 'vice' WHERE clan_id = p_clan_id AND user_id = p_actor;
  UPDATE public.clan_members SET role = 'leader' WHERE clan_id = p_clan_id AND user_id = p_target_id;
  UPDATE public.clans SET owner_id = p_target_id, updated_at = now() WHERE id = p_clan_id;

  INSERT INTO public.clan_notifications (user_id, clan_id, type, title, body, metadata)
  VALUES (
    p_target_id, p_clan_id, 'leader_transfer',
    'Kamu menjadi Leader clan',
    format('Kamu sekarang menjadi Pemilik clan %s.', v_clan.name),
    jsonb_build_object('previous_leader_id', p_actor, 'clan_name', v_clan.name)
  );

  INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata)
  VALUES (p_clan_id, p_actor, 'leader_transferred', p_target_id,
    format('Memindahkan kepemimpinan kepada %s.', p_target_id),
    jsonb_build_object('previous_leader_id', p_actor, 'new_leader_id', p_target_id));

  RETURN jsonb_build_object('ok', true, 'new_leader_id', p_target_id, 'previous_leader_role', 'vice');
END;
$$;

-- ---------------------------------------------------------------- keluar clan ----
-- Hanya Pemilik yang tidak bisa keluar; Leader tambahan boleh keluar.
CREATE OR REPLACE FUNCTION public.kyora_clan_leave(
  p_actor TEXT,
  p_clan_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_role TEXT;
  v_pemilik TEXT;
BEGIN
  SELECT owner_id INTO v_pemilik FROM public.clans WHERE id = p_clan_id AND status = 'active' FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor FOR UPDATE;
  IF v_role IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Kamu bukan anggota clan ini.');
  END IF;

  IF v_pemilik IS NOT DISTINCT FROM p_actor THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Pemilik clan tidak bisa keluar tanpa transfer kepemimpinan.');
  END IF;

  INSERT INTO public.clan_rejoin_cooldown (user_id, clan_id, left_at) VALUES (p_actor, p_clan_id, now())
    ON CONFLICT (user_id, clan_id) DO UPDATE SET left_at = now();
  DELETE FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  RETURN jsonb_build_object('ok', true, 'clan_id', p_clan_id);
END;
$$;

-- ---------------------------------------------------------------- hapus clan ----
CREATE OR REPLACE FUNCTION public.kyora_clan_disband(p_actor TEXT, p_clan_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_pemilik TEXT;
BEGIN
  SELECT owner_id INTO v_pemilik FROM public.clans WHERE id = p_clan_id AND status = 'active' FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;
  IF v_pemilik IS DISTINCT FROM p_actor THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Hanya Pemilik clan yang bisa menghapus clan.');
  END IF;

  UPDATE public.clans SET status = 'disbanded', disbanded_at = now(), updated_at = now() WHERE id = p_clan_id;
  UPDATE public.clan_join_requests SET status = 'cancelled', decided_at = now() WHERE clan_id = p_clan_id AND status = 'pending';
  UPDATE public.clan_invites SET status = 'cancelled', responded_at = now() WHERE clan_id = p_clan_id AND status = 'pending';
  DELETE FROM public.clan_members WHERE clan_id = p_clan_id;

  RETURN jsonb_build_object('ok', true, 'clan_id', p_clan_id, 'status', 'disbanded');
END;
$$;

-- Clan baru: pembuat otomatis Pemilik.
CREATE OR REPLACE FUNCTION public.kyora_clan_trg_set_owner()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.role = 'leader' THEN
    UPDATE public.clans SET owner_id = NEW.user_id WHERE id = NEW.clan_id AND owner_id IS NULL;
  END IF;
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS trg_clan_set_owner ON public.clan_members;
CREATE TRIGGER trg_clan_set_owner
AFTER INSERT ON public.clan_members
FOR EACH ROW EXECUTE FUNCTION public.kyora_clan_trg_set_owner();

REVOKE ALL ON FUNCTION public.kyora_clan_buy_member_slots(TEXT, UUID, INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_change_role(TEXT, UUID, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_transfer_leader(TEXT, UUID, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_leave(TEXT, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_disband(TEXT, UUID) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_buy_member_slots(TEXT, UUID, INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_change_role(TEXT, UUID, TEXT, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_transfer_leader(TEXT, UUID, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_leave(TEXT, UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_disband(TEXT, UUID) TO service_role;

NOTIFY pgrst, 'reload schema';
