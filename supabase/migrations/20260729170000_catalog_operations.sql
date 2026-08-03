begin;

create or replace function app_private.normalize_catalog_name(p_value text)
returns text
language sql
immutable
set search_path = ''
as $$
  select lower(regexp_replace(btrim(p_value), '\s+', ' ', 'g'));
$$;

create or replace function app_private.catalog_code_base(p_value text)
returns text
language sql
immutable
set search_path = ''
as $$
  select coalesce(
    nullif(
      btrim(
        upper(
          regexp_replace(
            translate(
              btrim(p_value),
              'ÁÉÍÓÚÜÑáéíóúüñ',
              'AEIOUUNaeiouun'
            ),
            '[^A-Za-z0-9]+',
            '-',
            'g'
          )
        ),
        '-'
      ),
      ''
    ),
    'CLIENTE'
  );
$$;

create or replace function app_private.require_catalog_manager(
  p_organization_id uuid,
  p_company_id uuid default null
)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if coalesce((select auth.jwt() ->> 'aal'), 'aal1') <> 'aal2'
    or not app_private.has_org_role(
      p_organization_id,
      array['platform_admin', 'org_admin', 'manager']::public.app_role[]
    )
    or (
      p_company_id is not null
      and not app_private.can_access_company(
        p_organization_id,
        p_company_id
      )
    )
  then
    raise exception 'not authorized'
      using errcode = '42501';
  end if;
end;
$$;

revoke all on function app_private.normalize_catalog_name(text)
  from public, anon;
revoke all on function app_private.catalog_code_base(text)
  from public, anon;
revoke all on function app_private.require_catalog_manager(uuid, uuid)
  from public, anon;
grant execute on function app_private.normalize_catalog_name(text)
  to authenticated, service_role;
grant execute on function app_private.catalog_code_base(text)
  to authenticated, service_role;
grant execute on function app_private.require_catalog_manager(uuid, uuid)
  to authenticated, service_role;

drop index public.companies_name_active_unique;
create unique index companies_name_active_unique
  on public.companies (
    organization_id,
    app_private.normalize_catalog_name(name)
  )
  where archived_at is null;

drop index public.brands_name_active_unique;
create unique index brands_name_active_unique
  on public.brands (
    company_id,
    app_private.normalize_catalog_name(name)
  )
  where archived_at is null;

drop index public.platforms_name_active_unique;
create unique index platforms_name_active_unique
  on public.platforms (
    organization_id,
    app_private.normalize_catalog_name(name)
  )
  where archived_at is null;

