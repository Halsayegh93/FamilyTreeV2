-- تجربة 20261202120000_daughter_family_decide على الحي داخل دفعة تُلغى بالكامل.
-- التشغيل: نصوص 20261202100000 و20261202110000 و20261202120000 ثم هذا الملف في دفعة execute_sql واحدة؛ آخر سطر يرمي TEST_RESULT.
-- بعدها: لا daughter_family_items ولا woman_other_marriages، وdecide_lineage_request وtrg_family_links_protect_delete ببصمتيهما.
-- الأشخاص (حقيقيون، كل شي يُلغى): مشاري 188b8aa2 (أب بحساب دخول، زوجته 9f737c9d) · إياد 6ea5f129 (بلا دخول، زوجته صباح
-- 41fc1d8f، ابنه حمد c1e9e8d0 بلا أم) · علي db46f432 (زوج بحساب؛ أبناؤه طارق 5c77592d بحساب، حسين 83638de6 بلا حساب) ·
-- عبدالله a66bb21a (مدير، زوج في تجربة «المقرِّر طرف») · المالك 88d7b2f2 · مدير ba6f9d4f · 9e106a9c مراقب و878d00f8 مشرف
-- مؤقتاً · عضو eae3cbd6 · البنات من ملفات تسجيل مبدئية: 666ebdd4 (تحت مشاري)، 855303c5 و9aad6c55 و125adc3e (تحت إياد).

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
  select json_build_object('sub', p_id, 'role', 'authenticated', 'phone', '96550000003',
                           'app_metadata', json_build_object('profile_id', p_id))::text;
$f$;

-- حفظ ثم إرسال بجلسة البنت ← معرّف الطلب أو الخطأ
create function pg_temp.t_submit(p_claims text, p_draft jsonb) returns text language plpgsql as $f$
declare g text;
begin
  g := pg_temp.t_call(p_claims, format('select public.save_daughter_family_draft(%L::jsonb, ''review'')::text', p_draft));
  if g like 'ERR:%' then return 'SAVE' || g; end if;
  g := pg_temp.t_call(p_claims, 'select public.submit_daughter_family()::text');
  perform set_config('request.jwt.claims', '', true);
  if g like 'ERR:%' then return g; end if;
  return g::jsonb ->> 'request_id';
end
$f$;

-- قرار (الكل قبول افتراضياً، وedits الحالية) — p_iso: يُلغى أثره بعد قراءة النتيجة
create function pg_temp.t_dec(p_claims text, p_rid uuid, p_dec jsonb default null, p_iso boolean default true) returns text
language plpgsql as $f$
declare d jsonb; q text; r text;
begin
  perform set_config('request.jwt.claims', '', true);
  select details::jsonb into d from public.admin_requests where id = p_rid;
  q := format('select public.decide_daughter_family(%L, %L::jsonb, %s, null)::text', p_rid,
              coalesce(p_dec, (select jsonb_object_agg(e ->> 'key', 'approve') from jsonb_array_elements(d -> 'items') e)),
              coalesce(d ->> 'edits', '0'));
  if p_iso then
    begin
      r := pg_temp.t_call(p_claims, q);
      raise exception 'iso' using errcode = 'P0098';
    exception when sqlstate 'P0098' then
      null;
    end;
  else
    r := pg_temp.t_call(p_claims, q);
  end if;
  perform set_config('request.jwt.claims', '', true);
  return case when r like '{"ok": true%' then 'ok' else r end;
end
$f$;

create function pg_temp.t_pre(p_claims text, p_rid uuid) returns text language plpgsql as $f$
declare g text;
begin
  g := pg_temp.t_call(p_claims, format('select public.daughter_family_for_admin(%L)::text', p_rid));
  perform set_config('request.jwt.claims', '', true);
  if g like 'ERR:%' then return g; end if;
  return (select string_agg((t.e ->> 'key') || '=' || coalesce(t.e ->> 'precheck', 'null'), ',' order by t.o)
            from jsonb_array_elements(g::jsonb -> 'items') with ordinality t(e, o));
end
$f$;

