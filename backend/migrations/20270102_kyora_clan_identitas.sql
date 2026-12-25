-- Kyora · Clan · Fase 4: identitas (nama/tag berbayar + cooldown + review), kategori log,
-- papan pengumuman (bulletin). Aman dijalankan berulang. Tidak ada DROP/TRUNCATE/DELETE data pengguna.
SELECT pg_advisory_xact_lock(20270102);

-- ------------------------------------------------------------ kolom identitas ----
ALTER TABLE public.clans ADD COLUMN IF NOT EXISTS name_changed_at TIMESTAMPTZ;
ALTER TABLE public.clans ADD COLUMN IF NOT EXISTS tag_changed_at TIMESTAMPTZ;
ALTER TABLE public.clans ADD COLUMN IF NOT EXISTS name_review_status TEXT NOT NULL DEFAULT 'none';
ALTER TABLE public.clans ADD COLUMN IF NOT EXISTS tag_review_status TEXT NOT NULL DEFAULT 'none';
DO $$ BEGIN
  ALTER TABLE public.clans ADD CONSTRAINT clans_name_review_status_check
    CHECK (name_review_status IN ('none', 'pending', 'approved', 'rejected'));
EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN
  ALTER TABLE public.clans ADD CONSTRAINT clans_tag_review_status_check
    CHECK (tag_review_status IN ('none', 'pending', 'approved', 'rejected'));
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

ALTER TABLE public.clans ADD COLUMN IF NOT EXISTS bulletin_text TEXT NOT NULL DEFAULT '';
ALTER TABLE public.clans ADD COLUMN IF NOT EXISTS bulletin_pinned BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE public.clans ADD COLUMN IF NOT EXISTS bulletin_updated_by TEXT REFERENCES public.users(id) ON DELETE SET NULL ON UPDATE CASCADE;
ALTER TABLE public.clans ADD COLUMN IF NOT EXISTS bulletin_updated_at TIMESTAMPTZ;
DO $$ BEGIN
  ALTER TABLE public.clans ADD CONSTRAINT clans_bulletin_text_check CHECK (char_length(bulletin_text) <= 1000);
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

CREATE TABLE IF NOT EXISTS public.clan_identity_reviews (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  clan_id       UUID NOT NULL REFERENCES public.clans(id) ON DELETE CASCADE,
  actor_id      TEXT REFERENCES public.users(id) ON DELETE SET NULL ON UPDATE CASCADE,
  kind          TEXT NOT NULL CHECK (kind IN ('name', 'tag')),
  old_value     TEXT NOT NULL,
  new_value     TEXT NOT NULL,
  status        TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'rejected')),
  cost_kyrstal  BIGINT NOT NULL DEFAULT 0 CHECK (cost_kyrstal >= 0),
  reviewed_by   TEXT REFERENCES public.users(id) ON DELETE SET NULL ON UPDATE CASCADE,
  reviewed_at   TIMESTAMPTZ,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS clan_identity_reviews_clan_idx
  ON public.clan_identity_reviews (clan_id, status, created_at DESC, id DESC);

-- -------------------------------------------------------- kategori activity ----
ALTER TABLE public.clan_activity ADD COLUMN IF NOT EXISTS category TEXT NOT NULL DEFAULT 'umum';
DO $$ BEGIN
  ALTER TABLE public.clan_activity ADD CONSTRAINT clan_activity_category_check
    CHECK (category IN ('umum', 'ekonomi', 'member', 'pengaturan'));
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

UPDATE public.clan_activity SET category = CASE
  WHEN action_type IN ('wallet_donation','wallet_spend','level_up','cosmetic_bought','season_reward') THEN 'ekonomi'
  WHEN action_type IN ('member_joined','member_left','member_kicked','role_changed','leader_transferred','request_created','request_approved','request_rejected') THEN 'member'
  WHEN action_type IN ('identity_changed','tag_changed','announcement_posted','announcement_pinned','announcement_unpinned','bulletin_updated','recruitment_changed','chat_muted') THEN 'pengaturan'
  ELSE 'umum'
