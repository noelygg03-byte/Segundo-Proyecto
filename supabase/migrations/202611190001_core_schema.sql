-- Festival de Barrio: schema and security for Supabase.
-- Run in the Supabase SQL Editor or as a database migration.

create extension if not exists pgcrypto with schema extensions;

do $$
begin
  create type public.edition_role as enum ('owner', 'editor', 'reader');
exception
  when duplicate_object then null;
end;
$$;

do $$
begin
  create type public.activity_category as enum (
    'sound_check',
    'workshop',
    'performance',
    'setup',
    'teardown',
    'meeting',
    'other'
  );
exception
  when duplicate_object then null;
end;
$$;

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  display_name text not null check (length(btrim(display_name)) between 1 and 80),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.festival_editions (
  id uuid primary key default gen_random_uuid(),
  title text not null check (length(btrim(title)) between 1 and 120),
  venue text not null check (length(btrim(venue)) between 1 and 200),
  start_date date not null,
  end_date date not null,
  description text,
  archived_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint festival_editions_valid_dates check (end_date >= start_date)
);

create table public.edition_members (
  edition_id uuid not null references public.festival_editions (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  role public.edition_role not null,
  joined_at timestamptz not null default now(),
  primary key (edition_id, user_id)
);

create table public.edition_invitations (
  id uuid primary key default gen_random_uuid(),
  edition_id uuid not null references public.festival_editions (id) on delete cascade,
  email text not null check (length(btrim(email)) > 3),
  role public.edition_role not null check (role in ('editor', 'reader')),
  token_hash text not null unique,
  invited_by uuid not null references auth.users (id),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default (now() + interval '7 days'),
  used_at timestamptz,
  accepted_by uuid references auth.users (id),
  revoked_at timestamptz,
  constraint edition_invitations_valid_use check (
    (used_at is null and accepted_by is null) or
    (used_at is not null and accepted_by is not null)
  )
);

create index edition_invitations_edition_idx
  on public.edition_invitations (edition_id, created_at desc);

create table public.activities (
  id uuid primary key default gen_random_uuid(),
  edition_id uuid not null references public.festival_editions (id) on delete cascade,
  created_by uuid not null references auth.users (id),
  title text not null check (length(btrim(title)) between 1 and 160),
  activity_date date not null,
  start_time time not null,
  end_time time,
  category public.activity_category not null,
  location text,
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint activities_valid_times check (end_time is null or end_time > start_time)
);

create index activities_agenda_idx
  on public.activities (edition_id, activity_date, start_time);

create table public.expenses (
  id uuid primary key default gen_random_uuid(),
  edition_id uuid not null references public.festival_editions (id) on delete cascade,
  created_by uuid not null references auth.users (id),
  paid_by uuid not null references auth.users (id),
  title text not null check (length(btrim(title)) between 1 and 160),
  amount_cents bigint not null check (amount_cents > 0),
  expense_date date not null,
  category text not null check (
    category in (
      'equipment_rental',
      'posters',
      'decoration',
      'workshop_supplies',
      'vendor',
      'transport',
      'food',
      'other'
    )
  ),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint expenses_id_edition_unique unique (id, edition_id),
  constraint expenses_payer_is_member
    foreign key (edition_id, paid_by)
    references public.edition_members (edition_id, user_id)
);

create index expenses_edition_date_idx
  on public.expenses (edition_id, expense_date desc);

create table public.expense_splits (
  expense_id uuid not null,
  edition_id uuid not null,
  user_id uuid not null,
  amount_cents bigint not null check (amount_cents > 0),
  selection_order integer not null check (selection_order > 0),
  primary key (expense_id, user_id),
  constraint expense_splits_expense_fk
    foreign key (expense_id, edition_id)
    references public.expenses (id, edition_id) on delete cascade,
  constraint expense_splits_member_fk
    foreign key (edition_id, user_id)
    references public.edition_members (edition_id, user_id)
);

create index expense_splits_edition_user_idx
  on public.expense_splits (edition_id, user_id);

create table public.edition_documents (
  id uuid primary key default gen_random_uuid(),
  edition_id uuid not null references public.festival_editions (id) on delete cascade,
  created_by uuid not null references auth.users (id),
  title text not null check (length(btrim(title)) between 1 and 160),
  storage_path text not null unique,
  mime_type text not null check (mime_type in ('application/pdf', 'image/jpeg', 'image/png')),
  size_bytes bigint not null check (size_bytes between 1 and 10485760),
  created_at timestamptz not null default now(),
  constraint edition_documents_path_shape check (
    storage_path = edition_id::text || '/' || created_by::text || '/' || id::text || '/' ||
      split_part(storage_path, '/', 4)
    and array_length(string_to_array(storage_path, '/'), 1) = 4
    and split_part(storage_path, '/', 4) <> ''
  )
);

create index edition_documents_edition_idx
  on public.edition_documents (edition_id, created_at desc);

create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

create or replace function public.handle_new_auth_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_name text;
begin
  v_name := nullif(btrim(new.raw_user_meta_data ->> 'display_name'), '');
  if v_name is null then
    v_name := coalesce(nullif(split_part(new.email, '@', 1), ''), 'Usuario');
  end if;

  insert into public.profiles (id, display_name)
  values (new.id, left(v_name, 80))
  on conflict (id) do update
    set display_name = excluded.display_name, updated_at = now();
  return new;
end;
$$;

drop trigger if exists on_auth_user_created_profile on auth.users;
create trigger on_auth_user_created_profile
after insert on auth.users
for each row execute function public.handle_new_auth_user();

drop trigger if exists profiles_set_updated_at on public.profiles;
create trigger profiles_set_updated_at
before update on public.profiles
for each row execute function public.set_updated_at();

drop trigger if exists festival_editions_set_updated_at on public.festival_editions;
create trigger festival_editions_set_updated_at
before update on public.festival_editions
for each row execute function public.set_updated_at();

drop trigger if exists activities_set_updated_at on public.activities;
create trigger activities_set_updated_at
before update on public.activities
for each row execute function public.set_updated_at();

drop trigger if exists expenses_set_updated_at on public.expenses;
create trigger expenses_set_updated_at
before update on public.expenses
for each row execute function public.set_updated_at();

create or replace function public.is_edition_member(p_edition_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.edition_members m
    where m.edition_id = p_edition_id
      and m.user_id = auth.uid()
  );
$$;

create or replace function public.has_edition_role(
  p_edition_id uuid,
  p_roles public.edition_role[]
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.edition_members m
    where m.edition_id = p_edition_id
      and m.user_id = auth.uid()
      and m.role = any (p_roles)
  );
$$;

create or replace function public.edition_is_active(p_edition_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.festival_editions e
    where e.id = p_edition_id
      and e.archived_at is null
  );
$$;

create or replace function public.validate_activity_edition()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_start date;
  v_end date;
begin
  if tg_op = 'UPDATE' and (
    new.edition_id is distinct from old.edition_id or
    new.created_by is distinct from old.created_by
  ) then
    raise exception 'La edicion y el autor de una actividad no se pueden cambiar'
      using errcode = '22023';
  end if;

  select e.start_date, e.end_date
    into v_start, v_end
  from public.festival_editions e
  where e.id = new.edition_id;

  if not found then
    raise exception 'La edicion no existe' using errcode = '23503';
  end if;

  if new.activity_date < v_start or new.activity_date > v_end then
    raise exception 'La fecha de la actividad debe estar dentro de la edicion'
      using errcode = '22023';
  end if;
  return new;
end;
$$;

drop trigger if exists activities_validate_edition on public.activities;
create trigger activities_validate_edition
before insert or update on public.activities
for each row execute function public.validate_activity_edition();

create or replace function public.validate_edition_date_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.start_date is distinct from old.start_date
     or new.end_date is distinct from old.end_date then
    if exists (
      select 1
      from public.activities a
      where a.edition_id = old.id
        and (a.activity_date < new.start_date or a.activity_date > new.end_date)
    ) then
      raise exception 'El nuevo intervalo dejaria actividades fuera de la edicion'
        using errcode = '22023';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists festival_editions_validate_dates on public.festival_editions;
create trigger festival_editions_validate_dates
before update of start_date, end_date on public.festival_editions
for each row execute function public.validate_edition_date_change();

