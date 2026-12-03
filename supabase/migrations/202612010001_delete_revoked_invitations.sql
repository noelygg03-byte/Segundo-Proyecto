create or replace function public.delete_revoked_edition_invitation(
  p_invitation_id uuid
)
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
  where i.id = p_invitation_id
    and i.used_at is null
    and i.revoked_at is not null;

  if not found then
    raise exception 'Solo se pueden borrar invitaciones revocadas y no utilizadas'
      using errcode = '22023';
  end if;

  if not public.has_edition_role(v_edition_id, array['owner']::public.edition_role[]) then
    raise exception 'Solo el propietario puede borrar invitaciones' using errcode = '42501';
  end if;
  if not public.edition_is_active(v_edition_id) then
    raise exception 'No se pueden modificar invitaciones en una edicion archivada'
      using errcode = '55000';
  end if;

  delete from public.edition_invitations where id = p_invitation_id;
end;
$$;

revoke all on function public.delete_revoked_edition_invitation(uuid) from public, anon;
grant execute on function public.delete_revoked_edition_invitation(uuid) to authenticated;
