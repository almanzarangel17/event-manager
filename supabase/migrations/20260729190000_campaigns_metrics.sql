begin;

create type public.campaign_status as enum (
  'draft',
  'pending_approval',
  'approved',
  'scheduled',
  'active',
  'paused',
  'completed',
  'cancelled',
  'archived'
);

create type public.campaign_assignment_role as enum (
  'owner',
  'contributor',
  'viewer'
);

alter table public.brands
  add constraint brands_org_company_id_unique
  unique (organization_id, company_id, id);

alter table public.platforms
  add constraint platforms_org_id_unique
  unique (organization_id, id);

create table public.campaign_counters (
  organization_id uuid not null references public.organizations(id)
    on delete cascade,
  calendar_year integer not null check (calendar_year between 2000 and 9999),
  next_number integer not null default 1 check (next_number > 0),
  primary key (organization_id, calendar_year)
);

create table public.campaigns (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id)
    on delete restrict,
  company_id uuid not null,
  brand_id uuid not null,
  code public.nonempty_text not null,
  name public.nonempty_text not null,
  campaign_type public.nonempty_text not null,
  start_date date not null,
  end_date date not null,
  currency text not null,
  budget numeric(18, 2) not null,
  status public.campaign_status not null default 'draft',
  owner_user_id uuid not null references auth.users(id) on delete restrict,
  version integer not null default 1 check (version > 0),
  created_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  archived_at timestamptz,
  unique (organization_id, code),
  unique (organization_id, id),
  foreign key (organization_id, company_id)
    references public.companies(organization_id, id) on delete restrict,
  foreign key (organization_id, company_id, brand_id)
    references public.brands(organization_id, company_id, id)
    on delete restrict,
  constraint campaigns_dates_valid check (end_date >= start_date),
  constraint campaigns_currency_iso check (currency ~ '^[A-Z]{3}$'),
  constraint campaigns_budget_nonnegative check (budget >= 0),
  constraint campaigns_archive_consistency check (
    (status = 'archived' and archived_at is not null)
    or (status <> 'archived' and archived_at is null)
  )
);

create index campaigns_org_status_dates_idx
  on public.campaigns (organization_id, status, start_date, end_date);
create index campaigns_company_status_idx
  on public.campaigns (organization_id, company_id, status);
create index campaigns_owner_status_idx
  on public.campaigns (owner_user_id, status);

create table public.campaign_assignments (
  campaign_id uuid not null,
  organization_id uuid not null,
  membership_id uuid not null references public.memberships(id)
    on delete cascade,
  assignment_role public.campaign_assignment_role not null,
  assigned_by uuid not null references auth.users(id) on delete restrict,
  assigned_at timestamptz not null default now(),
  primary key (campaign_id, membership_id),
  foreign key (organization_id, campaign_id)
    references public.campaigns(organization_id, id) on delete cascade
);

create index campaign_assignments_member_idx
  on public.campaign_assignments (membership_id, organization_id);

create table public.campaign_platforms (
  campaign_id uuid not null,
  organization_id uuid not null,
  platform_id uuid not null,
  added_by uuid not null references auth.users(id) on delete restrict,
  added_at timestamptz not null default now(),
  primary key (campaign_id, platform_id),
  foreign key (organization_id, campaign_id)
    references public.campaigns(organization_id, id) on delete cascade,
  foreign key (organization_id, platform_id)
    references public.platforms(organization_id, id) on delete restrict
);

create index campaign_platforms_platform_idx
  on public.campaign_platforms (organization_id, platform_id);

create table public.campaign_metrics (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null,
  campaign_id uuid not null,
  platform_id uuid,
  period_start date not null,
  period_end date not null,
  as_of_date date not null,
  source public.nonempty_text not null,
  currency text not null,
  spend numeric(18, 2) not null default 0,
  impressions bigint not null default 0,
  clicks bigint not null default 0,
  leads bigint not null default 0,
  acquisitions bigint not null default 0,
  conversions bigint not null default 0,
  revenue numeric(18, 2),
  ctr numeric generated always as (
    case when impressions > 0
      then round((clicks::numeric / impressions::numeric) * 100, 4)
      else null
    end
  ) stored,
  cpl numeric generated always as (
    case when leads > 0
      then round(spend / leads::numeric, 4)
      else null
    end
  ) stored,
  cpa numeric generated always as (
    case when acquisitions > 0
      then round(spend / acquisitions::numeric, 4)
      else null
    end
  ) stored,
  roas numeric generated always as (
    case when spend > 0 and revenue is not null
      then round(revenue / spend, 4)
      else null
    end
  ) stored,
  created_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  foreign key (organization_id, campaign_id)
    references public.campaigns(organization_id, id) on delete cascade,
  foreign key (organization_id, platform_id)
    references public.platforms(organization_id, id) on delete restrict,
  constraint campaign_metrics_period_valid check (period_end >= period_start),
  constraint campaign_metrics_as_of_valid check (as_of_date >= period_end),
  constraint campaign_metrics_currency_iso check (currency ~ '^[A-Z]{3}$'),
  constraint campaign_metrics_values_nonnegative check (
    spend >= 0
    and impressions >= 0
    and clicks >= 0
    and leads >= 0
    and acquisitions >= 0
    and conversions >= 0
    and (revenue is null or revenue >= 0)
    and clicks <= impressions
    and leads <= clicks
    and acquisitions <= conversions
  )
);

