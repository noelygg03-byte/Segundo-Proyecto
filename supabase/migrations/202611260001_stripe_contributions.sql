create table public.edition_contributions (
  id uuid primary key default gen_random_uuid(),
  edition_id uuid not null,
  user_id uuid not null,
  amount_cents bigint not null check (amount_cents > 0),
  status text not null default 'pending'
    check (status in ('pending', 'paid', 'failed', 'expired')),
  checkout_session_id text unique,
  checkout_url text,
  payment_intent_id text unique,
  expires_at timestamptz not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  paid_at timestamptz,
  constraint edition_contributions_member_fk
    foreign key (edition_id, user_id)
    references public.edition_members (edition_id, user_id) on delete cascade
);

create unique index edition_contributions_one_pending_idx
  on public.edition_contributions (edition_id, user_id)
  where status = 'pending';

create index edition_contributions_edition_user_idx
  on public.edition_contributions (edition_id, user_id, created_at desc);

create trigger edition_contributions_set_updated_at
before update on public.edition_contributions
for each row execute function public.set_updated_at();

alter table public.edition_contributions enable row level security;

create policy contributions_select_owner_or_self
on public.edition_contributions
for select to authenticated
using (
  user_id = auth.uid()
  or public.has_edition_role(edition_id, array['owner']::public.edition_role[])
);

revoke all on public.edition_contributions from public, anon, authenticated;
grant select on public.edition_contributions to authenticated;
grant all on public.edition_contributions to service_role;

create or replace function public.begin_edition_contribution(
  p_edition_id uuid,
  p_user_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_contribution public.edition_contributions;
  v_balance bigint;
  v_paid bigint;
  v_due bigint;
begin
  if p_edition_id is null or p_user_id is null then
    raise exception 'Se requiere una edición y una persona';
  end if;

  perform pg_advisory_xact_lock(
    hashtextextended(p_edition_id::text || ':' || p_user_id::text, 0)
  );

  if not exists (
    select 1
    from public.edition_members m
    join public.festival_editions e on e.id = m.edition_id
    where m.edition_id = p_edition_id
      and m.user_id = p_user_id
      and e.archived_at is null
  ) then
    raise exception 'La edición no está disponible para esta persona';
  end if;

  update public.edition_contributions
  set status = 'expired'
  where edition_id = p_edition_id
    and user_id = p_user_id
    and status = 'pending'
    and expires_at <= now();

  select c.* into v_contribution
  from public.edition_contributions c
  where c.edition_id = p_edition_id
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

  select b.balance_cents into v_balance
  from public.edition_balances b
  where b.edition_id = p_edition_id
    and b.user_id = p_user_id;

  if not found then
    raise exception 'No se encontró el balance de esta persona';
  end if;

  select coalesce(sum(c.amount_cents), 0)::bigint into v_paid
  from public.edition_contributions c
  where c.edition_id = p_edition_id
    and c.user_id = p_user_id
    and c.status = 'paid';

  v_due := greatest(0::bigint, -v_balance - v_paid);
  if v_due <= 0 then
    raise exception 'No hay una aportación pendiente';
  end if;

  insert into public.edition_contributions (
    edition_id, user_id, amount_cents, expires_at
  )
  values (
    p_edition_id, p_user_id, v_due, now() + interval '1 hour'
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

revoke all on function public.begin_edition_contribution(uuid, uuid)
  from public, anon, authenticated;
grant execute on function public.begin_edition_contribution(uuid, uuid)
  to service_role;