do $test$
declare
  fa_l   constant uuid := '188b8aa2-3256-407e-9ddd-327ddad66d2d';
  fa_w   constant uuid := '9f737c9d-d8b8-4bb5-bc4e-b5bbd72a664c';
  eyad   constant uuid := '6ea5f129-03c1-4171-8430-87d708f6cd9c';
  sabah  constant uuid := '41fc1d8f-e5a6-405d-bb00-3584df338c6e';
  hamad  constant uuid := 'c1e9e8d0-b250-4a41-9381-a34298035c3f';
  hus    constant uuid := 'db46f432-fee0-4a5d-94a4-3eb303b8e754';
  tariq  constant uuid := '5c77592d-ef4b-423d-adce-54dc96c6ad36';
  huss   constant uuid := '83638de6-0ed7-4a8b-bf75-2a2fc03e5c65';
  adm2   constant uuid := 'a66bb21a-ae97-4ccd-8758-e1987df64e77';
  owner  constant uuid := '88d7b2f2-aca2-4705-952e-b863def266f8';
  admin  constant uuid := 'ba6f9d4f-1395-4164-b4ee-65b38b3ae246';
  moni   constant uuid := '9e106a9c-2ed8-4a93-91b4-7ec1581b6272';
  supv   constant uuid := '878d00f8-0ce1-4e2b-b1df-75e0a14aaa4d';
  memb   constant uuid := 'eae3cbd6-3c35-4e61-ab18-929c70394a4d';
  da     constant uuid := '666ebdd4-6d41-45d8-9218-9f35c8db30c8';
  db     constant uuid := '855303c5-e54c-4951-a6e8-fce534054c3e';
  dc     constant uuid := '9aad6c55-47c4-4f97-8997-db480c0cdd62';
  dd     constant uuid := '125adc3e-b31f-4495-b32a-de4742e23ceb';
  c_own  text := pg_temp.t_claims(owner);
  c_adm  text := pg_temp.t_claims(admin);
  c_mon  text := pg_temp.t_claims(moni);
  ohm    uuid := gen_random_uuid();
  sep    uuid := gen_random_uuid();
  rid_a uuid; rid_b uuid; rid_c uuid; rid_d uuid; rf uuid; x record; g text; j jsonb; v uuid; n int; gf uuid;
  hm     uuid := gen_random_uuid();   -- رجل شجرة بلا زوجة (ابن لعلي) لتجربة H
  mg     uuid := gen_random_uuid();   -- جدّ DB لأمها (مؤقت)
  mu     uuid := gen_random_uuid();   -- خالها
  mm     uuid := gen_random_uuid();   -- أمّها
  sn     uuid := gen_random_uuid();   -- ابنها المسجّل (مؤقت)
  ks     uuid := gen_random_uuid();   -- «سلمى» بنتها تحت جدّها لأمها (مؤقتة، بعد الإرسال)
