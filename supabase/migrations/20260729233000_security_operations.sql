begin;

alter table public.audit_events
  add column result text not null default 'success'
    check (result in ('success', 'failure', 'denied', 'conflict')),
  add column retention_until timestamptz not null
    default (now() + interval '24 months');

create trigger audit_events_append_only
  before update or delete on public.audit_events
  for each row execute function app_private.prevent_append_only_mutation();

create type public.rate_limit_scope as enum ('ip', 'identity');

create table public.rate_limit_rules (
  operation public.nonempty_text not null,
  scope public.rate_limit_scope not null,
  limit_value bigint not null check (limit_value > 0),
  window_seconds integer not null check (window_seconds between 1 and 86400),
  enabled boolean not null default true,
  updated_at timestamptz not null default now(),
  primary key (operation, scope)
);

create table public.rate_limit_windows (
  operation public.nonempty_text not null,
  scope public.rate_limit_scope not null,
  identifier_hash text not null check (identifier_hash ~ '^[a-f0-9]{64}$'),
  window_started_at timestamptz not null,
  consumed bigint not null check (consumed >= 0),
  expires_at timestamptz not null,
  primary key (operation, scope, identifier_hash, window_started_at),
  foreign key (operation, scope)
    references public.rate_limit_rules(operation, scope) on delete cascade
);

create index rate_limit_windows_expiry_idx
  on public.rate_limit_windows (expires_at);

alter table public.rate_limit_rules enable row level security;
alter table public.rate_limit_windows enable row level security;

insert into public.rate_limit_rules (
  operation, scope, limit_value, window_seconds
)
values
  ('auth.login', 'ip', 10, 900),
  ('auth.password_reset', 'ip', 5, 3600),
  ('invitation.create', 'identity', 10, 3600),
  ('read.default', 'identity', 120, 60),
  ('mutation.default', 'identity', 30, 60),
  ('export.campaigns', 'identity', 5, 3600),
  ('upload.file_count', 'identity', 20, 3600),
  ('upload.bytes', 'identity', 262144000, 3600);

create table public.operational_events (
  id bigint generated always as identity primary key,
  organization_id uuid references public.organizations(id) on delete cascade,
  actor_user_id uuid references auth.users(id) on delete set null,
  category text not null check (
    category in (
      'authentication',
      'rate_limit',
      'authorization',
      'storage',
      'approval',
      'application'
    )
  ),
  event_name public.nonempty_text not null,
  result text not null check (
    result in ('success', 'failure', 'denied', 'throttled')
  ),
  request_id uuid,
  duration_ms integer check (duration_ms is null or duration_ms >= 0),
  safe_context jsonb not null default '{}'::jsonb,
  occurred_at timestamptz not null default now(),
  check (
    not (
      safe_context ?| array[
        'password', 'token', 'cookie', 'authorization', 'binary', 'secret'
      ]
    )
  )
);

create index operational_events_category_time_idx
  on public.operational_events (category, occurred_at desc);
create index operational_events_org_time_idx
  on public.operational_events (organization_id, occurred_at desc);

alter table public.operational_events enable row level security;
create policy operational_events_select_authorized
  on public.operational_events for select to authenticated
  using (
    organization_id is not null
    and (select app_private.has_org_role(
      organization_id,
      array[
        'platform_admin', 'org_admin', 'manager', 'auditor'
      ]::public.app_role[]
    ))
  );
grant select on public.operational_events to authenticated;

