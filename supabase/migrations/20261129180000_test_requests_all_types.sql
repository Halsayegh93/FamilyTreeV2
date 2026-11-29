-- مطبَّق على الحي ٢٠٢٦-١١-٢٩ بعد تجربة
-- طلبات تجريبية لكل أنواع «الوارد» + حجم للأداء (طلب المالك ٢٠٢٦-١١-٢٩، امتداد 20261129170000_test_join_requests).
--
--  ١) المحتوى التجريبي (أخبار، تعليقات، مشاريع، ديوانيات، مكتبة) للمالك فقط: سياسات مقيِّدة بالمعرّف وبصاحبه،
--     و content_category_counts · get_recent_member_actions تتجاهل التجربة لغير المالك.
--  ٢) الإشعار يسقط أيضاً إن ذكر نصّه التجربة («تجريبي» أو «تجربة —») ولم يكن للمالك — اعتماد مشروع/ديوانية تجريبي
--     يكتب للإدارة باسمه بلا معرّف.
--  ٣) حارس الطلب: decide_admin_request و decide_lineage_request يرفضان طلب تجربة يشير لسجل حقيقي (أو العكس) —
--     كل معرّف في details/new_value يجب أن يكون من جهة الطلب نفسها. announce_death يرفض سجل تجربة.
--  ٤) البذر: private.seed_test_request_types() (مثال أو اثنان لكل نوع) · private.seed_test_requests_bulk(170)
--     (حجم: ~١٧٠ طلباً معلّقاً بتواريخ متفرقة + ٣٠ رسالة). كلاهما يحتاج private.seed_test_join_requests() أولاً.
--     تنظيف الحجم وحده: select private.purge_test_bulk();  وكل التجربة: select private.purge_test_records(true);

-- ─── ١) ظهور المحتوى ──────────────────────────────────────────────
drop policy if exists test_records_owner_only on public.news;
create policy test_records_owner_only on public.news as restrictive for select to authenticated
  using (id <> all (coalesce((select public.test_ids_hidden_from_me()), '{}'::uuid[]))
         and coalesce(coalesce(author_id, posted_by) <> all (coalesce((select public.test_ids_hidden_from_me()), '{}'::uuid[])), true));

drop policy if exists test_records_owner_only on public.news_comments;
create policy test_records_owner_only on public.news_comments as restrictive for select to authenticated
  using (id <> all (coalesce((select public.test_ids_hidden_from_me()), '{}'::uuid[]))
         and news_id <> all (coalesce((select public.test_ids_hidden_from_me()), '{}'::uuid[]))
         and coalesce(author_id <> all (coalesce((select public.test_ids_hidden_from_me()), '{}'::uuid[])), true));

drop policy if exists test_records_owner_only on public.news_likes;
create policy test_records_owner_only on public.news_likes as restrictive for select to authenticated
  using (coalesce(news_id <> all (coalesce((select public.test_ids_hidden_from_me()), '{}'::uuid[])), true)
         and coalesce(member_id <> all (coalesce((select public.test_ids_hidden_from_me()), '{}'::uuid[])), true));

drop policy if exists test_records_owner_only on public.projects;
create policy test_records_owner_only on public.projects as restrictive for select to authenticated
  using (id <> all (coalesce((select public.test_ids_hidden_from_me()), '{}'::uuid[]))
         and owner_id <> all (coalesce((select public.test_ids_hidden_from_me()), '{}'::uuid[])));

drop policy if exists test_records_owner_only on public.diwaniyas;
create policy test_records_owner_only on public.diwaniyas as restrictive for select to authenticated
  using (id <> all (coalesce((select public.test_ids_hidden_from_me()), '{}'::uuid[]))
         and coalesce(owner_id <> all (coalesce((select public.test_ids_hidden_from_me()), '{}'::uuid[])), true));

drop policy if exists test_records_owner_only on public.family_archive;
create policy test_records_owner_only on public.family_archive as restrictive for select to authenticated
  using (id <> all (coalesce((select public.test_ids_hidden_from_me()), '{}'::uuid[]))
         and uploaded_by <> all (coalesce((select public.test_ids_hidden_from_me()), '{}'::uuid[])));

-- ─── ٢) الإشعارات: المعرّف أو نصّ التجربة ─────────────────────────
create or replace function private.trg_drop_test_notification()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from private.test_records) then
    return new;
  end if;
  if not exists (
       select 1 from private.test_records t
        where t.id in (new.target_member_id, new.subject_member_id, new.created_by, new.request_id)
           or (new.details is not null and strpos(lower(new.details::text), t.id::text) > 0))
     and coalesce(new.title, '') || ' ' || coalesce(new.body, '') !~ '(تجريبي|تجربة —)' then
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

