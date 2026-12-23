-- Auth-owned profile and private per-user sync state.
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default '' check (char_length(display_name) <= 120),
  avatar_path text,
  birthday date,
  preferred_language text not null default 'en' check (char_length(preferred_language) between 2 and 12),
  time_zone text not null default 'UTC' check (char_length(time_zone) <= 100),
  voice_preferences jsonb not null default '{}'::jsonb,
  accessibility_preferences jsonb not null default '{}'::jsonb,
  setup_completed boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.profiles enable row level security;
create policy "owners manage their profile" on public.profiles
  for all using (auth.uid() = id) with check (auth.uid() = id);

create or replace function public.create_smriti_profile()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, display_name)
  values (
    new.id,
    coalesce(nullif(new.raw_user_meta_data ->> 'full_name', ''),
             nullif(new.raw_user_meta_data ->> 'name', ''), '')
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created_smriti on auth.users;
create trigger on_auth_user_created_smriti
  after insert on auth.users
  for each row execute procedure public.create_smriti_profile();

create table if not exists public.user_app_snapshots (
  owner_id uuid primary key references auth.users(id) on delete cascade,
  state jsonb not null default '{}'::jsonb,
  version bigint not null default 1,
  updated_at timestamptz not null default now()
);
alter table public.user_app_snapshots enable row level security;
create policy "owners manage their app snapshot" on public.user_app_snapshots
  for all using (auth.uid() = owner_id) with check (auth.uid() = owner_id);

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('smriti-avatars', 'smriti-avatars', false, 5242880,
        array['image/jpeg', 'image/png', 'image/webp', 'image/heic'])
on conflict (id) do nothing;

create policy "owners read their avatar files" on storage.objects
  for select using (bucket_id = 'smriti-avatars' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "owners upload their avatar files" on storage.objects
  for insert with check (bucket_id = 'smriti-avatars' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "owners update their avatar files" on storage.objects
  for update using (bucket_id = 'smriti-avatars' and (storage.foldername(name))[1] = auth.uid()::text)
  with check (bucket_id = 'smriti-avatars' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "owners delete their avatar files" on storage.objects
  for delete using (bucket_id = 'smriti-avatars' and (storage.foldername(name))[1] = auth.uid()::text);

-- Only the backend service role can remove every object owned by an account
-- before Auth deletion. The client never receives service-role credentials.
create or replace function public.delete_smriti_user_storage(user_to_delete uuid)
returns void
language sql
security definer
set search_path = ''
as $$
  delete from storage.objects
  where bucket_id in ('smriti-photos', 'smriti-avatars')
    and (storage.foldername(name))[1] = user_to_delete::text;
$$;
revoke all on function public.delete_smriti_user_storage(uuid) from public, anon, authenticated;
grant execute on function public.delete_smriti_user_storage(uuid) to service_role;

-- People names are saved only after the user explicitly tags them in a photo.
create table if not exists public.confirmed_photo_people (
  owner_id uuid not null references auth.users(id) on delete cascade,
  photo_id uuid not null references public.photo_assets(id) on delete cascade,
  display_name text not null check (char_length(display_name) between 1 and 200),
  created_at timestamptz not null default now(),
  primary key (owner_id, photo_id, display_name)
);
alter table public.confirmed_photo_people enable row level security;
create policy "owners manage confirmed photo people" on public.confirmed_photo_people
  for all using (auth.uid() = owner_id) with check (auth.uid() = owner_id);

-- A private link row must not connect one user's album, memory, or photo to
-- another user's identifier.
alter table public.photo_assets
  add constraint photo_assets_id_owner_unique unique (id, owner_id);
alter table public.albums
  add constraint albums_id_owner_unique unique (id, owner_id);
alter table public.memories
  add constraint memories_id_owner_unique unique (id, owner_id);
alter table public.album_photos
  add constraint album_photos_album_owner_fk
    foreign key (album_id, owner_id) references public.albums(id, owner_id) on delete cascade,
  add constraint album_photos_photo_owner_fk
    foreign key (photo_id, owner_id) references public.photo_assets(id, owner_id) on delete cascade;
alter table public.memory_photos
  add constraint memory_photos_memory_owner_fk
    foreign key (memory_id, owner_id) references public.memories(id, owner_id) on delete cascade,
  add constraint memory_photos_photo_owner_fk
    foreign key (photo_id, owner_id) references public.photo_assets(id, owner_id) on delete cascade;
alter table public.confirmed_photo_people
  add constraint confirmed_photo_people_photo_owner_fk
    foreign key (photo_id, owner_id) references public.photo_assets(id, owner_id) on delete cascade;

-- Family circles grant access only to their membership list and explicitly
-- copied shared items. They do not grant access to private feature tables.
create extension if not exists pgcrypto with schema extensions;

create table if not exists public.family_circles (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 1 and 100),
  owner_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);
create table if not exists public.family_circle_members (
  circle_id uuid not null references public.family_circles(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null check (role in ('owner', 'member')),
  joined_at timestamptz not null default now(),
  primary key (circle_id, user_id)
);
create table if not exists public.family_circle_invites (
  id uuid primary key default gen_random_uuid(),
  circle_id uuid not null references public.family_circles(id) on delete cascade,
  token_hash text not null unique,
  created_by uuid not null references auth.users(id) on delete cascade,
  expires_at timestamptz not null,
  used_by uuid references auth.users(id) on delete set null,
  used_at timestamptz,
  created_at timestamptz not null default now()
);
create table if not exists public.family_shared_items (
  id uuid primary key default gen_random_uuid(),
  circle_id uuid not null references public.family_circles(id) on delete cascade,
  shared_by uuid not null references auth.users(id) on delete cascade,
  item_type text not null check (item_type in ('story', 'photo', 'event')),
  title text not null check (char_length(title) between 1 and 200),
  content text not null default '' check (char_length(content) <= 12000),
  storage_path text,
  source_record_id text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('smriti-family', 'smriti-family', false, 20971520,
        array['image/jpeg', 'image/png', 'image/webp', 'image/heic'])
on conflict (id) do nothing;

create or replace function public.is_family_circle_member(circle_to_check uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.family_circle_members m
    where m.circle_id = circle_to_check and m.user_id = auth.uid()
  );
$$;
revoke all on function public.is_family_circle_member(uuid) from public, anon;
grant execute on function public.is_family_circle_member(uuid) to authenticated;

alter table public.family_circles enable row level security;
alter table public.family_circle_members enable row level security;
alter table public.family_circle_invites enable row level security;
alter table public.family_shared_items enable row level security;
create policy "circle members can read circle" on public.family_circles
  for select using (public.is_family_circle_member(id));
create policy "circle members can read membership" on public.family_circle_members
  for select using (public.is_family_circle_member(circle_id));
create policy "circle members can read shared items" on public.family_shared_items
  for select using (public.is_family_circle_member(circle_id));
create policy "members can share explicit items" on public.family_shared_items
  for insert with check (auth.uid() = shared_by and public.is_family_circle_member(circle_id));
create policy "authors can edit shared items" on public.family_shared_items
  for update using (auth.uid() = shared_by and public.is_family_circle_member(circle_id))
  with check (auth.uid() = shared_by and public.is_family_circle_member(circle_id));
create policy "authors can remove shared items" on public.family_shared_items
  for delete using (auth.uid() = shared_by);
create policy "circle members can read shared photo files" on storage.objects
  for select using (
    bucket_id = 'smriti-family'
    and public.is_family_circle_member((storage.foldername(name))[1]::uuid)
  );
create policy "authors can upload explicitly shared photo files" on storage.objects
  for insert with check (
    bucket_id = 'smriti-family'
    and public.is_family_circle_member((storage.foldername(name))[1]::uuid)
    and exists (
      select 1 from public.family_shared_items item
      where item.circle_id = (storage.foldername(name))[1]::uuid
        and item.storage_path = name and item.shared_by = auth.uid()
    )
  );
create policy "authors can remove shared photo files" on storage.objects
  for delete using (
    bucket_id = 'smriti-family'
    and exists (
      select 1 from public.family_shared_items item
      where item.storage_path = name and item.shared_by = auth.uid()
    )
  );

create or replace function public.cleanup_smriti_family_shared_file()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if old.storage_path is not null then
    delete from storage.objects
    where bucket_id = 'smriti-family' and name = old.storage_path;
  end if;
  return old;
end;
$$;
create trigger cleanup_smriti_family_shared_file_after_delete
  after delete on public.family_shared_items
  for each row execute procedure public.cleanup_smriti_family_shared_file();

create or replace function public.cleanup_smriti_family_circle_files()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  delete from storage.objects
  where bucket_id = 'smriti-family'
    and (storage.foldername(name))[1] = old.id::text;
  return old;
end;
$$;
create trigger cleanup_smriti_family_files_after_delete
  after delete on public.family_circles
  for each row execute procedure public.cleanup_smriti_family_circle_files();

create or replace function public.create_family_circle(circle_name text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare new_circle uuid;
begin
  if auth.uid() is null or char_length(trim(circle_name)) not between 1 and 100 then
    raise exception 'Invalid circle name';
  end if;
  insert into public.family_circles(name, owner_id)
  values (trim(circle_name), auth.uid()) returning id into new_circle;
  insert into public.family_circle_members(circle_id, user_id, role)
  values (new_circle, auth.uid(), 'owner');
  return new_circle;
end;
$$;

create or replace function public.issue_family_invite(circle_to_invite uuid, invite_secret text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null or invite_secret !~ '^[2-9A-HJ-NP-Z]{12}$' then
    raise exception 'Invalid invite';
  end if;
  if not exists (select 1 from public.family_circle_members
    where circle_id = circle_to_invite and user_id = auth.uid() and role = 'owner') then
    raise exception 'Only circle owners can invite members';
  end if;
  insert into public.family_circle_invites(circle_id, token_hash, created_by, expires_at)
  values (circle_to_invite,
    encode(extensions.digest(convert_to(invite_secret, 'UTF8'), 'sha256'), 'hex'),
    auth.uid(), now() + interval '7 days');
end;
$$;

create or replace function public.redeem_family_invite(invite_secret text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare invite_row public.family_circle_invites%rowtype;
begin
  if auth.uid() is null or invite_secret !~ '^[2-9A-HJ-NP-Z]{12}$' then
    raise exception 'Invalid invite';
  end if;
  select * into invite_row from public.family_circle_invites
  where token_hash = encode(extensions.digest(convert_to(invite_secret, 'UTF8'), 'sha256'), 'hex')
    and used_at is null and expires_at > now()
  for update;
  if not found then raise exception 'Invite is invalid, expired, or already used'; end if;
  insert into public.family_circle_members(circle_id, user_id, role)
  values (invite_row.circle_id, auth.uid(), 'member') on conflict do nothing;
  update public.family_circle_invites
    set used_by = auth.uid(), used_at = now() where id = invite_row.id;
  return invite_row.circle_id;
end;
$$;

create or replace function public.leave_family_circle(circle_to_leave uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  delete from public.family_circle_members
  where circle_id = circle_to_leave and user_id = auth.uid() and role = 'member';
  if not found then raise exception 'Circle owner cannot leave'; end if;
end;
$$;

create or replace function public.delete_family_circle(circle_to_delete uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  delete from public.family_circles
  where id = circle_to_delete and owner_id = auth.uid();
  if not found then raise exception 'Only the circle owner can delete it'; end if;
end;
$$;

revoke all on function public.create_family_circle(text) from public, anon;
revoke all on function public.issue_family_invite(uuid, text) from public, anon;
revoke all on function public.redeem_family_invite(text) from public, anon;
revoke all on function public.leave_family_circle(uuid) from public, anon;
revoke all on function public.delete_family_circle(uuid) from public, anon;
grant execute on function public.create_family_circle(text) to authenticated;
grant execute on function public.issue_family_invite(uuid, text) to authenticated;
grant execute on function public.redeem_family_invite(text) to authenticated;
grant execute on function public.leave_family_circle(uuid) to authenticated;
grant execute on function public.delete_family_circle(uuid) to authenticated;

-- Enable owner-filtered change notifications for connected devices when the
-- standard Supabase Realtime publication is available.
do $$
declare
  target_table text;
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    foreach target_table in array array[
      'profiles', 'user_app_snapshots', 'reminders', 'medications',
      'music_library_snapshots', 'photo_assets', 'albums',
      'album_photos', 'confirmed_photo_people', 'calendar_events', 'people',
      'family_circles', 'family_circle_members', 'family_shared_items'
    ] loop
      if to_regclass('public.' || target_table) is not null
         and not exists (
           select 1 from pg_publication_tables
           where pubname = 'supabase_realtime'
             and schemaname = 'public'
             and tablename = target_table
         ) then
        execute format('alter publication supabase_realtime add table public.%I', target_table);
      end if;
    end loop;
  end if;
end;
$$;
