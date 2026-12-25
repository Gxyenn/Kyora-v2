-- Kyora: Clan tahap 4 — leaderboard, season, dan kosmetik clan.
-- Aman dijalankan berulang (idempoten). Tidak ada DROP/TRUNCATE/DELETE data pengguna.
SELECT pg_advisory_xact_lock(20261225);

-- ---------------------------------------------------------------------- seasons ----
CREATE TABLE IF NOT EXISTS public.clan_seasons (
  id                     UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name                   TEXT NOT NULL,
  starts_at              TIMESTAMPTZ NOT NULL,
  ends_at                TIMESTAMPTZ NOT NULL,
  status                 TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'closed')),
  rewards_distributed_at TIMESTAMPTZ,
  created_at             TIMESTAMPTZ NOT NULL DEFAULT now(),
  CHECK (ends_at > starts_at)
);
CREATE UNIQUE INDEX IF NOT EXISTS clan_seasons_one_active_idx
  ON public.clan_seasons (status) WHERE status = 'active';

CREATE TABLE IF NOT EXISTS public.clan_season_standings (
  season_id      UUID NOT NULL REFERENCES public.clan_seasons(id) ON DELETE CASCADE,
  clan_id        UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  xp             BIGINT NOT NULL DEFAULT 0 CHECK (xp >= 0),
  activity_score BIGINT NOT NULL DEFAULT 0 CHECK (activity_score >= 0),
  rank           INTEGER,
  reward_kyrstal BIGINT NOT NULL DEFAULT 0 CHECK (reward_kyrstal >= 0),
  rewarded_at    TIMESTAMPTZ,
  PRIMARY KEY (season_id, clan_id)
);
CREATE INDEX IF NOT EXISTS clan_season_standings_rank_idx
  ON public.clan_season_standings (season_id, xp DESC, activity_score DESC, clan_id);

-- Seed season perdana bila belum ada season sama sekali
INSERT INTO public.clan_seasons (name, starts_at, ends_at, status)
SELECT
  'Season 1: Dawn of Aurora',
  date_trunc('month', now() AT TIME ZONE 'Asia/Jakarta') AT TIME ZONE 'Asia/Jakarta',
  (date_trunc('month', now() AT TIME ZONE 'Asia/Jakarta') + interval '1 month') AT TIME ZONE 'Asia/Jakarta',
  'active'
WHERE NOT EXISTS (SELECT 1 FROM public.clan_seasons);

