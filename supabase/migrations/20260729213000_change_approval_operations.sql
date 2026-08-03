begin;

create or replace function app_private.change_snapshot(
  p_campaign public.campaigns
)
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select jsonb_build_object(
    'name', to_jsonb(p_campaign.name::text),
    'campaign_type', to_jsonb(p_campaign.campaign_type::text),
    'start_date', to_jsonb(p_campaign.start_date::text),
    'end_date', to_jsonb(p_campaign.end_date::text),
    'currency', to_jsonb(p_campaign.currency),
    'budget', to_jsonb(p_campaign.budget),
    'owner_user_id', to_jsonb(p_campaign.owner_user_id::text)
  );
$$;

create or replace function app_private.validate_change_payload(
  p_campaign public.campaigns,
  p_changes jsonb
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_allowed constant text[] := array[
    'name', 'campaign_type', 'start_date', 'end_date',
    'currency', 'budget', 'owner_user_id'
  ];
  v_snapshot jsonb := app_private.change_snapshot(p_campaign);
  v_normalized jsonb := '{}'::jsonb;
  v_key text;
  v_value jsonb;
  v_text text;
  v_start date := p_campaign.start_date;
  v_end date := p_campaign.end_date;
  v_budget numeric := p_campaign.budget;
  v_currency text := p_campaign.currency;
  v_owner uuid := p_campaign.owner_user_id;
begin
  if p_changes is null
    or jsonb_typeof(p_changes) <> 'object'
    or p_changes = '{}'::jsonb
  then
    raise exception 'changes must be a non-empty object' using errcode = '22023';
  end if;

  for v_key, v_value in select * from jsonb_each(p_changes)
  loop
    if not (v_key = any(v_allowed)) or v_value = 'null'::jsonb then
      raise exception 'unsupported or null change field: %', v_key
        using errcode = '22023';
    end if;

    v_text := case
      when jsonb_typeof(v_value) = 'string' then v_value #>> '{}'
      else v_value::text
    end;

    begin
      case v_key
        when 'name' then
          v_text := regexp_replace(btrim(v_text), '\s+', ' ', 'g');
          if v_text = '' then raise exception 'empty name'; end if;
          v_value := to_jsonb(v_text);
        when 'campaign_type' then
          v_text := regexp_replace(btrim(v_text), '\s+', ' ', 'g');
          if v_text = '' then raise exception 'empty campaign type'; end if;
          v_value := to_jsonb(v_text);
        when 'start_date' then
          v_start := v_text::date;
          v_value := to_jsonb(v_start::text);
        when 'end_date' then
          v_end := v_text::date;
          v_value := to_jsonb(v_end::text);
        when 'currency' then
          v_currency := upper(btrim(v_text));
          if v_currency !~ '^[A-Z]{3}$' then
            raise exception 'invalid currency';
          end if;
          v_value := to_jsonb(v_currency);
        when 'budget' then
          v_budget := v_text::numeric;
          if v_budget < 0 then raise exception 'negative budget'; end if;
          v_value := to_jsonb(v_budget);
        when 'owner_user_id' then
          v_owner := v_text::uuid;
          v_value := to_jsonb(v_owner::text);
      end case;
    exception when others then
      raise exception 'invalid value for change field: %', v_key
        using errcode = '22023';
    end;

    if v_snapshot -> v_key is distinct from v_value then
      v_normalized := v_normalized || jsonb_build_object(v_key, v_value);
    end if;
  end loop;

  if v_normalized = '{}'::jsonb then
    raise exception 'request contains no effective changes' using errcode = '22023';
  end if;

  if v_end < v_start then
    raise exception 'end date precedes start date' using errcode = '22023';
  end if;

  if not app_private.user_can_access_company(
    p_campaign.organization_id,
    p_campaign.company_id,
    v_owner
  ) then
    raise exception 'owner cannot access company' using errcode = '22023';
  end if;

  return v_normalized;
end;
$$;

create or replace function app_private.change_routing(
  p_campaign public.campaigns,
  p_changes jsonb
)
returns table (
  risk_level public.change_risk_level,
  required_approvals integer
)
language sql
stable
security definer
set search_path = ''
as $$
  with proposed as (
    select
      case when p_changes ? 'budget'
        then (p_changes ->> 'budget')::numeric
        else p_campaign.budget
      end as budget,
      coalesce(
        (
          select budget_double_approval_percent
          from public.approval_rules
          where organization_id = p_campaign.organization_id
        ),
        20
      ) as threshold
  )
  select
    case
      when proposed.budget > p_campaign.budget
        and (
          p_campaign.budget = 0
          or (
            (proposed.budget - p_campaign.budget)
            / nullif(p_campaign.budget, 0) * 100
          ) > proposed.threshold
        )
        then 'high'::public.change_risk_level
      when p_changes ?| array['budget', 'end_date', 'owner_user_id']
        then 'medium'::public.change_risk_level
      else 'low'::public.change_risk_level
    end,
    case
      when proposed.budget > p_campaign.budget
        and (
          p_campaign.budget = 0
          or (
            (proposed.budget - p_campaign.budget)
            / nullif(p_campaign.budget, 0) * 100
          ) > proposed.threshold
        )
        then 2
      else 1
    end
  from proposed;
$$;

create or replace function app_private.insert_change_revision(
  p_request_id uuid,
  p_revision_number integer,
  p_campaign public.campaigns,
  p_reason public.nonempty_text,
  p_actor uuid,
  p_changes jsonb
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_revision_id uuid;
  v_snapshot jsonb := app_private.change_snapshot(p_campaign);
begin
  insert into public.change_request_revisions (
    organization_id, change_request_id, revision_number,
    base_campaign_version, reason, created_by
  )
  values (
    p_campaign.organization_id, p_request_id, p_revision_number,
    p_campaign.version, p_reason, p_actor
  )
  returning id into v_revision_id;

  insert into public.change_request_fields (
    organization_id, revision_id, field_name, previous_value, proposed_value
  )
  select
    p_campaign.organization_id, v_revision_id, field.key,
    v_snapshot -> field.key, field.value
  from jsonb_each(p_changes) as field;

  return v_revision_id;
end;
$$;

revoke all on function app_private.change_snapshot(public.campaigns)
  from public, anon, authenticated;
revoke all on function app_private.validate_change_payload(
  public.campaigns, jsonb
) from public, anon, authenticated;
revoke all on function app_private.change_routing(public.campaigns, jsonb)
  from public, anon, authenticated;
revoke all on function app_private.insert_change_revision(
  uuid, integer, public.campaigns, public.nonempty_text, uuid, jsonb
) from public, anon, authenticated;

create or replace function public.create_change_request(
  p_campaign_id uuid,
  p_reason public.nonempty_text,
  p_changes jsonb
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := (select auth.uid());
  v_campaign public.campaigns%rowtype;
  v_request_id uuid;
  v_changes jsonb;
  v_risk public.change_risk_level;
  v_required integer;
begin
  select * into v_campaign
  from public.campaigns where id = p_campaign_id for share;

  if v_campaign.id is null
    or not app_private.can_edit_campaign(
      v_campaign.organization_id, v_campaign.id
    )
  then
    raise exception 'not authorized' using errcode = '42501';
  end if;

  if v_campaign.status = 'archived' then
    raise exception 'archived campaign cannot change' using errcode = '55000';
  end if;

  v_changes := app_private.validate_change_payload(v_campaign, p_changes);
  select * into v_risk, v_required
  from app_private.change_routing(v_campaign, v_changes);

  insert into public.change_requests (
    organization_id, campaign_id, requester_user_id, risk_level,
    required_approvals, base_campaign_version, reason
  )
  values (
    v_campaign.organization_id, v_campaign.id, v_actor, v_risk,
    v_required, v_campaign.version, p_reason
  )
  returning id into v_request_id;

  perform app_private.insert_change_revision(
    v_request_id, 1, v_campaign, p_reason, v_actor, v_changes
  );

  insert into public.audit_events (
    organization_id, actor_user_id, action, entity_type, entity_id, after_data
  )
  values (
    v_campaign.organization_id, v_actor, 'change_request.created',
    'change_request', v_request_id,
    jsonb_build_object(
      'campaign_id', v_campaign.id,
      'base_campaign_version', v_campaign.version,
      'risk_level', v_risk,
      'required_approvals', v_required,
      'fields', (select jsonb_agg(key order by key) from jsonb_each(v_changes))
    )
  );

  return v_request_id;
end;
$$;

create or replace function public.revise_change_request(
  p_change_request_id uuid,
  p_reason public.nonempty_text,
  p_changes jsonb
)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := (select auth.uid());
  v_request public.change_requests%rowtype;
  v_campaign public.campaigns%rowtype;
  v_changes jsonb;
  v_risk public.change_risk_level;
  v_required integer;
  v_next integer;
begin
  select * into v_request
  from public.change_requests
  where id = p_change_request_id
  for update;

  if v_request.id is null
    or v_request.requester_user_id <> v_actor
    or v_request.status <> 'returned'
  then
    raise exception 'request cannot be revised' using errcode = '42501';
  end if;

  select * into v_campaign
  from public.campaigns where id = v_request.campaign_id for share;

  v_changes := app_private.validate_change_payload(v_campaign, p_changes);
  select * into v_risk, v_required
  from app_private.change_routing(v_campaign, v_changes);
  v_next := v_request.current_revision_number + 1;

  perform app_private.insert_change_revision(
    v_request.id, v_next, v_campaign, p_reason, v_actor, v_changes
  );

  update public.change_requests
  set
    status = 'draft',
    risk_level = v_risk,
    required_approvals = v_required,
    current_revision_number = v_next,
    base_campaign_version = v_campaign.version,
    reason = p_reason,
    submitted_at = null,
    resolved_at = null
  where id = v_request.id;

  insert into public.audit_events (
    organization_id, actor_user_id, action, entity_type, entity_id,
    before_data, after_data
  )
  values (
    v_request.organization_id, v_actor, 'change_request.revised',
    'change_request', v_request.id,
    jsonb_build_object('revision', v_request.current_revision_number),
    jsonb_build_object(
      'revision', v_next, 'risk_level', v_risk,
      'required_approvals', v_required
    )
  );

  return v_next;
end;
$$;

create or replace function public.submit_change_request(
  p_change_request_id uuid
)
returns public.change_request_status
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := (select auth.uid());
  v_request public.change_requests%rowtype;
  v_revision_id uuid;
  v_due_hours integer;
  v_assigned integer;
begin
  select * into v_request
  from public.change_requests
  where id = p_change_request_id
  for update;

  if v_request.id is null
    or v_request.requester_user_id <> v_actor
    or v_request.status <> 'draft'
  then
    raise exception 'request cannot be submitted' using errcode = '42501';
  end if;

  select id into v_revision_id
  from public.change_request_revisions
  where change_request_id = v_request.id
    and revision_number = v_request.current_revision_number;

  select coalesce(default_due_hours, 48) into v_due_hours
  from public.approval_rules
  where organization_id = v_request.organization_id;
  v_due_hours := coalesce(v_due_hours, 48);

  insert into public.approval_steps (
    organization_id, change_request_id, revision_id, step_number,
    approver_user_id, assigned_by, due_at
  )
  select
    v_request.organization_id, v_request.id, v_revision_id,
    eligible.step_number, eligible.user_id, v_actor,
    now() + make_interval(hours => v_due_hours)
  from (
    select
      membership.user_id,
      row_number() over (
        order by
          case membership.role
            when 'approver' then 1
            when 'manager' then 2
            when 'org_admin' then 3
            else 4
          end,
          membership.created_at,
          membership.user_id
      )::integer as step_number
    from public.memberships as membership
    where membership.organization_id = v_request.organization_id
      and membership.status = 'active'
      and membership.role in (
        'approver', 'manager', 'org_admin', 'platform_admin'
      )
      and membership.user_id <> v_request.requester_user_id
  ) as eligible
  where eligible.step_number <= v_request.required_approvals;

  get diagnostics v_assigned = row_count;
  if v_assigned <> v_request.required_approvals then
    raise exception 'insufficient independent approvers' using errcode = '55000';
  end if;

  update public.change_requests
  set status = 'in_review', submitted_at = now()
  where id = v_request.id;

  insert into public.audit_events (
    organization_id, actor_user_id, action, entity_type, entity_id, after_data
  )
  values (
    v_request.organization_id, v_actor, 'change_request.submitted',
    'change_request', v_request.id,
    jsonb_build_object(
      'revision', v_request.current_revision_number,
      'required_approvals', v_request.required_approvals
    )
  );

  return 'in_review'::public.change_request_status;
end;
$$;

create or replace function public.decide_approval_step(
  p_approval_step_id uuid,
  p_decision public.approval_decision_type,
  p_reason public.nonempty_text
)
returns public.change_request_status
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := (select auth.uid());
  v_step public.approval_steps%rowtype;
  v_request public.change_requests%rowtype;
  v_status public.change_request_status;
begin
  if coalesce((select auth.jwt() ->> 'aal'), 'aal1') <> 'aal2' then
    raise exception 'mfa_required' using errcode = '42501';
  end if;
  if p_decision not in ('approved', 'rejected', 'returned') then
    raise exception 'invalid approval decision' using errcode = '22023';
  end if;

  select * into v_step
  from public.approval_steps
  where id = p_approval_step_id
  for update;
  select * into v_request
  from public.change_requests
  where id = v_step.change_request_id
  for update;

  if v_step.id is null
    or v_step.approver_user_id <> v_actor
    or v_step.status <> 'pending'
    or v_step.revision_id <> (
      select id
      from public.change_request_revisions
      where change_request_id = v_request.id
        and revision_number = v_request.current_revision_number
    )
  then
    raise exception 'approval step unavailable' using errcode = '42501';
  end if;
  if v_request.requester_user_id = v_actor then
    raise exception 'self_approval_forbidden' using errcode = '42501';
  end if;
  if v_request.status <> 'in_review' then
    raise exception 'request is not under review' using errcode = '55000';
  end if;

  insert into public.approval_decisions (
    organization_id, approval_step_id, revision_id,
    decision, actor_user_id, reason
  )
  values (
    v_step.organization_id, v_step.id, v_step.revision_id,
    p_decision, v_actor, p_reason
  );

  update public.approval_steps
  set
    status = p_decision::text::public.approval_step_status,
    decided_at = now()
  where id = v_step.id;

  if p_decision = 'rejected' then
    v_status := 'rejected';
  elsif p_decision = 'returned' then
    v_status := 'returned';
  elsif (
    select count(distinct approver_user_id)
    from public.approval_steps
    where revision_id = v_step.revision_id
      and status = 'approved'
  ) >= v_request.required_approvals then
    v_status := 'approved';
  else
    v_status := 'in_review';
  end if;

  if v_status in ('rejected', 'returned', 'approved') then
    update public.change_requests
    set status = v_status, resolved_at = now()
    where id = v_request.id;
  end if;

  if v_status in ('rejected', 'returned') then
    update public.approval_steps
    set status = 'cancelled'
    where revision_id = v_step.revision_id
      and status = 'pending';
  end if;

  insert into public.audit_events (
    organization_id, actor_user_id, action, entity_type, entity_id, after_data
  )
  values (
    v_request.organization_id, v_actor,
    'approval.' || p_decision::text, 'change_request', v_request.id,
    jsonb_build_object(
      'approval_step_id', v_step.id,
      'revision', v_request.current_revision_number,
      'request_status', v_status,
      'reason', p_reason
    )
  );

  return v_status;
end;
$$;

create or replace function public.reassign_approval_step(
  p_approval_step_id uuid,
  p_new_approver_user_id uuid,
  p_reason public.nonempty_text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := (select auth.uid());
  v_step public.approval_steps%rowtype;
  v_request public.change_requests%rowtype;
begin
  if coalesce((select auth.jwt() ->> 'aal'), 'aal1') <> 'aal2' then
    raise exception 'mfa_required' using errcode = '42501';
  end if;

  select * into v_step
  from public.approval_steps where id = p_approval_step_id for update;
  select * into v_request
  from public.change_requests where id = v_step.change_request_id for update;

  if v_step.id is null
    or v_step.status <> 'pending'
    or v_request.status <> 'in_review'
    or not app_private.has_org_role(
      v_step.organization_id,
      array['platform_admin', 'org_admin']::public.app_role[]
    )
  then
    raise exception 'step cannot be reassigned' using errcode = '42501';
  end if;

  if p_new_approver_user_id = v_request.requester_user_id
    or p_new_approver_user_id = v_step.approver_user_id
    or not exists (
      select 1 from public.memberships
      where organization_id = v_step.organization_id
        and user_id = p_new_approver_user_id
        and status = 'active'
        and role in ('approver', 'manager', 'org_admin', 'platform_admin')
    )
    or exists (
      select 1 from public.approval_steps
      where revision_id = v_step.revision_id
        and approver_user_id = p_new_approver_user_id
        and id <> v_step.id
    )
  then
    raise exception 'new approver is not eligible' using errcode = '22023';
  end if;

  insert into public.approval_decisions (
    organization_id, approval_step_id, revision_id, decision,
    actor_user_id, reason, metadata
  )
  values (
    v_step.organization_id, v_step.id, v_step.revision_id, 'reassigned',
    v_actor, p_reason,
    jsonb_build_object(
      'previous_approver_user_id', v_step.approver_user_id,
      'new_approver_user_id', p_new_approver_user_id
    )
  );

  update public.approval_steps
  set
    approver_user_id = p_new_approver_user_id,
    assigned_by = v_actor,
    assigned_at = now()
  where id = v_step.id;

  insert into public.audit_events (
    organization_id, actor_user_id, action, entity_type, entity_id,
    before_data, after_data
  )
  values (
    v_step.organization_id, v_actor, 'approval.reassigned',
    'approval_step', v_step.id,
    jsonb_build_object('approver_user_id', v_step.approver_user_id),
    jsonb_build_object(
      'approver_user_id', p_new_approver_user_id,
      'reason', p_reason
    )
  );

  return p_new_approver_user_id;
end;
$$;

create or replace function public.apply_change_request(
  p_change_request_id uuid,
  p_expected_campaign_version integer,
  p_idempotency_key uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := (select auth.uid());
  v_request public.change_requests%rowtype;
  v_campaign public.campaigns%rowtype;
  v_revision_id uuid;
  v_changes jsonb;
  v_hash text;
  v_existing public.idempotency_keys%rowtype;
  v_response jsonb;
  v_name text;
  v_type text;
  v_start date;
  v_end date;
  v_currency text;
  v_budget numeric;
  v_owner uuid;
  v_owner_membership_id uuid;
  v_approved integer;
begin
  select * into v_request
  from public.change_requests
  where id = p_change_request_id
  for update;

  if v_request.id is null
    or not app_private.can_edit_campaign(
      v_request.organization_id, v_request.campaign_id
    )
  then
    raise exception 'not authorized' using errcode = '42501';
  end if;

  v_hash := encode(
    extensions.digest(
      convert_to(
        p_change_request_id::text || ':' || p_expected_campaign_version::text,
        'UTF8'
      ),
      'sha256'
    ),
    'hex'
  );

  select * into v_existing
  from public.idempotency_keys
  where organization_id = v_request.organization_id
    and actor_user_id = v_actor
    and operation = 'apply_change_request'
    and idempotency_key = p_idempotency_key;

  if v_existing.id is not null then
    if v_existing.request_hash <> v_hash then
      raise exception 'idempotency_key_reused' using errcode = '22023';
    end if;
    return v_existing.response_data;
  end if;

  select * into v_campaign
  from public.campaigns
  where id = v_request.campaign_id
  for update;

  select id into v_revision_id
  from public.change_request_revisions
  where change_request_id = v_request.id
    and revision_number = v_request.current_revision_number;

  select count(distinct approver_user_id) into v_approved
  from public.approval_steps
  where revision_id = v_revision_id
    and status = 'approved'
    and approver_user_id <> v_request.requester_user_id;

  if v_request.status <> 'approved'
    or v_approved < v_request.required_approvals
  then
    raise exception 'request is not fully approved' using errcode = '55000';
  end if;

  if v_campaign.version <> v_request.base_campaign_version
    or v_campaign.version <> p_expected_campaign_version
  then
    update public.change_requests
    set status = 'conflict', conflict_at = now()
    where id = v_request.id;

    v_response := jsonb_build_object(
      'outcome', 'conflict',
      'change_request_id', v_request.id,
      'expected_version', p_expected_campaign_version,
      'base_version', v_request.base_campaign_version,
      'current_version', v_campaign.version
    );

    insert into public.audit_events (
      organization_id, actor_user_id, action, entity_type, entity_id, after_data
    )
    values (
      v_request.organization_id, v_actor, 'change_request.conflict',
      'change_request', v_request.id, v_response
    );

    insert into public.idempotency_keys (
      organization_id, actor_user_id, operation, idempotency_key,
      request_hash, response_data
    )
    values (
      v_request.organization_id, v_actor, 'apply_change_request',
      p_idempotency_key, v_hash, v_response
    );
    return v_response;
  end if;

  select jsonb_object_agg(field_name, proposed_value)
  into v_changes
  from public.change_request_fields
  where revision_id = v_revision_id;

  v_name := coalesce(v_changes ->> 'name', v_campaign.name::text);
  v_type := coalesce(
    v_changes ->> 'campaign_type', v_campaign.campaign_type::text
  );
  v_start := coalesce(
    (v_changes ->> 'start_date')::date, v_campaign.start_date
  );
  v_end := coalesce((v_changes ->> 'end_date')::date, v_campaign.end_date);
  v_currency := coalesce(v_changes ->> 'currency', v_campaign.currency);
  v_budget := coalesce((v_changes ->> 'budget')::numeric, v_campaign.budget);
  v_owner := coalesce(
    (v_changes ->> 'owner_user_id')::uuid, v_campaign.owner_user_id
  );

  if btrim(v_name) = ''
    or btrim(v_type) = ''
    or v_end < v_start
    or v_budget < 0
    or v_currency !~ '^[A-Z]{3}$'
  then
    raise exception 'approved changes are invalid' using errcode = '22023';
  end if;
  if not app_private.user_can_access_company(
    v_campaign.organization_id, v_campaign.company_id, v_owner
  ) then
    raise exception 'owner cannot access company' using errcode = '22023';
  end if;

  select id into v_owner_membership_id
  from public.memberships
  where organization_id = v_campaign.organization_id
    and user_id = v_owner
    and status = 'active';

  update public.campaigns
  set
    name = v_name,
    campaign_type = v_type,
    start_date = v_start,
    end_date = v_end,
    currency = v_currency,
    budget = v_budget,
    owner_user_id = v_owner,
    version = version + 1
  where id = v_campaign.id;

  if v_owner <> v_campaign.owner_user_id then
    delete from public.campaign_assignments
    where campaign_id = v_campaign.id and assignment_role = 'owner';
    insert into public.campaign_assignments (
      campaign_id, organization_id, membership_id,
      assignment_role, assigned_by
    )
    values (
      v_campaign.id, v_campaign.organization_id, v_owner_membership_id,
      'owner', v_actor
    )
    on conflict (campaign_id, membership_id)
    do update set assignment_role = 'owner', assigned_by = excluded.assigned_by;
  end if;

  update public.change_requests
  set status = 'applied', applied_at = now()
  where id = v_request.id;

  v_response := jsonb_build_object(
    'outcome', 'applied',
    'change_request_id', v_request.id,
    'campaign_id', v_campaign.id,
    'previous_version', v_campaign.version,
    'new_version', v_campaign.version + 1
  );

  insert into public.audit_events (
    organization_id, actor_user_id, action, entity_type, entity_id,
    before_data, after_data
  )
  values (
    v_request.organization_id, v_actor, 'change_request.applied',
    'change_request', v_request.id,
    app_private.change_snapshot(v_campaign),
    app_private.change_snapshot(
      (
        select campaign from public.campaigns as campaign
        where campaign.id = v_campaign.id
      )
    ) || jsonb_build_object('version', v_campaign.version + 1)
  );

  insert into public.idempotency_keys (
    organization_id, actor_user_id, operation, idempotency_key,
    request_hash, response_data
  )
  values (
    v_request.organization_id, v_actor, 'apply_change_request',
    p_idempotency_key, v_hash, v_response
  );

  return v_response;
end;
$$;

revoke all on function public.create_change_request(
  uuid, public.nonempty_text, jsonb
) from public, anon;
revoke all on function public.revise_change_request(
  uuid, public.nonempty_text, jsonb
) from public, anon;
revoke all on function public.submit_change_request(uuid) from public, anon;
revoke all on function public.decide_approval_step(
  uuid, public.approval_decision_type, public.nonempty_text
) from public, anon;
revoke all on function public.reassign_approval_step(
  uuid, uuid, public.nonempty_text
) from public, anon;
revoke all on function public.apply_change_request(uuid, integer, uuid)
  from public, anon;

grant execute on function public.create_change_request(
  uuid, public.nonempty_text, jsonb
) to authenticated;
grant execute on function public.revise_change_request(
  uuid, public.nonempty_text, jsonb
) to authenticated;
grant execute on function public.submit_change_request(uuid)
  to authenticated;
grant execute on function public.decide_approval_step(
  uuid, public.approval_decision_type, public.nonempty_text
) to authenticated;
grant execute on function public.reassign_approval_step(
  uuid, uuid, public.nonempty_text
) to authenticated;
grant execute on function public.apply_change_request(uuid, integer, uuid)
  to authenticated;

commit;
