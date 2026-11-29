-- 37 - delete_own_account: English comments only
--
-- This file documents a comment-only change that was already applied by hand in
-- the Supabase SQL editor. The logic is unchanged from
-- 20_hesab_sanad_va_yaddasht.sql; only the comments were replaced with English
-- so the repository matches the live database.

create or replace function public.delete_own_account()
returns void
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  uid uuid := auth.uid();
  t   record;
begin
  if uid is null then
    raise exception 'not authenticated';
  end if;

  -- Delete the caller's rows from every public table that has a user_id column.
  -- WARNING: any NEW table with a user_id column is wiped too, unless it is
  -- added to the exclusion list below.
  for t in
    select c.table_name
    from information_schema.columns c
    join information_schema.tables tb
      on tb.table_schema = c.table_schema
     and tb.table_name = c.table_name
    where c.table_schema = 'public'
      and c.column_name = 'user_id'
      and tb.table_type = 'BASE TABLE'
      -- Financial records are kept. The foreign key clears user_id by itself.
      and c.table_name not in ('orders', 'order_items')
  loop
    execute format('delete from public.%I where user_id = $1', t.table_name) using uid;
  end loop;

  delete from public.profiles where id = uid;
  delete from auth.users where id = uid;
end;
$function$;

revoke all on function public.delete_own_account() from public;
revoke all on function public.delete_own_account() from anon;
grant execute on function public.delete_own_account() to authenticated;
