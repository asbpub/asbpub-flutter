-- 16_hazf_blupal.sql
-- Blupal is gone. Card-to-card with a receipt sent to the Telegram bot is now
-- the only way a paid work is bought.
-- Safe to run again: every statement is guarded.

-- 1. The enum keeps its old values whether we like it or not.
--    Postgres cannot remove a value from an enum type, so 'blupal' and
--    'daramet' stay in payment_provider for ever. Nothing writes either one
--    any more; every new order is 'telegram'. Old rows are left alone on
--    purpose: they are the record of payments that really happened, and
--    rewriting history to tidy a list would be worse than an unused label.

-- 2. The index that served the Blupal webhook.
--    It made the invoice -> order lookup cheap when the KV entry had expired.
--    There is no webhook and no invoice any more, and nothing writes
--    payment_reference, so the index is only a cost on every insert.
DROP INDEX IF EXISTS public.idx_orders_payment_reference;

-- 3. premium_contents.special_price stays, and stays as it is.
--    The second support tier was taken off the paywall, so the worker no
--    longer reads this column and build.py no longer writes it. The column is
--    left in place with the values it already holds: dropping a column is the
--    one change here that could not be undone without losing data, and an
--    unused integer column costs nothing.
--    build.py's upload is an upsert that names its columns, so leaving
--    special_price out of the payload does not blank the existing values.
