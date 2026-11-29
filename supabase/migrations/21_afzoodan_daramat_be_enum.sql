-- 21_afzoodan_daramat_be_enum.sql
-- The live database's payment_provider enum lost the 'daramat' and 'telegram'
-- values, so every new order written by the worker failed with 22P02
-- ("invalid input value for enum payment_provider: daramat") and the payment
-- dialog answered 500 for both methods. The repo's 01_schema.sql creates the
-- enum with 'daramat' and 15 adds 'telegram'; a database rebuilt by hand did
-- not come out the same. This puts both values back.
-- Safe to run again: IF NOT EXISTS guards every statement.

ALTER TYPE public.payment_provider ADD VALUE IF NOT EXISTS 'daramat';
ALTER TYPE public.payment_provider ADD VALUE IF NOT EXISTS 'telegram';

-- Check afterwards with:
--   SELECT unnest(enum_range(NULL::public.payment_provider));
-- daramat, manual, wallet, telegram (and blupal where it survived) should
-- all appear.
