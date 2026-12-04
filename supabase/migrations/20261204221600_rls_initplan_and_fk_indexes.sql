-- Performance Advisor: auth.uid() envuelto en (select ...) para que se evalúe una vez
-- por consulta y no por fila, e índices para las claves foráneas sin índice.
alter policy profiles_update_self on public.profiles
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

alter policy activities_insert_editor on public.activities
  with check ((created_by = (select auth.uid()))
    and private.edition_is_active(edition_id)
    and private.has_edition_role(edition_id, array['owner'::public.edition_role, 'editor'::public.edition_role]));

alter policy activities_update_author_or_owner on public.activities
  using (private.edition_is_active(edition_id)
    and (private.has_edition_role(edition_id, array['owner'::public.edition_role])
      or ((created_by = (select auth.uid())) and private.has_edition_role(edition_id, array['editor'::public.edition_role]))))
  with check (private.edition_is_active(edition_id)
    and (private.has_edition_role(edition_id, array['owner'::public.edition_role])
      or ((created_by = (select auth.uid())) and private.has_edition_role(edition_id, array['editor'::public.edition_role]))));

alter policy activities_delete_author_or_owner on public.activities
  using (private.edition_is_active(edition_id)
    and (private.has_edition_role(edition_id, array['owner'::public.edition_role])
      or ((created_by = (select auth.uid())) and private.has_edition_role(edition_id, array['editor'::public.edition_role]))));

alter policy documents_insert_editor on public.edition_documents
  with check ((created_by = (select auth.uid()))
    and (storage_path like (edition_id::text || '/' || (select auth.uid())::text || '/' || id::text || '/%'))
    and private.edition_is_active(edition_id)
    and private.has_edition_role(edition_id, array['owner'::public.edition_role, 'editor'::public.edition_role]));

alter policy documents_update_author_or_owner on public.edition_documents
  using (private.edition_is_active(edition_id)
    and (private.has_edition_role(edition_id, array['owner'::public.edition_role])
      or ((created_by = (select auth.uid())) and private.has_edition_role(edition_id, array['editor'::public.edition_role]))))
  with check (private.edition_is_active(edition_id)
    and (private.has_edition_role(edition_id, array['owner'::public.edition_role])
      or ((created_by = (select auth.uid())) and private.has_edition_role(edition_id, array['editor'::public.edition_role]))));

alter policy documents_delete_author_or_owner on public.edition_documents
  using (private.edition_is_active(edition_id)
    and (private.has_edition_role(edition_id, array['owner'::public.edition_role])
      or ((created_by = (select auth.uid())) and private.has_edition_role(edition_id, array['editor'::public.edition_role]))));

alter policy contributions_select_edition_member on public.edition_contributions
  using (exists (select 1 from public.edition_members m
                 where m.edition_id = edition_contributions.edition_id
                   and m.user_id = (select auth.uid())));

create index if not exists activities_created_by_idx on public.activities (created_by);
create index if not exists edition_documents_created_by_idx on public.edition_documents (created_by);
create index if not exists edition_invitations_accepted_by_idx on public.edition_invitations (accepted_by);
create index if not exists edition_invitations_invited_by_idx on public.edition_invitations (invited_by);
create index if not exists edition_members_user_id_idx on public.edition_members (user_id);
create index if not exists expense_splits_expense_edition_idx on public.expense_splits (expense_id, edition_id);
create index if not exists expenses_created_by_idx on public.expenses (created_by);
create index if not exists expenses_paid_by_idx on public.expenses (paid_by);
create index if not exists expenses_edition_paid_by_idx on public.expenses (edition_id, paid_by);
