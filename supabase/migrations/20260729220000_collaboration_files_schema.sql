begin;

create type public.work_task_status as enum (
  'open', 'in_progress', 'blocked', 'completed', 'cancelled'
);
create type public.work_task_priority as enum (
  'low', 'normal', 'high', 'urgent'
);
create type public.file_upload_status as enum (
  'reserved', 'uploaded', 'failed'
);
create type public.file_analysis_status as enum (
  'pending', 'quarantined', 'clean', 'rejected', 'error'
);

create table public.work_tasks (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null,
  campaign_id uuid not null,
  change_request_id uuid references public.change_requests(id)
    on delete cascade,
  title public.nonempty_text not null,
  description text,
  assignee_user_id uuid not null references auth.users(id)
    on delete restrict,
  priority public.work_task_priority not null default 'normal',
  status public.work_task_status not null default 'open',
  due_at timestamptz,
  completion_evidence text,
  completed_by uuid references auth.users(id) on delete restrict,
  completed_at timestamptz,
  created_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (organization_id, campaign_id)
    references public.campaigns(organization_id, id) on delete cascade,
  constraint work_tasks_completion_consistency check (
    (
      status = 'completed'
      and completed_by is not null
      and completed_at is not null
    )
    or (
      status <> 'completed'
      and completed_by is null
      and completed_at is null
    )
  )
);

create index work_tasks_campaign_status_idx
  on public.work_tasks (campaign_id, status, due_at);
create index work_tasks_assignee_status_idx
  on public.work_tasks (assignee_user_id, status, due_at);

create table public.comments (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null,
  campaign_id uuid not null,
  change_request_id uuid references public.change_requests(id)
    on delete cascade,
  parent_comment_id uuid references public.comments(id) on delete cascade,
  current_body public.nonempty_text not null,
  current_version integer not null default 1 check (current_version > 0),
  created_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  edited_at timestamptz,
  archived_at timestamptz,
  foreign key (organization_id, campaign_id)
    references public.campaigns(organization_id, id) on delete cascade,
  unique (organization_id, id)
);

create index comments_resource_created_idx
  on public.comments (campaign_id, change_request_id, created_at);
create index comments_parent_idx on public.comments (parent_comment_id);

create table public.comment_versions (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null,
  comment_id uuid not null,
  version_number integer not null check (version_number > 0),
  body public.nonempty_text not null,
  edited_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  foreign key (organization_id, comment_id)
    references public.comments(organization_id, id) on delete cascade,
  unique (comment_id, version_number),
  unique (organization_id, id)
);

create table public.comment_mentions (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null,
  comment_version_id uuid not null,
  mentioned_user_id uuid not null references auth.users(id)
    on delete cascade,
  created_at timestamptz not null default now(),
  foreign key (organization_id, comment_version_id)
    references public.comment_versions(organization_id, id)
    on delete cascade,
  unique (comment_version_id, mentioned_user_id)
);

create index comment_mentions_user_idx
  on public.comment_mentions (mentioned_user_id, created_at desc);

create table public.external_links (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null,
  campaign_id uuid not null,
  change_request_id uuid references public.change_requests(id)
    on delete cascade,
  label public.nonempty_text not null,
  normalized_url text not null,
  hostname text not null,
  created_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  archived_at timestamptz,
  foreign key (organization_id, campaign_id)
    references public.campaigns(organization_id, id) on delete cascade,
  constraint external_links_https check (
    normalized_url ~ '^https://[A-Za-z0-9]'
    and length(normalized_url) <= 2048
  )
);

create index external_links_resource_idx
  on public.external_links (campaign_id, change_request_id, created_at desc);

create table public.campaign_file_quotas (
  organization_id uuid not null,
  campaign_id uuid not null,
  quota_bytes bigint not null default 2147483648
    check (quota_bytes between 0 and 1099511627776),
  used_bytes bigint not null default 0 check (used_bytes >= 0),
  reserved_bytes bigint not null default 0 check (reserved_bytes >= 0),
  updated_at timestamptz not null default now(),
  primary key (campaign_id),
  foreign key (organization_id, campaign_id)
    references public.campaigns(organization_id, id) on delete cascade,
  constraint campaign_file_quota_capacity check (
    used_bytes + reserved_bytes <= quota_bytes
  )
);

create table public.files (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null,
  campaign_id uuid not null,
  change_request_id uuid references public.change_requests(id)
    on delete cascade,
  storage_bucket text not null default 'campaign-files',
  storage_path text not null,
  original_name public.nonempty_text not null,
  size_bytes bigint not null check (
    size_bytes > 0 and size_bytes <= 26214400
  ),
  declared_mime_type text not null,
  detected_mime_type text not null,
  sha256 text not null check (sha256 ~ '^[a-f0-9]{64}$'),
  upload_status public.file_upload_status not null default 'reserved',
  analysis_status public.file_analysis_status not null default 'pending',
  analysis_details text,
  uploaded_by uuid not null references auth.users(id) on delete restrict,
  uploaded_at timestamptz,
  analyzed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (organization_id, campaign_id)
    references public.campaigns(organization_id, id) on delete cascade,
  unique (storage_bucket, storage_path),
  constraint files_private_bucket check (storage_bucket = 'campaign-files'),
  constraint files_status_consistency check (
    (upload_status = 'reserved' and uploaded_at is null)
    or (upload_status = 'uploaded' and uploaded_at is not null)
    or upload_status = 'failed'
  ),
  constraint files_analysis_consistency check (
    analysis_status <> 'clean'
    or (upload_status = 'uploaded' and analyzed_at is not null)
  )
);

