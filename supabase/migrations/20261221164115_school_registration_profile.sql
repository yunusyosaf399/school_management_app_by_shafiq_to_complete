alter table public.schools
  add column registration_year text,
  add column logo_base64 text,
  add constraint schools_registration_year_format
    check (registration_year is null or registration_year ~ '^[0-9]{4}-[0-9]{4}$'),
  add constraint schools_logo_size
    check (logo_base64 is null or octet_length(logo_base64) <= 349528);

-- The app has one active school per owner. Prevent duplicate records if
-- registration is retried or completed on two devices at the same time.
create unique index schools_one_active_per_owner
  on public.schools (owner_user_id)
  where owner_user_id is not null and deleted_at is null;
