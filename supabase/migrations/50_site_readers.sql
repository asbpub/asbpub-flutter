-- 50: guest readers -- people the publisher lets read every paid work.
--
-- A guest reader opens every paid work, as an admin does, and nothing more:
-- gifts are paid for like anyone else's (only admins, and creators on their
-- own works, issue free gifts), there is no admin flag in the page, and the
-- creators' panel knows nothing of it. A pre-order stays closed until its
-- release day, as for buyers.
--
-- Add someone:
--   INSERT INTO public.site_readers (email, note) VALUES ('someone@gmail.com', 'name');
-- Take it back:
--   DELETE FROM public.site_readers WHERE email = 'someone@gmail.com';
-- See the list:
--   SELECT * FROM public.site_readers ORDER BY created_at;

BEGIN;

CREATE TABLE IF NOT EXISTS public.site_readers (
    email      TEXT PRIMARY KEY,
    note       TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT site_readers_email_not_blank_chk CHECK (btrim(email) <> '')
);

-- Same lower/trim as site_admins (migration 33).
DROP TRIGGER IF EXISTS site_readers_normalize_email ON public.site_readers;
CREATE TRIGGER site_readers_normalize_email
    BEFORE INSERT OR UPDATE OF email ON public.site_readers
    FOR EACH ROW EXECUTE FUNCTION public.normalize_site_admin_email();

ALTER TABLE public.site_readers ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.site_readers FROM anon, authenticated;
GRANT ALL ON public.site_readers TO service_role;

CREATE OR REPLACE FUNCTION public.is_site_reader()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
    SELECT auth.uid() IS NOT NULL
       AND EXISTS (
           SELECT 1
           FROM public.site_readers r
           WHERE r.email = lower(btrim(coalesce(auth.jwt() ->> 'email', '')))
       );
$$;

REVOKE ALL ON FUNCTION public.is_site_reader() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_site_reader() TO authenticated, service_role;

-- The second lock on the paid text (see 33 and 46): the policy must know the
-- guest reader too, or the Worker opens the door and the database refuses.
DROP POLICY IF EXISTS "Users can read their purchased contents" ON public.premium_contents;
CREATE POLICY "Users can read their purchased contents"
    ON public.premium_contents
    FOR SELECT TO authenticated
    USING (
        public.is_site_admin()
        OR EXISTS (
            SELECT 1 FROM public.entitlements
            WHERE user_id = auth.uid()
              AND content_slug = premium_contents.slug
              AND access_type IN ('admin', 'creator')
        )
        OR (
            (
                public.is_site_reader()
                OR EXISTS (
                    SELECT 1 FROM public.entitlements
                    WHERE user_id = auth.uid()
                      AND content_slug = premium_contents.slug
                      AND access_type IN ('purchase', 'gift', 'subscription', 'promo')
                )
            )
            AND (premium_contents.release_at IS NULL OR premium_contents.release_at <= now())
        )
    );

-- The first guest reader.
INSERT INTO public.site_readers (email, note)
VALUES ('ramin1372namaki@gmail.com', 'رامین نمکی')
ON CONFLICT (email) DO NOTHING;

COMMIT;
