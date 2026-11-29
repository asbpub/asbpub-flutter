-- Rollback for 46_release_gate.sql: restores the policy from 33_site_admins.sql
-- exactly. The release_at column is kept (harmless; the old policy ignores it).

BEGIN;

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
              AND access_type IN ('purchase', 'gift', 'subscription', 'admin', 'promo', 'creator')
        )
    );

COMMIT;
