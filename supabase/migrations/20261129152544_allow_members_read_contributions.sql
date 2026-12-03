drop policy if exists contributions_select_owner_or_self
on public.edition_contributions;

create policy contributions_select_edition_member
on public.edition_contributions
for select to authenticated
using (
  exists (
    select 1
    from public.edition_members m
    where m.edition_id = edition_contributions.edition_id
      and m.user_id = auth.uid()
  )
);
