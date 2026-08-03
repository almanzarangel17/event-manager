begin;

create or replace function app_private.validate_collaboration_context(
  p_campaign_id uuid,
  p_change_request_id uuid
)
returns public.campaigns
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_campaign public.campaigns%rowtype;
begin
  select * into v_campaign
  from public.campaigns where id = p_campaign_id;

  if v_campaign.id is null
    or not app_private.can_edit_collaboration(
      v_campaign.organization_id,
      v_campaign.id,
      p_change_request_id
    )
  then
    raise exception 'not authorized' using errcode = '42501';
  end if;

  if p_change_request_id is not null
    and not exists (
      select 1
      from public.change_requests
      where id = p_change_request_id
        and organization_id = v_campaign.organization_id
        and campaign_id = v_campaign.id
    )
  then
    raise exception 'change request does not belong to campaign'
      using errcode = '22023';
  end if;

  return v_campaign;
end;
$$;

revoke all on function app_private.validate_collaboration_context(uuid, uuid)
  from public, anon, authenticated;

create or replace function public.create_work_task(
  p_campaign_id uuid,
  p_change_request_id uuid,
  p_title public.nonempty_text,
  p_description text,
  p_assignee_user_id uuid,
  p_priority public.work_task_priority,
  p_due_at timestamptz
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := (select auth.uid());
  v_campaign public.campaigns%rowtype;
  v_id uuid;
begin
  v_campaign := app_private.validate_collaboration_context(
    p_campaign_id, p_change_request_id
  );

  if not exists (
    select 1
    from public.memberships
    where organization_id = v_campaign.organization_id
      and user_id = p_assignee_user_id
      and status = 'active'
  ) then
    raise exception 'assignee is not an active organization member'
      using errcode = '22023';
  end if;

  insert into public.work_tasks (
    organization_id, campaign_id, change_request_id, title, description,
    assignee_user_id, priority, due_at, created_by
  )
  values (
    v_campaign.organization_id, v_campaign.id, p_change_request_id,
    regexp_replace(btrim(p_title), '\s+', ' ', 'g'),
    nullif(btrim(p_description), ''), p_assignee_user_id,
    p_priority, p_due_at, v_actor
  )
  returning id into v_id;

  insert into public.audit_events (
    organization_id, actor_user_id, action, entity_type, entity_id, after_data
  )
  values (
    v_campaign.organization_id, v_actor, 'work_task.created',
    'work_task', v_id,
    jsonb_build_object(
      'campaign_id', v_campaign.id,
      'change_request_id', p_change_request_id,
      'assignee_user_id', p_assignee_user_id,
      'priority', p_priority
    )
  );
  return v_id;
end;
$$;

create or replace function public.transition_work_task(
  p_task_id uuid,
  p_status public.work_task_status,
  p_completion_evidence text default null
)
returns public.work_task_status
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := (select auth.uid());
  v_task public.work_tasks%rowtype;
begin
  select * into v_task
  from public.work_tasks where id = p_task_id for update;

  if v_task.id is null
    or not app_private.can_edit_collaboration(
      v_task.organization_id,
      v_task.campaign_id,
      v_task.change_request_id
    )
    or (
      v_actor not in (v_task.assignee_user_id, v_task.created_by)
      and not app_private.has_org_role(
        v_task.organization_id,
        array['platform_admin', 'org_admin', 'manager']::public.app_role[]
      )
    )
  then
    raise exception 'not authorized' using errcode = '42501';
  end if;

  if p_status = 'completed' then
    update public.work_tasks
    set
      status = p_status,
      completion_evidence = nullif(btrim(p_completion_evidence), ''),
      completed_by = v_actor,
      completed_at = now()
    where id = v_task.id;
  else
    update public.work_tasks
    set
      status = p_status,
      completion_evidence = null,
      completed_by = null,
      completed_at = null
    where id = v_task.id;
  end if;

  insert into public.audit_events (
    organization_id, actor_user_id, action, entity_type, entity_id,
    before_data, after_data
  )
  values (
    v_task.organization_id, v_actor, 'work_task.transitioned',
    'work_task', v_task.id,
    jsonb_build_object('status', v_task.status),
    jsonb_build_object(
      'status', p_status,
      'completion_evidence', nullif(btrim(p_completion_evidence), '')
    )
  );
  return p_status;
end;
$$;

create or replace function app_private.insert_comment_version(
  p_comment public.comments,
  p_body public.nonempty_text,
  p_actor uuid,
  p_mentions uuid[]
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_version_id uuid;
begin
  if (
    select count(distinct mentioned_user_id)
    from unnest(coalesce(p_mentions, array[]::uuid[])) as mentioned_user_id
  ) <> (
    select count(*)
    from public.memberships
    where organization_id = p_comment.organization_id
      and user_id = any(coalesce(p_mentions, array[]::uuid[]))
      and status = 'active'
  ) then
    raise exception 'mention is not an active organization member'
      using errcode = '22023';
  end if;

  insert into public.comment_versions (
    organization_id, comment_id, version_number, body, edited_by
  )
  values (
    p_comment.organization_id, p_comment.id, p_comment.current_version,
    btrim(p_body), p_actor
  )
  returning id into v_version_id;

  insert into public.comment_mentions (
    organization_id, comment_version_id, mentioned_user_id
  )
  select
    p_comment.organization_id, v_version_id, mentioned_user_id
  from unnest(coalesce(p_mentions, array[]::uuid[])) as mentioned_user_id;

  return v_version_id;
end;
$$;

revoke all on function app_private.insert_comment_version(
  public.comments, public.nonempty_text, uuid, uuid[]
) from public, anon, authenticated;

create or replace function public.create_comment(
  p_campaign_id uuid,
  p_change_request_id uuid,
  p_parent_comment_id uuid,
  p_body public.nonempty_text,
  p_mentioned_user_ids uuid[] default array[]::uuid[]
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := (select auth.uid());
  v_campaign public.campaigns%rowtype;
  v_comment public.comments%rowtype;
  v_parent public.comments%rowtype;
begin
  v_campaign := app_private.validate_collaboration_context(
    p_campaign_id, p_change_request_id
  );

  if p_parent_comment_id is not null then
    select * into v_parent
    from public.comments where id = p_parent_comment_id;
    if v_parent.id is null
      or v_parent.organization_id <> v_campaign.organization_id
      or v_parent.campaign_id <> v_campaign.id
      or v_parent.change_request_id is distinct from p_change_request_id
    then
      raise exception 'parent comment belongs to another resource'
        using errcode = '22023';
    end if;
  end if;

  insert into public.comments (
    organization_id, campaign_id, change_request_id,
    parent_comment_id, current_body, created_by
  )
  values (
    v_campaign.organization_id, v_campaign.id, p_change_request_id,
    p_parent_comment_id, btrim(p_body), v_actor
  )
  returning * into v_comment;

  perform app_private.insert_comment_version(
    v_comment, p_body, v_actor, p_mentioned_user_ids
  );

  insert into public.audit_events (
    organization_id, actor_user_id, action, entity_type, entity_id, after_data
  )
  values (
    v_campaign.organization_id, v_actor, 'comment.created',
    'comment', v_comment.id,
    jsonb_build_object(
      'campaign_id', v_campaign.id,
      'change_request_id', p_change_request_id,
      'parent_comment_id', p_parent_comment_id,
      'mentioned_user_ids', to_jsonb(p_mentioned_user_ids)
    )
  );
  return v_comment.id;
end;
$$;

create or replace function public.edit_comment(
  p_comment_id uuid,
  p_body public.nonempty_text,
  p_mentioned_user_ids uuid[] default array[]::uuid[]
)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := (select auth.uid());
  v_comment public.comments%rowtype;
begin
  select * into v_comment
  from public.comments where id = p_comment_id for update;

  if v_comment.id is null
    or v_comment.created_by <> v_actor
    or v_comment.archived_at is not null
    or now() > v_comment.created_at + interval '30 minutes'
    or not app_private.can_access_collaboration(
      v_comment.organization_id,
      v_comment.campaign_id,
      v_comment.change_request_id
    )
  then
    raise exception 'comment cannot be edited' using errcode = '42501';
  end if;

  update public.comments
  set
    current_body = btrim(p_body),
    current_version = current_version + 1,
    edited_at = now()
  where id = v_comment.id
  returning * into v_comment;

  perform app_private.insert_comment_version(
    v_comment, p_body, v_actor, p_mentioned_user_ids
  );

  insert into public.audit_events (
    organization_id, actor_user_id, action, entity_type, entity_id, after_data
  )
  values (
    v_comment.organization_id, v_actor, 'comment.edited',
    'comment', v_comment.id,
    jsonb_build_object('version', v_comment.current_version)
  );
  return v_comment.current_version;
end;
$$;

create or replace function public.create_external_link(
  p_campaign_id uuid,
  p_change_request_id uuid,
  p_label public.nonempty_text,
  p_url text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := (select auth.uid());
  v_campaign public.campaigns%rowtype;
  v_url text := btrim(p_url);
  v_rest text;
  v_authority text;
  v_hostname text;
  v_id uuid;
begin
  v_campaign := app_private.validate_collaboration_context(
    p_campaign_id, p_change_request_id
  );

  if length(v_url) > 2048 or v_url !~* '^https://' then
    raise exception 'only HTTPS links are allowed' using errcode = '22023';
  end if;

  v_rest := regexp_replace(v_url, '^https://', '', 'i');
  v_authority := substring(v_rest from '^([^/?#]+)');
  if v_authority is null
    or v_authority like '%@%'
    or v_authority !~* '^[A-Z0-9.-]+(:[0-9]{1,5})?$'
  then
    raise exception 'invalid HTTPS authority' using errcode = '22023';
  end if;

  v_hostname := lower(split_part(v_authority, ':', 1));
  if v_hostname in ('localhost', '0.0.0.0', '127.0.0.1')
    or v_hostname ~ '^127\.'
    or v_hostname ~ '^10\.'
    or v_hostname ~ '^192\.168\.'
    or v_hostname ~ '^169\.254\.'
    or v_hostname ~ '^172\.(1[6-9]|2[0-9]|3[01])\.'
  then
    raise exception 'private or local link is not allowed' using errcode = '22023';
  end if;

  v_url := 'https://' || lower(v_authority)
    || substring(v_rest from length(v_authority) + 1);

  insert into public.external_links (
    organization_id, campaign_id, change_request_id,
    label, normalized_url, hostname, created_by
  )
  values (
    v_campaign.organization_id, v_campaign.id, p_change_request_id,
    regexp_replace(btrim(p_label), '\s+', ' ', 'g'),
    v_url, v_hostname, v_actor
  )
  returning id into v_id;

  insert into public.audit_events (
    organization_id, actor_user_id, action, entity_type, entity_id, after_data
  )
  values (
    v_campaign.organization_id, v_actor, 'external_link.created',
    'external_link', v_id,
    jsonb_build_object(
      'campaign_id', v_campaign.id,
      'change_request_id', p_change_request_id,
      'hostname', v_hostname
    )
  );
  return v_id;
end;
$$;

create or replace function public.reserve_file_upload(
  p_campaign_id uuid,
  p_change_request_id uuid,
  p_original_name public.nonempty_text,
  p_size_bytes bigint,
  p_declared_mime_type text,
  p_detected_mime_type text,
  p_sha256 text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := (select auth.uid());
  v_campaign public.campaigns%rowtype;
  v_quota public.campaign_file_quotas%rowtype;
  v_id uuid := gen_random_uuid();
  v_path text;
  v_allowed constant text[] := array[
    'application/pdf',
    'image/jpeg',
    'image/png',
    'text/plain',
    'text/csv',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document'
  ];
begin
  v_campaign := app_private.validate_collaboration_context(
    p_campaign_id, p_change_request_id
  );

  if p_size_bytes <= 0 or p_size_bytes > 26214400 then
    raise exception 'file exceeds 25 MB or is empty' using errcode = '22023';
  end if;
  if p_declared_mime_type <> p_detected_mime_type
    or not (p_detected_mime_type = any(v_allowed))
  then
    raise exception 'file MIME type is not allowed or does not match'
      using errcode = '22023';
  end if;
  if lower(p_sha256) !~ '^[a-f0-9]{64}$'
    or length(p_original_name) > 255
    or p_original_name ~ '[\x00-\x1F]'
  then
    raise exception 'invalid file metadata' using errcode = '22023';
  end if;

  insert into public.campaign_file_quotas (organization_id, campaign_id)
  values (v_campaign.organization_id, v_campaign.id)
  on conflict (campaign_id) do nothing;

  select * into v_quota
  from public.campaign_file_quotas
  where campaign_id = v_campaign.id
  for update;

  if v_quota.used_bytes + v_quota.reserved_bytes + p_size_bytes
    > v_quota.quota_bytes
  then
    raise exception 'campaign file quota exceeded' using errcode = '54000';
  end if;

  update public.campaign_file_quotas
  set reserved_bytes = reserved_bytes + p_size_bytes
  where campaign_id = v_campaign.id;

  v_path := v_campaign.organization_id::text || '/'
    || v_campaign.id::text || '/' || v_id::text;

  insert into public.files (
    id, organization_id, campaign_id, change_request_id, storage_path,
    original_name, size_bytes, declared_mime_type, detected_mime_type,
    sha256, uploaded_by
  )
  values (
    v_id, v_campaign.organization_id, v_campaign.id, p_change_request_id,
    v_path, btrim(p_original_name), p_size_bytes, p_declared_mime_type,
    p_detected_mime_type, lower(p_sha256), v_actor
  );

  return jsonb_build_object(
    'file_id', v_id,
    'bucket', 'campaign-files',
    'path', v_path
  );
end;
$$;

create or replace function app_private.can_upload_file_object(
  p_storage_path text
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.files as file
    where file.storage_bucket = 'campaign-files'
      and file.storage_path = p_storage_path
      and file.upload_status = 'reserved'
      and file.uploaded_by = (select auth.uid())
      and app_private.can_edit_collaboration(
        file.organization_id,
        file.campaign_id,
        file.change_request_id
      )
  );
$$;

create or replace function app_private.can_download_file_object(
  p_storage_path text
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.files as file
    where file.storage_bucket = 'campaign-files'
      and file.storage_path = p_storage_path
      and file.upload_status = 'uploaded'
      and file.analysis_status = 'clean'
      and app_private.can_access_collaboration(
        file.organization_id,
        file.campaign_id,
        file.change_request_id
      )
  );
$$;

revoke all on function app_private.can_upload_file_object(text)
  from public, anon;
revoke all on function app_private.can_download_file_object(text)
  from public, anon;
grant execute on function app_private.can_upload_file_object(text)
  to authenticated, service_role;
grant execute on function app_private.can_download_file_object(text)
  to authenticated, service_role;

create policy campaign_files_insert_reserved
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'campaign-files'
    and (select app_private.can_upload_file_object(name))
  );
create policy campaign_files_select_clean
  on storage.objects for select to authenticated
  using (
    bucket_id = 'campaign-files'
    and (select app_private.can_download_file_object(name))
  );

create or replace function public.finalize_file_upload(
  p_file_id uuid,
  p_succeeded boolean
)
returns public.file_analysis_status
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := (select auth.uid());
  v_file public.files%rowtype;
  v_status public.file_analysis_status;
begin
  select * into v_file
  from public.files where id = p_file_id for update;

  if v_file.id is null
    or v_file.uploaded_by <> v_actor
    or v_file.upload_status <> 'reserved'
  then
    raise exception 'file reservation unavailable' using errcode = '42501';
  end if;

  if p_succeeded and not exists (
    select 1 from storage.objects
    where bucket_id = v_file.storage_bucket
      and name = v_file.storage_path
  ) then
    raise exception 'uploaded object is missing' using errcode = '55000';
  end if;

  update public.campaign_file_quotas
  set
    reserved_bytes = greatest(0, reserved_bytes - v_file.size_bytes),
    used_bytes = used_bytes + case when p_succeeded
      then v_file.size_bytes else 0 end
  where campaign_id = v_file.campaign_id;

  if p_succeeded then
    update public.files
    set
      upload_status = 'uploaded',
      analysis_status = 'quarantined',
      uploaded_at = now()
    where id = v_file.id;
    v_status := 'quarantined';
  else
    update public.files
    set
      upload_status = 'failed',
      analysis_status = 'rejected',
      analysis_details = 'storage_upload_failed',
      analyzed_at = now()
    where id = v_file.id;
    v_status := 'rejected';
  end if;

  insert into public.audit_events (
    organization_id, actor_user_id, action, entity_type, entity_id, after_data
  )
  values (
    v_file.organization_id, v_actor, 'file.upload_finalized',
    'file', v_file.id,
    jsonb_build_object(
      'campaign_id', v_file.campaign_id,
      'size_bytes', v_file.size_bytes,
      'analysis_status', v_status,
      'sha256', v_file.sha256
    )
  );
  return v_status;
end;
$$;

create or replace function app_private.set_file_analysis_result(
  p_file_id uuid,
  p_status public.file_analysis_status,
  p_details text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_status not in ('clean', 'rejected', 'error') then
    raise exception 'invalid terminal analysis status' using errcode = '22023';
  end if;
  update public.files
  set
    analysis_status = p_status,
    analysis_details = nullif(btrim(p_details), ''),
    analyzed_at = now()
  where id = p_file_id and upload_status = 'uploaded';
  if not found then
    raise exception 'uploaded file not found' using errcode = 'P0002';
  end if;
end;
$$;

create or replace function public.authorize_file_download(
  p_file_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := (select auth.uid());
  v_file public.files%rowtype;
begin
  select * into v_file from public.files where id = p_file_id;
  if v_file.id is null
    or v_file.upload_status <> 'uploaded'
    or v_file.analysis_status <> 'clean'
    or not app_private.can_access_collaboration(
      v_file.organization_id,
      v_file.campaign_id,
      v_file.change_request_id
    )
  then
    raise exception 'file is not downloadable' using errcode = '42501';
  end if;

  insert into public.audit_events (
    organization_id, actor_user_id, action, entity_type, entity_id, after_data
  )
  values (
    v_file.organization_id, v_actor, 'file.download_authorized',
    'file', v_file.id,
    jsonb_build_object(
      'campaign_id', v_file.campaign_id,
      'expires_in_seconds', 60
    )
  );

  return jsonb_build_object(
    'bucket', v_file.storage_bucket,
    'path', v_file.storage_path,
    'download_name', v_file.original_name,
    'expires_in_seconds', 60
  );
end;
$$;

revoke all on function app_private.set_file_analysis_result(
  uuid, public.file_analysis_status, text
) from public, anon, authenticated;
grant execute on function app_private.set_file_analysis_result(
  uuid, public.file_analysis_status, text
) to service_role;

revoke all on function public.create_work_task(
  uuid, uuid, public.nonempty_text, text, uuid,
  public.work_task_priority, timestamptz
) from public, anon;
revoke all on function public.transition_work_task(
  uuid, public.work_task_status, text
) from public, anon;
revoke all on function public.create_comment(
  uuid, uuid, uuid, public.nonempty_text, uuid[]
) from public, anon;
revoke all on function public.edit_comment(
  uuid, public.nonempty_text, uuid[]
) from public, anon;
revoke all on function public.create_external_link(
  uuid, uuid, public.nonempty_text, text
) from public, anon;
revoke all on function public.reserve_file_upload(
  uuid, uuid, public.nonempty_text, bigint, text, text, text
) from public, anon;
revoke all on function public.finalize_file_upload(uuid, boolean)
  from public, anon;
revoke all on function public.authorize_file_download(uuid)
  from public, anon;

grant execute on function public.create_work_task(
  uuid, uuid, public.nonempty_text, text, uuid,
  public.work_task_priority, timestamptz
) to authenticated;
grant execute on function public.transition_work_task(
  uuid, public.work_task_status, text
) to authenticated;
grant execute on function public.create_comment(
  uuid, uuid, uuid, public.nonempty_text, uuid[]
) to authenticated;
grant execute on function public.edit_comment(
  uuid, public.nonempty_text, uuid[]
) to authenticated;
grant execute on function public.create_external_link(
  uuid, uuid, public.nonempty_text, text
) to authenticated;
grant execute on function public.reserve_file_upload(
  uuid, uuid, public.nonempty_text, bigint, text, text, text
) to authenticated;
grant execute on function public.finalize_file_upload(uuid, boolean)
  to authenticated;
grant execute on function public.authorize_file_download(uuid)
  to authenticated;

commit;
