-- =============================================================================
-- 08 — Close the profiles table
-- Re-runnable.
--
-- The old policy read `USING (true)`, which let anyone -- signed in or not --
-- download the full name, username and avatar of every registered member.
-- Nothing on the site needs that, so each member now sees only their own row.
-- =============================================================================

DROP POLICY IF EXISTS "Public profiles are viewable by everyone" ON public.profiles;
DROP POLICY IF EXISTS "Users can view own profile" ON public.profiles;

CREATE POLICY "Users can view own profile" ON public.profiles
    FOR SELECT USING (auth.uid() = id);

-- UPDATE needs WITH CHECK as well, otherwise a member could hand their row to
-- someone else by rewriting the id.
DROP POLICY IF EXISTS "Users can update own profile" ON public.profiles;

CREATE POLICY "Users can update own profile" ON public.profiles
    FOR UPDATE USING (auth.uid() = id) WITH CHECK (auth.uid() = id);


-- If a public author page ever needs to show names again, do it with a view
-- that exposes only the safe columns, not by reopening the table:
--
--   CREATE VIEW public.public_authors AS
--     SELECT username, full_name, avatar_url FROM public.profiles
--     WHERE username IS NOT NULL;
--   GRANT SELECT ON public.public_authors TO anon, authenticated;
