create or replace function public.delete_archived_festival_edition(
  p_edition_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_archived_at timestamptz;
begin
  if auth.uid() is null then
    raise exception 'Se requiere una sesion activa' using errcode = '28000';
  end if;

  select e.archived_at into v_archived_at
  from public.festival_editions e
  where e.id = p_edition_id
  for update;

  if not found then
    raise exception 'Edicion no encontrada' using errcode = 'P0002';
  end if;

  if not public.has_edition_role(
    p_edition_id,
    array['owner']::public.edition_role[]
  ) then
    raise exception 'Solo el propietario puede eliminar una edicion'
      using errcode = '42501';
  end if;

  if v_archived_at is null then
    raise exception 'Solo se pueden eliminar ediciones archivadas'
      using errcode = '55000';
  end if;

  if exists (
    select 1
    from public.edition_documents d
    where d.edition_id = p_edition_id
  ) then
    raise exception 'Elimina los documentos asociados antes de eliminar la edicion'
      using errcode = '55000';
  end if;

  if exists (
    select 1
    from public.edition_contributions c
    where c.edition_id = p_edition_id
  ) then
    raise exception 'No se puede eliminar una edicion con aportaciones registradas'
      using errcode = '55000';
  end if;

  delete from public.expenses
  where edition_id = p_edition_id;

  delete from public.festival_editions
  where id = p_edition_id;
end;
$$;

revoke all on function public.delete_archived_festival_edition(uuid)
  from public, anon, authenticated;
grant execute on function public.delete_archived_festival_edition(uuid)
  to authenticated;