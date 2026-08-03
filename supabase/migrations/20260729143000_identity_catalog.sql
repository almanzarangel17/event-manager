begin;

create extension if not exists pgcrypto with schema extensions;
create extension if not exists citext with schema extensions;

create type public.app_role as enum (
  'platform_admin',
  'org_admin',
  'manager',
  'collaborator',
  'approver',
  'auditor'
);

create type public.membership_status as enum (
  'invited',
  'active',
  'suspended'
);

create type public.catalog_status as enum (
  'active',
  'archived'
);

create domain public.currency_code as text
  check (value ~ '^[A-Z]{3}$');

create domain public.nonempty_text as text
  check (length(btrim(value)) > 0);

create schema if not exists app_private;
revoke all on schema app_private from public, anon;
grant usage on schema app_private to authenticated, service_role;

create table public.organizations (
  id uuid primary key default gen_random_uuid(),
  name public.nonempty_text not null,
  timezone text not null default 'America/Santo_Domingo',
  default_currency public.currency_code not null default 'DOP',
  status public.catalog_status not null default 'active',
  retention_months integer not null default 24 check (retention_months between 1 and 120),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  archived_at timestamptz,
  constraint organizations_archive_consistency check (
    (status = 'archived' and archived_at is not null)
    or (status = 'active' and archived_at is null)
  )
);

create unique index organizations_name_active_unique
  on public.organizations (lower(name))
  where archived_at is null;

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text,
  avatar_url text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.memberships (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  user_id uuid not null references auth.users(id) on delete cascade,
  role public.app_role not null,
  status public.membership_status not null default 'invited',
  scope_all_companies boolean not null default false,
  invited_by uuid references auth.users(id) on delete set null,
  invited_at timestamptz,
  activated_at timestamptz,
  suspended_at timestamptz,
  last_access_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (organization_id, user_id),
  constraint memberships_status_timestamps check (
    (status <> 'active' or activated_at is not null)
    and (status <> 'suspended' or suspended_at is not null)
  )
);

create index memberships_user_status_idx
  on public.memberships (user_id, status, organization_id);

create index memberships_org_role_status_idx
  on public.memberships (organization_id, role, status);

create table public.companies (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  code public.nonempty_text not null,
  name public.nonempty_text not null,
  logo_url text,
  status public.catalog_status not null default 'active',
  owner_user_id uuid references auth.users(id) on delete set null,
  created_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  archived_at timestamptz,
  unique (organization_id, code),
  unique (organization_id, id),
  constraint companies_archive_consistency check (
    (status = 'archived' and archived_at is not null)
    or (status = 'active' and archived_at is null)
  )
);

create unique index companies_name_active_unique
  on public.companies (organization_id, lower(name))
  where archived_at is null;

create index companies_org_status_idx
  on public.companies (organization_id, status, created_at desc);

create table public.membership_company_scopes (
  membership_id uuid not null references public.memberships(id) on delete cascade,
  organization_id uuid not null references public.organizations(id) on delete cascade,
  company_id uuid not null,
  granted_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  primary key (membership_id, company_id),
  foreign key (organization_id, company_id)
    references public.companies(organization_id, id)
    on delete cascade
);

create index membership_company_scopes_company_idx
  on public.membership_company_scopes (organization_id, company_id);

create table public.brands (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  company_id uuid not null,
  name public.nonempty_text not null,
  logo_url text,
  status public.catalog_status not null default 'active',
  owner_user_id uuid references auth.users(id) on delete set null,
  created_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  archived_at timestamptz,
  foreign key (organization_id, company_id)
    references public.companies(organization_id, id)
    on delete restrict,
  constraint brands_archive_consistency check (
    (status = 'archived' and archived_at is not null)
    or (status = 'active' and archived_at is null)
  )
);

create unique index brands_name_active_unique
  on public.brands (company_id, lower(name))
  where archived_at is null;

create index brands_company_status_idx
  on public.brands (organization_id, company_id, status);

create table public.platforms (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  code public.nonempty_text not null,
  name public.nonempty_text not null,
  status public.catalog_status not null default 'active',
  created_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  archived_at timestamptz,
  unique (organization_id, code),
  constraint platforms_archive_consistency check (
    (status = 'archived' and archived_at is not null)
    or (status = 'active' and archived_at is null)
  )
);

create unique index platforms_name_active_unique
  on public.platforms (organization_id, lower(name))
  where archived_at is null;

create or replace function app_private.is_org_member(p_organization_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.memberships as m
    where m.organization_id = p_organization_id
      and m.user_id = (select auth.uid())
      and m.status = 'active'
  );
