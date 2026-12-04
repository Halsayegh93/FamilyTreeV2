-- تجربة 20261202100000_signup_lookup_hardening على الحي داخل دفعة تُلغى بالكامل.
-- التشغيل: نصّ الترحيل ثم هذا الملف في دفعة execute_sql واحدة؛ آخر سطر يرمي TEST_RESULT: pass=… fail=… فيُلغى كل شي.
-- بعدها: لا signup_father_lookup ولا private.signup_lookups، ومفاتيح signup_lookup_* غائبة، وبصمة search_members_by_name
-- = c335ff4b070cdcc94fd104348205379c وguard_admin_request_insert = 1bb65967c8ee5b85dfb2dc2d37a10902.
-- الأشخاص (حقيقيون، كل شي يُلغى): إياد 6ea5f129 (رجل شجرة member/pending بلا دخول) · الجذر 69f6bad3 · ملفات تسجيل مبدئية
-- بدخول وبلا اسم: 969112f1 (reg)، 9b8d56cc (reg2 — يصير «متقدّماً» باسم مطابق)، 666ebdd4 (reg3 — أنثى)، 855303c5 (reg4)،
-- 9aad6c55 (reg5) · عضو مفعّل eae3cbd6 · المالك 88d7b2f2 · مدير ba6f9d4f · 9e106a9c يصير مراقباً و878d00f8 مشرفاً مؤقتاً.

create temp table _r (n serial, tag text, ok boolean, got text) on commit drop;

create function pg_temp.t_is(p_tag text, p_got text, p_expect text) returns void language sql as $f$
  insert into _r (tag, ok, got) values (p_tag, p_got is not distinct from p_expect, p_got);
$f$;

create function pg_temp.t_call(p_claims text, p_sql text) returns text language plpgsql as $f$
declare r text; h text; m text;
begin
  perform set_config('request.jwt.claims', p_claims, true);
  begin
    if p_claims <> '' then set local role authenticated; end if;
    execute p_sql into r;
    reset role;
    return coalesce(r, '<null>');
  exception when others then
    get stacked diagnostics h = pg_exception_hint, m = message_text;
    return 'ERR:' || coalesce(nullif(h, ''), m);
  end;
end
$f$;

create function pg_temp.t_claims(p_id text, p_phone text default '96550000001', p_email text default null) returns text
language sql as $f$
  select json_build_object('sub', p_id, 'role', 'authenticated', 'phone', coalesce(p_phone, ''), 'email', p_email,
                           'app_metadata', json_build_object('profile_id', p_id))::text;
$f$;

do $test$
declare
  eyad  constant uuid := '6ea5f129-03c1-4171-8430-87d708f6cd9c';
  root  constant uuid := '69f6bad3-572f-4fb3-99cd-483e4ca04713';
  reg   constant uuid := '969112f1-0b99-4efc-9ffa-04281fe3b101';
  reg2  constant uuid := '9b8d56cc-263d-4d9f-849e-3650fc9848cc';
  reg3  constant uuid := '666ebdd4-6d41-45d8-9218-9f35c8db30c8';
  reg4  constant uuid := '855303c5-e54c-4951-a6e8-fce534054c3e';
  reg5  constant uuid := '9aad6c55-47c4-4f97-8997-db480c0cdd62';
  memb  constant uuid := 'eae3cbd6-3c35-4e61-ab18-929c70394a4d';
  owner constant uuid := '88d7b2f2-aca2-4705-952e-b863def266f8';
  admin constant uuid := 'ba6f9d4f-1395-4164-b4ee-65b38b3ae246';
  moni  constant uuid := '9e106a9c-2ed8-4a93-91b4-7ec1581b6272';
  supv  constant uuid := '878d00f8-0ce1-4e2b-b1df-75e0a14aaa4d';
  eyad_full constant text := 'اياد عبدالحميد حسن موسى محمدعلي حسن المحمدعلي';
  c_reg  text := pg_temp.t_claims(reg::text);
  c_reg3 text := pg_temp.t_claims(reg3::text);
  c_reg4 text := pg_temp.t_claims(reg4::text);
  c_mail text := pg_temp.t_claims(reg5::text, '', 'x@example.com');
  c_none text := pg_temp.t_claims('00000000-0000-4000-8000-0000000000ab');
  c_memb text := pg_temp.t_claims(memb::text);
  m1 uuid := gen_random_uuid(); m2 uuid := gen_random_uuid(); m3 uuid := gen_random_uuid(); m4 uuid := gen_random_uuid();
  hid uuid := gen_random_uuid(); fem uuid := gen_random_uuid(); hamza uuid := gen_random_uuid();
  g text; q text; n int; n0 int; v text; rid uuid; snap record; x record;
