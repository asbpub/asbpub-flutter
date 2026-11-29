-- 09 - user_settings: shape, uniqueness, and row level security
-- Safe to run more than once. Nothing here drops or empties anything.

create table if not exists public.user_settings (
  user_id uuid primary key references auth.users(id) on delete cascade
);

-- Added one by one so the file also works on a table that already exists
-- with some of these columns present.
alter table public.user_settings add column if not exists theme       text;
alter table public.user_settings add column if not exists font_family text;
alter table public.user_settings add column if not exists font_size   numeric;
alter table public.user_settings add column if not exists line_height numeric;
alter table public.user_settings add column if not exists updated_at  timestamptz default now();

-- The site saves with upsert(..., { onConflict: 'user_id' }). Postgres needs a
-- unique constraint on that column before it will accept an upsert against it.
create unique index if not exists user_settings_user_id_key
  on public.user_settings (user_id);

alter table public.user_settings enable row level security;

-- Written out separately rather than as one FOR ALL policy, so that each
-- operation can be read and revoked on its own later.
drop policy if exists "own settings readable" on public.user_settings;
create policy "own settings readable"
  on public.user_settings for select
  using (auth.uid() = user_id);

drop policy if exists "own settings insertable" on public.user_settings;
create policy "own settings insertable"
  on public.user_settings for insert
  with check (auth.uid() = user_id);

drop policy if exists "own settings updatable" on public.user_settings;
create policy "own settings updatable"
  on public.user_settings for update
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

drop policy if exists "own settings deletable" on public.user_settings;
create policy "own settings deletable"
  on public.user_settings for delete
  using (auth.uid() = user_id);

grant select, insert, update, delete on public.user_settings to authenticated;
