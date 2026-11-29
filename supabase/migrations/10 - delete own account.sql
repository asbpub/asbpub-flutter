-- 10 - delete_own_account
-- A signed-in reader deletes their own account and everything attached to it.
--
-- Why a database function and not plain client code: deleting a row from
-- auth.users needs rights the browser never has and must never be given.
-- SECURITY DEFINER makes the function run with the rights of its owner, and
-- the first line pins it to auth.uid() -- the caller's own id, taken from
-- their token -- so it can only ever delete the caller.
--
-- The loop walks every table in the public schema that has a user_id column,
-- so a table added later is cleared too without this file being edited.

create or replace function public.delete_own_account()
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
  t   record;
begin
  if uid is null then
    raise exception 'not authenticated';
  end if;

  for t in
    select c.table_name
    from information_schema.columns c
    join information_schema.tables tb
      on tb.table_schema = c.table_schema
     and tb.table_name = c.table_name
    where c.table_schema = 'public'
      and c.column_name = 'user_id'
      and tb.table_type = 'BASE TABLE'
  loop
    execute format('delete from public.%I where user_id = $1', t.table_name) using uid;
  end loop;

  -- profiles keys the reader by id, not user_id, so the loop above misses it.
  delete from public.profiles where id = uid;

  delete from auth.users where id = uid;
end;
$$;

-- Only a signed-in reader may call it. anon and public are shut out
-- explicitly rather than being left to the default.
revoke all on function public.delete_own_account() from public;
revoke all on function public.delete_own_account() from anon;
grant execute on function public.delete_own_account() to authenticated;
