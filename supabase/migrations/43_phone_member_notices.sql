-- ============================================================================
-- 43 - phone members get a notice, and the first confirmed identity is the news
--
-- 14 fired notify_new_member() on every INSERT into auth.users, before any
-- address was confirmed. 41 moved that trigger to the null -> non-null
-- transition of email_confirmed_at. Neither can see a phone signup: GoTrue
-- creates the row with phone_confirmed_at NULL and confirms the number later
-- with an UPDATE (internal/models/user.go, ConfirmPhone), so the email-only
-- WHEN clause never matches a phone member.
--
-- This migration:
--   1. adds phone to the two hook payloads (signup and first naming);
--   2. replaces the email-only trigger with one trigger that fires on the
--      first confirmed identity, email or phone, and stays silent on the
--      second one;
--   3. keeps the INSERT trigger dropped, so an unconfirmed account is not news.
--
-- SECRET: the live function bodies carry the real X-Asb-Hook-Secret; this
-- file carries SECRET_HERE in both functions, exactly as 14 did. When applying
-- by hand, replace BOTH placeholders with the live secret before running.
-- Running the file as-is would turn every member notice into a 403.
--
-- Apply by hand. Safe to run more than once.
-- ============================================================================

create or replace function public.notify_new_member()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  perform net.http_post(
    url := 'https://www.asbpub.ir/api/hooks/new-user',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'X-Asb-Hook-Secret', 'SECRET_HERE'
    ),
    body := jsonb_build_object(
      'kind', 'signup',
      'email', coalesce(new.email, ''),
      'phone', coalesce(new.phone, '')
    )
  );
  return new;
exception when others then
  -- A message that fails to send must never stop somebody signing up.
  return new;
end;
$$;

create or replace function public.notify_member_named()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  member_email text;
  member_phone text;
begin
  -- Only the first time. A member who later corrects their name is their own
  -- business, not news for the group.
  if coalesce(old.full_name, '') = '' and coalesce(new.full_name, '') <> '' then
    select u.email, u.phone into member_email, member_phone
      from auth.users u where u.id = new.id;

    perform net.http_post(
      url := 'https://www.asbpub.ir/api/hooks/new-user',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'X-Asb-Hook-Secret', 'SECRET_HERE'
      ),
      body := jsonb_build_object(
        'kind', 'named',
        'email', coalesce(member_email, ''),
        'phone', coalesce(member_phone, ''),
        'name', new.full_name
      )
    );
  end if;
  return new;
exception when others then
  return new;
end;
$$;

-- One trigger for the first confirmed identity. Both old names are dropped in
-- case 41 was never applied; 43 is safe whether the live trigger is the 14
-- INSERT one or the 41 UPDATE one. A second confirmation finds one of the OLD
-- timestamps already set and is therefore silent.
drop trigger if exists on_auth_user_created_notify on auth.users;
drop trigger if exists on_auth_user_confirmed_notify on auth.users;

create trigger on_auth_user_confirmed_notify
  after update of email_confirmed_at, phone_confirmed_at on auth.users
  for each row
  when (
    (old.email_confirmed_at is null and new.email_confirmed_at is not null
       and old.phone_confirmed_at is null)
    or
    (old.phone_confirmed_at is null and new.phone_confirmed_at is not null
       and old.email_confirmed_at is null)
  )
  execute function public.notify_new_member();
