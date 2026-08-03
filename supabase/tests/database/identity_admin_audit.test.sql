begin;

create extension if not exists pgtap with schema extensions;

select plan(23);

select has_table('public', 'audit_events', 'audit events table exists');
select is(
  (
    select relrowsecurity
    from pg_class
    where oid = 'public.audit_events'::regclass
  ),
  true,
  'RLS is enabled for audit events'
);

set local role authenticated;
select set_config('request.jwt.claim.role', 'authenticated', true);
select throws_ok(
  $$
    select public.suspend_membership(
      'a1000000-0000-0000-0000-000000000002',
      'Missing MFA test'
    )
  $$,
  '42501',
  'mfa required',
  'Privileged membership changes require an aal2 session'
);
select set_config('request.jwt.claim.aal', 'aal2', true);
select set_config('request.jwt.claims', '{"aal":"aal2"}', true);
select set_config(
  'request.jwt.claim.sub',
  '10000000-0000-0000-0000-000000000002',
  true
);

select throws_ok(
  $$
    select public.change_membership_role(
      'a1000000-0000-0000-0000-000000000001',
      'manager',
      'Unauthorized test'
    )
  $$,
  '42501',
  'not authorized',
  'Collaborator cannot change organization roles'
);

select set_config(
  'request.jwt.claim.sub',
  '20000000-0000-0000-0000-000000000001',
  true
);

select throws_ok(
  $$
    select public.suspend_membership(
      'a1000000-0000-0000-0000-000000000002',
      'Cross organization test'
    )
  $$,
  '42501',
  'not authorized',
  'Beta admin cannot suspend an Alpha membership'
);

select set_config(
  'request.jwt.claim.sub',
  '10000000-0000-0000-0000-000000000001',
  true
);

select lives_ok(
  $$
    select public.change_membership_role(
      'a1000000-0000-0000-0000-000000000002',
      'approver',
      'Operational approval responsibility'
    )
  $$,
  'Alpha admin can change a collaborator role'
);
select results_eq(
  $$
    select role::text
    from public.memberships
    where id = 'a1000000-0000-0000-0000-000000000002'
  $$,
  array['approver'::text],
  'Role change is persisted'
);
select results_eq(
  $$
    select count(*)::bigint
    from public.audit_events
    where action = 'membership.role_changed'
      and entity_id = 'a1000000-0000-0000-0000-000000000002'
  $$,
  array[1::bigint],
  'Role change adds one audit event'
);

select lives_ok(
  $$
    select public.suspend_membership(
      'a1000000-0000-0000-0000-000000000002',
      'Access no longer required'
    )
  $$,
  'Alpha admin can suspend another membership'
);
select results_eq(
  $$
    select status::text
    from public.memberships
    where id = 'a1000000-0000-0000-0000-000000000002'
  $$,
  array['suspended'::text],
  'Suspension is persisted'
);
select results_eq(
  $$
    select count(*)::bigint
    from public.audit_events
    where action = 'membership.suspended'
      and entity_id = 'a1000000-0000-0000-0000-000000000002'
  $$,
  array[1::bigint],
  'Suspension adds one audit event'
);
select throws_ok(
  $$
    select public.suspend_membership(
      'a1000000-0000-0000-0000-000000000001',
      'Self suspension test'
    )
  $$,
  '22023',
  'administrators cannot suspend their own membership',
  'Administrator cannot suspend their own membership'
);
select throws_ok(
  $$
    update public.audit_events
    set action = 'tampered'
    where organization_id = 'a0000000-0000-0000-0000-000000000001'
  $$,
  '42501',
  'permission denied for table audit_events',
  'Authenticated administrators cannot mutate audit events'
);

reset role;

insert into auth.users (
  instance_id,
  id,
  aud,
  role,
  email,
  encrypted_password,
  email_confirmed_at,
  confirmation_token,
  recovery_token,
  email_change_token_new,
  email_change,
  raw_app_meta_data,
  raw_user_meta_data,
  created_at,
  updated_at
)
values (
  '00000000-0000-0000-0000-000000000000',
  '30000000-0000-0000-0000-000000000001',
  'authenticated',
  'authenticated',
  'invited.user@example.test',
  extensions.crypt('Local-only-Password-2026!', extensions.gen_salt('bf')),
  now(),
  '',
  '',
  '',
  '',
  '{"provider":"email","providers":["email"]}'::jsonb,
  '{"full_name":"Invited User"}'::jsonb,
  now(),
  now()
);

set local role service_role;

select lives_ok(
  $$
    select public.create_invited_membership(
      'a0000000-0000-0000-0000-000000000001',
      '30000000-0000-0000-0000-000000000001',
      'collaborator',
      '10000000-0000-0000-0000-000000000001',
      false
    )
  $$,
  'Service role can create an invitation authorized by an organization admin'
);

reset role;

select results_eq(
  $$
    select status::text
    from public.memberships
    where organization_id = 'a0000000-0000-0000-0000-000000000001'
      and user_id = '30000000-0000-0000-0000-000000000001'
  $$,
  array['invited'::text],
  'New membership remains invited until acceptance'
);
select results_eq(
  $$
    select count(*)::bigint
    from public.audit_events
    where action = 'membership.invited'
      and actor_user_id = '10000000-0000-0000-0000-000000000001'
  $$,
  array[1::bigint],
  'Invitation adds one audit event'
);

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '30000000-0000-0000-0000-000000000001',
  true
);
select set_config('request.jwt.claim.role', 'authenticated', true);

select results_eq(
  $$ select public.accept_my_invitations() $$,
  array[1],
  'Invited user activates their pending membership'
);
select results_eq(
  $$
    select status::text
    from public.memberships
    where organization_id = 'a0000000-0000-0000-0000-000000000001'
      and user_id = '30000000-0000-0000-0000-000000000001'
  $$,
  array['active'::text],
  'Accepted membership becomes active'
);
select results_eq(
  $$
    select count(*)::bigint
    from public.audit_events
    where action = 'membership.accepted'
      and actor_user_id = '30000000-0000-0000-0000-000000000001'
  $$,
  array[0::bigint],
  'New collaborator cannot read audit events even for their acceptance'
);

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '10000000-0000-0000-0000-000000000001',
  true
);

select results_eq(
  $$
    select count(*)::bigint
    from public.audit_events
    where action = 'membership.accepted'
      and actor_user_id = '30000000-0000-0000-0000-000000000001'
  $$,
  array[1::bigint],
  'Organization admin can read the invitation acceptance audit event'
);
select results_eq(
  $$
    select count(*)::bigint
    from public.audit_events
    where organization_id = 'b0000000-0000-0000-0000-000000000001'
  $$,
  array[0::bigint],
  'Alpha admin cannot read Beta audit events'
);

select set_config(
  'request.jwt.claim.sub',
  '10000000-0000-0000-0000-000000000002',
  true
);

select results_eq(
  $$ select count(*)::bigint from public.organizations $$,
  array[0::bigint],
  'Suspended membership no longer grants organization access'
);
select results_eq(
  $$ select count(*)::bigint from public.companies $$,
  array[0::bigint],
  'Suspended membership no longer grants company access'
);

select * from finish();

rollback;
