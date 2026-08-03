begin;

create extension if not exists pgtap with schema extensions;

select plan(44);

select has_table('public', 'work_tasks', 'Work tasks table exists');
select has_table('public', 'comments', 'Comments table exists');
select has_table(
  'public', 'comment_versions', 'Comment history table exists'
);
select has_table(
  'public', 'comment_mentions', 'Comment mentions table exists'
);
select has_table('public', 'external_links', 'External links table exists');
select has_table('public', 'files', 'Private file metadata table exists');
select has_table(
  'public', 'campaign_file_quotas', 'Campaign quota table exists'
);
select results_eq(
  $$
    select public::boolean from storage.buckets
    where id = 'campaign-files'
  $$,
  array[false],
  'Campaign file bucket is private'
);

create temporary table collaboration_test_ids (
  key text primary key,
  id uuid not null
) on commit drop;
grant select, insert, update, delete on collaboration_test_ids
  to authenticated;

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '10000000-0000-0000-0000-000000000002',
  true
);
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.aal', 'aal1', true);
select set_config('request.jwt.claims', '{"aal":"aal1"}', true);

select lives_ok(
  $$
    insert into collaboration_test_ids (key, id)
    values (
      'campaign',
      public.create_campaign(
        'a0000000-0000-0000-0000-000000000001',
        'a2000000-0000-0000-0000-000000000001',
        'a3000000-0000-0000-0000-000000000001',
        'Collaboration campaign',
        'Performance',
        '2026-08-01',
        '2026-09-30',
        'DOP',
        1000,
        '10000000-0000-0000-0000-000000000002',
        array[]::uuid[]
      )
    )
  $$,
  'Authorized collaborator creates a campaign context'
);
select lives_ok(
  $$
    insert into collaboration_test_ids (key, id)
    values (
      'task',
      public.create_work_task(
        (select id from collaboration_test_ids where key = 'campaign'),
        null,
        'Prepare creative brief',
        'Attach final evidence',
        '10000000-0000-0000-0000-000000000002',
        'high',
        now() + interval '2 days'
      )
    )
  $$,
  'Authorized user can create a contextual task'
);
select results_eq(
  $$
    select public.transition_work_task(
      (select id from collaboration_test_ids where key = 'task'),
      'completed',
      'Brief reviewed by campaign owner'
    )::text
  $$,
  array['completed'::text],
  'Assignee can complete their task'
);
select results_eq(
  $$
    select
      status::text,
      completed_by,
      completion_evidence,
      completed_at is not null
    from public.work_tasks
    where id = (select id from collaboration_test_ids where key = 'task')
  $$,
  $$ values (
    'completed'::text,
    '10000000-0000-0000-0000-000000000002'::uuid,
    'Brief reviewed by campaign owner'::text,
    true
  ) $$,
  'Task completion preserves actor, date and optional evidence'
);

select lives_ok(
  $$
    insert into collaboration_test_ids (key, id)
    values (
      'comment',
      public.create_comment(
        (select id from collaboration_test_ids where key = 'campaign'),
        null,
        null,
        'Please review this draft',
        array['10000000-0000-0000-0000-000000000001']::uuid[]
      )
    )
  $$,
  'User can create a comment with an organization mention'
);
select results_eq(
  $$
    select count(*)::bigint, max(version_number)
    from public.comment_versions
    where comment_id = (
      select id from collaboration_test_ids where key = 'comment'
    )
  $$,
  $$ values (1::bigint, 1) $$,
  'Initial comment creates its first immutable version'
);
select results_eq(
  $$
    select mentioned_user_id
    from public.comment_mentions
    where comment_version_id = (
      select id from public.comment_versions
      where comment_id = (
        select id from collaboration_test_ids where key = 'comment'
      )
    )
  $$,
  array['10000000-0000-0000-0000-000000000001'::uuid],
  'Mention is stored against the exact comment version'
);
select lives_ok(
  $$
    insert into collaboration_test_ids (key, id)
    values (
      'reply',
      public.create_comment(
        (select id from collaboration_test_ids where key = 'campaign'),
        null,
        (select id from collaboration_test_ids where key = 'comment'),
        'Nested response',
        array[]::uuid[]
      )
    )
  $$,
  'Comment can contain a contextual nested reply'
);
select results_eq(
  $$
    select public.edit_comment(
      (select id from collaboration_test_ids where key = 'comment'),
      'Please review the corrected draft',
      array[]::uuid[]
    )
  $$,
  array[2],
  'Author can edit within the configured window'
);
select results_eq(
  $$
    select count(*)::bigint, max(version_number), min(body::text)
    from public.comment_versions
    where comment_id = (
      select id from collaboration_test_ids where key = 'comment'
    )
  $$,
  $$ values (2::bigint, 2, 'Please review the corrected draft'::text) $$,
  'Edit preserves both immutable comment versions'
);

