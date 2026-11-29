-- 30_hadyeh.sql
-- A reader buys a book for somebody else.
--
-- The whole point of a gift is that the money and the reading end up with two
-- different people. So the sale is booked the moment it is verified -- the
-- publisher and the creator get their shares exactly as in any other order --
-- and the work itself does not open for anyone. Instead the order mints a code
-- (GIFT-XXXX-XXXX) that sits in public.gift_codes with status 'pending'. The
-- recipient types that code in, and only then does an entitlements row appear,
-- carrying both the code it came from and who sent it.
--
-- Safe to run again: every statement is IF NOT EXISTS or drops before creating.

-- -----------------------------------------------------------------------------
-- 0) Schema drift: the currency columns that were added by hand
--
-- The worker has written `currency` on royalty_ledger since the euro lane
-- arrived (index.js:1647) and reads it back in the creator wallet (index.js:3913,
-- 3967), and withdrawals carries it too. Neither column was ever written down,
-- so a database rebuilt from these files came out without them and every one of
-- those reads failed. Restated here with IF NOT EXISTS: on the live database
-- this changes nothing.
--
-- The vocabulary is the live one -- 'toman' and 'eur', lowercase, anything else
-- read as toman. A default of 'toman' keeps a hand-written row from silently
-- landing in a currency nobody computes in.
-- -----------------------------------------------------------------------------

ALTER TABLE public.royalty_ledger ADD COLUMN IF NOT EXISTS currency TEXT DEFAULT 'toman';
ALTER TABLE public.withdrawals    ADD COLUMN IF NOT EXISTS currency TEXT DEFAULT 'toman';

-- -----------------------------------------------------------------------------
-- 1) The codes themselves
--
-- order_id is nullable and ON DELETE SET NULL on purpose: it is the receipt, not
-- the owner. Deleting an order must not delete a gift somebody paid for, and the
-- office also mints codes with no order behind them at all (a review copy, a
-- prize), which is the same row with order_id null and is_publisher_gift true.
--
-- content_slug, sender_name and recipient_name are NOT NULL because a code that
-- does not say what it unlocks, or who it is from and to, cannot be shown to a
-- reader in a sentence. The worker fills all three; the office fills them by hand.
--
-- The character set drops the shapes that get mistyped off a screen or a receipt:
-- no 0/O, no 1/I/L. 31 characters over eight positions is about 8.3e11 codes, so
-- a collision is unlikely and, since `code` is UNIQUE, the minting retry loop in
-- the worker is a formality rather than a load-bearing mechanism.
-- -----------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.generate_gift_code()
RETURNS TEXT AS $$
DECLARE
    chars TEXT := '23456789ABCDEFGHJKMNPQRSTUVWXYZ';
    result TEXT := 'GIFT-';
    i INTEGER;
BEGIN
    FOR i IN 1..4 LOOP
        result := result || substr(chars, floor(random() * length(chars) + 1)::integer, 1);
    END LOOP;
    result := result || '-';
    FOR i IN 1..4 LOOP
        result := result || substr(chars, floor(random() * length(chars) + 1)::integer, 1);
    END LOOP;
    RETURN result;
END;
$$ LANGUAGE plpgsql VOLATILE;