END
WHERE category = 'umum';

CREATE OR REPLACE FUNCTION public.kyora_clan_trg_activity_member()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata, category)
    VALUES (
      NEW.clan_id, NEW.user_id,
      CASE WHEN NEW.role = 'leader' THEN 'clan_created' ELSE 'member_joined' END,
      NEW.user_id,
      CASE WHEN NEW.role = 'leader' THEN 'Membuat clan baru.' ELSE 'Bergabung ke clan.' END,
      jsonb_build_object('role', NEW.role),
      CASE WHEN NEW.role = 'leader' THEN 'umum' ELSE 'member' END
    );
    RETURN NEW;
  ELSIF TG_OP = 'UPDATE' AND NEW.role IS DISTINCT FROM OLD.role THEN
    INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata, category)
    VALUES (NEW.clan_id, NEW.user_id, 'role_changed', NEW.user_id,
      format('Peran berubah dari %s menjadi %s.', OLD.role, NEW.role),
      jsonb_build_object('old_role', OLD.role, 'new_role', NEW.role), 'member');
    RETURN NEW;
  ELSIF TG_OP = 'DELETE' THEN
    IF EXISTS (SELECT 1 FROM public.clans WHERE id = OLD.clan_id AND status = 'active') AND EXISTS (SELECT 1 FROM public.users WHERE id = OLD.user_id) THEN
      INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata, category)
      VALUES (OLD.clan_id, OLD.user_id, 'member_left', OLD.user_id,
        'Keluar dari clan.', jsonb_build_object('role', OLD.role), 'member');
    END IF;
    RETURN OLD;
  END IF;
  RETURN NULL;
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_trg_activity_ledger()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata, category)
  VALUES (
    NEW.clan_id, NEW.actor_id,
    CASE
      WHEN NEW.tx_type = 'donation' THEN 'wallet_donation'
      WHEN NEW.tx_type = 'level_up_reward' THEN 'level_up'
      WHEN NEW.tx_type = 'cosmetic_purchase' THEN 'cosmetic_bought'
      WHEN NEW.tx_type = 'season_reward' THEN 'season_reward'
      WHEN NEW.tx_type = 'gacha_pull' THEN 'wallet_spend'
      WHEN NEW.tx_type = 'gacha_refund' THEN 'wallet_refund'
      WHEN NEW.tx_type = 'identity_change' THEN 'identity_fee'
      ELSE 'wallet_spend'
    END,
    NEW.id::text,
    CASE
      WHEN NEW.tx_type = 'donation' THEN format('Berdonasi %s Kyrstal ke clan.', NEW.amount)
      WHEN NEW.tx_type = 'level_up_reward' THEN format('%s (+%s Kyrstal).', NEW.note, NEW.amount)
      ELSE coalesce(nullif(NEW.note, ''), format('Transaksi wallet %s (%s Kyrstal).', NEW.tx_type, NEW.amount))
    END,
    jsonb_build_object('tx_type', NEW.tx_type, 'amount', NEW.amount),
    'ekonomi'
  );
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.kyora_clan_trg_activity_announcement()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata, category)
    VALUES (NEW.clan_id, NEW.author_id, 'announcement_posted', NEW.id::text,
      format('Membuat pengumuman: %s', NEW.title), jsonb_build_object('title', NEW.title), 'pengaturan');
  ELSIF TG_OP = 'UPDATE' AND NEW.pinned IS DISTINCT FROM OLD.pinned THEN
    INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata, category)
    VALUES (NEW.clan_id, NEW.author_id,
      CASE WHEN NEW.pinned THEN 'announcement_pinned' ELSE 'announcement_unpinned' END,
      NEW.id::text,
      CASE WHEN NEW.pinned THEN format('Menyematkan pengumuman: %s', NEW.title)
           ELSE format('Melepas sematan pengumuman: %s', NEW.title) END,
      jsonb_build_object('title', NEW.title), 'pengaturan');
  END IF;
  RETURN NEW;
