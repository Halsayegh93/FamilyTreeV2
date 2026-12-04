-- تجربة 20261202110000_daughter_family_drafts على الحي داخل دفعة تُلغى بالكامل.
-- التشغيل: نصّ 20261202100000 ثم 20261202110000 ثم هذا الملف في دفعة execute_sql واحدة؛ آخر سطر يرمي TEST_RESULT.
-- بعدها: لا public.daughter_family_drafts، ولا مفاتيح daughter_family_*، والدوال المرقّعة ببصماتها الحيّة.
-- الأشخاص (حقيقيون، كل شي يُلغى): إياد 6ea5f129 وزوجته صباح 41fc1d8f · فاطمة f262877d (عقدتها da1b7c3e، أمّها صباح)
-- · الزوج المختار علي db46f432 (أبناؤه: طارق 5c77592d ومحمد d386c8b4 بدخول، حسين 83638de6 بلا دخول) · سلمان 9e70e972
-- و36a7161f (رجال شجرة بلا دخول) · ملفات تسجيل مبدئية: 666ebdd4 (نور — البنت)،
-- 855303c5 (عقدة بلا أب)، 9aad6c55 (من خارج العائلة)، 125adc3e (والإعداد مطفأ) · المالك 88d7b2f2 · مدير ba6f9d4f · عضو eae3cbd6.

create temp table _r (n serial, tag text, ok boolean, got text) on commit drop;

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

create function pg_temp.t_claims(p_id uuid) returns text language sql as $f$
  select json_build_object('sub', p_id, 'role', 'authenticated', 'phone', '96550000002',
                           'app_metadata', json_build_object('profile_id', p_id))::text;
$f$;

do $test$
declare
  eyad   constant uuid := '6ea5f129-03c1-4171-8430-87d708f6cd9c';
  sabah  constant uuid := '41fc1d8f-e5a6-405d-bb00-3584df338c6e';
  fat    constant uuid := 'f262877d-420f-4dc9-9cf9-f26551af8789';
  fat_n  constant uuid := 'da1b7c3e-cd1e-40ae-b626-54e4ad3075f3';
  hus    constant uuid := 'db46f432-fee0-4a5d-94a4-3eb303b8e754';
  tariq  constant uuid := '5c77592d-ef4b-423d-adce-54dc96c6ad36';
  moh    constant uuid := 'd386c8b4-c9be-4d88-a8a2-df763aa40dee';
  huss   constant uuid := '83638de6-0ed7-4a8b-bf75-2a2fc03e5c65';
  s1     constant uuid := '9e70e972-8baf-45e1-9ab1-f9ef9725b47a';
  s2     constant uuid := '36a7161f-b27a-468c-a28c-2c86fb89b065';
  d2     constant uuid := '666ebdd4-6d41-45d8-9218-9f35c8db30c8';
  d3     constant uuid := '855303c5-e54c-4951-a6e8-fce534054c3e';
  d4     constant uuid := '9aad6c55-47c4-4f97-8997-db480c0cdd62';
  d5     constant uuid := '125adc3e-b31f-4495-b32a-de4742e23ceb';
  owner  constant uuid := '88d7b2f2-aca2-4705-952e-b863def266f8';
  admin  constant uuid := 'ba6f9d4f-1395-4164-b4ee-65b38b3ae246';
  memb   constant uuid := 'eae3cbd6-3c35-4e61-ab18-929c70394a4d';
  eyad_full constant text := 'اياد عبدالحميد حسن موسى محمدعلي حسن المحمدعلي';
  c_d2   text := pg_temp.t_claims(d2);
  c_fat  text := pg_temp.t_claims(fat);
  c_own  text := pg_temp.t_claims(owner);
  c_adm  text := pg_temp.t_claims(admin);
  fl     uuid := gen_random_uuid();   -- عقدة أنثى بلا أب
  hw     uuid := gen_random_uuid();   -- زوجة مخفية لإياد
  dg     uuid := gen_random_uuid();   -- بنت لعلي بحساب مخفي الميلاد
  dgp    uuid := gen_random_uuid();   -- حسابها
  nn     uuid := gen_random_uuid();
  hn     uuid := gen_random_uuid();
  s1n    uuid := gen_random_uuid();
  s2n    uuid := gen_random_uuid();
  newf   uuid := gen_random_uuid();
  ohm    uuid := gen_random_uuid();   -- زوج من خارج العائلة (مؤقت)
  mg     uuid := gen_random_uuid();   -- جدّها لأمها (مؤقت)
  mu     uuid := gen_random_uuid();   -- خالها (ابن جدّها لأمها)
  mm     uuid := gen_random_uuid();   -- أمّها (بنت جدّها لأمها)
  gd     uuid := gen_random_uuid();   -- حفيدتها (بنت ابنها المسجّل مؤقتاً)
  sd     uuid := gen_random_uuid();   -- «تجربة» بنت زوجها المسجّل علي (مؤقتة)
  r2 uuid; r3 uuid; r4 uuid; r5 uuid; rid uuid; rid2 uuid; gf uuid; unc uuid; bro uuid; sv text; om jsonb;
  dj jsonb; j jsonb; g text; q text; n int; n0 int; x record; today date := (now() at time zone 'Asia/Kuwait')::date;
