-- This entry point is only for a clean disposable PostgreSQL instance.
\set ON_ERROR_STOP on
\ir bootstrap_postgres.sql
\ir ../migrations/20261107120000_accounts_households.sql

insert into auth.users(id) values ('53000000-0000-4000-8000-000000000009');
update public.profiles set preferred_city = 'Existing city', consent_flags = '{"legacy":true}';
update public.households set name = 'Existing household';
select id as existing_household from public.households \gset

\ir ../migrations/20261118100000_grocery_foundation.sql
\ir ../migrations/20261118101000_price_evidence_and_privacy.sql

select set_config('taghra.existing_household', :'existing_household', false);
do $$
begin
  if not exists (
    select 1 from public.profiles p
    join public.household_members m on m.user_id = p.id
    join public.households h on h.id = m.household_id
    where p.id = '53000000-0000-4000-8000-000000000009'
      and p.preferred_city = 'Existing city' and p.consent_flags = '{"legacy":true}'
      and h.id = current_setting('taghra.existing_household')::uuid
      and h.name = 'Existing household' and m.role = 'owner'
  ) then
    raise exception 'account migration lost existing profile or household data';
  end if;
end;
$$;

\ir foundation_rls.sql
