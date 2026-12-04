-- تجربة 20261202140000_daughter_family_husband_death_report على الحي داخل دفعة تُلغى بالكامل.
-- التشغيل: نصّ supabase/migrations/20261202140000_daughter_family_husband_death_report.sql ثم هذا الملف في دفعة execute_sql
-- واحدة؛ آخر سطر يرمي TEST_RESULT، وفيه قسم PLACEHOLDERS (بصمات التراجع: «بعد» من الدالة الحالية، و«الحيّ» من عكس الأزواج
-- على نصّها — أو من السياسة القديمة تُعاد في كتلة معزولة) لملء rollback/20261202140000_….
-- الأشخاص (حقيقيون، كل شي يُلغى): إياد 6ea5f129 (الأب) · علي db46f432 (أبو الرجال المؤقتين) · المالك 88d7b2f2 · مدير ba6f9d4f ·
-- 9e106a9c مراقب مؤقتاً · عضو eae3cbd6 · البنت «ريم» من ملف تسجيل مبدئي 855303c5 تُربط تحت إياد بـlink_woman_account.
-- الحالات: D1 زوج من العائلة حيّ في الشجرة و«متوفى» عندها ← بلاغ واحد · D2 الإرسال ثانية/التعديل ← واحد · D3 «على قيد الحياة»
-- أو بلا اختيار ← لا شيء · D4 متوفى في الشجرة ← لا شيء · D5 زوج من خارج العائلة ← لا شيء · D6 بلاغ معلّق من غيرها ← لا يُضاف ·
-- D7 مسار الموافقات ← إشعار المسار وحده · D8 «زواج آخر» من العائلة ← بلاغ · D9 زوجها المسجّل ← لا شيء · D10 الحارس للتطبيقات كما
-- كان · A «زواج آخر» للمالك والمدير وحدهما · W «الأب / الأم» · R التراجع يعيد النصّ الحيّ حرفياً.

create temp table _r (n serial, tag text, ok boolean, got text) on commit drop;
create temp table _md (n serial, line text) on commit drop;

create function pg_temp.t_is(p_tag text, p_got text, p_expect text) returns void language sql as $f$
  insert into _r (tag, ok, got) values (p_tag, p_got is not distinct from p_expect, p_got);
$f$;

create function pg_temp.t_call(p_claims text, p_sql text) returns text language plpgsql as $f$
declare r text; h text; m text; d text;
begin
  perform set_config('request.jwt.claims', p_claims, true);
  begin
    if p_claims <> '' then set local role authenticated; end if;
    execute p_sql into r;
    reset role;
    return coalesce(r, '<null>');
  exception when others then
    get stacked diagnostics h = pg_exception_hint, m = message_text, d = pg_exception_detail;
    return 'ERR:' || coalesce(nullif(h, ''), m) || case when coalesce(d, '') <> '' then '/' || d else '' end;
  end;
end
$f$;

-- نصّ رسالة الخطأ نفسه (لا hint) — لفحص النصوص
create function pg_temp.t_msg(p_claims text, p_sql text) returns text language plpgsql as $f$
declare r text; m text;
begin
  perform set_config('request.jwt.claims', p_claims, true);
  begin
    if p_claims <> '' then set local role authenticated; end if;
    execute p_sql into r;
    reset role;
    return 'OK:' || coalesce(r, '<null>');
  exception when others then
    get stacked diagnostics m = message_text;
    return m;
  end;
end
$f$;

create function pg_temp.t_claims(p_id uuid) returns text language sql as $f$
  select json_build_object('sub', p_id, 'role', 'authenticated', 'phone', '96550000004',
                           'app_metadata', json_build_object('profile_id', p_id))::text;
$f$;

-- حفظ ثم إرسال بجلسة البنت ← معرّف الطلب أو الخطأ
create function pg_temp.t_submit(p_claims text, p_draft jsonb) returns text language plpgsql as $f$
declare g text;
begin
  g := pg_temp.t_call(p_claims, format('select public.save_daughter_family_draft(%L::jsonb, ''review'')::text', p_draft));
  if g like 'ERR:%' then
    perform set_config('request.jwt.claims', '', true);
    return 'SAVE' || g;
  end if;
  g := pg_temp.t_call(p_claims, 'select public.submit_daughter_family()::text');
  perform set_config('request.jwt.claims', '', true);
  if g like 'ERR:%' then return g; end if;
  return g::jsonb ->> 'request_id';
