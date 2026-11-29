-- 35_gift_code_csprng.sql
-- Gift codes come from a cryptographic source, not from random().
--
-- A gift code is a bearer secret: whoever types it receives the book, and until
-- it is typed the row also carries the sender's and recipient's names and a
-- private message. Eight characters over 31 symbols is already a large space
-- (31^8, about 8.5e11), so guessing is not the worry. The worry is prediction.
--
-- PostgreSQL's random() is a deterministic PRNG seeded once per backend. It is
-- not a CSPRNG, and it is not meant to be one: an observer who collects enough
-- output from the same backend can reconstruct the state and compute the codes
-- minted after it. gift_codes.code defaults to this function, so every insert
-- that does not pass a code explicitly -- the office minting a review copy or
-- a prize by hand, any future caller that forgets -- was drawing from it.
--
-- gen_random_bytes() from pgcrypto is the database's CSPRNG. A byte has 256
-- values and the alphabet has 31 symbols, and 256 is not a multiple of 31, so
-- a plain modulo would favour the first eight letters (2/9 chance each against
-- 1/9 for the rest). Bytes at or above 31*8 = 248 are therefore thrown away and
-- drawn again, which makes every symbol equally likely. The average cost is
-- 256/248 = 1.03 bytes per character, so a 16-byte draw mints a whole code
-- almost every time.
--
-- The shape is untouched: GIFT-XXXX-XXXX, two four-character blocks over the
-- same 31 symbols (no 0/O, no 1/I/L). The worker's regex, the client-side
-- normaliser and gift_codes_code_format_chk all keep matching without change.
--
-- Safe to run again: CREATE OR REPLACE only.

-- -----------------------------------------------------------------------------
-- 0) Make sure the function we are about to call exists
--
-- 01_schema.sql already asks for pgcrypto. Repeating it here costs nothing when
-- it is present and repairs a database where it never was. No SCHEMA clause on
-- purpose: that would silently do nothing if the extension is already installed
-- somewhere else, and relocating an installed extension is not a migration's
-- business. The block below finds it wherever it actually lives.
-- -----------------------------------------------------------------------------

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- -----------------------------------------------------------------------------
-- 1) The generator
--
-- Body is built with EXECUTE because the schema holding gen_random_bytes is not
-- the same on every database this file may be run against: Supabase's dashboard
-- installs pgcrypto into `extensions`, while 01_schema.sql's bare CREATE
-- EXTENSION puts it wherever the current search_path points, which on a fresh
-- cluster is `public`. Hard-coding either name would work on one and raise
-- "function does not exist" on the other, and the failure would appear at insert
-- time, not here. So the schema is resolved once, and the function body is
-- written with the real name in it.
--
-- The function pins its own search_path because every name in the body is either
-- qualified or lives in pg_catalog. A caller cannot plant a gen_random_bytes()
-- earlier on its search_path and have this call it.
-- -----------------------------------------------------------------------------

DO $migration$
DECLARE
    crypto_schema TEXT;
BEGIN
    SELECT n.nspname
      INTO crypto_schema
      FROM pg_catalog.pg_proc p
      JOIN pg_catalog.pg_namespace n ON n.oid = p.pronamespace
     WHERE p.proname = 'gen_random_bytes'
       AND n.nspname NOT IN ('pg_catalog', 'information_schema')
     ORDER BY (n.nspname = 'extensions') DESC, (n.nspname = 'public') DESC
     LIMIT 1;

    IF crypto_schema IS NULL THEN
        RAISE EXCEPTION 'pgcrypto is not usable: gen_random_bytes() was not found in any schema';
    END IF;

    EXECUTE format($fn$
        CREATE OR REPLACE FUNCTION public.generate_gift_code()
        RETURNS TEXT AS $body$
        DECLARE
            chars  TEXT := '23456789ABCDEFGHJKMNPQRSTUVWXYZ';
            n      INTEGER;
            cutoff INTEGER;
            pool   BYTEA := ''::bytea;
            pos    INTEGER := 0;
            picked INTEGER := 0;
            result TEXT := 'GIFT-';
            b      INTEGER;
        BEGIN
            n := length(chars);              -- 31
            cutoff := 256 - (256 %% n);      -- 248; bytes 248..255 would bias the low letters

            WHILE picked < 8 LOOP
                IF pos >= octet_length(pool) THEN
                    pool := %I.gen_random_bytes(16);
                    pos := 0;
                END IF;

                b := get_byte(pool, pos);
                pos := pos + 1;

                CONTINUE WHEN b >= cutoff;

                result := result || substr(chars, (b %% n) + 1, 1);
                picked := picked + 1;

                IF picked = 4 THEN
                    result := result || '-';
                END IF;
            END LOOP;

            RETURN result;
        END;
        $body$ LANGUAGE plpgsql VOLATILE SET search_path = pg_catalog, pg_temp;
    $fn$, crypto_schema);
END
$migration$;

-- -----------------------------------------------------------------------------
-- Checking it went in
--
--   -- a dozen codes, all in the same shape, none repeating
--   select code from (select public.generate_gift_code() as code
--                     from generate_series(1, 12)) s;
--
--   -- the source is pgcrypto, not random(): this must return extensions (or
--   -- public, on a database where that is where 01_schema.sql put it)
--   select n.nspname
--     from pg_proc p join pg_namespace n on n.oid = p.pronamespace
--    where p.proname = 'gen_random_bytes';
-- -----------------------------------------------------------------------------
