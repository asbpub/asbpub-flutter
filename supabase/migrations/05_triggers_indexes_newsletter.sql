-- =============================================================================
-- 05 — updated_at triggers, newsletter, indexes
-- Re-runnable.
-- =============================================================================

CREATE OR REPLACE TRIGGER update_profiles_modtime
    BEFORE UPDATE ON public.profiles
    FOR EACH ROW EXECUTE PROCEDURE update_modified_column();

CREATE OR REPLACE TRIGGER update_user_settings_modtime
    BEFORE UPDATE ON public.user_settings
    FOR EACH ROW EXECUTE PROCEDURE update_modified_column();

CREATE OR REPLACE TRIGGER update_orders_modtime
    BEFORE UPDATE ON public.orders
    FOR EACH ROW EXECUTE PROCEDURE update_modified_column();

CREATE OR REPLACE TRIGGER update_reading_progress_modtime
    BEFORE UPDATE ON public.reading_progress
    FOR EACH ROW EXECUTE PROCEDURE update_modified_column();

CREATE OR REPLACE TRIGGER update_highlights_modtime
    BEFORE UPDATE ON public.highlights
    FOR EACH ROW EXECUTE PROCEDURE update_modified_column();

CREATE OR REPLACE TRIGGER update_notes_modtime
    BEFORE UPDATE ON public.notes
    FOR EACH ROW EXECUTE PROCEDURE update_modified_column();


DO $$ BEGIN
    CREATE TYPE newsletter_channel AS ENUM ('email', 'push', 'telegram');
EXCEPTION WHEN duplicate_object THEN null; END $$;

DO $$ BEGIN
    CREATE TYPE newsletter_category AS ENUM ('novel', 'magazine', 'essay', 'short_story', 'flash_fiction', 'updates');
EXCEPTION WHEN duplicate_object THEN null; END $$;

CREATE TABLE IF NOT EXISTS public.newsletter_subscriptions (
    id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
    user_id UUID REFERENCES public.profiles(id) ON DELETE CASCADE NOT NULL,
    channel newsletter_channel DEFAULT 'email' NOT NULL,
    category newsletter_category NOT NULL,
    is_active BOOLEAN DEFAULT true NOT NULL,
    updated_at TIMESTAMPTZ DEFAULT now() NOT NULL,
    UNIQUE(user_id, channel, category)
);

CREATE OR REPLACE TRIGGER update_newsletter_modtime
    BEFORE UPDATE ON public.newsletter_subscriptions
    FOR EACH ROW EXECUTE PROCEDURE update_modified_column();

ALTER TABLE public.newsletter_subscriptions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can manage own subscriptions" ON public.newsletter_subscriptions;
CREATE POLICY "Users can manage own subscriptions" ON public.newsletter_subscriptions
    FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);


CREATE INDEX IF NOT EXISTS idx_reading_progress_user_slug ON public.reading_progress(user_id, content_slug);
CREATE INDEX IF NOT EXISTS idx_highlights_user_slug       ON public.highlights(user_id, content_slug);
CREATE INDEX IF NOT EXISTS idx_notes_user_slug            ON public.notes(user_id, content_slug);
CREATE INDEX IF NOT EXISTS idx_bookmarks_user_slug        ON public.bookmarks(user_id, content_slug);
CREATE INDEX IF NOT EXISTS idx_entitlements_user          ON public.entitlements(user_id);
CREATE INDEX IF NOT EXISTS idx_orders_user                ON public.orders(user_id);
CREATE INDEX IF NOT EXISTS idx_orders_code                ON public.orders(order_code);
