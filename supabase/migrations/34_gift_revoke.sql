-- ============================================================================
-- 34. Revoking a gift ends the access it opened
-- ============================================================================
-- A gift code and the entitlement it minted are two rows. Until now, marking
-- a code 'revoked' (or deleting it) left the entitlement behind, so the reader
-- still held the work and the worker's "already in your library" refusal was
-- technically correct. This trigger makes "revoke the code" mean what the
-- office means by it: the access goes too.
--
-- Only rows that still carry the gift as their access type are removed. A row
-- that was later upgraded to a purchase, a subscription or an admin grant may
-- keep gift_code_id for provenance, and that row is not this code's to take
-- away.
--
-- Deleting an unredeemed code is a no-op here: no entitlement has that
-- gift_code_id. The gift_codes row itself stays the audit record when only its
-- status is changed.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.drop_entitlement_on_gift_revoke()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    IF (TG_OP = 'DELETE')
       OR (TG_OP = 'UPDATE'
           AND NEW.status = 'revoked'
           AND OLD.status IS DISTINCT FROM 'revoked') THEN
        DELETE FROM public.entitlements
        WHERE gift_code_id = OLD.id
          AND access_type = 'gift';
    END IF;

    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS gift_revoke_drops_entitlement ON public.gift_codes;
CREATE TRIGGER gift_revoke_drops_entitlement
AFTER UPDATE OF status ON public.gift_codes
FOR EACH ROW
WHEN (NEW.status = 'revoked' AND OLD.status IS DISTINCT FROM 'revoked')
EXECUTE FUNCTION public.drop_entitlement_on_gift_revoke();

DROP TRIGGER IF EXISTS gift_delete_drops_entitlement ON public.gift_codes;
CREATE TRIGGER gift_delete_drops_entitlement
BEFORE DELETE ON public.gift_codes
FOR EACH ROW
EXECUTE FUNCTION public.drop_entitlement_on_gift_revoke();

-- Checking it went in
--
--   select tgname, tgenabled from pg_trigger
--    where tgrelid = 'public.gift_codes'::regclass and not tgisinternal;
--
-- A redeemed code, then revoked, should leave no gift row behind:
--
--   select e.id, e.access_type, e.gift_code_id
--     from public.entitlements e
--     join public.gift_codes g on g.id = e.gift_code_id
--    where g.status = 'revoked';
