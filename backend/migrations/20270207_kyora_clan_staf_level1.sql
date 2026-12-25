-- Kyora · Clan · Clan buatan staf (unlock_all) dikunci di Level 1.
--  1. Trigger BEFORE pada clan_progression: untuk clan unlock_all, xp & level selalu 0 / 1,
--     jadi donasi/XP berikutnya tidak pernah menaikkan level (dan tidak memicu hadiah naik level).
--  2. Kapasitas anggota clan staf tidak ikut turun: mengikuti nilai terbesar antara kapasitas
--     sekarang dan kapasitas Level 1 (+ slot tambahan), sehingga anggota yang sudah ada tidak
--     melebihi batas setelah level diturunkan.
--  3. Clan staf yang sudah terlanjur naik level direset ke Level 1 (XP 0). Dompet, kontribusi,
--     dan anggota tidak dihapus. Clan yang baru ditandai unlock_all ikut direset otomatis.
-- Aman dijalankan berulang.
SELECT pg_advisory_xact_lock(20270207);

-- ------------------------------------------------ 2. kapasitas tidak turun untuk clan staf ----
CREATE OR REPLACE FUNCTION public.kyora_clan_trg_sync_kapasitas()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  UPDATE public.clans
  SET max_members = CASE
        WHEN unlock_all IS TRUE THEN
          greatest(max_members, public.kyora_clan_max_members_for_level(NEW.level) + extra_member_slots)
        ELSE
          public.kyora_clan_max_members_for_level(NEW.level) + extra_member_slots
      END
  WHERE id = NEW.clan_id;
  RETURN NEW;
END;
$$;

-- ------------------------------------------------------------ 1. kunci Level 1 ----
CREATE OR REPLACE FUNCTION public.kyora_clan_progression_kunci_staf()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF EXISTS (SELECT 1 FROM public.clans c WHERE c.id = NEW.clan_id AND c.unlock_all IS TRUE) THEN
    NEW.xp := 0;
    NEW.level := 1;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_clan_progression_kunci_staf ON public.clan_progression;
CREATE TRIGGER trg_clan_progression_kunci_staf
  BEFORE INSERT OR UPDATE ON public.clan_progression
  FOR EACH ROW EXECUTE FUNCTION public.kyora_clan_progression_kunci_staf();

-- ------------------------------------------------ 3. reset clan staf yang sudah naik level ----
CREATE OR REPLACE FUNCTION public.kyora_clan_reset_level_staf(p_clan_id UUID)
RETURNS VOID LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  INSERT INTO public.clan_progression (clan_id, xp, level) VALUES (p_clan_id, 0, 1)
  ON CONFLICT (clan_id) DO UPDATE SET xp = 0, level = 1, updated_at = now();
END;
$$;

-- Clan yang baru ditandai unlock_all (mis. leader berganti ke staf) ikut direset.
CREATE OR REPLACE FUNCTION public.kyora_clan_unlock_reset_trg()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NEW.unlock_all IS TRUE AND OLD.unlock_all IS DISTINCT FROM TRUE THEN
    PERFORM public.kyora_clan_reset_level_staf(NEW.id);
  END IF;
  RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_clan_unlock_reset ON public.clans;
CREATE TRIGGER trg_clan_unlock_reset
  AFTER UPDATE OF unlock_all ON public.clans
  FOR EACH ROW EXECUTE FUNCTION public.kyora_clan_unlock_reset_trg();

-- Kapasitas diamankan DULU (nilai sekarang jadi batas bawah), baru level diturunkan.
UPDATE public.clans c
SET max_members = greatest(c.max_members, public.kyora_clan_max_members_for_level(1) + c.extra_member_slots)
WHERE c.unlock_all IS TRUE;

DO $$
DECLARE r RECORD;
BEGIN
  FOR r IN SELECT id FROM public.clans WHERE unlock_all IS TRUE LOOP
    PERFORM public.kyora_clan_reset_level_staf(r.id);
  END LOOP;
END $$;

REVOKE ALL ON FUNCTION public.kyora_clan_reset_level_staf(UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_progression_kunci_staf() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.kyora_clan_unlock_reset_trg() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_clan_reset_level_staf(UUID) TO service_role;