-- ─── ٣) حارس الطلب: التجربة تشير للتجربة فقط ──────────────────────
create or replace function private.assert_test_request_targets(p_request_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  r public.admin_requests%rowtype;
  t boolean;
  u uuid;
begin
  if not exists (select 1 from private.test_records) then
    return;
  end if;
  select * into r from public.admin_requests where id = p_request_id;
  if not found then
    return;
  end if;
  t := public.is_test_record(r.id) or public.is_test_record(r.member_id) or public.is_test_record(r.requester_id);
  for u in
    select distinct (m[1])::uuid
      from regexp_matches(lower(coalesce(r.details, '') || ' ' || coalesce(r.new_value, '') || ' '
                                || coalesce(r.member_id::text, '') || ' ' || coalesce(r.requester_id::text, '')),
                          '([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})', 'g') m
  loop
    continue when u = r.id;
    if public.is_test_record(u) is distinct from t then
      raise exception 'طلب تجريبي: يُنفَّذ على سجلات التجربة فقط' using errcode = 'P0001', hint = 'test_record';
    end if;
  end loop;
end;
$$;
revoke all on function private.assert_test_request_targets(uuid) from public, anon, authenticated;

create or replace function private._tjr_patch(p_sig regprocedure, p_from text, p_to text, p_count int default 1)
returns void language plpgsql set search_path = '' as $$
declare
  d text := pg_get_functiondef(p_sig);
  n int := (length(d) - length(replace(d, p_from, ''))) / greatest(length(p_from), 1);
begin
  if n <> p_count then
    raise exception 'test_requests_all_types: % — النص المتوقع وُجد % مرة بدل %', p_sig, n, p_count;
  end if;
  execute replace(d, p_from, p_to);
end;
$$;

do $patch$
declare
  h text := ' and %s <> all (coalesce((select public.test_ids_hidden_from_me()), ''{}''::uuid[]))';
  g_req text := E'  perform private.assert_test_request_targets(p_request_id);  -- طلبات تجريبية (20261129180000)\n';
begin
  perform private._tjr_patch('public.decide_admin_request(uuid,text,text,jsonb)',
    $x$  select * into r from public.admin_requests where id = p_request_id;
  if not found or r.request_type not in ('relative_add', 'relative_remove') then$x$,
    g_req || $x$  select * into r from public.admin_requests where id = p_request_id;
  if not found or r.request_type not in ('relative_add', 'relative_remove') then$x$);
  perform private._tjr_patch('public.decide_lineage_request(uuid,text,text,uuid)',
    E'\nbegin\n', E'\nbegin\n' || g_req);
  perform private._tjr_patch('public.announce_death(uuid,text,text,boolean)',
    $x$  if v_caller is null or v_role not in ('owner', 'admin') then$x$,
    $x$  if public.is_test_record(p_member_id) then  -- طلبات تجريبية (20261129180000)
    raise exception 'سجل تجربة: لا إعلان وفاة' using errcode = 'P0001', hint = 'test_record';
  end if;
  if v_caller is null or v_role not in ('owner', 'admin') then$x$);
  perform private._tjr_patch('public.content_category_counts()',
    $x$  from public.news n$x$, $x$  from public.news n where true$x$ || format(h, 'n.id'));
  perform private._tjr_patch('public.content_category_counts()',
    $x$  from public.family_archive a$x$, $x$  from public.family_archive a where true$x$ || format(h, 'a.id'));
  perform private._tjr_patch('public.get_recent_member_actions(integer)',
    $x$  from all_actions
  order by mid, at_time desc;$x$,
    $x$  from all_actions
  where true$x$ || format(h, 'mid') || $x$
  order by mid, at_time desc;$x$);
end;
$patch$;

drop function private._tjr_patch(regprocedure, text, text, int);

-- ─── ٤) التنظيف: نواة واحدة لمجموعة معرّفات ───────────────────────
create or replace function private.purge_test_set(p_ids uuid[])
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  ids uuid[];
  ts  text[];
  out jsonb := '{}'::jsonb;
  c   int;
