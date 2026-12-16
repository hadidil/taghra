create table public.price_sources (
  id text primary key check (id ~ '^[a-z0-9][a-z0-9_-]{0,79}$'),
  name text not null check (length(btrim(name)) between 1 and 160),
  kind text not null check (kind in ('user_entered', 'retailer', 'official')),
  active boolean not null default false,
  check ((id = 'user_entered') = (kind = 'user_entered'))
);

insert into public.price_sources (id, name, kind, active)
values ('user_entered', 'User entered', 'user_entered', true);

create table public.price_observations (
  id uuid primary key default gen_random_uuid(),
  household_id uuid references public.households(id) on delete cascade,
  submitted_by uuid default auth.uid() references auth.users(id) on delete set null,
  source_id text not null default 'user_entered' references public.price_sources(id),
  variant_id text not null,
  base_unit text not null,
  sale_kind text not null,
  -- A sealed observation quotes the cost of one whole pack. Its contents can be unknown.
  quoted_quantity integer check (quoted_quantity > 0),
  price_centimes bigint not null check (price_centimes between 1 and 1000000000),
  city text not null check (length(btrim(city)) between 1 and 120),
  store text check (length(btrim(store)) between 1 and 160),
  observed_on date not null
    check (observed_on between date '2000-01-01' and (now() at time zone 'Africa/Casablanca')::date),
  verification text not null default 'unverified'
    check (verification in ('unverified', 'verified', 'rejected')),
  confidence text not null default 'unknown' check (confidence in ('unknown', 'low', 'medium', 'high')),
  verified_by uuid references auth.users(id) on delete set null,
  verified_at timestamptz,
  public_evidence boolean not null default false,
  created_at timestamptz not null default now(),
  foreign key (variant_id, base_unit, sale_kind)
    references public.product_variants(id, base_unit, sale_kind),
  check (sale_kind = 'sealed' or quoted_quantity is not null),
  check (verification <> 'verified' or (verified_at is not null and verified_at <= now())),
  check (public_evidence = (household_id is null)),
  check (not public_evidence or (
    verification = 'verified' and submitted_by is null and store is not null
      and source_id <> 'user_entered'
  )),
  check (source_id <> 'user_entered' or
    (verification <> 'verified' and confidence <> 'high'))
);

create index price_observations_household_idx
  on public.price_observations(household_id, variant_id, observed_on desc);
create index price_observations_public_idx
  on public.price_observations(variant_id, city, observed_on desc) where public_evidence;
alter table public.price_sources enable row level security;
alter table public.price_observations enable row level security;
revoke all on public.price_sources, public.price_observations from public, anon, authenticated;
grant select on public.price_sources to anon, authenticated;
grant select, insert, update, delete on public.price_sources, public.price_observations to service_role;
-- Column grants keep internal actor IDs out of the public evidence projection.
grant select (
  id, household_id, source_id, variant_id, base_unit, sale_kind, quoted_quantity,
  price_centimes, city, store, observed_on, verification, confidence, public_evidence
) on public.price_observations to anon, authenticated;
grant insert (
  household_id, variant_id, base_unit, sale_kind, quoted_quantity, price_centimes, city, store, observed_on
) on public.price_observations to authenticated;
create policy active_price_sources on public.price_sources for select to anon, authenticated
  using (active);
create policy verified_public_prices on public.price_observations for select to anon, authenticated
  using (public_evidence and verification = 'verified');
create policy household_prices on public.price_observations for select to authenticated
  using (public.is_household_member(household_id));
create policy household_price_submission on public.price_observations for insert to authenticated
  with check (
    public.is_household_member(household_id)
    and submitted_by = (select auth.uid())
    and source_id = 'user_entered'
    and not public_evidence and verification = 'unverified' and confidence = 'unknown'
  );

create function public.check_price_pack()
returns trigger language plpgsql set search_path = '' as $$
declare
  catalog_pack integer;
begin
  select pack_quantity into catalog_pack from public.product_variants
    where id = new.variant_id;
  if not found then
    raise exception 'Price variant unavailable' using errcode = '23503';
  end if;
  if new.sale_kind = 'sealed' and catalog_pack is not null
    and new.quoted_quantity is distinct from catalog_pack then
    raise exception 'Quoted pack quantity must match this variant' using errcode = '23514';
  end if;
  return new;
