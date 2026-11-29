-- ============================================================================
-- 40 - one-time redaction of bot_admin_notices
--
-- IRREVERSIBLE. Run this once, by hand, only after:
--   1. the updated Worker is deployed, and
--   2. migration 40 (Part 1) is applied.
--
-- It does not restore anything. It is kept out of the migration file so that
-- rerunning the apply can never redact rows as a side effect.
--
-- Deletion notices: the trigger used to write the email and the old name into
-- every row. Those rows are cleared here. Rename notices: the email is cleared
-- too, because no message reads it any more; the two names stay, because they
-- are the message, and the thirty-day purge will remove the row.
-- ============================================================================

-- 1. Deletion notices lose every identity column.
UPDATE public.bot_admin_notices
   SET email    = NULL,
       old_name = NULL,
       new_name = NULL
 WHERE kind = 'account_deleted'
   AND (email IS NOT NULL OR old_name IS NOT NULL OR new_name IS NOT NULL);

-- 2. No notice of any kind keeps an email.
UPDATE public.bot_admin_notices
   SET email = NULL
 WHERE email IS NOT NULL;

-- 3. Look at the result before moving on. Every with_email must be zero, and
-- account_deleted must have zero old_name and zero new_name. Rename rows may
-- still show names until the purge reaches them.
SELECT kind,
       count(*)         AS rows,
       count(email)     AS with_email,
       count(old_name)  AS with_old_name,
       count(new_name)  AS with_new_name
FROM public.bot_admin_notices
GROUP BY kind
ORDER BY kind;

-- Optional, once: purge rows that are already past retention now.
-- select public.purge_bot_admin_notices();
