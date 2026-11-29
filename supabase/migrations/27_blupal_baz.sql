-- 27_blupal_baz.sql
-- Blupal comes back -- not as a second way to pay, but as the AUTOMATIC
-- confirmation layer under the manual card-to-card flow. The buyer still
-- card-to-cards the publisher's card; Blupal only notices that a deposit
-- matching one specific invoice arrived, and the webhook opens the lock
-- through the very same grantEntitlement the Telegram approve button uses.
-- The manual flow stays whole and untouched as the fallback.
-- Safe to run again: every statement is guarded.

-- 1. The Blupal fields an order carries.
--    invoice id  -> what the webhook maps back to this row,
--    final amount-> the deposit amount with the random three-digit suffix
--                   (what the buyer must transfer; matching it is how
--                   Blupal tells this deposit from the others that day),
--    card number -> the card the invoice was created against. The GET
--                   endpoint never returns it, and the 30-minute order
--                   reuse path must show the very same card again.
--    paid at     -> when the webhook settled it, for the books.
ALTER TABLE public.orders
    ADD COLUMN IF NOT EXISTS blupal_invoice_id   BIGINT,
    ADD COLUMN IF NOT EXISTS blupal_final_amount INTEGER,
    ADD COLUMN IF NOT EXISTS blupal_card_number  TEXT,
    ADD COLUMN IF NOT EXISTS blupal_paid_at      TIMESTAMPTZ;

-- 2. The invoice -> order lookup the webhook starts from. This is the
--    rebuilt twin of the index migration 15 made and migration 16 dropped
--    with the rest of the old integration.
CREATE INDEX IF NOT EXISTS idx_orders_blupal_invoice
    ON public.orders (blupal_invoice_id) WHERE blupal_invoice_id IS NOT NULL;
