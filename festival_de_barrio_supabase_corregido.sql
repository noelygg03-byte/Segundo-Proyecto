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
    'official_event',
    'music',
    'equestrian',
    'stalls',
    'gastronomy',
    'attractions',
    'special_day',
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

create or replace function public.archive_festival_edition(p_edition_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'Se requiere una sesion activa' using errcode = '28000';
  end if;
  if not public.has_edition_role(
    p_edition_id,
    array['owner']::public.edition_role[]
  ) then
    raise exception 'Solo el propietario puede archivar la edicion' using errcode = '42501';
  end if;

  update public.festival_editions
  set archived_at = now()
  where id = p_edition_id
    and archived_at is null;

  if not found then
    raise exception 'La edicion no existe o ya esta archivada' using errcode = '55000';
  end if;
end;
$$;

create or replace function public.reactivate_festival_edition(p_edition_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'Se requiere una sesion activa' using errcode = '28000';
  end if;
  if not public.has_edition_role(
    p_edition_id,
    array['owner']::public.edition_role[]
  ) then
    raise exception 'Solo el propietario puede reactivar la edicion' using errcode = '42501';
  end if;

  update public.festival_editions
  set archived_at = null
  where id = p_edition_id
    and archived_at is not null;

  if not found then
    raise exception 'La edicion no existe o ya esta activa' using errcode = '55000';
  end if;
end;
$$;

create or replace function public.create_festival_edition(
  p_title text,
  p_venue text,
  p_start_date date,
  p_end_date date,
  p_description text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_edition_id uuid;
begin
  if auth.uid() is null then
    raise exception 'Se requiere una sesion activa' using errcode = '28000';
  end if;

  insert into public.festival_editions (title, venue, start_date, end_date, description)
  values (btrim(p_title), btrim(p_venue), p_start_date, p_end_date, nullif(btrim(p_description), ''))
  returning id into v_edition_id;

  insert into public.edition_members (edition_id, user_id, role)
  values (v_edition_id, auth.uid(), 'owner');

  return v_edition_id;
end;
$$;

create or replace function public.create_edition_invitation(
  p_edition_id uuid,
  p_email text,
  p_role public.edition_role,
  p_token text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_invitation_id uuid;
  v_email text := lower(btrim(p_email));
begin
  if auth.uid() is null then
    raise exception 'Se requiere una sesion activa' using errcode = '28000';
  end if;
  if not public.has_edition_role(p_edition_id, array['owner']::public.edition_role[]) then
    raise exception 'Solo el propietario puede invitar miembros' using errcode = '42501';
  end if;
  if not public.edition_is_active(p_edition_id) then
    raise exception 'No se pueden crear invitaciones en una edicion archivada'
      using errcode = '55000';
  end if;
  if p_role not in ('editor', 'reader') then
    raise exception 'El rol de invitacion debe ser editor o reader' using errcode = '22023';
  end if;
  if p_token is null or length(p_token) < 24 then
    raise exception 'El token debe ser aleatorio y tener al menos 24 caracteres'
      using errcode = '22023';
  end if;
  if v_email = '' or position('@' in v_email) < 2 then
    raise exception 'El correo no es valido' using errcode = '22023';
  end if;
  if exists (
    select 1
    from auth.users u
    join public.edition_members m on m.user_id = u.id
    where m.edition_id = p_edition_id
      and lower(u.email) = v_email
  ) then
    raise exception 'La cuenta ya pertenece a esta edicion' using errcode = '23505';
  end if;

  insert into public.edition_invitations (
    edition_id, email, role, token_hash, invited_by
  )
  values (
    p_edition_id,
    v_email,
    p_role,
    encode(extensions.digest(convert_to(p_token, 'UTF8'), 'sha256'), 'hex'),
    auth.uid()
  )
  returning id into v_invitation_id;

  return v_invitation_id;
end;
$$;

create or replace function public.accept_edition_invitation(p_token text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_invitation public.edition_invitations%rowtype;
  v_email text;
begin
  if auth.uid() is null then
    raise exception 'Se requiere una sesion activa' using errcode = '28000';
  end if;
  if p_token is null or p_token = '' then
    raise exception 'El codigo de invitacion no es valido' using errcode = '22023';
  end if;

  select lower(u.email) into v_email
  from auth.users u
  where u.id = auth.uid();

  select i.* into v_invitation
  from public.edition_invitations i
  where i.token_hash =
    encode(extensions.digest(convert_to(p_token, 'UTF8'), 'sha256'), 'hex')
  for update;

  if not found then
    raise exception 'Invitacion no encontrada' using errcode = 'P0002';
  end if;

  if v_invitation.used_at is not null then
    if v_invitation.accepted_by = auth.uid()
       and exists (
         select 1 from public.edition_members m
         where m.edition_id = v_invitation.edition_id
           and m.user_id = auth.uid()
       ) then
      return v_invitation.edition_id;
    end if;
    raise exception 'La invitacion ya fue utilizada' using errcode = '55000';
  end if;
  if v_invitation.revoked_at is not null then
    raise exception 'La invitacion fue revocada' using errcode = '55000';
  end if;
  if v_invitation.expires_at <= now() then
    raise exception 'La invitacion ha caducado' using errcode = '22023';
  end if;
  if v_email is null or v_email <> v_invitation.email then
    raise exception 'La invitacion pertenece a otra cuenta' using errcode = '42501';
  end if;
  if not public.edition_is_active(v_invitation.edition_id) then
    raise exception 'No se puede aceptar una invitacion de una edicion archivada'
      using errcode = '55000';
  end if;

  insert into public.edition_members (edition_id, user_id, role)
  values (v_invitation.edition_id, auth.uid(), v_invitation.role)
  on conflict (edition_id, user_id) do nothing;

  update public.edition_invitations
  set used_at = now(), accepted_by = auth.uid()
  where id = v_invitation.id;

  return v_invitation.edition_id;
end;
$$;

create or replace function public.revoke_edition_invitation(p_invitation_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_edition_id uuid;
begin
  select i.edition_id into v_edition_id
  from public.edition_invitations i
  where i.id = p_invitation_id;
  if not found then
    raise exception 'Invitacion no encontrada' using errcode = 'P0002';
  end if;
  if not public.has_edition_role(v_edition_id, array['owner']::public.edition_role[]) then
    raise exception 'Solo el propietario puede revocar invitaciones' using errcode = '42501';
  end if;
  if not public.edition_is_active(v_edition_id) then
    raise exception 'No se pueden modificar invitaciones en una edicion archivada'
      using errcode = '55000';
  end if;

  update public.edition_invitations
  set revoked_at = now()
  where id = p_invitation_id
    and used_at is null
    and revoked_at is null;
end;
$$;

create or replace function public.change_edition_member_role(
  p_edition_id uuid,
  p_user_id uuid,
  p_role public.edition_role
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.has_edition_role(p_edition_id, array['owner']::public.edition_role[]) then
    raise exception 'Solo el propietario puede cambiar roles' using errcode = '42501';
  end if;
  if not public.edition_is_active(p_edition_id) then
    raise exception 'No se pueden cambiar roles en una edicion archivada'
      using errcode = '55000';
  end if;
  if p_role not in ('editor', 'reader') then
    raise exception 'El rol debe ser editor o reader' using errcode = '22023';
  end if;

  update public.edition_members
  set role = p_role
  where edition_id = p_edition_id
    and user_id = p_user_id
    and role <> 'owner';
  if not found then
    raise exception 'Miembro no encontrado o no modificable' using errcode = 'P0002';
  end if;
end;
$$;

create or replace function public.save_edition_expense(
  p_edition_id uuid,
  p_title text,
  p_amount_cents bigint,
  p_expense_date date,
  p_category text,
  p_paid_by uuid,
  p_splits jsonb,
  p_expense_id uuid default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_expense_id uuid;
  v_start date;
  v_end date;
  v_creator uuid;
  v_role public.edition_role;
  v_count integer;
  v_distinct_count integer;
  v_split_total numeric;
begin
  if auth.uid() is null then
    raise exception 'Se requiere una sesion activa' using errcode = '28000';
  end if;
  if not public.edition_is_active(p_edition_id) then
    raise exception 'No se pueden modificar gastos de una edicion archivada'
      using errcode = '55000';
  end if;
  select m.role into v_role
  from public.edition_members m
  where m.edition_id = p_edition_id and m.user_id = auth.uid();
  if v_role is null or v_role not in ('owner', 'editor') then
    raise exception 'No tienes permiso para registrar gastos' using errcode = '42501';
  end if;
  if p_splits is null or jsonb_typeof(p_splits) <> 'array'
     or jsonb_array_length(p_splits) < 1 then
    raise exception 'El reparto debe incluir al menos un miembro' using errcode = '22023';
  end if;
  if p_amount_cents is null or p_amount_cents <= 0 then
    raise exception 'El importe debe ser positivo' using errcode = '22023';
  end if;

  select e.start_date, e.end_date into v_start, v_end
  from public.festival_editions e
  where e.id = p_edition_id;
  if p_expense_date < v_start or p_expense_date > v_end then
    raise exception 'La fecha del gasto debe estar dentro de la edicion'
      using errcode = '22023';
  end if;
  if not exists (
    select 1 from public.edition_members m
    where m.edition_id = p_edition_id and m.user_id = p_paid_by
  ) then
    raise exception 'La persona pagadora debe pertenecer a la edicion'
      using errcode = '23503';
  end if;

  -- Validar primero el formato para evitar errores de casteo inesperados.
  if exists (
    select 1
    from jsonb_array_elements(p_splits) as s(item)
    where coalesce(item ->> 'user_id', '') = ''
       or coalesce(item ->> 'user_id', '') !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
       or coalesce(item ->> 'amount_cents', '') !~ '^[0-9]+$'
       or (item ->> 'amount_cents')::bigint <= 0
  ) then
    raise exception 'Cada reparto requiere un miembro y un importe positivo en centimos'
      using errcode = '22023';
  end if;

  select count(*), count(distinct (item ->> 'user_id')),
         coalesce(sum((item ->> 'amount_cents')::numeric), 0)
    into v_count, v_distinct_count, v_split_total
  from jsonb_array_elements(p_splits) as s(item);

  if v_count <> v_distinct_count then
    raise exception 'Un miembro no puede repetirse en el reparto' using errcode = '23505';
  end if;
  if v_split_total <> p_amount_cents then
    raise exception 'La suma del reparto debe coincidir con el importe del gasto'
      using errcode = '22023';
  end if;

  if exists (
    select 1
    from jsonb_array_elements(p_splits) as s(item)
    left join public.edition_members m
      on m.edition_id = p_edition_id
     and m.user_id = (item ->> 'user_id')::uuid
    where m.user_id is null
  ) then
    raise exception 'Todos los participantes deben pertenecer a la edicion'
      using errcode = '23503';
  end if;

  if p_expense_id is null then
    insert into public.expenses (
      edition_id, created_by, paid_by, title, amount_cents, expense_date, category
    )
    values (
      p_edition_id, auth.uid(), p_paid_by, btrim(p_title), p_amount_cents,
      p_expense_date, p_category
    )
    returning id into v_expense_id;
  else
    select e.created_by into v_creator
    from public.expenses e
    where e.id = p_expense_id
      and e.edition_id = p_edition_id
    for update;
    if not found then
      raise exception 'Gasto no encontrado' using errcode = 'P0002';
    end if;
    if v_role <> 'owner' and v_creator <> auth.uid() then
      raise exception 'Solo puedes modificar tus propios gastos' using errcode = '42501';
    end if;

    update public.expenses
    set paid_by = p_paid_by,
        title = btrim(p_title),
        amount_cents = p_amount_cents,
        expense_date = p_expense_date,
        category = p_category
    where id = p_expense_id;
    delete from public.expense_splits where expense_id = p_expense_id;
    v_expense_id := p_expense_id;
  end if;

  insert into public.expense_splits (
    expense_id, edition_id, user_id, amount_cents, selection_order
  )
  select v_expense_id, p_edition_id, (s.item ->> 'user_id')::uuid,
         (s.item ->> 'amount_cents')::bigint, s.ordinality::integer
  from jsonb_array_elements(p_splits) with ordinality as s(item, ordinality);

  return v_expense_id;
end;
$$;

create or replace function public.calculate_equal_splits(
  p_amount_cents bigint,
  p_user_ids uuid[]
)
returns jsonb
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_count integer;
begin
  if p_amount_cents is null or p_amount_cents <= 0
     or p_user_ids is null or cardinality(p_user_ids) = 0 then
    raise exception 'El importe y la lista de participantes deben ser positivos'
      using errcode = '22023';
  end if;

  v_count := cardinality(p_user_ids);
  if array_position(p_user_ids, null) is not null
     or (
       select count(distinct x.user_id)
       from unnest(p_user_ids) as x(user_id)
     ) <> v_count then
    raise exception 'La lista de participantes no puede contener valores repetidos o vacios'
      using errcode = '22023';
  end if;
  if p_amount_cents < v_count then
    raise exception 'El importe no permite asignar al menos un centimo a cada participante'
      using errcode = '22023';
  end if;

  return (
    select jsonb_agg(
      jsonb_build_object(
        'user_id', u.user_id,
        'amount_cents',
        (p_amount_cents / v_count) +
          case when u.selection_order <= (p_amount_cents % v_count)
            then 1 else 0 end
      )
      order by u.selection_order
    )
    from unnest(p_user_ids) with ordinality as u(user_id, selection_order)
  );
end;
$$;

create or replace function public.delete_edition_expense(
  p_edition_id uuid,
  p_expense_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_role public.edition_role;
  v_creator uuid;
begin
  if not public.edition_is_active(p_edition_id) then
    raise exception 'No se pueden modificar gastos de una edicion archivada'
      using errcode = '55000';
  end if;
  select m.role into v_role
  from public.edition_members m
  where m.edition_id = p_edition_id and m.user_id = auth.uid();
  if v_role is null or v_role not in ('owner', 'editor') then
    raise exception 'No tienes permiso para eliminar gastos' using errcode = '42501';
  end if;
  select e.created_by into v_creator
  from public.expenses e
  where e.id = p_expense_id and e.edition_id = p_edition_id
  for update;
  if not found then
    raise exception 'Gasto no encontrado' using errcode = 'P0002';
  end if;
  if v_role <> 'owner' and v_creator <> auth.uid() then
    raise exception 'Solo puedes eliminar tus propios gastos' using errcode = '42501';
  end if;
  delete from public.expenses where id = p_expense_id;
end;
$$;

create or replace function public.storage_can_read_edition(p_edition_text text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.edition_members m
    where m.edition_id::text = p_edition_text
      and m.user_id = auth.uid()
  );
$$;

create or replace function public.storage_can_upload_edition(p_edition_text text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.edition_members m
    join public.festival_editions e on e.id = m.edition_id
    where m.edition_id::text = p_edition_text
      and m.user_id = auth.uid()
      and m.role in ('owner', 'editor')
      and e.archived_at is null
  );
$$;

create or replace function public.storage_can_delete_document(
  p_edition_text text,
  p_uploader_text text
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
    join public.festival_editions e on e.id = m.edition_id
    where m.edition_id::text = p_edition_text
      and m.user_id = auth.uid()
      and e.archived_at is null
      and (
        m.role = 'owner'
        or (m.role = 'editor' and p_uploader_text = auth.uid()::text)
      )
  );
$$;

create or replace function public.storage_object_exists(p_path text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from storage.objects o
    where o.bucket_id = 'festival-documents'
      and o.name = p_path
  );
$$;

create or replace function public.validate_edition_document()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'UPDATE' and (
    new.id is distinct from old.id
    or new.edition_id is distinct from old.edition_id
    or new.created_by is distinct from old.created_by
    or new.storage_path is distinct from old.storage_path
    or new.mime_type is distinct from old.mime_type
    or new.size_bytes is distinct from old.size_bytes
  ) then
    raise exception 'Solo se puede cambiar el titulo del documento' using errcode = '22023';
  end if;

  if not public.storage_object_exists(new.storage_path) then
    raise exception 'El archivo debe subirse antes de registrar sus metadatos'
      using errcode = '23503';
  end if;
  return new;
end;
$$;

drop trigger if exists edition_documents_validate on public.edition_documents;
create trigger edition_documents_validate
before insert or update on public.edition_documents
for each row execute function public.validate_edition_document();

alter table public.profiles enable row level security;
alter table public.festival_editions enable row level security;
alter table public.edition_members enable row level security;
alter table public.edition_invitations enable row level security;
alter table public.activities enable row level security;
alter table public.expenses enable row level security;
alter table public.expense_splits enable row level security;
alter table public.edition_documents enable row level security;

drop policy if exists profiles_select_authenticated on public.profiles;
create policy profiles_select_authenticated on public.profiles
for select to authenticated using (true);

drop policy if exists profiles_update_self on public.profiles;
create policy profiles_update_self on public.profiles
for update to authenticated
using (id = auth.uid())
with check (id = auth.uid());

drop policy if exists editions_select_member on public.festival_editions;
create policy editions_select_member on public.festival_editions
for select to authenticated using (public.is_edition_member(id));

drop policy if exists editions_update_owner on public.festival_editions;
create policy editions_update_owner on public.festival_editions
for update to authenticated
using (
  public.edition_is_active(id)
  and public.has_edition_role(id, array['owner']::public.edition_role[])
)
with check (
  public.edition_is_active(id)
  and archived_at is null
  and public.has_edition_role(id, array['owner']::public.edition_role[])
);

drop policy if exists members_select_member on public.edition_members;
create policy members_select_member on public.edition_members
for select to authenticated using (public.is_edition_member(edition_id));

drop policy if exists invitations_select_owner on public.edition_invitations;
create policy invitations_select_owner on public.edition_invitations
for select to authenticated
using (public.has_edition_role(edition_id, array['owner']::public.edition_role[]));

drop policy if exists activities_select_member on public.activities;
create policy activities_select_member on public.activities
for select to authenticated using (public.is_edition_member(edition_id));

drop policy if exists activities_insert_editor on public.activities;
create policy activities_insert_editor on public.activities
for insert to authenticated
with check (
  created_by = auth.uid()
  and public.edition_is_active(edition_id)
  and public.has_edition_role(edition_id, array['owner', 'editor']::public.edition_role[])
);

drop policy if exists activities_update_author_or_owner on public.activities;
create policy activities_update_author_or_owner on public.activities
for update to authenticated
using (
  public.edition_is_active(edition_id)
  and (
    public.has_edition_role(edition_id, array['owner']::public.edition_role[])
    or (
      created_by = auth.uid()
      and public.has_edition_role(edition_id, array['editor']::public.edition_role[])
    )
  )
)
with check (
  public.edition_is_active(edition_id)
  and (
    public.has_edition_role(edition_id, array['owner']::public.edition_role[])
    or (
      created_by = auth.uid()
      and public.has_edition_role(edition_id, array['editor']::public.edition_role[])
    )
  )
);

drop policy if exists activities_delete_author_or_owner on public.activities;
create policy activities_delete_author_or_owner on public.activities
for delete to authenticated
using (
  public.edition_is_active(edition_id)
  and (
    public.has_edition_role(edition_id, array['owner']::public.edition_role[])
    or (
      created_by = auth.uid()
      and public.has_edition_role(edition_id, array['editor']::public.edition_role[])
    )
  )
);

drop policy if exists expenses_select_member on public.expenses;
create policy expenses_select_member on public.expenses
for select to authenticated using (public.is_edition_member(edition_id));

drop policy if exists splits_select_member on public.expense_splits;
create policy splits_select_member on public.expense_splits
for select to authenticated using (public.is_edition_member(edition_id));

drop policy if exists documents_select_member on public.edition_documents;
create policy documents_select_member on public.edition_documents
for select to authenticated using (public.is_edition_member(edition_id));

drop policy if exists documents_insert_editor on public.edition_documents;
create policy documents_insert_editor on public.edition_documents
for insert to authenticated
with check (
  created_by = auth.uid()
  and storage_path like edition_id::text || '/' || auth.uid()::text || '/' || id::text || '/%'
  and public.edition_is_active(edition_id)
  and public.has_edition_role(edition_id, array['owner', 'editor']::public.edition_role[])
);

drop policy if exists documents_update_author_or_owner on public.edition_documents;
create policy documents_update_author_or_owner on public.edition_documents
for update to authenticated
using (
  public.edition_is_active(edition_id)
  and (
    public.has_edition_role(edition_id, array['owner']::public.edition_role[])
    or (
      created_by = auth.uid()
      and public.has_edition_role(edition_id, array['editor']::public.edition_role[])
    )
  )
)
with check (
  public.edition_is_active(edition_id)
  and (
    public.has_edition_role(edition_id, array['owner']::public.edition_role[])
    or (
      created_by = auth.uid()
      and public.has_edition_role(edition_id, array['editor']::public.edition_role[])
    )
  )
);

drop policy if exists documents_delete_author_or_owner on public.edition_documents;
create policy documents_delete_author_or_owner on public.edition_documents
for delete to authenticated
using (
  public.edition_is_active(edition_id)
  and (
    public.has_edition_role(edition_id, array['owner']::public.edition_role[])
    or (
      created_by = auth.uid()
      and public.has_edition_role(edition_id, array['editor']::public.edition_role[])
    )
  )
);

grant select, update on public.profiles to authenticated;
grant select, update on public.festival_editions to authenticated;
grant select on public.edition_members, public.edition_invitations to authenticated;
grant select, insert, update, delete on public.activities to authenticated;
grant select on public.expenses, public.expense_splits to authenticated;
grant select, insert, update, delete on public.edition_documents to authenticated;
grant select on public.profiles, public.festival_editions, public.edition_members,
  public.edition_invitations, public.activities, public.expenses,
  public.expense_splits, public.edition_documents to authenticated;

revoke all on function public.handle_new_auth_user() from public, anon, authenticated;
revoke all on function public.set_updated_at() from public, anon, authenticated;
revoke all on function public.validate_activity_edition() from public, anon, authenticated;
revoke all on function public.validate_edition_date_change() from public, anon, authenticated;
revoke all on function public.validate_edition_document() from public, anon, authenticated;

revoke all on function public.is_edition_member(uuid) from public, anon;
revoke all on function public.has_edition_role(uuid, public.edition_role[]) from public, anon;
revoke all on function public.edition_is_active(uuid) from public, anon;
revoke all on function public.storage_can_read_edition(text) from public, anon;
revoke all on function public.storage_can_upload_edition(text) from public, anon;
revoke all on function public.storage_can_delete_document(text, text) from public, anon;
revoke all on function public.storage_object_exists(text) from public, anon;
grant execute on function public.is_edition_member(uuid) to authenticated;
grant execute on function public.has_edition_role(uuid, public.edition_role[]) to authenticated;
grant execute on function public.edition_is_active(uuid) to authenticated;
grant execute on function public.storage_can_read_edition(text) to authenticated;
grant execute on function public.storage_can_upload_edition(text) to authenticated;
grant execute on function public.storage_can_delete_document(text, text) to authenticated;
grant execute on function public.storage_object_exists(text) to authenticated;

revoke all on function public.archive_festival_edition(uuid) from public, anon;
revoke all on function public.reactivate_festival_edition(uuid) from public, anon;
revoke all on function public.create_festival_edition(text, text, date, date, text) from public, anon;
revoke all on function public.create_edition_invitation(uuid, text, public.edition_role, text) from public, anon;
revoke all on function public.accept_edition_invitation(text) from public, anon;
revoke all on function public.revoke_edition_invitation(uuid) from public, anon;
revoke all on function public.change_edition_member_role(uuid, uuid, public.edition_role) from public, anon;
revoke all on function public.save_edition_expense(uuid, text, bigint, date, text, uuid, jsonb, uuid) from public, anon;
revoke all on function public.delete_edition_expense(uuid, uuid) from public, anon;
revoke all on function public.calculate_equal_splits(bigint, uuid[]) from public, anon;
grant execute on function public.archive_festival_edition(uuid) to authenticated;
grant execute on function public.reactivate_festival_edition(uuid) to authenticated;
grant execute on function public.create_festival_edition(text, text, date, date, text) to authenticated;
grant execute on function public.create_edition_invitation(uuid, text, public.edition_role, text) to authenticated;
grant execute on function public.accept_edition_invitation(text) to authenticated;
grant execute on function public.revoke_edition_invitation(uuid) to authenticated;
grant execute on function public.change_edition_member_role(uuid, uuid, public.edition_role) to authenticated;
grant execute on function public.save_edition_expense(uuid, text, bigint, date, text, uuid, jsonb, uuid) to authenticated;
grant execute on function public.delete_edition_expense(uuid, uuid) to authenticated;
grant execute on function public.calculate_equal_splits(bigint, uuid[]) to authenticated;

create or replace view public.edition_balances
with (security_invoker = true)
as
with paid as (
  select e.edition_id, e.paid_by as user_id, sum(e.amount_cents)::bigint as paid_cents
  from public.expenses e
  group by e.edition_id, e.paid_by
),
owed as (
  select s.edition_id, s.user_id, sum(s.amount_cents)::bigint as owed_cents
  from public.expense_splits s
  group by s.edition_id, s.user_id
)
select m.edition_id,
       m.user_id,
       coalesce(p.paid_cents, 0)::bigint as paid_cents,
       coalesce(o.owed_cents, 0)::bigint as owed_cents,
       (coalesce(p.paid_cents, 0) - coalesce(o.owed_cents, 0))::bigint as balance_cents
from public.edition_members m
left join paid p on p.edition_id = m.edition_id and p.user_id = m.user_id
left join owed o on o.edition_id = m.edition_id and o.user_id = m.user_id;

grant select on public.edition_balances to authenticated;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'festival-documents',
  'festival-documents',
  false,
  10485760,
  array['application/pdf', 'image/jpeg', 'image/png']
)
on conflict (id) do update
set public = false,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists festival_documents_select on storage.objects;
create policy festival_documents_select on storage.objects
for select to authenticated
using (
  bucket_id = 'festival-documents'
  and public.storage_can_read_edition((storage.foldername(name))[1])
  and exists (
    select 1 from public.edition_documents d
    where d.storage_path = name
      and d.edition_id::text = (storage.foldername(name))[1]
  )
);

drop policy if exists festival_documents_insert on storage.objects;
create policy festival_documents_insert on storage.objects
for insert to authenticated
with check (
  bucket_id = 'festival-documents'
  and array_length(storage.foldername(name), 1) = 3
  and (storage.foldername(name))[2] = auth.uid()::text
  and (storage.foldername(name))[3] is not null
  and public.storage_can_upload_edition((storage.foldername(name))[1])
);

drop policy if exists festival_documents_delete on storage.objects;
create policy festival_documents_delete on storage.objects
for delete to authenticated
using (
  bucket_id = 'festival-documents'
  and public.storage_can_delete_document(
    (storage.foldername(name))[1],
    (storage.foldername(name))[2]
  )
);

do $$
begin
  if not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'activities'
  ) then
    alter publication supabase_realtime add table public.activities;
  end if;
end;
$$;
