begin;

create extension if not exists pgtap with schema extensions;

select plan(43);

select has_table('public', 'change_requests', 'Change requests table exists');
select has_table(
  'public', 'change_request_revisions', 'Immutable revisions table exists'
);
select has_table(
  'public', 'change_request_fields', 'Explicit changed fields table exists'
);
select has_table('public', 'approval_steps', 'Approval steps table exists');
select has_table(
  'public', 'approval_decisions', 'Append-only decisions table exists'
);
select has_function(
  'public',
  'apply_change_request',
  array['uuid', 'integer', 'uuid'],
  'Atomic apply RPC exists'
);

insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  confirmation_token, recovery_token, email_change_token_new, email_change,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
)
select
  '00000000-0000-0000-0000-000000000000'::uuid,
  input.id, 'authenticated', 'authenticated', input.email,
  extensions.crypt('Test-only-Password-2026!', extensions.gen_salt('bf')),
  now(), '', '', '', '',
  '{"provider":"email","providers":["email"]}'::jsonb,
  jsonb_build_object('full_name', input.name), now(), now()
from (
  values
    (
      '30000000-0000-0000-0000-000000000001'::uuid,
      'approver.one@example.test',
      'Approver One'
    ),
    (
      '30000000-0000-0000-0000-000000000002'::uuid,
      'approver.two@example.test',
      'Approver Two'
    ),
    (
      '30000000-0000-0000-0000-000000000003'::uuid,
      'approver.three@example.test',
      'Approver Three'
    )
) as input(id, email, name)
on conflict (id) do nothing;

insert into public.memberships (
  organization_id, user_id, role, status, scope_all_companies, activated_at
)
values
  (
    'a0000000-0000-0000-0000-000000000001',
    '30000000-0000-0000-0000-000000000001',
    'approver', 'active', true, now()
  ),
  (
    'a0000000-0000-0000-0000-000000000001',
    '30000000-0000-0000-0000-000000000002',
    'approver', 'active', true, now()
  ),
  (
    'a0000000-0000-0000-0000-000000000001',
    '30000000-0000-0000-0000-000000000003',
    'approver', 'active', true, now()
  )
on conflict (organization_id, user_id) do nothing;

create temporary table change_test_ids (
  key text primary key,
  id uuid not null
) on commit drop;
grant select, insert, update, delete on change_test_ids to authenticated;

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '10000000-0000-0000-0000-000000000002',
  true
);
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.aal', 'aal2', true);
select set_config('request.jwt.claims', '{"aal":"aal2"}', true);

select lives_ok(
  $$
    insert into change_test_ids (key, id)
    values (
      'campaign',
      public.create_campaign(
        'a0000000-0000-0000-0000-000000000001',
        'a2000000-0000-0000-0000-000000000001',
        'a3000000-0000-0000-0000-000000000001',
        'Campaign before approval',
        'Performance',
        '2026-08-01',
        '2026-09-30',
        'DOP',
        1000,
        '10000000-0000-0000-0000-000000000002',
        array['a4000000-0000-0000-0000-000000000001']::uuid[]
      )
    )
  $$,
  'Requester can create the test campaign'
);

select lives_ok(
  $$
    insert into change_test_ids (key, id)
    values (
      'low',
      public.create_change_request(
        (select id from change_test_ids where key = 'campaign'),
        'Improve the campaign name',
        '{"name":"Campaign after approval"}'::jsonb
      )
    )
  $$,
  'An authorized editor can create a protected change'
);
select results_eq(
  $$
    select risk_level::text, required_approvals, base_campaign_version
    from public.change_requests
    where id = (select id from change_test_ids where key = 'low')
  $$,
  $$ values ('low'::text, 1, 1) $$,
  'Low-risk routing requires one independent approval'
);
select results_eq(
  $$
    select field_name, previous_value #>> '{}', proposed_value #>> '{}'
    from public.change_request_fields
    where revision_id = (
      select id from public.change_request_revisions
      where change_request_id = (
        select id from change_test_ids where key = 'low'
      )
    )
  $$,
  $$ values (
    'name'::text,
    'Campaign before approval'::text,
    'Campaign after approval'::text
  ) $$,
  'Each change preserves its explicit previous and proposed value'
);
select lives_ok(
  $$
    select public.submit_change_request(
      (select id from change_test_ids where key = 'low')
    )
  $$,
  'Draft request can be submitted'
);
select results_eq(
  $$
    select count(*)::bigint, count(distinct approver_user_id)::bigint
    from public.approval_steps
    where change_request_id = (
      select id from change_test_ids where key = 'low'
    )
      and approver_user_id <> '10000000-0000-0000-0000-000000000002'
  $$,
  $$ values (1::bigint, 1::bigint) $$,
  'Submission assigns the required independent approver'
);

