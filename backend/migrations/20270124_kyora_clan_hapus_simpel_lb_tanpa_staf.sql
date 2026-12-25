-- Kyora · Clan · (1) Hapus clan dari panel disederhanakan, (2) clan buatan/pimpinan staf tidak masuk leaderboard.
--  - Alasan suspend/hapus TIDAK wajib lagi (ada teks bawaan).
--  - Aksi baru `purge`: hapus PERMANEN clan dari database (cascade) supaya hilang juga dari panel.
--  - Fungsi kyora_clan_purge_dead(): bersihkan sekaligus semua clan berstatus deleted/disbanded.
--  - Leaderboard kembali menyaring clan yang dibuat / dipimpin akun Developer/Admin/Moderator/Owner/Staf.
-- Aman dijalankan berulang.
SELECT pg_advisory_xact_lock(20270124);

CREATE OR REPLACE FUNCTION public.kyora_akun_staf(p_user_id TEXT)
RETURNS BOOLEAN LANGUAGE sql STABLE AS $$
  SELECT coalesce((
    SELECT u.is_developer IS TRUE
        OR lower(coalesce(u.role, '')) IN ('admin', 'moderator', 'developer', 'owner')
        OR lower(btrim(coalesce(u.tag, ''))) IN ('developer', 'moderator', 'admin', 'owner', 'staff', 'staf')
    FROM public.users u WHERE u.id = p_user_id
  ), false);
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_staf(p_clan_id UUID)
RETURNS BOOLEAN LANGUAGE sql STABLE AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.clans c WHERE c.id = p_clan_id AND public.kyora_akun_staf(c.created_by)
  ) OR EXISTS (
    SELECT 1 FROM public.clan_members m
    WHERE m.clan_id = p_clan_id AND m.role = 'leader' AND public.kyora_akun_staf(m.user_id)
  );
$$;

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
  IF p_action NOT IN ('suspend', 'activate', 'delete', 'purge') THEN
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
    IF v_reason = '' THEN v_reason := 'Di-suspend oleh admin'; END IF;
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
  ELSIF p_action = 'purge' THEN
    -- Hapus PERMANEN: baris clan + seluruh data turunannya (ON DELETE CASCADE) hilang dari database.
    INSERT INTO public.clan_leave_log (user_id, left_at)
    SELECT user_id, now() FROM public.clan_members WHERE clan_id = p_clan_id
    ON CONFLICT (user_id) DO UPDATE SET left_at = now();
    SELECT count(*) INTO v_removed FROM public.clan_members WHERE clan_id = p_clan_id;
    INSERT INTO public.clan_admin_audit (actor, action, clan_id, clan_name, reason, metadata)
    VALUES (v_actor, 'purge_clan', p_clan_id, v_clan.name, coalesce(nullif(v_reason, ''), 'Dihapus permanen oleh admin'),
      jsonb_build_object('previous_status', v_clan.status, 'members_removed', v_removed));
    DELETE FROM public.clans WHERE id = p_clan_id;
    RETURN jsonb_build_object('ok', true, 'clan_id', p_clan_id, 'status', 'purged', 'members_removed', v_removed);
  ELSE
    IF v_clan.status IN ('deleted', 'disbanded') THEN
      RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Clan sudah dihapus. Pakai hapus permanen supaya hilang dari panel.');
    END IF;
    IF v_reason = '' THEN v_reason := 'Dihapus oleh admin'; END IF;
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
  SELECT count(*) INTO v_total FROM public.clans WHERE status = 'active' AND NOT public.kyora_clan_staf(id);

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
      CASE
        WHEN v_period = 'all' AND v_metric = 'xp' THEN coalesce(p.xp, 0)
        WHEN v_period = 'all' AND v_metric = 'level' THEN coalesce(p.level, 1)
        WHEN v_period = 'all' AND v_metric = 'activity' THEN
          coalesce((SELECT sum(mc.total_xp) FROM public.clan_member_contributions mc WHERE mc.clan_id = c.id), 0)
        WHEN v_metric = 'activity' THEN
          coalesce((SELECT count(*) FROM public.clan_wallet_ledger l WHERE l.clan_id = c.id AND l.created_at >= v_since), 0)
        ELSE
          coalesce((SELECT sum(l.amount * 10) FROM public.clan_wallet_ledger l WHERE l.clan_id = c.id AND l.tx_type = 'donation' AND l.created_at >= v_since), 0)
      END AS score
    FROM public.clans c
    LEFT JOIN public.clan_progression p ON p.clan_id = c.id
    WHERE c.status = 'active' AND NOT public.kyora_clan_staf(c.id)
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

CREATE OR REPLACE FUNCTION public.kyora_clan_purge_dead(p_actor TEXT DEFAULT 'panel')
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_n INTEGER;
BEGIN
  INSERT INTO public.clan_admin_audit (actor, action, clan_id, clan_name, reason, metadata)
  SELECT coalesce(nullif(btrim(p_actor), ''), 'panel'), 'purge_clan', c.id, c.name,
         'Pembersihan massal clan terhapus', jsonb_build_object('previous_status', c.status)
  FROM public.clans c WHERE c.status IN ('deleted', 'disbanded');
  DELETE FROM public.clans WHERE status IN ('deleted', 'disbanded');
  GET DIAGNOSTICS v_n = ROW_COUNT;
  RETURN jsonb_build_object('ok', true, 'purged', v_n);
END;
$$;

REVOKE ALL ON FUNCTION public.kyora_clan_admin_action(TEXT, TEXT, UUID, TEXT, JSONB) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_purge_dead(TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_akun_staf(TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_staf(UUID) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_admin_action(TEXT, TEXT, UUID, TEXT, JSONB) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_purge_dead(TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_akun_staf(TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_staf(UUID) TO service_role;

NOTIFY pgrst, 'reload schema';
