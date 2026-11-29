-- =============================================================================
-- 03 — Row level security
-- Re-runnable. Policies are dropped before they are created.
--
-- Row level security decides WHICH ROWS a role may touch. The GRANTs in
-- 07_grants.sql decide WHETHER the role may touch the table at all. You need
-- both: a grant without a policy blocks everything, a policy without a grant
-- blocks everything too.
-- =============================================================================

ALTER TABLE public.profiles                  ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_settings             ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.orders                    ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.order_items               ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.entitlements              ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reading_progress          ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.highlights                ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.notes                     ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.bookmarks                 ENABLE ROW LEVEL SECURITY;


-- --- profiles: see 08_harden_profiles.sql, which replaces the old open policy


-- --- user_settings ------------------------------------------------------------
DROP POLICY IF EXISTS "Users can view own settings" ON public.user_settings;
CREATE POLICY "Users can view own settings" ON public.user_settings
    FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can update own settings" ON public.user_settings;
CREATE POLICY "Users can update own settings" ON public.user_settings
    FOR UPDATE USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);


-- --- orders and order items ---------------------------------------------------
-- Read only. Orders are created and completed by the Worker with the service
-- key, never by the browser.
DROP POLICY IF EXISTS "Users can view own orders" ON public.orders;
CREATE POLICY "Users can view own orders" ON public.orders
    FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can view own order items" ON public.order_items;
CREATE POLICY "Users can view own order items" ON public.order_items
    FOR SELECT USING (
        EXISTS (SELECT 1 FROM public.orders WHERE orders.id = order_items.order_id AND orders.user_id = auth.uid())
    );


-- --- entitlements -------------------------------------------------------------
-- A member may add and remove their own 'saved' rows and nothing else. A row
-- with access_type 'purchase' can only be written with the service key.
DROP POLICY IF EXISTS "Users can view own entitlements" ON public.entitlements;
CREATE POLICY "Users can view own entitlements" ON public.entitlements
    FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can insert own saved items" ON public.entitlements;
CREATE POLICY "Users can insert own saved items" ON public.entitlements
    FOR INSERT WITH CHECK (auth.uid() = user_id AND access_type = 'saved');

DROP POLICY IF EXISTS "Users can delete own saved items" ON public.entitlements;
CREATE POLICY "Users can delete own saved items" ON public.entitlements
    FOR DELETE USING (auth.uid() = user_id AND access_type = 'saved');


-- --- reader tables ------------------------------------------------------------
-- WITH CHECK is spelled out so a member cannot write a row under another id.
DROP POLICY IF EXISTS "Users can manage own reading progress" ON public.reading_progress;
CREATE POLICY "Users can manage own reading progress" ON public.reading_progress
    FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can manage own highlights" ON public.highlights;
CREATE POLICY "Users can manage own highlights" ON public.highlights
    FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can manage own notes" ON public.notes;
CREATE POLICY "Users can manage own notes" ON public.notes
    FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Public notes are viewable by everyone" ON public.notes;
CREATE POLICY "Public notes are viewable by everyone" ON public.notes
    FOR SELECT USING (is_private = false);

DROP POLICY IF EXISTS "Users can manage own bookmarks" ON public.bookmarks;
CREATE POLICY "Users can manage own bookmarks" ON public.bookmarks
    FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);