end
$f$;

-- مسودة بزواج واحد m1
create function pg_temp.t_draft(p_m1 jsonb) returns jsonb language sql as $f$
  select jsonb_build_object('v', 1, 'marital', 'married', 'marriages', jsonb_build_array(jsonb_build_object('key', 'm1') || p_m1));
$f$;

-- بلاغات الوفاة المعلّقة عن رجل
create function pg_temp.t_reports(p_man uuid) returns text language sql as $f$
  select count(*)::text from public.admin_requests where request_type = 'deceased_report' and member_id = p_man and status = 'pending';
$f$;

do $test$
declare
  eyad   constant uuid := '6ea5f129-03c1-4171-8430-87d708f6cd9c';
  hus    constant uuid := 'db46f432-fee0-4a5d-94a4-3eb303b8e754';
  owner  constant uuid := '88d7b2f2-aca2-4705-952e-b863def266f8';
  admin  constant uuid := 'ba6f9d4f-1395-4164-b4ee-65b38b3ae246';
  moni   constant uuid := '9e106a9c-2ed8-4a93-91b4-7ec1581b6272';
  memb   constant uuid := 'eae3cbd6-3c35-4e61-ab18-929c70394a4d';
  dz     constant uuid := '855303c5-e54c-4951-a6e8-fce534054c3e';
  her    constant text := 'ريم اياد عبدالحميد حسن';
  adsp_live constant text := 'bd0448b6c6be961bc87f0818145e8acc';   -- بعد 20261202130000 (من تراجعه)
  c_dz   text := pg_temp.t_claims(dz);
  c_own  text := pg_temp.t_claims(owner);
  c_adm  text := pg_temp.t_claims(admin);
  c_mon  text := pg_temp.t_claims(moni);
  c_mem  text := pg_temp.t_claims(memb);
  ma     uuid := gen_random_uuid();   -- حيّ في الشجرة، «متوفى» عندها ← بلاغ
  mb     uuid := gen_random_uuid();   -- متوفى في الشجرة
  mc     uuid := gen_random_uuid();   -- عنه بلاغ معلّق من غيرها
  mdd    uuid := gen_random_uuid();   -- «على قيد الحياة» عندها (وزوجها في «زواج آخر» لتجربة السياسة)
  mf     uuid := gen_random_uuid();   -- مسار الموافقات مفعّل
  mh     uuid := gen_random_uuid();   -- «زواج آخر» من العائلة
  mg     uuid := gen_random_uuid();   -- زوجها المسجّل
  hus_full text; staff int; rf uuid; rid uuid; rep uuid; wom uuid; g text; j jsonb; n int; x record; f regprocedure;
  src text; outx text; fbody text; n_o int; n_n int; ok boolean; md_before text; md_after text;
  pol_after text; pol_live text; a0 text; info text; her_now text;
