begin;

create type public.change_request_status as enum (
  'draft',
  'submitted',
  'in_review',
  'returned',
  'approved',
  'rejected',
  'conflict',
  'applied',
  'cancelled'
);

create type public.change_risk_level as enum ('low', 'medium', 'high');
create type public.approval_step_status as enum (
  'pending',
  'approved',
  'rejected',
  'returned',
  'cancelled'
);
create type public.approval_decision_type as enum (
  'approved',
  'rejected',
  'returned',
  'reassigned'
);

create table public.approval_rules (
  organization_id uuid primary key references public.organizations(id)
    on delete cascade,
  budget_double_approval_percent numeric(7, 4) not null default 20
    check (budget_double_approval_percent >= 0),
  default_due_hours integer not null default 48
    check (default_due_hours between 1 and 720),
  updated_by uuid references auth.users(id) on delete set null,
  updated_at timestamptz not null default now()
);

create table public.change_requests (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null,
  campaign_id uuid not null,
  requester_user_id uuid not null references auth.users(id) on delete restrict,
  status public.change_request_status not null default 'draft',
  risk_level public.change_risk_level not null default 'low',
  required_approvals integer not null default 1
    check (required_approvals between 1 and 5),
  current_revision_number integer not null default 1
    check (current_revision_number > 0),
  base_campaign_version integer not null check (base_campaign_version > 0),
  reason public.nonempty_text not null,
  submitted_at timestamptz,
  resolved_at timestamptz,
  applied_at timestamptz,
  conflict_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (organization_id, campaign_id)
    references public.campaigns(organization_id, id) on delete restrict
);

create index change_requests_campaign_status_idx
  on public.change_requests (campaign_id, status, created_at desc);
create index change_requests_requester_status_idx
  on public.change_requests (requester_user_id, status, created_at desc);

create table public.change_request_revisions (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null,
  change_request_id uuid not null references public.change_requests(id)
    on delete cascade,
  revision_number integer not null check (revision_number > 0),
  base_campaign_version integer not null check (base_campaign_version > 0),
  reason public.nonempty_text not null,
  created_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  submitted_at timestamptz,
  unique (change_request_id, revision_number),
  unique (organization_id, id)
);

create index change_request_revisions_request_idx
  on public.change_request_revisions (
    change_request_id,
    revision_number desc
  );

create table public.change_request_fields (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null,
  revision_id uuid not null,
  field_name text not null,
  previous_value jsonb not null,
  proposed_value jsonb not null,
  created_at timestamptz not null default now(),
  foreign key (organization_id, revision_id)
    references public.change_request_revisions(organization_id, id)
    on delete cascade,
  unique (revision_id, field_name),
  constraint change_request_fields_allowed check (
    field_name in (
      'name',
      'campaign_type',
      'start_date',
      'end_date',
      'currency',
      'budget',
      'owner_user_id'
    )
  ),
  constraint change_request_fields_changed check (
    previous_value is distinct from proposed_value
  )
);

create index change_request_fields_revision_idx
  on public.change_request_fields (revision_id, field_name);

create table public.approval_steps (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null,
  change_request_id uuid not null references public.change_requests(id)
    on delete cascade,
  revision_id uuid not null,
  step_number integer not null check (step_number > 0),
  approver_user_id uuid not null references auth.users(id) on delete restrict,
  status public.approval_step_status not null default 'pending',
  assigned_by uuid not null references auth.users(id) on delete restrict,
  assigned_at timestamptz not null default now(),
  due_at timestamptz not null,
  decided_at timestamptz,
  foreign key (organization_id, revision_id)
    references public.change_request_revisions(organization_id, id)
    on delete cascade,
  unique (revision_id, step_number),
  unique (revision_id, approver_user_id),
  unique (organization_id, id)
);

create index approval_steps_approver_pending_idx
  on public.approval_steps (approver_user_id, status, due_at);

create table public.approval_decisions (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null,
  approval_step_id uuid not null,
  revision_id uuid not null,
  decision public.approval_decision_type not null,
  actor_user_id uuid not null references auth.users(id) on delete restrict,
  reason public.nonempty_text not null,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  foreign key (organization_id, approval_step_id)
    references public.approval_steps(organization_id, id) on delete restrict,
  foreign key (organization_id, revision_id)
    references public.change_request_revisions(organization_id, id)
    on delete restrict
);

create index approval_decisions_step_created_idx
  on public.approval_decisions (approval_step_id, created_at);