-- --------------------------------------------------------------------- cosmetics ----
CREATE TABLE IF NOT EXISTS public.clan_cosmetics (
  id             TEXT PRIMARY KEY,
  kind           TEXT NOT NULL CHECK (kind IN ('badge', 'banner', 'logo')),
  name           TEXT NOT NULL,
  description    TEXT NOT NULL DEFAULT '',
  asset_url      TEXT NOT NULL DEFAULT '',
  unlock_type    TEXT NOT NULL CHECK (unlock_type IN ('level', 'season', 'wallet')),
  required_level INTEGER NOT NULL DEFAULT 1 CHECK (required_level >= 1),
  price_kyrstal  BIGINT NOT NULL DEFAULT 0 CHECK (price_kyrstal >= 0),
  is_active      BOOLEAN NOT NULL DEFAULT true,
  created_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.clan_owned_cosmetics (
  clan_id      UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  cosmetic_id  TEXT NOT NULL REFERENCES public.clan_cosmetics(id) ON DELETE CASCADE,
  acquired_via TEXT NOT NULL CHECK (acquired_via IN ('wallet', 'level', 'season')),
  acquired_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (clan_id, cosmetic_id)
);

CREATE TABLE IF NOT EXISTS public.clan_equipped_cosmetics (
  clan_id     UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  kind        TEXT NOT NULL CHECK (kind IN ('badge', 'banner', 'logo')),
  cosmetic_id TEXT NOT NULL REFERENCES public.clan_cosmetics(id) ON DELETE CASCADE,
  equipped_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (clan_id, kind)
);

-- Seed katalog kosmetik bawaan Kyora
INSERT INTO public.clan_cosmetics (id, kind, name, description, asset_url, unlock_type, required_level, price_kyrstal) VALUES
  ('badge_aurora_spark',   'badge',  'Aurora Spark',   'Lencana kristal fajar untuk clan aktif.', '', 'wallet', 1, 100),
  ('badge_midnight_crest', 'badge',  'Midnight Crest', 'Lencana malam ungu bagi clan Level 3.',  '', 'level',  3, 0),
  ('badge_season_victor',  'badge',  'Season Victor',  'Lencana eksklusif juara Season.',        '', 'season', 1, 0),
  ('banner_cosmic_nebula', 'banner', 'Cosmic Nebula',  'Banner aurora kosmik untuk profil clan.', 'https://cdn.kyora.local/clan/banner-nebula.webp', 'wallet', 1, 250),
  ('banner_eclipse_violet','banner', 'Eclipse Violet', 'Banner gerhana ungu eksklusif Level 5.',  'https://cdn.kyora.local/clan/banner-eclipse.webp', 'level', 5, 0),
  ('logo_crystal_sigil',   'logo',   'Crystal Sigil',  'Logo segi-enam kristal khas Kyora.',     'https://cdn.kyora.local/clan/logo-sigil.webp',   'wallet', 1, 150)
ON CONFLICT (id) DO NOTHING;

-- ------------------------------------------------------- indeks bantu leaderboard ----
CREATE INDEX IF NOT EXISTS clan_progression_xp_idx ON public.clan_progression (xp DESC, level DESC, clan_id);
CREATE INDEX IF NOT EXISTS clan_progression_lvl_idx ON public.clan_progression (level DESC, xp DESC, clan_id);

-- ---------------------------------------------------------------- leaderboard RPC ----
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

-- ---------------------------------------------------------- tutup season & reward ----
CREATE OR REPLACE FUNCTION public.kyora_clan_close_season(
  p_season_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_season public.clan_seasons%ROWTYPE;
  v_rec RECORD;
  v_rank INTEGER := 0;
  v_reward BIGINT;
  v_wallet public.clan_wallets%ROWTYPE;
  v_distributed INTEGER := 0;
BEGIN
  SELECT * INTO v_season FROM public.clan_seasons WHERE id = p_season_id FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Season tidak ditemukan.');
  END IF;

  IF v_season.rewards_distributed_at IS NOT NULL THEN
    RETURN jsonb_build_object('ok', true, 'already_distributed', true, 'season_id', p_season_id);
  END IF;

  FOR v_rec IN (
    SELECT
      c.id AS clan_id,
      coalesce(p.xp, 0) AS xp,
      coalesce((SELECT count(*) FROM public.clan_wallet_ledger l WHERE l.clan_id = c.id AND l.created_at >= v_season.starts_at AND l.created_at <= v_season.ends_at), 0) AS activity_score
    FROM public.clans c
    LEFT JOIN public.clan_progression p ON p.clan_id = c.id
    WHERE c.status = 'active'
    ORDER BY coalesce(p.xp, 0) DESC, activity_score DESC, c.id ASC
  ) LOOP
    v_rank := v_rank + 1;
    v_reward := CASE
      WHEN v_rank = 1 THEN 500
      WHEN v_rank = 2 THEN 300
      WHEN v_rank = 3 THEN 200
      WHEN v_rank <= 10 THEN 50
      ELSE 0
    END;

    INSERT INTO public.clan_season_standings (
      season_id, clan_id, xp, activity_score, rank, reward_kyrstal, rewarded_at
    ) VALUES (
      p_season_id, v_rec.clan_id, v_rec.xp, v_rec.activity_score, v_rank, v_reward,
      CASE WHEN v_reward > 0 THEN now() ELSE NULL END
    )
    ON CONFLICT (season_id, clan_id) DO NOTHING;

    IF v_reward > 0 THEN
      SELECT * INTO v_wallet FROM public.clan_wallets WHERE clan_id = v_rec.clan_id FOR UPDATE;
      UPDATE public.clan_wallets
      SET balance = v_wallet.balance + v_reward,
          total_in = v_wallet.total_in + v_reward,
          updated_at = now()
      WHERE clan_id = v_rec.clan_id;

      INSERT INTO public.clan_wallet_ledger (
        clan_id, tx_type, amount, actor_id, balance_before, balance_after, note
      ) VALUES (
        v_rec.clan_id, 'season_reward', v_reward, NULL,
        v_wallet.balance, v_wallet.balance + v_reward,
        format('Hadiah %s peringkat #%s', v_season.name, v_rank)
      );

      IF v_rank <= 3 THEN
        INSERT INTO public.clan_owned_cosmetics (clan_id, cosmetic_id, acquired_via)
        VALUES (v_rec.clan_id, 'badge_season_victor', 'season')
        ON CONFLICT DO NOTHING;
      END IF;

      v_distributed := v_distributed + 1;
    END IF;
  END LOOP;

  UPDATE public.clan_seasons
  SET status = 'closed', rewards_distributed_at = now()
  WHERE id = p_season_id;

  RETURN jsonb_build_object(
    'ok', true,
    'season_id', p_season_id,
    'ranked_clans', v_rank,
    'rewarded_clans', v_distributed
  );
END;
$$;

-- ---------------------------------------------------------- beli & pakai kosmetik ----
CREATE OR REPLACE FUNCTION public.kyora_clan_buy_cosmetic(
  p_actor TEXT,
  p_clan_id UUID,
  p_cosmetic_id TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_role TEXT;
  v_cos public.clan_cosmetics%ROWTYPE;
  v_prog public.clan_progression%ROWTYPE;
  v_wallet public.clan_wallets%ROWTYPE;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.clans WHERE id = p_clan_id AND status = 'active') THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL OR NOT public.kyora_clan_has_perm(v_role, 'buy_cosmetic') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin membeli kosmetik clan.');
  END IF;

  SELECT * INTO v_cos FROM public.clan_cosmetics WHERE id = p_cosmetic_id AND is_active = true;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Kosmetik tidak ditemukan.');
  END IF;

  IF EXISTS (SELECT 1 FROM public.clan_owned_cosmetics WHERE clan_id = p_clan_id AND cosmetic_id = p_cosmetic_id) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Kosmetik ini sudah dimiliki clan.');
  END IF;

  IF v_cos.unlock_type = 'season' THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kosmetik ini hanya diperoleh dari hadiah Season.');
  END IF;

  SELECT * INTO v_prog FROM public.clan_progression WHERE clan_id = p_clan_id;
  IF coalesce(v_prog.level, 1) < v_cos.required_level THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', format('Membutuhkan Clan Level %s.', v_cos.required_level));
  END IF;

  IF v_cos.unlock_type = 'wallet' AND v_cos.price_kyrstal > 0 THEN
    SELECT * INTO v_wallet FROM public.clan_wallets WHERE clan_id = p_clan_id FOR UPDATE;
    IF NOT FOUND OR v_wallet.balance < v_cos.price_kyrstal THEN
      RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Saldo wallet clan tidak mencukupi.');
    END IF;

    UPDATE public.clan_wallets
    SET balance = v_wallet.balance - v_cos.price_kyrstal,
        total_out = v_wallet.total_out + v_cos.price_kyrstal,
        updated_at = now()
    WHERE clan_id = p_clan_id;

    INSERT INTO public.clan_wallet_ledger (
      clan_id, tx_type, amount, actor_id, balance_before, balance_after, note
    ) VALUES (
      p_clan_id, 'cosmetic_purchase', v_cos.price_kyrstal, p_actor,
      v_wallet.balance, v_wallet.balance - v_cos.price_kyrstal,
      format('Beli kosmetik: %s', v_cos.name)
    );
  END IF;

  INSERT INTO public.clan_owned_cosmetics (clan_id, cosmetic_id, acquired_via)
  VALUES (p_clan_id, p_cosmetic_id, v_cos.unlock_type);

  RETURN jsonb_build_object('ok', true, 'cosmetic_id', p_cosmetic_id, 'acquired_via', v_cos.unlock_type);
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_equip_cosmetic(
  p_actor TEXT,
  p_clan_id UUID,
  p_cosmetic_id TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_role TEXT;
  v_cos public.clan_cosmetics%ROWTYPE;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.clans WHERE id = p_clan_id AND status = 'active') THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;

  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL OR NOT public.kyora_clan_has_perm(v_role, 'edit_clan') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin memasang kosmetik clan.');
  END IF;

  SELECT * INTO v_cos FROM public.clan_cosmetics WHERE id = p_cosmetic_id;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Kosmetik tidak ditemukan.');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.clan_owned_cosmetics WHERE clan_id = p_clan_id AND cosmetic_id = p_cosmetic_id) THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Clan belum memiliki kosmetik ini.');
  END IF;

  INSERT INTO public.clan_equipped_cosmetics (clan_id, kind, cosmetic_id, equipped_at)
  VALUES (p_clan_id, v_cos.kind, p_cosmetic_id, now())
  ON CONFLICT (clan_id, kind) DO UPDATE SET
    cosmetic_id = EXCLUDED.cosmetic_id,
    equipped_at = now();

  IF v_cos.kind = 'banner' AND v_cos.asset_url <> '' THEN
    UPDATE public.clans SET banner_url = v_cos.asset_url, updated_at = now() WHERE id = p_clan_id;
  ELSIF v_cos.kind = 'logo' AND v_cos.asset_url <> '' THEN
    UPDATE public.clans SET logo_url = v_cos.asset_url, updated_at = now() WHERE id = p_clan_id;
  END IF;

  RETURN jsonb_build_object('ok', true, 'kind', v_cos.kind, 'cosmetic_id', p_cosmetic_id);
END;
$$;

-- ------------------------------------------------------------------- RLS & grant ----
ALTER TABLE public.clan_seasons            ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_season_standings   ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_cosmetics          ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_owned_cosmetics    ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clan_equipped_cosmetics ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.clan_seasons            FROM anon, authenticated;
REVOKE ALL ON public.clan_season_standings   FROM anon, authenticated;
REVOKE ALL ON public.clan_cosmetics          FROM anon, authenticated;
REVOKE ALL ON public.clan_owned_cosmetics    FROM anon, authenticated;
REVOKE ALL ON public.clan_equipped_cosmetics FROM anon, authenticated;

GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_seasons            TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_season_standings   TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_cosmetics          TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_owned_cosmetics    TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_equipped_cosmetics TO service_role;

REVOKE ALL ON FUNCTION public.kyora_clan_leaderboard(TEXT, TEXT, INTEGER, INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_close_season(UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_buy_cosmetic(TEXT, UUID, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_equip_cosmetic(TEXT, UUID, TEXT) FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.kyora_clan_leaderboard(TEXT, TEXT, INTEGER, INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_close_season(UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_buy_cosmetic(TEXT, UUID, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_equip_cosmetic(TEXT, UUID, TEXT) TO service_role;

NOTIFY pgrst, 'reload schema';