begin
  -- الطلبات والمحتوى المرتبط بها يدخل المجموعة
  ids := array(
    select x from unnest(p_ids) x
    union select r.id from public.admin_requests r where r.member_id = any (p_ids) or r.requester_id = any (p_ids)
    union select n.id from public.news n where coalesce(n.author_id, n.posted_by) = any (p_ids)
    union select p.id from public.projects p where p.owner_id = any (p_ids)
    union select d.id from public.diwaniyas d where d.owner_id = any (p_ids)
    union select a.id from public.family_archive a where a.uploaded_by = any (p_ids));
  ts := array(select x::text from unnest(ids) x);

  perform set_config('family.allow_unlink', 'on', true);
  perform set_config('family.merging', 'on', true);
  perform set_config('family.test_seed', 'on', true);

  delete from public.notifications n
   where n.target_member_id = any (ids) or n.subject_member_id = any (ids) or n.created_by = any (ids)
      or n.request_id = any (ids) or n.details ->> 'join_request_id' = any (ts) or n.details -> 'subject' ->> 'id' = any (ts);
  get diagnostics c = row_count; out := out || jsonb_build_object('notifications', c);
  delete from public.admin_request_events e where e.request_id = any (ids) or e.subject_id = any (ids);
  delete from public.admin_requests r where r.id = any (ids) or r.member_id = any (ids) or r.requester_id = any (ids);
  get diagnostics c = row_count; out := out || jsonb_build_object('admin_requests', c);

  delete from public.news_likes l where l.news_id = any (ids) or l.member_id = any (ids);
  delete from public.news_comments m where m.id = any (ids) or m.news_id = any (ids) or m.author_id = any (ids);
  delete from public.news n where n.id = any (ids) or coalesce(n.author_id, n.posted_by) = any (ids);
  get diagnostics c = row_count; out := out || jsonb_build_object('news', c);
  delete from public.projects p where p.id = any (ids) or p.owner_id = any (ids);
  get diagnostics c = row_count; out := out || jsonb_build_object('projects', c);
  delete from public.diwaniyas d where d.id = any (ids) or d.owner_id = any (ids);
  get diagnostics c = row_count; out := out || jsonb_build_object('diwaniyas', c);
  delete from public.family_archive a where a.id = any (ids) or a.uploaded_by = any (ids);
  get diagnostics c = row_count; out := out || jsonb_build_object('archive', c);

  delete from public.external_spouses s where s.woman_id = any (ids) or s.husband_profile_id = any (ids);
  delete from public.daughter_son_lineage d where d.profile_id = any (ids);
  update public.women_members w
     set parent_id = null, mother_id = null, husband_id = null, linked_user_id = null
   where w.id = any (ids)
     and (w.parent_id is not null or w.mother_id is not null or w.husband_id is not null or w.linked_user_id is not null);
  update public.profiles p
     set father_id = null, mother_id = null, husband_id = null
   where p.id = any (ids)
     and (p.father_id is not null or p.mother_id is not null or p.husband_id is not null);
  delete from public.women_members w where w.id = any (ids);
  get diagnostics c = row_count; out := out || jsonb_build_object('women_members', c);
  delete from public.profiles p where p.id = any (ids);
  get diagnostics c = row_count; out := out || jsonb_build_object('profiles', c);

  delete from public.family_link_history h where h.member_id = any (ids) or h.old_value = any (ids) or h.new_value = any (ids);
  delete from public.member_delete_log l where l.member_id = any (ids);
  delete from public.admin_request_events e where e.request_id = any (ids) or e.subject_id = any (ids);
  delete from public.notifications n
   where n.target_member_id = any (ids) or n.subject_member_id = any (ids) or n.created_by = any (ids) or n.request_id = any (ids);

  delete from private.test_records t where t.id = any (ids);
  perform set_config('family.test_seed', '', true);
  return out;
end;
$$;

create or replace function private.purge_test_records(p_force boolean default false)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  out jsonb;
begin
  if not exists (select 1 from private.test_records) then
    perform private.unschedule_test_purge();
    return jsonb_build_object('purged', false, 'reason', 'nothing_left');
  end if;
  if not p_force and not exists (select 1 from private.test_records t where t.expires_at <= now()) then
    return jsonb_build_object('purged', false, 'reason', 'not_expired',
                              'expires_at', (select min(t.expires_at) from private.test_records t));
  end if;
  out := private.purge_test_set(array(select t.id from private.test_records t));
  delete from private.test_records;
  perform private.unschedule_test_purge();
  return out || jsonb_build_object('purged', true);
end;
$$;

-- الحجم وحده (الأعضاء والطلبات والمحتوى المصنَّفة bulk_)
create or replace function private.purge_test_bulk()
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  return private.purge_test_set(array(select t.id from private.test_records t where t.kind like 'bulk%'))
         || jsonb_build_object('purged', 'bulk');
end;
$$;

revoke all on function private.purge_test_set(uuid[]) from public, anon, authenticated;
revoke all on function private.purge_test_records(boolean) from public, anon, authenticated;
revoke all on function private.purge_test_bulk() from public, anon, authenticated;

-- ─── ٥) أدوات البذر ───────────────────────────────────────────────
-- معرّف سجل من بذر الانضمام بالتسمية
create or replace function private.test_id(p_label text)
returns uuid language sql stable security definer set search_path = '' as $$
  select t.id from private.test_records t where t.kind = 'tree_man' and t.label = p_label limit 1;
$$;
revoke all on function private.test_id(text) from public, anon, authenticated;

-- طلب تعديل شجرة بالشكل الذي يكتبه الآيفون (TreeEditPayload v1)
create or replace function private.test_tree_edit(p_requester uuid, p_target uuid, p_action text, p_extra jsonb, p_at timestamptz)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  rid uuid := gen_random_uuid();
  nm  text := (select p.full_name from public.profiles p where p.id = p_target);
  d   jsonb;