reset role;
select throws_ok(
  $$
    update public.comment_versions
    set body = 'Rewritten history'
    where comment_id = (
      select id from collaboration_test_ids where key = 'comment'
    )
  $$,
  '42501',
  'append-only record cannot be changed',
  'Comment history cannot be overwritten'
);
update public.comments
set created_at = now() - interval '31 minutes'
where id = (select id from collaboration_test_ids where key = 'comment');

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '10000000-0000-0000-0000-000000000002',
  true
);
select set_config('request.jwt.claim.role', 'authenticated', true);
select throws_ok(
  $$
    select public.edit_comment(
      (select id from collaboration_test_ids where key = 'comment'),
      'Late edit',
      array[]::uuid[]
    )
  $$,
  '42501',
  'comment cannot be edited',
  'Comment edit is rejected after the edit window'
);

select lives_ok(
  $$
    insert into collaboration_test_ids (key, id)
    values (
      'link',
      public.create_external_link(
        (select id from collaboration_test_ids where key = 'campaign'),
        null,
        'Campaign reference',
        'HTTPS://Example.COM/Brief?id=7'
      )
    )
  $$,
  'Valid HTTPS link can be associated with the campaign'
);
select results_eq(
  $$
    select normalized_url, hostname
    from public.external_links
    where id = (select id from collaboration_test_ids where key = 'link')
  $$,
  $$ values (
    'https://example.com/Brief?id=7'::text,
    'example.com'::text
  ) $$,
  'HTTPS scheme and authority are normalized'
);
select throws_ok(
  $$
    select public.create_external_link(
      (select id from collaboration_test_ids where key = 'campaign'),
      null,
      'Dangerous',
      'javascript:alert(1)'
    )
  $$,
  '22023',
  'only HTTPS links are allowed',
  'Dangerous URL scheme is rejected'
);
select throws_ok(
  $$
    select public.create_external_link(
      (select id from collaboration_test_ids where key = 'campaign'),
      null,
      'Local service',
      'https://127.0.0.1/admin'
    )
  $$,
  '22023',
  'private or local link is not allowed',
  'Private and local targets are rejected'
);

select throws_ok(
  $$
    select public.reserve_file_upload(
      (select id from collaboration_test_ids where key = 'campaign'),
      null,
      'malware.exe',
      100,
      'application/octet-stream',
      'application/octet-stream',
      repeat('a', 64)
    )
  $$,
  '22023',
  'file MIME type is not allowed or does not match',
  'Executable MIME type is rejected before storage'
);
select throws_ok(
  $$
    select public.reserve_file_upload(
      (select id from collaboration_test_ids where key = 'campaign'),
      null,
      'fake.pdf',
      100,
      'application/pdf',
      'text/plain',
      repeat('b', 64)
    )
  $$,
  '22023',
  'file MIME type is not allowed or does not match',
  'Declared and detected MIME mismatch is rejected'
);
select throws_ok(
  $$
    select public.reserve_file_upload(
      (select id from collaboration_test_ids where key = 'campaign'),
      null,
      'oversize.pdf',
      26214401,
      'application/pdf',
      'application/pdf',
      repeat('c', 64)
    )
  $$,
  '22023',
  'file exceeds 25 MB or is empty',
  'Per-file size limit is enforced'
);
select lives_ok(
  $$
    with reservation as (
      select public.reserve_file_upload(
        (select id from collaboration_test_ids where key = 'campaign'),
        null,
        'brief.pdf',
        100,
        'application/pdf',
        'application/pdf',
        repeat('d', 64)
      ) as result
    )
    insert into collaboration_test_ids (key, id)
    select 'file', (result ->> 'file_id')::uuid from reservation
  $$,
  'Allowed file reserves campaign quota and private path'
);
select results_eq(
  $$
    select reserved_bytes, used_bytes
    from public.campaign_file_quotas
    where campaign_id = (
      select id from collaboration_test_ids where key = 'campaign'
    )
  $$,
  $$ values (100::bigint, 0::bigint) $$,
  'Upload reservation accounts bytes atomically'
);
select matches(
  (
    select storage_path from public.files
    where id = (select id from collaboration_test_ids where key = 'file')
  ),
  '^a0000000-0000-0000-0000-000000000001/[0-9a-f-]+/[0-9a-f-]+$',
  'Storage path is scoped and non-predictable'
);

