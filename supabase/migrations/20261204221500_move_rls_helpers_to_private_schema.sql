-- Las funciones auxiliares que solo usan las políticas RLS y otras funciones
-- se mueven a un esquema "private" que la API REST no expone.
-- (Corrige 7 avisos "Signed-In Users Can Execute SECURITY DEFINER Function" del Security Advisor.)
create schema if not exists private;
revoke all on schema private from public, anon;
grant usage on schema private to authenticated, service_role;

-- 1) Reescribir las funciones que llaman a las auxiliares con "public." delante.
do $$
declare
  r record;
  def text;
begin
  for r in
    select p.oid
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.prosrc ~ 'public\.(is_edition_member|has_edition_role|edition_is_active|storage_can_delete_document|storage_can_read_edition|storage_can_upload_edition|storage_object_exists)\s*\('
      and p.proname not in ('is_edition_member','has_edition_role','edition_is_active',
                            'storage_can_delete_document','storage_can_read_edition',
                            'storage_can_upload_edition','storage_object_exists')
  loop
    def := pg_get_functiondef(r.oid);
    def := regexp_replace(
      def,
      'public\.(is_edition_member|has_edition_role|edition_is_active|storage_can_delete_document|storage_can_read_edition|storage_can_upload_edition|storage_object_exists)(\s*\()',
      'private.\1\2',
      'g');
    execute def;
  end loop;
end $$;

-- 2) Mover las auxiliares (las políticas RLS las siguen encontrando porque se referencian por OID).
alter function public.is_edition_member(uuid) set schema private;
alter function public.has_edition_role(uuid, public.edition_role[]) set schema private;
alter function public.edition_is_active(uuid) set schema private;
alter function public.storage_can_delete_document(text, text) set schema private;
alter function public.storage_can_read_edition(text) set schema private;
alter function public.storage_can_upload_edition(text) set schema private;
alter function public.storage_object_exists(text) set schema private;
