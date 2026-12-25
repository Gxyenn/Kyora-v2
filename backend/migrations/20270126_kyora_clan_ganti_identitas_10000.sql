-- Kyora · Clan · Ganti identitas (nama dan/atau tag) = satu biaya tetap 10.000 Kyrstal dari kas clan.
--  Sebelumnya: nama 10.000, tag 300. Sekarang: nama ATAU tag, atau keduanya sekaligus, tetap 10.000 per simpan.
--  Deskripsi clan tidak berbayar (lewat PATCH /clan/:id seperti biasa).
-- Aman dijalankan berulang.
SELECT pg_advisory_xact_lock(20270126);

CREATE OR REPLACE FUNCTION public.kyora_clan_change_identity(
  p_actor TEXT,
  p_clan_id UUID,
  p_name TEXT DEFAULT NULL,
  p_tag TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_clan public.clans%ROWTYPE;
  v_role TEXT;
  v_name TEXT := nullif(btrim(coalesce(p_name, '')), '');
  v_tag TEXT := upper(nullif(btrim(coalesce(p_tag, '')), ''));
  v_new_name TEXT;
  v_new_tag TEXT;
  v_cost CONSTANT BIGINT := 10000;
  v_total_cost BIGINT := 0;
  v_wallet public.clan_wallets%ROWTYPE;
  v_sisa_detik INTEGER;
  v_balance_after BIGINT;
BEGIN
  SELECT * INTO v_clan FROM public.clans WHERE id = p_clan_id AND status = 'active' FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;
  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL OR NOT public.kyora_clan_has_perm(v_role, 'edit_clan') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin mengubah identitas clan.');
  END IF;

  IF v_name IS NOT NULL THEN
    IF v_name = v_clan.name THEN v_name := NULL;
    ELSIF char_length(v_name) < 3 OR char_length(v_name) > 24 OR v_name !~ '^[A-Za-z0-9 _.-]+$' THEN
      RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Nama clan harus 3–24 karakter huruf/angka/spasi/titik/strip.');
    END IF;
  END IF;
  IF v_tag IS NOT NULL THEN
    IF v_tag = upper(v_clan.tag) THEN v_tag := NULL;
    ELSIF v_tag !~ '^[A-Za-z0-9]{2,5}$' THEN
      RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Tag clan harus 2–5 karakter huruf atau angka.');
    END IF;
  END IF;
  IF v_name IS NULL AND v_tag IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Tidak ada perubahan identitas.');
  END IF;

  IF v_name IS NOT NULL AND v_clan.name_changed_at IS NOT NULL AND v_clan.name_changed_at + interval '30 days' > now() THEN
    v_sisa_detik := ceil(extract(epoch FROM (v_clan.name_changed_at + interval '30 days' - now())))::INTEGER;
    RETURN jsonb_build_object('ok', false, 'status', 429,
      'error', format('Nama clan hanya bisa diganti setiap 30 hari. Sisa %s hari.', ceil(v_sisa_detik / 86400.0)::INTEGER));
  END IF;
  IF v_tag IS NOT NULL AND v_clan.tag_changed_at IS NOT NULL AND v_clan.tag_changed_at + interval '30 days' > now() THEN
    v_sisa_detik := ceil(extract(epoch FROM (v_clan.tag_changed_at + interval '30 days' - now())))::INTEGER;
    RETURN jsonb_build_object('ok', false, 'status', 429,
      'error', format('Tag clan hanya bisa diganti setiap 30 hari. Sisa %s hari.', ceil(v_sisa_detik / 86400.0)::INTEGER));
  END IF;

  IF v_name IS NOT NULL AND EXISTS (SELECT 1 FROM public.clans WHERE status='active' AND id <> p_clan_id AND lower(btrim(name)) = lower(v_name)) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Nama clan sudah dipakai.');
  END IF;
  IF v_tag IS NOT NULL AND EXISTS (SELECT 1 FROM public.clans WHERE status='active' AND id <> p_clan_id AND upper(tag) = v_tag) THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Tag clan sudah dipakai.');
  END IF;

  -- Satu biaya tetap untuk nama dan/atau tag.
  v_total_cost := v_cost;

  INSERT INTO public.clan_wallets (clan_id) VALUES (p_clan_id) ON CONFLICT DO NOTHING;
  SELECT * INTO v_wallet FROM public.clan_wallets WHERE clan_id = p_clan_id FOR UPDATE;
  IF v_wallet.balance < v_total_cost THEN
    RETURN jsonb_build_object('ok', false, 'status', 409,
      'error', format('Kas clan kurang. Butuh %s Kyrstal.', v_total_cost));
  END IF;

  UPDATE public.clan_wallets
  SET balance = v_wallet.balance - v_total_cost,
      total_out = v_wallet.total_out + v_total_cost,
      updated_at = now()
  WHERE clan_id = p_clan_id;
  v_balance_after := v_wallet.balance - v_total_cost;

  INSERT INTO public.clan_wallet_ledger (
    clan_id, tx_type, amount, actor_id, balance_before, balance_after, note
  ) VALUES (
    p_clan_id, 'identity_change', v_total_cost, p_actor,
    v_wallet.balance, v_balance_after,
    concat_ws(' + ', CASE WHEN v_name IS NOT NULL THEN 'Ganti nama' END, CASE WHEN v_tag IS NOT NULL THEN 'Ganti tag' END)
  );

  v_new_name := coalesce(v_name, v_clan.name);
  v_new_tag := coalesce(v_tag, v_clan.tag);

  UPDATE public.clans SET
    name = v_new_name,
    tag = v_new_tag,
    name_changed_at = CASE WHEN v_name IS NOT NULL THEN now() ELSE name_changed_at END,
    tag_changed_at = CASE WHEN v_tag IS NOT NULL THEN now() ELSE tag_changed_at END,
    name_review_status = CASE WHEN v_name IS NOT NULL THEN 'pending' ELSE name_review_status END,
    tag_review_status = CASE WHEN v_tag IS NOT NULL THEN 'pending' ELSE tag_review_status END,
    updated_at = now()
  WHERE id = p_clan_id;

  -- Biaya dicatat sekali: di baris nama bila nama ikut berubah, selain itu di baris tag.
  IF v_name IS NOT NULL THEN
    INSERT INTO public.clan_identity_reviews (clan_id, actor_id, kind, old_value, new_value, cost_kyrstal)
    VALUES (p_clan_id, p_actor, 'name', v_clan.name, v_name, v_total_cost);
    INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata, category)
    VALUES (p_clan_id, p_actor, 'identity_changed', p_clan_id,
      format('Mengganti nama clan menjadi %s.', v_name),
      jsonb_build_object('old_name', v_clan.name, 'new_name', v_name), 'pengaturan');
  END IF;
  IF v_tag IS NOT NULL THEN
    INSERT INTO public.clan_identity_reviews (clan_id, actor_id, kind, old_value, new_value, cost_kyrstal)
    VALUES (p_clan_id, p_actor, 'tag', v_clan.tag, v_tag, CASE WHEN v_name IS NULL THEN v_total_cost ELSE 0 END);
    INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata, category)
    VALUES (p_clan_id, p_actor, 'tag_changed', p_clan_id,
      format('Mengganti tag clan menjadi %s.', v_tag),
      jsonb_build_object('old_tag', v_clan.tag, 'new_tag', v_tag), 'pengaturan');
  END IF;

  RETURN jsonb_build_object(
    'ok', true, 'clan_id', p_clan_id, 'name', v_new_name, 'tag', v_new_tag,
    'cost_total', v_total_cost, 'balance_after', v_balance_after,
    'name_review_status', CASE WHEN v_name IS NOT NULL THEN 'pending' ELSE v_clan.name_review_status END,
    'tag_review_status', CASE WHEN v_tag IS NOT NULL THEN 'pending' ELSE v_clan.tag_review_status END
  );
EXCEPTION
  WHEN unique_violation THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Nama atau tag clan sudah dipakai.');
END;
$$;

REVOKE ALL ON FUNCTION public.kyora_clan_change_identity(TEXT, UUID, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_change_identity(TEXT, UUID, TEXT, TEXT) TO service_role;

NOTIFY pgrst, 'reload schema';