create index campaign_metrics_campaign_period_idx
  on public.campaign_metrics (campaign_id, period_end desc, created_at desc);
create index campaign_metrics_org_currency_idx
  on public.campaign_metrics (organization_id, currency, as_of_date desc);

create trigger campaigns_set_updated_at
  before update on public.campaigns
  for each row execute function app_private.set_updated_at();

create or replace function app_private.can_access_campaign(
  p_organization_id uuid,
  p_campaign_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.campaigns as c
    join public.memberships as m
      on m.organization_id = c.organization_id
      and m.user_id = (select auth.uid())
      and m.status = 'active'
    where c.organization_id = p_organization_id
      and c.id = p_campaign_id
      and app_private.can_access_company(c.organization_id, c.company_id)
      and (
        m.role in ('platform_admin', 'org_admin', 'manager', 'auditor')
        or c.owner_user_id = (select auth.uid())
        or exists (
          select 1
          from public.campaign_assignments as ca
          where ca.campaign_id = c.id
            and ca.membership_id = m.id
        )
      )
  );
$$;

create or replace function app_private.can_edit_campaign(
  p_organization_id uuid,
  p_campaign_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.campaigns as c
    join public.memberships as m
      on m.organization_id = c.organization_id
      and m.user_id = (select auth.uid())
      and m.status = 'active'
    where c.organization_id = p_organization_id
      and c.id = p_campaign_id
      and app_private.can_access_company(c.organization_id, c.company_id)
      and (
        m.role in ('platform_admin', 'org_admin', 'manager')
        or c.owner_user_id = (select auth.uid())
        or exists (
          select 1
          from public.campaign_assignments as ca
          where ca.campaign_id = c.id
            and ca.membership_id = m.id
            and ca.assignment_role in ('owner', 'contributor')
        )
      )
  );
$$;

revoke all on function app_private.can_access_campaign(uuid, uuid)
  from public, anon;
revoke all on function app_private.can_edit_campaign(uuid, uuid)
  from public, anon;
grant execute on function app_private.can_access_campaign(uuid, uuid)
  to authenticated, service_role;
grant execute on function app_private.can_edit_campaign(uuid, uuid)
  to authenticated, service_role;

alter table public.campaigns enable row level security;
alter table public.campaign_assignments enable row level security;
alter table public.campaign_platforms enable row level security;
alter table public.campaign_metrics enable row level security;
alter table public.campaign_counters enable row level security;

create policy campaigns_select_authorized
  on public.campaigns for select
  to authenticated
  using ((select app_private.can_access_campaign(organization_id, id)));

create policy campaign_assignments_select_authorized
  on public.campaign_assignments for select
  to authenticated
  using ((
    select app_private.can_access_campaign(organization_id, campaign_id)
  ));

create policy campaign_platforms_select_authorized
  on public.campaign_platforms for select
  to authenticated
  using ((
    select app_private.can_access_campaign(organization_id, campaign_id)
  ));

create policy campaign_metrics_select_authorized
  on public.campaign_metrics for select
  to authenticated
  using ((
    select app_private.can_access_campaign(organization_id, campaign_id)
  ));

grant select on public.campaigns to authenticated;
grant select on public.campaign_assignments to authenticated;
grant select on public.campaign_platforms to authenticated;
grant select on public.campaign_metrics to authenticated;

create or replace view public.campaign_budget_totals_by_currency
with (security_invoker = true)
as
select
  organization_id,
  currency,
  count(*)::bigint as campaign_count,
  sum(budget)::numeric(18, 2) as total_budget
from public.campaigns
where status <> 'archived'
group by organization_id, currency;

grant select on public.campaign_budget_totals_by_currency to authenticated;

commit;
