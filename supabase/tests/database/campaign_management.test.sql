begin;

create extension if not exists pgtap with schema extensions;

select plan(40);

create temporary table campaign_test_ids (
  key text primary key,
  id uuid not null
) on commit drop;
grant select, insert, update, delete on campaign_test_ids to authenticated;

select has_table('public', 'campaigns', 'Campaigns table exists');
select has_table(
  'public',
  'campaign_assignments',
  'Campaign assignments table exists'
);
select has_table(
  'public',
  'campaign_platforms',
  'Campaign platform relation exists'
);
select has_table(
  'public',
  'campaign_metrics',
  'Campaign metrics table exists'
);
select is(
  (
    select relrowsecurity
    from pg_class
    where oid = 'public.campaigns'::regclass
  ),
  true,
  'Campaign RLS is enabled'
);

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '10000000-0000-0000-0000-000000000001',
  true
);
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.aal', 'aal2', true);
select set_config('request.jwt.claims', '{"aal":"aal2"}', true);

select lives_ok(
  $$
    insert into campaign_test_ids (key, id)
    values (
      'dop-campaign',
      public.create_campaign(
        'a0000000-0000-0000-0000-000000000001',
        'a2000000-0000-0000-0000-000000000001',
        'a3000000-0000-0000-0000-000000000001',
        'Lanzamiento principal',
        'Performance',
        '2026-08-01',
        '2026-09-30',
        'dop',
        1000,
        '10000000-0000-0000-0000-000000000002',
        array['a4000000-0000-0000-0000-000000000001']::uuid[]
      )
    )
  $$,
  'Authorized user can create a valid campaign'
);
select matches(
  (
    select code::text
    from public.campaigns
    where id = (select id from campaign_test_ids where key = 'dop-campaign')
  ),
  '^CMP-[0-9]{4}-[0-9]{6}$',
  'Campaign receives a readable sequential code'
);
select results_eq(
  $$
    select version, status::text
    from public.campaigns
    where id = (select id from campaign_test_ids where key = 'dop-campaign')
  $$,
  $$ values (1, 'draft'::text) $$,
  'New campaign starts as version one draft'
);
select results_eq(
  $$
    select assignment_role::text
    from public.campaign_assignments
    where campaign_id = (
      select id from campaign_test_ids where key = 'dop-campaign'
    )
  $$,
  array['owner'::text],
  'Campaign owner receives an owner assignment'
);
select results_eq(
  $$
    select count(*)::bigint
    from public.campaign_platforms
    where campaign_id = (
      select id from campaign_test_ids where key = 'dop-campaign'
    )
  $$,
  array[1::bigint],
  'Selected platform is attached atomically'
);
select results_eq(
  $$
    select count(*)::bigint
    from public.audit_events
    where action = 'campaign.created'
      and entity_id = (
        select id from campaign_test_ids where key = 'dop-campaign'
      )
  $$,
  array[1::bigint],
  'Campaign creation is audited'
);

select throws_ok(
  $$
    select public.create_campaign(
      'a0000000-0000-0000-0000-000000000001',
      'a2000000-0000-0000-0000-000000000002',
      'a3000000-0000-0000-0000-000000000001',
      'Wrong brand',
      'Awareness',
      '2026-08-01',
      '2026-08-31',
      'USD',
      500,
      '10000000-0000-0000-0000-000000000001',
      array[]::uuid[]
    )
  $$,
  '22023',
  'brand does not belong to active company',
  'Brand from another company is rejected atomically'
);

select lives_ok(
  $$
    insert into campaign_test_ids (key, id)
    values (
      'company-two-brand',
      public.create_brand(
        'a2000000-0000-0000-0000-000000000002',
        'Marca Dos',
        null
      )
    );
    insert into campaign_test_ids (key, id)
    values (
      'usd-campaign',
      public.create_campaign(
        'a0000000-0000-0000-0000-000000000001',
        'a2000000-0000-0000-0000-000000000002',
        (select id from campaign_test_ids where key = 'company-two-brand'),
        'Campaña internacional',
        'Awareness',
        '2026-08-01',
        '2026-10-31',
        'USD',
        2500,
        '10000000-0000-0000-0000-000000000001',
        array['a4000000-0000-0000-0000-000000000002']::uuid[]
      )
    )
  $$,
  'Second currency campaign can be created'
);
select isnt(
  (
    select code::text from public.campaigns
    where id = (select id from campaign_test_ids where key = 'dop-campaign')
  ),
  (
    select code::text from public.campaigns
    where id = (select id from campaign_test_ids where key = 'usd-campaign')
  ),
  'Campaign codes are unique'
);