select set_config(
  'request.jwt.claim.sub',
  '30000000-0000-0000-0000-000000000001',
  true
);
select lives_ok(
  $$
    select public.decide_approval_step(
      (
        select id from public.approval_steps
        where change_request_id = (
          select id from change_test_ids where key = 'low'
        )
      ),
      'approved',
      'Values reviewed'
    )
  $$,
  'Assigned approver can approve with MFA'
);
select results_eq(
  $$
    select status::text from public.change_requests
    where id = (select id from change_test_ids where key = 'low')
  $$,
  array['approved'::text],
  'All required approvals resolve the request'
);

reset role;
select throws_ok(
  $$
    update public.approval_decisions
    set reason = 'Rewritten decision'
    where approval_step_id = (
      select id from public.approval_steps
      where change_request_id = (
        select id from change_test_ids where key = 'low'
      )
    )
  $$,
  '42501',
  'append-only record cannot be changed',
  'Recorded decisions cannot be edited'
);

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '30000000-0000-0000-0000-000000000001',
  true
);
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.aal', 'aal2', true);
select set_config('request.jwt.claims', '{"aal":"aal2"}', true);

select set_config(
  'request.jwt.claim.sub',
  '10000000-0000-0000-0000-000000000002',
  true
);
select results_eq(
  $$
    select public.apply_change_request(
      (select id from change_test_ids where key = 'low'),
      1,
      'f0000000-0000-0000-0000-000000000001'
    ) ->> 'outcome'
  $$,
  array['applied'::text],
  'Fully approved request applies atomically'
);
select results_eq(
  $$
    select name::text, version
    from public.campaigns
    where id = (select id from change_test_ids where key = 'campaign')
  $$,
  $$ values ('Campaign after approval'::text, 2) $$,
  'Application updates all data and increments the campaign version'
);
select results_eq(
  $$
    select public.apply_change_request(
      (select id from change_test_ids where key = 'low'),
      1,
      'f0000000-0000-0000-0000-000000000001'
    ) ->> 'new_version'
  $$,
  array['2'::text],
  'Retry with the same idempotency key returns the original response'
);
select results_eq(
  $$
    select version from public.campaigns
    where id = (select id from change_test_ids where key = 'campaign')
  $$,
  array[2],
  'Idempotent retry does not apply the request twice'
);
select throws_ok(
  $$
    select public.apply_change_request(
      (select id from change_test_ids where key = 'low'),
      2,
      'f0000000-0000-0000-0000-000000000001'
    )
  $$,
  '22023',
  'idempotency_key_reused',
  'An idempotency key cannot be reused for another payload'
);

select lives_ok(
  $$
    insert into change_test_ids (key, id)
    values (
      'high',
      public.create_change_request(
        (select id from change_test_ids where key = 'campaign'),
        'Increase investment',
        '{"budget":1300}'::jsonb
      )
    );
    select public.submit_change_request(
      (select id from change_test_ids where key = 'high')
    );
  $$,
  'Budget request above the configured threshold can be submitted'
);
select results_eq(
  $$
    select risk_level::text, required_approvals
    from public.change_requests
    where id = (select id from change_test_ids where key = 'high')
  $$,
  $$ values ('high'::text, 2) $$,
  'Budget increase over twenty percent requires double approval'
);
select results_eq(
  $$
    select count(*)::bigint, count(distinct approver_user_id)::bigint
    from public.approval_steps
    where change_request_id = (
      select id from change_test_ids where key = 'high'
    )
  $$,
  $$ values (2::bigint, 2::bigint) $$,
  'Double approval uses two different people'
);