reset role;
update public.campaign_file_quotas
set quota_bytes = 150
where campaign_id = (
  select id from collaboration_test_ids where key = 'campaign'
);
set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '10000000-0000-0000-0000-000000000002',
  true
);
select set_config('request.jwt.claim.role', 'authenticated', true);
select throws_ok(
  $$
    select public.reserve_file_upload(
      (select id from collaboration_test_ids where key = 'campaign'),
      null,
      'quota.pdf',
      100,
      'application/pdf',
      'application/pdf',
      repeat('e', 64)
    )
  $$,
  '54000',
  'campaign file quota exceeded',
  'Campaign quota includes bytes reserved by concurrent uploads'
);

select lives_ok(
  $$
    insert into storage.objects (bucket_id, name, owner_id, metadata)
    select
      storage_bucket,
      storage_path,
      '10000000-0000-0000-0000-000000000002',
      jsonb_build_object(
        'size', size_bytes,
        'mimetype', detected_mime_type
      )
    from public.files
    where id = (select id from collaboration_test_ids where key = 'file')
  $$,
  'Reserved owner can insert only the matching private object'
);
select results_eq(
  $$
    select public.finalize_file_upload(
      (select id from collaboration_test_ids where key = 'file'),
      true
    )::text
  $$,
  array['quarantined'::text],
  'Successful upload enters quarantine pending analysis'
);
select results_eq(
  $$
    select reserved_bytes, used_bytes
    from public.campaign_file_quotas
    where campaign_id = (
      select id from collaboration_test_ids where key = 'campaign'
    )
  $$,
  $$ values (0::bigint, 100::bigint) $$,
  'Finalization converts reserved bytes to used bytes'
);
select results_eq(
  $$ select count(*)::bigint from storage.objects $$,
  array[0::bigint],
  'Quarantined object is not downloadable through RLS'
);

reset role;
select app_private.set_file_analysis_result(
  (select id from collaboration_test_ids where key = 'file'),
  'clean',
  'test scanner: no threat detected'
);
set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '10000000-0000-0000-0000-000000000002',
  true
);
select set_config('request.jwt.claim.role', 'authenticated', true);
select results_eq(
  $$ select count(*)::bigint from storage.objects $$,
  array[1::bigint],
  'Clean object becomes visible to an authorized user'
);
select results_eq(
  $$
    select analysis_status::text, sha256
    from public.files
    where id = (select id from collaboration_test_ids where key = 'file')
  $$,
  $$ values ('clean'::text, repeat('d', 64)) $$,
  'Clean metadata preserves detected type and SHA-256'
);
select results_eq(
  $$
    select public.authorize_file_download(
      (select id from collaboration_test_ids where key = 'file')
    ) ->> 'expires_in_seconds'
  $$,
  array['60'::text],
  'Authorized clean download receives a brief sixty-second contract'
);

select set_config(
  'request.jwt.claim.sub',
  '20000000-0000-0000-0000-000000000001',
  true
);
select results_eq(
  $$ select count(*)::bigint from public.work_tasks $$,
  array[0::bigint],
  'Other organization cannot list contextual tasks'
);
select results_eq(
  $$ select count(*)::bigint from public.comments $$,
  array[0::bigint],
  'Other organization cannot list comments'
);
select results_eq(
  $$ select count(*)::bigint from public.files $$,
  array[0::bigint],
  'Other organization cannot list file metadata'
);
select results_eq(
  $$ select count(*)::bigint from storage.objects $$,
  array[0::bigint],
  'Other organization cannot download a clean object'
);
select throws_ok(
  $$
    select public.authorize_file_download(
      (select id from collaboration_test_ids where key = 'file')
    )
  $$,
  '42501',
  'file is not downloadable',
  'Other organization cannot authorize a signed download'
);

select set_config(
  'request.jwt.claim.sub',
  '10000000-0000-0000-0000-000000000002',
  true
);
reset role;
select results_eq(
  $$
    select count(*)::bigint from public.audit_events
    where action in (
      'work_task.created',
      'work_task.transitioned',
      'comment.created',
      'comment.edited',
      'external_link.created',
      'file.upload_finalized',
      'file.download_authorized'
    )
  $$,
  array[8::bigint],
  'Sensitive collaboration mutations are audited'
);

select * from finish();

rollback;
