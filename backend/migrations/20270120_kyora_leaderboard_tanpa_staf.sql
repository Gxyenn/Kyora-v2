-- Kyora · Clan · Akun staf (developer/pemilik/admin/moderator) dan clan buatannya tidak masuk leaderboard.
-- Aman dijalankan berulang.
SELECT pg_advisory_xact_lock(20270120);

-- Akun staf (developer/pemilik/admin/moderator) & clan buatannya tidak ikut papan peringkat.
CREATE OR REPLACE FUNCTION public.kyora_akun_staf(p_user_id TEXT)
RETURNS BOOLEAN LANGUAGE sql STABLE AS $$
  SELECT coalesce((
    SELECT u.is_developer IS TRUE
        OR lower(coalesce(u.role, '')) = 'admin'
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
