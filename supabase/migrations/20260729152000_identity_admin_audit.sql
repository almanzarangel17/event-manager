begin;

create table public.audit_events (
  id bigint generated always as identity primary key,
  organization_id uuid not null references public.organizations(id) on delete restrict,
  actor_user_id uuid references auth.users(id) on delete set null,
  action public.nonempty_text not null,
  entity_type public.nonempty_text not null,
  entity_id uuid,
  before_data jsonb,
  after_data jsonb,
  request_id uuid,
  occurred_at timestamptz not null default now()
);

create index audit_events_org_time_idx
  on public.audit_events (organization_id, occurred_at desc);

create index audit_events_entity_idx
  on public.audit_events (organization_id, entity_type, entity_id, occurred_at desc);

alter table public.audit_events enable row level security;

create policy audit_events_select_authorized
  on public.audit_events for select
  to authenticated
  using ((select app_private.has_org_role(
    organization_id,
    array['platform_admin', 'org_admin', 'manager', 'auditor']::public.app_role[]
  )));

grant select on public.audit_events to authenticated;

create or replace function app_private.actor_can_administer_org(
  p_organization_id uuid,
  p_actor_user_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.memberships as actor_membership
    where actor_membership.organization_id = p_organization_id
      and actor_membership.user_id = p_actor_user_id
      and actor_membership.status = 'active'
      and actor_membership.role in ('platform_admin', 'org_admin')
  );
$$;

revoke all on function app_private.actor_can_administer_org(uuid, uuid)
  from public, anon, authenticated;

create or replace function public.create_invited_membership(
  p_organization_id uuid,
  p_user_id uuid,
  p_role public.app_role,
  p_actor_user_id uuid,
  p_scope_all_companies boolean default false
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_membership_id uuid;
begin
  if not app_private.actor_can_administer_org(
    p_organization_id,
    p_actor_user_id
  ) then
    raise exception 'not authorized'
      using errcode = '42501';
  end if;

  if p_role = 'platform_admin' then
    raise exception 'platform_admin cannot be assigned through organization invitation'
      using errcode = '22023';
  end if;

  insert into public.memberships (
    organization_id,
    user_id,
    role,
    status,
    scope_all_companies,
    invited_by,
    invited_at
  )
  values (
    p_organization_id,
    p_user_id,
    p_role,
    'invited',
    p_scope_all_companies,
    p_actor_user_id,
    now()
  )
  returning id into v_membership_id;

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
    p_actor_user_id,
    'membership.invited',
    'membership',
    v_membership_id,
    jsonb_build_object(
      'user_id', p_user_id,
      'role', p_role,
      'scope_all_companies', p_scope_all_companies
    )
  );

  return v_membership_id;
end;
$$;

revoke all on function public.create_invited_membership(
  uuid,
  uuid,
  public.app_role,
  uuid,
  boolean
) from public, anon, authenticated;
grant execute on function public.create_invited_membership(
  uuid,
  uuid,
  public.app_role,
  uuid,
  boolean
) to service_role;

create or replace function public.accept_my_invitations()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_membership record;
  v_count integer := 0;
begin
  if (select auth.uid()) is null then
    raise exception 'authentication required'
      using errcode = '42501';
  end if;

  for v_membership in
    update public.memberships
    set
      status = 'active',
      activated_at = now(),
      suspended_at = null,
      updated_at = now()
    where user_id = (select auth.uid())
      and status = 'invited'
    returning id, organization_id, role
  loop
    insert into public.audit_events (
      organization_id,
      actor_user_id,
      action,
      entity_type,
      entity_id,
      before_data,
      after_data
    )
    values (
      v_membership.organization_id,
      (select auth.uid()),
      'membership.accepted',
      'membership',
      v_membership.id,
      jsonb_build_object('status', 'invited'),
      jsonb_build_object('status', 'active', 'role', v_membership.role)
    );
    v_count := v_count + 1;
  end loop;

  return v_count;
end;
$$;

revoke all on function public.accept_my_invitations() from public, anon;
grant execute on function public.accept_my_invitations() to authenticated;

create or replace function public.suspend_membership(
  p_membership_id uuid,
  p_reason public.nonempty_text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_before public.memberships%rowtype;
  v_actor uuid := (select auth.uid());
begin
  if coalesce((select auth.jwt() ->> 'aal'), 'aal1') <> 'aal2' then
    raise exception 'mfa required'
      using errcode = '42501';
  end if;

  select *
  into v_before
  from public.memberships
  where id = p_membership_id
  for update;

  if v_before.id is null
    or not app_private.actor_can_administer_org(
      v_before.organization_id,
      v_actor
    ) then
    raise exception 'not authorized'
      using errcode = '42501';
  end if;

  if v_before.user_id = v_actor then
    raise exception 'administrators cannot suspend their own membership'
      using errcode = '22023';
  end if;

  update public.memberships
  set
    status = 'suspended',
    suspended_at = now(),
    updated_at = now()
  where id = p_membership_id;

  insert into public.audit_events (
    organization_id,
    actor_user_id,
    action,
    entity_type,
    entity_id,
    before_data,
    after_data
  )
  values (
    v_before.organization_id,
    v_actor,
    'membership.suspended',
    'membership',
    p_membership_id,
    jsonb_build_object('status', v_before.status, 'role', v_before.role),
    jsonb_build_object('status', 'suspended', 'reason', p_reason)
  );
end;
$$;

create or replace function public.change_membership_role(
  p_membership_id uuid,
  p_role public.app_role,
  p_reason public.nonempty_text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_before public.memberships%rowtype;
  v_actor uuid := (select auth.uid());
begin
  if coalesce((select auth.jwt() ->> 'aal'), 'aal1') <> 'aal2' then
    raise exception 'mfa required'
      using errcode = '42501';
  end if;

  select *
  into v_before
  from public.memberships
  where id = p_membership_id
  for update;

  if v_before.id is null
    or not app_private.actor_can_administer_org(
      v_before.organization_id,
      v_actor
    ) then
    raise exception 'not authorized'
      using errcode = '42501';
  end if;

  if p_role = 'platform_admin' then
    raise exception 'platform_admin requires platform-level administration'
      using errcode = '22023';
  end if;

  if v_before.user_id = v_actor and p_role not in ('org_admin', 'platform_admin') then
    raise exception 'administrators cannot remove their own administrative role'
      using errcode = '22023';
  end if;

  update public.memberships
  set
    role = p_role,
    updated_at = now()
  where id = p_membership_id;

  insert into public.audit_events (
    organization_id,
    actor_user_id,
    action,
    entity_type,
    entity_id,
    before_data,
    after_data
  )
  values (
    v_before.organization_id,
    v_actor,
    'membership.role_changed',
    'membership',
    p_membership_id,
    jsonb_build_object('role', v_before.role),
    jsonb_build_object('role', p_role, 'reason', p_reason)
  );
end;
$$;

revoke all on function public.suspend_membership(uuid, public.nonempty_text)
  from public, anon;
revoke all on function public.change_membership_role(
  uuid,
  public.app_role,
  public.nonempty_text
) from public, anon;
grant execute on function public.suspend_membership(uuid, public.nonempty_text)
  to authenticated;
grant execute on function public.change_membership_role(
  uuid,
  public.app_role,
  public.nonempty_text
) to authenticated;

commit;