begin
  d := jsonb_build_object('v', 1, 'action', p_action, 'isAdminDirectEdit', false)
       || case when p_action = 'add'
               then jsonb_build_object('parentMemberId', upper(p_target::text), 'parentMemberName', nm)
               else jsonb_build_object('targetMemberId', upper(p_target::text), 'targetMemberName', nm) end
       || coalesce(p_extra, '{}'::jsonb);
  insert into public.admin_requests (id, member_id, requester_id, request_type, status, details, new_value, created_at)
  values (rid, p_target, p_requester, 'tree_edit', 'pending', d::text, p_action, p_at);
  return rid;
end;
$$;
revoke all on function private.test_tree_edit(uuid, uuid, text, jsonb, timestamptz) from public, anon, authenticated;

-- ─── ٦) مثال أو اثنان لكل نوع ─────────────────────────────────────
create or replace function private.seed_test_request_types()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  fam   constant text := 'المحمدعلي';
  base  constant text := 'https://poxyxsgvzwmnmewytsiw.supabase.co/storage/v1/object/public/';
  m_h   uuid := private.test_id('حمد');
  m_y   uuid := private.test_id('يوسف');
  m_b   uuid := private.test_id('عبدالله');
  m_a   uuid := private.test_id('سالم');
  m_f2  uuid := private.test_id('فيصل ٢');
  m_n   uuid := private.test_id('ناصر');
  rq    uuid := gen_random_uuid();   -- مقدّم الطلبات: «تجربة — مقدّم الطلبات» ابن حمد
  child uuid := gen_random_uuid();
  news1 uuid := gen_random_uuid();
  news2 uuid := gen_random_uuid();
  cmt   uuid := gen_random_uuid();
  prj   uuid := gen_random_uuid();
  diw   uuid := gen_random_uuid();
  arc   uuid := gen_random_uuid();
  f1    uuid := gen_random_uuid();
  f2    uuid := gen_random_uuid();
  rid   uuid;
  cat   text;
  owners uuid[] := array(select p.id from public.profiles p where p.role = 'owner' and p.status = 'active');
  i     int := 0;
