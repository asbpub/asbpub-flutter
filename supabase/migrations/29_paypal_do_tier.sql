-- 29_paypal_do_tier.sql
-- The PayPal lane joins the two-tier pricing the rial lane already had.
--
-- 15_blupal_va_tiring.sql gave premium_contents a `special_price`: the higher
-- of the two support tiers in toman. Since then the euro lane arrived, but as a
-- single number -- so a reader abroad could never choose the special tier, and
-- the first work that has both a PayPal lane and a special tier (خروجی غربی)
-- makes the gap visible. This adds the missing euro figure.
--
-- The two euro columns below were applied by hand and never written down, so
-- they are restated here with IF NOT EXISTS: on the live database they change
-- nothing, and a database rebuilt from these files comes out the same shape.
-- Safe to run again.

ALTER TABLE public.premium_contents
    ADD COLUMN IF NOT EXISTS paypal_price_eur_cents INTEGER NOT NULL DEFAULT 0;

ALTER TABLE public.premium_contents
    ADD COLUMN IF NOT EXISTS price_eur_cents INTEGER NOT NULL DEFAULT 0;

-- The special tier in euro cents: 1300 is 13.00 EUR. Zero means the work has
-- no special tier on this lane, and the worker then charges the base euro
-- price however the browser asks -- the same rule special_price already
-- follows for toman. build.py fills it from the frontmatter key
-- `special_paypal_price`.
ALTER TABLE public.premium_contents
    ADD COLUMN IF NOT EXISTS special_paypal_price_eur_cents INTEGER NOT NULL DEFAULT 0;