$$;

create or replace function app_private.has_org_role(
  p_organization_id uuid,
  p_roles public.app_role[]
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.memberships as m
    where m.organization_id = p_organization_id
      and m.user_id = (select auth.uid())
      and m.status = 'active'
      and m.role = any(p_roles)
  );
$$;

create or replace function app_private.can_access_company(
  p_organization_id uuid,
  p_company_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.memberships as m
    where m.organization_id = p_organization_id
      and m.user_id = (select auth.uid())
      and m.status = 'active'
      and (
        m.scope_all_companies
        or m.role in ('platform_admin', 'org_admin', 'manager', 'auditor')
        or exists (
          select 1
          from public.membership_company_scopes as mcs
          where mcs.membership_id = m.id
            and mcs.organization_id = p_organization_id
            and mcs.company_id = p_company_id
        )
      )
  );
$$;

revoke all on function app_private.is_org_member(uuid) from public, anon;
revoke all on function app_private.has_org_role(uuid, public.app_role[]) from public, anon;
revoke all on function app_private.can_access_company(uuid, uuid) from public, anon;
grant execute on function app_private.is_org_member(uuid) to authenticated, service_role;
grant execute on function app_private.has_org_role(uuid, public.app_role[]) to authenticated, service_role;
grant execute on function app_private.can_access_company(uuid, uuid) to authenticated, service_role;

create or replace function app_private.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create or replace function app_private.create_profile_for_auth_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, full_name)
  values (new.id, nullif(btrim(new.raw_user_meta_data ->> 'full_name'), ''))
  on conflict (id) do nothing;
  return new;
end;
$$;

revoke all on function app_private.set_updated_at() from public, anon, authenticated;
revoke all on function app_private.create_profile_for_auth_user() from public, anon, authenticated;

create trigger profiles_on_auth_user_created
  after insert on auth.users
  for each row execute function app_private.create_profile_for_auth_user();

create trigger organizations_set_updated_at
  before update on public.organizations
  for each row execute function app_private.set_updated_at();

create trigger profiles_set_updated_at
  before update on public.profiles
  for each row execute function app_private.set_updated_at();

create trigger memberships_set_updated_at
  before update on public.memberships
  for each row execute function app_private.set_updated_at();

create trigger companies_set_updated_at
  before update on public.companies
  for each row execute function app_private.set_updated_at();

create trigger brands_set_updated_at
  before update on public.brands
  for each row execute function app_private.set_updated_at();

create trigger platforms_set_updated_at
  before update on public.platforms
  for each row execute function app_private.set_updated_at();

alter table public.organizations enable row level security;
alter table public.profiles enable row level security;
alter table public.memberships enable row level security;
alter table public.membership_company_scopes enable row level security;
alter table public.companies enable row level security;
alter table public.brands enable row level security;
alter table public.platforms enable row level security;

create policy organizations_select_member
  on public.organizations for select
  to authenticated
  using ((select app_private.is_org_member(id)));

create policy organizations_update_admin
  on public.organizations for update
  to authenticated
  using ((select app_private.has_org_role(id, array['platform_admin', 'org_admin']::public.app_role[])))
  with check ((select app_private.has_org_role(id, array['platform_admin', 'org_admin']::public.app_role[])));

create policy profiles_select_self_or_colleague
  on public.profiles for select
  to authenticated
  using (
    id = (select auth.uid())
    or exists (
      select 1
      from public.memberships as target
      where target.user_id = profiles.id
        and target.status = 'active'
        and (select app_private.is_org_member(target.organization_id))
    )
  );

create policy profiles_update_self
  on public.profiles for update
  to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

create policy memberships_select_self_or_admin
  on public.memberships for select
  to authenticated
  using (
    user_id = (select auth.uid())
    or (select app_private.has_org_role(
      organization_id,
      array['platform_admin', 'org_admin', 'manager', 'auditor']::public.app_role[]
    ))
  );

create policy memberships_manage_admin
  on public.memberships for all
  to authenticated
  using (
    coalesce((select auth.jwt() ->> 'aal'), 'aal1') = 'aal2'
    and (select app_private.has_org_role(
      organization_id,
      array['platform_admin', 'org_admin']::public.app_role[]
    ))
  )
  with check ((select app_private.has_org_role(
    organization_id,
    array['platform_admin', 'org_admin']::public.app_role[]
  )) and coalesce((select auth.jwt() ->> 'aal'), 'aal1') = 'aal2');