select set_config(
  'request.jwt.claim.sub',
  '30000000-0000-0000-0000-000000000001',
  true
);
select results_eq(
  $$
    select public.decide_approval_step(
      (
        select id from public.approval_steps
        where change_request_id = (
          select id from change_test_ids where key = 'high'
        ) and step_number = 1
      ),
      'approved',
      'First review complete'
    )::text
  $$,
  array['in_review'::text],
  'First high-risk approval does not resolve the request'
);
select set_config(
  'request.jwt.claim.sub',
  '30000000-0000-0000-0000-000000000002',
  true
);
select results_eq(
  $$
    select public.decide_approval_step(
      (
        select id from public.approval_steps
        where change_request_id = (
          select id from change_test_ids where key = 'high'
        ) and step_number = 2
      ),
      'approved',
      'Second independent review complete'
    )::text
  $$,
  array['approved'::text],
  'Second independent approval resolves the high-risk request'
);

select set_config(
  'request.jwt.claim.sub',
  '10000000-0000-0000-0000-000000000002',
  true
);
select lives_ok(
  $$
    insert into change_test_ids (key, id)
    values (
      'returned',
      public.create_change_request(
        (select id from change_test_ids where key = 'campaign'),
        'Extend end date',
        '{"end_date":"2026-10-15"}'::jsonb
      )
    );
    select public.submit_change_request(
      (select id from change_test_ids where key = 'returned')
    );
  $$,
  'Another request can enter review'
);
select set_config(
  'request.jwt.claim.sub',
  '30000000-0000-0000-0000-000000000001',
  true
);
select results_eq(
  $$
    select public.decide_approval_step(
      (
        select id from public.approval_steps
        where change_request_id = (
          select id from change_test_ids where key = 'returned'
        )
      ),
      'returned',
      'Use a shorter extension'
    )::text
  $$,
  array['returned'::text],
  'Approver can return a request with a reason'
);
select set_config(
  'request.jwt.claim.sub',
  '10000000-0000-0000-0000-000000000002',
  true
);
select results_eq(
  $$
    select public.revise_change_request(
      (select id from change_test_ids where key = 'returned'),
      'Shorter extension requested',
      '{"end_date":"2026-10-07"}'::jsonb
    )
  $$,
  array[2],
  'Returned request requires and creates a new revision'
);
select results_eq(
  $$
    select count(*)::bigint, max(revision_number)
    from public.change_request_revisions
    where change_request_id = (
      select id from change_test_ids where key = 'returned'
    )
  $$,
  $$ values (2::bigint, 2) $$,
  'Returned revision remains preserved alongside the new revision'
);
select lives_ok(
  $$
    select public.submit_change_request(
      (select id from change_test_ids where key = 'returned')
    )
  $$,
  'Revised request can be resubmitted'
);

select set_config(
  'request.jwt.claim.sub',
  '10000000-0000-0000-0000-000000000001',
  true
);
select lives_ok(
  $$
    select public.reassign_approval_step(
      (
        select id from public.approval_steps
        where change_request_id = (
          select id from change_test_ids where key = 'returned'
        )
          and status = 'pending'
      ),
      '30000000-0000-0000-0000-000000000003',
      'Original approver is unavailable'
    )
  $$,
  'Administrator with MFA can reassign a pending step'
);
select results_eq(
  $$
    select
      metadata ->> 'previous_approver_user_id',
      metadata ->> 'new_approver_user_id'
    from public.approval_decisions
    where decision = 'reassigned'
      and revision_id = (
        select id from public.change_request_revisions
        where change_request_id = (
          select id from change_test_ids where key = 'returned'
        ) and revision_number = 2
      )
  $$,
  $$ values (
    '30000000-0000-0000-0000-000000000001'::text,
    '30000000-0000-0000-0000-000000000003'::text
  ) $$,
  'Reassignment preserves old and new approver in immutable history'
);

select set_config(
  'request.jwt.claim.sub',
  '30000000-0000-0000-0000-000000000003',
  true
);
select results_eq(
  $$
    select public.decide_approval_step(
      (
        select id from public.approval_steps
        where change_request_id = (
          select id from change_test_ids where key = 'returned'
        )
          and status = 'pending'
      ),
      'rejected',
      'Revised dates are not acceptable'
    )::text
  $$,
  array['rejected'::text],
  'Reassigned approver can reject with a mandatory reason'
);
select results_eq(
  $$
    select status::text from public.change_requests
    where id = (select id from change_test_ids where key = 'returned')
  $$,
  array['rejected'::text],
  'Rejection closes the request without applying it'
);

