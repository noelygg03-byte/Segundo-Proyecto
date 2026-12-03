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