end;
$$;
revoke all on function public.check_price_pack() from public, anon, authenticated;
create trigger check_price_pack before insert or update of variant_id, sale_kind, quoted_quantity
  on public.price_observations for each row execute function public.check_price_pack();

create table public.consent_events (
  id uuid primary key default gen_random_uuid(),
  subject_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  purpose text not null check (purpose in ('guest_import', 'household_sharing')),
  policy_version text not null check (policy_version ~ '^[a-zA-Z0-9_.-]{1,40}$'),
  granted boolean not null,
  created_at timestamptz not null default now()
);

create table public.privacy_requests (
  id uuid primary key default gen_random_uuid(),
  subject_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  request_kind text not null check (request_kind in ('export', 'delete')),
  status text not null default 'queued'
    check (status in ('queued', 'in_progress', 'completed', 'declined')),
  created_at timestamptz not null default now()
);

create table public.audit_events (
  id uuid primary key default gen_random_uuid(),
  household_id uuid references public.households(id) on delete cascade,
  subject_id uuid references auth.users(id) on delete set null,
  event_kind text not null check (event_kind in (
    'privacy_export_requested', 'privacy_delete_requested',
    'privacy_export_completed', 'privacy_delete_completed',
    'consent_granted', 'consent_withdrawn', 'membership_changed', 'price_reviewed'
  )),
  created_at timestamptz not null default now(),
  check (household_id is null or event_kind in ('membership_changed', 'price_reviewed'))
);

create index consent_events_subject_idx on public.consent_events(subject_id, created_at desc);
create index privacy_requests_subject_idx on public.privacy_requests(subject_id, created_at desc);
create unique index privacy_request_in_progress_idx
  on public.privacy_requests(subject_id, request_kind) where status in ('queued', 'in_progress');
create index audit_events_subject_idx on public.audit_events(subject_id, created_at desc);
create index audit_events_household_idx on public.audit_events(household_id, created_at desc);

alter table public.consent_events enable row level security;
alter table public.privacy_requests enable row level security;
alter table public.audit_events enable row level security;
revoke all on public.consent_events, public.privacy_requests, public.audit_events
  from public, anon, authenticated, service_role;
grant select on public.consent_events, public.privacy_requests, public.audit_events to authenticated;
grant insert (purpose, policy_version, granted) on public.consent_events to authenticated;
grant insert (request_kind) on public.privacy_requests to authenticated;
grant select on public.consent_events to service_role;
grant select on public.privacy_requests to service_role;
grant update (status) on public.privacy_requests to service_role;
grant select, insert on public.audit_events to service_role;

create policy own_consent on public.consent_events for select to authenticated
  using ((select public.has_account_session()) and subject_id = (select auth.uid()));
create policy append_own_consent on public.consent_events for insert to authenticated
  with check ((select public.has_account_session()) and subject_id = (select auth.uid()));
create policy own_privacy_requests on public.privacy_requests for select to authenticated
  using ((select public.has_account_session()) and subject_id = (select auth.uid()));
create policy queue_own_privacy_request on public.privacy_requests for insert to authenticated
  with check ((select public.has_account_session()) and subject_id = (select auth.uid()) and status = 'queued');
create policy view_audit_events on public.audit_events for select to authenticated using (
  ((select public.has_account_session()) and subject_id = (select auth.uid()))
  or public.is_household_owner(household_id)
);

create function public.audit_privacy_submission()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_table_name = 'privacy_requests' then
    insert into public.audit_events(subject_id, event_kind)
      values (new.subject_id, 'privacy_' || new.request_kind || '_requested');
  else
    insert into public.audit_events(subject_id, event_kind)
      values (new.subject_id, case when new.granted then 'consent_granted' else 'consent_withdrawn' end);
  end if;
  return new;
end;
$$;
revoke all on function public.audit_privacy_submission() from public, anon, authenticated, service_role;
create trigger audit_privacy_request after insert on public.privacy_requests
  for each row execute function public.audit_privacy_submission();
create trigger audit_consent_change after insert on public.consent_events
  for each row execute function public.audit_privacy_submission();
