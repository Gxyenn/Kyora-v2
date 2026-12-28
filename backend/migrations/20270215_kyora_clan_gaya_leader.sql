-- Hanya Leader yang boleh mengganti badge, emblem, dan warna clan.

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
  IF v_role IS NULL OR v_role <> 'leader' THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Hanya Leader yang bisa mengganti badge clan.');
  END IF;

  IF p_level IS NOT NULL AND (p_level < 1 OR p_level > 1000) THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Level badge harus 1–1000.');
  END IF;

  UPDATE public.clans SET badge_display_level = p_level, updated_at = now() WHERE id = p_clan_id;
  RETURN jsonb_build_object('ok', true, 'badge_display_level', p_level);
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_gacha_equip(
  p_actor TEXT,
  p_clan_id UUID,
  p_item_id TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_role TEXT;
  v_item public.clan_gacha_items%ROWTYPE;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.clans WHERE id = p_clan_id AND status = 'active') THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;
  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL OR v_role <> 'leader' THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Hanya Leader yang bisa memasang emblem/warna clan.');
  END IF;
  SELECT * INTO v_item FROM public.clan_gacha_items WHERE id = p_item_id AND is_active = true;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Item gacha tidak ditemukan.');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.clan_gacha_inventory WHERE clan_id = p_clan_id AND item_id = p_item_id) THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Clan belum memiliki item ini.');
  END IF;
  INSERT INTO public.clan_gacha_equipped (clan_id, kind, item_id)
  VALUES (p_clan_id, v_item.kind, p_item_id)
  ON CONFLICT (clan_id, kind) DO UPDATE SET item_id = EXCLUDED.item_id, equipped_at = now();
  RETURN jsonb_build_object('ok', true, 'kind', v_item.kind, 'item_id', p_item_id);
END;
$$;

REVOKE ALL ON FUNCTION public.kyora_clan_set_badge_display(TEXT, UUID, INTEGER) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_set_badge_display(TEXT, UUID, INTEGER) TO service_role;
REVOKE ALL ON FUNCTION public.kyora_clan_gacha_equip(TEXT, UUID, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_gacha_equip(TEXT, UUID, TEXT) TO service_role;
