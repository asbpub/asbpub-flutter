-- 49: email addresses only from known mail providers.
--
-- Throwaway inboxes (nick-ao.com, storebanme.com, duidir.com, backyr.com ...)
-- were used to sign up and post comments. Two doors are closed here:
--   1. a new account: Supabase calls hook_signup_email_allowlist before it
--      creates a user ("Before User Created" auth hook);
--   2. changing the email on an existing account: a trigger on auth.users
--      refuses a new or pending address outside the list.
-- Existing accounts keep the address they have, and phone accounts pass.
--
-- After running this file: Dashboard > Authentication > Hooks >
-- "Before User Created" > Postgres > schema public >
-- function hook_signup_email_allowlist > Enable.
--
-- The same list is in js/src/15a-email-allowlist.js, so the pages can say so
-- before a code is sent. Keep the two in step.

BEGIN;

CREATE OR REPLACE FUNCTION public.email_domain_allowed(p_email text)
RETURNS boolean
LANGUAGE sql
IMMUTABLE
SET search_path = public, pg_temp
AS $$
    SELECT split_part(lower(btrim(coalesce(p_email, ''))), '@', 2) = ANY (ARRAY[
        'gmail.com', 'googlemail.com',
        'yahoo.com', 'ymail.com', 'rocketmail.com',
        'outlook.com', 'hotmail.com', 'live.com', 'msn.com',
        'icloud.com', 'me.com', 'mac.com',
        'proton.me', 'protonmail.com', 'pm.me',
        'aol.com', 'zoho.com', 'yandex.com', 'gmx.com'
    ]);
$$;

-- 1. New accounts.
CREATE OR REPLACE FUNCTION public.hook_signup_email_allowlist(event jsonb)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SET search_path = public, pg_temp
AS $$
DECLARE
    v_email text := btrim(coalesce(event -> 'user' ->> 'email', ''));
BEGIN
    IF v_email = '' OR public.email_domain_allowed(v_email) THEN
        RETURN '{}'::jsonb;
    END IF;
    RETURN jsonb_build_object('error', jsonb_build_object(
        'http_code', 403,
        'message', 'email_domain_not_allowed'
    ));
END;
$$;

GRANT EXECUTE ON FUNCTION public.hook_signup_email_allowlist(jsonb) TO supabase_auth_admin;
GRANT EXECUTE ON FUNCTION public.email_domain_allowed(text) TO supabase_auth_admin;
REVOKE EXECUTE ON FUNCTION public.hook_signup_email_allowlist(jsonb) FROM authenticated, anon, public;

-- 2. Changing the email of an existing account. GoTrue first writes the new
--    address to email_change (pending until the code is confirmed), then to
--    email; either one outside the list is refused. Only a change is judged,
--    so an old account on another provider keeps signing in.
CREATE OR REPLACE FUNCTION public.guard_email_change_allowlist()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $$
BEGIN
    IF coalesce(NEW.email_change, '') <> ''
       AND NEW.email_change IS DISTINCT FROM OLD.email_change
       AND NOT public.email_domain_allowed(NEW.email_change) THEN
        RAISE EXCEPTION 'email_domain_not_allowed' USING ERRCODE = 'check_violation';
    END IF;
    IF coalesce(NEW.email, '') <> ''
       AND NEW.email IS DISTINCT FROM OLD.email
       AND NOT public.email_domain_allowed(NEW.email) THEN
        RAISE EXCEPTION 'email_domain_not_allowed' USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS guard_email_change_allowlist ON auth.users;
CREATE TRIGGER guard_email_change_allowlist
    BEFORE UPDATE OF email, email_change ON auth.users
    FOR EACH ROW EXECUTE FUNCTION public.guard_email_change_allowlist();

COMMIT;
