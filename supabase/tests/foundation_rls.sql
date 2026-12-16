-- Execute using psql with ON_ERROR_STOP as the migration owner.
-- All fixture users, products and observations are rolled back.
begin;

create function pg_temp.assert_true(ok boolean, description text)
returns void language plpgsql as $$
begin
  if ok is distinct from true then
    raise exception 'assertion failed: %', description;
  end if;
end;
$$;

create function pg_temp.expect_error(statement text, expected text)
returns void language plpgsql as $$
begin
  execute statement;
  raise exception 'expected SQLSTATE % for %', expected, statement;
exception when others then
  if sqlstate <> all(string_to_array(expected, ',')) then raise; end if;
end;
$$;

insert into auth.users(id) values
  ('53000000-0000-4000-8000-000000000001'),
  ('53000000-0000-4000-8000-000000000002'),
  ('53000000-0000-4000-8000-000000000003'),
  ('53000000-0000-4000-8000-000000000004');

select id as household_a from public.households
  where created_by = '53000000-0000-4000-8000-000000000001' \gset
select id as household_b from public.households
  where created_by = '53000000-0000-4000-8000-000000000002' \gset
select set_config('taghra.household_a', :'household_a', true);
select set_config('taghra.household_b', :'household_b', true);
select pg_temp.assert_true(
  (select count(*) = 4 from public.profiles where id between
    '53000000-0000-4000-8000-000000000001' and '53000000-0000-4000-8000-000000000004'),
  'existing account trigger provisions profiles'
);

insert into public.household_members(household_id,user_id,role) values
  (:'household_a', '53000000-0000-4000-8000-000000000003', 'member'),
  (:'household_b', '53000000-0000-4000-8000-000000000004', 'member'),
  (:'household_a', '53000000-0000-4000-8000-000000000004', 'member');

insert into public.products(id,name,category,base_unit,active) values
  ('rls_sample','Fixture','Fixtures','g',true),
  ('rls_inactive','Hidden','Fixtures','g',false);
insert into public.product_variants(id,product_id,name,base_unit,sale_kind,active) values
  ('rls_loose','rls_sample','Loose','g','loose',true),
  ('rls_sealed','rls_sample','Sealed','g','sealed',true),
  ('rls_hidden','rls_inactive','Hidden','g','loose',true);
insert into public.product_variants(id,product_id,name,base_unit,sale_kind,pack_quantity,active)
  values ('rls_known','rls_sample','Known pack','g','sealed',200,true);
insert into public.household_preferences(household_id) values (:'household_a'), (:'household_b');
insert into public.household_people(id,household_id,display_name)
  values ('53010000-0000-4000-8000-000000000002', :'household_b', 'Fixture person');
insert into public.household_restrictions(household_id,person_id,restriction_kind,restriction)
  values (:'household_b','53010000-0000-4000-8000-000000000002','dietary','fixture');
insert into public.product_preferences(household_id,product_id,preference)
  values (:'household_b','rls_sample','avoided');
insert into public.carts(id,household_id) values
  ('53020000-0000-4000-8000-000000000001', :'household_a'),
  ('53020000-0000-4000-8000-000000000002', :'household_b');
insert into public.cart_items(household_id,cart_id,variant_id,base_unit,quantity_min,quantity_max)
  values (:'household_b','53020000-0000-4000-8000-000000000002','rls_loose','g',10,20);
insert into public.pantry_inventory(household_id,variant_id,base_unit,quantity,confirmed_at)
  values (:'household_b','rls_loose','g',500,now());
insert into public.shopping_trips(id,household_id,cart_id,completed_at) values
  ('53030000-0000-4000-8000-000000000001', :'household_a', null, now()),
  ('53030000-0000-4000-8000-000000000002', :'household_b',
    '53020000-0000-4000-8000-000000000002', now());
insert into public.shopping_trip_items(household_id,trip_id,variant_id,base_unit,planned_quantity)
  values (:'household_b','53030000-0000-4000-8000-000000000002','rls_loose','g',500);
insert into public.purchases(id,household_id,trip_id,purchase_date)
  values ('53040000-0000-4000-8000-000000000002',:'household_b',
    '53030000-0000-4000-8000-000000000002',current_date - 1);
insert into public.purchase_items(household_id,purchase_id,variant_id,base_unit,quantity,actual_centimes)
  values (:'household_b','53040000-0000-4000-8000-000000000002','rls_loose','g',500,123);
insert into public.price_sources(id,name,kind,active)
  values ('rls_retailer','Retailer Fixture','retailer',true);

set local role service_role;
insert into public.price_observations(
  source_id,variant_id,base_unit,sale_kind,quoted_quantity,price_centimes,city,store,observed_on,
  verification,confidence,verified_at,public_evidence
) values (
  'rls_retailer','rls_loose','g','loose',500,123,'Fixture City','Fixture store',current_date - 1,
  'verified','high',now(),true
);
reset role;