begin
  -- ═══ P) الحالة المتوقعة ═══
  if (select father_id from public.profiles where id = eyad) is null
     or not private.is_tree_man(hus)
     or (select role from public.profiles where id = moni) is distinct from 'admin'
     or (select role from public.profiles where id = memb) is distinct from 'member'
     or exists (select 1 from public.profiles p where p.id = dz and (p.status <> 'pending' or btrim(coalesce(p.full_name, '')) <> ''))
     or exists (select 1 from public.women_members w where w.id = dz or w.linked_user_id = dz) then
    raise exception 'TEST_RESULT: PRECONDITION_CHANGED — live data moved; update the people in this test';
  end if;

  perform set_config('request.jwt.claims', '', true);
  update public.app_settings set allow_new_registrations = true, approvals_workflow = false;
  -- المفتاحان مطفآن افتراضياً — يُشغَّلان للتجربة؛ وحدّ التعديل أعلى (إرسالات كثيرة لبنت واحدة)
  update public.app_config set value = 'true'::jsonb where key in ('daughter_family_enabled', 'daughter_family_other_marriages_enabled');
  update public.app_config set value = '50'::jsonb where key = 'daughter_family_max_edits';
  update public.profiles set role = 'monitor' where id = moni;
  hus_full := (select btrim(full_name) from public.profiles where id = hus);
  insert into public.profiles (id, first_name, full_name, father_id, gender, status, role, sort_order, is_deceased) values
    (ma,  'ماجد', 'ماجد ' || hus_full, hus, 'male', 'active', 'member', 991, false),
    (mb,  'نايف', 'نايف ' || hus_full, hus, 'male', 'active', 'member', 992, true),
    (mc,  'راشد', 'راشد ' || hus_full, hus, 'male', 'active', 'member', 993, false),
    (mdd, 'فهد',  'فهد '  || hus_full, hus, 'male', 'active', 'member', 994, false),
    (mf,  'بدر',  'بدر '  || hus_full, hus, 'male', 'active', 'member', 995, false),
    (mh,  'سعود', 'سعود ' || hus_full, hus, 'male', 'active', 'member', 996, false),
    (mg,  'خالد', 'خالد ' || hus_full, hus, 'male', 'active', 'member', 997, false);

  update public.profiles set gender = 'female', full_name = her, first_name = 'ريم', birth_date = '2000-01-01' where id = dz;
  insert into public.admin_requests (member_id, requester_id, request_type, status, details)
  values (dz, dz, 'link_request', 'pending', 'طلب|father_id:' || eyad || '|father_pick:auto|family_signup:1')
  returning id into rf;
  g := pg_temp.t_call(c_own, format('select public.link_woman_account(%L, null, %L, %L)::text', rf, eyad, 'ريم'));
  perform set_config('request.jwt.claims', '', true);
  if g is distinct from dz::text then
    raise exception 'TEST_RESULT: SETUP link → %', g;
  end if;
  if exists (select 1 from unnest(array[ma, mb, mc, mdd, mf, mh, mg]) m(id)
              where not private.is_tree_man(m.id) or m.id = any (private.daughter_family_kin(dz))) then
    raise exception 'TEST_RESULT: SETUP temporary men are not tree men outside her kin';
  end if;
  staff := (select count(*) from public.profiles where role in ('owner', 'admin', 'monitor') and status = 'active' and id <> dz);
  her_now := (select btrim(full_name) from public.profiles where id = dz);   -- الربط يكمل اسمها من أبيها

  -- ═══ D1) زوج من العائلة، حيّ في الشجرة، «متوفى» في مسودتها ═══
  g := pg_temp.t_submit(c_dz, pg_temp.t_draft(jsonb_build_object('source', 'family', 'man_id', ma, 'deceased', true)));
  rid := private.df_uuid(g);
  perform pg_temp.t_is('D1 submit → family request', (rid is not null)::text || '|' || g, 'true|' || g);
  select id into rep from public.admin_requests where request_type = 'deceased_report' and member_id = ma and status = 'pending';
  perform pg_temp.t_is('D1a exactly one pending deceased_report: member = him, requester = her, formal details; his is_deceased still false',
    (select count(*) || '|' || string_agg(requester_id::text, ',') || '|' || string_agg(details, ',')
       from public.admin_requests where request_type = 'deceased_report' and member_id = ma and status = 'pending')
    || '|' || (select is_deceased::text from public.profiles where id = ma),
    '1|' || dz || '|طلب تأكيد وفاة — من «بيانات الأسرة»: ماجد ' || hus_full || '، زوج ' || her_now || '|false');
  perform pg_temp.t_is('D1b flag app.daughter_family_death_rpc cleared after the function',
    coalesce(current_setting('app.daughter_family_death_rpc', true), ''), '');
  select details::jsonb into j from public.admin_requests where id = rid;
  perform pg_temp.t_is('D1c family request unchanged: m1 deceased + reported_deceased chip',
    (select (e ->> 'deceased') || '|' || coalesce(e ->> 'reported_deceased', 'missing')
       from jsonb_array_elements(j -> 'items') e where e ->> 'key' = 'm1'), 'true|true');
  perform pg_temp.t_is('D1d path off: one notice per active owner/admin/monitor (not her, not him), kind deceased_report',
    (select count(*) || '|' || count(distinct target_member_id) || '|' || min(kind) || '|' || min(request_type) || '|'
            || min(subject_member_id::text) || '|' || min(title) || '|' || min(body)
       from public.notifications where request_id = rep),
    staff || '|' || staff || '|deceased_report|deceased_report|' || ma || '|طلب تأكيد وفاة|'
    || her_now || ' تطلب تأكيد وفاة زوجها ماجد ' || hus_full || ' — من «بيانات الأسرة»');
  perform pg_temp.t_is('D1e path off: no stage',
    (select (stage is null)::text from public.admin_requests where id = rep), 'true');

  -- ═══ D2) الإرسال ثانية والتعديل لا يكرّران ═══
  g := pg_temp.t_submit(c_dz, pg_temp.t_draft(jsonb_build_object('source', 'family', 'man_id', ma, 'deceased', true)));
  perform pg_temp.t_is('D2 resubmit → same family request, still one report, no new notice',
    g || '|' || pg_temp.t_reports(ma) || '|' || (select count(*) from public.notifications where request_id = rep),
    rid || '|1|' || staff);
  g := pg_temp.t_submit(c_dz, pg_temp.t_draft(jsonb_build_object('source', 'family', 'man_id', ma, 'deceased', true, 'visible', false)));
  perform pg_temp.t_is('D2b edit (visible off) → still one report about him, one from her in total',
    g || '|' || pg_temp.t_reports(ma) || '|'
    || (select count(*) from public.admin_requests where request_type = 'deceased_report' and requester_id = dz),
    rid || '|1|1');

  -- ═══ D3) «على قيد الحياة» أو بلا اختيار ═══
  g := pg_temp.t_submit(c_dz, pg_temp.t_draft(jsonb_build_object('source', 'family', 'man_id', mdd, 'deceased', false)));
  perform pg_temp.t_is('D3 «على قيد الحياة» (tree: alive) → no report', g || '|' || pg_temp.t_reports(mdd), rid || '|0');
  g := pg_temp.t_submit(c_dz, pg_temp.t_draft(jsonb_build_object('source', 'family', 'man_id', mdd)));
  perform pg_temp.t_is('D3b no choice (tree value) → no report', g || '|' || pg_temp.t_reports(mdd), rid || '|0');
  perform pg_temp.t_is('D14 ma is no longer «متوفى» in her request → her pending report about him is withdrawn',
    pg_temp.t_reports(ma), '0');

  -- ═══ D4) متوفى في الشجرة ═══
  g := pg_temp.t_submit(c_dz, pg_temp.t_draft(jsonb_build_object('source', 'family', 'man_id', mb, 'deceased', true)));
  perform pg_temp.t_is('D4 already deceased in the tree + «متوفى» → no report',
    g || '|' || (select count(*) from public.admin_requests where request_type = 'deceased_report' and member_id = mb), rid || '|0');
  g := pg_temp.t_submit(c_dz, pg_temp.t_draft(jsonb_build_object('source', 'family', 'man_id', mb, 'deceased', false)));
  select details::jsonb into j from public.admin_requests where id = rid;
  perform pg_temp.t_is('D4b «على قيد الحياة» while the tree says deceased → nothing (chip only), tree unchanged',
    g || '|' || (select count(*) from public.admin_requests where request_type = 'deceased_report' and member_id = mb) || '|'
    || (select coalesce(e ->> 'reported_deceased', 'missing') from jsonb_array_elements(j -> 'items') e where e ->> 'key' = 'm1')
    || '|' || (select is_deceased::text from public.profiles where id = mb),
    rid || '|0|false|true');

  -- ═══ D5) زوج من خارج العائلة ═══
  n := (select count(*) from public.admin_requests where request_type = 'deceased_report');
  g := pg_temp.t_submit(c_dz, pg_temp.t_draft(jsonb_build_object('source', 'outside', 'name', 'سالم ناصر العلي', 'deceased', true)));
  perform pg_temp.t_is('D5 husband from outside the family «متوفى» → no report at all',
    g || '|' || ((select count(*) from public.admin_requests where request_type = 'deceased_report') - n), rid || '|0');

  -- ═══ D6) بلاغ معلّق عنه من غيرها ═══
  insert into public.admin_requests (member_id, requester_id, request_type, status, details)
  values (mc, memb, 'deceased_report', 'pending', 'طلب تأكيد وفاة بتاريخ: غير محدد');
  g := pg_temp.t_submit(c_dz, pg_temp.t_draft(jsonb_build_object('source', 'family', 'man_id', mc, 'deceased', true)));
  perform pg_temp.t_is('D6 a pending report about him from someone else → none added',
    g || '|' || pg_temp.t_reports(mc) || '|'
    || (select string_agg(requester_id::text, ',') from public.admin_requests
         where request_type = 'deceased_report' and member_id = mc and status = 'pending'),
    rid || '|1|' || memb);

  -- ═══ D7) مسار الموافقات مفعّل: المسار يُشعر، والدالة لا تُشعر ثانية ═══
  update public.app_settings set approvals_workflow = true;
  g := pg_temp.t_submit(c_dz, pg_temp.t_draft(jsonb_build_object('source', 'family', 'man_id', mf, 'deceased', true)));
  select id into rep from public.admin_requests where request_type = 'deceased_report' and member_id = mf and status = 'pending';
  perform pg_temp.t_is('D7 path on: one report, urgent, in the path; path notice only (no deceased_report notice from the function)',
    g || '|' || pg_temp.t_reports(mf) || '|'
    || coalesce((select priority || '|' || (stage is not null)::text from public.admin_requests where id = rep), 'null') || '|'
    || (select count(*) from public.notifications where request_id = rep and kind = 'deceased_report') || '|'
    || ((select count(*) from public.notifications where details ->> 'request_id' = rep::text) > 0)::text,
    rid || '|1|urgent|true|0|true');
  perform set_config('request.jwt.claims', '', true);
  update public.app_settings set approvals_workflow = false;

  -- ═══ D8) «زواج آخر» من العائلة ═══
  g := pg_temp.t_submit(c_dz, jsonb_build_object('v', 1, 'marital', 'married', 'marriages', jsonb_build_array(
         jsonb_build_object('key', 'm1', 'source', 'outside', 'name', 'سالم ناصر العلي'),
         jsonb_build_object('key', 'm2', 'source', 'family', 'man_id', mh, 'deceased', true))));
  perform pg_temp.t_is('D8 «زواج آخر» from the family «متوفى» → one report about him from her',
    g || '|' || pg_temp.t_reports(mh) || '|'
    || coalesce((select string_agg(requester_id::text, ',') from public.admin_requests
                  where request_type = 'deceased_report' and member_id = mh and status = 'pending'), 'null'),
    rid || '|1|' || dz);

  -- ═══ D9) زوجها المسجّل ═══
  perform private.ensure_men_mirror_node(mg);
  update public.women_members set husband_id = mg where id = dz;
  g := pg_temp.t_submit(c_dz, jsonb_build_object('v', 1,
         'mother', jsonb_build_object('source', 'outside', 'name', 'هند سالم العلي'),
         'marital', 'married', 'marriages', jsonb_build_array(
           jsonb_build_object('key', 'm1', 'source', 'registered', 'man_id', mg, 'deceased', true))));
  perform pg_temp.t_is('D9 her registered husband «متوفى» in the draft → no report (not a family item)',
    g || '|' || pg_temp.t_reports(mg), rid || '|0');

  -- ═══ D15) بلاغها عنه رُفض من قبل ← لا بلاغ جديد مع التعديل ═══
  insert into public.admin_requests (member_id, requester_id, request_type, status, details)
  values (mdd, dz, 'deceased_report', 'pending', 'طلب تأكيد وفاة — من «بيانات الأسرة»: فهد') returning id into rep;
  update public.admin_requests set status = 'rejected' where id = rep;
  g := pg_temp.t_submit(c_dz, pg_temp.t_draft(jsonb_build_object('source', 'family', 'man_id', mdd, 'deceased', true)));
  perform pg_temp.t_is('D15 her earlier report about him was rejected → no new report on the next submit',
    g || '|' || pg_temp.t_reports(mdd), rid || '|0');

  -- ═══ D16) حدّ الطلبات: البلاغ يُتخطّى، والإرسال ينجح، والعلامة فارغة ═══
  insert into public.admin_request_events (request_type, action, actor_id, actor_role, at)
  select 'deceased_report', 'sent', dz, 'member', clock_timestamp() from generate_series(1, 5);
  g := pg_temp.t_submit(c_dz, pg_temp.t_draft(jsonb_build_object('source', 'family', 'man_id', ma, 'deceased', true)));
  perform pg_temp.t_is('D16 rate limit reached → submit still succeeds, no report, flag cleared',
    g || '|' || pg_temp.t_reports(ma) || '|' || coalesce(current_setting('app.daughter_family_death_rpc', true), ''),
    rid || '|0|');

  -- ═══ D10–D13) الحارس والصلاحيات والمجموع ═══
  perform pg_temp.t_is('D10 a member inserting deceased_report directly is still refused (guard unchanged for the apps)',
    pg_temp.t_call(c_mem, format('insert into public.admin_requests (member_id, requester_id, request_type, status, details) '
                                 || 'values (%L, %L, ''deceased_report'', ''pending'', ''x'') returning id', ma, memb)),
    'ERR:admin_request_type_not_allowed');
  perform set_config('request.jwt.claims', '', true);
  perform pg_temp.t_is('D11 helper is server-only; submit still not for anon',
    (has_function_privilege('authenticated', 'private.daughter_family_death_reports(uuid)', 'execute')
     or has_function_privilege('anon', 'private.daughter_family_death_reports(uuid)', 'execute')
     or has_function_privilege('authenticated', 'private.patch_pairs_20261202140000()', 'execute')
     or has_function_privilege('anon', 'public.submit_daughter_family()', 'execute'))::text, 'false');
  perform pg_temp.t_is('D12 helper on a non-family request / unknown id → 0',
    private.daughter_family_death_reports(rf) || '|' || private.daughter_family_death_reports(gen_random_uuid()), '0|0');
  perform pg_temp.t_is('D13 at the end: no pending report from her (each withdrawn when her request changed), nobody marked deceased',
    (select count(*) from public.admin_requests where request_type = 'deceased_report' and requester_id = dz and status = 'pending') || '|'
    || (select count(*) from public.profiles where id in (ma, mc, mdd, mf, mh, mg) and is_deceased), '0|0');

  -- ═══ A) «زواج آخر» للمالك والمدير وحدهما ═══
  perform private.ensure_men_mirror_node(mdd);
  insert into public.woman_other_marriages (woman_id, husband_id, created_by) values (dz, mdd, owner) returning id into wom;
  for x in select * from (values ('A1 member reads 0 rows', c_mem, '0'), ('A2 monitor reads 0 rows', c_mon, '0'),
                                 ('A3 the woman herself reads 0 rows (admin-only)', c_dz, '0'),
                                 ('A4 owner reads it', c_own, '1'), ('A5 admin reads it', c_adm, '1')) t(tag, c, ex) loop
    perform pg_temp.t_is(x.tag,
      pg_temp.t_call(x.c, format('select count(*)::text from public.woman_other_marriages where id = %L', wom)), x.ex);
  end loop;
  perform set_config('request.jwt.claims', '', true);
  -- السياسة القديمة تُعاد في كتلة معزولة: بصمتها الحيّة، والعضو كان يقرأ الصف (الثغرة)
  begin
    drop policy woman_other_marriages_select on public.woman_other_marriages;
    create policy woman_other_marriages_select on public.woman_other_marriages
      for select to authenticated
      using (exists (select 1 from public.women_members w where w.id = woman_id)
             and exists (select 1 from public.women_members h where h.id = husband_id));
    a0 := pg_temp.t_call(c_mem, format('select count(*)::text from public.woman_other_marriages where id = %L', wom));
    perform set_config('request.jwt.claims', '', true);
    perform set_config('search_path', '', true);
    pol_live := (select md5(pg_catalog.pg_get_expr(p.polqual, p.polrelid)) from pg_catalog.pg_policy p
                  where p.polrelid = 'public.woman_other_marriages'::regclass and p.polname = 'woman_other_marriages_select');
    raise exception 'iso' using errcode = 'P0098';
  exception when sqlstate 'P0098' then
    null;
  end;
  -- للعلم: بالسياسة القديمة يقرأ العضو الصفّ متى رأى العقدتين (هنا قد لا يراهما فيكون 0)
  insert into _md (line) values ('INFO A0 old policy, member read count = ' || coalesce(a0, 'null'));
  begin
    perform set_config('search_path', '', true);
    pol_after := (select md5(pg_catalog.pg_get_expr(p.polqual, p.polrelid)) from pg_catalog.pg_policy p
                   where p.polrelid = 'public.woman_other_marriages'::regclass and p.polname = 'woman_other_marriages_select');
    raise exception 'iso' using errcode = 'P0098';
  exception when sqlstate 'P0098' then
    null;
  end;

  -- ═══ W) «الأب / الأم» ═══
  for x in select * from private.patch_pairs_20261202140000() order by ord loop
    src := pg_get_functiondef(x.fn);
    n_o := (length(src) - length(replace(src, x.old_text, ''))) / length(x.old_text);
    n_n := (length(src) - length(replace(src, x.new_text, ''))) / length(x.new_text);
    perform pg_temp.t_is('W1.' || x.ord || ' ' || x.fn::text || ' applied',
      'old=' || n_o || ' new=' || n_n,
      case when position(x.old_text in x.new_text) > 0 then 'old=1 new=1'   -- مرساة داخل رقعتها
           else 'old=0 new=' || x.times end);
  end loop;
  for x in select distinct p.fn from private.patch_pairs_20261202140000() p where p.ord >= 3 loop
    src := pg_get_functiondef(x.fn);
    fbody := substr(src, position('$function$' in src));
    select count(*) into n from regexp_matches(fbody, '''([^'']*)''', 'g') m where m[1] like '%لوالد%';
    perform pg_temp.t_is('W2 ' || x.fn::text || ' no «الوالد/الوالدة» literal', n::text, '0');
  end loop;
  perform pg_temp.t_is('W3 set_mother_visibility without a mother → «الأم غير مسجّلة في الشجرة»',
    pg_temp.t_msg(c_dz, 'select public.set_mother_visibility(null, null)::text'), 'الأم غير مسجّلة في الشجرة');
  perform set_config('request.jwt.claims', '', true);
  -- W4) إعادة حلقة الترحيل نفسها لا تغيّر شيئاً
  select string_agg(md5(pg_get_functiondef(s.fn)), ',' order by s.fn::text) into md_before
    from (select distinct p.fn from private.patch_pairs_20261202140000() p) s;
  for f in select distinct t.fn from private.patch_pairs_20261202140000() t loop
    src := pg_get_functiondef(f);
    outx := src;
    for x in select * from private.patch_pairs_20261202140000() t where t.fn = f order by t.ord loop
      n_n := (length(outx) - length(replace(outx, x.new_text, ''))) / length(x.new_text);
      continue when n_n = x.times;
      n_o := (length(outx) - length(replace(outx, x.old_text, ''))) / length(x.old_text);
      if n_n <> 0 or n_o <> x.times then
        raise exception 'TEST_RESULT: W4 re-run would fail on % pair %', f, x.ord;
      end if;
      outx := replace(outx, x.old_text, x.new_text);
    end loop;
    if outx <> src then
      execute outx;
    end if;
  end loop;
  select string_agg(md5(pg_get_functiondef(s.fn)), ',' order by s.fn::text) into md_after
    from (select distinct p.fn from private.patch_pairs_20261202140000() p) s;
  perform pg_temp.t_is('W4 re-running the migration loop is a no-op', md_after, md_before);
  -- W5) الحيّ كله: لا «الوالد/الوالدة» (ومعها للوالد/والوالد) في نصّ أي دالة في public/private (خارج التعليقات ودوال الأزواج)
  select coalesce(string_agg(distinct p.oid::regprocedure::text || ' «' || m[1] || '»', ' | '), 'none') into g
    from pg_catalog.pg_proc p
    join pg_catalog.pg_namespace s on s.oid = p.pronamespace
    cross join lateral regexp_matches(regexp_replace(p.prosrc, '--[^\n]*', '', 'g'), '''([^'']*)''', 'g') m
   where s.nspname in ('public', 'private') and p.proname not in ('signup_wording_pairs', 'patch_pairs_20261202140000')
     and m[1] like '%لوالد%';
  perform pg_temp.t_is('W5 live scan: no «الوالد/الوالدة» literal left in any public/private function', g, 'none');
  -- للعلم (ليس فحصاً): «والد…» بصيغ أخرى (مثل «والدتك» في ask_complete_name)
  select coalesce(string_agg(distinct p.oid::regprocedure::text || ' «' || m[1] || '»', ' | '), 'none') into info
    from pg_catalog.pg_proc p
    join pg_catalog.pg_namespace s on s.oid = p.pronamespace
    cross join lateral regexp_matches(regexp_replace(p.prosrc, '--[^\n]*', '', 'g'), '''([^'']*)''', 'g') m
   where s.nspname in ('public', 'private') and p.proname not in ('signup_wording_pairs', 'patch_pairs_20261202140000')
     and m[1] like '%والد%' and m[1] not like '%لوالد%';
  insert into _md (line) values ('INFO other «والد…» literals (not changed): ' || info);

  -- ═══ R) البصمات، والتراجع يعيد النصّ الحيّ حرفياً (يُجرَّب في كتلة معزولة) ═══
  for f in select distinct p.fn from private.patch_pairs_20261202140000() p loop
    src := pg_get_functiondef(f);
    outx := src;
    for x in select * from private.patch_pairs_20261202140000() p where p.fn = f order by p.ord loop
      outx := replace(outx, x.new_text, x.old_text);
    end loop;
    insert into _md (line) values
      (case regexp_replace(f::text, '^public\.', '') when 'submit_daughter_family()' then '__MD5_SUBMIT_AFTER__'
                    when 'guard_admin_request_insert()' then '__MD5_GUARD_AFTER__'
                    when 'set_mother_visibility(boolean,boolean)' then '__MD5_MOTHER_VIS_AFTER__'
                    when 'add_daughter_and_link_spouse(uuid,uuid,text)' then '__MD5_ADD_DAUGHTER_AFTER__'
                    else f::text || ' AFTER' end || ' = ' || md5(src)),
      (case regexp_replace(f::text, '^public\.', '') when 'submit_daughter_family()' then '__MD5_SUBMIT_LIVE__'
                    when 'guard_admin_request_insert()' then '__MD5_GUARD_LIVE__'
                    when 'set_mother_visibility(boolean,boolean)' then '__MD5_MOTHER_VIS_LIVE__'
                    when 'add_daughter_and_link_spouse(uuid,uuid,text)' then 'add_daughter_and_link_spouse LIVE (rollback has it)'
                    else f::text || ' LIVE' end || ' = ' || md5(outx));
    g := null;
    begin
      execute outx;
      ok := md5(pg_get_functiondef(f)) = md5(outx)
            and position('20261202140000' in pg_get_functiondef(f)) = 0;
      raise exception 'iso' using errcode = 'P0098';
    exception when sqlstate 'P0098' then
      null;
    when others then
      ok := false;
      g := sqlerrm;
    end;
    perform pg_temp.t_is('R1 ' || f::text || ': reverse executes to exactly the reversed text, no trace left',
      ok::text || coalesce(' ' || g, ''), 'true');
    if regexp_replace(f::text, '^public\.', '') = 'add_daughter_and_link_spouse(uuid,uuid,text)' then
      perform pg_temp.t_is('R2 add_daughter_and_link_spouse reverse = the md5 after 20261202130000 (bd0448b6…)', md5(outx), adsp_live);
    end if;
  end loop;
  insert into _md (line) values ('__MD5_WOM_POLICY_AFTER__ = ' || coalesce(pol_after, 'null')),
                                ('__MD5_WOM_POLICY_LIVE__ = ' || coalesce(pol_live, 'null'));
end
$test$;

do $done$
declare p int; f int; o text; m text;
begin
  select count(*) filter (where ok), count(*) filter (where not ok),
         string_agg(tag || ' ' || case when ok then '✓' else '✗(' || coalesce(got, 'null') || ')' end, E'\n' order by n)
    into p, f, o from _r;
  select string_agg(line, E'\n' order by n) into m from _md;
  raise exception 'TEST_RESULT: pass=% fail=% %', p, f, E'\n' || o || E'\nPLACEHOLDERS\n' || m;
end
$done$;
