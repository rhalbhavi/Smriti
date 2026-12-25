-- Notifications are written by the backend service role and readable only by
-- their recipient. Circle owner transfers are restricted to current owners.
create table if not exists public.app_notifications (
  id uuid primary key default gen_random_uuid(),
  recipient_id uuid not null references auth.users(id) on delete cascade,
  notification_type text not null,
  title text not null check (char_length(title) between 1 and 160),
  body text not null check (char_length(body) between 1 and 1000),
  created_at timestamptz not null default now(),
  read_at timestamptz
);

alter table public.app_notifications enable row level security;
revoke all on public.app_notifications from anon, authenticated;
grant select, update (read_at) on public.app_notifications to authenticated;
create policy "users read their notifications" on public.app_notifications
  for select to authenticated using (recipient_id = auth.uid());
create policy "users mark their notifications read" on public.app_notifications
  for update to authenticated using (recipient_id = auth.uid())
  with check (recipient_id = auth.uid());
grant all on public.app_notifications to service_role;

create or replace function public.account_deletion_circles()
returns table(circle_id uuid, circle_name text, member_id uuid, member_name text)
language sql stable security definer set search_path = '' as $$
  select c.id, c.name, m.user_id, p.display_name
  from public.family_circles c
  left join public.family_circle_members m
    on m.circle_id = c.id and m.user_id <> auth.uid()
  left join public.profiles p on p.id = m.user_id
  where c.owner_id = auth.uid()
  order by c.name, p.display_name;
$$;

create or replace function public.account_deletion_memberships()
returns table(circle_id uuid, circle_name text, is_owner boolean)
language sql stable security definer set search_path = '' as $$
  select c.id, c.name, c.owner_id = auth.uid()
  from public.family_circles c
  join public.family_circle_members m on m.circle_id = c.id
  where m.user_id = auth.uid()
  order by c.name;
$$;

create or replace function public.transfer_family_circle_ownership(
  circle_to_transfer uuid, new_owner uuid
)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null or new_owner = auth.uid() then
    raise exception 'Choose another Circle member';
  end if;
  if not exists (select 1 from public.family_circles
    where id = circle_to_transfer and owner_id = auth.uid()) then
    raise exception 'Only the Circle owner can transfer ownership';
  end if;
  if not exists (select 1 from public.family_circle_members
    where circle_id = circle_to_transfer and user_id = new_owner) then
    raise exception 'The new owner must already be a Circle member';
  end if;
  update public.family_circles set owner_id = new_owner
    where id = circle_to_transfer;
  update public.family_circle_members set role = case
      when user_id = new_owner then 'owner' else 'member' end
    where circle_id = circle_to_transfer;
end;
$$;
revoke all on function public.account_deletion_circles() from public, anon;
revoke all on function public.account_deletion_memberships() from public, anon;
revoke all on function public.transfer_family_circle_ownership(uuid,uuid) from public, anon;
grant execute on function public.account_deletion_circles() to authenticated;
grant execute on function public.account_deletion_memberships() to authenticated;
grant execute on function public.transfer_family_circle_ownership(uuid,uuid) to authenticated;
