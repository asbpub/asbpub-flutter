-- ============================================================================
-- 40 - bot_admin_notices: no identity in the outbox, and a retention rule
--
-- This file is Part 1 only: the apply. It is safe to run more than once.
--
-- The live database has two notice triggers, both on auth.users:
--   * public.notify_admin_user_removed()
--   * public.notify_admin_name_changed()
--
-- Migration 19 also created a third, public.notify_admin_profile_name_changed(),
-- on public.profiles. Migration 20 dropped that trigger and that function
-- because it wrote a second copy of every rename, one with an email and one
-- without, and the office received the news twice. That is why migration 19
-- and the live database differ: 20 is the later file that removed it. This
-- migration therefore replaces exactly the two functions that exist live and
-- does not recreate the third.
--
-- The one-time redaction and the undo are separate files under supabase/ops/:
--   * 40_redact_bot_admin_notices.sql  (irreversible; run once, by hand)
--   * 40_undo_bot_admin_notices.sql    (rollback)
-- They are deliberately not part of this file, so rerunning the apply can
-- never redact rows or undo itself.
-- ============================================================================


-- ============================================================================
-- 1. THE OUTBOX STOPS KEEPING WHAT IT DOES NOT NEED
-- ============================================================================

-- The columns were nullable when the table was created; these statements are
-- restated so a database rebuilt from these files has the same shape and a
-- later NOT NULL cannot make an insert fail.
ALTER TABLE public.bot_admin_notices ALTER COLUMN email    DROP NOT NULL;
ALTER TABLE public.bot_admin_notices ALTER COLUMN old_name DROP NOT NULL;
ALTER TABLE public.bot_admin_notices ALTER COLUMN new_name DROP NOT NULL;

-- A deleted account says only that it was deleted. No name, no address.
-- The inner block is deliberate: an outbox that cannot be written must never
-- stop somebody from deleting their account.
CREATE OR REPLACE FUNCTION public.notify_admin_user_removed()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
BEGIN
    BEGIN
        INSERT INTO public.bot_admin_notices (kind)
        VALUES ('account_deleted');
    EXCEPTION WHEN OTHERS THEN
        NULL;
    END;
    RETURN OLD;
END;
$function$;

-- A rename carries the old and the new name because that is the news. It no
-- longer carries the email: the chat does not need it, and an address is the
-- one thing a rename notice can do without. A failed insert is swallowed for
-- the same reason as above: a profile update must not fail because a notice
-- could not be written.
CREATE OR REPLACE FUNCTION public.notify_admin_name_changed()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
BEGIN
    IF COALESCE(OLD.raw_user_meta_data ->> 'full_name', '')
       IS DISTINCT FROM COALESCE(NEW.raw_user_meta_data ->> 'full_name', '') THEN
        BEGIN
            INSERT INTO public.bot_admin_notices (kind, old_name, new_name)
            VALUES (
                'name_changed',
                OLD.raw_user_meta_data ->> 'full_name',
                NEW.raw_user_meta_data ->> 'full_name'
            );
        EXCEPTION WHEN OTHERS THEN
            NULL;
        END;
    END IF;
    RETURN NEW;
END;
$function$;

-- Sent notices are kept for thirty days, which is enough to read the chat and
-- answer a question about one. A notice that never reached Telegram is kept
-- for ninety, so a failed send can ride several crons before it is given up
-- on. The Worker calls this from its six-hour cron.
CREATE OR REPLACE FUNCTION public.purge_bot_admin_notices()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
    removed integer;
BEGIN
    DELETE FROM public.bot_admin_notices
     WHERE (sent_at IS NOT NULL AND sent_at < now() - interval '30 days')
        OR (sent_at IS NULL AND created_at < now() - interval '90 days');
    GET DIAGNOSTICS removed = ROW_COUNT;
    RETURN removed;
END;
$function$;

REVOKE ALL ON FUNCTION public.purge_bot_admin_notices() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.purge_bot_admin_notices() FROM anon;
REVOKE ALL ON FUNCTION public.purge_bot_admin_notices() FROM authenticated;
GRANT EXECUTE ON FUNCTION public.purge_bot_admin_notices() TO service_role;
