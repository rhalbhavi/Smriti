-- Phone verification remains in Supabase Auth. This helper reads the trusted
-- Auth record instead of user-editable profile metadata.
create or replace function public.smriti_phone_is_verified()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from auth.users
    where id = auth.uid()
      and phone_confirmed_at is not null
  );
$$;
revoke all on function public.smriti_phone_is_verified() from public, anon;
grant execute on function public.smriti_phone_is_verified() to authenticated;

create or replace function public.smriti_require_verified_phone()
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null or not public.smriti_phone_is_verified() then
    raise exception 'A verified phone number is required';
  end if;
end;
$$;
revoke all on function public.smriti_require_verified_phone() from public, anon;
grant execute on function public.smriti_require_verified_phone() to authenticated;

-- Restrictive policies compose with each table's existing owner or Circle
-- policy. They cannot grant access; they add a mandatory verified-phone gate.
create policy "verified phone required" on public.profiles
  as restrictive for all to authenticated
  using (public.smriti_phone_is_verified())
  with check (public.smriti_phone_is_verified());
create policy "verified phone required" on public.user_app_snapshots
  as restrictive for all to authenticated
  using (public.smriti_phone_is_verified())
  with check (public.smriti_phone_is_verified());
create policy "verified phone required" on public.people
  as restrictive for all to authenticated
  using (public.smriti_phone_is_verified())
  with check (public.smriti_phone_is_verified());
create policy "verified phone required" on public.calendar_events
  as restrictive for all to authenticated
  using (public.smriti_phone_is_verified())
  with check (public.smriti_phone_is_verified());
create policy "verified phone required" on public.reminders
  as restrictive for all to authenticated
  using (public.smriti_phone_is_verified())
  with check (public.smriti_phone_is_verified());
create policy "verified phone required" on public.medications
  as restrictive for all to authenticated
  using (public.smriti_phone_is_verified())
  with check (public.smriti_phone_is_verified());
create policy "verified phone required" on public.medication_schedules
  as restrictive for all to authenticated
  using (public.smriti_phone_is_verified())
  with check (public.smriti_phone_is_verified());
create policy "verified phone required" on public.medication_logs
  as restrictive for all to authenticated
  using (public.smriti_phone_is_verified())
  with check (public.smriti_phone_is_verified());
create policy "verified phone required" on public.memories
  as restrictive for all to authenticated
  using (public.smriti_phone_is_verified())
  with check (public.smriti_phone_is_verified());
create policy "verified phone required" on public.photo_assets
  as restrictive for all to authenticated
  using (public.smriti_phone_is_verified())
  with check (public.smriti_phone_is_verified());
create policy "verified phone required" on public.albums
  as restrictive for all to authenticated
  using (public.smriti_phone_is_verified())
  with check (public.smriti_phone_is_verified());
create policy "verified phone required" on public.memory_photos
  as restrictive for all to authenticated
  using (public.smriti_phone_is_verified())
  with check (public.smriti_phone_is_verified());
create policy "verified phone required" on public.album_photos
  as restrictive for all to authenticated
  using (public.smriti_phone_is_verified())
  with check (public.smriti_phone_is_verified());
create policy "verified phone required" on public.confirmed_photo_people
  as restrictive for all to authenticated
  using (public.smriti_phone_is_verified())
  with check (public.smriti_phone_is_verified());
create policy "verified phone required" on public.music_library_snapshots
  as restrictive for all to authenticated
  using (public.smriti_phone_is_verified())
  with check (public.smriti_phone_is_verified());
create policy "verified phone required" on public.family_circles
  as restrictive for all to authenticated
  using (public.smriti_phone_is_verified())
  with check (public.smriti_phone_is_verified());
create policy "verified phone required" on public.family_circle_members
  as restrictive for all to authenticated
  using (public.smriti_phone_is_verified())
  with check (public.smriti_phone_is_verified());
create policy "verified phone required" on public.family_circle_invites
  as restrictive for all to authenticated
  using (public.smriti_phone_is_verified())
  with check (public.smriti_phone_is_verified());
create policy "verified phone required" on public.family_shared_items
  as restrictive for all to authenticated
  using (public.smriti_phone_is_verified())
  with check (public.smriti_phone_is_verified());

create policy "verified phone required for Smriti media" on storage.objects
  as restrictive for all to authenticated
  using (
    bucket_id not in ('smriti-photos', 'smriti-avatars', 'smriti-family')
    or public.smriti_phone_is_verified()
  )
  with check (
    bucket_id not in ('smriti-photos', 'smriti-avatars', 'smriti-family')
    or public.smriti_phone_is_verified()
  );

-- SECURITY DEFINER Circle RPCs bypass table RLS, so apply the same gate there.
create or replace function public.create_family_circle(circle_name text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare new_circle uuid;
begin
  perform public.smriti_require_verified_phone();
  if char_length(trim(circle_name)) not between 1 and 100 then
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
  perform public.smriti_require_verified_phone();
  if invite_secret !~ '^[2-9A-HJ-NP-Z]{12}$' then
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
  perform public.smriti_require_verified_phone();
  if invite_secret !~ '^[2-9A-HJ-NP-Z]{12}$' then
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
  perform public.smriti_require_verified_phone();
  delete from public.family_circle_members
  where circle_id = circle_to_leave and user_id = auth.uid() and role = 'member';
  if not found then raise exception 'Circle owner cannot leave'; end if;
end;
$$;

create or replace function public.delete_family_circle(circle_to_delete uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public.smriti_require_verified_phone();
  delete from public.family_circles
  where id = circle_to_delete and owner_id = auth.uid();
  if not found then raise exception 'Only circle owners can delete it'; end if;
end;
$$;
