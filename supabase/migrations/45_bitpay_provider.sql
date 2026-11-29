-- 45_bitpay_provider.sql
-- The automatic gateway joins the manual lanes as a provider of its own:
-- orders started at BitPay carry provider = 'bitpay', their amount stays in
-- toman in the orders row (the rial figure lives only on the gateway request
-- and in KV), and the completion is written by the callback after BitPay's
-- own verify.
-- Kept alone in its own file: Postgres refuses to use a new enum value in the
-- same transaction that adds it (55P04). Run it before the Worker deploy --
-- the new code inserts this value on the first gateway order.
ALTER TYPE public.payment_provider ADD VALUE IF NOT EXISTS 'bitpay';