END;
$$;

-- Trigger log permintaan bergabung (MINTA JOIN / DITERIMA / DITOLAK)
CREATE OR REPLACE FUNCTION public.kyora_clan_trg_activity_request()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata, category)
    VALUES (NEW.clan_id, NEW.user_id, 'request_created', NEW.user_id,
      'Mengajukan bergabung ke clan.', jsonb_build_object('request_id', NEW.id, 'message', NEW.message), 'member');
  ELSIF TG_OP = 'UPDATE' AND OLD.status = 'pending' AND NEW.status IN ('approved', 'rejected') THEN
    INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata, category)
    VALUES (NEW.clan_id, NEW.decided_by,
      CASE WHEN NEW.status = 'approved' THEN 'request_approved' ELSE 'request_rejected' END,
      NEW.user_id,
      CASE WHEN NEW.status = 'approved' THEN 'Menerima permintaan bergabung.' ELSE 'Menolak permintaan bergabung.' END,
      jsonb_build_object('request_id', NEW.id), 'member');
  END IF;
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS trg_clan_activity_request ON public.clan_join_requests;
CREATE TRIGGER trg_clan_activity_request
AFTER INSERT OR UPDATE OF status ON public.clan_join_requests
FOR EACH ROW EXECUTE FUNCTION public.kyora_clan_trg_activity_request();

-- Kick: tambah log DIKELUARKAN dengan aktor pengurus.
CREATE OR REPLACE FUNCTION public.kyora_clan_kick(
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
  v_actor_role TEXT;
  v_target_role TEXT;
  v_actor_rank INTEGER;
  v_target_rank INTEGER;
BEGIN
  IF p_actor = p_target_id THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Tidak bisa mengeluarkan diri sendiri.');
  END IF;
  PERFORM 1 FROM public.clans WHERE id = p_clan_id AND status = 'active' FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;
  SELECT m.role, r.rank INTO v_actor_role, v_actor_rank
  FROM public.clan_members m JOIN public.clan_roles r ON r.role = m.role
  WHERE m.clan_id = p_clan_id AND m.user_id = p_actor;
  IF v_actor_role IS NULL OR NOT public.kyora_clan_has_perm(v_actor_role, 'kick_member') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Kamu tidak punya izin mengeluarkan anggota.');
  END IF;
  SELECT m.role, r.rank INTO v_target_role, v_target_rank
  FROM public.clan_members m JOIN public.clan_roles r ON r.role = m.role
  WHERE m.clan_id = p_clan_id AND m.user_id = p_target_id FOR UPDATE;
  IF v_target_role IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Anggota tidak ditemukan di clan ini.');
  END IF;
  IF v_actor_rank <= v_target_rank THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Tidak bisa mengeluarkan anggota dengan role setara atau lebih tinggi.');
  END IF;
  INSERT INTO public.clan_leave_log (user_id, left_at) VALUES (p_target_id, now())
    ON CONFLICT (user_id) DO UPDATE SET left_at = now();
  DELETE FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_target_id;
  INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata, category)
  VALUES (p_clan_id, p_actor, 'member_kicked', p_target_id,
    'Dikeluarkan dari clan oleh pengurus.', jsonb_build_object('role', v_target_role), 'member');
  RETURN jsonb_build_object('ok', true, 'kicked_user_id', p_target_id);
END;
$$;

