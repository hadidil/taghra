-- Accounts and households, with row-level security.
-- Rule: a user only ever sees rows that belong to their own household.

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  locale text not null default 'fr',
  currency text not null default 'MAD',
  preferred_city text,
  consent_flags jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create table public.households (
  id uuid primary key default gen_random_uuid(),
  name text not null default 'My household',
  created_by uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now()
);

create table public.household_members (
  household_id uuid not null references public.households (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  role text not null check (role in ('owner', 'member')),
  created_at timestamptz not null default now(),
  primary key (household_id, user_id)
);

create index household_members_user_id_idx
  on public.household_members (user_id);

alter table public.profiles enable row level security;
alter table public.households enable row level security;
alter table public.household_members enable row level security;

-- Membership checks run with elevated rights on purpose. That avoids a
-- policy on household_members having to read household_members itself.
create function public.is_household_member(hid uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.household_members m
    where m.household_id = hid
      and m.user_id = (select auth.uid())
  );
$$;

create function public.is_household_owner(hid uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.household_members m
    where m.household_id = hid
      and m.user_id = (select auth.uid())
      and m.role = 'owner'
  );
$$;

revoke execute on function public.is_household_member(uuid) from public, anon;
revoke execute on function public.is_household_owner(uuid) from public, anon;
grant execute on function public.is_household_member(uuid) to authenticated;
grant execute on function public.is_household_owner(uuid) to authenticated;

-- Profiles: only your own row.
create policy "profiles: read own"
  on public.profiles for select to authenticated
  using ((select auth.uid()) = id);

create policy "profiles: update own"
  on public.profiles for update to authenticated
  using ((select auth.uid()) = id)
  with check ((select auth.uid()) = id);

-- Households: members can read, only the owner can change.
create policy "households: members read"
  on public.households for select to authenticated
  using (public.is_household_member(id));

create policy "households: owner update"
  on public.households for update to authenticated
  using (public.is_household_owner(id))
  with check (public.is_household_owner(id));

-- Members: you can see your own row and the other members of your households.
-- Nobody can add, change or remove members from the app yet.
create policy "household_members: read own household"
  on public.household_members for select to authenticated
  using (
    user_id = (select auth.uid())
    or public.is_household_member(household_id)
  );

-- Least privilege, regardless of what the project defaults grant.
revoke all on public.profiles from anon, authenticated;
revoke all on public.households from anon, authenticated;
revoke all on public.household_members from anon, authenticated;

grant select, update on public.profiles to authenticated;
grant select, update on public.households to authenticated;
grant select on public.household_members to authenticated;

-- A new account gets a profile and its own household automatically.
create function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  new_household_id uuid;
begin
  insert into public.profiles (id) values (new.id);

  insert into public.households (created_by)
  values (new.id)
  returning id into new_household_id;

  insert into public.household_members (household_id, user_id, role)
  values (new_household_id, new.id, 'owner');

  return new;
end;
$$;

revoke execute on function public.handle_new_user() from public, anon, authenticated;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();