begin
  -- ═══ P) الحالة المتوقعة ═══
  if (select husband_id from public.women_members where id = fa_w) is distinct from fa_l
     or not public.profile_has_login(fa_l) or not public.profile_has_login(hus) or not public.profile_has_login(tariq)
     or public.profile_has_login(huss)
     or exists (select 1 from public.women_members w where w.id in (tariq, huss) and w.mother_id is not null)
     or (select mother_id from public.women_members where id = hamad) is not null
     or (select parent_id from public.women_members where id = hamad) is distinct from eyad
     or not private.is_tree_man(adm2) or not private.is_tree_man(hus)
     or (select role from public.profiles where id = moni) <> 'admin' or (select role from public.profiles where id = supv) <> 'admin'
     or exists (select 1 from public.profiles p where p.id in (da, db, dc, dd) and (p.status <> 'pending' or btrim(coalesce(p.full_name, '')) <> ''))
     or exists (select 1 from public.women_members w where w.id in (da, db, dc, dd) or w.linked_user_id in (da, db, dc, dd))
     or exists (select 1 from public.women_members w where w.husband_id = eyad and w.full_name = 'هدى سالم العلي')
     or exists (select 1 from public.profiles p where p.father_id = hus and p.first_name = 'يوسف')
     or (select father_id from public.profiles where id = eyad) is null
     or hus = any (private.daughter_family_kin(hamad)) or adm2 = any (private.daughter_family_kin(hamad)) then   -- ليسا من آباء بنات إياد ولا إخوتهم
    raise exception 'TEST_RESULT: PRECONDITION_CHANGED — live data moved; update the people in this test';
  end if;

  perform set_config('request.jwt.claims', '', true);
  update public.app_settings set allow_new_registrations = true, approvals_workflow = false;
  -- المفتاحان مطفآن افتراضياً — يُشغَّلان للتجربة
  update public.app_config set value = 'true'::jsonb where key in ('daughter_family_enabled', 'daughter_family_other_marriages_enabled');
  update public.profiles set role = 'monitor' where id = moni;
  update public.profiles set role = 'supervisor' where id = supv;
  for x in select * from (values (da, fa_l, 'نور', 'نور مشاري ابراهيم حسن'), (db, eyad, 'ريم', 'ريم اياد عبدالحميد حسن'),
                                 (dc, eyad, 'هند', 'هند اياد عبدالحميد حسن'), (dd, eyad, 'لمى', 'لمى اياد عبدالحميد حسن')) t(id, f, fst, fn) loop
    update public.profiles set gender = 'female', full_name = x.fn, first_name = x.fst, birth_date = '2000-01-01' where id = x.id;
    insert into public.admin_requests (member_id, requester_id, request_type, status, details)
    values (x.id, x.id, 'link_request', 'pending', 'طلب|father_id:' || x.f || '|father_pick:auto|family_signup:1')
    returning id into rf;
    g := pg_temp.t_call(c_own, format('select public.link_woman_account(%L, null, %L, %L)::text', rf, x.f, x.fst));
    if g is distinct from x.id::text then
      raise exception 'TEST_RESULT: SETUP link % → %', x.fst, g;
    end if;
  end loop;
  perform set_config('request.jwt.claims', '', true);

  -- ═══ R) الرتبة للصفوف المكتوبة فقط (DA تحت مشاري صاحب الحساب) ═══
  rid_a := private.df_uuid(pg_temp.t_submit(pg_temp.t_claims(da),
             jsonb_build_object('v', 1, 'mother', jsonb_build_object('source', 'father_wife', 'woman_id', fa_w))));
  perform pg_temp.t_is('R0 submitted', (rid_a is not null)::text, 'true');

  -- ═══ B) الميلاد في مربّع الإدارة: للمالك والمدير، أو إن لم يكن مخفياً ═══
  update public.profiles set is_birth_date_hidden = true where id = da;
  g := pg_temp.t_call(c_mon, format('select public.daughter_family_for_admin(%L)::text', rid_a));
  j := case when g like 'ERR:%' then jsonb_build_object('err', g) else g::jsonb end;
  perform pg_temp.t_is('B1 monitor, hidden birth → no date, no age, age_band only',
    coalesce(j ->> 'err', coalesce(j #>> '{member,birth_date}', 'null') || '|' || coalesce(j #>> '{member,age}', 'null') || '|'
                          || coalesce(j ->> 'age_band', 'null')), 'null|null|adult');
  for x in select * from (values ('B2 owner', c_own), ('B2b admin', c_adm)) t(tag, c) loop
    g := pg_temp.t_call(x.c, format('select public.daughter_family_for_admin(%L)::text', rid_a));
    j := case when g like 'ERR:%' then jsonb_build_object('err', g) else g::jsonb end;
    perform pg_temp.t_is(x.tag || ', hidden birth → date and age',
      coalesce(j ->> 'err', (j #>> '{member,birth_date}') || '|' || ((j #>> '{member,age}')::int >= 26)::text), '2000-01-01|true');
  end loop;
  perform set_config('request.jwt.claims', '', true);
  update public.profiles set is_birth_date_hidden = false where id = da;
  g := pg_temp.t_call(c_mon, format('select public.daughter_family_for_admin(%L)::text', rid_a));
  j := case when g like 'ERR:%' then jsonb_build_object('err', g) else g::jsonb end;
  perform pg_temp.t_is('B3 monitor, birth not hidden → date shown', coalesce(j ->> 'err', j #>> '{member,birth_date}'), '2000-01-01');
  perform set_config('request.jwt.claims', '', true);
  g := pg_get_functiondef('private.daughter_family_request_for_decider(uuid,boolean)'::regprocedure);
  perform pg_temp.t_is('L1 decider locks the draft row before the request, like submit (text order check only — concurrency not tested)',
    (position('from public.daughter_family_drafts where profile_id = r.member_id and request_id = r.id for update' in g)
       between 1 and position('from public.admin_requests where id = p_request_id for update' in g) - 1)::text, 'true');
  perform pg_temp.t_is('R1 monitor: «father''s wife» while the father has an account → passes (only her row is written)',
    pg_temp.t_dec(c_mon, rid_a), 'ok');
  perform pg_temp.t_is('R2s resubmit', pg_temp.t_submit(pg_temp.t_claims(da), '{"v":1,"mother":{"source":"outside","name":"هند سالم العلي"}}'), rid_a::text);
  perform pg_temp.t_is('R2 monitor: outside mother added as the father''s wife (father has an account) → protected',
    pg_temp.t_dec(c_mon, rid_a), 'ERR:protected_target/mother');
  perform pg_temp.t_is('R2b admin → passes', pg_temp.t_dec(c_adm, rid_a), 'ok');
  update public.women_members set husband_id = hus where id = da;
  perform pg_temp.t_is('R3s resubmit', pg_temp.t_submit(pg_temp.t_claims(da), jsonb_build_object('v', 1, 'marital', 'married', 'marriages', jsonb_build_array(
    jsonb_build_object('key', 'm1', 'source', 'registered', 'man_id', hus, 'children_existing', jsonb_build_array(huss))))), rid_a::text);
  perform pg_temp.t_is('R3 monitor: existing children (no account) of a husband with an account → passes',
    pg_temp.t_dec(c_mon, rid_a), 'ok');
  perform pg_temp.t_is('R4s resubmit', pg_temp.t_submit(pg_temp.t_claims(da), jsonb_build_object('v', 1, 'marital', 'married', 'marriages', jsonb_build_array(
    jsonb_build_object('key', 'm1', 'source', 'registered', 'man_id', hus, 'children_existing', jsonb_build_array(huss, tariq))))), rid_a::text);
  perform pg_temp.t_is('R4 monitor: a child with an account → protected', pg_temp.t_dec(c_mon, rid_a), 'ERR:protected_target/m1.kids');
  perform pg_temp.t_is('R4b admin → passes', pg_temp.t_dec(c_adm, rid_a), 'ok');
  perform pg_temp.t_is('R5s resubmit', pg_temp.t_submit(pg_temp.t_claims(da), jsonb_build_object('v', 1, 'marital', 'married', 'marriages', jsonb_build_array(
    jsonb_build_object('key', 'm1', 'source', 'registered', 'man_id', hus,
      'children_new', jsonb_build_array(jsonb_build_object('key', 'c1', 'first_name', 'نوفل', 'gender', 'male')))))), rid_a::text);
  perform pg_temp.t_is('R5 monitor: new son under a man with an account → protected', pg_temp.t_dec(c_mon, rid_a), 'ERR:protected_target/m1.c1');
  perform pg_temp.t_is('R5b admin → passes', pg_temp.t_dec(c_adm, rid_a), 'ok');
  perform private.ensure_men_mirror_node(owner);
  perform set_config('family.allow_unlink', 'on', true);
  update public.women_members set husband_id = owner where id = da;
  perform set_config('family.allow_unlink', '', true);
  perform pg_temp.t_is('R6s resubmit', pg_temp.t_submit(pg_temp.t_claims(da), jsonb_build_object('v', 1, 'marital', 'married', 'marriages', jsonb_build_array(
    jsonb_build_object('key', 'm1', 'source', 'registered', 'man_id', owner,
      'children_new', jsonb_build_array(jsonb_build_object('key', 'c1', 'first_name', 'نوفل', 'gender', 'male')))))), rid_a::text);
  perform pg_temp.t_is('R6 monitor: new son under the OWNER → protected', pg_temp.t_dec(c_mon, rid_a), 'ERR:protected_target/m1.c1');
  perform pg_temp.t_is('R6b admin: owner rank → protected', pg_temp.t_dec(c_adm, rid_a), 'ERR:protected_target/m1.c1');
  perform pg_temp.t_is('R6c owner → passes', pg_temp.t_dec(c_own, rid_a), 'ok');

  -- ═══ F) الصلاحيات والتزوير ═══
  perform pg_temp.t_is('F1 member → not_allowed', pg_temp.t_pre(pg_temp.t_claims(memb), rid_a), 'ERR:not_allowed');
  perform pg_temp.t_is('F2 supervisor → not_allowed', pg_temp.t_dec(pg_temp.t_claims(supv), rid_a), 'ERR:not_allowed');
  insert into public.admin_requests (member_id, requester_id, request_type, status, details)
  values (db, db, 'lineage_request', 'pending', '{"v":1,"kind":"daughter_family","edits":0,"items":[]}') returning id into rf;
  perform pg_temp.t_is('F3 forged request (no draft points to it) → bad_payload/draft', pg_temp.t_dec(c_own, rf), 'ERR:bad_payload/draft');
  perform pg_temp.t_is('F3b for_admin too', pg_temp.t_pre(c_own, rf), 'ERR:bad_payload/draft');
  delete from public.admin_requests where id = rf;
  insert into public.admin_requests (member_id, requester_id, request_type, status, details)
  values (db, dc, 'lineage_request', 'pending', '{"v":1,"kind":"daughter_family","edits":0,"items":[]}') returning id into rf;
  perform pg_temp.t_is('F4 requester ≠ member → bad_payload/requester', pg_temp.t_dec(c_own, rf), 'ERR:bad_payload/requester');
  delete from public.admin_requests where id = rf;
  perform pg_temp.t_is('F5 decide_lineage_request → use_family_bundle',
    pg_temp.t_call(c_own, format('select public.decide_lineage_request(%L, ''approve'', null, null)::text', rid_a)), 'ERR:use_family_bundle');
  perform set_config('request.jwt.claims', '', true);
  update public.app_settings set approvals_workflow = true;
  perform pg_temp.t_is('F6 approvals path on: monitor decide → approval_needs_manager', pg_temp.t_dec(c_mon, rid_a), 'ERR:approval_needs_manager');
  perform pg_temp.t_is('F6b monitor reject → not_allowed',
    pg_temp.t_call(c_mon, format('select public.reject_daughter_family(%L, null)::text', rid_a)), 'ERR:not_allowed');
  perform set_config('request.jwt.claims', '', true);
  update public.app_settings set approvals_workflow = false;
  update public.profiles set role = 'admin' where id = da;
  perform pg_temp.t_is('F7 her own request (staff) → own_request', pg_temp.t_dec(pg_temp.t_claims(da), rid_a), 'ERR:own_request');
  update public.profiles set role = 'member' where id = da;

  -- ═══ المقرِّر طرف (DB: الزوج المختار مدير) ═══
  rid_b := private.df_uuid(pg_temp.t_submit(pg_temp.t_claims(db), jsonb_build_object('v', 1, 'marital', 'married',
             'marriages', jsonb_build_array(jsonb_build_object('key', 'm1', 'source', 'family', 'man_id', adm2, 'visible', true)))));
  perform pg_temp.t_is('P1 the admin is the chosen husband → own_request', pg_temp.t_dec(pg_temp.t_claims(adm2), rid_b), 'ERR:own_request/m1');
  perform pg_temp.t_is('P1b his for_admin precheck shows own_request', pg_temp.t_pre(pg_temp.t_claims(adm2), rid_b), 'm1=own_request');
  perform pg_temp.t_is('P2 owner → passes', pg_temp.t_dec(c_own, rid_b), 'ok');
  -- الرفض الكامل: الطرف لا يرفض (ولا يُنقص محاولاتها)، ومدير ليس طرفاً يرفض
  perform pg_temp.t_is('RJ1 the admin is the chosen husband → reject_daughter_family own_request, nothing written',
    pg_temp.t_call(pg_temp.t_claims(adm2), format('select public.reject_daughter_family(%L, null)::text', rid_b)) || '|'
    || (select status from public.admin_requests where id = rid_b) || '|'
    || (select status from public.daughter_family_drafts where profile_id = db) || '|'
    || (select count(*) from public.daughter_family_items where request_id = rid_b),
    'ERR:own_request/m1|pending|submitted|0');
  perform set_config('request.jwt.claims', '', true);
  begin
    g := pg_temp.t_call(c_adm, format('select public.reject_daughter_family(%L, null)::text', rid_b));
    raise exception 'iso' using errcode = 'P0098';
  exception when sqlstate 'P0098' then
    null;
  end;
  perform set_config('request.jwt.claims', '', true);
  perform pg_temp.t_is('RJ1b a non-party admin can still reject', g,
    jsonb_build_object('ok', true, 'status', 'rejected', 'request_id', rid_b)::text);

  -- ═══ O) الفحص المسبق المرتّب ثم التنفيذ (DC تحت إياد) ═══
  rid_c := private.df_uuid(pg_temp.t_submit(pg_temp.t_claims(dc), jsonb_build_object('v', 1,
             'mother', jsonb_build_object('source', 'father_wife', 'woman_id', sabah),
             'marital', 'married',
             'marriages', jsonb_build_array(
               jsonb_build_object('key', 'm1', 'source', 'family', 'man_id', hus, 'visible', true, 'children_visible', true,
                 'children_existing', jsonb_build_array(huss),
                 'children_new', jsonb_build_array(
                   jsonb_build_object('key', 'c1', 'first_name', 'يوسف', 'gender', 'male', 'birth', '2020-01-01'),
                   jsonb_build_object('key', 'c2', 'first_name', 'سارة', 'gender', 'female'))),
               jsonb_build_object('key', 'm2', 'source', 'outside', 'name', 'خالد سالم العلي', 'visible', false)))));
  perform pg_temp.t_is('O1 precheck: husband + existing kids + new kids all ok (no false dependency)',
    pg_temp.t_pre(c_own, rid_c), 'mother=ok,m1=ok,m2=ok,m1.kids=ok,m1.c1=ok,m1.c2=ok');
  perform pg_temp.t_is('O2 nothing left after the precheck',
    (select coalesce(mother_id::text, 'null') || '|' || coalesce(husband_id::text, 'null') from public.women_members where id = dc) || '|'
    || (select count(*) from public.profiles where father_id = hus and first_name = 'يوسف') || '|'
    || (select count(*) from public.woman_other_marriages where woman_id = dc) || '|'
    || coalesce((select mother_id::text from public.women_members where id = huss), 'null'), 'null|null|0|0|null');
  insert into public.women_members (id, first_name, full_name, gender, is_outside_family, is_married)
  values (ohm, 'ناصر', 'ناصر سالم العلي', 'male', true, true);
  update public.women_members set husband_id = ohm where id = dc;
  perform pg_temp.t_is('O3 husband fails → his children depends_failed, mother still ok',
    pg_temp.t_pre(c_own, rid_c), 'mother=ok,m1=women_has_husband,m2=ok,m1.kids=depends_failed,m1.c1=depends_failed,m1.c2=depends_failed');
  g := pg_temp.t_call(c_own, format('select public.daughter_family_for_admin(%L)::text', rid_c));
  perform set_config('request.jwt.claims', '', true);
  perform pg_temp.t_is('O3b precheck_message: null when ok, formal Arabic text with each failure code',
    (select string_agg((t.e ->> 'key') || '=' || coalesce(t.e ->> 'precheck_message', 'null'), ' | ' order by t.o)
       from jsonb_array_elements(g::jsonb -> 'items') with ordinality t(e, o) where t.e ->> 'key' in ('mother', 'm1', 'm1.kids')),
    'mother=null | m1=لها زوج مسجّل في الشجرة. | m1.kids=يتبع الزواج، والزواج لم يجتز الفحص.');
  perform set_config('family.allow_unlink', 'on', true);
  update public.women_members set husband_id = null where id = dc;
  perform set_config('family.allow_unlink', '', true);
  perform pg_temp.t_is('O4 stale edits → request_changed',
    pg_temp.t_call(c_own, format('select public.decide_daughter_family(%L, ''{}''::jsonb, 99, null)::text', rid_c)), 'ERR:request_changed');
  perform pg_temp.t_is('O5 a key without decision → decisions_incomplete',
    pg_temp.t_dec(c_own, rid_c, '{"mother":"approve","m1":"approve","m2":"approve","m1.kids":"approve","m1.c1":"approve"}'),
    'ERR:decisions_incomplete/m1.c2');
  perform pg_temp.t_is('O6 children approved, husband rejected → dependency',
    pg_temp.t_dec(c_own, rid_c, '{"mother":"approve","m1":"reject","m2":"approve","m1.kids":"approve","m1.c1":"reject","m1.c2":"reject"}'),
    'ERR:dependency/m1.kids');
  perform pg_temp.t_is('O7 note > 200 → note_too_long',
    pg_temp.t_call(c_own, format('select public.decide_daughter_family(%L, %L::jsonb, %s, %L)::text', rid_c,
      '{"mother":"approve","m1":"approve","m2":"approve","m1.kids":"approve","m1.c1":"approve","m1.c2":"approve"}',
      (select details::jsonb ->> 'edits' from public.admin_requests where id = rid_c), repeat('ا', 201))), 'ERR:note_too_long');
  perform pg_temp.t_is('O8 owner executes all', pg_temp.t_dec(c_own, rid_c, null, false), 'ok');
  perform pg_temp.t_is('O9 flags cleared', coalesce(current_setting('app.daughter_family_rpc', true), '')
                                         || coalesce(current_setting('family.request_requester', true), '')
                                         || coalesce(current_setting('family.women_requester', true), ''), '');
  select id into v from public.women_members where husband_id is null and full_name = 'خالد سالم العلي' and is_outside_family
     and id in (select husband_id from public.woman_other_marriages where woman_id = dc);
  perform pg_temp.t_is('O9b rows written: mother, husband (visible), existing son, new son (+mirror), new daughter, other marriage',
    (select (mother_id = sabah)::text || '|' || (husband_id = hus)::text || '|' || coalesce(spouse_shown, false)::text
       from public.women_members where id = dc) || '|'
    || ((select mother_id from public.women_members where id = huss) = dc)::text || '|'
    || ((select w.mother_id from public.profiles p join public.women_members w on w.id = p.id
          where p.father_id = hus and p.first_name = 'يوسف') = dc)::text || '|'
    || (select count(*) from public.women_members where parent_id = hus and mother_id = dc and first_name = 'سارة' and gender = 'female') || '|'
    || (select count(*) from public.woman_other_marriages where woman_id = dc and husband_id = v and not spouse_shown),
    'true|true|true|true|true|1|1');
  perform pg_temp.t_is('O9c request approved, draft done, items logged, «added by» = her',
    (select status from public.admin_requests where id = rid_c) || '|'
    || (select status from public.daughter_family_drafts where profile_id = dc) || '|'
    || (select count(*) || '/' || count(*) filter (where decision = 'approve') || '/' || count(result_id)
          from public.daughter_family_items where request_id = rid_c) || '|'
    || ((select added_by from private.women_added_by
          where node_id = (select id from public.women_members where parent_id = hus and first_name = 'سارة')) = dc)::text,
    'approved|done|6/6/5|true');
  perform pg_temp.t_is('O9d her notification',
    (select title || '|' || (body like 'اعتمدت الإدارة: %')::text from public.notifications
      where target_member_id = dc and request_id = rid_c), 'تم اعتماد بيانات الأسرة|true');
  perform pg_temp.t_is('O10 twice → already_handled', pg_temp.t_dec(c_own, rid_c), 'ERR:already_handled');
  delete from public.admin_requests where id = rid_c;
  perform pg_temp.t_is('O11 items log survives deleting the request',
    (select count(*) from public.daughter_family_items where request_id = rid_c)::text, '6');
  begin
    delete from public.women_members where id = v;
    g := 'deleted';
  exception when others then
    get stacked diagnostics g = pg_exception_hint;
  end;
  perform pg_temp.t_is('O12 other-marriage husband is protected from delete', g, 'family_links_protected');

  -- ═══ M) الأم من خارج العائلة مع «أمّ منفصلة» بنفس الاسم لأخيها (DD) ═══
  insert into public.women_members (id, first_name, full_name, gender) values (sep, 'هدى سالم العلي', 'هدى سالم العلي', 'female');
  update public.women_members set mother_id = sep where id = hamad;
  rid_d := private.df_uuid(pg_temp.t_submit(pg_temp.t_claims(dd), '{"v":1,"mother":{"source":"outside","name":"هدى سالم العلي"}}'));
  perform pg_temp.t_is('M1 owner executes', pg_temp.t_dec(c_own, rid_d, null, false), 'ok');
  select id into v from public.women_members where husband_id = eyad and full_name = 'هدى سالم العلي';
  perform pg_temp.t_is('M2 merged: her mother and her brother''s mother = the new wife; separate record gone; no unlink',
    (v is not null)::text || '|' || ((select mother_id from public.women_members where id = dd) = v)::text || '|'
    || ((select mother_id from public.women_members where id = hamad) = v)::text || '|'
    || (select count(*) from public.women_members where id = sep) || '|'
    || (select count(*) from public.family_link_history where member_id in (dd, hamad) and new_value is null and changed_at >= now()),
    'true|true|true|0|0');

  -- ═══ H) «زواج آخر» والزوج الأول مرفوض (DD بلا زوج مسجّل): أول زواج مقبول يصير الزوج ═══
  insert into public.profiles (id, first_name, full_name, father_id, gender, status, role, sort_order)
  values (hm, 'ماجد', 'ماجد ' || (select full_name from public.profiles where id = hus), hus, 'male', 'active', 'member', 990);
  update public.daughter_family_drafts set status = 'open', request_id = null, submitted_at = null, edits = 0, withdrawals = 0
   where profile_id = dd;
  rid_d := private.df_uuid(pg_temp.t_submit(pg_temp.t_claims(dd), jsonb_build_object('v', 1, 'marital', 'married',
             'marriages', jsonb_build_array(
               jsonb_build_object('key', 'm1', 'source', 'outside', 'name', 'سالم ناصر العلي'),
               jsonb_build_object('key', 'm2', 'source', 'family', 'man_id', hm, 'visible', true)))));
  perform pg_temp.t_is('H0 submitted: m1 husband, m2 other marriage',
    (select string_agg((t.e ->> 'key') || ':' || (t.e ->> 'type'), ',' order by t.o)
       from public.admin_requests r, jsonb_array_elements(r.details::jsonb -> 'items') with ordinality t(e, o) where r.id = rid_d),
    'm1:husband,m2:other_marriage');
  perform pg_temp.t_is('H1 precheck', pg_temp.t_pre(c_own, rid_d), 'm1=ok,m2=ok');
  perform pg_temp.t_is('H2 m1 rejected, m2 approved → executed', pg_temp.t_dec(c_own, rid_d, '{"m1":"reject","m2":"approve"}', false), 'ok');
  perform pg_temp.t_is('H3 m2 became her husband (husband_id), no other-marriage row, logged as husband, notice says «الزوج»',
    ((select husband_id from public.women_members where id = dd) = hm)::text || '|'
    || (select count(*) from public.woman_other_marriages where woman_id = dd) || '|'
    || (select string_agg(item_key || ':' || item_type || ':' || decision, ',' order by item_key)
          from public.daughter_family_items where request_id = rid_d) || '|'
    || (select (body like 'اعتمدت الإدارة: الزوج: %')::text from public.notifications where target_member_id = dd and request_id = rid_d),
    'true|0|m1:husband:reject,m2:husband:approve|true');

  -- ═══ K) حلقة في الشجرة عند التنفيذ (استدعاء مباشر: تغيّرت الشجرة بعد الإرسال) — DB زوجها مسجّل ═══
  select father_id into gf from public.profiles where id = eyad;
  insert into public.profiles (id, first_name, full_name, gender, status, role, sort_order)
  values (mg, 'تجربة', 'تجربة جد الأم المحمدعلي', 'male', 'active', 'member', 991);
  perform private.ensure_men_mirror_node(mg);   -- قبل ابنه: محفّز المرآة يكتب parent_id = mg
  insert into public.profiles (id, first_name, full_name, father_id, gender, status, role, sort_order)
  values (mu, 'تجربة', 'تجربة خال المحمدعلي', mg, 'male', 'active', 'member', 992);
  insert into public.women_members (id, first_name, full_name, gender, parent_id) values (mm, 'تجربة', 'تجربة أم المحمدعلي', 'female', mg);
  update public.women_members set mother_id = mm where id = db;   -- أمّها المسجّلة: بنت جدّها لأمها
  insert into public.profiles (id, first_name, full_name, father_id, gender, status, role, sort_order)
  values (sn, 'تجربة', 'تجربة ابن المحمدعلي', hus, 'male', 'active', 'member', 993);
  update public.women_members set mother_id = db where id = sn;   -- ابنها المسجّل
  for x in select * from (values
      ('K1 execution: her grandfather as another marriage → family_cycle',
       jsonb_build_object('key', 'm1', 'type', 'other_marriage', 'source', 'family', 'man_id', gf)),
      ('K2 execution: her father as an existing child → family_cycle',
       jsonb_build_object('key', 'm1.kids', 'type', 'children_existing', 'marriage', 'm1', 'man_id', adm2, 'ids', jsonb_build_array(eyad))),
      ('K3 execution: her maternal grandfather as husband → family_cycle',
       jsonb_build_object('key', 'm1', 'type', 'husband', 'source', 'family', 'man_id', mg)),
      ('K4 execution: her maternal uncle as another marriage → family_cycle',
       jsonb_build_object('key', 'm2', 'type', 'other_marriage', 'source', 'family', 'man_id', mu)),
      ('K5 execution: her mother as an existing child → family_cycle',
       jsonb_build_object('key', 'm1.kids', 'type', 'children_existing', 'marriage', 'm1', 'man_id', adm2, 'ids', jsonb_build_array(mm))),
      ('K6 execution: a new mother under her own registered son → family_cycle',
       jsonb_build_object('key', 'mother', 'type', 'mother', 'source', 'family_new', 'father_id', sn, 'first_name', 'تجربة'))
    ) t(tag, item) loop
    begin
      perform private.apply_daughter_family_item(
        jsonb_build_object('member_id', db, 'node_id', db, 'father_id', eyad, 'men', '{}'::jsonb), x.item, 'owner');
      g := 'applied';
    exception when others then
      get stacked diagnostics g = pg_exception_hint;
    end;
    perform pg_temp.t_is(x.tag, g, 'family_cycle');
  end loop;

  -- ═══ K7-decide) تغيّرت الشجرة بعد الإرسال: «سلمى» تحت أبي الأم المكتوبة وأمّها DB — التنفيذ كان سيربطها أمّاً لأمّها ═══
  perform set_config('family.allow_unlink', 'on', true);
  update public.women_members set mother_id = null where id = db;   -- بلا أم (أمّها المؤقتة من K)
  perform set_config('family.allow_unlink', '', true);
  perform pg_temp.t_is('K7-decide-s submit: mother «سلمى» under her maternal grandfather (no «سلمى» there yet)',
    pg_temp.t_submit(pg_temp.t_claims(db), jsonb_build_object('v', 1,
      'mother', jsonb_build_object('source', 'family_new', 'father_id', mg, 'first_name', 'سلمى'))), rid_b::text);
  perform pg_temp.t_is('K7-decide-a precheck before the tree changes → ok', pg_temp.t_pre(c_own, rid_b), 'mother=ok');
  insert into public.women_members (id, first_name, full_name, gender, parent_id, mother_id)
  values (ks, 'سلمى', 'سلمى تجربة المحمدعلي', 'female', mg, db);   -- بنتها هي
  perform pg_temp.t_is('K7-decide-b precheck now → family_cycle', pg_temp.t_pre(c_own, rid_b), 'mother=family_cycle');
  perform pg_temp.t_is('K7-decide owner decides → family_cycle on the mother item, nothing written',
    pg_temp.t_dec(c_own, rid_b) || '|' || coalesce((select mother_id::text from public.women_members where id = db), 'null')
    || '|' || coalesce((select husband_id::text from public.women_members where id = ks), 'null')
    || '|' || (select status from public.admin_requests where id = rid_b),
    'ERR:family_cycle/mother|null|null|pending');

  -- ═══ الرفض الكامل والإشعار بعده ═══
  begin
    g := pg_temp.t_call(c_adm, format('select public.reject_daughter_family(%L)::text', rid_a));
    raise exception 'iso' using errcode = 'P0098';
  exception when sqlstate 'P0098' then
    null;
  end;
  perform set_config('request.jwt.claims', '', true);
  perform pg_temp.t_is('X0 reject_daughter_family with one argument (reason optional, default null)', g,
    jsonb_build_object('ok', true, 'status', 'rejected', 'request_id', rid_a)::text);
  perform pg_temp.t_is('X1 admin rejects the whole request',
    pg_temp.t_call(c_adm, format('select public.reject_daughter_family(%L, %L)::text', rid_a, 'الاسم غير صحيح')),
    jsonb_build_object('ok', true, 'status', 'rejected', 'request_id', rid_a)::text);
  perform set_config('request.jwt.claims', '', true);
  perform pg_temp.t_is('X1b request/draft/items/notification',
    (select status || '|' || admin_reply from public.admin_requests where id = rid_a) || '|'
    || (select status || '|' || reject_reason from public.daughter_family_drafts where profile_id = da) || '|'
    || (select count(*) filter (where decision = 'reject') from public.daughter_family_items where request_id = rid_a) || '|'
    || (select title || '|' || body from public.notifications where target_member_id = da and request_id = rid_a),
    'rejected|الاسم غير صحيح|rejected|الاسم غير صحيح|1|لم تُعتمد بيانات الأسرة|يُرجى مراجعة البيانات وإرسالها من جديد.'
    || E'\n' || 'السبب: الاسم غير صحيح');
  rf := private.df_uuid(pg_temp.t_call(pg_temp.t_claims(da), 'select public.submit_daughter_family()::text')::jsonb ->> 'request_id');
  perform set_config('request.jwt.claims', '', true);
  perform pg_temp.t_is('X2 resubmit after the reject → admins notified',
    ((select count(*) from public.notifications where request_id = rf and kind = 'admin') > 0)::text, 'true');
  perform pg_temp.t_is('X3 no null title/body in this run',
    (select count(*) from public.notifications where created_at >= now() - interval '1 minute' and (btrim(title) = '' or btrim(body) = ''))::text, '0');

  -- ═══ التجربة: طلب يمسّ سجل تجربة ═══
  insert into private.test_records (id, kind, label) values (adm2, 'member', 'تجربة');
  insert into public.admin_requests (member_id, requester_id, request_type, status, details)
  values (db, db, 'lineage_request', 'pending', '{"v":1,"kind":"daughter_family","edits":0,"items":[],"x":"' || adm2 || '"}')
  returning id into rf;
  perform pg_temp.t_is('T1 request touching a test record → test_record', pg_temp.t_dec(c_own, rf), 'ERR:test_record');
  delete from private.test_records where id = adm2;
end
$test$;

do $done$
declare p int; f int; o text; m text;
begin
  select count(*) filter (where ok), count(*) filter (where not ok),
         string_agg(tag || ' ' || case when ok then '✓' else '✗(' || coalesce(got, 'null') || ')' end, E'\n' order by n)
    into p, f, o from _r;
  select string_agg(s || '=' || md5(pg_get_functiondef(s::regprocedure)), E'\n' order by s) into m
    from unnest(array['public.decide_lineage_request(uuid,text,text,uuid)', 'public.trg_family_links_protect_delete()']) s;
  raise exception 'TEST_RESULT: pass=% fail=% %', p, f, E'\n' || o || E'\nMD5\n' || m;
end
$done$;
