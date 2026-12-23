alter table public.reminders
  add column if not exists description text not null default '',
  add column if not exists event_type text not null default 'task',
  add column if not exists category text not null default 'personal',
  add column if not exists scheduled_at timestamptz,
  add column if not exists location text not null default '',
  add column if not exists people_involved text[] not null default '{}',
  add column if not exists advance_notification_minutes integer[] not null default '{}',
  add column if not exists recurrence_rule text not null default 'none',
  add column if not exists recurrence_days smallint[] not null default '{}',
  add column if not exists priority boolean not null default false,
  add column if not exists is_active boolean not null default true,
  add column if not exists notification_enabled boolean not null default true,
  add column if not exists snoozed_until timestamptz,
  add column if not exists snoozed_occurrence_key text,
  add column if not exists completed_occurrences text[] not null default '{}';

update public.reminders
set scheduled_at = due_at
where scheduled_at is null and due_at is not null;

create table if not exists public.medications (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  name text not null check (char_length(name) between 1 and 200),
  dosage text not null default '' check (char_length(dosage) <= 200),
  instructions text not null default '' check (char_length(instructions) <= 2000),
  start_date date,
  end_date date,
  prescribing_clinician text not null default '' check (char_length(prescribing_clinician) <= 200),
  refill_reminder_date date,
  notes text not null default '' check (char_length(notes) <= 4000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (end_date is null or start_date is null or end_date >= start_date),
  unique (id, owner_id)
);

create table if not exists public.medication_schedules (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  medication_id uuid not null,
  scheduled_time time not null,
  recurrence_rule text not null default 'daily',
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  unique (medication_id, scheduled_time),
  foreign key (medication_id, owner_id)
    references public.medications(id, owner_id) on delete cascade
);

create table if not exists public.medication_logs (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  medication_id uuid not null,
  scheduled_at timestamptz not null,
  status text not null check (status in ('taken', 'skipped', 'snoozed')),
  confirmed_at timestamptz not null default now(),
  snoozed_until timestamptz,
  notes text not null default '' check (char_length(notes) <= 1000),
  foreign key (medication_id, owner_id)
    references public.medications(id, owner_id) on delete cascade
);

create index if not exists reminders_owner_scheduled_idx
  on public.reminders(owner_id, scheduled_at) where is_active;
create index if not exists medications_owner_name_idx
  on public.medications(owner_id, name);
create index if not exists medication_schedules_owner_time_idx
  on public.medication_schedules(owner_id, scheduled_time) where is_active;
create index if not exists medication_logs_owner_schedule_idx
  on public.medication_logs(owner_id, scheduled_at desc);

alter table public.medications enable row level security;
alter table public.medication_schedules enable row level security;
alter table public.medication_logs enable row level security;

drop policy if exists "owners manage medications" on public.medications;
create policy "owners manage medications" on public.medications
  for all using (auth.uid() = owner_id) with check (auth.uid() = owner_id);
drop policy if exists "owners manage medication schedules" on public.medication_schedules;
create policy "owners manage medication schedules" on public.medication_schedules
  for all using (auth.uid() = owner_id) with check (auth.uid() = owner_id);
drop policy if exists "owners manage medication logs" on public.medication_logs;
create policy "owners manage medication logs" on public.medication_logs
  for all using (auth.uid() = owner_id) with check (auth.uid() = owner_id);
