-- =============================================================================
-- 04 — Paywall: premium contents and the 'saved' access type
-- Re-runnable.
-- =============================================================================

ALTER TYPE access_type ADD VALUE IF NOT EXISTS 'saved';

ALTER TABLE public.reading_progress
ADD COLUMN IF NOT EXISTS percentage INTEGER DEFAULT 0,
ADD COLUMN IF NOT EXISTS is_completed BOOLEAN DEFAULT false;

CREATE TABLE IF NOT EXISTS public.premium_contents (
    slug TEXT PRIMARY KEY,
    content_chunks JSONB NOT NULL,
    price INTEGER NOT NULL DEFAULT 0
);

ALTER TABLE public.premium_contents ENABLE ROW LEVEL SECURITY;

-- The paywall itself. A member sees the text of a work only when a matching
-- entitlement row exists. 'saved' is deliberately not in the list: bookmarking
-- a work must not unlock it. Everything else that means "this person may read
-- it" is listed, promo included — a row that grants nothing is worse than no
-- row at all, because it fails silently.
DROP POLICY IF EXISTS "Users can read their purchased contents" ON public.premium_contents;
CREATE POLICY "Users can read their purchased contents"
    ON public.premium_contents
    FOR SELECT
    USING (
        EXISTS (
            SELECT 1 FROM public.entitlements
            WHERE user_id = auth.uid()
              AND content_slug = premium_contents.slug
              AND access_type IN ('purchase', 'gift', 'subscription', 'admin', 'promo')
        )
    );

-- Legacy cleanup, kept so a fresh database ends up in the same shape.
DROP TABLE IF EXISTS public.purchases CASCADE;
ALTER TABLE public.profiles DROP COLUMN IF EXISTS is_premium;
