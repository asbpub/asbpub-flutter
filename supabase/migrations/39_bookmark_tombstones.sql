-- Undo: drop table if exists public.bookmark_tombstones;

create table if not exists public.bookmark_tombstones (
    id uuid primary key default gen_random_uuid(),
    user_id uuid not null references public.profiles(id) on delete cascade,
    content_slug text not null,
    chunk_key text not null,
    paragraph_id text not null,
    deleted_at timestamptz not null default now()
);
create index if not exists bookmark_tombstones_user_slug_idx on public.bookmark_tombstones (user_id, content_slug);
alter table public.bookmark_tombstones enable row level security;
drop policy if exists "Users can manage own bookmark tombstones" on public.bookmark_tombstones;
create policy "Users can manage own bookmark tombstones" on public.bookmark_tombstones for all using (auth.uid() = user_id) with check (auth.uid() = user_id);
revoke all on public.bookmark_tombstones from anon;
revoke all on public.bookmark_tombstones from authenticated;
grant select, insert, delete on public.bookmark_tombstones to authenticated;
notify pgrst, 'reload schema';
