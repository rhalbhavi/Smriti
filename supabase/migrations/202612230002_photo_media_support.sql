-- Extend the existing private photo library to retain explicitly imported media.
alter table public.photo_assets
  add column if not exists media_type text not null default 'image'
    check (media_type in ('image', 'video')),
  add column if not exists is_favorite boolean not null default false,
  add column if not exists file_size bigint,
  add column if not exists mime_type text;

alter table public.albums
  add column if not exists description text not null default ''
    check (char_length(description) <= 2000),
  add column if not exists cover_photo_id uuid,
  add column if not exists is_favorite boolean not null default false;

alter table public.albums
  drop constraint if exists albums_cover_photo_owner_fk;
alter table public.albums
  add constraint albums_cover_photo_owner_fk
  foreign key (cover_photo_id, owner_id)
  references public.photo_assets(id, owner_id)
  on delete set null (cover_photo_id);

create index if not exists photo_assets_owner_favorites_idx
  on public.photo_assets(owner_id, is_favorite) where is_favorite;

-- Keep this bucket private; existing owner and explicitly shared access policies apply.
update storage.buckets
set allowed_mime_types = array[
  'image/jpeg', 'image/png', 'image/webp', 'image/heic',
  'video/mp4', 'video/quicktime'
], file_size_limit = 209715200
where id = 'smriti-photos';
