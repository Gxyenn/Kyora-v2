-- ============================================================================================
--  Kyora — permintaan persetujuan Developer
--
--  Admin (bukan Developer utama) tidak lagi langsung mengangkat admin atau memblokir akun.
--  Tindakannya dicatat di sini sebagai `pending`, lalu muncul di Panel Developer untuk
--  disetujui atau ditolak. Developer utama (pemilik) tetap berlaku langsung.
--
--  Aman dijalankan berulang (idempotent).
-- ============================================================================================

CREATE TABLE IF NOT EXISTS public.staff_requests (
    id                uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    -- admin  : angkat admin (payload: tag, name, admin_tag_style)
    -- ban    : blokir akun   (payload: until_ms, reason)
    -- unban  : cabut blokir  (payload: {})
    kind              text        NOT NULL CHECK (kind IN ('admin', 'ban', 'unban')),
    target_id         text        NOT NULL,
    target_name       text        NOT NULL DEFAULT '',
    target_email      text        NOT NULL DEFAULT '',
    target_public_id  text        NOT NULL DEFAULT '',
    target_avatar     text        NOT NULL DEFAULT '',
    reason            text        NOT NULL DEFAULT '',
    payload           jsonb       NOT NULL DEFAULT '{}'::jsonb,
    requested_by      text        NOT NULL,
    requested_by_name text        NOT NULL DEFAULT '',
    status            text        NOT NULL DEFAULT 'pending'
                      CHECK (status IN ('pending', 'approved', 'rejected')),
    decided_by        text        NOT NULL DEFAULT '',
    decided_at        timestamptz,
    created_at        timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS staff_requests_pending_idx
    ON public.staff_requests (status, created_at DESC);
CREATE INDEX IF NOT EXISTS staff_requests_target_idx
    ON public.staff_requests (kind, target_id, status);

-- Tidak ada akses langsung dari klien: seluruh operasi lewat Edge Function (service role).
ALTER TABLE public.staff_requests ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS kyora_staff_requests_all ON public.staff_requests;
REVOKE ALL ON public.staff_requests FROM anon, authenticated;

-- Verifikasi:
--   SELECT status, kind, target_name, requested_by_name, created_at
--     FROM public.staff_requests ORDER BY created_at DESC LIMIT 20;