set local role authenticated;
select set_config('request.jwt.claims','{"sub":"53000000-0000-4000-8000-000000000002","is_anonymous":false}',true);
insert into public.price_observations(
  household_id,variant_id,base_unit,sale_kind,price_centimes,city,observed_on
) values (:'household_b','rls_sealed','g','sealed',321,'Fixture City',current_date - 1);
insert into public.privacy_requests(request_kind) values ('delete');
insert into public.consent_events(purpose,policy_version,granted)
  values ('household_sharing','test-1',true);
select pg_temp.assert_true(
  (select count(*) = 2 from public.audit_events), 'privacy submissions emit audit events'
);

select set_config('request.jwt.claims','{"sub":"53000000-0000-4000-8000-000000000001","is_anonymous":false}',true);
select pg_temp.assert_true((select count(*) = 1 from public.profiles), 'only own profile');
select pg_temp.assert_true(
  not exists (select from public.households where id = :'household_b'), 'other household hidden'
);
select pg_temp.assert_true(
  not exists (select from public.household_members where household_id = :'household_b'), 'other roster hidden'
);
do $$
declare table_name text;
declare visible_count integer;
begin
  foreach table_name in array array[
    'household_preferences','household_people','household_restrictions','product_preferences',
    'carts','cart_items','pantry_inventory','shopping_trips','shopping_trip_items',
    'purchases','purchase_items','price_observations'
  ] loop
    execute format('select count(*) from public.%I where household_id = $1', table_name)
      into visible_count using current_setting('taghra.household_b')::uuid;
    perform pg_temp.assert_true(visible_count = 0, 'other household hidden in ' || table_name);
  end loop;
end;
$$;
select pg_temp.assert_true(
  not exists (select from public.privacy_requests)
    and not exists (select from public.consent_events)
    and not exists (select from public.audit_events),
  'other account privacy events hidden'
);

update public.household_preferences set household_size = 4 where household_id = :'household_a';
select pg_temp.assert_true((select household_size = 4 from public.household_preferences), 'owner edits preferences');
select pg_temp.expect_error(
  format('insert into public.carts(household_id) values (%L)', :'household_b'), '42501');
select pg_temp.expect_error(
  format('insert into public.cart_items(household_id,cart_id,variant_id,base_unit,quantity_min,quantity_max) values (%L,%L,%L,%L,1,2)',
    :'household_a','53020000-0000-4000-8000-000000000002','rls_loose','g'), '23503');
select pg_temp.expect_error(
  format('insert into public.household_restrictions(household_id,person_id,restriction_kind,restriction) values (%L,%L,%L,%L)',
    :'household_a','53010000-0000-4000-8000-000000000002','allergy','fixture'), '23503');
select pg_temp.expect_error(
  format('insert into public.cart_items(household_id,cart_id,variant_id,base_unit,quantity_min,quantity_max) values (%L,%L,%L,%L,1,2)',
    :'household_a','53020000-0000-4000-8000-000000000001','rls_loose','ml'), '23503');
select pg_temp.expect_error(
  format('insert into public.shopping_trip_items(household_id,trip_id,variant_id,base_unit,planned_quantity) values (%L,%L,%L,%L,1)',
    :'household_a','53030000-0000-4000-8000-000000000001','rls_loose','g'), '42501');
select pg_temp.expect_error('update public.shopping_trips set completed_at = now()', '42501');
select pg_temp.expect_error('insert into public.purchases default values', '42501');
select pg_temp.expect_error('update public.profiles set consent_flags = ''{"guest_import":true}''', '42501');
select pg_temp.expect_error('update public.households set created_by = auth.uid()', '42501');
select pg_temp.expect_error('update public.household_members set role = ''owner''', '42501');
select pg_temp.expect_error('update public.price_observations set verification = ''verified''', '42501');
select pg_temp.expect_error('insert into public.price_observations(verification) values (''verified'')', '42501');
select pg_temp.expect_error('insert into public.price_observations(public_evidence) values (true)', '42501');
select pg_temp.expect_error('insert into public.price_observations(source_id) values (''rls_retailer'')', '42501');
select pg_temp.expect_error('insert into public.price_observations(submitted_by) values (auth.uid())', '42501');
select pg_temp.expect_error('select submitted_by from public.price_observations', '42501');
select pg_temp.expect_error(
  format('insert into public.price_observations(household_id,variant_id,base_unit,sale_kind,price_centimes,city,observed_on) values (%L,%L,%L,%L,500,%L,current_date + 4)',
    :'household_a','rls_sealed','g','sealed','Fixture City'), '23514');