CREATE TABLE IF NOT EXISTS public.gift_codes (
    id                 UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    code               TEXT UNIQUE NOT NULL DEFAULT public.generate_gift_code(),
    /* the receipt this gift was bought with; null for a code the office minted */
    order_id           UUID UNIQUE REFERENCES public.orders(id) ON DELETE SET NULL,
    content_slug       TEXT NOT NULL,
    /* 'base' | 'special', the same two words the checkout already uses, so a
       gifted row means the same thing as an ordered one */
    tier               TEXT DEFAULT 'base',
    currency           TEXT DEFAULT 'toman',
    amount             INTEGER DEFAULT 0,
    /* who paid. null for an office-minted code, which is why it is not NOT NULL */
    sender_user_id     UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    sender_name        TEXT NOT NULL,
    recipient_name     TEXT NOT NULL,
    /* optional: filled in, a logged-in reader sees the banner in their own
       library before they ever have the code in hand */
    recipient_email    TEXT,
    message            TEXT,
    is_publisher_gift  BOOLEAN DEFAULT false,
    status             TEXT NOT NULL DEFAULT 'pending'
                       CHECK (status IN ('pending', 'redeemed', 'expired', 'revoked')),
    redeemed_by        UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    redeemed_at        TIMESTAMPTZ,
    created_at         TIMESTAMPTZ DEFAULT now(),
    CONSTRAINT gift_codes_code_format_chk
      CHECK (code ~ '^GIFT-[23456789ABCDEFGHJKMNPQRSTUVWXYZ]{4}-[23456789ABCDEFGHJKMNPQRSTUVWXYZ]{4}$'),
    /* a note a reader types into a gift is not a place to paste an essay;
       the worker applies the same limit before it ever reaches here */
    CONSTRAINT gift_codes_message_len_chk CHECK (message IS NULL OR char_length(message) <= 300),
    CONSTRAINT gift_codes_email_format_chk
      CHECK (recipient_email IS NULL OR recipient_email ~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$')
);

CREATE INDEX IF NOT EXISTS gift_codes_recipient_email_idx ON public.gift_codes (lower(recipient_email));
CREATE INDEX IF NOT EXISTS gift_codes_sender_idx          ON public.gift_codes (sender_user_id);
CREATE INDEX IF NOT EXISTS gift_codes_redeemed_by_idx     ON public.gift_codes (redeemed_by);
CREATE INDEX IF NOT EXISTS gift_codes_status_idx          ON public.gift_codes (status);
CREATE INDEX IF NOT EXISTS gift_codes_slug_idx            ON public.gift_codes (content_slug);

-- -----------------------------------------------------------------------------
-- 2) Provenance on the door that got opened
--
-- A gifted row without these two columns is indistinguishable from a purchase
-- once the code is spent. gift_code_id is the whole audit trail -- who sent it,
-- which order paid for it -- and it must survive: nothing here ever nulls it,
-- and the worker refuses to erase it when a reader later buys the same work.
-- -----------------------------------------------------------------------------

ALTER TABLE public.entitlements
    ADD COLUMN IF NOT EXISTS gift_code_id UUID REFERENCES public.gift_codes(id) ON DELETE SET NULL;
ALTER TABLE public.entitlements
    ADD COLUMN IF NOT EXISTS sender_name TEXT;

-- -----------------------------------------------------------------------------
-- 3) The order list spots a gift without a join
--
-- The spec offered either these fields on orders or them on the gift_codes row
-- linked by order_id. They already live on gift_codes, so repeating them on
-- orders would be two copies of a reader's name able to disagree. Only the flag
-- is added, because "was this sale a gift?" is the one thing the office's order
-- list wants on every row, including rows whose code has not been minted yet.
-- -----------------------------------------------------------------------------

ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS is_gift BOOLEAN DEFAULT false;

-- -----------------------------------------------------------------------------
-- 4) Who may see a code
--
-- Three people have a claim on a row: the reader who paid, the reader who
-- redeemed it, and the reader whose address the sender typed in. The third
-- clause is what lets the library say "somebody sent you a book" before the
-- code reaches the recipient's own hands.
--
-- Comparing on lower() on both sides because the address in the JWT is stored
-- lower-cased by Supabase while senders type whatever their phone suggests.
--
-- There is deliberately no INSERT or UPDATE policy. Minting and redemption are
-- writes that move a door and credit a ledger, so they happen only in the worker
-- with the service key, where the two halves can be done in one sequence and a
-- double-spend can be refused. A browser that could write status='pending' back
-- would be a browser that could un-spend a gift.
-- -----------------------------------------------------------------------------

ALTER TABLE public.gift_codes ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Gifts are visible to sender, recipient and redeemer" ON public.gift_codes;
CREATE POLICY "Gifts are visible to sender, recipient and redeemer" ON public.gift_codes
    FOR SELECT TO authenticated
    USING (
        sender_user_id = auth.uid()
        OR redeemed_by = auth.uid()
        OR (recipient_email IS NOT NULL
            AND lower(recipient_email) = lower(coalesce(auth.jwt() ->> 'email', '')))
    );

-- -----------------------------------------------------------------------------
-- 5) Grants
--
-- 07_grants.sql revoked the blanket grant from authenticated and re-grants table
-- by table, so a new table is invisible to a browser until it is named here.
-- Only SELECT is named: no insert, no update, no delete.
-- -----------------------------------------------------------------------------

GRANT SELECT ON public.gift_codes TO authenticated;
GRANT ALL ON public.gift_codes TO service_role;

-- anon keeps nothing. /api/gift/lookup answers anonymous readers through the
-- worker, which is where the rate limit and the copy live; a direct anon read
-- would expose every code in the table to anybody who guessed the URL.

-- -----------------------------------------------------------------------------
-- Checking it went in
--
--   select column_name, data_type, column_default
--     from information_schema.columns
--    where table_name = 'gift_codes' order by ordinal_position;
--
--   select count(*) from public.gift_codes;            -- 0 on a fresh install
--   select policyname, cmd from pg_policies
--     where tablename = 'gift_codes';                  -- one SELECT policy
-- -----------------------------------------------------------------------------
