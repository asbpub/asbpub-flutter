-- =============================================================================
-- 10 — Remove the leftover open policies on profiles
-- Re-runnable.
--
-- Why this file exists: 08 dropped policies by name, and the names in the live
-- database end with a full stop that the drop statements did not have. A policy
-- name is an exact string, so nothing was dropped and the old open policy is
-- still in force.
--
-- This matters because policies are combined with OR, not AND. As long as a
-- policy with USING (true) exists, every stricter policy beside it is dead
-- weight -- the permissive one always wins.
-- =============================================================================

DROP POLICY IF EXISTS "Public profiles are viewable by everyone." ON public.profiles;
DROP POLICY IF EXISTS "Public profiles are viewable by everyone"  ON public.profiles;

DROP POLICY IF EXISTS "Users can update their own profile." ON public.profiles;

-- Recreate the two we want, so this file is enough on its own.
DROP POLICY IF EXISTS "Users can view own profile" ON public.profiles;
CREATE POLICY "Users can view own profile" ON public.profiles
    FOR SELECT USING (auth.uid() = id);

DROP POLICY IF EXISTS "Users can update own profile" ON public.profiles;
CREATE POLICY "Users can update own profile" ON public.profiles
    FOR UPDATE USING (auth.uid() = id) WITH CHECK (auth.uid() = id);


-- Check: this must return exactly two rows, one SELECT and one UPDATE,
-- and no row may have `true` as its using clause.
SELECT policyname, cmd, qual AS using_clause, with_check
FROM pg_policies
WHERE schemaname = 'public' AND tablename = 'profiles'
ORDER BY policyname;