begin
  -- ═══ P) الحالة المتوقعة ═══
  if (select full_name from public.profiles where id = eyad) is distinct from eyad_full
     or public.profile_has_login(eyad)
     or exists (select 1 from public.profiles p where p.id in (reg, reg2, reg3, reg4, reg5)
                 and (p.status <> 'pending' or btrim(coalesce(p.full_name, '')) <> '' or not public.profile_has_login(p.id)))
     or (select count(*) from public.profiles where id in (reg, reg2, reg3, reg4, reg5)) <> 5
     or exists (select 1 from public.profiles p where p.full_name like 'ظافر ضرغام طلال%' or p.full_name like 'حمز_ سالم مرزوق%')
     or (select role from public.profiles where id = moni) <> 'admin' or (select role from public.profiles where id = supv) <> 'admin' then
    raise exception 'TEST_RESULT: PRECONDITION_CHANGED — live data moved; update the people in this test';
  end if;

  -- الإعداد (صيانة بلا مستخدم)
  perform set_config('request.jwt.claims', '', true);
  update public.app_settings set allow_new_registrations = true;
  update public.profiles set role = 'monitor' where id = moni;
  update public.profiles set role = 'supervisor' where id = supv;
  update public.profiles set gender = 'male' where id = reg;
  update public.profiles set gender = 'female' where id in (reg3, reg4, reg5);
  update public.profiles set full_name = 'ظافر ضرغام طلال حسن المحمدعلي', first_name = 'ظافر', father_id = root, gender = 'male'
   where id = reg2;                                                        -- متقدّم معلّق بدخول واسم مطابق
  insert into public.profiles (id, first_name, full_name, father_id, gender, status, role, sort_order)
  values (m1, 'ظافر', 'ظافر ضرغام طلال موسى المحمدعلي', root, 'male', 'active', 'member', 901),
         (m2, 'ظافر', 'ظافر ضرغام طلال علي المحمدعلي', root, 'male', 'pending', 'member', 902),   -- رجل شجرة بلا دخول
         (m3, 'ظافر', 'ظافر ضرغام طلال جعفر المحمدعلي', root, 'male', 'active', 'member', 903),
         (hamza, 'حمزة', 'حمزة سالم مرزوق المحمدعلي', root, 'male', 'active', 'member', 905);
  insert into public.profiles (id, first_name, full_name, father_id, gender, status, role, is_hidden_from_tree, sort_order)
  values (hid, 'ظافر', 'ظافر ضرغام طلال مخفي المحمدعلي', root, 'male', 'active', 'member', true, 906);
  insert into public.profiles (id, first_name, full_name, gender, status, role)
  values (fem, 'ظافر', 'ظافر ضرغام طلال', 'female', 'active', 'member');

  -- ═══ T) is_tree_man ═══
  perform pg_temp.t_is('T1 is_tree_man(eyad member/pending no login)', private.is_tree_man(eyad)::text, 'true');
  perform pg_temp.t_is('T2 is_tree_man(root)', private.is_tree_man(root)::text, 'true');
  perform pg_temp.t_is('T3 is_tree_man(applicant pending+login)', private.is_tree_man(reg2)::text, 'false');
  perform pg_temp.t_is('T4 is_tree_man(stub without name)', private.is_tree_man(reg4)::text, 'false');
  perform pg_temp.t_is('T5 is_tree_man(hidden)', private.is_tree_man(hid)::text, 'false');
  perform pg_temp.t_is('T6 is_tree_man(female)', private.is_tree_man(fem)::text, 'false');

  -- ═══ W) الكلمات (متجهات father_query في tests/daughter-onboarding/vectors.json) ═══
  for x in select * from (values
      ('W1', 'auto',   'فاطمة اياد عبدالحميد حسن',          '{اياد,عبدالحميد,حسن}'),
      ('W2', 'auto',   'فاطمة اياد عبد الحميد حسن',         '{اياد,عبدالحميد,حسن}'),
      ('W3', 'auto',   'مريم ا ب ت',                         null),
      ('W4', 'auto',   'فاطمة اياد عبدالحميد المحمدعلي',    null),
      ('W5', 'auto',   'فاطمة اياد عبدالحميد حسن موسى',     '{اياد,عبدالحميد,حسن}'),
      ('W6', 'auto',   'فاطمة اياد',                         null),
      ('W7', 'search', 'إياد عبد الحميد حسن',                '{اياد,عبدالحميد,حسن}'),
      ('W8', 'search', 'اياد عبدالحميد حس',                 '{اياد,عبدالحميد,حس}'),
      ('W9', 'search', 'اياد عبدالحميد',                    null),
      ('W10', 'search', 'اياد عبدالحميد المحمدعلي',         null),
      ('W11', 'search', 'اياد ع حسن',                        null),
      ('W12', 'search', '  ',                                null),
      ('W13', 'search', 'حمزة سالم مرزوق',                   '{حمزه,سالم,مرزوق}')
    ) t(tag, md, txt, expect) loop
    perform pg_temp.t_is(x.tag || ' words(' || x.md || ', ' || x.txt || ')',
                         private.signup_query_words(x.md, x.txt)::text, x.expect);
  end loop;

  -- ═══ L) signup_father_lookup بجلسة المسجّلة (reg) ═══
  q := 'select public.signup_father_lookup(%L, %L)::text';
  g := pg_temp.t_call(c_reg, format(q, 'auto', 'فاطمة اياد عبدالحميد حسن'));
  perform pg_temp.t_is('L1 auto → eyad only, keys id/full_name', g,
    jsonb_build_object('status', 'ok', 'results', jsonb_build_array(jsonb_build_object('id', eyad, 'full_name', eyad_full)))::text);
  perform pg_temp.t_is('L2 «اياد عبدالحميد حس» (part of a word) → none',
    pg_temp.t_call(c_reg, format(q, 'search', 'اياد عبدالحميد حس')), '{"status": "ok", "results": []}');
  perform pg_temp.t_is('L3 «اياد عبد الحميد حسن» = عبدالحميد',
    (pg_temp.t_call(c_reg, format(q, 'search', 'اياد عبد الحميد حسن'))::jsonb #>> '{results,0,id}'), eyad::text);
  perform pg_temp.t_is('L4 ة/ه «حمزه سالم مرزوق»',
    (pg_temp.t_call(c_reg, format(q, 'search', 'حمزه سالم مرزوق'))::jsonb #>> '{results,0,id}'), hamza::text);
  g := pg_temp.t_call(c_reg, format(q, 'search', 'ظافر ضرغام طلال'));
  perform pg_temp.t_is('L5 three shown (no hidden/female/applicant; pending tree man shown)',
    (select string_agg(e->>'id', ',' order by e->>'id') from jsonb_array_elements(g::jsonb->'results') e),
    (select string_agg(i::text, ',' order by i::text) from unnest(array[m1, m2, m3]) i));
  perform set_config('request.jwt.claims', '', true);
  insert into public.profiles (id, first_name, full_name, father_id, gender, status, role, sort_order)
  values (m4, 'ظافر', 'ظافر ضرغام طلال كاظم المحمدعلي', root, 'male', 'active', 'member', 904);
  perform pg_temp.t_is('L6 four → too_many without names',
    pg_temp.t_call(c_reg, format(q, 'search', 'ظافر ضرغام طلال')), '{"status": "too_many", "results": []}');
  g := pg_temp.t_call(c_reg, format(q, 'search', 'حسن موسى محمدعلي'));
  perform pg_temp.t_is('L7 word by word from the start only (eyad not matched mid-chain)',
    (g::jsonb->'results' @> jsonb_build_array(jsonb_build_object('id', eyad)))::text, 'false');
  perform set_config('request.jwt.claims', '', true);
  select count(*) into n0 from private.signup_lookups where auth_id = reg;
  perform pg_temp.t_is('L8 short «مريم ا ب ت»', pg_temp.t_call(c_reg, format(q, 'auto', 'مريم ا ب ت')), '{"status": "short_query", "results": []}');
  perform pg_temp.t_is('L9 short family name', pg_temp.t_call(c_reg, format(q, 'search', 'اياد عبدالحميد المحمدعلي')), '{"status": "short_query", "results": []}');
  perform set_config('request.jwt.claims', '', true);
  perform pg_temp.t_is('L10 short not counted; 7 calls counted', (select count(*) from private.signup_lookups where auth_id = reg)::text,
                       n0::text || '');
  perform pg_temp.t_is('L10b counted so far', n0::text, '7');
  perform pg_temp.t_is('L11 bad_mode', pg_temp.t_call(c_reg, format(q, 'x', 'اياد عبدالحميد حسن')), 'ERR:bad_mode');
  perform pg_temp.t_is('L12 email account → not_allowed', pg_temp.t_call(c_mail, format(q, 'search', 'اياد عبدالحميد حسن')), 'ERR:not_allowed');
  perform pg_temp.t_is('L13 no profile → not_allowed', pg_temp.t_call(c_none, format(q, 'search', 'اياد عبدالحميد حسن')), 'ERR:not_allowed');
  perform pg_temp.t_is('L14 active member → not_allowed', pg_temp.t_call(c_memb, format(q, 'search', 'اياد عبدالحميد حسن')), 'ERR:not_allowed');

  -- ═══ S) search_members_by_name ═══
  perform set_config('request.jwt.claims', '', true);
  select * into snap from private.migration_snapshots where name = '20261202100000:public.search_members_by_name(text)';
  perform pg_temp.t_is('S1 snapshot fingerprint = live before migration',
    (snap.fingerprint = 'c335ff4b070cdcc94fd104348205379c' and md5(snap.body) = snap.fingerprint)::text, 'true');
  perform pg_temp.t_is('S2 new function plpgsql + volatile',
    (select l.lanname || '/' || p.provolatile::text from pg_proc p join pg_language l on l.oid = p.prolang
      where p.oid = 'public.search_members_by_name(text)'::regprocedure), 'plpgsql/v');
  perform pg_temp.t_is('S2b signup_father_lookup + gate volatile',
    (select string_agg(provolatile::text, '') from pg_proc
      where oid in ('public.signup_father_lookup(text,text)'::regprocedure, 'private.signup_lookup_gate(text)'::regprocedure)), 'vv');
  execute replace(snap.body, 'public.search_members_by_name(', 'pg_temp.smbn_old(');
  for x in select * from (values ('owner', owner), ('admin', admin), ('monitor', moni), ('supervisor', supv)) t(r, id) loop
    foreach v in array array['عبدالله اياد المحمدعلي', 'اياد عبدالحميد', 'صلاح عبدالحميد حسن', 'ظافر ضرغام طلال'] loop
      perform set_config('request.jwt.claims', pg_temp.t_claims(x.id::text), true);
      perform pg_temp.t_is('S3 ' || x.r || ' «' || v || '» identical to the old query',
        (select coalesce(string_agg(s::text, ';' order by s::text), '') from public.search_members_by_name(v) s),
        (select coalesce(string_agg(s::text, ';' order by s::text), '') from pg_temp.smbn_old(v) s));
    end loop;
  end loop;
  q := 'select coalesce(string_agg(member_id::text || ''/'' || match_score, '',''), ''none'') from public.search_members_by_name(%L)';
  perform pg_temp.t_is('S4 registrant «اياد عبدالحميد حس» → none', pg_temp.t_call(c_reg, format(q, 'اياد عبدالحميد حس')), 'none');
  perform pg_temp.t_is('S5 registrant full name → him, score 3', pg_temp.t_call(c_reg, format(q, 'اياد عبدالحميد حسن موسى')), eyad::text || '/3');
  perform pg_temp.t_is('S6 registrant short → none (not counted)', pg_temp.t_call(c_reg, format(q, 'اياد')), 'none');
  perform pg_temp.t_is('S7 active member → none', pg_temp.t_call(c_memb, format(q, 'اياد عبدالحميد حسن')), 'none');
  perform pg_temp.t_is('S8 email → none', pg_temp.t_call(c_mail, format(q, 'اياد عبدالحميد حسن')), 'none');
  perform pg_temp.t_is('S9 no profile → none', pg_temp.t_call(c_none, format(q, 'اياد عبدالحميد حسن')), 'none');
  perform pg_temp.t_is('S10 registrant ≤3 rows, never hidden/female/applicant',
    pg_temp.t_call(c_reg, format('select count(*) from public.search_members_by_name(%L) s where s.member_id in (%L, %L, %L)',
                                 'ظافر ضرغام طلال', hid, fem, reg2)), '0');
  -- الحدّ: ١٠ في الساعة (L: 7، S: 3) — الحادية عشرة مرفوضة
  perform pg_temp.t_is('R1 11th attempt in the hour → rate_limited',
    pg_temp.t_call(c_reg, 'select public.signup_father_lookup(''search'', ''اياد عبدالحميد حسن'')::text'), 'ERR:rate_limited');
  perform pg_temp.t_is('R1b smbn after the limit → rate_limited',
    pg_temp.t_call(c_reg, format(q, 'اياد عبدالحميد حسن')), 'ERR:rate_limited');
  perform set_config('request.jwt.claims', '', true);
  perform pg_temp.t_is('R2 one row per counted call', (select count(*) from private.signup_lookups where auth_id = reg)::text, '10');
  insert into private.signup_lookups (auth_id, mode, at)
  select gen_random_uuid(), 'auto', clock_timestamp() - interval '5 minutes' from generate_series(1, 300);
  perform pg_temp.t_is('R3 global 300/hour → rate_limited_global',
    pg_temp.t_call(c_reg4, 'select public.signup_father_lookup(''search'', ''اياد عبدالحميد حسن'')::text'), 'ERR:rate_limited_global');
  perform set_config('request.jwt.claims', '', true);
  delete from private.signup_lookups l where l.auth_id <> all (array[reg, reg3, reg4, reg5]);   -- الـ٣٠٠ المصطنعة

  -- ═══ G) حقول الأب (normalize_join_father مباشرة، بجلسة reg3 الأنثى) ═══
  perform set_config('request.jwt.claims', c_reg3, true);
  for x in select * from (values
      ('G1 strict auto: id lower, name from server, before family_signup',
       'طلب انضمام جديد|father_id:' || upper(eyad::text) || '|father_name:زيف|father_pick:auto|family_signup:1|matched_ids:a,b', true,
       'طلب انضمام جديد|father_id:' || eyad::text || '|father_name:' || eyad_full || '|father_pick:auto|family_signup:1|matched_ids:a,b'),
      ('G2 strict missing: tidy + deceased + order',
       'x|family_signup:1|father_missing:  اياد  عبدالحميد حسن |father_deceased:1|father_pick:missing', true,
       'x|father_missing:اياد عبدالحميد حسن|father_deceased:1|father_pick:missing|family_signup:1'),
      ('G3 bad_father applicant', 'x|father_id:' || reg2 || '|father_pick:search|family_signup:1', true, 'ERR:bad_father'),
      ('G3b bad_father stub', 'x|father_id:' || reg4 || '|father_pick:search|family_signup:1', true, 'ERR:bad_father'),
      ('G3c bad_father hidden', 'x|father_id:' || hid || '|father_pick:search|family_signup:1', true, 'ERR:bad_father'),
      ('G3d bad_father female', 'x|father_id:' || fem || '|father_pick:search|family_signup:1', true, 'ERR:bad_father'),
      ('G3e bad_father not uuid', 'x|father_id:abc|father_pick:auto|family_signup:1', true, 'ERR:bad_father'),
      ('G4 id + missing → bad_payload', 'x|father_id:' || eyad || '|father_missing:س ص ع|father_pick:auto|family_signup:1', true, 'ERR:bad_payload'),
      ('G4b unknown pick', 'x|father_id:' || eyad || '|father_pick:xyz|family_signup:1', true, 'ERR:bad_payload'),
      ('G4c deceased with auto', 'x|father_id:' || eyad || '|father_deceased:1|father_pick:auto|family_signup:1', true, 'ERR:bad_payload'),
      ('G4d no family_signup', 'x|father_id:' || eyad || '|father_pick:auto', true, 'ERR:bad_payload'),
      ('G4e outside_family', 'x|father_id:' || eyad || '|father_pick:auto|family_signup:1|outside_family:1', true, 'ERR:bad_payload'),
      ('G4f missing empty', 'x|father_missing: |father_pick:missing|family_signup:1', true, 'ERR:name_required'),
      ('G4g missing too long', 'x|father_missing:' || repeat('ا', 121) || '|father_pick:missing|family_signup:1', true, 'ERR:name_too_long'),
      ('G5 legacy valid (marker): id kept as sent, server name, legacy',
       'طلب ربط|father_id:' || upper(eyad::text) || '|father_name:قديم|family_signup:1|matched_ids:x', false,
       'طلب ربط|father_id:' || upper(eyad::text) || '|father_name:' || eyad_full || '|father_pick:legacy|family_signup:1|matched_ids:x'),
      ('G6 legacy valid (no marker)', 'طلب ربط|father_id:' || eyad || '|father_name:قديم|matched_ids:x', false,
       'طلب ربط|father_id:' || eyad || '|father_name:' || eyad_full || '|father_pick:legacy|matched_ids:x'),
      ('G7 legacy invalid: id kept, name dropped', 'طلب|father_id:' || hid || '|father_name:س|matched_ids:x', false,
       'طلب|father_id:' || hid || '|father_pick:legacy_invalid|matched_ids:x'),
      ('G7b legacy garbage id never rejected', 'طلب|father_id:zz|father_name:س', false, 'طلب|father_id:zz|father_pick:legacy_invalid')
    ) t(tag, d, st, expect) loop
    begin
      g := private.normalize_join_father(x.d, reg3, x.st);
    exception when others then
      get stacked diagnostics v = pg_exception_hint, q = message_text;
      g := 'ERR:' || coalesce(nullif(v, ''), q);
    end;
    perform pg_temp.t_is(x.tag, g, x.expect);
  end loop;
  begin
    g := private.normalize_join_father('x|father_id:' || eyad || '|father_pick:auto|family_signup:1', reg, true);
  exception when others then
    get stacked diagnostics v = pg_exception_hint;
    g := 'ERR:' || v;
  end;
  perform pg_temp.t_is('G8 strict for a male member → bad_payload', g, 'ERR:bad_payload');

  -- الحارس نفسه (إدراج حقيقي)
  q := 'insert into public.admin_requests (member_id, requester_id, request_type, status, details) values (%L, %L, %L, ''pending'', %L) returning details';
  perform pg_temp.t_is('I1 registrant insert strict → normalized by the guard',
    pg_temp.t_call(c_reg3, format(q, reg3, reg3, 'link_request',
      'طلب انضمام جديد|father_id:' || upper(eyad::text) || '|father_name:زيف|father_pick:search|family_signup:1|matched_ids:q')),
    'طلب انضمام جديد|father_id:' || eyad || '|father_name:' || eyad_full || '|father_pick:search|family_signup:1|matched_ids:q');
  perform pg_temp.t_is('I2 registrant insert legacy invalid → accepted',
    pg_temp.t_call(c_reg4, format(q, reg4, reg4, 'link_request', 'طلب|father_id:' || hid || '|father_name:س')),
    'طلب|father_id:' || hid || '|father_pick:legacy_invalid');
  perform pg_temp.t_is('I3 registrant strict bad father → bad_father',
    pg_temp.t_call(c_reg4, format(q, reg4, reg4, 'link_request', 'طلب|father_id:' || reg2 || '|father_pick:auto|family_signup:1')),
    'ERR:bad_father');
  for x in select * from (values ('owner', owner), ('admin', admin), ('supervisor', supv), ('monitor', moni)) t(r, id) loop
    perform pg_temp.t_is('I4 ' || x.r || ' forges daughter_family lineage_request → rejected',
      pg_temp.t_call(pg_temp.t_claims(x.id::text), format(q, memb, memb, 'lineage_request',
        '{"v":1,"kind":"daughter_family","items":[]}')), 'ERR:admin_request_type_not_allowed');
  end loop;

  -- ═══ J) set_my_join_father ═══
  q := 'select public.set_my_join_father(%L::uuid, %L, %L, %L)::text';
  perform pg_temp.t_is('J1 owner of the request → missing',
    pg_temp.t_call(c_reg3, format(q, null, 'اياد | عبدالحميد حسن موسى', true, 'missing')), '');
  perform set_config('request.jwt.claims', '', true);
  select details into g from public.admin_requests where requester_id = reg3 and request_type = 'link_request' and status = 'pending';
  perform pg_temp.t_is('J1b fields replaced and placed', g,
    'طلب انضمام جديد|father_missing:اياد عبدالحميد حسن موسى|father_deceased:1|father_pick:missing|family_signup:1|matched_ids:q');
  perform set_config('request.jwt.claims', '', true);
  select count(*) into n0 from private.signup_lookups where auth_id = reg3;
  perform pg_temp.t_is('J1c «missing» does not pass the gate (no attempt counted)', n0::text, '0');
  perform pg_temp.t_is('J2 back to auto', pg_temp.t_call(c_reg3, format(q, eyad, null, false, 'auto')), '');
  perform set_config('request.jwt.claims', '', true);
  perform pg_temp.t_is('J2a choosing a man passes signup_lookup_gate(''search'') — one row',
    (select count(*) || '/' || string_agg(mode, ',') from private.signup_lookups where auth_id = reg3), '1/search');
  perform set_config('request.jwt.claims', '', true);
  select details into g from public.admin_requests where requester_id = reg3 and request_type = 'link_request' and status = 'pending';
  perform pg_temp.t_is('J2b', g, 'طلب انضمام جديد|father_id:' || eyad || '|father_name:' || eyad_full || '|father_pick:auto|family_signup:1|matched_ids:q');
  perform pg_temp.t_is('J3 bad father', pg_temp.t_call(c_reg3, format(q, reg2, null, false, 'search')), 'ERR:bad_father');
  perform set_config('request.jwt.claims', '', true);
  insert into private.signup_lookups (auth_id, mode)
  select reg3, 'search' from generate_series(1, 9);   -- مع الأولى = ١٠ في الساعة
  perform pg_temp.t_is('J3b choosing a man after the limit → rate_limited',
    pg_temp.t_call(c_reg3, format(q, eyad, null, false, 'search')), 'ERR:rate_limited');
  perform set_config('request.jwt.claims', '', true);
  delete from private.signup_lookups where auth_id = reg3;
  update public.admin_requests set stage = 'review'
   where requester_id = reg3 and request_type = 'link_request' and status = 'pending';
  perform pg_temp.t_is('J3c request inside the approvals path (stage) → request_in_review',
    pg_temp.t_call(c_reg3, format(q, eyad, null, false, 'auto')), 'ERR:request_in_review');
  perform pg_temp.t_is('J3d … also for «missing»',
    pg_temp.t_call(c_reg3, format(q, null, 'اياد عبدالحميد حسن', false, 'missing')), 'ERR:request_in_review');
  perform set_config('request.jwt.claims', '', true);
  update public.admin_requests set stage = null
   where requester_id = reg3 and request_type = 'link_request' and status = 'pending';
  perform pg_temp.t_is('J4 male → not_female', pg_temp.t_call(c_reg, format(q, eyad, null, false, 'auto')), 'ERR:not_female');
  perform pg_temp.t_is('J5 other registrant (legacy request, no marker) → request_not_found',
    pg_temp.t_call(c_reg4, format(q, eyad, null, false, 'auto')), 'ERR:request_not_found');
  perform set_config('request.jwt.claims', '', true);
  insert into public.admin_requests (member_id, requester_id, request_type, status, details)
  values (reg5, reg5, 'link_request', 'pending', 'طلب انضمام — من خارج العائلة|outside_family:1|family_signup:1');
  perform pg_temp.t_is('J6 outside-family request → request_not_found',
    pg_temp.t_call(pg_temp.t_claims(reg5::text), format(q, eyad, null, false, 'auto')), 'ERR:request_not_found');
  perform pg_temp.t_is('J7 active member → not_allowed', pg_temp.t_call(c_memb, format(q, eyad, null, false, 'auto')), 'ERR:not_allowed');
  perform pg_temp.t_is('J8 flags cleared', coalesce(current_setting('app.join_father_rpc', true), '')
                                           || coalesce(current_setting('app.daughter_family_rpc', true), ''), '');
  perform pg_temp.t_is('J9 grants: anon cannot execute',
    (has_function_privilege('anon', 'public.signup_father_lookup(text,text)', 'execute')
     or has_function_privilege('anon', 'public.set_my_join_father(uuid,text,boolean,text)', 'execute')
     or has_function_privilege('anon', 'public.search_members_by_name(text)', 'execute'))::text, 'false');
end
$test$;

do $done$
declare p int; f int; o text;
begin
  select count(*) filter (where ok), count(*) filter (where not ok),
         string_agg(tag || ' ' || case when ok then '✓' else '✗(' || coalesce(got, 'null') || ')' end, E'\n' order by n)
    into p, f, o from _r;
  raise exception 'TEST_RESULT: pass=% fail=% %', p, f, E'\n' || o || E'\nMD5 guard_admin_request_insert='
    || md5(pg_get_functiondef('public.guard_admin_request_insert()'::regprocedure)) || ' search_members_by_name='
    || md5(pg_get_functiondef('public.search_members_by_name(text)'::regprocedure));
end
$done$;
