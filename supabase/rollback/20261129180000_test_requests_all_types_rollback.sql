-- تراجع 20261129180000_test_requests_all_types — شغّله قبل تراجع 20261129170000.
-- ١) يحذف كل بيانات التجربة أولاً، ٢) يعكس الاستبدالات حرفياً، ٣) يحذف ما أُضيف.
-- دالتا الحافة push-admins و event-notify: أعِد نشر نسختيهما قبل 20261129180000 (git) — بلا هذه الدوال
-- يفشل نداء test_record_ids/is_test_record بصمت فتعملان كما كانتا.

select private.purge_test_records(true);

drop policy if exists test_records_owner_only on public.news;
drop policy if exists test_records_owner_only on public.news_comments;
drop policy if exists test_records_owner_only on public.news_likes;
drop policy if exists test_records_owner_only on public.projects;
drop policy if exists test_records_owner_only on public.diwaniyas;
drop policy if exists test_records_owner_only on public.family_archive;

create or replace function private._tjr_patch(p_sig regprocedure, p_from text, p_to text, p_count int default 1)
returns void language plpgsql set search_path = '' as $$
declare
  d text := pg_get_functiondef(p_sig);
  n int := (length(d) - length(replace(d, p_from, ''))) / greatest(length(p_from), 1);
begin
  if n <> p_count then
    raise exception 'rollback: % — النص المتوقع وُجد % مرة بدل %', p_sig, n, p_count;
  end if;
  execute replace(d, p_from, p_to);
end;
$$;

do $patch$
declare
  h text := ' and %s <> all (coalesce((select public.test_ids_hidden_from_me()), ''{}''::uuid[]))';
  g_req text := E'  perform private.assert_test_request_targets(p_request_id);  -- طلبات تجريبية (20261129180000)\n';
begin
  perform private._tjr_patch('public.decide_admin_request(uuid,text,text,jsonb)', g_req, '');
  perform private._tjr_patch('public.decide_lineage_request(uuid,text,text,uuid)', g_req, '');
  perform private._tjr_patch('public.announce_death(uuid,text,text,boolean)',
    $x$  if public.is_test_record(p_member_id) then  -- طلبات تجريبية (20261129180000)
    raise exception 'سجل تجربة: لا إعلان وفاة' using errcode = 'P0001', hint = 'test_record';
  end if;
$x$, '');
  perform private._tjr_patch('public.content_category_counts()',
    $x$  from public.news n where true$x$ || format(h, 'n.id'), $x$  from public.news n$x$);
  perform private._tjr_patch('public.content_category_counts()',
    $x$  from public.family_archive a where true$x$ || format(h, 'a.id'), $x$  from public.family_archive a$x$);
  perform private._tjr_patch('public.get_recent_member_actions(integer)',
    $x$  from all_actions
  where true$x$ || format(h, 'mid') || $x$
  order by mid, at_time desc;$x$,
    $x$  from all_actions
  order by mid, at_time desc;$x$);
end;
$patch$;

drop function private._tjr_patch(regprocedure, text, text, int);

-- الإشعارات والتنظيف كما في 20261129170000
create or replace function private.trg_drop_test_notification()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from private.test_records) then
    return new;
  end if;
  if not exists (
    select 1 from private.test_records t
     where t.id in (new.target_member_id, new.subject_member_id, new.created_by, new.request_id)
        or (new.details is not null and strpos(lower(new.details::text), t.id::text) > 0)) then
    return new;
  end if;
  if coalesce(current_setting('family.test_seed', true), '') = 'on' then
    return null;
  end if;
  if new.target_member_id is not null
     and exists (select 1 from public.profiles p where p.id = new.target_member_id and p.role = 'owner') then
    return new;
  end if;
  return null;
end;
$$;

drop function if exists private.seed_test_requests_bulk(int);
drop function if exists private.seed_test_request_types();
drop function if exists private.test_tree_edit(uuid, uuid, text, jsonb, timestamptz);
drop function if exists private.test_id(text);
drop function if exists private.purge_test_bulk();
-- purge_test_records يُعاد لنسخة 20261129170000 ضمن تراجعها (يُحذف هناك)، ونواته تُحذف هنا بعد استبداله
create or replace function private.purge_test_records(p_force boolean default false)
returns jsonb language sql security definer set search_path = '' as $$
  select jsonb_build_object('purged', false, 'reason', 'rolled_back');
$$;
drop function if exists private.purge_test_set(uuid[]);
drop function if exists private.assert_test_request_targets(uuid);
