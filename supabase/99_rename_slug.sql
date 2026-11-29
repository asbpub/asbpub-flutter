-- =============================================================================
-- 99 — Rename a published slug. NOT a migration; run by hand when needed.
-- Replace OLD-SLUG and NEW-SLUG everywhere below, then run all seven together.
-- =============================================================================

BEGIN;

UPDATE public.entitlements     SET content_slug = 'NEW-SLUG' WHERE content_slug = 'OLD-SLUG';
UPDATE public.order_items      SET content_slug = 'NEW-SLUG' WHERE content_slug = 'OLD-SLUG';
UPDATE public.reading_progress SET content_slug = 'NEW-SLUG' WHERE content_slug = 'OLD-SLUG';
UPDATE public.highlights       SET content_slug = 'NEW-SLUG' WHERE content_slug = 'OLD-SLUG';
UPDATE public.notes            SET content_slug = 'NEW-SLUG' WHERE content_slug = 'OLD-SLUG';
UPDATE public.bookmarks        SET content_slug = 'NEW-SLUG' WHERE content_slug = 'OLD-SLUG';
UPDATE public.premium_contents SET slug         = 'NEW-SLUG' WHERE slug         = 'OLD-SLUG';

COMMIT;
