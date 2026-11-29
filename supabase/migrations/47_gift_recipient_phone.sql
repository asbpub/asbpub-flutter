-- 47: a gift recipient may be named by a mobile number instead of an email.
--
-- The Worker stores it in one shape, 98 and ten digits (as auth.users.phone),
-- checks it before a second gift of the same work, and shows waiting gifts
-- to the account that signs in with that number. Nothing else reads it.

BEGIN;

ALTER TABLE public.gift_codes
    ADD COLUMN IF NOT EXISTS recipient_phone TEXT;

CREATE INDEX IF NOT EXISTS gift_codes_recipient_phone_idx
    ON public.gift_codes (recipient_phone)
    WHERE recipient_phone IS NOT NULL;

COMMIT;
