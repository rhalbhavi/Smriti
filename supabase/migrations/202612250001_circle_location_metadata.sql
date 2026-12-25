-- Additional metadata for consented, one-shot Circle location reports.
-- This migration deliberately does not enable continuous/background tracking.
alter table public.circle_locations
  add column if not exists accuracy_meters double precision,
  add column if not exists device_updated_at timestamptz,
  add column if not exists source text not null default 'unknown';

alter table public.circle_locations
  drop constraint if exists circle_locations_accuracy_meters_check;
alter table public.circle_locations
  add constraint circle_locations_accuracy_meters_check
  check (accuracy_meters is null or accuracy_meters >= 0);

alter table public.circle_locations
  drop constraint if exists circle_locations_source_check;
alter table public.circle_locations
  add constraint circle_locations_source_check
  check (source in ('unknown', 'manual_device_share'));

-- Enforce sharing consent on writes as well as caregiver reads. Owners may
-- still remove a cached point after pausing or revoking sharing.
drop policy if exists "recipient manages their location" on public.circle_locations;
create policy "recipient reads own location" on public.circle_locations for select
  using (auth.uid() = recipient_id);
create policy "recipient publishes with location consent" on public.circle_locations for insert
  with check (
    auth.uid() = recipient_id and exists (
      select 1 from public.caregiver_connections c
      where c.care_recipient_id = auth.uid()
        and c.status = 'active'
        and c.share_location
    )
  );
create policy "recipient updates with location consent" on public.circle_locations for update
  using (auth.uid() = recipient_id)
  with check (
    auth.uid() = recipient_id and exists (
      select 1 from public.caregiver_connections c
      where c.care_recipient_id = auth.uid()
        and c.status = 'active'
        and c.share_location
    )
  );
create policy "recipient deletes own location" on public.circle_locations for delete
  using (auth.uid() = recipient_id);

-- Supabase Realtime is optional at the project level. If enabled, this table
-- is included so caregiver dashboards can refresh on permitted row changes.
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (
       select 1 from pg_publication_tables
       where pubname = 'supabase_realtime'
         and schemaname = 'public'
         and tablename = 'circle_locations'
     ) then
    alter publication supabase_realtime add table public.circle_locations;
  end if;
end $$;