select lives_ok(
  $$
    select public.update_campaign(
      (select id from campaign_test_ids where key = 'dop-campaign'),
      1,
      'Lanzamiento actualizado',
      'Performance',
      '2026-08-01',
      '2026-09-30',
      'DOP',
      1200,
      '10000000-0000-0000-0000-000000000002',
      array['a4000000-0000-0000-0000-000000000001']::uuid[]
    )
  $$,
  'Draft campaign can be updated with its current version'
);
select results_eq(
  $$
    select version from public.campaigns
    where id = (select id from campaign_test_ids where key = 'dop-campaign')
  $$,
  array[2],
  'Campaign update increments version'
);
select throws_ok(
  $$
    select public.update_campaign(
      (select id from campaign_test_ids where key = 'dop-campaign'),
      1,
      'Stale update',
      'Performance',
      '2026-08-01',
      '2026-09-30',
      'DOP',
      1300,
      '10000000-0000-0000-0000-000000000002',
      array['a4000000-0000-0000-0000-000000000001']::uuid[]
    )
  $$,
  '40001',
  'campaign_version_conflict',
  'Stale campaign edit is rejected'
);

select lives_ok(
  $$
    select public.transition_campaign(
      (select id from campaign_test_ids where key = 'dop-campaign'),
      2,
      'pending_approval',
      'Ready for review'
    )
  $$,
  'Draft can move to pending approval'
);
select throws_ok(
  $$
    select public.transition_campaign(
      (select id from campaign_test_ids where key = 'dop-campaign'),
      3,
      'active',
      'Skip approval'
    )
  $$,
  '22023',
  'invalid campaign transition',
  'Invalid state transition is rejected'
);
select lives_ok(
  $$
    select public.transition_campaign(
      (select id from campaign_test_ids where key = 'dop-campaign'),
      3,
      'approved',
      'Approved for launch'
    )
  $$,
  'Pending campaign can be approved'
);
select lives_ok(
  $$
    select public.transition_campaign(
      (select id from campaign_test_ids where key = 'dop-campaign'),
      4,
      'active',
      'Launch started'
    )
  $$,
  'Approved campaign can become active'
);

select set_config(
  'request.jwt.claim.sub',
  '10000000-0000-0000-0000-000000000002',
  true
);
select results_eq(
  $$ select count(*)::bigint from public.campaigns $$,
  array[1::bigint],
  'Scoped collaborator sees only their assigned campaign'
);
select lives_ok(
  $$
    insert into campaign_test_ids (key, id)
    values (
      'metric-one',
      public.record_campaign_metric(
        (select id from campaign_test_ids where key = 'dop-campaign'),
        'a4000000-0000-0000-0000-000000000001',
        '2026-08-01',
        '2026-08-07',
        '2026-08-07',
        'Reporte manual',
        100,
        1000,
        100,
        10,
        2,
        5,
        500
      )
    )
  $$,
  'Authorized collaborator can append a historical metric'
);
select results_eq(
  $$
    select ctr, cpl, cpa, roas
    from public.campaign_metrics
    where id = (select id from campaign_test_ids where key = 'metric-one')
  $$,
  $$ values (10.0000::numeric, 10.0000::numeric, 50.0000::numeric, 5.0000::numeric) $$,
  'CTR, CPL, CPA and ROAS are calculated from base values'
);
select lives_ok(
  $$
    insert into campaign_test_ids (key, id)
    values (
      'metric-zero',
      public.record_campaign_metric(
        (select id from campaign_test_ids where key = 'dop-campaign'),
        null,
        '2026-08-08',
        '2026-08-14',
        '2026-08-14',
        'Sin actividad',
        0,
        0,
        0,
        0,
        0,
        0,
        null
      )
    )
  $$,
  'Zero activity metric is accepted'
);
select results_eq(
  $$
    select
      (ctr is null),
      (cpl is null),
      (cpa is null),
      (roas is null)
    from public.campaign_metrics
    where id = (select id from campaign_test_ids where key = 'metric-zero')
  $$,
  $$ values (true, true, true, true) $$,
  'Derived KPI are unavailable when denominators are missing'
);
select throws_ok(
  $$
    select public.record_campaign_metric(
      (select id from campaign_test_ids where key = 'dop-campaign'),
      'a4000000-0000-0000-0000-000000000002',
      '2026-08-15',
      '2026-08-21',
      '2026-08-21',
      'Wrong platform',
      1, 10, 1, 0, 0, 0, null
    )
  $$,
  '22023',
  'platform is not assigned to campaign',
  'Metric cannot reference an unassigned platform'
);
select results_eq(
  $$
    select distinct currency::text
    from public.campaign_metrics
    where campaign_id = (
      select id from campaign_test_ids where key = 'dop-campaign'
    )
  $$,
  array['DOP'::text],
  'Metrics preserve the campaign currency'
);
select throws_ok(
  $$
    update public.campaign_metrics
    set spend = 999
    where id = (select id from campaign_test_ids where key = 'metric-one')
  $$,
  '42501',
  'permission denied for table campaign_metrics',
  'Historical metrics cannot be overwritten by authenticated users'
);

