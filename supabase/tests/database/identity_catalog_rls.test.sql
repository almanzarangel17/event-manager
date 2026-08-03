begin;

create extension if not exists pgtap with schema extensions;

select plan(27);

select has_table('public', 'organizations', 'organizations table exists');
select has_table('public', 'memberships', 'memberships table exists');
select has_table('public', 'companies', 'companies table exists');
select has_table('public', 'brands', 'brands table exists');
select has_table('public', 'platforms', 'platforms table exists');
select is(
  (
    select relrowsecurity
    from pg_class
    where oid = 'public.companies'::regclass
  ),
  true,
  'RLS is enabled for companies'
);

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '10000000-0000-0000-0000-000000000001',
  true
);
select set_config('request.jwt.claim.role', 'authenticated', true);
select throws_ok(
  $$
    select public.create_company(
      'a0000000-0000-0000-0000-000000000001',
      'No MFA Company',
      null
    )
  $$,
  '42501',
  'not authorized',
  'Privileged catalog mutations require an aal2 session'
);
select set_config('request.jwt.claim.aal', 'aal2', true);
select set_config('request.jwt.claims', '{"aal":"aal2"}', true);

select results_eq(
  $$ select count(*)::bigint from public.organizations $$,
  array[1::bigint],
  'Alpha admin sees one organization'
);
select results_eq(
  $$ select count(*)::bigint from public.companies $$,
  array[2::bigint],
  'Alpha admin sees both Alpha companies'
);
select results_eq(
  $$ select count(*)::bigint from public.memberships $$,
  array[2::bigint],
  'Alpha admin sees both Alpha memberships'
);
select results_eq(
  $$ select count(*)::bigint from public.platforms $$,
  array[2::bigint],
  'Alpha admin sees the Alpha platform catalog'
);
select ok(
  app_private.has_org_role(
    'a0000000-0000-0000-0000-000000000001',
    array['org_admin']::public.app_role[]
  ),
  'Alpha admin has the expected organization role'
);

select set_config(
  'request.jwt.claim.sub',
  '20000000-0000-0000-0000-000000000001',
  true
);

select results_eq(
  $$ select count(*)::bigint from public.organizations $$,
  array[1::bigint],
  'Beta admin sees one organization'
);
select results_eq(
  $$ select count(*)::bigint from public.companies $$,
  array[1::bigint],
  'Beta admin sees only the Beta company'
);
select results_eq(
  $$
    select count(*)::bigint
    from public.companies
    where organization_id = 'a0000000-0000-0000-0000-000000000001'
  $$,
  array[0::bigint],
  'Beta admin cannot see Alpha companies'
);

select set_config(
  'request.jwt.claim.sub',
  '10000000-0000-0000-0000-000000000002',
  true
);

select results_eq(
  $$ select count(*)::bigint from public.organizations $$,
  array[1::bigint],
  'Alpha collaborator sees their organization'
);
select results_eq(
  $$ select count(*)::bigint from public.companies $$,
  array[1::bigint],
  'Alpha collaborator sees only the scoped company'
);
select results_eq(
  $$ select count(*)::bigint from public.brands $$,
  array[1::bigint],
  'Alpha collaborator sees brands in the scoped company'
);
select results_eq(
  $$ select count(*)::bigint from public.memberships $$,
  array[1::bigint],
  'Alpha collaborator sees only their membership'
);
select results_eq(
  $$ select count(*)::bigint from public.membership_company_scopes $$,
  array[1::bigint],
  'Alpha collaborator sees their company scope'
);
select results_eq(
  $$
    select count(*)::bigint
    from public.organizations
    where id = 'b0000000-0000-0000-0000-000000000001'
  $$,
  array[0::bigint],
  'Alpha collaborator cannot see the Beta organization'
);
select ok(
  app_private.can_access_company(
    'a0000000-0000-0000-0000-000000000001',
    'a2000000-0000-0000-0000-000000000001'
  ),
  'Collaborator can access the explicitly scoped company'
);
select is(
  app_private.can_access_company(
    'a0000000-0000-0000-0000-000000000001',
    'a2000000-0000-0000-0000-000000000002'
  ),
  false,
  'Collaborator cannot access an unscoped company'
);
select is(
  app_private.has_org_role(
    'a0000000-0000-0000-0000-000000000001',
    array['org_admin', 'manager']::public.app_role[]
  ),
  false,
  'Collaborator does not inherit a privileged role'
);
select throws_ok(
  $$
    select public.create_company(
      'a0000000-0000-0000-0000-000000000001',
      'Forbidden Company',
      null
    )
  $$,
  '42501',
  'not authorized',
  'Collaborator cannot create a company'
);

select set_config(
  'request.jwt.claim.sub',
  '10000000-0000-0000-0000-000000000001',
  true
);

select lives_ok(
  $$
    select public.create_company(
      'a0000000-0000-0000-0000-000000000001',
      'Allowed Company',
      null
    )
  $$,
  'Organization admin can create a company in their organization'
);
select throws_ok(
  $$
    select public.create_company(
      'b0000000-0000-0000-0000-000000000001',
      'Cross Organization Company',
      null
    )
  $$,
  '42501',
  'not authorized',
  'Organization admin cannot create a company in another organization'
);

select * from finish();

rollback;
