-- Kyora · Clan · Clan buatan akun staf (developer/admin/moderator/owner) terbuka SEMUA, Level tetap 1.
--  1. clans.unlock_all: penanda clan staf. Dipasang otomatis oleh trigger saat clan dibuat staf,
--     dan di-backfill untuk clan staf yang sudah ada.
--  2. Semua item gacha (emblem & warna) dan semua kosmetik langsung dimiliki clan unlock_all.
--     Item/kosmetik baru yang ditambahkan nanti juga otomatis dibagikan.
--  3. clans.badge_display_level: tampilan badge pilihan Leader/Vice (1–1000) khusus clan unlock_all.
--     Level & XP clan TIDAK diubah; hanya tampilan badge.
-- Aman dijalankan berulang.
SELECT pg_advisory_xact_lock(20270206);

-- ------------------------------------------------------------------- 1. kolom ----
ALTER TABLE public.clans ADD COLUMN IF NOT EXISTS unlock_all BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE public.clans ADD COLUMN IF NOT EXISTS badge_display_level INTEGER;

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'clans_badge_display_level_chk') THEN
    ALTER TABLE public.clans
      ADD CONSTRAINT clans_badge_display_level_chk
      CHECK (badge_display_level IS NULL OR badge_display_level BETWEEN 1 AND 1000);
  END IF;
END $$;

-- Kosmetik yang diberikan ke clan staf dicatat sebagai 'staff'.
DO $$
DECLARE
  r RECORD;
BEGIN
  FOR r IN
    SELECT c.conname
    FROM pg_constraint c
    JOIN pg_class t ON t.oid = c.conrelid
    JOIN pg_namespace n ON n.oid = t.relnamespace
    WHERE n.nspname = 'public'
      AND t.relname = 'clan_owned_cosmetics'
      AND c.contype = 'c'
      AND pg_get_constraintdef(c.oid) ILIKE '%acquired_via%'
  LOOP
    EXECUTE format('ALTER TABLE public.clan_owned_cosmetics DROP CONSTRAINT IF EXISTS %I', r.conname);
  END LOOP;
  ALTER TABLE public.clan_owned_cosmetics
    ADD CONSTRAINT clan_owned_cosmetics_acquired_via_chk
    CHECK (acquired_via IN ('wallet', 'level', 'season', 'staff'));
END $$;

-- ------------------------------------------------------------- 2. definisi staf ----
-- Sama dengan aturan staf di leaderboard.ts (role admin/moderator/developer/owner, flag developer, atau tag staf).
CREATE OR REPLACE FUNCTION public.kyora_is_staff(p_user TEXT)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT coalesce((
    SELECT u.is_developer = true
        OR lower(coalesce(u.role::text, '')) IN ('admin', 'moderator', 'developer', 'owner')
        OR lower(btrim(coalesce(u.tag, ''))) IN ('developer', 'moderator', 'admin', 'owner', 'staff', 'staf')
    FROM public.users u
    WHERE u.id = p_user
  ), false);
$$;