begin
  if m_h is null then
    raise exception 'شغّل أولاً: select private.seed_test_join_requests();';
  end if;
  if exists (select 1 from private.test_records where kind like 'type_%') then
    raise exception 'أمثلة الأنواع موجودة — لا تكرار';
  end if;
  perform set_config('family.test_seed', 'on', true);

  insert into private.test_records (id, kind, label, expires_at)
  values (rq, 'type_member', 'مقدّم الطلبات', private.test_batch_expiry()),
         (child, 'type_member', 'ابن مضاف', private.test_batch_expiry()),
         (news1, 'type_news', 'خبر منشور', private.test_batch_expiry()),
         (news2, 'type_news', 'خبر معلّق', private.test_batch_expiry()),
         (cmt, 'type_comment', 'تعليق', private.test_batch_expiry()),
         (prj, 'type_project', 'مشروع معلّق', private.test_batch_expiry()),
         (diw, 'type_diwaniya', 'ديوانية معلّقة', private.test_batch_expiry()),
         (arc, 'type_archive', 'مكتبة معلّقة', private.test_batch_expiry()),
         (f1, 'type_file', 'ملف صورة غير موجود', private.test_batch_expiry()),
         (f2, 'type_file', 'ملف صورة غير موجود', private.test_batch_expiry());

  insert into public.profiles (id, first_name, full_name, family_name, father_id, gender, role, status,
                               is_hidden_from_tree, sort_order, is_deceased, is_married, birth_date)
  values (rq, 'تجربة — مقدّم', 'تجربة — مقدّم حمد سالم تجريبي ' || fam, fam, m_h, 'male', 'member', 'active',
          false, 5, false, false, '1995-01-01');
  -- ابن أضافه العضو (معلّق) — طلب «إضافة ابن»
  insert into public.profiles (id, first_name, full_name, family_name, father_id, gender, role, status,
                               is_hidden_from_tree, sort_order, is_deceased, is_married)
  values (child, 'تجربة — زياد', 'تجربة — زياد حمد سالم تجريبي ' || fam, fam, m_h, 'male', 'member', 'pending',
          false, 6, false, false);

  -- تعديل الشجرة: كل إجراء
  perform private.test_tree_edit(rq, m_h, 'add', jsonb_build_object('newMemberName', 'تجربة — بدر'), now() - interval '20 minutes');
  perform private.test_tree_edit(rq, m_f2, 'edit_name', jsonb_build_object('newName', 'فيصل عبدالله سالم تجريبي الثاني ' || fam), now() - interval '21 minutes');
  perform private.test_tree_edit(rq, m_y, 'edit_phone', jsonb_build_object('newPhone', '+96550000131'), now() - interval '22 minutes');
  perform private.test_tree_edit(rq, m_h, 'edit_birth', jsonb_build_object('newBirthDate', '1971-02-02'), now() - interval '23 minutes');
  perform private.test_tree_edit(rq, m_b, 'deceased', jsonb_build_object('deathDate', '2026-11-20'), now() - interval '2 hours');
  perform private.test_tree_edit(rq, m_a, 'add_death_date', jsonb_build_object('deathDate', '1999-01-01'), now() - interval '1 day 2 hours');
  perform private.test_tree_edit(rq, m_h, 'add_photo',
    jsonb_build_object('newPhotoUrl', base || 'avatars/photo_suggestion_' || rq::text || '_' || f1::text || '.jpg'), now() - interval '2 days');
  perform private.test_tree_edit(rq, m_f2, 'delete', jsonb_build_object('reason', 'تجربة — سجل مكرر'), now() - interval '3 days');
  perform private.test_tree_edit(rq, rq, 'other', jsonb_build_object('reason', 'profile_phone_hidden', 'newName', 'true',
    'notes', 'تجربة — إخفاء الرقم'), now() - interval '9 days');

  -- بلاغ وفاة (مستعجل) · إضافة ابن · الاسم · العائلة · الرقم · الصورة
  insert into public.admin_requests (member_id, requester_id, request_type, status, details, priority, created_at)
  values (m_y, rq, 'deceased_report', 'pending', 'طلب تأكيد وفاة بتاريخ: 2026-11-25', 'urgent', now() - interval '30 minutes');
  insert into public.admin_requests (member_id, requester_id, request_type, status, details, new_value, created_at)
  values (m_h, rq, 'child_add', 'pending', 'تمت إضافة ابن جديد: تجربة — زياد (حي).', child::text, now() - interval '40 minutes'),
         (rq, rq, 'name_change', 'pending', 'طلب تغيير الاسم إلى: تجربة — مقدّم الجديد', 'تجربة — مقدّم الجديد حمد سالم تجريبي ' || fam, now() - interval '1 day'),
         (rq, rq, 'family_change', 'pending', 'طلب تغيير العائلة إلى: الموسى', 'الموسى', now() - interval '1 day 3 hours'),
         (rq, rq, 'phone_change', 'pending', 'طلب تغيير رقم الجوال', '+96550000132', now() - interval '4 days'),
         (rq, rq, 'photo_suggestion', 'pending', 'اقتراح صورة لـ تجربة — مقدّم',
          base || 'avatars/photo_suggestion_' || rq::text || '_' || f2::text || '.jpg', now() - interval '6 days');

  -- محتوى: خبر منشور يُبلَّغ عنه وتعليق، وخبر/مشروع/ديوانية/مكتبة معلّقة
  insert into public.news (id, author_name, author_role, content, type, author_id, approval_status, created_at)
  values (news1, 'تجربة — مقدّم', 'عضو', 'تجربة — خبر منشور للتبليغ عنه', 'خبر', rq, 'approved', now() - interval '2 days'),
         (news2, 'تجربة — مقدّم', 'عضو', 'تجربة — خبر بانتظار الاعتماد', 'خبر', rq, 'pending', now() - interval '50 minutes');
  insert into public.news_comments (id, news_id, author_id, author_name, content)
  values (cmt, news1, null, 'تجربة — مقدّم', 'تجربة — تعليق للتبليغ عنه');
  insert into public.admin_requests (member_id, requester_id, request_type, status, details, new_value, created_at)
  values (rq, rq, 'news_report', 'pending', 'تجربة — محتوى غير لائق', news1::text, now() - interval '5 hours'),
         (rq, rq, 'content_report', 'pending', '[تعليق] تجربة — تعليق للتبليغ عنه — السبب: تجربة', cmt::text, now() - interval '6 hours');
  insert into public.projects (id, owner_id, owner_name, title, description, approval_status, created_at)
  values (prj, rq, 'تجربة — مقدّم', 'تجربة — مشروع', 'تجربة — وصف مشروع للاعتماد', 'pending', now() - interval '1 day 5 hours');
  insert into public.diwaniyas (id, owner_id, owner_name, name, title, timing, status, approval_status, kind, created_at)
  values (diw, rq, 'تجربة — مقدّم', 'تجربة — ديوانية', 'تجربة — ديوانية', 'تجربة — كل خميس', 'pending', 'pending', 'diwaniya', now() - interval '2 days 1 hour');
  insert into public.family_archive (id, title, description, category, file_url, file_type, file_name, uploaded_by, approval_status, is_hidden, created_at)
  values (arc, 'تجربة — وثيقة', 'تجربة — ملف غير موجود (لا يُفتح)', 'documents',
          base || 'family-archive/test-records/' || arc::text || '.pdf', 'application/pdf', 'تجربة.pdf', rq, 'pending', false, now() - interval '3 days 2 hours');

  -- رسائل التواصل: الأنواع الأربعة (اثنتان مقروءتان للمالكين)
  foreach cat in array array['استفسار', 'اقتراح', 'شكوى', 'أخرى'] loop
    i := i + 1;
    insert into public.admin_requests (member_id, requester_id, request_type, status, details, new_value, created_at)
    values (rq, rq, 'contact_message', 'pending',
            'التصنيف: ' || cat || E'\nالرسالة: تجربة — رسالة ' || cat || ' للاختبار' ||
            case when i = 1 then E'\nوسيلة التواصل: test@example.invalid' else '' end,
            cat, now() - (i || ' hours')::interval)
    returning id into rid;
    if i > 2 then
      insert into public.admin_message_reads (message_id, member_id, read_at)
      select rid, o, now() from unnest(owners) o on conflict do nothing;
    end if;
  end loop;

  update private.test_records t set kind = 'type_request'
   where t.kind = 'admin_request'
     and t.id in (select r.id from public.admin_requests r where r.requester_id = rq or r.member_id = rq);
  perform set_config('family.test_seed', '', true);

  return (select jsonb_object_agg(rt, n) from (
            select r.request_type rt, count(*) n from public.admin_requests r
             where r.requester_id = rq group by 1) x)
         || jsonb_build_object('pending_news', 1, 'pending_projects', 1, 'pending_diwaniyas', 1, 'pending_archive', 1);
