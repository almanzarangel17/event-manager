begin;

create type public.notification_kind as enum (
  'task_assigned',
  'comment_mention',
  'approval_assigned',
  'request_decided',
  'deadline'
);

create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id)
    on delete cascade,
  recipient_user_id uuid not null references auth.users(id) on delete cascade,
  kind public.notification_kind not null,
  title public.nonempty_text not null,
  body text,
  href text not null check (
    href ~ '^/[A-Za-z0-9/_?=&.-]*$'
    and href !~ '^//'
    and length(href) <= 500
  ),
  deduplication_key public.nonempty_text not null,
  read_at timestamptz,
  created_at timestamptz not null default now(),
  unique (organization_id, recipient_user_id, deduplication_key)
);

create index notifications_recipient_unread_idx
  on public.notifications (recipient_user_id, created_at desc)
  where read_at is null;

alter table public.notifications enable row level security;

create policy notifications_select_own
  on public.notifications for select to authenticated
  using (recipient_user_id = (select auth.uid()));

grant select on public.notifications to authenticated;

create or replace function app_private.enqueue_notification(
  p_organization_id uuid,
  p_recipient_user_id uuid,
  p_kind public.notification_kind,
  p_title public.nonempty_text,
  p_body text,
  p_href text,
  p_deduplication_key public.nonempty_text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  if not exists (
    select 1
    from public.memberships
    where organization_id = p_organization_id
      and user_id = p_recipient_user_id
      and status = 'active'
  ) then
    return null;
  end if;

  insert into public.notifications (
    organization_id, recipient_user_id, kind, title, body, href,
    deduplication_key
  )
  values (
    p_organization_id, p_recipient_user_id, p_kind, p_title,
    nullif(btrim(p_body), ''), p_href, p_deduplication_key
  )
  on conflict (organization_id, recipient_user_id, deduplication_key)
  do nothing
  returning id into v_id;

  if v_id is null then
    select id into v_id
    from public.notifications
    where organization_id = p_organization_id
      and recipient_user_id = p_recipient_user_id
      and deduplication_key = p_deduplication_key;
  end if;
  return v_id;
end;
$$;

revoke all on function app_private.enqueue_notification(
  uuid, uuid, public.notification_kind, public.nonempty_text,
  text, text, public.nonempty_text
) from public, anon, authenticated;

create or replace function app_private.notify_task_assignment()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform app_private.enqueue_notification(
    new.organization_id,
    new.assignee_user_id,
    'task_assigned',
    'Nueva tarea asignada',
    new.title::text,
    '/campaigns/' || new.campaign_id::text || '/collaboration',
    'task-assigned:' || new.id::text || ':' || new.assignee_user_id::text
  );
  return new;
end;
$$;

create trigger work_tasks_notify_assignment
  after insert on public.work_tasks
  for each row execute function app_private.notify_task_assignment();

create or replace function app_private.notify_comment_mention()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_comment public.comments%rowtype;
begin
  select comment.* into v_comment
  from public.comment_versions as version
  join public.comments as comment on comment.id = version.comment_id
  where version.id = new.comment_version_id;

  perform app_private.enqueue_notification(
    new.organization_id,
    new.mentioned_user_id,
    'comment_mention',
    'Te mencionaron en un comentario',
    left(v_comment.current_body::text, 240),
    '/campaigns/' || v_comment.campaign_id::text || '/collaboration',
    'comment-mention:' || new.id::text
  );
  return new;
end;
$$;

create trigger comment_mentions_notify
  after insert on public.comment_mentions
  for each row execute function app_private.notify_comment_mention();

create or replace function app_private.notify_approval_assignment()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform app_private.enqueue_notification(
    new.organization_id,
    new.approver_user_id,
    'approval_assigned',
    'Aprobación pendiente',
    'Se te asignó el paso ' || new.step_number::text,
    '/changes/' || new.change_request_id::text,
    'approval-assigned:' || new.id::text || ':' || new.approver_user_id::text
  );
  return new;
end;
$$;

create trigger approval_steps_notify_assignment
  after insert on public.approval_steps
  for each row execute function app_private.notify_approval_assignment();

create or replace function app_private.notify_request_decision()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_request public.change_requests%rowtype;
begin
  select request.* into v_request
  from public.approval_steps as step
  join public.change_requests as request on request.id = step.change_request_id
  where step.id = new.approval_step_id;

  perform app_private.enqueue_notification(
    new.organization_id,
    v_request.requester_user_id,
    'request_decided',
    'Decisión sobre tu solicitud',
    'Resultado: ' || new.decision::text,
    '/changes/' || v_request.id::text,
    'request-decision:' || new.id::text
  );
  return new;
end;
$$;

create trigger approval_decisions_notify_requester
  after insert on public.approval_decisions
  for each row execute function app_private.notify_request_decision();

create or replace function public.mark_notification_read(
  p_notification_id uuid
)
returns timestamptz
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_read_at timestamptz;
begin
  update public.notifications
  set read_at = coalesce(read_at, now())
  where id = p_notification_id
    and recipient_user_id = (select auth.uid())
  returning read_at into v_read_at;

  if v_read_at is null then
    raise exception 'notification not found' using errcode = 'P0002';
  end if;
  return v_read_at;
end;
$$;

revoke all on function public.mark_notification_read(uuid) from public, anon;
grant execute on function public.mark_notification_read(uuid)
  to authenticated;

create or replace view public.campaign_operational_dashboard
with (security_invoker = true)
as
select
  campaign.id,
  campaign.organization_id,
  campaign.company_id,
  campaign.code,
  campaign.name,
  campaign.status,
  campaign.currency,
  campaign.budget,
  campaign.start_date,
  campaign.end_date,
  campaign.owner_user_id,
  coalesce(metric.spend, 0)::numeric(18, 2) as spend,
  metric.latest_as_of_date,
  coalesce(task.open_tasks, 0)::bigint as open_tasks,
  coalesce(request.pending_requests, 0)::bigint as pending_requests
from public.campaigns as campaign
left join lateral (
  select
    sum(campaign_metric.spend)::numeric(18, 2) as spend,
    max(campaign_metric.as_of_date) as latest_as_of_date
  from public.campaign_metrics as campaign_metric
  where campaign_metric.campaign_id = campaign.id
) as metric on true
left join lateral (
  select count(*) as open_tasks
  from public.work_tasks as work_task
  where work_task.campaign_id = campaign.id
    and work_task.status in ('open', 'in_progress', 'blocked')
) as task on true
left join lateral (
  select count(*) as pending_requests
  from public.change_requests as change_request
  where change_request.campaign_id = campaign.id
    and change_request.status in ('draft', 'in_review', 'returned', 'approved')
) as request on true;

create or replace view public.my_work_items
with (security_invoker = true)
as
select
  'task'::text as work_type,
  task.id,
  task.campaign_id as resource_id,
  task.title::text as title,
  task.status::text as status,
  task.priority::text as priority,
  task.due_at,
  '/campaigns/' || task.campaign_id::text || '/collaboration' as href
from public.work_tasks as task
where task.assignee_user_id = (select auth.uid())
  and task.status in ('open', 'in_progress', 'blocked')
union all
select
  'approval'::text,
  step.id,
  step.change_request_id,
  'Aprobación pendiente'::text,
  step.status::text,
  'high'::text,
  step.due_at,
  '/changes/' || step.change_request_id::text
from public.approval_steps as step
where step.approver_user_id = (select auth.uid())
  and step.status = 'pending'
union all
select
  'request'::text,
  request.id,
  request.id,
  request.reason::text,
  request.status::text,
  request.risk_level::text,
  null::timestamptz,
  '/changes/' || request.id::text
from public.change_requests as request
where request.requester_user_id = (select auth.uid())
  and request.status in ('returned', 'conflict');

grant select on public.campaign_operational_dashboard to authenticated;
grant select on public.my_work_items to authenticated;

commit;
