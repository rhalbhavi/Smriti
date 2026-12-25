-- Caregiver access is a separate, consent based relationship. Family Circle
-- membership alone never grants access to care data.
create table if not exists public.caregiver_invites (
  id uuid primary key default gen_random_uuid(),
  circle_id uuid not null references public.family_circles(id) on delete cascade,
  created_by uuid not null references auth.users(id) on delete cascade,
  invitee_role text not null check (invitee_role in ('caregiver', 'recipient')),
  token_hash text not null unique,
  expires_at timestamptz not null,
  claimed_by uuid references auth.users(id) on delete set null,
  status text not null default 'pending' check (status in ('pending','claimed','revoked','expired')),
  created_at timestamptz not null default now()
);

create table if not exists public.caregiver_connections (
  id uuid primary key default gen_random_uuid(),
  circle_id uuid not null references public.family_circles(id) on delete cascade,
  care_recipient_id uuid not null references auth.users(id) on delete cascade,
  caregiver_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending','active','declined','revoked')),
  share_profile boolean not null default true,
  share_phone boolean not null default false,
  share_reminders boolean not null default false,
  share_medication_status boolean not null default false,
  share_checkins boolean not null default false,
  share_messages boolean not null default false,
  share_location boolean not null default false,
  share_ai_summaries boolean not null default false,
  created_at timestamptz not null default now(),
  accepted_at timestamptz,
  updated_at timestamptz not null default now(),
  unique(circle_id, care_recipient_id, caregiver_id),
  check (care_recipient_id <> caregiver_id)
);

create or replace function public.caregiver_has_access(recipient uuid, caregiver uuid, access_key text)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.caregiver_connections c
    where c.care_recipient_id = recipient and c.caregiver_id = caregiver and c.status = 'active'
      and case access_key
        when 'profile' then c.share_profile when 'phone' then c.share_phone
        when 'reminders' then c.share_reminders when 'medication_status' then c.share_medication_status
        when 'checkins' then c.share_checkins when 'messages' then c.share_messages
        when 'location' then c.share_location when 'ai_summaries' then c.share_ai_summaries
        else false end
  );
$$;
revoke all on function public.caregiver_has_access(uuid,uuid,text) from public, anon;
grant execute on function public.caregiver_has_access(uuid,uuid,text) to authenticated;