-- ------------------------------------------------------------- identitas RPC ----
CREATE OR REPLACE FUNCTION public.kyora_clan_identity_check(
  p_clan_id UUID DEFAULT NULL,
  p_name TEXT DEFAULT NULL,
  p_tag TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_name TEXT := nullif(btrim(coalesce(p_name, '')), '');
  v_tag TEXT := upper(nullif(btrim(coalesce(p_tag, '')), ''));
  v_name_ok BOOLEAN := true;
  v_tag_ok BOOLEAN := true;
  v_name_reason TEXT := NULL;
  v_tag_reason TEXT := NULL;
BEGIN
  IF v_name IS NOT NULL THEN
    IF char_length(v_name) < 3 OR char_length(v_name) > 24 OR v_name !~ '^[A-Za-z0-9 _.-]+$' THEN
      v_name_ok := false; v_name_reason := 'Nama clan harus 3–24 karakter huruf/angka/spasi/titik/strip.';
    ELSIF EXISTS (SELECT 1 FROM public.clans WHERE status = 'active' AND id IS DISTINCT FROM p_clan_id AND lower(btrim(name)) = lower(v_name)) THEN
      v_name_ok := false; v_name_reason := 'Nama clan sudah dipakai.';
    END IF;
  END IF;
  IF v_tag IS NOT NULL THEN
    IF v_tag !~ '^[A-Za-z0-9]{2,5}$' THEN
      v_tag_ok := false; v_tag_reason := 'Tag clan harus 2–5 karakter huruf atau angka.';
    ELSIF EXISTS (SELECT 1 FROM public.clans WHERE status = 'active' AND id IS DISTINCT FROM p_clan_id AND upper(tag) = v_tag) THEN
      v_tag_ok := false; v_tag_reason := 'Tag clan sudah dipakai.';
    END IF;
  END IF;
  RETURN jsonb_build_object('ok', true, 'name_available', v_name_ok, 'tag_available', v_tag_ok,
    'name_reason', v_name_reason, 'tag_reason', v_tag_reason);
END;
$$;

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
  v_cost_name CONSTANT BIGINT := 500;
  v_cost_tag CONSTANT BIGINT := 300;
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

  IF v_name IS NOT NULL THEN v_total_cost := v_total_cost + v_cost_name; END IF;
  IF v_tag IS NOT NULL THEN v_total_cost := v_total_cost + v_cost_tag; END IF;

  INSERT INTO public.clan_wallets (clan_id) VALUES (p_clan_id) ON CONFLICT DO NOTHING;
  SELECT * INTO v_wallet FROM public.clan_wallets WHERE clan_id = p_clan_id FOR UPDATE;
  IF v_wallet.balance < v_total_cost THEN
    RETURN jsonb_build_object('ok', false, 'status', 409,
      'error', format('Saldo kas clan tidak mencukupi. Butuh %s Kyrstal.', v_total_cost));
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

  IF v_name IS NOT NULL THEN
    INSERT INTO public.clan_identity_reviews (clan_id, actor_id, kind, old_value, new_value, cost_kyrstal)
    VALUES (p_clan_id, p_actor, 'name', v_clan.name, v_name, v_cost_name);
    INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata, category)
    VALUES (p_clan_id, p_actor, 'identity_changed', p_clan_id,
      format('Mengganti nama clan menjadi %s.', v_name),
      jsonb_build_object('old_name', v_clan.name, 'new_name', v_name), 'pengaturan');
  END IF;
  IF v_tag IS NOT NULL THEN
    INSERT INTO public.clan_identity_reviews (clan_id, actor_id, kind, old_value, new_value, cost_kyrstal)
    VALUES (p_clan_id, p_actor, 'tag', v_clan.tag, v_tag, v_cost_tag);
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

