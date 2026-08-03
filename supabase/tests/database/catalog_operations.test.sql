begin;

create extension if not exists pgtap with schema extensions;

select plan(28);

create temporary table catalog_test_ids (
  key text primary key,
  id uuid not null
) on commit drop;
grant select, insert, update, delete on catalog_test_ids to authenticated;

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '10000000-0000-0000-0000-000000000001',
  true
);
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.aal', 'aal2', true);
select set_config('request.jwt.claims', '{"aal":"aal2"}', true);

select is(
  app_private.normalize_catalog_name('  Empresa   Ejemplo  '),
  'empresa ejemplo',
  'Catalog names normalize case and repeated whitespace'
);
select is(
  app_private.catalog_code_base('Empresa de Prueba'),
  'EMPRESA-DE-PRUEBA',
  'Readable code bases are generated from names'
);

select lives_ok(
  $$
    insert into catalog_test_ids (key, id)
    values (
      'company-original',
      public.create_company(
        'a0000000-0000-0000-0000-000000000001',
        '  Nueva   Compañía  ',
        null
      )
    )
  $$,
  'Organization admin can create a company through the catalog RPC'
);
select results_eq(
  $$
    select name::text
    from public.companies
    where id = (select id from catalog_test_ids where key = 'company-original')
  $$,
  array['Nueva Compañía'::text],
  'Company display names are whitespace-normalized'
);
select ok(
  (
    select code like 'NUEVA-COMPA%'
    from public.companies
    where id = (select id from catalog_test_ids where key = 'company-original')
  ),
  'Company receives a readable generated code'
);
select results_eq(
  $$
    select count(*)::bigint
    from public.audit_events
    where action = 'company.created'
      and entity_id = (
        select id from catalog_test_ids where key = 'company-original'
      )
  $$,
  array[1::bigint],
  'Company creation is audited transactionally'
);
select throws_ok(
  $$
    select public.create_company(
      'a0000000-0000-0000-0000-000000000001',
      'nueva compañía',
      null
    )
  $$,
  '23505',
  null,
  'Normalized active company names cannot be duplicated'
);

select lives_ok(
  $$
    select public.set_company_archived(
      (select id from catalog_test_ids where key = 'company-original'),
      true
    )
  $$,
  'Company can be archived'
);
select results_eq(
  $$
    select status::text
    from public.companies
    where id = (select id from catalog_test_ids where key = 'company-original')
  $$,
  array['archived'::text],
  'Archived company remains stored'
);
select results_eq(
  $$
    select count(*)::bigint
    from public.audit_events
    where action = 'company.archived'
      and entity_id = (
        select id from catalog_test_ids where key = 'company-original'
      )
  $$,
  array[1::bigint],
  'Company archive is audited'
);
select lives_ok(
  $$
    insert into catalog_test_ids (key, id)
    values (
      'company-active',
      public.create_company(
        'a0000000-0000-0000-0000-000000000001',
        'Nueva Compañía',
        null
      )
    )
  $$,
  'Archived names can be reused by a new active company'
);
select isnt(
  (
    select code::text
    from public.companies
    where id = (select id from catalog_test_ids where key = 'company-original')
  ),
  (
    select code::text
    from public.companies
    where id = (select id from catalog_test_ids where key = 'company-active')
  ),
  'Generated company codes remain unique across history'
);
select throws_ok(
  $$
    select public.set_company_archived(
      (select id from catalog_test_ids where key = 'company-original'),
      false
    )
  $$,
  '23505',
  null,
  'Restoring a company cannot create an active normalized duplicate'
);