create policy company_scopes_select_self_or_admin
  on public.membership_company_scopes for select
  to authenticated
  using (
    exists (
      select 1
      from public.memberships as m
      where m.id = membership_company_scopes.membership_id
        and (
          m.user_id = (select auth.uid())
          or (select app_private.has_org_role(
            membership_company_scopes.organization_id,
            array['platform_admin', 'org_admin', 'manager', 'auditor']::public.app_role[]
          ))
        )
    )
  );

create policy company_scopes_manage_admin
  on public.membership_company_scopes for all
  to authenticated
  using (
    coalesce((select auth.jwt() ->> 'aal'), 'aal1') = 'aal2'
    and (select app_private.has_org_role(
      organization_id,
      array['platform_admin', 'org_admin']::public.app_role[]
    ))
  )
  with check ((select app_private.has_org_role(
    organization_id,
    array['platform_admin', 'org_admin']::public.app_role[]
  )) and coalesce((select auth.jwt() ->> 'aal'), 'aal1') = 'aal2');

create policy companies_select_in_scope
  on public.companies for select
  to authenticated
  using ((select app_private.can_access_company(organization_id, id)));

create policy companies_insert_manager
  on public.companies for insert
  to authenticated
  with check (
    coalesce((select auth.jwt() ->> 'aal'), 'aal1') = 'aal2'
    and (select app_private.has_org_role(
      organization_id,
      array['platform_admin', 'org_admin', 'manager']::public.app_role[]
    ))
  );

create policy companies_update_manager
  on public.companies for update
  to authenticated
  using (
    coalesce((select auth.jwt() ->> 'aal'), 'aal1') = 'aal2'
    and
    (select app_private.can_access_company(organization_id, id))
    and (select app_private.has_org_role(
      organization_id,
      array['platform_admin', 'org_admin', 'manager']::public.app_role[]
    ))
  )
  with check (
    coalesce((select auth.jwt() ->> 'aal'), 'aal1') = 'aal2'
    and
    (select app_private.can_access_company(organization_id, id))
    and (select app_private.has_org_role(
      organization_id,
      array['platform_admin', 'org_admin', 'manager']::public.app_role[]
    ))
  );

create policy brands_select_in_scope
  on public.brands for select
  to authenticated
  using ((select app_private.can_access_company(organization_id, company_id)));

create policy brands_insert_manager
  on public.brands for insert
  to authenticated
  with check (
    coalesce((select auth.jwt() ->> 'aal'), 'aal1') = 'aal2'
    and
    (select app_private.can_access_company(organization_id, company_id))
    and (select app_private.has_org_role(
      organization_id,
      array['platform_admin', 'org_admin', 'manager']::public.app_role[]
    ))
  );

create policy brands_update_manager
  on public.brands for update
  to authenticated
  using (
    coalesce((select auth.jwt() ->> 'aal'), 'aal1') = 'aal2'
    and
    (select app_private.can_access_company(organization_id, company_id))
    and (select app_private.has_org_role(
      organization_id,
      array['platform_admin', 'org_admin', 'manager']::public.app_role[]
    ))
  )
  with check (
    coalesce((select auth.jwt() ->> 'aal'), 'aal1') = 'aal2'
    and
    (select app_private.can_access_company(organization_id, company_id))
    and (select app_private.has_org_role(
      organization_id,
      array['platform_admin', 'org_admin', 'manager']::public.app_role[]
    ))
  );

create policy platforms_select_member
  on public.platforms for select
  to authenticated
  using ((select app_private.is_org_member(organization_id)));

create policy platforms_manage_manager
  on public.platforms for all
  to authenticated
  using (
    coalesce((select auth.jwt() ->> 'aal'), 'aal1') = 'aal2'
    and (select app_private.has_org_role(
      organization_id,
      array['platform_admin', 'org_admin', 'manager']::public.app_role[]
    ))
  )
  with check ((select app_private.has_org_role(
    organization_id,
    array['platform_admin', 'org_admin', 'manager']::public.app_role[]
  )) and coalesce((select auth.jwt() ->> 'aal'), 'aal1') = 'aal2');

revoke all on all tables in schema public from anon;
grant select, update on public.organizations to authenticated;
grant select, update on public.profiles to authenticated;
grant select, insert, update on public.memberships to authenticated;
grant select, insert, update, delete on public.membership_company_scopes to authenticated;
grant select, insert, update on public.companies to authenticated;
grant select, insert, update on public.brands to authenticated;
grant select, insert, update on public.platforms to authenticated;

commit;
