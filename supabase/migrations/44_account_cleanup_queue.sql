-- 44 - account_cleanup_queue: a deleted account's comment identity
--
-- Account deletion runs as a database function called straight from the
-- browser, so the Worker never sees the request. The comments themselves live
-- in a Durable Object, not in Postgres. This queue is the bridge: a trigger on
-- auth.users records the id the moment the account disappears, and the
-- Worker's one-minute cron scrubs the comment stores and drops the KV index
-- (myc:<uid>).
--
-- Only the id is queued. The author's name stays on the comment, as the
-- privacy page already says; what goes is the link between comment and account.

CREATE TABLE IF NOT EXISTS public.account_cleanup_queue (
    user_id uuid PRIMARY KEY,
    created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.account_cleanup_queue ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.account_cleanup_queue FROM PUBLIC;
REVOKE ALL ON public.account_cleanup_queue FROM anon;
REVOKE ALL ON public.account_cleanup_queue FROM authenticated;

-- The insert must never stop a deletion. A failed enqueue leaves the comment
-- identity behind, which is bad, but a deletion that cannot complete is worse.
-- This mirrors the notice triggers in migration 40.
CREATE OR REPLACE FUNCTION public.enqueue_account_cleanup()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
BEGIN
    BEGIN
        INSERT INTO public.account_cleanup_queue (user_id)
        VALUES (OLD.id)
        ON CONFLICT (user_id) DO NOTHING;
    EXCEPTION WHEN OTHERS THEN
        NULL;
    END;
    RETURN OLD;
END;
$function$;

DROP TRIGGER IF EXISTS on_auth_user_deleted_enqueue_cleanup ON auth.users;

CREATE TRIGGER on_auth_user_deleted_enqueue_cleanup
  AFTER DELETE ON auth.users
  FOR EACH ROW
  EXECUTE FUNCTION public.enqueue_account_cleanup();
