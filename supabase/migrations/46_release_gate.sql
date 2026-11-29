-- 46: release gate for pre-order works (rebuilt from the September branch).
--
-- premium_contents.release_at already exists in production (an earlier run of
-- the old migration 29 on the release-gate branch). The policy that checked it
-- was later replaced by 33_site_admins.sql, so the gate is not enforced today.
-- This file puts the release check back into the CURRENT policy:
-- site admins, and 'admin' / 'creator' entitlements (proofreading lanes), read
-- at any time; every other entitled reader reads only once release_at has
-- passed by the database's own now(). NULL release_at means no gate.
-- Rollback: 46_release_gate_ROLLBACK.sql restores the policy from 33 verbatim.

BEGIN;

ALTER TABLE public.premium_contents
    ADD COLUMN IF NOT EXISTS release_at TIMESTAMPTZ;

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
            EXISTS (
                SELECT 1 FROM public.entitlements
                WHERE user_id = auth.uid()
                  AND content_slug = premium_contents.slug
                  AND access_type IN ('purchase', 'gift', 'subscription', 'promo')
            )
            AND (premium_contents.release_at IS NULL OR premium_contents.release_at <= now())
        )
    );

COMMIT;
