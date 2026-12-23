create table if not exists public.music_library_snapshots (
  owner_id uuid primary key references auth.users(id) on delete cascade,
  state jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

alter table public.music_library_snapshots enable row level security;

create policy "owners manage their music library" on public.music_library_snapshots
  for all using (auth.uid() = owner_id) with check (auth.uid() = owner_id);
