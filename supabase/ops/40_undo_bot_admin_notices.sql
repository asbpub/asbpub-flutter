-- ============================================================================
-- 40 - undo for bot_admin_notices minimisation
--
-- Restores the two functions exactly as they exist live today. Redacted rows
-- are not restored; the one-time redaction cannot be undone.
--
-- Roll back the Worker first if the purge RPC must disappear, then run this.
-- This file is a separate block from the apply and the redaction so it can
-- never run as part of either.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.notify_admin_name_changed()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
BEGIN
    IF COALESCE(OLD.raw_user_meta_data ->> 'full_name', '')
       IS DISTINCT FROM COALESCE(NEW.raw_user_meta_data ->> 'full_name', '') THEN
        INSERT INTO public.bot_admin_notices (kind, email, old_name, new_name)
        VALUES (
            'name_changed',
            COALESCE(NEW.email, ''),
            OLD.raw_user_meta_data ->> 'full_name',
            NEW.raw_user_meta_data ->> 'full_name'
        );
    END IF;
    RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.notify_admin_user_removed()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
BEGIN
    INSERT INTO public.bot_admin_notices (kind, email, old_name)
    VALUES (
        'account_deleted',
        COALESCE(OLD.email, ''),
        COALESCE(OLD.raw_user_meta_data ->> 'full_name', '')
    );
    RETURN OLD;
END;
$function$;

DROP FUNCTION IF EXISTS public.purge_bot_admin_notices();
