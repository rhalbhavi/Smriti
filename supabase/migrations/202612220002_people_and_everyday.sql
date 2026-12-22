create table if not exists public.people (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  display_name text not null check (char_length(display_name) between 1 and 200),
  relationship text not null default '' check (char_length(relationship) <= 200),
  phone text not null default '' check (char_length(phone) <= 80),
  email text not null default '' check (char_length(email) <= 320),
  birthday date,
  notes text not null default '' check (char_length(notes) <= 4000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.calendar_events (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  title text not null check (char_length(title) between 1 and 200),
  starts_at timestamptz not null,
  ends_at timestamptz,
  note text not null default '' check (char_length(note) <= 4000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (ends_at is null or ends_at >= starts_at)
);

create table if not exists public.reminders (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  title text not null check (char_length(title) between 1 and 300),
  due_at timestamptz,
  is_completed boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists people_owner_name_idx on public.people(owner_id, display_name);
create index if not exists people_owner_birthday_idx on public.people(owner_id, birthday) where birthday is not null;
create index if not exists calendar_events_owner_start_idx on public.calendar_events(owner_id, starts_at);
create index if not exists reminders_owner_due_idx on public.reminders(owner_id, due_at) where not is_completed;

alter table public.people enable row level security;
alter table public.calendar_events enable row level security;
alter table public.reminders enable row level security;

create policy "owners manage people" on public.people
  for all using (auth.uid() = owner_id) with check (auth.uid() = owner_id);
create policy "owners manage calendar events" on public.calendar_events
  for all using (auth.uid() = owner_id) with check (auth.uid() = owner_id);
create policy "owners manage reminders" on public.reminders
  for all using (auth.uid() = owner_id) with check (auth.uid() = owner_id);