end;
$$;
revoke all on function private.seed_test_request_types() from public, anon, authenticated;

-- ─── ٧) الحجم للأداء ──────────────────────────────────────────────
create or replace function private.seed_test_requests_bulk(p_count int default 170)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  fam     constant text := 'المحمدعلي';
  base    constant text := 'https://poxyxsgvzwmnmewytsiw.supabase.co/storage/v1/object/public/';
  names   constant text[] := array['سامي','وليد','طلال','ماجد','بندر','نايف','راشد','عادل','هاني','زيد',
                                   'جاسم','حامد','رائد','باسل','مهند','غانم','صقر','عمار','مشاري','فواز'];
  acts    constant text[] := array['add','edit_name','edit_phone','edit_birth','deceased','add_death_date','add_photo','delete'];
  kinds   constant text[] := array['tree_edit','tree_edit','tree_edit','deceased_report','child_add','name_change',
                                   'family_change','phone_change','photo_suggestion','news_report','content_report','tree_edit'];
  cats    constant text[] := array['استفسار','اقتراح','شكوى','أخرى'];
  fathers uuid[] := array[private.test_id('حمد'), private.test_id('ناصر')];
  owners  uuid[] := array(select p.id from public.profiles p where p.role = 'owner' and p.status = 'active');
  mem     uuid[] := '{}';
  nws     uuid[] := '{}';
  cmts    uuid[] := '{}';
  id_     uuid;
  id2     uuid;
  at_     timestamptz;
  k       text;
  a       text;
  i       int;
  m       uuid;
  tgt     uuid;
  rid     uuid;