create index files_campaign_created_idx
  on public.files (campaign_id, created_at desc);
create index files_analysis_status_idx
  on public.files (analysis_status, created_at);
create index files_hash_idx on public.files (organization_id, sha256);

create trigger work_tasks_set_updated_at
  before update on public.work_tasks
  for each row execute function app_private.set_updated_at();
create trigger files_set_updated_at
  before update on public.files
  for each row execute function app_private.set_updated_at();
create trigger campaign_file_quotas_set_updated_at
  before update on public.campaign_file_quotas
  for each row execute function app_private.set_updated_at();

create trigger comment_versions_append_only
  before update or delete on public.comment_versions
  for each row execute function app_private.prevent_append_only_mutation();
create trigger comment_mentions_append_only
  before update or delete on public.comment_mentions
  for each row execute function app_private.prevent_append_only_mutation();

create or replace function app_private.can_access_collaboration(
  p_organization_id uuid,
  p_campaign_id uuid,
  p_change_request_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select
    app_private.can_access_campaign(p_organization_id, p_campaign_id)
    and (
      p_change_request_id is null
      or exists (
        select 1
        from public.change_requests as request
        where request.id = p_change_request_id
          and request.organization_id = p_organization_id
          and request.campaign_id = p_campaign_id
          and app_private.can_access_change_request(request.id)
      )
    );
$$;

create or replace function app_private.can_edit_collaboration(
  p_organization_id uuid,
  p_campaign_id uuid,
  p_change_request_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select
    app_private.can_edit_campaign(p_organization_id, p_campaign_id)
    or (
      p_change_request_id is not null
      and exists (
        select 1
        from public.change_requests as request
        where request.id = p_change_request_id
          and request.organization_id = p_organization_id
          and request.campaign_id = p_campaign_id
          and app_private.can_access_change_request(request.id)
      )
    );
$$;

revoke all on function app_private.can_access_collaboration(uuid, uuid, uuid)
  from public, anon;
revoke all on function app_private.can_edit_collaboration(uuid, uuid, uuid)
  from public, anon;
grant execute on function app_private.can_access_collaboration(uuid, uuid, uuid)
  to authenticated, service_role;
grant execute on function app_private.can_edit_collaboration(uuid, uuid, uuid)
  to authenticated, service_role;

alter table public.work_tasks enable row level security;
alter table public.comments enable row level security;
alter table public.comment_versions enable row level security;
alter table public.comment_mentions enable row level security;
alter table public.external_links enable row level security;
alter table public.campaign_file_quotas enable row level security;
alter table public.files enable row level security;

create policy work_tasks_select_resource
  on public.work_tasks for select to authenticated
  using ((
    select app_private.can_access_collaboration(
      organization_id, campaign_id, change_request_id
    )
  ));
create policy comments_select_resource
  on public.comments for select to authenticated
  using ((
    select app_private.can_access_collaboration(
      organization_id, campaign_id, change_request_id
    )
  ));
create policy comment_versions_select_comment
  on public.comment_versions for select to authenticated
  using (
    exists (
      select 1 from public.comments as comment
      where comment.id = comment_id
        and app_private.can_access_collaboration(
          comment.organization_id,
          comment.campaign_id,
          comment.change_request_id
        )
    )
  );
create policy comment_mentions_select_version
  on public.comment_mentions for select to authenticated
  using (
    exists (
      select 1
      from public.comment_versions as version
      join public.comments as comment on comment.id = version.comment_id
      where version.id = comment_version_id
        and app_private.can_access_collaboration(
          comment.organization_id,
          comment.campaign_id,
          comment.change_request_id
        )
    )
  );
create policy external_links_select_resource
  on public.external_links for select to authenticated
  using ((
    select app_private.can_access_collaboration(
      organization_id, campaign_id, change_request_id
    )
  ));
create policy campaign_file_quotas_select_resource
  on public.campaign_file_quotas for select to authenticated
  using ((
    select app_private.can_access_campaign(organization_id, campaign_id)
  ));
create policy files_select_resource
  on public.files for select to authenticated
  using ((
    select app_private.can_access_collaboration(
      organization_id, campaign_id, change_request_id
    )
  ));

grant select on public.work_tasks to authenticated;
grant select on public.comments to authenticated;
grant select on public.comment_versions to authenticated;
grant select on public.comment_mentions to authenticated;
grant select on public.external_links to authenticated;
grant select on public.campaign_file_quotas to authenticated;
grant select on public.files to authenticated;

insert into storage.buckets (
  id, name, public, file_size_limit, allowed_mime_types
)
values (
  'campaign-files',
  'campaign-files',
  false,
  26214400,
  array[
    'application/pdf',
    'image/jpeg',
    'image/png',
    'text/plain',
    'text/csv',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document'
  ]::text[]
)
on conflict (id) do update set
  public = false,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

commit;