create table if not exists public.circle_shared_reminders (
  id uuid primary key default gen_random_uuid(), circle_id uuid not null references public.family_circles(id) on delete cascade,
  recipient_id uuid not null references auth.users(id) on delete cascade, source_id text,
  title text not null, details text not null default '', due_at timestamptz,
  kind text not null default 'reminder' check (kind in ('reminder','medication','event')),
  status text not null default 'open' check (status in ('open','acknowledged','completed','taken','skipped')),
  updated_by uuid not null references auth.users(id), created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create table if not exists public.circle_checkins (
  id uuid primary key default gen_random_uuid(), circle_id uuid not null references public.family_circles(id) on delete cascade,
  recipient_id uuid not null references auth.users(id) on delete cascade,
  state text not null check (state in ('doing_well','would_like_contact','need_support')),
  note text not null default '', created_at timestamptz not null default now()
);
create table if not exists public.circle_messages (
  id uuid primary key default gen_random_uuid(), circle_id uuid not null references public.family_circles(id) on delete cascade,
  sender_id uuid not null references auth.users(id) on delete cascade, body text not null check (length(body) between 1 and 4000),
  created_at timestamptz not null default now()
);
create table if not exists public.circle_locations (
  recipient_id uuid primary key references auth.users(id) on delete cascade,
  latitude double precision not null check (latitude between -90 and 90),
  longitude double precision not null check (longitude between -180 and 180),
  updated_at timestamptz not null default now()
);

alter table public.caregiver_invites enable row level security;
alter table public.caregiver_connections enable row level security;
alter table public.circle_shared_reminders enable row level security;
alter table public.circle_checkins enable row level security;
alter table public.circle_messages enable row level security;
alter table public.circle_locations enable row level security;
create policy "verified phone required" on public.caregiver_invites
  as restrictive for all to authenticated
  using (public.smriti_phone_is_verified()) with check (public.smriti_phone_is_verified());
create policy "verified phone required" on public.caregiver_connections
  as restrictive for all to authenticated
  using (public.smriti_phone_is_verified()) with check (public.smriti_phone_is_verified());
create policy "verified phone required" on public.circle_shared_reminders
  as restrictive for all to authenticated
  using (public.smriti_phone_is_verified()) with check (public.smriti_phone_is_verified());
create policy "verified phone required" on public.circle_checkins
  as restrictive for all to authenticated
  using (public.smriti_phone_is_verified()) with check (public.smriti_phone_is_verified());
create policy "verified phone required" on public.circle_messages
  as restrictive for all to authenticated
  using (public.smriti_phone_is_verified()) with check (public.smriti_phone_is_verified());
create policy "verified phone required" on public.circle_locations
  as restrictive for all to authenticated
  using (public.smriti_phone_is_verified()) with check (public.smriti_phone_is_verified());
revoke all on public.caregiver_invites, public.caregiver_connections,
  public.circle_shared_reminders, public.circle_checkins, public.circle_messages,
  public.circle_locations from anon, authenticated;
grant select on public.caregiver_connections to authenticated;
grant update (share_profile, share_phone, share_reminders, share_medication_status,
  share_checkins, share_messages, share_location, share_ai_summaries, updated_at)
  on public.caregiver_connections to authenticated;
grant select, insert on public.circle_shared_reminders to authenticated;
grant update (status, updated_by, updated_at) on public.circle_shared_reminders to authenticated;
grant select, insert on public.circle_checkins to authenticated;
grant select, insert on public.circle_messages to authenticated;
grant select, insert, update, delete on public.circle_locations to authenticated;
create policy "connection parties can view connection" on public.caregiver_connections for select
  using (auth.uid() in (care_recipient_id, caregiver_id));
create policy "recipient can update sharing permissions" on public.caregiver_connections for update
  using (auth.uid() = care_recipient_id and status = 'active')
  with check (auth.uid() = care_recipient_id and status = 'active');
create policy "shared reminder participants can read" on public.circle_shared_reminders for select using (
  auth.uid() = recipient_id or public.caregiver_has_access(recipient_id, auth.uid(),
    case kind when 'medication' then 'medication_status' else 'reminders' end));
create policy "recipient owns shared reminders" on public.circle_shared_reminders for insert
  with check (auth.uid() = recipient_id and updated_by = auth.uid());
create policy "participants can update shared reminder status" on public.circle_shared_reminders for update
  using (auth.uid() = recipient_id or public.caregiver_has_access(recipient_id, auth.uid(),
    case kind when 'medication' then 'medication_status' else 'reminders' end))
  with check (auth.uid() = recipient_id or public.caregiver_has_access(recipient_id, auth.uid(),
    case kind when 'medication' then 'medication_status' else 'reminders' end));
create policy "checkin participants can read" on public.circle_checkins for select
  using (auth.uid() = recipient_id or public.caregiver_has_access(recipient_id, auth.uid(), 'checkins'));
create policy "recipient can post checkins" on public.circle_checkins for insert with check (auth.uid() = recipient_id);
create policy "message participants can read" on public.circle_messages for select using (
  exists (select 1 from public.caregiver_connections c where c.circle_id = circle_messages.circle_id
    and c.status = 'active' and c.share_messages and auth.uid() in (c.care_recipient_id,c.caregiver_id)));
create policy "message participants can send" on public.circle_messages for insert with check (
  sender_id = auth.uid() and exists (select 1 from public.caregiver_connections c where c.circle_id = circle_messages.circle_id
    and c.status = 'active' and c.share_messages and auth.uid() in (c.care_recipient_id,c.caregiver_id)));
create policy "recipient manages their location" on public.circle_locations for all
  using (auth.uid() = recipient_id) with check (auth.uid() = recipient_id);
create policy "caregiver can read shared location" on public.circle_locations for select
  using (public.caregiver_has_access(recipient_id, auth.uid(), 'location'));

create or replace function public.issue_caregiver_invite(circle_to_invite uuid, invite_secret text, invitee_role text)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform public.smriti_require_verified_phone();
  if invitee_role not in ('caregiver','recipient') or length(invite_secret) <> 12 then raise exception 'Invalid invite'; end if;
  if not exists(select 1 from public.family_circle_members where circle_id=circle_to_invite and user_id=auth.uid()) then raise exception 'Not a circle member'; end if;
  insert into public.caregiver_invites(circle_id,created_by,invitee_role,token_hash,expires_at)
    values(circle_to_invite,auth.uid(),invitee_role,encode(extensions.digest(convert_to(invite_secret,'UTF8'),'sha256'),'hex'),now()+interval '7 days');
end; $$;

create or replace function public.redeem_caregiver_invite(invite_secret text)
returns uuid language plpgsql security definer set search_path = public as $$
declare i public.caregiver_invites%rowtype; recipient uuid; caregiver uuid; connection_id uuid;
begin
  perform public.smriti_require_verified_phone();
  select * into i from public.caregiver_invites where token_hash=encode(extensions.digest(convert_to(invite_secret,'UTF8'),'sha256'),'hex') and status='pending' and expires_at>now() for update;
  if not found or i.created_by=auth.uid() then raise exception 'Invite is invalid or expired'; end if;
  if i.invitee_role='caregiver' then recipient:=i.created_by; caregiver:=auth.uid(); else recipient:=auth.uid(); caregiver:=i.created_by; end if;
  insert into public.caregiver_connections(circle_id,care_recipient_id,caregiver_id)
    values(i.circle_id,recipient,caregiver) on conflict(circle_id,care_recipient_id,caregiver_id) do update set status='pending' returning id into connection_id;
  update public.caregiver_invites set status='claimed',claimed_by=auth.uid() where id=i.id;
  return connection_id;
end; $$;

create or replace function public.respond_caregiver_connection(connection_id uuid, accept boolean)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform public.smriti_require_verified_phone();
  update public.caregiver_connections set status=case when accept then 'active' else 'declined' end,
    accepted_at=case when accept then now() else null end, updated_at=now()
  where id=connection_id and care_recipient_id=auth.uid() and status='pending';
  if not found then raise exception 'Connection is unavailable'; end if;
end; $$;
create or replace function public.revoke_caregiver_connection(connection_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform public.smriti_require_verified_phone();
  update public.caregiver_connections set status='revoked',updated_at=now()
  where id=connection_id and auth.uid() in (care_recipient_id,caregiver_id) and status in ('pending','active');
  if not found then raise exception 'Connection is unavailable'; end if;
end; $$;
create or replace function public.load_caregiver_people()
returns table(connection_id uuid, circle_id uuid, person_id uuid, display_name text, phone text, relation_status text,
  is_recipient boolean, share_profile boolean, share_phone boolean, share_reminders boolean,
  share_medication_status boolean, share_checkins boolean, share_messages boolean, share_location boolean,
  share_ai_summaries boolean)
language sql stable security definer set search_path = public as $$
  select c.id, c.circle_id,
    case when c.caregiver_id=auth.uid() then c.care_recipient_id else c.caregiver_id end,
    case when c.share_profile or c.care_recipient_id=auth.uid()
      then coalesce(p.display_name,'Smriti member') else 'Care recipient' end,
    case when c.caregiver_id=auth.uid() and c.share_phone then u.phone else null end,
    c.status, c.care_recipient_id=auth.uid(), c.share_profile, c.share_phone,
    c.share_reminders, c.share_medication_status, c.share_checkins, c.share_messages, c.share_location,
    c.share_ai_summaries
  from public.caregiver_connections c
  join auth.users u on u.id=case when c.caregiver_id=auth.uid() then c.care_recipient_id else c.caregiver_id end
  left join public.profiles p on p.id=u.id
  where auth.uid() in (c.care_recipient_id,c.caregiver_id);
$$;
revoke all on function public.load_caregiver_people() from public,anon;
grant execute on function public.load_caregiver_people() to authenticated;
revoke all on function public.issue_caregiver_invite(uuid,text,text) from public,anon;
revoke all on function public.redeem_caregiver_invite(text) from public,anon;
revoke all on function public.respond_caregiver_connection(uuid,boolean) from public,anon;
revoke all on function public.revoke_caregiver_connection(uuid) from public,anon;
grant execute on function public.issue_caregiver_invite(uuid,text,text) to authenticated;
grant execute on function public.redeem_caregiver_invite(text) to authenticated;
grant execute on function public.respond_caregiver_connection(uuid,boolean) to authenticated;
grant execute on function public.revoke_caregiver_connection(uuid) to authenticated;
