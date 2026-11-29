-- Per-user push notification preferences (profile -> اعلان‌ها).
-- A missing row means every channel is on; only an explicit false blocks.
create table if not exists public.push_prefs (
    user_id uuid primary key references auth.users(id) on delete cascade,
    notify_new_works boolean not null default true,
    notify_comments boolean not null default true,
    notify_news boolean not null default true,
    updated_at timestamptz not null default now()
);

alter table public.push_prefs enable row level security;

create policy "users manage own push prefs"
    on public.push_prefs
    for all
    using (auth.uid() = user_id)
    with check (auth.uid() = user_id);