create table public.idempotency_keys (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id)
    on delete cascade,
  actor_user_id uuid not null references auth.users(id) on delete cascade,
  operation public.nonempty_text not null,
  idempotency_key uuid not null,
  request_hash text not null,
  response_data jsonb not null,
  created_at timestamptz not null default now(),
  unique (organization_id, actor_user_id, operation, idempotency_key)
);

create index idempotency_keys_created_idx
  on public.idempotency_keys (created_at);

create trigger change_requests_set_updated_at
  before update on public.change_requests
  for each row execute function app_private.set_updated_at();

create or replace function app_private.prevent_append_only_mutation()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  raise exception 'append-only record cannot be changed'
    using errcode = '42501';
end;
$$;

revoke all on function app_private.prevent_append_only_mutation()
  from public, anon, authenticated;

create trigger change_request_revisions_append_only
  before update or delete on public.change_request_revisions
  for each row execute function app_private.prevent_append_only_mutation();
create trigger change_request_fields_append_only
  before update or delete on public.change_request_fields
  for each row execute function app_private.prevent_append_only_mutation();
create trigger approval_decisions_append_only
  before update or delete on public.approval_decisions
  for each row execute function app_private.prevent_append_only_mutation();

insert into public.approval_rules (
  organization_id,
  budget_double_approval_percent
)
select id, 20 from public.organizations
on conflict (organization_id) do nothing;

alter table public.approval_rules enable row level security;
alter table public.change_requests enable row level security;
alter table public.change_request_revisions enable row level security;
alter table public.change_request_fields enable row level security;
alter table public.approval_steps enable row level security;
alter table public.approval_decisions enable row level security;
alter table public.idempotency_keys enable row level security;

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
    from public.campaigns as campaign
    join public.memberships as membership
      on membership.organization_id = campaign.organization_id
      and membership.user_id = (select auth.uid())
      and membership.status = 'active'
    where campaign.organization_id = p_organization_id
      and campaign.id = p_campaign_id
      and (
        (
          app_private.can_access_company(
            campaign.organization_id,
            campaign.company_id
          )
          and (
            membership.role in (
              'platform_admin', 'org_admin', 'manager', 'auditor'
            )
            or campaign.owner_user_id = (select auth.uid())
            or exists (
              select 1
              from public.campaign_assignments as assignment
              where assignment.campaign_id = campaign.id
                and assignment.membership_id = membership.id
            )
          )
        )
        or exists (
          select 1
          from public.change_requests as request
          join public.approval_steps as step
            on step.change_request_id = request.id
          where request.campaign_id = campaign.id
            and step.approver_user_id = (select auth.uid())
        )
      )
  );
$$;

create or replace function app_private.can_access_change_request(
  p_change_request_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.change_requests as request
    where request.id = p_change_request_id
      and (
        request.requester_user_id = (select auth.uid())
        or app_private.can_access_campaign(
          request.organization_id,
          request.campaign_id
        )
        or exists (
          select 1
          from public.approval_steps as step
          where step.change_request_id = request.id
            and step.approver_user_id = (select auth.uid())
        )
      )
  );
$$;

revoke all on function app_private.can_access_change_request(uuid)
  from public, anon;
grant execute on function app_private.can_access_change_request(uuid)
  to authenticated, service_role;

create policy approval_rules_select_member
  on public.approval_rules for select
  to authenticated
  using ((select app_private.is_org_member(organization_id)));

create policy change_requests_select_campaign_access
  on public.change_requests for select
  to authenticated
  using ((select app_private.can_access_change_request(id)));

create policy change_request_revisions_select_request_access
  on public.change_request_revisions for select
  to authenticated
  using ((select app_private.can_access_change_request(change_request_id)));

create policy change_request_fields_select_revision_access
  on public.change_request_fields for select
  to authenticated
  using (
    exists (
      select 1
      from public.change_request_revisions as revision
      where revision.id = change_request_fields.revision_id
        and app_private.can_access_change_request(revision.change_request_id)
    )
  );

create policy approval_steps_select_request_access
  on public.approval_steps for select
  to authenticated
  using (
    approver_user_id = (select auth.uid())
    or (select app_private.can_access_change_request(change_request_id))
  );

create policy approval_decisions_select_request_access
  on public.approval_decisions for select
  to authenticated
  using (
    exists (
      select 1
      from public.approval_steps as step
      where step.id = approval_step_id
        and (
          step.approver_user_id = (select auth.uid())
          or app_private.can_access_change_request(step.change_request_id)
        )
    )
  );

grant select on public.approval_rules to authenticated;
grant select on public.change_requests to authenticated;
grant select on public.change_request_revisions to authenticated;
grant select on public.change_request_fields to authenticated;
grant select on public.approval_steps to authenticated;
grant select on public.approval_decisions to authenticated;

commit;
