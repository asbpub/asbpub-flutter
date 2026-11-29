-- =============================================================================
-- 09 — Check your work
-- Read-only. Run this after 07 and 08 and read the three result sets.
-- =============================================================================

-- 1. Every table in public must have row level security ON.
--    Any row this returns is a table anyone could read or write.
SELECT tablename, rowsecurity
FROM pg_tables
WHERE schemaname = 'public' AND rowsecurity = false;

-- 2. What `authenticated` and `anon` can actually do, table by table.
--    anon should appear nowhere. authenticated should match 07_grants.sql.
SELECT grantee, table_name, string_agg(privilege_type, ', ' ORDER BY privilege_type) AS privileges
FROM information_schema.role_table_grants
WHERE table_schema = 'public' AND grantee IN ('authenticated', 'anon')
GROUP BY grantee, table_name
ORDER BY grantee, table_name;

-- 3. Every policy, so you can read them in one place.
SELECT tablename, policyname, cmd, qual AS using_clause, with_check
FROM pg_policies
WHERE schemaname = 'public'
ORDER BY tablename, policyname;
