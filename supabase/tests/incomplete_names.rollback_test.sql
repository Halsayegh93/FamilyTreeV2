-- تجربة 20261201160000_incomplete_names على السيرفر الحي داخل دفعة تُلغى بالكامل. «ناقص» = أقل من ثلاثة أجزاء
-- (قاعدة العيّنة ٢٠٢٦-١٢-٠١: «عبد/أبو/ابو/بو/آل/بن» + ما بعدها جزء، «المحمد علي» جزء، ولا التصاق لـ«ال…»).
-- التشغيل (مراجعة ٢٠٢٦-١٢-٠٢ — الترتيب الحقيقي): الصق نص 20261201150000 ثم نص 20261201160000 ثم هذا الملف في دفعة
-- واحدة (execute_sql). الأسماء الناقصة تُصنع بإدراج صيانة أو بتقصير اسم بعد القبول (الترحيل الأول يرفض الاسم القصير
-- من العضو). آخر سطر يرمي استثناء فيُلغى كل شي — العمود والجدول
-- والدوال والطلبات والإشعارات (ومعها طابور الدفع net.http_request_queue: لا يُرسل شيء). النتيجة: TEST_RESULT: pass=… fail=…
-- بعدها تأكد: لا جدول private.women_added_by، لا جدول name_completion_asks، md5 لـ decide_admin_request كما كان، وطابور الدفع فارغ.
--
-- الأشخاص (حقيقيون — يُلغى كل شي): «دلال» ce837bce (اسم واحد، زوجة عبداللطيف a97ef4bd المتوفى بلا حساب، بلا أبناء →
-- لا أحد نسأله)، «منى فاضل…» 3ad9684d (أُنشئت بطلب relative_add من اسامه 242a7a44)، أماني ad39549f (حُذفت ١٣:٥٥ وحلّت محلّها
-- «اماني جاسم…» 08bc5f6f — فلا يُسجَّل طلب عدنان اليدوي)، العضو علي باقر eae3cbd6 (له حساب، بلا زوجة ولا أم، أبوه باقر 1d5e09a9 متوفى بلا حساب)، فاطمة f262877d (عقدتها da1b7c3e،
-- بلا زوج) وأبوها إياد 6ea5f129. القرار من المالك 88d7b2f2.
do $test$
declare
  c_owner constant text := '{"sub":"88d7b2f2-aca2-4705-952e-b863def266f8","role":"authenticated","app_metadata":{"profile_id":"88d7b2f2-aca2-4705-952e-b863def266f8"}}';
  c_m     constant text := '{"sub":"eae3cbd6-3c35-4e61-ab18-929c70394a4d","role":"authenticated","app_metadata":{"profile_id":"eae3cbd6-3c35-4e61-ab18-929c70394a4d"}}';
  c_f     constant text := '{"sub":"f262877d-420f-4dc9-9cf9-f26551af8789","role":"authenticated","app_metadata":{"profile_id":"f262877d-420f-4dc9-9cf9-f26551af8789"}}';
  v_owner constant uuid := '88d7b2f2-aca2-4705-952e-b863def266f8';
  amani   constant uuid := 'ad39549f-4d0d-4cfa-b695-572d27d538b2';
  adnan   constant uuid := 'd4bc675f-8c32-4b9f-bf40-9dc8774c23b7';
  dalal   constant uuid := 'ce837bce-bd71-42b1-a5c0-2665c3356412';
  muna    constant uuid := '3ad9684d-bd3a-4202-b2d0-3f2437c95a83';
  osama   constant uuid := '242a7a44-432a-46b9-b5af-6003b3ff9db3';
  ali     constant uuid := 'eae3cbd6-3c35-4e61-ab18-929c70394a4d';
  ali_f   constant uuid := '1d5e09a9-1265-431a-acd4-4306b50e567c';
  v_f     constant uuid := 'f262877d-420f-4dc9-9cf9-f26551af8789';
  fnode   constant uuid := 'da1b7c3e-cd1e-40ae-b626-54e4ad3075f3';
  eyad    constant uuid := '6ea5f129-03c1-4171-8430-87d708f6cd9c';
  notif_at timestamptz;
  base    int;
  n       int;
  ok      boolean;
  pass    int := 0;
  fail    int := 0;
  out     text := '';
  h       text;
  m       text;
  res     jsonb;
  rid     uuid;
  v       uuid;
  hind    uuid;
  najla   uuid;
  zainab  uuid;
  saad    uuid;
  nocontact uuid;
  salwa   uuid;
  amina   uuid;
  chain2  uuid;
  chain3  uuid;
  v2      uuid;
  x       record;
