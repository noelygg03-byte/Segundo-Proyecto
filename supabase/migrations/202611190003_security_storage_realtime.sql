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