create or replace function public.consume_rate_limit(
  p_operation text,
  p_scope public.rate_limit_scope,
  p_identifier_hash text,
  p_cost bigint default 1,
  p_request_id uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_rule public.rate_limit_rules%rowtype;
  v_started timestamptz;
  v_consumed bigint;
  v_retry integer;
begin
  if p_cost <= 0 or p_identifier_hash !~ '^[a-f0-9]{64}$' then
    raise exception 'invalid rate limit input' using errcode = '22023';
  end if;

  select * into v_rule
  from public.rate_limit_rules
  where operation = p_operation and scope = p_scope and enabled;

  if not found then
    raise exception 'rate limit rule not configured' using errcode = '22023';
  end if;

  v_started := to_timestamp(
    floor(extract(epoch from clock_timestamp()) / v_rule.window_seconds)
      * v_rule.window_seconds
  );

  insert into public.rate_limit_windows (
    operation, scope, identifier_hash, window_started_at, consumed, expires_at
  )
  values (
    p_operation, p_scope, p_identifier_hash, v_started, p_cost,
    v_started + make_interval(secs => v_rule.window_seconds)
  )
  on conflict (operation, scope, identifier_hash, window_started_at)
  do update set consumed = public.rate_limit_windows.consumed + excluded.consumed
  returning consumed into v_consumed;

  v_retry := greatest(
    1,
    ceil(extract(epoch from (
      v_started + make_interval(secs => v_rule.window_seconds)
      - clock_timestamp()
    )))::integer
  );

  if v_consumed > v_rule.limit_value then
    insert into public.operational_events (
      category, event_name, result, request_id, safe_context
    )
    values (
      'rate_limit', p_operation, 'throttled', p_request_id,
      jsonb_build_object('scope', p_scope, 'retry_after_seconds', v_retry)
    );
  end if;

  return jsonb_build_object(
    'allowed', v_consumed <= v_rule.limit_value,
    'limit', v_rule.limit_value,
    'remaining', greatest(0, v_rule.limit_value - v_consumed),
    'retry_after_seconds', v_retry
  );
end;
$$;

revoke all on function public.consume_rate_limit(
  text, public.rate_limit_scope, text, bigint, uuid
) from public, anon, authenticated;
grant execute on function public.consume_rate_limit(
  text, public.rate_limit_scope, text, bigint, uuid
) to service_role;

create or replace function public.record_operational_event(
  p_organization_id uuid,
  p_actor_user_id uuid,
  p_category text,
  p_event_name text,
  p_result text,
  p_request_id uuid,
  p_duration_ms integer default null,
  p_safe_context jsonb default '{}'::jsonb
)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id bigint;
begin
  insert into public.operational_events (
    organization_id, actor_user_id, category, event_name, result,
    request_id, duration_ms, safe_context
  )
  values (
    p_organization_id, p_actor_user_id, p_category, p_event_name, p_result,
    p_request_id, p_duration_ms, coalesce(p_safe_context, '{}'::jsonb)
  )
  returning id into v_id;
  return v_id;
end;
$$;

revoke all on function public.record_operational_event(
  uuid, uuid, text, text, text, uuid, integer, jsonb
) from public, anon, authenticated;
grant execute on function public.record_operational_event(
  uuid, uuid, text, text, text, uuid, integer, jsonb
) to service_role;

create or replace function app_private.observe_approval_decision()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.operational_events (
    organization_id, actor_user_id, category, event_name, result, safe_context
  )
  values (
    new.organization_id, new.actor_user_id, 'approval',
    'approval.decision', 'success',
    jsonb_build_object('decision', new.decision, 'step_id', new.approval_step_id)
  );
  return new;
end;
$$;

create trigger approval_decisions_observe
  after insert on public.approval_decisions
  for each row execute function app_private.observe_approval_decision();

create or replace function app_private.observe_file_status()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.upload_status is distinct from old.upload_status
    or new.analysis_status is distinct from old.analysis_status
  then
    insert into public.operational_events (
      organization_id, actor_user_id, category, event_name, result, safe_context
    )
    values (
      new.organization_id, new.uploaded_by, 'storage', 'file.status',
      case
        when new.upload_status = 'failed'
          or new.analysis_status in ('rejected', 'error') then 'failure'
        else 'success'
      end,
      jsonb_build_object(
        'upload_status', new.upload_status,
        'analysis_status', new.analysis_status,
        'size_bytes', new.size_bytes
      )
    );
  end if;
  return new;
end;
$$;

create trigger files_observe_status
  after update on public.files
  for each row execute function app_private.observe_file_status();

create or replace function public.complete_file_analysis(
  p_file_id uuid,
  p_status public.file_analysis_status,
  p_details text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform app_private.set_file_analysis_result(
    p_file_id,
    p_status,
    left(nullif(btrim(p_details), ''), 500)
  );
end;
$$;

revoke all on function public.complete_file_analysis(
  uuid, public.file_analysis_status, text
) from public, anon, authenticated;
grant execute on function public.complete_file_analysis(
  uuid, public.file_analysis_status, text
) to service_role;
grant select on public.files to service_role;

create or replace view public.operational_metrics
with (security_invoker = true)
as
select
  organization_id,
  category,
  event_name,
  result,
  date_trunc('hour', occurred_at) as hour_utc,
  count(*)::bigint as event_count,
  percentile_cont(0.95) within group (order by duration_ms)
    filter (where duration_ms is not null) as p95_duration_ms
from public.operational_events
group by organization_id, category, event_name, result, date_trunc('hour', occurred_at);

grant select on public.operational_metrics to authenticated;

commit;
