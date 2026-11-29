-- 48: the reader's own shelves move from the browser to the account.
--
-- One row per reader holds the whole list as JSON:
--   [{ "id": "shelf-...", "title": "...", "slugs": ["..."], "createdAt": "..." }]
-- The site (js/src/01b-shelf-store.top.js) reads it on load and writes it
-- back after every change. Each reader sees and writes only their own row.

BEGIN;

CREATE TABLE IF NOT EXISTS public.library_shelves (
    user_id    UUID PRIMARY KEY REFERENCES auth.users (id) ON DELETE CASCADE,
    shelves    JSONB NOT NULL DEFAULT '[]'::jsonb
               CHECK (jsonb_typeof(shelves) = 'array'),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.library_shelves ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS library_shelves_select_own ON public.library_shelves;
CREATE POLICY library_shelves_select_own ON public.library_shelves
    FOR SELECT TO authenticated USING (user_id = (SELECT auth.uid()));

DROP POLICY IF EXISTS library_shelves_insert_own ON public.library_shelves;
CREATE POLICY library_shelves_insert_own ON public.library_shelves
    FOR INSERT TO authenticated WITH CHECK (user_id = (SELECT auth.uid()));

DROP POLICY IF EXISTS library_shelves_update_own ON public.library_shelves;
CREATE POLICY library_shelves_update_own ON public.library_shelves
    FOR UPDATE TO authenticated
    USING (user_id = (SELECT auth.uid()))
    WITH CHECK (user_id = (SELECT auth.uid()));

GRANT SELECT, INSERT, UPDATE ON public.library_shelves TO authenticated;

COMMIT;
