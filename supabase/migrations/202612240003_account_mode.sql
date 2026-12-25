-- Persist the account interface selected during first-run sign-up.
alter table public.profiles
  add column if not exists account_mode text not null default 'regular'
  check (account_mode in ('regular', 'caregiver'));