create or replace function public.create_company(
  p_organization_id uuid,
  p_name public.nonempty_text,
  p_logo_url text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := (select auth.uid());
  v_base text := app_private.catalog_code_base(p_name);
  v_code text := v_base;
  v_counter integer := 2;
  v_id uuid;
  v_name text := regexp_replace(btrim(p_name), '\s+', ' ', 'g');
begin
  perform app_private.require_catalog_manager(p_organization_id);

  while exists (
    select 1
    from public.companies
    where organization_id = p_organization_id
      and code = v_code
  ) loop
    v_code := left(v_base, 34) || '-' || v_counter::text;
    v_counter := v_counter + 1;
  end loop;

  insert into public.companies (
    organization_id,
    code,
    name,
    logo_url,
    created_by
  )
  values (
    p_organization_id,
    v_code,
    v_name,
    nullif(btrim(p_logo_url), ''),
    v_actor
  )
  returning id into v_id;

  insert into public.audit_events (
    organization_id,
    actor_user_id,
    action,
    entity_type,
    entity_id,
    after_data
  )
  values (
    p_organization_id,
    v_actor,
    'company.created',
    'company',
    v_id,
    jsonb_build_object('code', v_code, 'name', v_name)
  );

  return v_id;
end;
$$;

create or replace function public.update_company(
  p_company_id uuid,
  p_name public.nonempty_text,
  p_logo_url text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_before public.companies%rowtype;
  v_actor uuid := (select auth.uid());
  v_name text := regexp_replace(btrim(p_name), '\s+', ' ', 'g');
begin
  select * into v_before
  from public.companies
  where id = p_company_id
  for update;

  if v_before.id is null then
    raise exception 'not found' using errcode = 'P0002';
  end if;

  perform app_private.require_catalog_manager(
    v_before.organization_id,
    v_before.id
  );

  update public.companies
  set name = v_name, logo_url = nullif(btrim(p_logo_url), '')
  where id = p_company_id;

  insert into public.audit_events (
    organization_id, actor_user_id, action, entity_type, entity_id,
    before_data, after_data
  )
  values (
    v_before.organization_id, v_actor, 'company.updated', 'company',
    p_company_id,
    jsonb_build_object('name', v_before.name, 'logo_url', v_before.logo_url),
    jsonb_build_object('name', v_name, 'logo_url', nullif(btrim(p_logo_url), ''))
  );
end;
$$;

create or replace function public.set_company_archived(
  p_company_id uuid,
  p_archived boolean
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_before public.companies%rowtype;
  v_actor uuid := (select auth.uid());
begin
  select * into v_before
  from public.companies
  where id = p_company_id
  for update;

  if v_before.id is null then
    raise exception 'not found' using errcode = 'P0002';
  end if;

  perform app_private.require_catalog_manager(
    v_before.organization_id,
    v_before.id
  );

  update public.companies
  set
    status = (
      case when p_archived then 'archived' else 'active' end
    )::public.catalog_status,
    archived_at = case when p_archived then now() else null end
  where id = p_company_id;

  insert into public.audit_events (
    organization_id, actor_user_id, action, entity_type, entity_id,
    before_data, after_data
  )
  values (
    v_before.organization_id, v_actor,
    case when p_archived then 'company.archived' else 'company.restored' end,
    'company', p_company_id,
    jsonb_build_object('status', v_before.status),
    jsonb_build_object(
      'status',
      case when p_archived then 'archived' else 'active' end
    )
  );
end;
$$;

create or replace function public.create_brand(
  p_company_id uuid,
  p_name public.nonempty_text,
  p_logo_url text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_company public.companies%rowtype;
  v_actor uuid := (select auth.uid());
  v_id uuid;
  v_name text := regexp_replace(btrim(p_name), '\s+', ' ', 'g');
begin
  select * into v_company
  from public.companies
  where id = p_company_id;

  if v_company.id is null or v_company.status <> 'active' then
    raise exception 'company unavailable' using errcode = 'P0002';
  end if;

  perform app_private.require_catalog_manager(
    v_company.organization_id,
    v_company.id
  );

  insert into public.brands (
    organization_id,
    company_id,
    name,
    logo_url,
    created_by
  )
  values (
    v_company.organization_id,
    v_company.id,
    v_name,
    nullif(btrim(p_logo_url), ''),
    v_actor
  )
  returning id into v_id;

  insert into public.audit_events (
    organization_id, actor_user_id, action, entity_type, entity_id, after_data
  )
  values (
    v_company.organization_id, v_actor, 'brand.created', 'brand', v_id,
    jsonb_build_object('company_id', v_company.id, 'name', v_name)
  );

  return v_id;
end;
$$;

create or replace function public.update_brand(
  p_brand_id uuid,
  p_name public.nonempty_text,
  p_logo_url text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_before public.brands%rowtype;
  v_actor uuid := (select auth.uid());
  v_name text := regexp_replace(btrim(p_name), '\s+', ' ', 'g');
begin
  select * into v_before
  from public.brands
  where id = p_brand_id
  for update;

  if v_before.id is null then
    raise exception 'not found' using errcode = 'P0002';
  end if;

  perform app_private.require_catalog_manager(
    v_before.organization_id,
    v_before.company_id
  );

  update public.brands
  set name = v_name, logo_url = nullif(btrim(p_logo_url), '')
  where id = p_brand_id;

  insert into public.audit_events (
    organization_id, actor_user_id, action, entity_type, entity_id,
    before_data, after_data
  )
  values (
    v_before.organization_id, v_actor, 'brand.updated', 'brand', p_brand_id,
    jsonb_build_object('name', v_before.name, 'logo_url', v_before.logo_url),
    jsonb_build_object('name', v_name, 'logo_url', nullif(btrim(p_logo_url), ''))
  );
end;
$$;

create or replace function public.set_brand_archived(
  p_brand_id uuid,
  p_archived boolean
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_before public.brands%rowtype;
  v_actor uuid := (select auth.uid());
begin
  select * into v_before
  from public.brands
  where id = p_brand_id
  for update;

  if v_before.id is null then
    raise exception 'not found' using errcode = 'P0002';
  end if;

  perform app_private.require_catalog_manager(
    v_before.organization_id,
    v_before.company_id
  );

  update public.brands
  set
    status = (
      case when p_archived then 'archived' else 'active' end
    )::public.catalog_status,
    archived_at = case when p_archived then now() else null end
  where id = p_brand_id;

  insert into public.audit_events (
    organization_id, actor_user_id, action, entity_type, entity_id,
    before_data, after_data
  )
  values (
    v_before.organization_id, v_actor,
    case when p_archived then 'brand.archived' else 'brand.restored' end,
    'brand', p_brand_id,
    jsonb_build_object('status', v_before.status),
    jsonb_build_object(
      'status',
      case when p_archived then 'archived' else 'active' end
    )
  );
end;
$$;

create or replace function public.create_platform(
  p_organization_id uuid,
  p_code public.nonempty_text,
  p_name public.nonempty_text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := (select auth.uid());
  v_id uuid;
  v_code text := upper(regexp_replace(btrim(p_code), '[^A-Za-z0-9]+', '-', 'g'));
  v_name text := regexp_replace(btrim(p_name), '\s+', ' ', 'g');
begin
  perform app_private.require_catalog_manager(p_organization_id);

  insert into public.platforms (
    organization_id, code, name, created_by
  )
  values (p_organization_id, v_code, v_name, v_actor)
  returning id into v_id;

  insert into public.audit_events (
    organization_id, actor_user_id, action, entity_type, entity_id, after_data
  )
  values (
    p_organization_id, v_actor, 'platform.created', 'platform', v_id,
    jsonb_build_object('code', v_code, 'name', v_name)
  );

  return v_id;
end;
$$;

create or replace function public.update_platform(
  p_platform_id uuid,
  p_code public.nonempty_text,
  p_name public.nonempty_text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_before public.platforms%rowtype;
  v_actor uuid := (select auth.uid());
  v_code text := upper(regexp_replace(btrim(p_code), '[^A-Za-z0-9]+', '-', 'g'));
  v_name text := regexp_replace(btrim(p_name), '\s+', ' ', 'g');
begin
  select * into v_before
  from public.platforms
  where id = p_platform_id
  for update;

  if v_before.id is null then
    raise exception 'not found' using errcode = 'P0002';
  end if;

  perform app_private.require_catalog_manager(v_before.organization_id);

  update public.platforms
  set code = v_code, name = v_name
  where id = p_platform_id;

  insert into public.audit_events (
    organization_id, actor_user_id, action, entity_type, entity_id,
    before_data, after_data
  )
  values (
    v_before.organization_id, v_actor, 'platform.updated', 'platform',
    p_platform_id,
    jsonb_build_object('code', v_before.code, 'name', v_before.name),
    jsonb_build_object('code', v_code, 'name', v_name)
  );
end;
$$;

create or replace function public.set_platform_archived(
  p_platform_id uuid,
  p_archived boolean
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_before public.platforms%rowtype;
  v_actor uuid := (select auth.uid());
begin
  select * into v_before
  from public.platforms
  where id = p_platform_id
  for update;

  if v_before.id is null then
    raise exception 'not found' using errcode = 'P0002';
  end if;

  perform app_private.require_catalog_manager(v_before.organization_id);

  update public.platforms
  set
    status = (
      case when p_archived then 'archived' else 'active' end
    )::public.catalog_status,
    archived_at = case when p_archived then now() else null end
  where id = p_platform_id;

  insert into public.audit_events (
    organization_id, actor_user_id, action, entity_type, entity_id,
    before_data, after_data
  )
  values (
    v_before.organization_id, v_actor,
    case when p_archived then 'platform.archived' else 'platform.restored' end,
    'platform', p_platform_id,
    jsonb_build_object('status', v_before.status),
    jsonb_build_object(
      'status',
      case when p_archived then 'archived' else 'active' end
    )
  );
end;
$$;

revoke insert, update on public.companies, public.brands, public.platforms
  from authenticated;

revoke all on function public.create_company(uuid, public.nonempty_text, text)
  from public, anon;
revoke all on function public.update_company(uuid, public.nonempty_text, text)
  from public, anon;
revoke all on function public.set_company_archived(uuid, boolean)
  from public, anon;
revoke all on function public.create_brand(uuid, public.nonempty_text, text)
  from public, anon;
revoke all on function public.update_brand(uuid, public.nonempty_text, text)
  from public, anon;
revoke all on function public.set_brand_archived(uuid, boolean)
  from public, anon;
revoke all on function public.create_platform(
  uuid,
  public.nonempty_text,
  public.nonempty_text
) from public, anon;
revoke all on function public.update_platform(
  uuid,
  public.nonempty_text,
  public.nonempty_text
) from public, anon;
revoke all on function public.set_platform_archived(uuid, boolean)
  from public, anon;

grant execute on function public.create_company(
  uuid,
  public.nonempty_text,
  text
) to authenticated;
grant execute on function public.update_company(
  uuid,
  public.nonempty_text,
  text
) to authenticated;
grant execute on function public.set_company_archived(uuid, boolean)
  to authenticated;
grant execute on function public.create_brand(
  uuid,
  public.nonempty_text,
  text
) to authenticated;
grant execute on function public.update_brand(
  uuid,
  public.nonempty_text,
  text
) to authenticated;
grant execute on function public.set_brand_archived(uuid, boolean)
  to authenticated;
grant execute on function public.create_platform(
  uuid,
  public.nonempty_text,
  public.nonempty_text
) to authenticated;
grant execute on function public.update_platform(
  uuid,
  public.nonempty_text,
  public.nonempty_text
) to authenticated;
grant execute on function public.set_platform_archived(uuid, boolean)
  to authenticated;

commit;
