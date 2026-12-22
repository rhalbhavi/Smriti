-- Private memory and photo foundation. All records belong to the authenticated user.
create table if not exists public.memories (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  title text not null check (char_length(title) between 1 and 200),
  story text not null default '' check (char_length(story) <= 12000),
  memory_date date,
  location text check (location is null or char_length(location) <= 300),
  is_favorite boolean not null default false,
  is_special boolean not null default false,
  source text not null default 'user' check (source in ('user', 'family', 'ai_draft')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.photo_assets (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  storage_path text not null unique,
  caption text check (caption is null or char_length(caption) <= 1000),
  captured_date date,
  location text check (location is null or char_length(location) <= 300),
  is_favorite boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.albums (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  title text not null check (char_length(title) between 1 and 200),
  description text not null default '' check (char_length(description) <= 2000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.memory_photos (
  memory_id uuid not null references public.memories(id) on delete cascade,
  photo_id uuid not null references public.photo_assets(id) on delete cascade,
  owner_id uuid not null references auth.users(id) on delete cascade,
  primary key (memory_id, photo_id)
);

create table if not exists public.album_photos (
  album_id uuid not null references public.albums(id) on delete cascade,
  photo_id uuid not null references public.photo_assets(id) on delete cascade,
  owner_id uuid not null references auth.users(id) on delete cascade,
  added_at timestamptz not null default now(),
  primary key (album_id, photo_id)
);

create index if not exists memories_owner_date_idx on public.memories(owner_id, memory_date desc);
create index if not exists photo_assets_owner_date_idx on public.photo_assets(owner_id, captured_date desc);
create index if not exists albums_owner_title_idx on public.albums(owner_id, title);

alter table public.memories enable row level security;
alter table public.photo_assets enable row level security;
alter table public.albums enable row level security;
alter table public.memory_photos enable row level security;
alter table public.album_photos enable row level security;

create policy "owners manage memories" on public.memories
  for all using (auth.uid() = owner_id) with check (auth.uid() = owner_id);
create policy "owners manage photos" on public.photo_assets
  for all using (auth.uid() = owner_id) with check (auth.uid() = owner_id);
create policy "owners manage albums" on public.albums
  for all using (auth.uid() = owner_id) with check (auth.uid() = owner_id);
create policy "owners manage memory photo links" on public.memory_photos
  for all using (auth.uid() = owner_id) with check (auth.uid() = owner_id);
create policy "owners manage album photo links" on public.album_photos
  for all using (auth.uid() = owner_id) with check (auth.uid() = owner_id);

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('smriti-photos', 'smriti-photos', false, 20971520, array['image/jpeg', 'image/png', 'image/webp', 'image/heic'])
on conflict (id) do nothing;

create policy "owners read private photos" on storage.objects
  for select using (bucket_id = 'smriti-photos' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "owners upload private photos" on storage.objects
  for insert with check (bucket_id = 'smriti-photos' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "owners update private photos" on storage.objects
  for update using (bucket_id = 'smriti-photos' and (storage.foldername(name))[1] = auth.uid()::text)
  with check (bucket_id = 'smriti-photos' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "owners delete private photos" on storage.objects
  for delete using (bucket_id = 'smriti-photos' and (storage.foldername(name))[1] = auth.uid()::text);
