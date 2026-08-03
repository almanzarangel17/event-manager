begin;

create or replace function app_private.user_can_access_company(
  p_organization_id uuid,
  p_company_id uuid,
  p_user_id uuid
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
      and m.user_id = p_user_id
      and m.status = 'active'
      and (
        m.scope_all_companies
        or m.role in ('platform_admin', 'org_admin', 'manager', 'auditor')
        or exists (
          select 1
          from public.membership_company_scopes as scope
          where scope.membership_id = m.id
            and scope.organization_id = p_organization_id
            and scope.company_id = p_company_id
        )
      )
  );
$$;

create or replace function app_private.validate_campaign_relations(
  p_organization_id uuid,
  p_company_id uuid,
  p_brand_id uuid,
  p_owner_user_id uuid,
  p_platform_ids uuid[]
)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not exists (
    select 1
    from public.companies
    where organization_id = p_organization_id
      and id = p_company_id
      and status = 'active'
  ) then
    raise exception 'company unavailable' using errcode = '22023';
  end if;

  if not exists (
    select 1
    from public.brands
    where organization_id = p_organization_id
      and company_id = p_company_id
      and id = p_brand_id
      and status = 'active'
  ) then
    raise exception 'brand does not belong to active company'
      using errcode = '22023';
  end if;

  if not app_private.user_can_access_company(
    p_organization_id,
    p_company_id,
    p_owner_user_id
  ) then
    raise exception 'owner cannot access company' using errcode = '22023';
  end if;

  if (
    select count(distinct platform_id)
    from unnest(coalesce(p_platform_ids, array[]::uuid[])) as platform_id
  ) <> (
    select count(*)
    from public.platforms
    where organization_id = p_organization_id
      and id = any(coalesce(p_platform_ids, array[]::uuid[]))
      and status = 'active'
  ) then
    raise exception 'platform unavailable' using errcode = '22023';
  end if;
end;
$$;

revoke all on function app_private.user_can_access_company(uuid, uuid, uuid)
  from public, anon;
revoke all on function app_private.validate_campaign_relations(
  uuid, uuid, uuid, uuid, uuid[]
) from public, anon;
grant execute on function app_private.user_can_access_company(uuid, uuid, uuid)
  to authenticated, service_role;
grant execute on function app_private.validate_campaign_relations(
  uuid, uuid, uuid, uuid, uuid[]
) to authenticated, service_role;

