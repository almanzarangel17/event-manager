begin;

create extension if not exists pgtap with schema extensions;

select plan(20);

select has_column(
  'public', 'audit_events', 'result', 'Audit records include an outcome'
);
select has_column(
  'public', 'audit_events', 'request_id', 'Audit records include correlation'
);
select has_column(
  'public', 'audit_events', 'retention_until', 'Audit retention is explicit'
);
select has_table(
  'public', 'rate_limit_rules', 'Configurable rate rules exist'
);
select has_table(
  'public', 'rate_limit_windows', 'Shared rate windows exist'
);
select has_table(
  'public', 'operational_events', 'Operational events exist'
);
select has_view(
  'public', 'operational_metrics', 'Operational metrics view exists'
);
select has_function(
  'public',
  'complete_file_analysis',
  array['uuid', 'file_analysis_status', 'text'],
  'Service-only antivirus completion RPC exists'
);

insert into public.audit_events (
  organization_id, actor_user_id, action, entity_type, entity_id, request_id
)
values (
  'a0000000-0000-0000-0000-000000000001',
  '10000000-0000-0000-0000-000000000001',
  'security.test',
  'test',
  gen_random_uuid(),
  '123e4567-e89b-42d3-a456-426614174000'
);

select throws_ok(
  $$
    update public.audit_events set result = 'failure'
    where id = (select min(id) from public.audit_events)
  $$,
  '42501',
  'append-only record cannot be changed',
  'Audit history cannot be updated'
);
select throws_ok(
  $$
    delete from public.audit_events
    where id = (select min(id) from public.audit_events)
  $$,
  '42501',
  'append-only record cannot be changed',
  'Audit history cannot be deleted'
);

update public.rate_limit_rules
set limit_value = 2
where operation = 'export.campaigns' and scope = 'identity';

select results_eq(
  $$
    select (public.consume_rate_limit(
      'export.campaigns',
      'identity',
      repeat('a', 64),
      1,
      '123e4567-e89b-42d3-a456-426614174000'
    )->>'allowed')::boolean
  $$,
  array[true],
  'First request is allowed'
);
select results_eq(
  $$
    select (public.consume_rate_limit(
      'export.campaigns',
      'identity',
      repeat('a', 64),
      1,
      '123e4567-e89b-42d3-a456-426614174000'
    )->>'allowed')::boolean
  $$,
  array[true],
  'Request at the limit is allowed'
);
select results_eq(
  $$
    select
      (result->>'allowed')::boolean,
      (result->>'remaining')::integer,
      (result->>'retry_after_seconds')::integer > 0
    from (
      select public.consume_rate_limit(
        'export.campaigns',
        'identity',
        repeat('a', 64),
        1,
        '123e4567-e89b-42d3-a456-426614174000'
      ) result
    ) limited
  $$,
  $$ values (false, 0, true) $$,
  'Exceeded request is rejected with retry information'
);
select results_eq(
  $$
    select count(*)::bigint from public.operational_events
    where category = 'rate_limit' and result = 'throttled'
  $$,
  array[1::bigint],
  'Rate rejection emits an operational event'
);
select throws_ok(
  $$
    insert into public.operational_events (
      category, event_name, result, safe_context
    ) values (
      'application', 'unsafe', 'failure', '{"token":"forbidden"}'
    )
  $$,
  '23514',
  null,
  'Operational context rejects sensitive fields'
);

select lives_ok(
  $$
    select public.record_operational_event(
      'a0000000-0000-0000-0000-000000000001',
      '10000000-0000-0000-0000-000000000001',
      'storage',
      'file.scan',
      'success',
      '123e4567-e89b-42d3-a456-426614174000',
      12,
      '{"status":"clean"}'
    )
  $$,
  'A safe operational event can be recorded'
);

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '10000000-0000-0000-0000-000000000001',
  true
);
select results_eq(
  $$
    select count(*)::bigint from public.operational_metrics
    where organization_id = 'a0000000-0000-0000-0000-000000000001'
      and event_name = 'file.scan'
  $$,
  array[1::bigint],
  'Authorized manager can read organization metrics'
);
select throws_ok(
  $$
    select public.consume_rate_limit(
      'export.campaigns', 'identity', repeat('b', 64), 1, null
    )
  $$,
  '42501',
  null,
  'Ordinary users cannot bypass the server rate-limit boundary'
);
select throws_ok(
  $$
    select public.complete_file_analysis(
      'f0000000-0000-4000-8000-000000000001',
      'clean',
      'forged scan'
    )
  $$,
  '42501',
  null,
  'Ordinary users cannot forge an antivirus result'
);

select set_config(
  'request.jwt.claim.sub',
  '20000000-0000-0000-0000-000000000001',
  true
);
select results_eq(
  $$
    select count(*)::bigint from public.operational_events
    where organization_id = 'a0000000-0000-0000-0000-000000000001'
  $$,
  array[0::bigint],
  'Another organization cannot read operational evidence'
);

select * from finish();

rollback;
