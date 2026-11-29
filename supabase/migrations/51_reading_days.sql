-- 51: reading time per day.
--
-- One row per reader, day and work: how many seconds of real reading the
-- page measured (visible and in use), and whether the work was finished that
-- day. The library's stats calendar opens a day from these rows.
--
-- The page never writes the table directly: it calls add_reading_seconds,
-- which adds to the row (so two devices on one day add up instead of
-- overwriting each other), caps what one call may add, and accepts only
-- today and its neighbours.

BEGIN;

CREATE TABLE IF NOT EXISTS public.reading_days (
    user_id      UUID NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
    day          DATE NOT NULL,
    content_slug TEXT NOT NULL,
    seconds      INTEGER NOT NULL DEFAULT 0 CHECK (seconds >= 0),
    finished     BOOLEAN NOT NULL DEFAULT false,
    updated_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (user_id, day, content_slug)
);

ALTER TABLE public.reading_days ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS reading_days_select_own ON public.reading_days;
CREATE POLICY reading_days_select_own ON public.reading_days
    FOR SELECT TO authenticated USING (user_id = (SELECT auth.uid()));

REVOKE ALL ON public.reading_days FROM anon;
GRANT SELECT ON public.reading_days TO authenticated;

CREATE OR REPLACE FUNCTION public.add_reading_seconds(
    p_slug     text,
    p_day      date,
    p_seconds  integer,
    p_finished boolean DEFAULT false
) RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_uid uuid := auth.uid();
    v_add integer := greatest(0, least(coalesce(p_seconds, 0), 900));
BEGIN
    IF v_uid IS NULL OR coalesce(btrim(p_slug), '') = '' OR p_day IS NULL THEN
        RETURN;
    END IF;
    -- The reader's own today, give or take a time zone.
    IF p_day < current_date - 1 OR p_day > current_date + 1 THEN
        RETURN;
    END IF;
    IF v_add = 0 AND NOT coalesce(p_finished, false) THEN
        RETURN;
    END IF;

    INSERT INTO public.reading_days (user_id, day, content_slug, seconds, finished)
    VALUES (v_uid, p_day, left(btrim(p_slug), 200), v_add, coalesce(p_finished, false))
    ON CONFLICT (user_id, day, content_slug) DO UPDATE
    SET seconds    = least(public.reading_days.seconds + EXCLUDED.seconds, 86400),
        finished   = public.reading_days.finished OR EXCLUDED.finished,
        updated_at = now();
END;
$$;

REVOKE ALL ON FUNCTION public.add_reading_seconds(text, date, integer, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.add_reading_seconds(text, date, integer, boolean) TO authenticated;

COMMIT;
