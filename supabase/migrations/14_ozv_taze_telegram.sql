-- =============================================================================
-- 14. New member -> private Telegram group
-- -----------------------------------------------------------------------------
-- Signing up is a conversation between the browser and Supabase; the worker is
-- not part of it and cannot know a member arrived. So the database says so.
--
-- Two moments are worth a message, and they are usually minutes apart:
--   1. the account is created  -> we learn the email address
--   2. the name is first saved -> we learn who that address belongs to
--
-- Replace SECRET_HERE in BOTH functions with the same value you set as
-- HOOK_SECRET in the Cloudflare worker. Nothing else needs editing.
-- =============================================================================

create extension if not exists pg_net;

-- --- 1. Account created ------------------------------------------------------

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
      'email', new.email
    )
  );
  return new;
exception when others then
  -- A message that fails to send must never stop somebody signing up.
  return new;
end;
$$;

drop trigger if exists on_auth_user_created_notify on auth.users;
create trigger on_auth_user_created_notify
  after insert on auth.users
  for each row execute function public.notify_new_member();

-- --- 2. Name first saved -----------------------------------------------------

create or replace function public.notify_member_named()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  member_email text;
begin
  -- Only the first time. A member who later corrects their name is their own
  -- business, not news for the group.
  if coalesce(old.full_name, '') = '' and coalesce(new.full_name, '') <> '' then
    select u.email into member_email from auth.users u where u.id = new.id;

    perform net.http_post(
      url := 'https://www.asbpub.ir/api/hooks/new-user',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'X-Asb-Hook-Secret', 'SECRET_HERE'
      ),
      body := jsonb_build_object(
        'kind', 'named',
        'email', coalesce(member_email, ''),
        'name', new.full_name
      )
    );
  end if;
  return new;
exception when others then
  return new;
end;
$$;

drop trigger if exists on_profile_named_notify on public.profiles;
create trigger on_profile_named_notify
  after update of full_name on public.profiles
  for each row execute function public.notify_member_named();
