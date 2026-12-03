alter table public.edition_contributions
  add column expense_id uuid;

alter table public.edition_contributions
  add constraint edition_contributions_expense_fk
  foreign key (expense_id) references public.expenses(id) on delete cascade;

drop index if exists public.edition_contributions_one_pending_idx;

create unique index edition_contributions_one_pending_expense_idx
  on public.edition_contributions (expense_id, user_id)
  where status = 'pending' and expense_id is not null;

create index edition_contributions_expense_user_idx
  on public.edition_contributions (expense_id, user_id, created_at desc);

drop function if exists public.begin_edition_contribution(uuid, uuid);

create or replace function public.begin_edition_contribution(
  p_edition_id uuid,
  p_expense_id uuid,
  p_user_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_contribution public.edition_contributions;
  v_expense public.expenses;
  v_owed bigint;
  v_balance bigint;
  v_paid bigint;
  v_due bigint;
begin
  if p_edition_id is null or p_expense_id is null or p_user_id is null then
    raise exception 'Se requiere una edición, un gasto y una persona';
  end if;

  perform pg_advisory_xact_lock(
    hashtextextended(p_expense_id::text || ':' || p_user_id::text, 0)
  );

  select e.* into v_expense
  from public.expenses e
  join public.festival_editions fe on fe.id = e.edition_id
  where e.id = p_expense_id
    and e.edition_id = p_edition_id
    and fe.archived_at is null;

  if not found then
    raise exception 'El gasto no existe o la edición no está disponible';
  end if;

  if not exists (
    select 1
    from public.edition_members m
    where m.edition_id = p_edition_id and m.user_id = p_user_id
  ) then
    raise exception 'La persona no pertenece a esta edición';
  end if;

  update public.edition_contributions
  set status = 'expired'
  where expense_id = p_expense_id
    and user_id = p_user_id
    and status = 'pending'
    and expires_at <= now();

  select c.* into v_contribution
  from public.edition_contributions c
  where c.expense_id = p_expense_id
    and c.user_id = p_user_id
    and c.status = 'pending'
  for update;

  if found then
    return jsonb_build_object(
      'id', v_contribution.id,
      'amount_cents', v_contribution.amount_cents,
      'status', v_contribution.status,
      'checkout_session_id', v_contribution.checkout_session_id,
      'checkout_url', v_contribution.checkout_url,
      'expires_at', v_contribution.expires_at
    );
  end if;

  select coalesce(s.amount_cents, 0)::bigint into v_owed
  from public.expense_splits s
  where s.expense_id = p_expense_id and s.user_id = p_user_id;
  v_owed := coalesce(v_owed, 0);
  v_balance := case when v_expense.paid_by = p_user_id
                    then v_expense.amount_cents else 0 end - v_owed;

  select coalesce(sum(c.amount_cents), 0)::bigint into v_paid
  from public.edition_contributions c
  where c.expense_id = p_expense_id
    and c.user_id = p_user_id
    and c.status = 'paid';

  v_due := greatest(0::bigint, -v_balance - v_paid);
  if v_due <= 0 then
    raise exception 'No hay una aportación pendiente';
  end if;

  insert into public.edition_contributions (
    edition_id, expense_id, user_id, amount_cents, expires_at
  )
  values (
    p_edition_id, p_expense_id, p_user_id, v_due, now() + interval '1 hour'
  )
  returning * into v_contribution;

  return jsonb_build_object(
    'id', v_contribution.id,
    'amount_cents', v_contribution.amount_cents,
    'status', v_contribution.status,
    'checkout_session_id', v_contribution.checkout_session_id,
    'checkout_url', v_contribution.checkout_url,
    'expires_at', v_contribution.expires_at
  );
end;
$$;

revoke all on function public.begin_edition_contribution(uuid, uuid, uuid)
  from public, anon, authenticated;
grant execute on function public.begin_edition_contribution(uuid, uuid, uuid)
  to service_role;
