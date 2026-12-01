-- تجربة حارس التكرار وحدّ الطلبات على السيرفر الحي داخل دفعة تُلغى بالكامل.
-- التشغيل: الصق نص الترحيل 20261201110000_admin_request_flood_guard.sql ثم هذا الملف في دفعة واحدة
-- (execute_sql). آخر سطر يرمي استثناء فيُلغى كل شي — الترحيل والصفوف والإشعارات. النتيجة في نص الخطأ:
-- TEST_RESULT: … ثم تأكد بعدها أن لا صف «flood-test» ولا محفّز باقٍ.
-- يحاكي PostgREST بـ request.path و request.headers كما يضبطها لكل طلب.
do $test$
declare
  m      uuid := 'eae3cbd6-3c35-4e61-ab18-929c70394a4d';  -- عضو مفعّل حقيقي (يُلغى كل شي)
  x      uuid;  -- عضو آخر للحظر
  adm_p  uuid; adm_a uuid;
  out    text := '';
  h      text;
  n      int;
  i      int;
  letters text[] := array['A','B','C','D','E','F','G'];
  minimal constant text := '{"prefer":"return=minimal"}';
  rep     constant text := '{"prefer":"return=representation"}';
begin
  select p.id into x from public.profiles p
   where p.role = 'member' and p.status = 'active' and p.id <> m
     and not exists (select 1 from public.member_blocks b where b.blocker_id = m and b.blocked_id = p.id)
   limit 1;
  select p.id, public.account_auth_id(p.id) into adm_p, adm_a
    from public.profiles p where p.role = 'admin' and p.status = 'active' and public.account_auth_id(p.id) is not null limit 1;

  perform set_config('request.jwt.claims', json_build_object('sub', m, 'role', 'authenticated',
    'app_metadata', json_build_object('profile_id', m))::text, true);
  execute 'set local role authenticated';

  -- ١) إرسال مباشر بلا طلب الصف (آيفون/موقع): الأول يُحفظ، المطابق لا يُحفظ ولا خطأ
  perform set_config('request.path', '/admin_requests', true);
  perform set_config('request.headers', minimal, true);
  insert into public.admin_requests (member_id, requester_id, request_type, details) values (m, m, 'contact_message', 'flood-test A');
  begin
    insert into public.admin_requests (member_id, requester_id, request_type, details) values (m, m, 'contact_message', 'flood-test A');
    select count(*) into n from public.admin_requests where requester_id = m and details = 'flood-test A';
    out := out || 'T1 dup_minimal rows=' || n || ' (expect 1) | ';
  exception when others then get stacked diagnostics h = pg_exception_hint; out := out || 'T1 FAIL ' || coalesce(h, sqlerrm) || ' | '; end;

  -- ٢) إرسال مباشر يطلب الصف (أندرويد): المطابق يُرفض duplicate_request
  perform set_config('request.headers', rep, true);
  begin
    insert into public.admin_requests (member_id, requester_id, request_type, details) values (m, m, 'contact_message', 'flood-test A');
    out := out || 'T2 dup_representation=NOT_BLOCKED | ';
  exception when others then get stacked diagnostics h = pg_exception_hint; out := out || 'T2 dup_representation=' || coalesce(h, '?') || ' | '; end;

  -- ٣) حدّ النوع في الساعة (الرسائل ٥): B..E تمر، F تُرفض
  perform set_config('request.headers', minimal, true);
  out := out || 'T3 ';
  for i in 2..6 loop
    begin
      insert into public.admin_requests (member_id, requester_id, request_type, details) values (m, m, 'contact_message', 'flood-test ' || letters[i]);
      out := out || letters[i] || '=ok ';
    exception when others then get stacked diagnostics h = pg_exception_hint; out := out || letters[i] || '=' || coalesce(h, '?') || ' '; end;
  end loop;
  out := out || '(expect F=rate_limited) | ';

  -- ٤) السحب لا يتجاوز الحدّ: العضو يحذف طلباته المعلّقة ثم يرسل
  delete from public.admin_requests where requester_id = m and details like 'flood-test%' and status = 'pending';
  get diagnostics n = row_count;
  begin
    insert into public.admin_requests (member_id, requester_id, request_type, details) values (m, m, 'contact_message', 'flood-test G');
    out := out || 'T4 after_delete(' || n || ')=NOT_BLOCKED | ';
  exception when others then get stacked diagnostics h = pg_exception_hint; out := out || 'T4 after_delete(' || n || ')=' || coalesce(h, '?') || ' | '; end;

  -- ٥) الحظر ← إلغاء ← الحظر مرة ثانية: يُحفظ في المرتين
  perform set_config('request.path', '/rpc/block_member', true);
  begin
    perform public.block_member(x);
    perform set_config('request.path', '/rpc/unblock_member', true);
    perform public.unblock_member(x);
    perform set_config('request.path', '/rpc/block_member', true);
    perform public.block_member(x);
    select count(*) into n from public.member_blocks where blocker_id = m and blocked_id = x;
    out := out || 'T5 reblock blocks=' || n || ' (expect 1) | ';
  exception when others then get stacked diagnostics h = pg_exception_hint; out := out || 'T5 FAIL ' || coalesce(h, '') || ' ' || sqlerrm || ' | '; end;

  perform set_config('request.path', '/rpc/request_privacy_change', true);
  -- ٦) «تصحيح بياناتي» يدخل الحدّ (٥ في الساعة)
  out := out || 'T6 ';
  for i in 1..6 loop
    begin
      perform public.request_privacy_change('correct', 'flood-test ' || i);
      out := out || i || '=ok ';
    exception when others then get stacked diagnostics h = pg_exception_hint; out := out || i || '=' || coalesce(h, '?') || ' '; end;
  end loop;
  out := out || '(expect 6=rate_limited) | ';

  -- ٧) «إخفاء بياناتي» ٦ مرات بعد بلوغ الحدّ: خارج الحدّ (يُعدّ في السجل ولا يُمنع)
  out := out || 'T7 ';
  for i in 1..6 loop
    begin
      perform public.request_privacy_change('hide', null);
      out := out || i || '=ok ';
    exception when others then get stacked diagnostics h = pg_exception_hint; out := out || i || '=' || coalesce(h, '?') || ' '; end;
  end loop;
  out := out || '(expect all ok) | ';

  -- ٨) المدير خارج الحارس: المطابق المباشر يُحفظ مرتين
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub', adm_a, 'role', 'authenticated',
    'app_metadata', json_build_object('profile_id', adm_p))::text, true);
  execute 'set local role authenticated';
  perform set_config('request.path', '/admin_requests', true);
  perform set_config('request.headers', minimal, true);
  for i in 1..2 loop
    insert into public.admin_requests (member_id, requester_id, request_type, details) values (adm_p, adm_p, 'contact_message', 'flood-test admin');
  end loop;
  select count(*) into n from public.admin_requests where requester_id = adm_p and details = 'flood-test admin';
  out := out || 'T8 admin rows=' || n || ' (expect 2)';

  execute 'reset role';
  raise exception 'TEST_RESULT: %', out;
end
$test$;
