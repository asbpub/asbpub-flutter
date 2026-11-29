-- ============================================================================
-- 42 - push_subscriptions / push_prefs: updated_at moves on every UPDATE
--
-- Both tables have carried updated_at since their first migration, but nothing
-- has ever written it after the INSERT: the Worker's upserts do not send the
-- column, and there was no trigger. A row that FCM accepted could therefore
-- look as old as the day the device first registered.
--
-- The Worker now stamps updated_at explicitly on subscribe (W3); this trigger
-- is the durable half, so any other writer moves the column too.
--
-- Apply by hand. Safe to run more than once.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.touch_push_updated_at()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
BEGIN
    NEW.updated_at = now();
    RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS push_subscriptions_touch_updated_at ON public.push_subscriptions;
CREATE TRIGGER push_subscriptions_touch_updated_at
    BEFORE UPDATE ON public.push_subscriptions
    FOR EACH ROW EXECUTE FUNCTION public.touch_push_updated_at();

DROP TRIGGER IF EXISTS push_prefs_touch_updated_at ON public.push_prefs;
CREATE TRIGGER push_prefs_touch_updated_at
    BEFORE UPDATE ON public.push_prefs
    FOR EACH ROW EXECUTE FUNCTION public.touch_push_updated_at();
