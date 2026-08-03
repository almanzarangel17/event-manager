begin;

create extension if not exists pgtap with schema extensions;

select plan(17);

select has_table('public', 'notifications', 'Notifications table exists');
select has_view(
  'public',
  'campaign_operational_dashboard',
  'Authorized operational dashboard exists'
);
select has_view('public', 'my_work_items', 'Personal work view exists');
select has_function(
  'public',
  'mark_notification_read',
  array['uuid'],
  'Notification read RPC exists'
);

create temporary table reporting_test_ids (
  key text primary key,
  id uuid not null
) on commit drop;
grant select, insert, update, delete on reporting_test_ids to authenticated;

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '10000000-0000-0000-0000-000000000002',
  true
);
select set_config('request.jwt.claim.role', 'authenticated', true);

insert into reporting_test_ids (key, id)
values (
  'campaign',
  public.create_campaign(
    'a0000000-0000-0000-0000-000000000001',
    'a2000000-0000-0000-0000-000000000001',
    'a3000000-0000-0000-0000-000000000001',
    '=Formula-safe campaign',
    'Reporting',
    '2026-08-01',
    '2026-09-30',
    'DOP',
    1250,
    '10000000-0000-0000-0000-000000000002',
    array[]::uuid[]
  )
);

insert into reporting_test_ids (key, id)
values (
  'task',
  public.create_work_task(
    (select id from reporting_test_ids where key = 'campaign'),
    null,
    'Review dashboard',
    null,
    '10000000-0000-0000-0000-000000000002',
    'high',
    now() + interval '1 day'
  )
);

select results_eq(
  $$
    select count(*)::bigint
    from public.campaign_operational_dashboard
    where id = (select id from reporting_test_ids where key = 'campaign')
  $$,
  array[1::bigint],
  'Dashboard includes the authorized campaign'
);
select results_eq(
  $$
    select budget, currency, open_tasks
    from public.campaign_operational_dashboard
    where id = (select id from reporting_test_ids where key = 'campaign')
  $$,
  $$ values (1250.00::numeric, 'DOP'::text, 1::bigint) $$,
  'Dashboard keeps money currency-tagged and reports open work'
);
select results_eq(
  $$
    select count(*)::bigint
    from public.my_work_items
    where id = (select id from reporting_test_ids where key = 'task')
  $$,
  array[1::bigint],
  'Personal work includes the assigned task'
);
select results_eq(
  $$
    select count(*)::bigint
    from public.notifications
    where deduplication_key like 'task-assigned:%'
  $$,
  array[1::bigint],
  'Task producer creates one notification'
);

reset role;
select results_eq(
  $$
    select app_private.enqueue_notification(
      'a0000000-0000-0000-0000-000000000001',
      '10000000-0000-0000-0000-000000000002',
      'task_assigned',
      'Retry test',
      'Same delivery',
      '/campaigns',
      'retry:stable-key'
    ) is not null
  $$,
  array[true],
  'First notification delivery returns an identifier'
);
select results_eq(
  $$
    select app_private.enqueue_notification(
      'a0000000-0000-0000-0000-000000000001',
      '10000000-0000-0000-0000-000000000002',
      'task_assigned',
      'Retry test',
      'Same delivery',
      '/campaigns',
      'retry:stable-key'
    ) is not null
  $$,
  array[true],
  'Retry returns the existing identifier'
);
select results_eq(
  $$
    select count(*)::bigint
    from public.notifications
    where deduplication_key = 'retry:stable-key'
  $$,
  array[1::bigint],
  'Retry is deduplicated by the database'
);

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '10000000-0000-0000-0000-000000000002',
  true
);
select lives_ok(
  $$
    select public.mark_notification_read(
      (select id from public.notifications
       where deduplication_key = 'retry:stable-key')
    )
  $$,
  'Recipient can mark their notification as read'
);
select results_eq(
  $$
    select count(*)::bigint from public.notifications
    where deduplication_key = 'retry:stable-key' and read_at is not null
  $$,
  array[1::bigint],
  'Read state is persisted'
);

select set_config(
  'request.jwt.claim.sub',
  '20000000-0000-0000-0000-000000000001',
  true
);
select results_eq(
  $$ select count(*)::bigint from public.notifications $$,
  array[0::bigint],
  'Other organization cannot list notifications'
);
select results_eq(
  $$
    select count(*)::bigint
    from public.campaign_operational_dashboard
    where id = (select id from reporting_test_ids where key = 'campaign')
  $$,
  array[0::bigint],
  'Other organization receives no hidden dashboard aggregates'
);
select results_eq(
  $$ select count(*)::bigint from public.my_work_items $$,
  array[0::bigint],
  'Other organization receives no hidden personal work'
);
select throws_ok(
  $$
    select public.mark_notification_read(
      (select id from reporting_test_ids where key = 'task')
    )
  $$,
  'P0002',
  'notification not found',
  'A foreign user cannot mark a notification read'
);

select * from finish();

rollback;