create or replace function public.create_campaign(
  p_organization_id uuid,
  p_company_id uuid,
  p_brand_id uuid,
  p_name public.nonempty_text,
  p_campaign_type public.nonempty_text,
  p_start_date date,
  p_end_date date,
  p_currency text,
  p_budget numeric,
  p_owner_user_id uuid,
  p_platform_ids uuid[] default array[]::uuid[]
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := (select auth.uid());
  v_id uuid;
  v_owner_membership_id uuid;
  v_year integer := extract(year from current_date)::integer;
  v_number integer;
  v_code text;
  v_name text := regexp_replace(btrim(p_name), '\s+', ' ', 'g');
  v_type text := regexp_replace(btrim(p_campaign_type), '\s+', ' ', 'g');
  v_currency text := upper(btrim(p_currency));
begin
  if not app_private.can_access_company(p_organization_id, p_company_id)
    or not exists (
      select 1
      from public.memberships
      where organization_id = p_organization_id
        and user_id = v_actor
        and status = 'active'
        and role in ('platform_admin', 'org_admin', 'manager', 'collaborator')
    )
  then
    raise exception 'not authorized' using errcode = '42501';
  end if;

  if p_end_date < p_start_date
    or p_budget < 0
    or v_currency !~ '^[A-Z]{3}$'
  then
    raise exception 'invalid campaign values' using errcode = '22023';
  end if;

  perform app_private.validate_campaign_relations(
    p_organization_id,
    p_company_id,
    p_brand_id,
    p_owner_user_id,
    p_platform_ids
  );

  select id into v_owner_membership_id
  from public.memberships
  where organization_id = p_organization_id
    and user_id = p_owner_user_id
    and status = 'active';

  insert into public.campaign_counters (
    organization_id, calendar_year, next_number
  )
  values (p_organization_id, v_year, 2)
  on conflict (organization_id, calendar_year)
  do update set next_number = public.campaign_counters.next_number + 1
  returning next_number - 1 into v_number;

  v_code := 'CMP-' || v_year::text || '-' || lpad(v_number::text, 6, '0');

  insert into public.campaigns (
    organization_id, company_id, brand_id, code, name, campaign_type,
    start_date, end_date, currency, budget, owner_user_id, created_by
  )
  values (
    p_organization_id, p_company_id, p_brand_id, v_code, v_name, v_type,
    p_start_date, p_end_date, v_currency, p_budget, p_owner_user_id, v_actor
  )
  returning id into v_id;

  insert into public.campaign_assignments (
    campaign_id, organization_id, membership_id, assignment_role, assigned_by
  )
  values (
    v_id, p_organization_id, v_owner_membership_id, 'owner', v_actor
  );

  insert into public.campaign_platforms (
    campaign_id, organization_id, platform_id, added_by
  )
  select v_id, p_organization_id, platform_id, v_actor
  from unnest(coalesce(p_platform_ids, array[]::uuid[])) as platform_id;

  insert into public.audit_events (
    organization_id, actor_user_id, action, entity_type, entity_id, after_data
  )
  values (
    p_organization_id, v_actor, 'campaign.created', 'campaign', v_id,
    jsonb_build_object(
      'code', v_code,
      'company_id', p_company_id,
      'brand_id', p_brand_id,
      'currency', v_currency,
      'budget', p_budget,
      'version', 1
    )
  );

  return v_id;
end;
$$;

create or replace function public.update_campaign(
  p_campaign_id uuid,
  p_expected_version integer,
  p_name public.nonempty_text,
  p_campaign_type public.nonempty_text,
  p_start_date date,
  p_end_date date,
  p_currency text,
  p_budget numeric,
  p_owner_user_id uuid,
  p_platform_ids uuid[] default array[]::uuid[]
)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_before public.campaigns%rowtype;
  v_actor uuid := (select auth.uid());
  v_owner_membership_id uuid;
  v_new_version integer;
  v_name text := regexp_replace(btrim(p_name), '\s+', ' ', 'g');
  v_type text := regexp_replace(btrim(p_campaign_type), '\s+', ' ', 'g');
  v_currency text := upper(btrim(p_currency));
begin
  select * into v_before
  from public.campaigns
  where id = p_campaign_id
  for update;

  if v_before.id is null
    or not app_private.can_edit_campaign(
      v_before.organization_id,
      v_before.id
    )
  then
    raise exception 'not authorized' using errcode = '42501';
  end if;

  if v_before.version <> p_expected_version then
    raise exception 'campaign_version_conflict' using errcode = '40001';
  end if;

  if v_before.status <> 'draft' then
    raise exception 'campaign is not editable' using errcode = '55000';
  end if;

  if p_end_date < p_start_date
    or p_budget < 0
    or v_currency !~ '^[A-Z]{3}$'
  then
    raise exception 'invalid campaign values' using errcode = '22023';
  end if;

  perform app_private.validate_campaign_relations(
    v_before.organization_id,
    v_before.company_id,
    v_before.brand_id,
    p_owner_user_id,
    p_platform_ids
  );

  select id into v_owner_membership_id
  from public.memberships
  where organization_id = v_before.organization_id
    and user_id = p_owner_user_id
    and status = 'active';

  update public.campaigns
  set
    name = v_name,
    campaign_type = v_type,
    start_date = p_start_date,
    end_date = p_end_date,
    currency = v_currency,
    budget = p_budget,
    owner_user_id = p_owner_user_id,
    version = version + 1
  where id = p_campaign_id
  returning version into v_new_version;

  delete from public.campaign_assignments
  where campaign_id = p_campaign_id
    and assignment_role = 'owner';
  insert into public.campaign_assignments (
    campaign_id, organization_id, membership_id, assignment_role, assigned_by
  )
  values (
    p_campaign_id, v_before.organization_id, v_owner_membership_id,
    'owner', v_actor
  )
  on conflict (campaign_id, membership_id)
  do update set assignment_role = 'owner', assigned_by = excluded.assigned_by;

  delete from public.campaign_platforms where campaign_id = p_campaign_id;
  insert into public.campaign_platforms (
    campaign_id, organization_id, platform_id, added_by
  )
  select p_campaign_id, v_before.organization_id, platform_id, v_actor
  from unnest(coalesce(p_platform_ids, array[]::uuid[])) as platform_id;

  insert into public.audit_events (
    organization_id, actor_user_id, action, entity_type, entity_id,
    before_data, after_data
  )
  values (
    v_before.organization_id, v_actor, 'campaign.updated', 'campaign',
    p_campaign_id,
    jsonb_build_object(
      'name', v_before.name,
      'budget', v_before.budget,
      'currency', v_before.currency,
      'version', v_before.version
    ),
    jsonb_build_object(
      'name', v_name,
      'budget', p_budget,
      'currency', v_currency,
      'version', v_new_version
    )
  );

  return v_new_version;
end;
$$;

create or replace function public.transition_campaign(
  p_campaign_id uuid,
  p_expected_version integer,
  p_target public.campaign_status,
  p_reason public.nonempty_text
)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_before public.campaigns%rowtype;
  v_actor uuid := (select auth.uid());
  v_allowed boolean := false;
  v_new_version integer;
begin
  select * into v_before
  from public.campaigns
  where id = p_campaign_id
  for update;

  if v_before.id is null
    or not app_private.can_edit_campaign(
      v_before.organization_id,
      v_before.id
    )
  then
    raise exception 'not authorized' using errcode = '42501';
  end if;

  if v_before.version <> p_expected_version then
    raise exception 'campaign_version_conflict' using errcode = '40001';
  end if;

  v_allowed := case v_before.status
    when 'draft' then p_target in ('pending_approval', 'archived')
    when 'pending_approval' then p_target in ('approved', 'draft', 'cancelled')
    when 'approved' then p_target in ('scheduled', 'active', 'cancelled')
    when 'scheduled' then p_target in ('active', 'cancelled')
    when 'active' then p_target in ('paused', 'completed', 'cancelled')
    when 'paused' then p_target in ('active', 'completed', 'cancelled')
    when 'completed' then p_target = 'archived'
    when 'cancelled' then p_target = 'archived'
    else false
  end;

  if not v_allowed then
    raise exception 'invalid campaign transition' using errcode = '22023';
  end if;

  update public.campaigns
  set
    status = p_target,
    archived_at = case when p_target = 'archived' then now() else null end,
    version = version + 1
  where id = p_campaign_id
  returning version into v_new_version;

  insert into public.audit_events (
    organization_id, actor_user_id, action, entity_type, entity_id,
    before_data, after_data
  )
  values (
    v_before.organization_id, v_actor, 'campaign.transitioned', 'campaign',
    p_campaign_id,
    jsonb_build_object('status', v_before.status, 'version', v_before.version),
    jsonb_build_object(
      'status', p_target,
      'version', v_new_version,
      'reason', p_reason
    )
  );

  return v_new_version;
end;
$$;

create or replace function public.reopen_campaign(
  p_campaign_id uuid,
  p_expected_version integer,
  p_reason public.nonempty_text
)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_before public.campaigns%rowtype;
  v_actor uuid := (select auth.uid());
  v_new_version integer;
begin
  select * into v_before
  from public.campaigns
  where id = p_campaign_id
  for update;

  if v_before.id is null
    or coalesce((select auth.jwt() ->> 'aal'), 'aal1') <> 'aal2'
    or not app_private.has_org_role(
      v_before.organization_id,
      array['platform_admin', 'org_admin', 'manager']::public.app_role[]
    )
  then
    raise exception 'not authorized' using errcode = '42501';
  end if;

  if v_before.version <> p_expected_version then
    raise exception 'campaign_version_conflict' using errcode = '40001';
  end if;

  if v_before.status not in ('completed', 'cancelled', 'archived') then
    raise exception 'campaign cannot be reopened' using errcode = '22023';
  end if;

  update public.campaigns
  set status = 'draft', archived_at = null, version = version + 1
  where id = p_campaign_id
  returning version into v_new_version;

  insert into public.audit_events (
    organization_id, actor_user_id, action, entity_type, entity_id,
    before_data, after_data
  )
  values (
    v_before.organization_id, v_actor, 'campaign.reopened', 'campaign',
    p_campaign_id,
    jsonb_build_object('status', v_before.status, 'version', v_before.version),
    jsonb_build_object(
      'status', 'draft',
      'version', v_new_version,
      'reason', p_reason
    )
  );

  return v_new_version;
end;
$$;

create or replace function public.record_campaign_metric(
  p_campaign_id uuid,
  p_platform_id uuid,
  p_period_start date,
  p_period_end date,
  p_as_of_date date,
  p_source public.nonempty_text,
  p_spend numeric,
  p_impressions bigint,
  p_clicks bigint,
  p_leads bigint,
  p_acquisitions bigint,
  p_conversions bigint,
  p_revenue numeric
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_campaign public.campaigns%rowtype;
  v_actor uuid := (select auth.uid());
  v_id uuid;
begin
  select * into v_campaign
  from public.campaigns
  where id = p_campaign_id;

  if v_campaign.id is null
    or not app_private.can_edit_campaign(
      v_campaign.organization_id,
      v_campaign.id
    )
  then
    raise exception 'not authorized' using errcode = '42501';
  end if;

  if v_campaign.status not in ('active', 'paused', 'completed') then
    raise exception 'campaign does not accept metrics' using errcode = '55000';
  end if;

  if p_platform_id is not null and not exists (
    select 1 from public.campaign_platforms
    where campaign_id = p_campaign_id
      and platform_id = p_platform_id
  ) then
    raise exception 'platform is not assigned to campaign'
      using errcode = '22023';
  end if;

  insert into public.campaign_metrics (
    organization_id, campaign_id, platform_id, period_start, period_end,
    as_of_date, source, currency, spend, impressions, clicks, leads,
    acquisitions, conversions, revenue, created_by
  )
  values (
    v_campaign.organization_id, v_campaign.id, p_platform_id,
    p_period_start, p_period_end, p_as_of_date,
    regexp_replace(btrim(p_source), '\s+', ' ', 'g'),
    v_campaign.currency, p_spend, p_impressions, p_clicks, p_leads,
    p_acquisitions, p_conversions, p_revenue, v_actor
  )
  returning id into v_id;

  insert into public.audit_events (
    organization_id, actor_user_id, action, entity_type, entity_id, after_data
  )
  values (
    v_campaign.organization_id, v_actor, 'campaign.metric_recorded',
    'campaign_metric', v_id,
    jsonb_build_object(
      'campaign_id', v_campaign.id,
      'period_start', p_period_start,
      'period_end', p_period_end,
      'as_of_date', p_as_of_date,
      'currency', v_campaign.currency
    )
  );

  return v_id;
end;
$$;

revoke all on function public.create_campaign(
  uuid, uuid, uuid, public.nonempty_text, public.nonempty_text,
  date, date, text, numeric, uuid, uuid[]
) from public, anon;
revoke all on function public.update_campaign(
  uuid, integer, public.nonempty_text, public.nonempty_text,
  date, date, text, numeric, uuid, uuid[]
) from public, anon;
revoke all on function public.transition_campaign(
  uuid, integer, public.campaign_status, public.nonempty_text
) from public, anon;
revoke all on function public.reopen_campaign(
  uuid, integer, public.nonempty_text
) from public, anon;
revoke all on function public.record_campaign_metric(
  uuid, uuid, date, date, date, public.nonempty_text, numeric,
  bigint, bigint, bigint, bigint, bigint, numeric
) from public, anon;

grant execute on function public.create_campaign(
  uuid, uuid, uuid, public.nonempty_text, public.nonempty_text,
  date, date, text, numeric, uuid, uuid[]
) to authenticated;
grant execute on function public.update_campaign(
  uuid, integer, public.nonempty_text, public.nonempty_text,
  date, date, text, numeric, uuid, uuid[]
) to authenticated;
grant execute on function public.transition_campaign(
  uuid, integer, public.campaign_status, public.nonempty_text
) to authenticated;
grant execute on function public.reopen_campaign(
  uuid, integer, public.nonempty_text
) to authenticated;
grant execute on function public.record_campaign_metric(
  uuid, uuid, date, date, date, public.nonempty_text, numeric,
  bigint, bigint, bigint, bigint, bigint, numeric
) to authenticated;

commit;