select set_config(
  'request.jwt.claim.sub',
  '10000000-0000-0000-0000-000000000002',
  true
);
select lives_ok(
  $$
    insert into change_test_ids (key, id)
    values (
      'conflict',
      public.create_change_request(
        (select id from change_test_ids where key = 'campaign'),
        'Atomic name and date update',
        '{"name":"Must not partially apply","end_date":"2026-11-01"}'::jsonb
      )
    );
    select public.submit_change_request(
      (select id from change_test_ids where key = 'conflict')
    );
  $$,
  'Multi-field change request can be submitted atomically'
);
select set_config(
  'request.jwt.claim.sub',
  '30000000-0000-0000-0000-000000000001',
  true
);
select lives_ok(
  $$
    select public.decide_approval_step(
      (
        select id from public.approval_steps
        where change_request_id = (
          select id from change_test_ids where key = 'conflict'
        )
      ),
      'approved',
      'Approved before concurrent edit'
    )
  $$,
  'Conflict candidate can be approved'
);

select set_config(
  'request.jwt.claim.sub',
  '10000000-0000-0000-0000-000000000002',
  true
);
select lives_ok(
  $$
    select public.update_campaign(
      (select id from change_test_ids where key = 'campaign'),
      2,
      'Concurrent campaign edit',
      'Performance',
      '2026-08-01',
      '2026-09-30',
      'DOP',
      1000,
      '10000000-0000-0000-0000-000000000002',
      array['a4000000-0000-0000-0000-000000000001']::uuid[]
    )
  $$,
  'Concurrent campaign edit changes the base version'
);
select results_eq(
  $$
    select public.apply_change_request(
      (select id from change_test_ids where key = 'conflict'),
      2,
      'f0000000-0000-0000-0000-000000000002'
    ) ->> 'outcome'
  $$,
  array['conflict'::text],
  'Version mismatch produces a stable conflict outcome'
);
select results_eq(
  $$
    select name::text, end_date, version
    from public.campaigns
    where id = (select id from change_test_ids where key = 'campaign')
  $$,
  $$ values ('Concurrent campaign edit'::text, '2026-09-30'::date, 3) $$,
  'Conflict applies no requested field and preserves the concurrent version'
);
select results_eq(
  $$
    select status::text from public.change_requests
    where id = (select id from change_test_ids where key = 'conflict')
  $$,
  array['conflict'::text],
  'Conflicting request is marked for reconciliation'
);

select set_config(
  'request.jwt.claim.sub',
  '10000000-0000-0000-0000-000000000002',
  true
);
select lives_ok(
  $$
    insert into change_test_ids (key, id)
    values (
      'self',
      public.create_change_request(
        (select id from change_test_ids where key = 'campaign'),
        'Self approval guard',
        '{"campaign_type":"Awareness"}'::jsonb
      )
    )
  $$,
  'Self-approval guard request can be created'
);

reset role;
insert into public.approval_steps (
  organization_id, change_request_id, revision_id, step_number,
  approver_user_id, assigned_by, due_at
)
select
  request.organization_id, request.id, revision.id, 1,
  request.requester_user_id, request.requester_user_id, now() + interval '1 day'
from public.change_requests as request
join public.change_request_revisions as revision
  on revision.change_request_id = request.id
where request.id = (select id from change_test_ids where key = 'self');
update public.change_requests
set status = 'in_review', submitted_at = now()
where id = (select id from change_test_ids where key = 'self');

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '10000000-0000-0000-0000-000000000002',
  true
);
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.aal', 'aal2', true);
select set_config('request.jwt.claims', '{"aal":"aal2"}', true);
select throws_ok(
  $$
    select public.decide_approval_step(
      (
        select id from public.approval_steps
        where change_request_id = (
          select id from change_test_ids where key = 'self'
        )
      ),
      'approved',
      'Approve own request'
    )
  $$,
  '42501',
  'self_approval_forbidden',
  'Requester cannot approve their own request'
);
select results_eq(
  $$
    select status::text from public.change_requests
    where id = (select id from change_test_ids where key = 'self')
  $$,
  array['in_review'::text],
  'Rejected self-approval preserves the pending request'
);

select * from finish();

rollback;