select lives_ok(
  $$
    insert into catalog_test_ids (key, id)
    values (
      'brand-original',
      public.create_brand(
        (select id from catalog_test_ids where key = 'company-active'),
        ' Marca   Principal ',
        null
      )
    )
  $$,
  'Manager can create a brand under an active company'
);
select results_eq(
  $$
    select count(*)::bigint
    from public.audit_events
    where action = 'brand.created'
      and entity_id = (
        select id from catalog_test_ids where key = 'brand-original'
      )
  $$,
  array[1::bigint],
  'Brand creation is audited'
);
select throws_ok(
  $$
    select public.create_brand(
      (select id from catalog_test_ids where key = 'company-active'),
      'marca principal',
      null
    )
  $$,
  '23505',
  null,
  'Normalized active brand names are unique within a company'
);
select lives_ok(
  $$
    select public.set_brand_archived(
      (select id from catalog_test_ids where key = 'brand-original'),
      true
    )
  $$,
  'Brand can be archived'
);
select results_eq(
  $$
    select count(*)::bigint
    from public.brands
    where id = (select id from catalog_test_ids where key = 'brand-original')
      and status = 'archived'
  $$,
  array[1::bigint],
  'Archived brand remains visible as history'
);
select lives_ok(
  $$
    insert into catalog_test_ids (key, id)
    values (
      'brand-active',
      public.create_brand(
        (select id from catalog_test_ids where key = 'company-active'),
        'Marca Principal',
        null
      )
    )
  $$,
  'Archived brand names can be reused'
);

select lives_ok(
  $$
    insert into catalog_test_ids (key, id)
    values (
      'platform',
      public.create_platform(
        'a0000000-0000-0000-0000-000000000001',
        ' tik tok ',
        ' TikTok   Ads '
      )
    )
  $$,
  'Manager can create a platform'
);
select results_eq(
  $$
    select code::text
    from public.platforms
    where id = (select id from catalog_test_ids where key = 'platform')
  $$,
  array['TIK-TOK'::text],
  'Platform code is normalized'
);
select throws_ok(
  $$
    select public.create_platform(
      'a0000000-0000-0000-0000-000000000001',
      'TIKTOK-SECOND',
      'tiktok ads'
    )
  $$,
  '23505',
  null,
  'Normalized platform names are unique within the organization'
);
select lives_ok(
  $$
    select public.set_platform_archived(
      (select id from catalog_test_ids where key = 'platform'),
      true
    )
  $$,
  'Platform can be disabled'
);
select results_eq(
  $$
    select status::text
    from public.platforms
    where id = (select id from catalog_test_ids where key = 'platform')
  $$,
  array['archived'::text],
  'Disabled platform remains stored for historical references'
);

select set_config(
  'request.jwt.claim.sub',
  '10000000-0000-0000-0000-000000000002',
  true
);
select throws_ok(
  $$
    select public.create_brand(
      'a2000000-0000-0000-0000-000000000001',
      'Forbidden Brand',
      null
    )
  $$,
  '42501',
  'not authorized',
  'Collaborator cannot mutate the catalog'
);

select set_config(
  'request.jwt.claim.sub',
  '20000000-0000-0000-0000-000000000001',
  true
);
select throws_ok(
  $$
    select public.create_company(
      'a0000000-0000-0000-0000-000000000001',
      'Cross Organization',
      null
    )
  $$,
  '42501',
  'not authorized',
  'Administrator cannot mutate another organization catalog'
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
    select public.update_company(
      (select id from catalog_test_ids where key = 'company-active'),
      'No MFA Update',
      null
    )
  $$,
  '42501',
  'not authorized',
  'Catalog mutations require MFA for privileged roles'
);

select set_config('request.jwt.claim.aal', 'aal2', true);
select set_config('request.jwt.claims', '{"aal":"aal2"}', true);
select throws_ok(
  $$
    insert into public.companies (
      organization_id, code, name, created_by
    )
    values (
      'a0000000-0000-0000-0000-000000000001',
      'DIRECT',
      'Direct Insert',
      '10000000-0000-0000-0000-000000000001'
    )
  $$,
  '42501',
  'permission denied for table companies',
  'Authenticated clients cannot bypass audited catalog RPCs'
);

select * from finish();

rollback;