CREATE OR REPLACE FUNCTION public.kyora_clan_review_identity(
  p_actor TEXT,
  p_review_id UUID,
  p_approve BOOLEAN
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_is_admin BOOLEAN;
  v_rev public.clan_identity_reviews%ROWTYPE;
  v_status TEXT := CASE WHEN p_approve THEN 'approved' ELSE 'rejected' END;
BEGIN
  SELECT (role = 'admin' OR coalesce(is_developer, false)) INTO v_is_admin FROM public.users WHERE id = p_actor;
  IF coalesce(v_is_admin, false) IS NOT TRUE THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Hanya admin yang bisa meninjau identitas clan.');
  END IF;
  SELECT * INTO v_rev FROM public.clan_identity_reviews WHERE id = p_review_id FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Antrian review tidak ditemukan.');
  END IF;
  IF v_rev.status <> 'pending' THEN
    RETURN jsonb_build_object('ok', false, 'status', 409, 'error', 'Review ini sudah diproses.');
  END IF;
  UPDATE public.clan_identity_reviews
  SET status = v_status, reviewed_by = p_actor, reviewed_at = now()
  WHERE id = p_review_id;
  IF v_rev.kind = 'name' THEN
    UPDATE public.clans SET name_review_status = v_status, updated_at = now() WHERE id = v_rev.clan_id;
  ELSE
    UPDATE public.clans SET tag_review_status = v_status, updated_at = now() WHERE id = v_rev.clan_id;
  END IF;
  RETURN jsonb_build_object('ok', true, 'review_id', p_review_id, 'status', v_status);
END;
$$;

-- -------------------------------------------------------------- bulletin RPC ----
CREATE OR REPLACE FUNCTION public.kyora_clan_set_bulletin(
  p_actor TEXT,
  p_clan_id UUID,
  p_text TEXT,
  p_pinned BOOLEAN DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_role TEXT;
  v_text TEXT := btrim(coalesce(p_text, ''));
BEGIN
  IF char_length(v_text) > 1000 THEN
    RETURN jsonb_build_object('ok', false, 'status', 400, 'error', 'Papan pengumuman maksimal 1000 karakter.');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.clans WHERE id = p_clan_id AND status = 'active') THEN
    RETURN jsonb_build_object('ok', false, 'status', 404, 'error', 'Clan tidak ditemukan.');
  END IF;
  SELECT role INTO v_role FROM public.clan_members WHERE clan_id = p_clan_id AND user_id = p_actor;
  IF v_role IS NULL OR NOT public.kyora_clan_has_perm(v_role, 'post_announcement') THEN
    RETURN jsonb_build_object('ok', false, 'status', 403, 'error', 'Hanya Officer ke atas yang bisa mengubah papan pengumuman.');
  END IF;
  UPDATE public.clans SET
    bulletin_text = v_text,
    bulletin_pinned = coalesce(p_pinned, bulletin_pinned),
    bulletin_updated_by = p_actor,
    bulletin_updated_at = now(),
    updated_at = now()
  WHERE id = p_clan_id;
  INSERT INTO public.clan_activity (clan_id, actor_id, action_type, target_id, summary, metadata, category)
  VALUES (p_clan_id, p_actor, 'bulletin_updated', p_clan_id,
    CASE WHEN v_text = '' THEN 'Mengosongkan papan pengumuman.' ELSE 'Memperbarui papan pengumuman clan.' END,
    jsonb_build_object('pinned', coalesce(p_pinned, false)), 'pengaturan');
  RETURN jsonb_build_object('ok', true, 'bulletin_text', v_text,
    'bulletin_pinned', (SELECT bulletin_pinned FROM public.clans WHERE id = p_clan_id));
END;
$$;

-- -------------------------------------------------------------------- RLS ----
ALTER TABLE public.clan_identity_reviews ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.clan_identity_reviews FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clan_identity_reviews TO service_role;

REVOKE ALL ON FUNCTION public.kyora_clan_identity_check(UUID, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_change_identity(TEXT, UUID, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_review_identity(TEXT, UUID, BOOLEAN) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_set_bulletin(TEXT, UUID, TEXT, BOOLEAN) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_identity_check(UUID, TEXT, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_change_identity(TEXT, UUID, TEXT, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_review_identity(TEXT, UUID, BOOLEAN) TO service_role;
GRANT EXECUTE ON FUNCTION public.kyora_clan_set_bulletin(TEXT, UUID, TEXT, BOOLEAN) TO service_role;

NOTIFY pgrst, 'reload schema';