begin
  if fathers[1] is null then
    raise exception 'شغّل أولاً: select private.seed_test_join_requests();';
  end if;
  if exists (select 1 from private.test_records where kind like 'bulk%') then
    raise exception 'الحجم موجود — نظّفه أولاً: select private.purge_test_bulk();';
  end if;
  perform set_config('family.test_seed', 'on', true);

  -- ٤٠ عضواً تجريبياً تحت حمد وناصر
  for i in 1 .. 40 loop
    id_ := gen_random_uuid();
    insert into private.test_records (id, kind, label, expires_at) values (id_, 'bulk_member', 'عضو ' || i, private.test_batch_expiry());
    insert into public.profiles (id, first_name, full_name, family_name, father_id, gender, role, status,
                                 is_hidden_from_tree, sort_order, is_deceased, is_married, birth_date)
    values (id_, 'تجربة — ' || names[1 + (i - 1) % 20] || ' ' || i,
            'تجربة — ' || names[1 + (i - 1) % 20] || ' ' || i || ' '
              || (select p.full_name from public.profiles p where p.id = fathers[1 + i % 2]),
            fam, fathers[1 + i % 2], 'male', 'member', 'active', false, 100 + i, false, false,
            (date '1970-01-01' + (i * 211) % 15000));
    mem := mem || id_;
  end loop;

  -- ٦ أخبار منشورة وتعليق لكل منها (للبلاغات)
  for i in 1 .. 6 loop
    id_ := gen_random_uuid(); id2 := gen_random_uuid();
    insert into private.test_records (id, kind, label, expires_at)
    values (id_, 'bulk_news', 'خبر ' || i, private.test_batch_expiry()), (id2, 'bulk_comment', 'تعليق ' || i, private.test_batch_expiry());
    insert into public.news (id, author_name, author_role, content, type, author_id, approval_status, created_at)
    values (id_, 'تجربة — عضو', 'عضو', 'تجربة — خبر رقم ' || i, 'خبر', mem[i], 'approved', now() - (i || ' days')::interval);
    insert into public.news_comments (id, news_id, author_id, author_name, content)
    values (id2, id_, null, 'تجربة — عضو', 'تجربة — تعليق رقم ' || i);
    nws := nws || id_; cmts := cmts || id2;
  end loop;

  -- الطلبات: أنواع متناوبة وتواريخ متفرقة (اليوم · أمس · قبل أيام · الأسبوع الماضي · أقدم)
  for i in 1 .. greatest(p_count, 0) loop
    k  := kinds[1 + (i - 1) % array_length(kinds, 1)];
    m  := mem[1 + (i * 7) % 40];
    tgt := mem[1 + (i * 13 + 5) % 40];
    at_ := now() - case i % 5
                     when 0 then make_interval(mins => (i * 3) % 600)
                     when 1 then interval '1 day' + make_interval(mins => (i * 11) % 600)
                     when 2 then interval '3 days' + make_interval(hours => i % 20)
                     when 3 then interval '8 days' + make_interval(hours => i % 40)
                     else interval '20 days' + make_interval(days => i % 25) end;
    if k = 'tree_edit' then
      a := acts[1 + (i - 1) % array_length(acts, 1)];
      if a = 'add_photo' then
        id2 := gen_random_uuid();
        insert into private.test_records (id, kind, label, expires_at) values (id2, 'bulk_file', 'ملف غير موجود', private.test_batch_expiry());
      end if;
      perform private.test_tree_edit(m, tgt, a,
        case a when 'add' then jsonb_build_object('newMemberName', 'تجربة — مولود ' || i)
               when 'edit_name' then jsonb_build_object('newName', 'تجربة — اسم جديد ' || i)
               when 'edit_phone' then jsonb_build_object('newPhone', '+9655001' || lpad(i::text, 4, '0'))
               when 'edit_birth' then jsonb_build_object('newBirthDate', '1980-01-' || lpad((1 + i % 28)::text, 2, '0'))
               when 'deceased' then jsonb_build_object('deathDate', '2026-11-' || lpad((1 + i % 28)::text, 2, '0'))
               when 'add_death_date' then jsonb_build_object('deathDate', '2001-05-05')
               when 'add_photo' then jsonb_build_object('newPhotoUrl', base || 'avatars/photo_suggestion_' || m::text || '_' || id2::text || '.jpg')
               else jsonb_build_object('reason', 'تجربة — حذف ' || i) end,
        at_);
    elsif k = 'deceased_report' then
      insert into public.admin_requests (member_id, requester_id, request_type, status, details, priority, created_at)
      values (tgt, m, k, 'pending', 'طلب تأكيد وفاة بتاريخ: 2026-11-' || lpad((1 + i % 28)::text, 2, '0'),
              case when i % 2 = 0 then 'urgent' else 'normal' end, at_);
    elsif k = 'child_add' then
      id2 := gen_random_uuid();
      insert into private.test_records (id, kind, label, expires_at) values (id2, 'bulk_member', 'ابن مضاف ' || i, private.test_batch_expiry());
      insert into public.profiles (id, first_name, full_name, family_name, father_id, gender, role, status,
                                   is_hidden_from_tree, sort_order, is_deceased, is_married)
      values (id2, 'تجربة — ابن ' || i, 'تجربة — ابن ' || i || ' ' || (select p.full_name from public.profiles p where p.id = m),
              fam, m, 'male', 'member', 'pending', false, 0, false, false);
      insert into public.admin_requests (member_id, requester_id, request_type, status, details, new_value, created_at)
      values (m, m, k, 'pending', 'تمت إضافة ابن جديد: تجربة — ابن ' || i || ' (حي).', id2::text, at_);
    elsif k = 'name_change' then
      insert into public.admin_requests (member_id, requester_id, request_type, status, details, new_value, created_at)
      values (m, m, k, 'pending', 'طلب تغيير الاسم إلى: تجربة — اسم ' || i, 'تجربة — اسم ' || i, at_);
    elsif k = 'family_change' then
      insert into public.admin_requests (member_id, requester_id, request_type, status, details, new_value, created_at)
      values (m, m, k, 'pending', 'طلب تغيير العائلة إلى: الموسى', 'الموسى', at_);
    elsif k = 'phone_change' then
      insert into public.admin_requests (member_id, requester_id, request_type, status, details, new_value, created_at)
      values (m, m, k, 'pending', 'طلب تغيير رقم الجوال', '+9655002' || lpad(i::text, 4, '0'), at_);
    elsif k = 'photo_suggestion' then
      id2 := gen_random_uuid();
      insert into private.test_records (id, kind, label, expires_at) values (id2, 'bulk_file', 'ملف غير موجود', private.test_batch_expiry());
      insert into public.admin_requests (member_id, requester_id, request_type, status, details, new_value, created_at)
      values (m, m, k, 'pending', 'اقتراح صورة لـ تجربة — عضو',
              base || 'avatars/photo_suggestion_' || m::text || '_' || id2::text || '.jpg', at_);
    elsif k = 'news_report' then
      insert into public.admin_requests (member_id, requester_id, request_type, status, details, new_value, created_at)
      values (m, m, k, 'pending', 'تجربة — بلاغ خبر ' || i, nws[1 + i % 6]::text, at_);
    else
      insert into public.admin_requests (member_id, requester_id, request_type, status, details, new_value, created_at)
      values (m, m, k, 'pending', '[تعليق] تجربة — تعليق — السبب: تجربة ' || i, cmts[1 + i % 6]::text, at_);
    end if;
  end loop;

  -- محتوى معلّق: ٥ أخبار · ٥ مشاريع · ٥ ديوانيات · ٥ مكتبة
  for i in 1 .. 5 loop
    id_ := gen_random_uuid();
    insert into private.test_records (id, kind, label, expires_at) values (id_, 'bulk_news', 'خبر معلّق ' || i, private.test_batch_expiry());
    insert into public.news (id, author_name, author_role, content, type, author_id, approval_status, created_at)
    values (id_, 'تجربة — عضو', 'عضو', 'تجربة — خبر معلّق ' || i, 'خبر', mem[10 + i], 'pending', now() - (i * 7 || ' hours')::interval);
    id_ := gen_random_uuid();
    insert into private.test_records (id, kind, label, expires_at) values (id_, 'bulk_project', 'مشروع ' || i, private.test_batch_expiry());
    insert into public.projects (id, owner_id, owner_name, title, description, approval_status, created_at)
    values (id_, mem[15 + i], 'تجربة — عضو', 'تجربة — مشروع ' || i, 'تجربة — وصف', 'pending', now() - (i || ' days')::interval);
    id_ := gen_random_uuid();
    insert into private.test_records (id, kind, label, expires_at) values (id_, 'bulk_diwaniya', 'ديوانية ' || i, private.test_batch_expiry());
    insert into public.diwaniyas (id, owner_id, owner_name, name, title, timing, status, approval_status, kind, created_at)
    values (id_, mem[20 + i], 'تجربة — عضو', 'تجربة — ديوانية ' || i, 'تجربة — ديوانية ' || i, 'تجربة — كل جمعة',
            'pending', 'pending', 'diwaniya', now() - (i * 2 || ' days')::interval);
    id_ := gen_random_uuid();
    insert into private.test_records (id, kind, label, expires_at) values (id_, 'bulk_archive', 'مكتبة ' || i, private.test_batch_expiry());
    insert into public.family_archive (id, title, description, category, file_url, file_type, file_name, uploaded_by, approval_status, is_hidden, created_at)
    values (id_, 'تجربة — وثيقة ' || i, 'تجربة — ملف غير موجود', 'documents',
            base || 'family-archive/test-records/' || id_::text || '.pdf', 'application/pdf', 'تجربة.pdf', mem[25 + i],
            'pending', false, now() - (i * 3 || ' days')::interval);
  end loop;

  -- ٣٠ رسالة تواصل: نصفها مقروء للمالكين
  for i in 1 .. 30 loop
    insert into public.admin_requests (member_id, requester_id, request_type, status, details, new_value, created_at)
    values (mem[1 + i % 40], mem[1 + i % 40], 'contact_message', 'pending',
            'التصنيف: ' || cats[1 + i % 4] || E'\nالرسالة: تجربة — رسالة رقم ' || i || ' لاختبار الأداء',
            cats[1 + i % 4], now() - make_interval(hours => i * 9))
    returning id into rid;
    if i % 2 = 0 then
      insert into public.admin_message_reads (message_id, member_id, read_at)
      select rid, o, now() from unnest(owners) o on conflict do nothing;
    end if;
  end loop;

  update private.test_records t set kind = 'bulk_request'
   where t.kind = 'admin_request'
     and t.id in (select r.id from public.admin_requests r where r.requester_id = any (mem) or r.member_id = any (mem));
  perform set_config('family.test_seed', '', true);

  return jsonb_build_object(
    'members', 40,
    'requests', (select jsonb_object_agg(rt, n) from (
                   select r.request_type rt, count(*) n from public.admin_requests r
                    where r.requester_id = any (mem) and r.status = 'pending' group by 1) x),
    'pending_content', jsonb_build_object('news', 5, 'projects', 5, 'diwaniyas', 5, 'archive', 5));
end;
$$;
revoke all on function private.seed_test_requests_bulk(int) from public, anon, authenticated;