select set_config(
  'request.jwt.claim.sub',
  '20000000-0000-0000-0000-000000000001',
  true
);
select results_eq(
  $$ select count(*)::bigint from public.campaigns $$,
  array[0::bigint],
  'Other organization cannot see Alpha campaigns'
);

select set_config(
  'request.jwt.claim.sub',
  '10000000-0000-0000-0000-000000000001',
  true
);
select results_eq(
  $$ select count(*)::bigint from public.campaign_budget_totals_by_currency $$,
  array[2::bigint],
  'Budget totals remain separated by currency'
);
select results_eq(
  $$
    select total_budget
    from public.campaign_budget_totals_by_currency
    where currency = 'DOP'
  $$,
  array[1200.00::numeric],
  'DOP subtotal is independent'
);
select results_eq(
  $$
    select total_budget
    from public.campaign_budget_totals_by_currency
    where currency = 'USD'
  $$,
  array[2500.00::numeric],
  'USD subtotal is independent'
);

select lives_ok(
  $$
    select public.transition_campaign(
      (select id from campaign_test_ids where key = 'dop-campaign'),
      5,
      'completed',
      'Campaign completed'
    )
  $$,
  'Active campaign can be completed'
);
select lives_ok(
  $$
    select public.transition_campaign(
      (select id from campaign_test_ids where key = 'dop-campaign'),
      6,
      'archived',
      'Archive completed work'
    )
  $$,
  'Completed campaign can be archived'
);

select set_config(
  'request.jwt.claim.sub',
  '10000000-0000-0000-0000-000000000002',
  true
);
select throws_ok(
  $$
    select public.reopen_campaign(
      (select id from campaign_test_ids where key = 'dop-campaign'),
      7,
      'Collaborator reopen attempt'
    )
  $$,
  '42501',
  'not authorized',
  'Collaborator cannot reopen final campaigns'
);

select set_config(
  'request.jwt.claim.sub',
  '10000000-0000-0000-0000-000000000001',
  true
);
select set_config('request.jwt.claim.aal', 'aal1', true);
select set_config('request.jwt.claims', '{"aal":"aal1"}', true);
select throws_ok(
  $$
    select public.reopen_campaign(
      (select id from campaign_test_ids where key = 'dop-campaign'),
      7,
      'Missing MFA'
    )
  $$,
  '42501',
  'not authorized',
  'Reopening a final campaign requires MFA'
);

select set_config('request.jwt.claim.aal', 'aal2', true);
select set_config('request.jwt.claims', '{"aal":"aal2"}', true);
select lives_ok(
  $$
    select public.reopen_campaign(
      (select id from campaign_test_ids where key = 'dop-campaign'),
      7,
      'New operational cycle'
    )
  $$,
  'Manager with MFA can reopen a final campaign'
);
select results_eq(
  $$
    select status::text, version
    from public.campaigns
    where id = (select id from campaign_test_ids where key = 'dop-campaign')
  $$,
  $$ values ('draft'::text, 8) $$,
  'Reopened campaign returns to draft and increments version'
);
select results_eq(
  $$
    select count(*)::bigint
    from public.audit_events
    where action = 'campaign.reopened'
      and entity_id = (
        select id from campaign_test_ids where key = 'dop-campaign'
      )
  $$,
  array[1::bigint],
  'Campaign reopening records actor, reason and version'
);

select * from finish();

rollback;