begin
  -- ═══ P) الحالة المتوقعة ═══
  if not exists (select 1 from public.women_members where id = dalal and husband_id = 'a97ef4bd-77f5-4890-be01-bf6194523dc2'
                 and btrim(full_name) = 'دلال' and not is_hidden_from_tree)
     or not exists (select 1 from public.women_members where id = muna and husband_id = osama)
     or exists (select 1 from public.women_members where husband_id = ali)
     or (select mother_id from public.women_members where id = ali) is not null
     or (select husband_id from public.women_members where id = fnode) is not null then
    raise exception 'TEST_RESULT: PRECONDITION_CHANGED — live data moved; update the people in this test';
  end if;
  select n0.created_at into notif_at from public.notifications n0 where n0.id = 'fe3b34d1-f177-4794-9704-6d60c1abeab3';
  select count(*) into base from private.incomplete_name_rows(null);
  -- للمعلومة: توزيع الصفوف الناقصة اليوم (من خارج العائلة بعدد الكلمات، ومن العائلة)
  select 'info: base=' || count(*)
         || ' outside=' || count(*) filter (where w.is_outside_family)
         || ' (1w=' || count(*) filter (where w.is_outside_family and cardinality(regexp_split_to_array(r.name, ' ')) = 1)
         || ' 2w=' || count(*) filter (where w.is_outside_family and cardinality(regexp_split_to_array(r.name, ' ')) = 2)
         || ' 3w+=' || count(*) filter (where w.is_outside_family and cardinality(regexp_split_to_array(r.name, ' ')) >= 3)
         || ') family=' || count(*) filter (where not coalesce(w.is_outside_family, false)) || E'\n'
    into m
    from private.incomplete_name_rows(null) r
    join public.women_members w on w.id = r.node_id;
  out := out || m;

  -- ═══ B) التعبئة الرجعية ═══
  ok := (select a0.added_by from private.women_added_by a0 where a0.node_id = muna) = osama;
  select count(*) into n from private.women_added_by;
  out := out || 'B1 backfill muna=osama, rows=' || n || ' ' || case when ok and n >= 20 then '✓' else '✗' end || E'\n';
  if ok and n >= 20 then pass := pass + 1; else fail := fail + 1; end if;
  -- طلب عدنان اليدوي يُسجَّل فقط إن بقي صفّ «اماني» (حُذف ١٣:٥٥)
  ok := exists (select 1 from public.name_completion_asks a where a.node_id = amani and a.asked_member_id = adnan
                and a.asked_by = v_owner and a.asked_at = coalesce(notif_at, '2026-12-01 13:30:59.846782+00'::timestamptz))
        = exists (select 1 from public.women_members where id = amani);
  out := out || 'B2 adnan_manual_ask(logged iff node exists) ' || case when ok then '✓' else '✗' end || E'\n';
  if ok then pass := pass + 1; else fail := fail + 1; end if;

  -- ═══ T) من أضافه ═══
  -- T1 الإدارة بيدها (كتابة مباشرة من التطبيق) ← المتصل
  perform set_config('request.jwt.claims', c_owner, true);
  set local role authenticated;
  insert into public.women_members (first_name, full_name, gender) values ('تجربة', 'تجربة اسم كامل', 'female')
  returning id into v2;
  reset role;
  v := (select a0.added_by from private.women_added_by a0 where a0.node_id = v2);
  ok := v = v_owner;
  out := out || 'T1 staff_direct=owner ' || case when ok then '✓' else '✗(' || coalesce(v::text, 'null') || ')' end || E'\n';
  if ok then pass := pass + 1; else fail := fail + 1; end if;

  -- T2 السيرفر/الصيانة ← null (زوجة لعلي باسم من كلمتين: «نجلاء أحمد» — ناقص لأنه أقل من ثلاث وحدات)
  perform set_config('request.jwt.claims', '', true);
  insert into public.women_members (first_name, full_name, gender, husband_id, is_married, sort_order)
  values ('نجلاء أحمد', 'نجلاء أحمد', 'female', ali, true, 0)
  returning id into najla;
  v := (select a0.added_by from private.women_added_by a0 where a0.node_id = najla);
  -- وزوجة ثانية باسم ثلاثي لا تظهر في التقرير
  insert into public.women_members (first_name, full_name, gender, husband_id, is_married, sort_order)
  values ('سلوى أحمد العلي', 'سلوى أحمد العلي', 'female', ali, true, 0)
  returning id into salwa;
  ok := v is null;
  out := out || 'T2 server=null ' || case when ok then '✓' else '✗' end || E'\n';
  if ok then pass := pass + 1; else fail := fail + 1; end if;

  -- T3 relative_add: العضو يطلب «هند» زوجةً، والمالك يقبل ← صاحب الطلب لا المعتمد
  perform set_config('request.jwt.claims', c_m, true);
  set local role authenticated;
  perform public.add_self_wife('هند سالم العلي', false);
  reset role;
  select r.id into rid from public.admin_requests r
   where r.requester_id = ali and r.request_type = 'relative_add' and r.status = 'pending'
     and r.details::jsonb -> 'args' ->> 'p_name' = 'هند سالم العلي'
   order by r.created_at desc limit 1;
  if rid is not null then
    perform set_config('request.jwt.claims', c_owner, true);
    set local role authenticated;
    res := public.decide_admin_request(rid, 'approve', null, null);
    reset role;
  end if;
  select id into hind from public.women_members where husband_id = ali and full_name = 'هند سالم العلي';
  v := (select a0.added_by from private.women_added_by a0 where a0.node_id = hind);
  ok := v = ali and coalesce(current_setting('family.request_requester', true), '') = '';
  -- الاسم القصير للتقرير: صيانة تقصّره بعد القبول (العضو لا يقدر — الاسم الثلاثي)
  perform set_config('request.jwt.claims', '', true);
  update public.women_members set full_name = 'هند', first_name = 'هند' where id = hind;
  out := out || 'T3 relative_add=requester(+cleared) ' || case when ok then '✓' else '✗(' || coalesce(v::text, 'null') || ')' end || E'\n';
  if ok then pass := pass + 1; else fail := fail + 1; end if;

  -- T4 relative_add: فاطمة تطلب زوجاً من خارج العائلة «سعد»
  perform set_config('request.jwt.claims', c_f, true);
  set local role authenticated;
  perform public.women_family_set_husband(null, 'سعد ناصر العلي', false, false);
  reset role;
  select r.id into rid from public.admin_requests r
   where r.requester_id = v_f and r.request_type = 'relative_add' and r.status = 'pending'
     and r.details::jsonb ->> 'rpc' = 'women_family_set_husband'
   order by r.created_at desc limit 1;
  if rid is not null then  -- يُكتب مباشرة إن لم تلزمه موافقة (self_relative_needs_request)
    perform set_config('request.jwt.claims', c_owner, true);
    set local role authenticated;
    res := public.decide_admin_request(rid, 'approve', null, null);
    reset role;
  end if;
  select w.id into saad from public.women_members w
   where w.id = (select husband_id from public.women_members where id = fnode);
  v := (select a0.added_by from private.women_added_by a0 where a0.node_id = saad);
  ok := v = v_f;
  perform set_config('request.jwt.claims', '', true);
  update public.women_members set full_name = 'سعد', first_name = 'سعد' where id = saad;
  out := out || 'T4 outside_husband=requester ' || case when ok then '✓' else '✗(' || coalesce(v::text, 'null') || ')' end || E'\n';
  if ok then pass := pass + 1; else fail := fail + 1; end if;

  -- T5 tree_edit (شجرة النساء المنظّم): فاطمة تطلب بنتاً لإياد «ريم»، والمالك يقبل عبر decide_admin_request_core
  perform set_config('request.jwt.claims', c_f, true);
  set local role authenticated;
  insert into public.admin_requests (member_id, requester_id, request_type, details)
  values (eyad, v_f, 'tree_edit',
          jsonb_build_object('v', 3, 'action', 'add', 'targetMemberId', upper(eyad::text), 'parentMemberId', upper(eyad::text),
                             'notes', 'incomplete-names-test',
                             'women', jsonb_build_object('kind', 'child', 'nodeId', eyad, 'name', 'ريم', 'gender', 'female'))::text)
  returning id into rid;
  reset role;
  perform set_config('request.jwt.claims', c_owner, true);
  set local role authenticated;
  res := public.decide_admin_request(rid, 'approve', null, null);
  reset role;
  v := (select a0.added_by from private.women_added_by a0
         where a0.node_id = (select w.id from public.women_members w where w.parent_id = eyad and w.first_name = 'ريم'));
  ok := v = v_f and coalesce(current_setting('family.request_requester', true), '') = ''
        and coalesce(current_setting('family.women_requester', true), '') = '';
  out := out || 'T5 tree_edit_women=requester(+both markers cleared) ' || case when ok then '✓' else '✗(' || coalesce(v::text, 'null') || ')' end || E'\n';
  if ok then pass := pass + 1; else fail := fail + 1; end if;

  -- T6 أمّ علي باسم واحد «زينب» (زوجة أبيه المتوفى بلا حساب) — جهة السؤال ابنها
  perform set_config('request.jwt.claims', '', true);
  insert into public.women_members (first_name, full_name, gender, husband_id, is_married, sort_order)
  values ('زينب', 'زينب', 'female', ali_f, true, 0)
  returning id into zainab;
  update public.women_members set mother_id = zainab where id = ali;

  -- ═══ R) التقرير ═══
  perform set_config('request.jwt.claims', c_owner, true);
  set local role authenticated;
  select count(*) into n from public.incomplete_names_report();
  ok := n = base + 4;
  out := out || 'R1 report_count=' || n || ' (base ' || base || ' + 4) ' || case when ok then '✓' else '✗' end || E'\n';
  if ok then pass := pass + 1; else fail := fail + 1; end if;

  select * into x from public.incomplete_names_report() t where t.node_id = dalal;
  ok := found and x.name = 'دلال' and x.relation = 'زوجة «عبداللطيف حسين ابراهيم(العطار)»' and x.contact_id is null
        and x.contact_reason is null and x.asked_at is null;
  out := out || 'R2 dalal_row(no_contact) ' || case when ok then '✓' else '✗(' || coalesce(x.relation, '-') || '/' || coalesce(x.contact_reason, '-') || ')' end || E'\n';
  if ok then pass := pass + 1; else fail := fail + 1; end if;

  ok := exists (select 1 from public.incomplete_names_report() t where t.node_id = hind and t.contact_id = ali and t.contact_reason = 'added')
    and exists (select 1 from public.incomplete_names_report() t where t.node_id = najla and t.contact_id = ali and t.contact_reason = 'husband')
    and exists (select 1 from public.incomplete_names_report() t where t.node_id = zainab and t.contact_id = ali and t.contact_reason = 'child'
                and t.relation like 'زوجة «باقر%')
    and exists (select 1 from public.incomplete_names_report() t where t.node_id = saad and t.contact_id = v_f and t.contact_reason = 'added'
                and t.relation like 'زوج «فاطمة%');
  out := out || 'R3 contacts added/husband/child + relations ' || case when ok then '✓' else '✗' end || E'\n';
  if ok then pass := pass + 1; else fail := fail + 1; end if;
  select t.node_id into nocontact from public.incomplete_names_report() t where t.contact_id is null and t.asked_at is null limit 1;
  -- R5 الثلاثي لا يظهر، و«امينة العباد المؤمن» (ثلاث كلمات = ثلاثة أجزاء، لا التصاق لـ«ال…») لا يظهر
  select w.id into amina from public.women_members w where btrim(w.full_name) = 'امينة العباد المؤمن' limit 1;
  ok := not exists (select 1 from public.incomplete_names_report() t where t.node_id = salwa)
    and (amina is null or not exists (select 1 from public.incomplete_names_report() t where t.node_id = amina));
  out := out || 'R5 three_parts_excluded / no «ال…» gluing (amina ' || case when amina is null then 'absent' else 'present' end || ') '
             || case when ok then '✓' else '✗' end || E'\n';
  if ok then pass := pass + 1; else fail := fail + 1; end if;
  reset role;

  -- R6 البادئات: «نوال آل سعيد» جزءان ← يظهر؛ «لطيفة بن راشد آل مكتوم» ثلاثة ← لا يظهر؛ والمتتالية:
  -- «نوف بن عبد الله» جزءان ← يظهر، «مها بن عبد الله آل سعيد» ثلاثة ← لا يظهر (زوجات لعلي، إدراج صيانة)
  perform set_config('request.jwt.claims', '', true);
  insert into public.women_members (first_name, full_name, gender, husband_id, is_married, sort_order)
  values ('نوال آل سعيد', 'نوال آل سعيد', 'female', ali, true, 0)
  returning id into v;
  insert into public.women_members (first_name, full_name, gender, husband_id, is_married, sort_order)
  values ('لطيفة بن راشد آل مكتوم', 'لطيفة بن راشد آل مكتوم', 'female', ali, true, 0)
  returning id into rid;
  insert into public.women_members (first_name, full_name, gender, husband_id, is_married, sort_order)
  values ('نوف بن عبد الله', 'نوف بن عبد الله', 'female', ali, true, 0)
  returning id into chain2;
  insert into public.women_members (first_name, full_name, gender, husband_id, is_married, sort_order)
  values ('مها بن عبد الله آل سعيد', 'مها بن عبد الله آل سعيد', 'female', ali, true, 0)
  returning id into chain3;
  perform set_config('request.jwt.claims', c_owner, true);
  set local role authenticated;
  ok := exists (select 1 from public.incomplete_names_report() t where t.node_id = v and t.contact_id = ali and t.contact_reason = 'husband')
    and not exists (select 1 from public.incomplete_names_report() t where t.node_id = rid)
    and exists (select 1 from public.incomplete_names_report() t where t.node_id = chain2 and t.contact_id = ali)
    and not exists (select 1 from public.incomplete_names_report() t where t.node_id = chain3);
  reset role;
  out := out || 'R6 prefixes «آل/بن» + chained «بن عبد الله»: 2 parts listed, 3 parts excluded ' || case when ok then '✓' else '✗' end || E'\n';
  if ok then pass := pass + 1; else fail := fail + 1; end if;

  perform set_config('request.jwt.claims', c_m, true);
  set local role authenticated;
  begin
    perform 1 from public.incomplete_names_report();
    ok := false;
  exception when others then
    get stacked diagnostics h = pg_exception_hint;
    ok := h = 'not_allowed';
  end;
  reset role;
  out := out || 'R4 member_report=not_allowed ' || case when ok then '✓' else '✗' end || E'\n';
  if ok then pass := pass + 1; else fail := fail + 1; end if;

  -- ═══ A) طلب تكملة الاسم ═══
  for x in select * from (values
      ('A2 hind(added)',            hind,      'ok', 'تكملة اسم زوجتك'::text, 'زوجتك مسجّلة في الشجرة باسم «هند» فقط. نرجو إرسال اسمها الكامل (اسمها واسم أبيها وجدّها والعائلة) من «تواصل معنا».'),
      ('A3 hind_again',             hind,      'asked_recently', null, null),
      ('A4 najla(husband, 2 words)', najla,    'ok', 'تكملة اسم زوجتك', 'زوجتك مسجّلة في الشجرة باسم «نجلاء أحمد» فقط. نرجو إرسال اسمها الكامل (اسمها واسم أبيها وجدّها والعائلة) من «تواصل معنا».'),
      ('A8c three_parts_complete',  salwa,     'name_complete', null, null),
      ('A5 zainab(child)',          zainab,    'ok', 'تكملة اسم والدتك', 'والدتك مسجّلة في الشجرة باسم «زينب» فقط. نرجو إرسال اسمها الكامل (اسمها واسم أبيها وجدّها والعائلة) من «تواصل معنا».'),
      ('A6 saad(wife_added)',       saad,      'ok', 'تكملة اسم زوجك', 'زوجك مسجّل في الشجرة باسم «سعد» فقط. نرجو إرسال اسمه الكامل (اسمه واسم أبيه وجدّه والعائلة) من «تواصل معنا».'),
      ('A7 no_contact',             nocontact, 'no_contact', null, null),
      ('A8 complete_name',          fnode,     'name_complete', null, null),
      ('A8b unknown_id',            '00000000-0000-4000-8000-0000000000aa'::uuid, 'name_complete', null, null)
    ) t(tag, node, expect, title, body) loop
    begin
      perform set_config('request.jwt.claims', c_owner, true);
      set local role authenticated;
      res := public.ask_complete_name(x.node);
      reset role;
      h := 'ok';
    exception when others then
      get stacked diagnostics h = pg_exception_hint, m = message_text;
      h := coalesce(nullif(h, ''), 'ERR:' || m);
      res := null;
    end;
    ok := h = x.expect;
    if ok and h = 'ok' then
      ok := exists (select 1 from public.notifications n1
                     where n1.target_member_id = (res ->> 'sent_to_id')::uuid and n1.kind = 'admin' and n1.created_by = v_owner
                       and n1.title = x.title and (x.body is null or n1.body = x.body))
        and exists (select 1 from public.name_completion_asks a
                     where a.node_id = x.node and a.asked_member_id = (res ->> 'sent_to_id')::uuid and a.asked_by = v_owner
                       and a.asked_at = now())
        and coalesce(res ->> 'sent_to_name', '') <> '';
    end if;
    if x.node is null then
      ok := false; h := 'no node without contact found';
    end if;
    if ok then pass := pass + 1; else fail := fail + 1; end if;
    out := out || x.tag || ' ' || case when ok then '✓' else '✗(' || h || ')' end || E'\n';
  end loop;

  -- A9 العضو لا يطلب، ولا يقرأ السجل ولا يكتب فيه
  perform set_config('request.jwt.claims', c_m, true);
  set local role authenticated;
  begin
    perform public.ask_complete_name(hind);
    ok := false;
  exception when others then
    get stacked diagnostics h = pg_exception_hint;
    ok := h = 'not_allowed';
  end;
  select count(*) into n from public.name_completion_asks;
  ok := ok and n = 0;
  begin
    insert into public.name_completion_asks (node_id) values (hind);
    ok := false;
  exception when others then
    ok := ok and sqlstate = '42501';
  end;
  reset role;
  out := out || 'A9 member_denied(ask/read/write) ' || case when ok then '✓' else '✗' end || E'\n';
  if ok then pass := pass + 1; else fail := fail + 1; end if;

  perform set_config('request.jwt.claims', c_owner, true);
  set local role authenticated;
  select count(*) into n from public.name_completion_asks;
  reset role;
  ok := n >= 4;
  out := out || 'A10 owner_reads_log=' || n || ' ' || case when ok then '✓' else '✗' end || E'\n';
  if ok then pass := pass + 1; else fail := fail + 1; end if;

  -- R7 (مراجعة ٢٠٢٦-١٢-٠٢): «من أضافه» من الإدارة لا يُسأل — الزوج من خارج العائلة ← زوجته صاحبة الحساب
  update private.women_added_by set added_by = v_owner where node_id = saad;
  perform set_config('request.jwt.claims', c_owner, true);
  set local role authenticated;
  ok := exists (select 1 from public.incomplete_names_report() t where t.node_id = saad and t.contact_id = v_f and t.contact_reason = 'wife');
  reset role;
  out := out || 'R7 added_by staff skipped → outside husband asks his wife ' || case when ok then '✓' else '✗' end || E'\n';
  if ok then pass := pass + 1; else fail := fail + 1; end if;

  -- R8 (بند ٩): «من أضافه» لا يُقرأ من التطبيقات، ونسخ العقدة (repoint_women_node) ينقل سجله بلا تكرار
  perform set_config('request.jwt.claims', c_m, true);
  set local role authenticated;
  begin
    perform 1 from private.women_added_by limit 1;
    ok := false;
  exception when others then
    ok := sqlstate = '42501';
  end;
  begin
    perform w.added_by from public.women_members w limit 1;
    ok := false;
  exception when others then
    ok := ok and sqlstate = '42703';
  end;
  reset role;
  v2 := gen_random_uuid();
  perform set_config('request.jwt.claims', c_owner, true);
  perform public.repoint_women_node(hind, v2);
  perform set_config('request.jwt.claims', '', true);
  ok := ok and (select a0.added_by from private.women_added_by a0 where a0.node_id = v2) = ali
        and not exists (select 1 from private.women_added_by a0 where a0.node_id = hind)
        and coalesce(current_setting('family.repointing', true), '') = '';
  out := out || 'R8 added_by hidden from members + moved by repoint ' || case when ok then '✓' else '✗' end || E'\n';
  if ok then pass := pass + 1; else fail := fail + 1; end if;

  -- ═══ مراجعة ٢ (بند ١): نسخ إلى عقدة لها سجل «من أضافه» — بلا تعارض المفتاح ═══
  -- R9 repoint_women_node مباشرة: سجل المنقولة يحلّ محلّ سجل الهدف
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into public.women_members (first_name, full_name, gender) values ('تجربة', 'تجربة نسخ أولى', 'female') returning id into chain2;
    insert into public.women_members (first_name, full_name, gender) values ('تجربة', 'تجربة نسخ ثانية', 'female') returning id into chain3;
    insert into private.women_added_by (node_id, added_by) values (chain2, ali), (chain3, v_owner);
    perform public.repoint_women_node(chain2, chain3);
    ok := (select a0.added_by from private.women_added_by a0 where a0.node_id = chain3) = ali
          and not exists (select 1 from private.women_added_by a0 where a0.node_id = chain2);
    h := '';
  exception when others then
    get stacked diagnostics h = message_text;
    ok := false;
  end;
  out := out || 'R9 repoint onto a node with its own record ' || case when ok then '✓' else '✗(' || coalesce(h, '') || ')' end || E'\n';
  if ok then pass := pass + 1; else fail := fail + 1; end if;

  -- R10 دمج مكرر كامل (merge_duplicate_members — بنتان مكررتان تحت الأب نفسه)، لكل واحدة سجل
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into public.women_members (first_name, full_name, parent_id, gender, sort_order)
    values ('رهف', 'رهف تجربة', ali_f, 'female', 90) returning id into chain2;
    insert into public.women_members (first_name, full_name, parent_id, gender, sort_order)
    values ('رهف', 'رهف تجربة', ali_f, 'female', 91) returning id into chain3;
    insert into private.women_added_by (node_id, added_by) values (chain2, v_owner), (chain3, ali);
    perform set_config('request.jwt.claims', c_owner, true);
    res := public.merge_duplicate_members(chain2, chain3, false);
    ok := (select count(*) from private.women_added_by a0 where a0.node_id = chain2) = 1
          and not exists (select 1 from private.women_added_by a0 where a0.node_id = chain3);
    h := coalesce(left(res::text, 200), '');
  exception when others then
    get stacked diagnostics h = message_text;
    ok := false;
  end;
  out := out || 'R10 merge_duplicate_members with two records ' || case when ok then '✓' else '✗(' || coalesce(h, '') || ')' end || E'\n';
  if ok then pass := pass + 1; else fail := fail + 1; end if;

  -- R11 «ربط بالشجرة» (merge_member_into_tree): حساب جديد وسجل شجرة، لعقدتيهما سجلان
  begin
    perform set_config('request.jwt.claims', '', true);
    chain2 := gen_random_uuid();
    chain3 := gen_random_uuid();
    insert into public.profiles (id, first_name, full_name, gender, role, status, father_id)
    values (chain3, 'تجربة', 'تجربة باقر', 'male', 'member', 'active', ali_f);
    insert into public.profiles (id, first_name, full_name, gender, role, status)
    values (chain2, 'تجربة', 'تجربة جديد', 'male', 'pending', 'pending');
    insert into public.women_members (id, first_name, full_name, gender) values (chain3, 'تجربة', 'تجربة باقر', 'male')
    on conflict (id) do nothing;
    insert into public.women_members (id, first_name, full_name, gender) values (chain2, 'تجربة', 'تجربة جديد', 'male')
    on conflict (id) do nothing;
    insert into private.women_added_by (node_id, added_by) values (chain2, v_owner), (chain3, ali)
    on conflict (node_id) do update set added_by = excluded.added_by;
    perform set_config('request.jwt.claims', c_owner, true);
    res := public.merge_member_into_tree(chain2, chain3);
    ok := coalesce((res->>'success')::boolean, false)
          and (select count(*) from private.women_added_by a0 where a0.node_id in (chain2, chain3)) = 1;
    h := coalesce(left(res::text, 200), '');
  exception when others then
    get stacked diagnostics h = message_text;
    ok := false;
  end;
  out := out || 'R11 merge_member_into_tree with two records ' || case when ok then '✓' else '✗(' || coalesce(h, '') || ')' end || E'\n';
  if ok then pass := pass + 1; else fail := fail + 1; end if;
  perform set_config('request.jwt.claims', '', true);

  -- لا اسم مخزّن تغيّر
  ok := (select full_name from public.women_members where id = dalal) = 'دلال'
    and (select full_name from public.women_members where id = hind) = 'هند';
  out := out || 'N1 names_unchanged ' || case when ok then '✓' else '✗' end || E'\n';
  if ok then pass := pass + 1; else fail := fail + 1; end if;

  out := out || 'info: push_queue_in_txn=' || (select count(*) from net.http_request_queue) || E'\n';
  raise exception 'TEST_RESULT: pass=% fail=% %', pass, fail, E'\n' || out;
end
$test$;
