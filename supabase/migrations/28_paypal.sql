-- 28_paypal.sql
-- PayPal joins as the manual international payment provider. Orders on this
-- lane carry provider = 'paypal' and store their amount in euro cents; the
-- confirmation is a human reading the receipt in the billing bot, so the
-- approval path (inline button and /approve) is shared with every other
-- order. Safe to run again: IF NOT EXISTS guards the statement.
ALTER TYPE public.payment_provider ADD VALUE IF NOT EXISTS 'paypal';
