-- =============================================================================
-- 07 — Grants
-- Run after every table exists. Re-runnable.
--
-- The rule: the service_role key lives only inside the Cloudflare Worker and is
-- trusted. The `authenticated` role is every logged-in visitor's browser and is
-- NOT trusted -- it gets only what row level security can police.
-- =============================================================================

-- --- service_role: full access, used by the Worker only ----------------------
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO service_role;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO service_role;

ALTER DEFAULT PRIVILEGES IN SCHEMA public
  GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO service_role;
ALTER DEFAULT PRIVILEGES IN SCHEMA public
  GRANT USAGE, SELECT ON SEQUENCES TO service_role;


-- --- authenticated: take back the blanket grant ------------------------------
-- A blanket grant plus ALTER DEFAULT PRIVILEGES means any table added later is
-- fully writable by every logged-in visitor from the moment it is created,
-- before anyone remembers to switch row level security on. Undo it, then grant
-- table by table.
ALTER DEFAULT PRIVILEGES IN SCHEMA public
  REVOKE SELECT, INSERT, UPDATE, DELETE ON TABLES FROM authenticated;
ALTER DEFAULT PRIVILEGES IN SCHEMA public
  REVOKE USAGE, SELECT ON SEQUENCES FROM authenticated;

REVOKE ALL ON ALL TABLES IN SCHEMA public FROM authenticated;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM authenticated;

GRANT USAGE ON SCHEMA public TO authenticated;


-- --- authenticated: only what the site actually needs -------------------------
GRANT SELECT           ON public.profiles                  TO authenticated;
GRANT UPDATE           ON public.profiles                  TO authenticated;

GRANT SELECT, UPDATE   ON public.user_settings             TO authenticated;

GRANT SELECT           ON public.orders                    TO authenticated;
GRANT SELECT           ON public.order_items               TO authenticated;

-- Only rows with access_type = 'saved' pass the policies in 03_rls.sql, so a
-- visitor cannot write themselves a 'purchase'.
GRANT SELECT, INSERT, DELETE ON public.entitlements        TO authenticated;

GRANT SELECT           ON public.premium_contents          TO authenticated;

GRANT SELECT, INSERT, UPDATE, DELETE ON public.reading_progress TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.highlights       TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.notes            TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.bookmarks        TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.newsletter_subscriptions TO authenticated;

GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO authenticated;


-- --- anon: the site is public, but the database is not ------------------------
REVOKE ALL ON ALL TABLES IN SCHEMA public FROM anon;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM anon;