select pg_temp.expect_error(
  format('insert into public.price_observations(household_id,variant_id,base_unit,sale_kind,price_centimes,city,observed_on) values (%L,%L,%L,%L,500,%L,current_date - 1)',
    :'household_a','rls_loose','g','loose','Fixture City'), '23514');
select pg_temp.expect_error(
  format('insert into public.price_observations(household_id,variant_id,base_unit,sale_kind,quoted_quantity,price_centimes,city,observed_on) values (%L,%L,%L,%L,201,500,%L,current_date - 1)',
    :'household_a','rls_known','g','sealed','Fixture City'), '23514');
select pg_temp.expect_error(
  format('insert into public.price_observations(household_id,variant_id,base_unit,sale_kind,quoted_quantity,price_centimes,city,observed_on) values (%L,%L,%L,%L,500,500,%L,current_date - 1)',
    :'household_a','rls_hidden','g','loose','Fixture City'), '23503');
select pg_temp.expect_error('insert into public.privacy_requests(request_kind,status) values (''export'',''completed'')', '42501');
select pg_temp.expect_error('update public.consent_events set granted = false', '42501');
select pg_temp.expect_error('insert into public.audit_events(event_kind) values (''price_reviewed'')', '42501');

select set_config('request.jwt.claims','{"sub":"53000000-0000-4000-8000-000000000003","is_anonymous":false}',true);
select pg_temp.assert_true((select household_size = 4 from public.household_preferences), 'member reads preferences');
update public.household_preferences set household_size = 6 where household_id = :'household_a';
select pg_temp.assert_true((select household_size = 4 from public.household_preferences), 'member cannot edit owner preferences');
insert into public.cart_items(household_id,cart_id,variant_id,base_unit,quantity_min,quantity_max,manual_quantity)
  values (:'household_a','53020000-0000-4000-8000-000000000001','rls_loose','g',100,100,true);
select pg_temp.assert_true((select manual_quantity from public.cart_items), 'member may add a manually measured line');
insert into public.pantry_inventory(household_id,variant_id,base_unit)
  values (:'household_a','rls_loose','g');
select pg_temp.assert_true((select quantity is null from public.pantry_inventory), 'unknown stock is preserved');
insert into public.privacy_requests(request_kind) values ('export');
select pg_temp.expect_error('insert into public.privacy_requests(request_kind) values (''export'')', '23505');
select pg_temp.assert_true((select status = 'queued' from public.privacy_requests), 'queued status derives from server');

select set_config('request.jwt.claims','{"sub":"53000000-0000-4000-8000-000000000004","is_anonymous":false}',true);
select pg_temp.assert_true(
  (select count(*) = 2 from public.carts where household_id in (:'household_a', :'household_b')),
  'dual member can read both authorized households'
);
select pg_temp.expect_error(
  format('update public.carts set household_id = %L where id = %L',
    :'household_b','53020000-0000-4000-8000-000000000001'), '42501');

select set_config('request.jwt.claims','{"sub":"53000000-0000-4000-8000-000000000002","is_anonymous":true}',true);
select pg_temp.assert_true(
  not exists (select from public.profiles)
    and not exists (select from public.households)
    and not exists (select from public.household_members)
    and not exists (select from public.carts)
    and not exists (select from public.privacy_requests),
  'Supabase anonymous-auth session cannot use private rows even with a provisioned account ID'
);
select pg_temp.expect_error('insert into public.privacy_requests(request_kind) values (''export'')', '42501');

set local role anon;
select set_config('request.jwt.claims','{}',true);
select pg_temp.assert_true(
  (select count(*) = 3 from public.product_variants where id like 'rls_%'),
  'public sees only active catalog variants of active parents'
);
select pg_temp.assert_true(
  (select count(*) = 1 from public.price_observations where variant_id like 'rls_%'),
  'public sees verified published evidence only'
);
select pg_temp.expect_error('select id from public.carts', '42501');
select pg_temp.expect_error('select id from public.privacy_requests', '42501');
select pg_temp.expect_error('insert into public.products(id) values (''unauthorized'')', '42501');

set local role service_role;
update public.privacy_requests set status = 'in_progress'
  where subject_id = '53000000-0000-4000-8000-000000000003';
select pg_temp.assert_true(
  (select status = 'in_progress' from public.privacy_requests
   where subject_id = '53000000-0000-4000-8000-000000000003'),
  'server worker may advance privacy status'
);
select pg_temp.expect_error('delete from public.audit_events', '42501');
reset role;
select pg_temp.expect_error(
  'delete from auth.users where id = ''53000000-0000-4000-8000-000000000001''', '23001,23503');

rollback;
\echo Taghra PostgreSQL migration and household RLS checks passed.
