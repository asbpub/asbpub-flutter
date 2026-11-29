-- Undo: drop table if exists public.annotation_tombstones;

create table if not exists public.annotation_tombstones (
    id uuid primary key default gen_random_uuid(),
    user_id uuid not null references public.profiles(id) on delete cascade,
    content_slug text not null,
    highlight_id uuid not null,
    deleted_at timestamptz not null default now(),
    unique (user_id, highlight_id)
);
create index if not exists annotation_tombstones_user_slug_idx on public.annotation_tombstones (user_id, content_slug);
alter table public.annotation_tombstones enable row level security;
drop policy if exists "Users can manage own annotation tombstones" on public.annotation_tombstones;
create policy "Users can manage own annotation tombstones" on public.annotation_tombstones for all using (auth.uid() = user_id) with check (auth.uid() = user_id);
revoke all on public.annotation_tombstones from anon;
revoke all on public.annotation_tombstones from authenticated;
grant select, insert, delete on public.annotation_tombstones to authenticated;
notify pgrst, 'reload schema';
