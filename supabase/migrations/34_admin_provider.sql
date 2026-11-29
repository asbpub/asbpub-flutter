-- 34_admin_provider.sql
-- A complimentary gift issued by a site administrator moves no money, so its
-- audit order says so in one word: provider = 'admin'. It must never be read as
-- a sale, and no royalty row or creator sale alert may grow out of it.
-- Kept alone in its own file: Postgres refuses to use a new enum value in the
-- same transaction that adds it (55P04).
ALTER TYPE public.payment_provider ADD VALUE IF NOT EXISTS 'admin';
