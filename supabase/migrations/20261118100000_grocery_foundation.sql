-- The account migration is additive. Existing accounts keep their IDs and data.
create function public.has_account_session()
returns boolean language sql stable set search_path = '' as $$
  select auth.uid() is not null
    and coalesce(auth.jwt()->>'is_anonymous', 'false') = 'false';
$$;
revoke all on function public.has_account_session() from public, anon;
grant execute on function public.has_account_session() to authenticated;

create or replace function public.is_household_member(hid uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select public.has_account_session() and exists (
    select 1 from public.household_members
    where household_id = hid and user_id = (select auth.uid())
  );
$$;

create or replace function public.is_household_owner(hid uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select public.has_account_session() and exists (
    select 1 from public.household_members
    where household_id = hid and user_id = (select auth.uid()) and role = 'owner'
  );
$$;

alter policy "profiles: read own" on public.profiles
  using ((select public.has_account_session()) and id = (select auth.uid()));
alter policy "profiles: update own" on public.profiles
  using ((select public.has_account_session()) and id = (select auth.uid()))
  with check ((select public.has_account_session()) and id = (select auth.uid()));
alter policy "household_members: read own household" on public.household_members
  using (public.is_household_member(household_id));
revoke update on public.profiles, public.households from public, anon, authenticated;
grant update (locale, currency, preferred_city) on public.profiles to authenticated;
grant update (name) on public.households to authenticated;

-- An admin deletion must first resolve ownership of any shared household.
alter table public.households
  drop constraint households_created_by_fkey,
  add constraint households_created_by_fkey foreign key (created_by)
    references auth.users(id) on delete restrict;

-- Cloud catalog starts empty. IDs are assigned by a curated catalog process.
-- Canonical quantities use integral grams, milliliters or whole pieces.
create table public.products (
  id text primary key check (id ~ '^[a-z0-9][a-z0-9_-]{0,79}$'),
  name text not null check (length(btrim(name)) between 1 and 160),
  category text not null check (length(btrim(category)) between 1 and 80),
  base_unit text not null check (base_unit in ('g', 'ml', 'piece')),
  active boolean not null default false,
  unique (id, base_unit)
);

create table public.product_variants (
  id text primary key check (id ~ '^[a-z0-9][a-z0-9_-]{0,79}$'),
  product_id text not null,
  name text not null check (length(btrim(name)) between 1 and 160),
  base_unit text not null,
  sale_kind text not null check (sale_kind in ('loose', 'sealed')),
  pack_quantity integer check (pack_quantity > 0),
  active boolean not null default false,
  foreign key (product_id, base_unit) references public.products(id, base_unit),
  check (sale_kind = 'sealed' or pack_quantity is null),
  unique (id, base_unit),
  unique (id, base_unit, sale_kind)
);

create table public.household_preferences (
  household_id uuid primary key references public.households(id) on delete cascade,
  household_size integer check (household_size between 1 and 100),
  shopping_interval_days integer check (shopping_interval_days between 1 and 365),
  meals_at_home_weekly integer check (meals_at_home_weekly between 0 and 21),
  shopping_city text check (length(btrim(shopping_city)) between 1 and 120),
  source_preference text check (length(btrim(source_preference)) between 1 and 120),
  restriction_status text not null default 'unknown'
    check (restriction_status in ('unknown', 'none', 'confirmed'))
);

create table public.household_people (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households(id) on delete cascade,
  display_name text not null check (length(btrim(display_name)) between 1 and 120),
  restriction_status text not null default 'unknown'
    check (restriction_status in ('unknown', 'none', 'confirmed')),
  unique (household_id, id)
);

create table public.household_restrictions (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households(id) on delete cascade,
  person_id uuid,
  restriction_kind text not null check (restriction_kind in ('allergy', 'dietary')),
  restriction text not null check (length(btrim(restriction)) between 1 and 160),
  foreign key (household_id, person_id)
    references public.household_people(household_id, id) on delete cascade
);

create table public.product_preferences (
  household_id uuid not null references public.households(id) on delete cascade,
  product_id text not null references public.products(id),
  preference text check (preference in ('preferred', 'avoided', 'essential')),
  consumption_per_week integer check (consumption_per_week between 0 and 100),
  primary key (household_id, product_id),
  check (preference is not null or consumption_per_week is not null)
);

create table public.carts (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households(id) on delete cascade,
  name text not null default 'Groceries' check (length(btrim(name)) between 1 and 160),
  budget_mode text not null default 'estimate'
    check (budget_mode in ('fixed', 'minimize', 'estimate')),
  budget_centimes bigint check (budget_centimes between 0 and 1000000000),
  created_at timestamptz not null default now(),
  unique (household_id, id),
  check ((budget_mode = 'fixed') = (budget_centimes is not null))
);

create table public.cart_items (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null,
  cart_id uuid not null,
  variant_id text not null,
  base_unit text not null,
  quantity_min integer not null check (quantity_min > 0),
  quantity_max integer not null check (quantity_max >= quantity_min),
  manual_quantity boolean not null default false,
  essential boolean not null default false,
  foreign key (household_id, cart_id)
    references public.carts(household_id, id) on delete cascade,
  foreign key (variant_id, base_unit) references public.product_variants(id, base_unit),
  unique (household_id, cart_id, variant_id)
);

create table public.pantry_inventory (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households(id) on delete cascade,
  variant_id text not null,
  base_unit text not null,
  quantity integer check (quantity >= 0),
  confirmed_at timestamptz,
  expires_on date,
  foreign key (variant_id, base_unit) references public.product_variants(id, base_unit),
  check ((quantity is null) = (confirmed_at is null)),
  check (confirmed_at is null or confirmed_at <= now())
);

create table public.shopping_trips (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households(id) on delete cascade,
  -- Keep optional provenance without making deletion of carts erase trips.
  cart_id uuid,
  started_at timestamptz not null default now(),
  completed_at timestamptz check (completed_at >= started_at and completed_at <= now()),
  foreign key (household_id, cart_id) references public.carts(household_id, id)
    on delete set null (cart_id),
  unique (household_id, id)
);

create table public.shopping_trip_items (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null,
  trip_id uuid not null,
  variant_id text not null,
  base_unit text not null,
  planned_quantity integer not null check (planned_quantity > 0),
  foreign key (household_id, trip_id)
    references public.shopping_trips(household_id, id) on delete cascade,
  foreign key (variant_id, base_unit) references public.product_variants(id, base_unit),
  unique (household_id, trip_id, variant_id)
);

create table public.purchases (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null,
  trip_id uuid not null,
  purchase_date date not null check (purchase_date <= (now() at time zone 'Africa/Casablanca')::date),
  unique (household_id, id),
  unique (household_id, trip_id),
  foreign key (household_id, trip_id) references public.shopping_trips(household_id, id)
);

create table public.purchase_items (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null,
  purchase_id uuid not null,
  variant_id text not null,
  base_unit text not null,
  quantity integer not null check (quantity > 0),
  actual_centimes bigint check (actual_centimes between 0 and 1000000000),
  foreign key (household_id, purchase_id)
    references public.purchases(household_id, id) on delete cascade,
  foreign key (variant_id, base_unit) references public.product_variants(id, base_unit)
);

create index product_variants_product_idx on public.product_variants(product_id);
create index household_restrictions_person_idx on public.household_restrictions(household_id, person_id);
create index pantry_inventory_household_idx on public.pantry_inventory(household_id, variant_id);
create index shopping_trips_cart_idx on public.shopping_trips(household_id, cart_id);
create index purchase_items_purchase_idx on public.purchase_items(household_id, purchase_id);

alter table public.products enable row level security;
alter table public.product_variants enable row level security;
revoke all on public.products, public.product_variants from public, anon, authenticated;
grant select on public.products, public.product_variants to anon, authenticated;
grant select, insert, update, delete on public.products, public.product_variants to service_role;
create policy active_products on public.products for select to anon, authenticated
  using (active);
create policy active_variants on public.product_variants for select to anon, authenticated
  using (active and exists (select 1 from public.products p where p.id = product_id and p.active));

-- Each table explicitly names the client-writable columns. Household IDs,
-- parent IDs, record IDs and canonical variant measurements are immutable.
do $$
declare
  rule record;
  predicate text;
begin
  for rule in select * from (values
    ('household_preferences', 'owner', 'household_id, household_size, shopping_interval_days, meals_at_home_weekly, shopping_city, source_preference, restriction_status', 'household_size, shopping_interval_days, meals_at_home_weekly, shopping_city, source_preference, restriction_status'),
    ('household_people', 'owner', 'household_id, display_name, restriction_status', 'display_name, restriction_status'),
    ('household_restrictions', 'owner', 'household_id, person_id, restriction_kind, restriction', 'restriction_kind, restriction'),
    ('product_preferences', 'owner', 'household_id, product_id, preference, consumption_per_week', 'preference, consumption_per_week'),
    ('carts', 'member', 'household_id, name, budget_mode, budget_centimes', 'name, budget_mode, budget_centimes'),
    ('cart_items', 'member', 'household_id, cart_id, variant_id, base_unit, quantity_min, quantity_max, manual_quantity, essential', 'quantity_min, quantity_max, manual_quantity, essential'),
    ('pantry_inventory', 'member', 'household_id, variant_id, base_unit, quantity, confirmed_at, expires_on', 'quantity, confirmed_at, expires_on'),
    ('shopping_trips', 'member', 'household_id, cart_id', null),
    ('shopping_trip_items', 'member', 'household_id, trip_id, variant_id, base_unit, planned_quantity', 'planned_quantity'),
    ('purchases', null, null, null),
    ('purchase_items', null, null, null)
  ) as rules(table_name, write_role, insert_columns, update_columns)
  loop
    execute format('alter table public.%I enable row level security', rule.table_name);
    execute format('revoke all on public.%I from public, anon, authenticated', rule.table_name);
    execute format('grant select, insert, update, delete on public.%I to service_role', rule.table_name);
    execute format('grant select on public.%I to authenticated', rule.table_name);
    execute format('create policy household_read on public.%I for select to authenticated using (public.is_household_member(household_id))', rule.table_name);
    if rule.write_role is not null then
      predicate := format('public.is_household_%s(household_id)', rule.write_role);
      execute format('grant insert (%s) on public.%I to authenticated', rule.insert_columns, rule.table_name);
      execute format('create policy household_insert on public.%I for insert to authenticated with check (%s)', rule.table_name, predicate);
      if rule.update_columns is not null then
        execute format('grant update (%s) on public.%I to authenticated', rule.update_columns, rule.table_name);
        execute format('create policy household_update on public.%I for update to authenticated using (%s) with check (%s)', rule.table_name, predicate, predicate);
      end if;
      -- Trips and trip lines are retained until a server-managed lifecycle exists.
      if rule.table_name not in ('shopping_trips', 'shopping_trip_items') then
        execute format('grant delete on public.%I to authenticated', rule.table_name);
        execute format('create policy household_delete on public.%I for delete to authenticated using (%s)', rule.table_name, predicate);
      end if;
    end if;
  end loop;
end;
$$;

-- Once the server finalizes a trip, even its planned line items are frozen.
alter policy household_insert on public.shopping_trip_items with check (
  public.is_household_member(household_id) and exists (
    select 1 from public.shopping_trips t
    where t.id = trip_id and t.household_id = shopping_trip_items.household_id
      and t.completed_at is null
  )
);
alter policy household_update on public.shopping_trip_items using (
  public.is_household_member(household_id) and exists (
    select 1 from public.shopping_trips t
    where t.id = trip_id and t.household_id = shopping_trip_items.household_id
      and t.completed_at is null
  )
);
