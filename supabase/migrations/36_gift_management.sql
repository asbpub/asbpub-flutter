-- 36_gift_management.sql
-- The gift a reader can still change, and the record of who changed it.
--
-- Until now a gift_codes row was written once and never touched again: the
-- card's colour lived only in the browser that drew it, and nothing said
-- whether a code was paid for, given by a creator, or issued by the publisher.
-- That is enough for a receipt, not enough for a ledger.
--
-- This file adds three things:
--
--   1. card_theme -- the five faces the card already draws (night, paper,
--      ochre, blue, red), stored so every door renders the same colour.
--   2. source -- 'purchase' | 'creator' | 'admin'. The old is_publisher_gift
--      flag stays for compatibility; this is the full answer.
--   3. gift_events -- a service-only audit trail of issue, edit and revoke.
--      It is deliberately closed to every browser: creator actions are also
--      announced in the office chat, and admin actions are announced nowhere
--      but here, exactly as the privacy rule requires.
--
-- No row is deleted and no existing code is touched. GIFT-AFQR-UV2W in
-- particular is left alone: the backfill only writes the two new columns, and
-- it derives them from is_publisher_gift and the existing default.
--
-- Safe to run again: every column and index is IF NOT EXISTS, every constraint
-- is dropped before it is added, and the backfill is a no-op on a second run.
--
-- Apply this BEFORE deploying the Worker that reads the new columns.

-- -----------------------------------------------------------------------------
-- 1) The card's face
-- -----------------------------------------------------------------------------

ALTER TABLE public.gift_codes
    ADD COLUMN IF NOT EXISTS card_theme TEXT NOT NULL DEFAULT 'night';

ALTER TABLE public.gift_codes DROP CONSTRAINT IF EXISTS gift_codes_card_theme_chk;
ALTER TABLE public.gift_codes
    ADD CONSTRAINT gift_codes_card_theme_chk
    CHECK (card_theme IN ('night', 'paper', 'ochre', 'blue', 'red'));

-- -----------------------------------------------------------------------------
-- 2) Who the gift came from
--
-- 'purchase' is the ordinary reader who paid; 'creator' is a verified creator
-- giving their own work; 'admin' is the publisher giving anything. The old
-- is_publisher_gift boolean is kept because the office's older lists read it,
-- but source is now the authoritative word.
-- -----------------------------------------------------------------------------

ALTER TABLE public.gift_codes
    ADD COLUMN IF NOT EXISTS source TEXT NOT NULL DEFAULT 'purchase';

ALTER TABLE public.gift_codes DROP CONSTRAINT IF EXISTS gift_codes_source_chk;
ALTER TABLE public.gift_codes
    ADD CONSTRAINT gift_codes_source_chk
    CHECK (source IN ('purchase', 'creator', 'admin'));

UPDATE public.gift_codes
   SET source = 'admin'
 WHERE source = 'purchase'
   AND is_publisher_gift IS TRUE;

ALTER TABLE public.gift_codes
    ADD COLUMN IF NOT EXISTS edited_at TIMESTAMPTZ;

ALTER TABLE public.gift_codes
    ADD COLUMN IF NOT EXISTS revoked_at TIMESTAMPTZ;

CREATE INDEX IF NOT EXISTS gift_codes_source_idx  ON public.gift_codes (source);
CREATE INDEX IF NOT EXISTS gift_codes_created_idx ON public.gift_codes (created_at DESC);

-- -----------------------------------------------------------------------------
-- 3) The private history
--
-- One row per action, written only by the Worker's service key. The code is
-- copied rather than referenced so the history survives even if a row is ever
-- removed by hand. There is no browser policy and no authenticated grant: a
-- creator must never learn that an administrator touched their work's gift.
-- -----------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.gift_events (
    id            BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    gift_code     TEXT NOT NULL,
    action        TEXT NOT NULL CHECK (action IN ('issued', 'edited', 'revoked')),
    actor_role    TEXT NOT NULL CHECK (actor_role IN ('user', 'creator', 'admin', 'system')),
    actor_user_id UUID,
    actor_name    TEXT,
    detail        TEXT,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS gift_events_code_idx
    ON public.gift_events (gift_code, created_at DESC);

ALTER TABLE public.gift_events ENABLE ROW LEVEL SECURITY;

GRANT ALL ON public.gift_events TO service_role;
GRANT USAGE, SELECT ON SEQUENCE public.gift_events_id_seq TO service_role;

-- -----------------------------------------------------------------------------
-- Checking it went in
--
--   select column_name, data_type, column_default
--     from information_schema.columns
--    where table_name = 'gift_codes'
--      and column_name in ('card_theme', 'source', 'edited_at', 'revoked_at');
--
--   select column_name from information_schema.columns
--    where table_name = 'gift_events' order by ordinal_position;
--
--   select source, count(*) from public.gift_codes group by source;
--
--   select polname from pg_policies where tablename = 'gift_events';  -- none
-- -----------------------------------------------------------------------------