begin
  -- ═══ P) الحالة المتوقعة ═══
  if (select husband_id from public.women_members where id = sabah) is distinct from eyad
     or (select mother_id from public.women_members where id = fat_n) is distinct from sabah
     or (select husband_id from public.women_members where id = fat_n) is not null
     or (select count(*) from public.profiles where father_id = hus) <> 3
     or exists (select 1 from public.women_members w where w.id in (tariq, moh, huss) and w.mother_id is not null)
     or public.profile_has_login(huss) or not public.profile_has_login(tariq)
     or exists (select 1 from public.women_members where parent_id = hus and id not in (tariq, moh, huss))
     or public.profile_has_login(s1) or public.profile_has_login(s2)
     or exists (select 1 from public.profiles p where p.id in (d2, d3, d4, d5) and (p.status <> 'pending' or btrim(coalesce(p.full_name, '')) <> ''))
     or exists (select 1 from public.women_members w where w.id in (d2, d3, d4, d5) or w.linked_user_id in (d2, d3, d4, d5)) then
    raise exception 'TEST_RESULT: PRECONDITION_CHANGED — live data moved; update the people in this test';
  end if;

  perform pg_temp.t_is('F0 defaults: family data off, other marriages off, since validated on save',
    (select string_agg(key || '=' || value::text || '/' || default_value::text, ',' order by key) from public.app_config
      where key in ('daughter_family_enabled', 'daughter_family_other_marriages_enabled'))
    || '|' || ((select rules from public.app_config where key = 'daughter_family_since') ? 'pattern')::text,
    'daughter_family_enabled=false/false,daughter_family_other_marriages_enabled=false/false|true');

  perform set_config('request.jwt.claims', '', true);
  update public.app_settings set allow_new_registrations = true, approvals_workflow = false;
  update public.app_config set value = 'true'::jsonb where key = 'daughter_family_enabled';   -- يُطفأ في A4
  update public.profiles set gender = 'female', full_name = 'نور اياد عبدالحميد حسن', first_name = 'نور', birth_date = '2000-05-05' where id = d2;
  update public.profiles set gender = 'female', full_name = 'ريم سالم العلي', first_name = 'ريم' where id = d3;
  update public.profiles set gender = 'female', full_name = 'هيا سالم العلي', first_name = 'هيا' where id = d4;
  update public.profiles set gender = 'female', full_name = 'دانة اياد عبدالحميد', first_name = 'دانة' where id = d5;
  insert into public.admin_requests (member_id, requester_id, request_type, status, details) values
    (d2, d2, 'link_request', 'pending', 'طلب انضمام جديد|father_id:' || eyad || '|father_name:x|father_pick:auto|family_signup:1')
    returning id into r2;
  insert into public.admin_requests (member_id, requester_id, request_type, status, details) values
    (d3, d3, 'link_request', 'pending', 'طلب|family_signup:1') returning id into r3;
  insert into public.admin_requests (member_id, requester_id, request_type, status, details) values
    (d4, d4, 'link_request', 'pending', 'طلب|outside_family:1|family_signup:1') returning id into r4;
  insert into public.admin_requests (member_id, requester_id, request_type, status, details) values
    (d5, d5, 'link_request', 'pending', 'طلب|father_id:' || eyad || '|family_signup:1') returning id into r5;
  insert into public.women_members (id, first_name, full_name, gender) values (fl, 'ريم', 'ريم سالم العلي', 'female');

  -- ═══ A) ربط البنت ═══
  q := 'select public.link_woman_account(%L::uuid, %L::uuid, %L::uuid, %L)::text';
  perform pg_temp.t_is('A1 link family daughter under a father', pg_temp.t_call(c_own, format(q, r2, null, eyad, 'نور')), d2::text);
  perform set_config('request.jwt.claims', '', true);
  perform pg_temp.t_is('A1b draft row (node, birth_at_open)',
    (select women_node_id::text || '/' || birth_at_open::text || '/' || status from public.daughter_family_drafts where profile_id = d2),
    d2::text || '/2000-05-05/open');
  perform pg_temp.t_is('A1c notification names the father',
    (select body from public.notifications where target_member_id = d2 and kind = 'join_approved' order by created_at desc limit 1),
    'تم اعتماد انضمامك وربطك بالشجرة مع: ' || eyad_full);
  perform pg_temp.t_is('A2 link to a node without father → ok', pg_temp.t_call(c_own, format(q, r3, fl, null, null)), fl::text);
  perform set_config('request.jwt.claims', '', true);
  perform pg_temp.t_is('A2b no draft row, fallback text (not null)',
    (select count(*) from public.daughter_family_drafts where profile_id = d3)::text || '/'
    || (select body from public.notifications where target_member_id = d3 and kind = 'join_approved' limit 1),
    '0/تم قبول طلب انضمامك وربطك بشجرة النساء');
  perform pg_temp.t_is('A3 outside-family → no row',
    pg_temp.t_call(c_own, format(q, r4, null, eyad, 'هيا')) || '/' || (select count(*) from public.daughter_family_drafts where profile_id = d4),
    d4::text || '/0');
  perform set_config('request.jwt.claims', '', true);
  update public.app_config set value = 'false'::jsonb where key = 'daughter_family_enabled';
  perform pg_temp.t_is('A4 feature off → no row',
    pg_temp.t_call(c_own, format(q, r5, null, eyad, 'دانة')) || '/' || (select count(*) from public.daughter_family_drafts where profile_id = d5),
    d5::text || '/0');
  perform set_config('request.jwt.claims', '', true);
  perform pg_temp.t_is('A4b off → my_daughter_family null', pg_temp.t_call(c_d2, 'select public.my_daughter_family()::text'), '<null>');
  perform set_config('request.jwt.claims', '', true);
  perform pg_temp.t_is('A4c off → the old approval text, word for word',
    (select body from public.notifications where target_member_id = d5 and kind = 'join_approved' order by created_at desc limit 1),
    'تم قبول طلب انضمامك وربطك بشجرة النساء');
  perform pg_temp.t_is('A4d off → save refused', pg_temp.t_call(c_d2, 'select public.save_daughter_family_draft(''{"v":1}''::jsonb, ''intro'')::text'),
    'ERR:not_allowed');
  perform set_config('request.jwt.claims', '', true);
  update public.app_config set value = 'true'::jsonb where key = 'daughter_family_enabled';

  -- daughter_family_since: صيغة خاطئة تُرفض عند الحفظ، وتاريخ لا يُقرأ يرمي bad_config (لا إطفاء صامت)
  begin
    update public.app_config set value = '"غداً"'::jsonb where key = 'daughter_family_since';
    g := 'saved';
  exception when others then
    get stacked diagnostics g = pg_exception_hint;
  end;
  perform pg_temp.t_is('S1 since: not a time → refused on save (bad_value)', g, 'bad_value');
  select value #>> '{}' into sv from public.app_config where key = 'daughter_family_since';
  begin
    update public.app_config set value = '"2026-02-31 10:00:00+03"'::jsonb where key = 'daughter_family_since';
    g := 'saved';
  exception when others then
    get stacked diagnostics g = pg_exception_hint;
  end;
  perform pg_temp.t_is('S2 since: impossible date (2026-02-31) passes the pattern but is refused on save (bad_value)', g, 'bad_value');
  begin
    delete from public.app_config where key = 'daughter_family_since';
    g := pg_temp.t_call('', 'select private.daughter_family_since()::text');
    raise exception 'undo' using errcode = 'P0098';
  exception when sqlstate 'P0098' then
    null;
  end;
  perform pg_temp.t_is('S3 since missing → bad_config on read (loud, not silently off)', g, 'ERR:bad_config/daughter_family_since');
  perform pg_temp.t_is('S4 since unchanged and readable', (private.daughter_family_since() = sv::timestamptz)::text, 'true');

  -- ═══ B) my_daughter_family ═══
  j := pg_temp.t_call(c_d2, 'select public.my_daughter_family()::text')::jsonb;
  perform pg_temp.t_is('B1 status/steps/father/short',
    (j ->> 'status') || '|' || (j -> 'steps')::text || '|' || (j #>> '{father,id}') || '|' || (j #>> '{father,short}'),
    'open|["mother", "marriage", "children", "review"]|' || eyad || '|اياد عبدالحميد حسن');
  perform pg_temp.t_is('B1b father_wives has Sabah, no registered mother',
    ((j -> 'father_wives') @> jsonb_build_array(jsonb_build_object('id', sabah)))::text || '|' || coalesce(j #>> '{registered,mother}', 'null'),
    'true|null');
  perform pg_temp.t_is('B2 active man → null', pg_temp.t_call(pg_temp.t_claims(memb), 'select public.my_daughter_family()::text'), '<null>');
  perform pg_temp.t_is('B2b node without father → null', pg_temp.t_call(pg_temp.t_claims(d3), 'select public.my_daughter_family()::text'), '<null>');
  perform pg_temp.t_is('B3 accepted before since → null', pg_temp.t_call(c_fat, 'select public.my_daughter_family()::text'), '<null>');
  perform set_config('request.jwt.claims', '', true);
  insert into public.admin_requests (member_id, requester_id, request_type, status, details, replied_at)
  values (fat, fat, 'link_request', 'approved', 'طلب|father_id:' || eyad, now());
  j := pg_temp.t_call(c_fat, 'select public.my_daughter_family()::text')::jsonb;
  perform pg_temp.t_is('B3b accepted by another path after since → row created on first open, registered mother',
    (j ->> 'status') || '|' || (j #>> '{registered,mother,id}') || '|'
    || (select count(*) from public.daughter_family_drafts where profile_id = fat), 'open|' || sabah || '|1');
  perform set_config('request.jwt.claims', '', true);
  insert into public.women_members (id, first_name, full_name, gender, husband_id, is_hidden_from_tree, is_married)
  values (hw, 'سلمى ناصر العلي', 'سلمى ناصر العلي', 'female', eyad, true, true);
  update public.women_members set is_hidden_from_tree = true where id = sabah;
  j := pg_temp.t_call(c_d2, 'select public.my_daughter_family()::text')::jsonb;
  perform pg_temp.t_is('B4 hidden wives not listed', (select count(*) from jsonb_array_elements(j -> 'father_wives') w
    where (w ->> 'id')::uuid in (hw, sabah))::text, '0');
  j := pg_temp.t_call(c_fat, 'select public.my_daughter_family()::text')::jsonb;
  perform pg_temp.t_is('B4b hidden but her registered mother → listed',
    ((j -> 'father_wives') @> jsonb_build_array(jsonb_build_object('id', sabah)))::text, 'true');
  perform set_config('request.jwt.claims', '', true);
  update public.women_members set is_hidden_from_tree = false where id = sabah;
  perform pg_temp.t_is('B5 Kuwait date: 16 today in Kuwait → adult', private.daughter_family_young('2010-12-02', '2026-12-02')::text, 'false');
  perform pg_temp.t_is('B5b same birth, UTC still yesterday → young', private.daughter_family_young('2010-12-02', '2026-12-01')::text, 'true');
  update public.daughter_family_drafts set birth_at_open = (today - interval '16 years')::date where profile_id = d2;
  perform pg_temp.t_is('B5c turns 16 today (Kuwait) → 4 steps',
    jsonb_array_length((pg_temp.t_call(c_d2, 'select public.my_daughter_family()::text')::jsonb) -> 'steps')::text, '4');
  perform set_config('request.jwt.claims', '', true);
  update public.daughter_family_drafts set birth_at_open = (today - interval '16 years' + interval '1 day')::date where profile_id = d2;
  perform pg_temp.t_is('B5d one day short → mother + review',
    ((pg_temp.t_call(c_d2, 'select public.my_daughter_family()::text')::jsonb) -> 'steps')::text, '["mother", "review"]');
  perform set_config('request.jwt.claims', '', true);
  update public.daughter_family_drafts set birth_at_open = '2000-05-05' where profile_id = d2;
  update public.profiles set birth_date = '2015-01-01' where id = d2;
  perform pg_temp.t_is('B6 editing her birth later does not change the steps',
    jsonb_array_length((pg_temp.t_call(c_d2, 'select public.my_daughter_family()::text')::jsonb) -> 'steps')::text, '4');
  perform set_config('request.jwt.claims', '', true);
  perform public.repoint_women_node(d2, nn);
  perform pg_temp.t_is('B7 after repoint of her node → the new node (draft stays hers)',
    ((pg_temp.t_call(c_d2, 'select public.my_daughter_family()::text')::jsonb) #>> '{me,node_id}') || '|'
    || (select count(*) from public.daughter_family_drafts where profile_id = d2), nn::text || '|1');

  -- ═══ C) المسودة: الشكل والحروف الكبيرة والأبناء ═══
  dj := jsonb_build_object('v', 1,
          'mother', jsonb_build_object('source', 'father_wife', 'woman_id', upper(sabah::text)),
          'marital', 'married',
          'marriages', jsonb_build_array(jsonb_build_object('key', 'm1', 'source', 'family', 'man_id', upper(hus::text),
             'visible', true, 'children_visible', true,
             'children_existing', jsonb_build_array(upper(huss::text), huss::text),
             'children_new', jsonb_build_array(
                jsonb_build_object('key', 'c1', 'first_name', 'يوسف', 'gender', 'male', 'birth', '2020-01-01'),
                jsonb_build_object('key', 'c2', 'first_name', 'سارة', 'gender', 'female')))));
  q := 'select public.save_daughter_family_draft(%L::jsonb, %L)::text';
  g := pg_temp.t_call(c_d2, format(q, dj, 'children'));
  perform pg_temp.t_is('C1 save → timestamp', (g ~ '^[0-9]{4}-')::text, 'true');
  perform set_config('request.jwt.claims', '', true);
  select draft into j from public.daughter_family_drafts where profile_id = d2;
  perform pg_temp.t_is('C1b ids stored lower-case, duplicates merged',
    (j #>> '{mother,woman_id}') || '|' || (j #>> '{marriages,0,man_id}') || '|' || (j #> '{marriages,0,children_existing}')::text,
    sabah || '|' || hus || '|["' || huss || '"]');
  perform pg_temp.t_is('C1c bad step', pg_temp.t_call(c_d2, format(q, dj, 'x')), 'ERR:bad_payload/step');
  perform pg_temp.t_is('C1d bad uuid', pg_temp.t_call(c_d2, format(q, jsonb_set(dj, '{marriages,0,man_id}', '"zz"'), 'marriage')), 'ERR:bad_payload/m1.man_id');
  perform pg_temp.t_is('C1e too many marriages', pg_temp.t_call(c_d2, format(q, jsonb_set(dj, '{marriages}',
      (select jsonb_agg(jsonb_build_object('key', 'm' || i, 'source', 'outside')) from generate_series(1, 4) i)), 'marriage')),
    'ERR:bad_payload/marriages');
  perform pg_temp.t_is('C1f 21 new children', pg_temp.t_call(c_d2, format(q, jsonb_set(dj, '{marriages,0,children_new}',
      (select jsonb_agg(jsonb_build_object('key', 'c' || i, 'first_name', 'ابن' || i, 'gender', 'male')) from generate_series(1, 21) i)), 'children')),
    'ERR:bad_payload/children_new');
  perform pg_temp.t_is('C1g draft too large', pg_temp.t_call(c_d2, format(q,
      jsonb_build_object('v', 1, 'x', repeat('ب', 20000)), 'intro')), 'ERR:draft_too_large');
  perform pg_temp.t_is('C1h unknown key', pg_temp.t_call(c_d2, format(q, dj || '{"evil": 1}', 'intro')), 'ERR:bad_payload/$');
  perform pg_temp.t_is('C1i single with a non-registered marriage',
    pg_temp.t_call(c_d2, format(q, jsonb_set(dj, '{marital}', '"single"'), 'marriage')), 'ERR:bad_payload/marital');

  perform set_config('request.jwt.claims', '', true);
  update public.profiles set is_birth_date_hidden = true where id = tariq;
  update public.profiles set is_hidden_from_tree = true where id = moh;
  insert into public.profiles (id, first_name, full_name, gender, status, role, is_birth_date_hidden)
  values (dgp, 'لولوة', 'لولوة علي حسين', 'female', 'active', 'member', true);
  insert into public.women_members (id, first_name, full_name, gender, parent_id, birth_date, linked_user_id)
  values (dg, 'لولوة', 'لولوة علي حسين', 'female', hus, '2005-01-01', dgp);
  q := 'select public.daughter_family_husband_children(%L::uuid)::text';
  j := pg_temp.t_call(c_d2, format(q, upper(hus::text)))::jsonb;
  perform pg_temp.t_is('C2 saved man (upper-case param) → children without the hidden son',
    (select string_agg(e ->> 'id', ',' order by e ->> 'id') from jsonb_array_elements(j) e),
    (select string_agg(i::text, ',' order by i::text) from unnest(array[tariq, huss, dg]) i));
  perform pg_temp.t_is('C2b birth year hidden for son and for daughter with hidden linked birth',
    (select string_agg(coalesce(e ->> 'birth_year', 'null'), ',' order by e ->> 'id') from jsonb_array_elements(j) e
      where (e ->> 'id')::uuid in (tariq, dg)), 'null,null');
  perform pg_temp.t_is('C2c keys', (select string_agg(k, ',' order by k) from jsonb_object_keys(j -> 0) k),
    'birth_year,deceased,first_name,gender,id,mother');
  perform pg_temp.t_is('C3 man not in her draft → not_allowed', pg_temp.t_call(c_d2, format(q, s1)), 'ERR:not_allowed');
  perform pg_temp.t_is('C3b another woman → not_allowed', pg_temp.t_call(c_fat, format(q, hus)), 'ERR:not_allowed');
  perform set_config('request.jwt.claims', '', true);
  update public.profiles set is_hidden_from_tree = false where id = moh;

  -- ═══ K) حلقة في الشجرة: لا جدّ ولا عمّ ولا أخ زوجاً، ولا أب ابناً ═══
  select p.father_id into gf from public.profiles p where p.id = eyad;
  select p.id into unc from public.profiles p where p.father_id = gf and p.id <> eyad order by p.sort_order, p.id limit 1;
  select p.id into bro from public.profiles p where p.father_id = eyad order by p.sort_order, p.id limit 1;
  if gf is null or unc is null or bro is null then
    raise exception 'TEST_RESULT: PRECONDITION_CHANGED — eyad needs a father, a brother and a son for K';
  end if;
  q := 'select public.save_daughter_family_draft(%L::jsonb, ''review'')::text';
  for x in select * from (values ('K1 her grandfather as husband', gf), ('K2 her uncle as husband', unc),
                                 ('K4 her brother as husband', bro)) t(tag, man) loop
    g := pg_temp.t_call(c_d2, format(q, jsonb_build_object('v', 1, 'marital', 'married', 'marriages', jsonb_build_array(
           jsonb_build_object('key', 'm1', 'source', 'family', 'man_id', x.man)))));
    perform pg_temp.t_is(x.tag || ' → family_cycle',
      case when g like 'ERR:%' then 'SAVE' || g else pg_temp.t_call(c_d2, 'select public.submit_daughter_family()::text') end,
      'ERR:family_cycle/m1');
  end loop;
  perform set_config('request.jwt.claims', '', true);
  update public.women_members set husband_id = hus where id = nn;   -- زوج مسجّل مؤقتاً
  g := pg_temp.t_call(c_d2, format(q, jsonb_build_object('v', 1, 'marital', 'married', 'marriages', jsonb_build_array(
         jsonb_build_object('key', 'm1', 'source', 'registered', 'man_id', hus, 'children_existing', jsonb_build_array(eyad))))));
  perform pg_temp.t_is('K3 her father as an existing child → family_cycle',
    case when g like 'ERR:%' then 'SAVE' || g else pg_temp.t_call(c_d2, 'select public.submit_daughter_family()::text') end,
    'ERR:family_cycle/m1.kids');

  -- ═══ OM) «زواج آخر» خلف daughter_family_other_marriages_enabled (مطفأ افتراضياً) ═══
  perform pg_temp.t_is('OM1 off: two new marriages → refused on save',
    pg_temp.t_call(c_d2, format(q, jsonb_build_object('v', 1, 'marital', 'married', 'marriages', jsonb_build_array(
      jsonb_build_object('key', 'm1', 'source', 'outside', 'name', 'خالد سالم العلي'),
      jsonb_build_object('key', 'm2', 'source', 'outside', 'name', 'ناصر سالم العلي'))))), 'ERR:other_marriages_off/marriages');
  om := jsonb_build_object('v', 1, 'marital', 'married', 'marriages', jsonb_build_array(
          jsonb_build_object('key', 'm1', 'source', 'outside', 'name', 'خالد سالم العلي')));
  perform pg_temp.t_is('OM2 off: registered husband + one new marriage → refused on save',
    pg_temp.t_call(c_d2, format(q, om)), 'ERR:other_marriages_off/marriages');
  perform set_config('request.jwt.claims', '', true);
  update public.app_config set value = 'true'::jsonb where key = 'daughter_family_other_marriages_enabled';
  perform pg_temp.t_is('OM3 on: the same draft saves, my_daughter_family says so',
    (pg_temp.t_call(c_d2, format(q, om)) ~ '^[0-9]{4}-')::text || '|'
    || ((pg_temp.t_call(c_d2, 'select public.my_daughter_family()::text')::jsonb) ->> 'other_marriages'), 'true|true');
  perform set_config('request.jwt.claims', '', true);
  update public.app_config set value = 'false'::jsonb where key = 'daughter_family_other_marriages_enabled';
  perform pg_temp.t_is('OM4 off again: submitting that saved draft → refused',
    pg_temp.t_call(c_d2, 'select public.submit_daughter_family()::text'), 'ERR:other_marriages_off/m1');
  perform set_config('request.jwt.claims', '', true);
  perform set_config('family.allow_unlink', 'on', true);
  update public.women_members set husband_id = null where id = nn;
  perform set_config('family.allow_unlink', '', true);

  -- ═══ KM) جهة الأم: جدّها لأمها وخالها زوجاً، وأمها ابناً ═══
  insert into public.profiles (id, first_name, full_name, gender, status, role, sort_order)
  values (mg, 'تجربة', 'تجربة جد الأم المحمدعلي', 'male', 'active', 'member', 991);
  perform private.ensure_men_mirror_node(mg);   -- قبل ابنه: محفّز المرآة يكتب parent_id = mg
  insert into public.profiles (id, first_name, full_name, father_id, gender, status, role, sort_order)
  values (mu, 'تجربة', 'تجربة خال المحمدعلي', mg, 'male', 'active', 'member', 992);
  insert into public.women_members (id, first_name, full_name, gender, parent_id) values (mm, 'تجربة', 'تجربة أم المحمدعلي', 'female', mg);
  update public.women_members set mother_id = mm where id = nn;
  for x in select * from (values ('K5 her maternal grandfather as husband', mg), ('K6 her maternal uncle as husband', mu)) t(tag, man) loop
    g := pg_temp.t_call(c_d2, format(q, jsonb_build_object('v', 1, 'marital', 'married', 'marriages', jsonb_build_array(
           jsonb_build_object('key', 'm1', 'source', 'family', 'man_id', x.man)))));
    perform pg_temp.t_is(x.tag || ' → family_cycle',
      case when g like 'ERR:%' then 'SAVE' || g else pg_temp.t_call(c_d2, 'select public.submit_daughter_family()::text') end,
      'ERR:family_cycle/m1');
  end loop;
  perform set_config('request.jwt.claims', '', true);
  update public.women_members set husband_id = hus where id = nn;
  g := pg_temp.t_call(c_d2, format(q, jsonb_build_object('v', 1, 'marital', 'married', 'marriages', jsonb_build_array(
         jsonb_build_object('key', 'm1', 'source', 'registered', 'man_id', hus, 'children_existing', jsonb_build_array(mm))))));
  perform pg_temp.t_is('K7 her mother as an existing child → family_cycle',
    case when g like 'ERR:%' then 'SAVE' || g else pg_temp.t_call(c_d2, 'select public.submit_daughter_family()::text') end,
    'ERR:family_cycle/m1.kids');
  perform set_config('request.jwt.claims', '', true);
  perform set_config('family.allow_unlink', 'on', true);
  update public.women_members set husband_id = null, mother_id = null where id = nn;
  perform set_config('family.allow_unlink', '', true);
  g := pg_temp.t_call(c_d2, format(q, jsonb_build_object('v', 1,
         'mother', jsonb_build_object('source', 'family_new', 'father_id', mg, 'first_name', 'تجربة'),
         'marital', 'married', 'marriages', jsonb_build_array(jsonb_build_object('key', 'm1', 'source', 'family', 'man_id', mu)))));
  perform pg_temp.t_is('K8 mother only written in the draft (under her father) + her maternal uncle as husband → family_cycle',
    case when g like 'ERR:%' then 'SAVE' || g else pg_temp.t_call(c_d2, 'select public.submit_daughter_family()::text') end,
    'ERR:family_cycle/m1');
  perform set_config('request.jwt.claims', '', true);

  -- ═══ KS) أبو الأم من نسلها: ابنها المسجّل (حسين مؤقتاً) أباً لأم جديدة — المسودة وطلب «الأم» العادي ═══
  update public.women_members set husband_id = hus where id = nn;
  update public.women_members set mother_id = nn where id = huss;
  g := pg_temp.t_call(c_d2, format(q, jsonb_build_object('v', 1,
         'mother', jsonb_build_object('source', 'family_new', 'father_id', huss, 'first_name', 'تجربة'))));
  perform pg_temp.t_is('K9 new mother under her own registered son → family_cycle',
    case when g like 'ERR:%' then 'SAVE' || g else pg_temp.t_call(c_d2, 'select public.submit_daughter_family()::text') end,
    'ERR:family_cycle/mother');
  perform set_config('request.jwt.claims', '', true);
  begin
    perform private.apply_women_relative_request(jsonb_build_object('kind', 'mother', 'source', 'family_new', 'nodeId', nn,
      'fatherId', huss, 'name', 'تجربة'), 'owner');
    g := 'applied';
  exception when others then
    get stacked diagnostics g = pg_exception_hint;
  end;
  perform pg_temp.t_is('K10 plain mother request (family_new) under her own son → women_circular', g, 'women_circular');
  insert into public.women_members (id, first_name, full_name, gender, parent_id)
  values (gd, 'تجربة', 'تجربة حفيدة المحمدعلي', 'female', huss);
  begin
    perform private.apply_women_relative_request(jsonb_build_object('kind', 'mother', 'source', 'existing_family', 'nodeId', nn,
      'motherId', gd), 'owner');
    g := 'applied';
  exception when others then
    get stacked diagnostics g = pg_exception_hint;
  end;
  perform pg_temp.t_is('K11 plain mother request (existing_family): her own granddaughter → women_circular', g, 'women_circular');

  -- ═══ K7-submit) أمّ «من العائلة» تحت زوجها المسجّل باسم بنتها منه — التنفيذ يربط البنت الموجودة بدل الإضافة ═══
  insert into public.women_members (id, first_name, full_name, gender, parent_id)
  values (sd, 'تجربة', 'تجربة بنت علي المحمدعلي', 'female', hus);
  g := pg_temp.t_call(c_d2, format(q, jsonb_build_object('v', 1,
         'mother', jsonb_build_object('source', 'family_new', 'father_id', hus, 'first_name', 'تجربة'))));
  begin
    g := case when g like 'ERR:%' then 'SAVE' || g else pg_temp.t_call(c_d2, 'select public.submit_daughter_family()::text') end;
    raise exception 'undo' using errcode = 'P0098';   -- الإرسال يُلغى (المسودة المحفوظة تبقى)
  exception when sqlstate 'P0098' then
    null;
  end;
  perform pg_temp.t_is('K7-submit-a control: same-name daughter under the mother''s father, not hers → submit passes',
    case when g like 'ERR:%' or g like 'SAVE%' then g else 'ok' end, 'ok');
  perform set_config('request.jwt.claims', '', true);
  update public.women_members set mother_id = nn where id = sd;   -- بنتها هي
  perform pg_temp.t_is('K7-submit mother family_new whose same-name daughter under the father is her own daughter → family_cycle',
    pg_temp.t_call(c_d2, 'select public.submit_daughter_family()::text'), 'ERR:family_cycle/mother');
  perform set_config('request.jwt.claims', '', true);
  perform set_config('family.allow_unlink', 'on', true);
  update public.women_members set mother_id = null where id = sd;
  perform set_config('family.allow_unlink', '', true);

  perform set_config('family.allow_unlink', 'on', true);
  update public.women_members set husband_id = null where id = nn;
  update public.women_members set mother_id = null where id = huss;
  perform set_config('family.allow_unlink', '', true);
  perform pg_temp.t_is('K/OM restore her draft',
    (pg_temp.t_call(c_d2, format('select public.save_daughter_family_draft(%L::jsonb, ''children'')::text', dj)) ~ '^[0-9]{4}-')::text
    || '|' || (select count(*) from public.admin_requests where requester_id = d2 and request_type = 'lineage_request'), 'true|0');
  perform set_config('request.jwt.claims', '', true);

  -- ═══ D) الإرسال ═══
  g := pg_temp.t_call(c_d2, 'select public.submit_daughter_family()::text');
  rid := private.df_uuid(g::jsonb ->> 'request_id');
  perform pg_temp.t_is('D1 submit → request', (rid is not null)::text || '|' || coalesce(g, ''), 'true|' || g);
  perform pg_temp.t_is('D1a flags cleared after the function', coalesce(current_setting('app.daughter_family_rpc', true), '')
                                                            || coalesce(current_setting('app.lineage_rpc', true), ''), '');
  perform set_config('request.jwt.claims', '', true);
  select details::jsonb into j from public.admin_requests where id = rid;
  perform pg_temp.t_is('D1b items in execution order',
    (select string_agg(e.value ->> 'key', ',' order by e.o) from jsonb_array_elements(j -> 'items') with ordinality e(value, o)),
    'mother,m1,m1.kids,m1.c1,m1.c2');
  perform pg_temp.t_is('D1c payload', (j ->> 'kind') || '|' || (j ->> 'edits') || '|' || (j ->> 'node_id') || '|' || (j ->> 'father_id')
    || '|' || (j #>> '{items,2,ids,0}') || '|' || (j #>> '{items,1,man_id}'),
    'daughter_family|0|' || nn || '|' || eyad || '|' || huss || '|' || hus);
  perform pg_temp.t_is('D1i husband from the family: deceased always (tree value when she did not choose), no reported_deceased',
    coalesce(j #>> '{items,1,deceased}', 'missing') || '|' || ((j -> 'items' -> 1) ? 'reported_deceased')::text, 'false|false');
  perform pg_temp.t_is('D1j her choice differs from the tree → deceased = her choice, plus reported_deceased',
    (select coalesce(e ->> 'deceased', 'missing') || '|' || coalesce(e ->> 'reported_deceased', 'missing')
       from jsonb_array_elements(private.daughter_family_items(d2, nn, jsonb_build_object('v', 1, 'marital', 'married',
              'marriages', jsonb_build_array(jsonb_build_object('key', 'm1', 'source', 'family', 'man_id', hus, 'deceased', true))),
              '2000-05-05')) e
      where e ->> 'key' = 'm1'), 'true|true');
  select count(*) into n0 from public.notifications where request_id = rid and kind = 'admin';
  perform pg_temp.t_is('D1d admins notified (owner/admin/monitor active)', (n0 = (select count(*) from public.profiles
     where role in ('owner', 'admin', 'monitor') and status = 'active' and id <> d2))::text, 'true');
  perform pg_temp.t_is('D1e admin changes status directly → use_family_bundle',
    pg_temp.t_call(c_adm, format('update public.admin_requests set status = ''approved'' where id = %L returning id', rid)),
    'ERR:use_family_bundle');
  perform pg_temp.t_is('D1f admin changes payload directly → use_family_bundle',
    pg_temp.t_call(c_adm, format('update public.admin_requests set details = ''{}'' where id = %L returning id', rid)),
    'ERR:use_family_bundle');
  perform pg_temp.t_is('D1f2 admin clears requester_id directly → use_family_bundle (only a profile delete may)',
    pg_temp.t_call(c_adm, format('update public.admin_requests set requester_id = null where id = %L returning id', rid)),
    'ERR:use_family_bundle');
  perform set_config('approvals.advance', 'on', true);
  perform pg_temp.t_is('D1g path columns pass (assigned_to via the approvals path)',
    pg_temp.t_call(c_adm, format('update public.admin_requests set assigned_to = %L where id = %L returning assigned_to', admin, rid)),
    admin::text);
  perform set_config('approvals.advance', '', true);
  perform set_config('request.jwt.claims', '', true);
  perform pg_temp.t_is('D1h direct status change in the same transaction after the function → still locked',
    pg_temp.t_call(c_own, format('update public.admin_requests set status = ''rejected'' where id = %L returning id', rid)),
    'ERR:use_family_bundle');

  g := pg_temp.t_call(c_d2, 'select public.submit_daughter_family()::text');
  perform set_config('request.jwt.claims', '', true);
  perform pg_temp.t_is('D2 second submit updates the same request, edits 1, no new admin notice (30 min)',
    (g::jsonb ->> 'request_id') || '|' || (select edits from public.daughter_family_drafts where profile_id = d2)
    || '|' || (select count(*) from public.notifications where request_id = rid and kind = 'admin')
    || '|' || (select count(*) from public.admin_requests where requester_id = d2 and request_type = 'lineage_request'),
    rid || '|1|' || n0 || '|1');
  perform pg_temp.t_is('D2b source text has «for update» on the draft row (text check only — concurrency is not tested here)',
    (position('from public.daughter_family_drafts where profile_id = me for update'
              in pg_get_functiondef('public.submit_daughter_family()'::regprocedure)) > 0)::text, 'true');

  perform pg_temp.t_is('D3 ask (mother, marriage)',
    pg_temp.t_call(c_adm, format('select public.ask_join_completion(%L, array[''mother'', ''marriage''], %L)::text', rid, 'الاسم ناقص')), rid::text);
  perform set_config('request.jwt.claims', '', true);
  perform pg_temp.t_is('D3b draft info_requested + notice text',
    (select status from public.daughter_family_drafts where profile_id = d2) || '|'
    || (select body from public.notifications where target_member_id = d2 and kind = 'join_completion' order by created_at desc limit 1),
    'info_requested|يُرجى استكمال البيانات: الأم، الزواج.' || E'\n' || 'الاسم ناقص');
  perform pg_temp.t_is('D3c my_completion_ask → family (never lineage)',
    (pg_temp.t_call(c_d2, 'select public.my_completion_ask()::text')::jsonb) ->> 'kind', 'family');
  perform pg_temp.t_is('D3d my_lineage_status does not see it',
    (pg_temp.t_call(c_d2, 'select public.my_lineage_status()::text')::jsonb) ->> 'pending', 'false');
  perform pg_temp.t_is('D3e my_daughter_lineage_status does not see it',
    (pg_temp.t_call(c_d2, 'select public.my_daughter_lineage_status()::text')::jsonb) ->> 'pending', 'false');
  perform pg_temp.t_is('D3f answer_completion_ask → use_family_bundle',
    pg_temp.t_call(c_d2, 'select public.answer_completion_ask(''{}''::jsonb)::text'), 'ERR:use_family_bundle');
  perform pg_temp.t_is('D3h ask_join_completion locks the draft row before the request (text order check only — concurrency not tested)',
    (position('from public.daughter_family_drafts d where d.request_id = p_request_id for update'
              in pg_get_functiondef('public.ask_join_completion(uuid,text[],text)'::regprocedure))
       between 1 and position('from public.admin_requests where id = p_request_id for update'
                             in pg_get_functiondef('public.ask_join_completion(uuid,text[],text)'::regprocedure)) - 1)::text, 'true');
  perform pg_temp.t_is('D3g my_daughter_family shows the ask',
    ((pg_temp.t_call(c_d2, 'select public.my_daughter_family()::text')::jsonb) #> '{ask,fields}')::text, '["mother", "marriage"]');
  g := pg_temp.t_call(c_d2, 'select public.submit_daughter_family()::text');
  perform set_config('request.jwt.claims', '', true);
  perform pg_temp.t_is('D4 resubmit closes the ask',
    (select status || '|' || edits from public.daughter_family_drafts where profile_id = d2) || '|'
    || (select count(*) from public.join_completion_asks where request_id = rid and answered_at is null),
    'submitted|2|0');

  -- السحب ← الإرسال (العدّادات في صفّ المسودة)
  q := 'delete from public.admin_requests where id = %L returning id';
  perform pg_temp.t_is('D5 she withdraws', pg_temp.t_call(c_d2, format(q, rid)), rid::text);
  perform set_config('request.jwt.claims', '', true);
  perform pg_temp.t_is('D5b draft open, withdrawals 1, edits kept',
    (select status || '|' || withdrawals || '|' || edits || '|' || coalesce(request_id::text, 'null')
       from public.daughter_family_drafts where profile_id = d2), 'open|1|2|null');
  g := pg_temp.t_call(c_d2, 'select public.submit_daughter_family()::text');
  rid := private.df_uuid(g::jsonb ->> 'request_id');
  perform set_config('request.jwt.claims', '', true);
  perform pg_temp.t_is('D6 resubmit after withdraw: new request, edits 3, no admin notice within 30 min',
    (select edits from public.daughter_family_drafts where profile_id = d2) || '|'
    || (select count(*) from public.notifications where request_id = rid and kind = 'admin'), '3|0');
  perform pg_temp.t_is('D7 admin deletes it', pg_temp.t_call(c_adm, format(q, rid)), rid::text);
  perform set_config('request.jwt.claims', '', true);
  perform pg_temp.t_is('D7b open, withdrawals unchanged',
    (select status || '|' || withdrawals from public.daughter_family_drafts where profile_id = d2), 'open|1');
  g := pg_temp.t_call(c_d2, 'select public.submit_daughter_family()::text');
  rid := private.df_uuid(g::jsonb ->> 'request_id');
  perform pg_temp.t_is('D8 submit → edits 4', (select edits::text from public.daughter_family_drafts where profile_id = d2), '4');
  perform pg_temp.t_call(c_d2, format(q, rid));
  g := pg_temp.t_call(c_d2, 'select public.submit_daughter_family()::text');
  rid := private.df_uuid(g::jsonb ->> 'request_id');
  perform set_config('request.jwt.claims', '', true);
  perform pg_temp.t_is('D9 withdraw + submit → edits 5, withdrawals 2',
    (select edits || '|' || withdrawals from public.daughter_family_drafts where profile_id = d2), '5|2');
  perform pg_temp.t_is('D10 edit limit', pg_temp.t_call(c_d2, 'select public.submit_daughter_family()::text'), 'ERR:daughter_family_edit_limit');
  perform pg_temp.t_call(c_d2, format(q, rid));
  perform set_config('request.jwt.claims', '', true);
  update public.daughter_family_drafts set edits = 0 where profile_id = d2;
  perform pg_temp.t_is('D11 third withdrawal → resubmit_limit',
    (select withdrawals::text from public.daughter_family_drafts where profile_id = d2) || '|'
    || pg_temp.t_call(c_d2, 'select public.submit_daughter_family()::text'), '3|ERR:resubmit_limit');

  -- أول إرسال بعد رفض يُشعر الإدارة دائماً (§٩ ملاحظة ٣)
  perform set_config('request.jwt.claims', '', true);
  delete from public.admin_request_events where actor_id = d2;   -- حدّ التكرار (٥ طلبات نسب في الساعة) — للتجربة فقط
  update public.daughter_family_drafts set withdrawals = 0, edits = 0 where profile_id = d2;
  g := pg_temp.t_call(c_d2, 'select public.submit_daughter_family()::text');
  rid := private.df_uuid(g::jsonb ->> 'request_id');
  perform set_config('request.jwt.claims', '', true);
  perform set_config('app.daughter_family_rpc', 'on', true);
  update public.admin_requests set status = 'rejected', admin_reply = 'تجربة' where id = rid;
  perform set_config('app.daughter_family_rpc', '', true);
  update public.daughter_family_drafts set status = 'rejected', reject_reason = 'تجربة' where profile_id = d2;
  g := pg_temp.t_call(c_d2, 'select public.submit_daughter_family()::text');
  rid2 := private.df_uuid(g::jsonb ->> 'request_id');
  perform set_config('request.jwt.claims', '', true);
  perform pg_temp.t_is('D12 first submit after a reject notifies admins within 30 min',
    ((select count(*) from public.notifications where request_id = rid2 and kind = 'admin') > 0)::text || '|'
    || (select status || '|' || coalesce(reject_reason, 'null') from public.daughter_family_drafts where profile_id = d2),
    'true|submitted|null');
  update public.daughter_family_drafts set birth_at_open = (today - interval '10 years')::date where profile_id = d2;
  perform pg_temp.t_is('D13 under age with a marriage → bad_payload/under_age',
    pg_temp.t_call(c_d2, 'select public.submit_daughter_family()::text'), 'ERR:bad_payload/under_age');
  perform set_config('request.jwt.claims', '', true);
  update public.daughter_family_drafts set birth_at_open = '2000-05-05' where profile_id = d2;

  -- فاطمة: أمّ مسجّلة لا بند، «غير متزوجة» مع زوج مسجّل، لا بنود ← done
  insert into public.women_members (id, first_name, full_name, gender, is_outside_family, is_married)
  values (ohm, 'خالد', 'خالد سالم العلي', 'male', true, true);
  update public.women_members set husband_id = ohm where id = fat_n;
  perform pg_temp.t_call(c_fat, format('select public.save_daughter_family_draft(%L::jsonb, ''review'')::text',
    '{"v":1,"mother":{"source":"registered"},"marital":"single","marriages":[]}'));
  perform pg_temp.t_is('D14 single with a registered husband → bad_payload/marital',
    pg_temp.t_call(c_fat, 'select public.submit_daughter_family()::text'), 'ERR:bad_payload/marital');
  perform set_config('request.jwt.claims', '', true);
  perform set_config('family.allow_unlink', 'on', true);   -- صيانة مقصودة: الحارس لا يفرّغ رابطاً بلا مستخدم
  update public.women_members set husband_id = null where id = fat_n;
  perform set_config('family.allow_unlink', '', true);
  perform pg_temp.t_is('D15 registered mother only → no items → done',
    pg_temp.t_call(c_fat, 'select public.submit_daughter_family()::text'), '{"done": true, "request_id": null}');
  perform pg_temp.t_is('D15b then my_daughter_family → null', pg_temp.t_call(c_fat, 'select public.my_daughter_family()::text'), '<null>');

  -- ═══ E) النقل ═══
  perform set_config('request.jwt.claims', c_own, true);
  perform public.repoint_women_node(hus, hn);
  perform set_config('request.jwt.claims', '', true);
  perform pg_temp.t_is('E1 man moved: draft + pending payload (all items) + tree_changed',
    (select draft #>> '{marriages,0,man_id}' from public.daughter_family_drafts where profile_id = d2) || '|'
    || (select (details::jsonb #>> '{items,1,man_id}') || '|' || (details::jsonb #>> '{items,2,man_id}') || '|'
               || (details::jsonb #>> '{items,3,man_id}') || '|' || (details::jsonb ->> 'tree_changed')
          from public.admin_requests where id = rid2),
    hn || '|' || hn || '|' || hn || '|' || hn || '|true');
  update public.daughter_family_drafts
     set draft = jsonb_build_object('v', 1, 'marriages', jsonb_build_array(
                   jsonb_build_object('key', 'm1', 'source', 'family', 'man_id', upper(s1::text)),
                   jsonb_build_object('key', 'm2', 'source', 'family', 'man_id', s2::text)))
   where profile_id = fat;
  perform public.adopt_tree_profile(s1n, s1);
  insert into public.profiles (id, first_name, full_name, gender, status, role) values (s2n, 'سلمان', 'سلمان تجربة دمج', 'male', 'pending', 'member');
  perform set_config('request.jwt.claims', c_own, true);
  perform pg_temp.t_is('E2 merge_member_into_tree ok', (public.merge_member_into_tree(s2n, s2) ->> 'success'), 'true');
  perform set_config('request.jwt.claims', '', true);
  perform pg_temp.t_is('E3 adopt (upper-case in JSON) and merge → new ids in the draft',
    (select (draft #>> '{marriages,0,man_id}') || '|' || (draft #>> '{marriages,1,man_id}') from public.daughter_family_drafts where profile_id = fat),
    s1n || '|' || s2n);
  insert into public.profiles (id, first_name, full_name, gender, status, role) values (newf, 'نور', 'نور اياد عبدالحميد حسن', 'female', 'active', 'member');
  perform public.repoint_women_node(d2, newf);
  begin
    delete from public.profiles where id = d2;
    g := 'deleted';
  exception when others then
    get stacked diagnostics g = message_text;
  end;
  perform pg_temp.t_is('E4 her profile moved: draft follows and survives deleting the old profile',
    g || '|' || (select count(*) from public.daughter_family_drafts where profile_id = newf) || '|'
    || (select count(*) from public.daughter_family_drafts where profile_id = d2), 'deleted|1|0');
  perform pg_temp.t_is('E5 node repoint to a non-profile id does not move the draft owner',
    (select count(*) from public.daughter_family_drafts where profile_id = nn)::text, '0');

  -- ═══ F) متفرقات ═══
  perform pg_temp.t_is('F1 finalize_account_deletion removes the draft row',
    (position('delete from public.daughter_family_drafts where profile_id=job.profile_id'
              in pg_get_functiondef('public.finalize_account_deletion(uuid)'::regprocedure)) > 0)::text, 'true');
  perform pg_temp.t_is('F2 field labels', public.join_completion_field_label('mother') || '·' || public.join_completion_field_label('marriage')
    || '·' || public.join_completion_field_label('children'), 'الأم·الزواج·الأبناء');
  perform pg_temp.t_is('F3 table locked from the apps',
    (has_table_privilege('authenticated', 'public.daughter_family_drafts', 'select')
     or has_table_privilege('anon', 'public.daughter_family_drafts', 'select'))::text, 'false');
  perform pg_temp.t_is('F4 anon cannot execute',
    (has_function_privilege('anon', 'public.my_daughter_family()', 'execute')
     or has_function_privilege('anon', 'public.submit_daughter_family()', 'execute')
     or has_function_privilege('anon', 'public.save_daughter_family_draft(jsonb,text)', 'execute')
     or has_function_privilege('anon', 'public.daughter_family_husband_children(uuid)', 'execute'))::text, 'false');
end
$test$;

do $done$
declare p int; f int; o text; m text;
begin
  select count(*) filter (where ok), count(*) filter (where not ok),
         string_agg(tag || ' ' || case when ok then '✓' else '✗(' || coalesce(got, 'null') || ')' end, E'\n' order by n)
    into p, f, o from _r;
  select string_agg(s || '=' || md5(pg_get_functiondef(s::regprocedure)), E'\n' order by s) into m
    from unnest(array['public.link_woman_account(uuid,uuid,uuid,text)', 'public.my_completion_ask()', 'public.my_lineage_status()',
                      'public.my_daughter_lineage_status()', 'public.answer_completion_ask(jsonb)',
                      'public.ask_join_completion(uuid,text[],text)', 'public.join_completion_field_label(text)',
                      'public.repoint_women_node(uuid,uuid)', 'public.finalize_account_deletion(uuid)',
                      'private.apply_women_relative_request(jsonb,text)']) s;
  raise exception 'TEST_RESULT: pass=% fail=% %', p, f, E'\n' || o || E'\nMD5\n' || m;
end
$done$;
