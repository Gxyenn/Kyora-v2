-- Kyora: level & XP pengguna. Aman dijalankan berulang.
CREATE TABLE IF NOT EXISTS public.user_xp (
  user_id    text PRIMARY KEY REFERENCES public.users(id) ON DELETE CASCADE,
  xp         bigint NOT NULL DEFAULT 0,
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.user_xp ENABLE ROW LEVEL SECURITY;

-- Menambah XP dari detik tontonan: 100 XP per menit. Detik yang diakui tidak boleh melebihi
-- waktu nyata sejak klaim terakhir (maks 6 jam), jadi permintaan beruntun tidak menghasilkan XP.
CREATE OR REPLACE FUNCTION public.kyora_add_xp(p_user text, p_seconds integer)
RETURNS TABLE (total bigint, gained integer)
LANGUAGE plpgsql
AS $$
DECLARE
  terakhir timestamptz;
  detik    integer;
  tambah   integer;
BEGIN
  INSERT INTO public.user_xp (user_id, updated_at)
  VALUES (p_user, now() - interval '1 hour')
  ON CONFLICT (user_id) DO NOTHING;

  SELECT x.updated_at INTO terakhir FROM public.user_xp x WHERE x.user_id = p_user FOR UPDATE;

  detik := GREATEST(0, LEAST(p_seconds, floor(extract(epoch FROM now() - terakhir))::integer + 2, 21600));
  tambah := round(detik * 100 / 60.0)::integer;

  RETURN QUERY
    UPDATE public.user_xp x
       SET xp = x.xp + tambah, updated_at = now()
     WHERE x.user_id = p_user
    RETURNING x.xp, tambah;
END;
$$;

REVOKE ALL ON FUNCTION public.kyora_add_xp(text, integer) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.kyora_add_xp(text, integer) TO service_role;
