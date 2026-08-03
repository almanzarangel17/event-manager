-- Datos exclusivamente sintéticos para desarrollo local y pruebas de aislamiento.
-- Contraseña de todos los usuarios: Local-only-Password-2026!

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
values
  (
    '00000000-0000-0000-0000-000000000000',
    '10000000-0000-0000-0000-000000000001',
    'authenticated',
    'authenticated',
    'admin.alpha@example.test',
    extensions.crypt('Local-only-Password-2026!', extensions.gen_salt('bf')),
    now(),
    '',
    '',
    '',
    '',
    '{"provider":"email","providers":["email"]}'::jsonb,
    '{"full_name":"Admin Alpha"}'::jsonb,
    now(),
    now()
  ),
  (
    '00000000-0000-0000-0000-000000000000',
    '10000000-0000-0000-0000-000000000002',
    'authenticated',
    'authenticated',
    'collaborator.alpha@example.test',
    extensions.crypt('Local-only-Password-2026!', extensions.gen_salt('bf')),
    now(),
    '',
    '',
    '',
    '',
    '{"provider":"email","providers":["email"]}'::jsonb,
    '{"full_name":"Colaborador Alpha"}'::jsonb,
    now(),
    now()
  ),
  (
    '00000000-0000-0000-0000-000000000000',
    '20000000-0000-0000-0000-000000000001',
    'authenticated',
    'authenticated',
    'admin.beta@example.test',
    extensions.crypt('Local-only-Password-2026!', extensions.gen_salt('bf')),
    now(),
    '',
    '',
    '',
    '',
    '{"provider":"email","providers":["email"]}'::jsonb,
    '{"full_name":"Admin Beta"}'::jsonb,
    now(),
    now()
  )
on conflict (id) do nothing;

insert into public.organizations (
  id,
  name,
  timezone,
  default_currency
)
values
  (
    'a0000000-0000-0000-0000-000000000001',
    'Organización Alpha',
    'America/Santo_Domingo',
    'DOP'
  ),
  (
    'b0000000-0000-0000-0000-000000000001',
    'Organización Beta',
    'America/Santo_Domingo',
    'USD'
  )
on conflict (id) do nothing;

insert into public.memberships (
  id,
  organization_id,
  user_id,
  role,
  status,
  scope_all_companies,
  activated_at
)
values
  (
    'a1000000-0000-0000-0000-000000000001',
    'a0000000-0000-0000-0000-000000000001',
    '10000000-0000-0000-0000-000000000001',
    'org_admin',
    'active',
    true,
    now()
  ),
  (
    'a1000000-0000-0000-0000-000000000002',
    'a0000000-0000-0000-0000-000000000001',
    '10000000-0000-0000-0000-000000000002',
    'collaborator',
    'active',
    false,
    now()
  ),
  (
    'b1000000-0000-0000-0000-000000000001',
    'b0000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000001',
    'org_admin',
    'active',
    true,
    now()
  )
on conflict (organization_id, user_id) do nothing;

insert into public.companies (
  id,
  organization_id,
  code,
  name,
  created_by
)
values
  (
    'a2000000-0000-0000-0000-000000000001',
    'a0000000-0000-0000-0000-000000000001',
    'ALPHA-CLIENT-01',
    'Cliente Alpha Uno',
    '10000000-0000-0000-0000-000000000001'
  ),
  (
    'a2000000-0000-0000-0000-000000000002',
    'a0000000-0000-0000-0000-000000000001',
    'ALPHA-CLIENT-02',
    'Cliente Alpha Dos',
    '10000000-0000-0000-0000-000000000001'
  ),
  (
    'b2000000-0000-0000-0000-000000000001',
    'b0000000-0000-0000-0000-000000000001',
    'BETA-CLIENT-01',
    'Cliente Beta Uno',
    '20000000-0000-0000-0000-000000000001'
  )
on conflict (organization_id, code) do nothing;

insert into public.membership_company_scopes (
  membership_id,
  organization_id,
  company_id,
  granted_by
)
values (
  'a1000000-0000-0000-0000-000000000002',
  'a0000000-0000-0000-0000-000000000001',
  'a2000000-0000-0000-0000-000000000001',
  '10000000-0000-0000-0000-000000000001'
)
on conflict (membership_id, company_id) do nothing;

insert into public.brands (
  id,
  organization_id,
  company_id,
  name,
  created_by
)
values (
  'a3000000-0000-0000-0000-000000000001',
  'a0000000-0000-0000-0000-000000000001',
  'a2000000-0000-0000-0000-000000000001',
  'Marca Alpha',
  '10000000-0000-0000-0000-000000000001'
)
on conflict (id) do nothing;

insert into public.platforms (
  id,
  organization_id,
  code,
  name,
  created_by
)
values
  (
    'a4000000-0000-0000-0000-000000000001',
    'a0000000-0000-0000-0000-000000000001',
    'META',
    'Meta Ads',
    '10000000-0000-0000-0000-000000000001'
  ),
  (
    'a4000000-0000-0000-0000-000000000002',
    'a0000000-0000-0000-0000-000000000001',
    'GOOGLE',
    'Google Ads',
    '10000000-0000-0000-0000-000000000001'
  )
on conflict (organization_id, code) do nothing;