-- ------------------------------------------------------- 3. buka semua untuk clan ----
CREATE OR REPLACE FUNCTION public.kyora_clan_unlock_all(p_clan_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  UPDATE public.clans SET unlock_all = true WHERE id = p_clan_id AND unlock_all = false;

  INSERT INTO public.clan_gacha_inventory (clan_id, item_id)
  SELECT p_clan_id, i.id FROM public.clan_gacha_items i WHERE i.is_active = true
  ON CONFLICT DO NOTHING;

  INSERT INTO public.clan_owned_cosmetics (clan_id, cosmetic_id, acquired_via)
  SELECT p_clan_id, c.id, 'staff' FROM public.clan_cosmetics c WHERE c.is_active = true
  ON CONFLICT DO NOTHING;
END;
$$;

-- Clan baru yang dibuat staf: terbuka semua. Level & XP tidak disentuh (tetap Lv 1).
CREATE OR REPLACE FUNCTION public.kyora_clan_staf_trigger()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NEW.created_by IS NOT NULL AND public.kyora_is_staff(NEW.created_by) THEN
    PERFORM public.kyora_clan_unlock_all(NEW.id);
  END IF;
  RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS clans_staf_unlock ON public.clans;
CREATE TRIGGER clans_staf_unlock
  AFTER INSERT ON public.clans
  FOR EACH ROW EXECUTE FUNCTION public.kyora_clan_staf_trigger();

-- Item gacha / kosmetik baru langsung dibagikan ke semua clan unlock_all.
CREATE OR REPLACE FUNCTION public.kyora_clan_item_baru_trigger()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NEW.is_active IS NOT TRUE THEN
    RETURN NULL;
  END IF;
  IF TG_TABLE_NAME = 'clan_gacha_items' THEN
    INSERT INTO public.clan_gacha_inventory (clan_id, item_id)
    SELECT c.id, NEW.id FROM public.clans c WHERE c.unlock_all = true
    ON CONFLICT DO NOTHING;
  ELSIF TG_TABLE_NAME = 'clan_cosmetics' THEN
    INSERT INTO public.clan_owned_cosmetics (clan_id, cosmetic_id, acquired_via)
    SELECT c.id, NEW.id, 'staff' FROM public.clans c WHERE c.unlock_all = true
    ON CONFLICT DO NOTHING;
  END IF;
  RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS clan_gacha_items_unlock_all ON public.clan_gacha_items;
CREATE TRIGGER clan_gacha_items_unlock_all
  AFTER INSERT ON public.clan_gacha_items
  FOR EACH ROW EXECUTE FUNCTION public.kyora_clan_item_baru_trigger();

DROP TRIGGER IF EXISTS clan_cosmetics_unlock_all ON public.clan_cosmetics;
CREATE TRIGGER clan_cosmetics_unlock_all
  AFTER INSERT ON public.clan_cosmetics
  FOR EACH ROW EXECUTE FUNCTION public.kyora_clan_item_baru_trigger();

-- Backfill: clan staf yang sudah ada (buatan staf atau dipimpin staf) dibuka semua.
DO $$
DECLARE
  r RECORD;
BEGIN
  FOR r IN
    SELECT DISTINCT c.id
    FROM public.clans c
    LEFT JOIN public.clan_members m ON m.clan_id = c.id AND m.role = 'leader'
    WHERE c.status = 'active'
      AND (
        (c.created_by IS NOT NULL AND public.kyora_is_staff(c.created_by))
        OR (m.user_id IS NOT NULL AND public.kyora_is_staff(m.user_id))
      )
  LOOP
    PERFORM public.kyora_clan_unlock_all(r.id);
  END LOOP;
END $$;

-- ------------------------------------------- 4. pilih tampilan badge (clan unlock_all) ----
-- p_level NULL = kembali mengikuti level asli clan.
CREATE OR REPLACE FUNCTION public.kyora_clan_set_badge_display(
  p_actor TEXT,
  p_clan_id UUID,
  p_level INTEGER
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_role TEXT;
  v_unlock BOOLEAN;
BEGIN
  SELECT unlock_all INTO v_unlock FROM public.clans WHERE id = p_clan_id AND status = 'active';
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;
  IF v_unlock IS NOT TRUE THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Badge hanya bisa dipilih bebas di clan yang terbuka semua.');
  END IF;

  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL OR v_role NOT IN ('leader', 'vice') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Hanya Leader atau Vice Leader yang bisa mengganti badge clan.');
  END IF;

  IF p_level IS NOT NULL AND (p_level < 1 OR p_level > 1000) THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Level badge harus 1–1000.');
  END IF;

  UPDATE public.clans SET badge_display_level = p_level, updated_at = now() WHERE id = p_clan_id;
  RETURN jsonb_build_object('ok', true, 'badge_display_level', p_level);
END;
$$;

REVOKE ALL ON FUNCTION public.kyora_is_staff(TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_unlock_all(UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_staf_trigger() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_item_baru_trigger() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_set_badge_display(TEXT, UUID, INTEGER) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_is_staff(TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_unlock_all(UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_set_badge_display(TEXT, UUID, INTEGER) TO service_role;
