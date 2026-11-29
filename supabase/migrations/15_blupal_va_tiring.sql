-- 15_blupal_va_tiring.sql
-- Brings the migration files back in step with the live database.
-- Both changes below were already applied by hand; they are written down
-- here so a database rebuilt from these files comes out the same.
-- Safe to run again: every statement is guarded.

-- 1. Payment providers.
--    'telegram' is the receipt-photo bot, 'blupal' the card-to-card gateway.
--    Postgres has no way to remove a value from an enum, so 'daramet' stays
--    in the list for ever. Nothing writes it any more: paid works go through
--    'blupal' or 'telegram', and Daramet is now only the tip jar on free
--    works, which creates no order at all.
ALTER TYPE payment_provider ADD VALUE IF NOT EXISTS 'telegram';
ALTER TYPE payment_provider ADD VALUE IF NOT EXISTS 'blupal';

-- 2. The higher of the two support tiers.
--    build.py reads special_price from the frontmatter (falling back to three
--    times the base price) and uploads it with the chunks. The worker reads it
--    back when a reader picks the special tier, so the amount charged is never
--    the one the browser asked for.
ALTER TABLE public.premium_contents
    ADD COLUMN IF NOT EXISTS special_price INTEGER NOT NULL DEFAULT 0;

-- 3. The Blupal invoice number, kept on the order itself.
--    The webhook maps invoice -> order through KV, which is fast but can be
--    empty. This index makes the fallback lookup on payment_reference cheap,
--    so a lost KV entry never leaves a paid order unopened.
CREATE INDEX IF NOT EXISTS idx_orders_payment_reference
    ON public.orders (payment_reference)
    WHERE payment_reference IS NOT NULL;
