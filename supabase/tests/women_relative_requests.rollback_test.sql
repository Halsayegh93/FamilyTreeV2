-- تجربة 20261201150000_women_relative_requests على السيرفر الحي داخل دفعة تُلغى بالكامل.
-- التشغيل: الصق نص الترحيل ثم هذا الملف في دفعة واحدة (execute_sql). آخر سطر يرمي استثناء فيُلغى كل شي —
-- الترحيل والطلبات والسجلات والإشعارات. النتيجة في نص الخطأ: TEST_RESULT: pass=… fail=… ثم سطر لكل فحص (✓/✗).
-- C17 يفحص رقعة 20261202110000 على المنفّذ: الصق نصّي 20261202100000 و20261202110000 بعد نصّ الترحيل وقبل هذا الملف
-- (بدونهما C17 يفشل ← الثقب الحيّ ما زال مفتوحاً).
-- بعدها تأكد أن لا شيء باقٍ: لا طلب notes «women-rel-test»، لا «مريم حسن الفلاني»/«خالد محمد العلي»/«نورة»/«هيا»/
-- «سميرة خالد العلي»/«وفاء أحمد العلي» في women_members، «دلال» باسمها، زوجات إياد كما كنّ، والدوال الجديدة غير موجودة.
--
-- حالة البيانات (٢٠٢٦-١٢-٠١ بعد ١٣:٥٥): إياد 6ea5f129 له زوجة واحدة «صباح المدني» 41fc1d8f (من خارج العائلة)، أمّ
-- عبدالحميد وعبدالله وفاطمة؛ حمد c1e9e8d0 بلا أم. الفحص الأول يتحقق من هذه الحالة ويوقف التجربة إن تغيّرت.
-- الأشخاص (حقيقيون — يُلغى كل شي): مقدّمة الطلبات فاطمة f262877d (عضو مفعّل، عقدتها da1b7c3e، بلا زوج). القرار من
-- المالك 88d7b2f2. عضو رجل للدوال الذاتية eae3cbd6. بنات بلا زوج: أفنان 06ebbbce (أبوها 61d3aff4)، حوراء 9e5970f4
-- (أبوها 400adbc3)، فاطمة 5647e1da، رتاج 865ffb35 (أبوها اسامه 242a7a44 وزوجته «منى…»)، فرح bb2363f7 (أبوها 4bafd549).
-- متزوجة من غيره: أنيسة 0f6537cf (أبوها e9953bc1). أنثى بلا أب: ed29cdd0 (زوجها 95fe07ca). رجل من خارج العائلة 7c9759e4.
-- رجال بلا أم وآباؤهم بلا زوجات: علي 005a8da5 (أبوه 770c8af8)، علي 008b07e5 (أبوه 76cd571a)، علي 00ff2081 (أبوه 80162b42).
-- أسماء قديمة قصيرة من خارج العائلة: «دلال» ce837bce، «رباب» 460b2644.
-- by: f = فاطمة بجلسة عضو (يمر بالحارس وحدّ الطلبات)، owner = المالك، sys = إدراج صيانة (خارج الحارس) باسم المالك —
-- لحالات التنفيذ المرفوض، حتى لا تتجاوز طلبات فاطمة حدّ «تعديل الشجرة» (٢٠ في الساعة). القبول دائماً من المالك.
do $test$
declare
  c_f     constant text := '{"sub":"f262877d-420f-4dc9-9cf9-f26551af8789","role":"authenticated","app_metadata":{"profile_id":"f262877d-420f-4dc9-9cf9-f26551af8789"}}';
  c_owner constant text := '{"sub":"88d7b2f2-aca2-4705-952e-b863def266f8","role":"authenticated","app_metadata":{"profile_id":"88d7b2f2-aca2-4705-952e-b863def266f8"}}';
  c_m     constant text := '{"sub":"eae3cbd6-3c35-4e61-ab18-929c70394a4d","role":"authenticated","app_metadata":{"profile_id":"eae3cbd6-3c35-4e61-ab18-929c70394a4d"}}';
  v_f      constant uuid := 'f262877d-420f-4dc9-9cf9-f26551af8789';
  v_owner  constant uuid := '88d7b2f2-aca2-4705-952e-b863def266f8';
  eyad     constant uuid := '6ea5f129-03c1-4171-8430-87d708f6cd9c';
  sabah    constant uuid := '41fc1d8f-e5a6-405d-bb00-3584df338c6e';
  fnode    constant uuid := 'da1b7c3e-cd1e-40ae-b626-54e4ad3075f3';
  hamad    constant uuid := 'c1e9e8d0-b250-4a41-9381-a34298035c3f';
  abdullah constant uuid := '6f934644-a496-4916-a039-45df83a06401';
  afnan    constant uuid := '06ebbbce-5069-4cc5-b149-7006cf391064';
  afnan_f  constant uuid := '61d3aff4-f0af-4b34-8cd2-2a7097589589';
  hawra    constant uuid := '9e5970f4-5805-4cae-8e5c-e0e82ee30961';
  hawra_f  constant uuid := '400adbc3-b283-4cfb-8b1c-c3719a1f2580';
  fatma2   constant uuid := '5647e1da-7f9a-4e78-9d19-788bb762b8ae';
  retaj    constant uuid := '865ffb35-8aac-4981-b699-0ac6e484b23e';
  retaj_f  constant uuid := '242a7a44-432a-46b9-b5af-6003b3ff9db3';
  farah    constant uuid := 'bb2363f7-14b1-40d7-ae1a-9c4a7e6e98e0';
  farah_f  constant uuid := '4bafd549-6673-4a3f-b9f2-e6fcc2718c03';
  anisa    constant uuid := '0f6537cf-3ad7-4804-af27-19053a0bde36';
  anisa_f  constant uuid := 'e9953bc1-ae72-43e2-acf9-2ee2a71438f9';
  noparent constant uuid := 'ed29cdd0-2520-463e-9bc6-5bf0cf7a87e3';
  noparent_h constant uuid := '95fe07ca-8380-47a1-8d1e-2236102e058e';
  outman   constant uuid := '7c9759e4-ab52-43d0-b727-6e68c24b5133';
  ali_a    constant uuid := '005a8da5-a539-4898-9151-095b71f55ccf';
  ali_a_f  constant uuid := '770c8af8-f925-47d9-a05e-532eed62f21e';
  ali_c    constant uuid := '008b07e5-401d-42c8-aa11-ac811e84dce5';
  ali_c_f  constant uuid := '76cd571a-0dff-46cf-804e-0dc32bb09049';
  ali_d    constant uuid := '00ff2081-9284-423e-8b51-0e42878a6a25';
  ali_d_f  constant uuid := '80162b42-1797-4103-a39d-9b01b6bd9091';
  dalal    constant uuid := 'ce837bce-bd71-42b1-a5c0-2665c3356412';
  rabab    constant uuid := '460b2644-e818-4228-a9be-9d13bf3c9aaa';
  rnd      constant uuid := '00000000-0000-4000-8000-0000000000aa';
  ali_m    constant uuid := 'eae3cbd6-3c35-4e61-ab18-929c70394a4d';   -- العضو (c_m)
  afnan_bro constant uuid := '77a6c40d-5de7-40fb-bb2f-6832aa2c11f3';  -- أخو أفنان
  suad     constant uuid := '4bd3570c-5b3e-4951-a23f-edfdf748e7b6';   -- «سعاد الصالح» من خارج العائلة
  suad_h   constant uuid := '499f1507-a187-48ab-b08c-77a110d1e482';   -- زوجها
  aunt_node constant uuid := 'ed84f5c9-8827-42b4-8ab1-b13ac60f49fa';  -- محمد بن حسن
  aunt     constant uuid := 'cf77d7f3-1145-4640-bfec-e71441786947';   -- «ام الخير» عمّته (أخت أبيه حسن)
  src      text;
  wj       jsonb;
  v2       uuid;
  three_msg constant text := 'اكتب الاسم الثلاثي — الاسم واسم الأب والعائلة.';
  cases    jsonb;
  c        jsonb;
  d        jsonb;
  rid      uuid;
  ins      text;
  dec      text;
  h        text;
  m        text;
  res      jsonb;
  ok       boolean;
  pass     int := 0;
  fail     int := 0;
  out      text := '';
  x        record;
  v        uuid;
  n        int;
  n0       int;
  eyad_wives0      int;
  hawra_daughters0 int;
  retaj_f_max0     int;
  afnan_f_max0     int;
begin
  -- ═══ P) الحالة المتوقعة قبل التجربة ═══
  if (select husband_id from public.women_members where id = sabah) is distinct from eyad
     or (select mother_id from public.women_members where id = fnode) is distinct from sabah
     or (select mother_id from public.women_members where id = hamad) is not null
     or (select husband_id from public.women_members where id = fnode) is not null
     or (select husband_id from public.women_members where id = retaj) is not null
     or (select mother_id from public.women_members where id = retaj) is not null
     or exists (select 1 from public.women_members where id in (afnan, hawra, fatma2, farah) and husband_id is not null)
     or exists (select 1 from public.women_members where id in (ali_a, ali_c, ali_d) and mother_id is not null)
     or exists (select 1 from public.women_members where husband_id in (ali_a_f, ali_c_f, ali_d_f, ali_c))
     or not exists (select 1 from public.women_members where husband_id = retaj_f and first_name like 'منى%')
     or not exists (select 1 from public.women_members where id = dalal and btrim(full_name) = 'دلال' and is_outside_family)
     or not exists (select 1 from public.women_members where id = rabab and btrim(full_name) = 'رباب' and is_outside_family) then
    raise exception 'TEST_RESULT: PRECONDITION_CHANGED — live data moved; update the people in this test';
  end if;
  select count(*) into eyad_wives0 from public.women_members where husband_id = eyad;
  select count(*) into hawra_daughters0 from public.women_members where parent_id = hawra_f;
  select coalesce(max(sort_order), -1) into retaj_f_max0 from public.women_members where parent_id = retaj_f;
  select coalesce(max(sort_order), -1) into afnan_f_max0 from public.women_members where parent_id = afnan_f;

  -- ═══ N) الاسم الثلاثي: أجزاء الاسم (قاعدة العيّنة ٢٠٢٦-١٢-٠١)، والدالة المساعدة، ودوال «عائلتي» ═══
  -- البادئات «عبد/أبو/ابو/بو/آل/بن» (والمتتالية كلها) + أول كلمة بعدها جزء، «المحمد علي» جزء، ولا التصاق لـ«ال…»
  for x in select * from (values
      ('N0a',  'هند',                          1),
      ('N0b',  '  هند   سالم  ',                2),
      ('N0c',  'محمد عبد الله',                 2),
      ('N0d',  'زين العابدين علي',              3),   -- كانت ٢ بالتصاق «ال…»
      ('N0e',  'عبد الله محمد العلي',           3),
      ('N0f',  'صباح علي الصايغ',               3),
      ('N0g',  'علي صلاح المحمد علي',           3),
      ('N0h',  'هند' || chr(160) || 'سالم العلي', 3),
      ('N0i',  '',                             0),
      ('N0j',  '   ',                          0),
      ('N0k',  null,                           0),
      ('N0l',  'زين العابدين',                  2),
      ('N0m',  'خالد عبدالله الموسى',           3),
      ('N0n',  'حسن الموسى',                    2),
      ('N0o',  'عبد الله محمد',                 2),
      ('N0p',  'محمد بن راشد آل مكتوم',         3),
      ('N0q',  'سعد آل مكتوم',                  2),   -- كانت ٣
      ('N0r',  'سعد بن راشد',                   2),   -- كانت ٣
      ('N0s',  'سعد أبو ناصر',                  2),
      ('N0t',  'سعد ابو ناصر العلي',            3),
      ('N0u',  'سعد بو ناصر',                   2),
      ('N0v',  'محمد عبد',                      2),   -- البادئة الأخيرة جزء وحدها
      ('N0w',  'محمد صالح آل',                  3),
      ('N0x',  'بن',                            1),
      ('N0y',  'محمد ال سعيد',                  3),   -- «ال» وحدها ليست بادئة
      -- البادئات المتتالية تلتصق كلها بأول كلمة بعدها (قرار ٢٠٢٦-١٢-٠٢)
      ('N0za', 'سعد بن عبد الله',               2),
      ('N0zb', 'محمد بن عبد الله آل سعيد',      3),
      ('N0zc', 'أبو عبد الله',                  1),
      ('N0zd', 'محمد بن عبد',                   2),   -- سلسلة البادئات في الآخر جزء واحد
      ('N0ze', 'بو عبد الرحمن محمد العلي',      3),
      -- «ابن/إبن/بنت/أم/ام» بادئات، والرموز والتطويل تُحذف، والكلمة جزء إن فيها حرف (مراجعة ٢٠٢٦-١٢-٠٢)
      ('N0zf', 'محمد ابن راشد',                 2),
      ('N0zg', 'محمد إبن راشد العلي',           3),
      ('N0zh', 'نورة بنت سعد',                  2),
      ('N0zi', 'أم خالد العلي',                 2),
      ('N0zj', 'ام الخير محمد علي',             3),
      ('N0zk', 'هند - العلي',                   2),
      ('N0zl', 'هند . .',                       1),
      ('N0zm', 'هنـــد العلي',                  2),
      ('N0zn', 'هند 3 العلي',                   2),
      ('N0zo', '- . ـ',                         0)
    ) t(tag, nm, expect) loop
    n := private.name_unit_count(x.nm);
    ok := n = x.expect;
    if ok then pass := pass + 1; else fail := fail + 1; end if;
    out := out || x.tag || ' name_unit_count(«' || coalesce(x.nm, 'null') || '»)=' || x.expect || ' '
               || case when ok then '✓' else '✗(' || coalesce(n::text, 'null') || ')' end || E'\n';
  end loop;

  for x in select * from (values
      ('N1 member «هند»',               c_m,     'هند',                 'name_needs_three_parts'),
      ('N1b member «هند سالم»',         c_m,     'هند سالم',            'name_needs_three_parts'),
      ('N1c member «محمد عبد الله»',    c_m,     'محمد عبد الله',       'name_needs_three_parts'),
      ('N1d member «زين العابدين» (2 parts)', c_m, 'زين العابدين',      'name_needs_three_parts'),
      ('N1e member «حسن الموسى»',       c_m,     'حسن الموسى',          'name_needs_three_parts'),
      ('N1f member «عبد الله محمد»',    c_m,     'عبد الله محمد',       'name_needs_three_parts'),
      ('N1g member «سعد آل مكتوم»',     c_m,     'سعد آل مكتوم',        'name_needs_three_parts'),
      ('N1h member «سعد بن راشد»',      c_m,     'سعد بن راشد',         'name_needs_three_parts'),
      ('N1i member «سعد بن عبد الله»',  c_m,     'سعد بن عبد الله',     'name_needs_three_parts'),
      ('N1j member «نورة بنت سعد»',     c_m,     'نورة بنت سعد',        'name_needs_three_parts'),
      ('N1k member «هند - العلي»',      c_m,     'هند - العلي',         'name_needs_three_parts'),
      ('N2 member three parts',          c_m,     'هند سالم العلي',      'ok'),
      ('N2b member «عبد الله محمد العلي»', c_m,   'عبد الله محمد العلي', 'ok'),
      ('N2c member «زين العابدين علي» (3 parts)', c_m, 'زين العابدين علي', 'ok'),
      ('N2d member «خالد عبدالله الموسى»', c_m,   'خالد عبدالله الموسى', 'ok'),
      ('N2e member «محمد بن راشد آل مكتوم»', c_m, 'محمد بن راشد آل مكتوم', 'ok'),
      ('N2f member «محمد بن عبد الله آل سعيد»', c_m, 'محمد بن عبد الله آل سعيد', 'ok'),
      ('N3 owner «هند» (staff bound)',  c_owner, 'هند',                 'name_needs_three_parts'),
      ('N3b server no user «هند»',      '',      'هند',                 'ok')
    ) t(tag, claims, nm, expect) loop
    begin
      perform set_config('request.jwt.claims', x.claims, true);
      perform private.assert_outside_name_parts(x.nm);
      dec := 'ok';
    exception when others then
      get stacked diagnostics h = pg_exception_hint, m = message_text;
      dec := coalesce(nullif(h, ''), 'ERR:' || m);
      if h = 'name_needs_three_parts' and m <> three_msg then dec := 'ERR:wrong message'; end if;
    end;
    ok := dec = x.expect;
    if ok then pass := pass + 1; else fail := fail + 1; end if;
    out := out || x.tag || ' ' || case when ok then '✓' else '✗(' || dec || ')' end || E'\n';
  end loop;

  -- دوال «عائلتي» بجلسة العضو / فاطمة / المالك: [رمز، جلسة، نداء، المتوقع]
  for x in select * from (values
      ('N4 member add_self_wife(هند سالم)',         c_m,     'select public.add_self_wife(''هند سالم'', false)',                         'name_needs_three_parts'),
      ('N5 member add_self_wife(هند سالم العلي)',   c_m,     'select public.add_self_wife(''هند سالم العلي'', false)',                   'ok'),
      ('N6 member add_self_mother(نوال)',           c_m,     'select public.add_self_mother(''نوال'')',                                  'name_needs_three_parts'),
      ('N7 woman set_husband(null,سعد ناصر)',       c_f,     'select public.women_family_set_husband(null, ''سعد ناصر'', false, false)', 'name_needs_three_parts'),
      ('N8 woman set_husband(null,سعد ناصر العلي)', c_f,     'select public.women_family_set_husband(null, ''سعد ناصر العلي'', false, false)', 'ok'),
      ('N9 owner add_self_wife(هند)',               c_owner, 'select public.add_self_wife(''هند'', false)',                              'name_needs_three_parts'),
      ('N9b owner add_self_wife(هند سالم العلي)',   c_owner, 'select public.add_self_wife(''هند سالم العلي'', false)',                   'ok')
    ) t(tag, claims, q, expect) loop
    begin
      perform set_config('request.jwt.claims', x.claims, true);
      set local role authenticated;
      execute x.q;
      reset role;
      dec := 'ok';
    exception when others then
      get stacked diagnostics h = pg_exception_hint, m = message_text;
      dec := coalesce(nullif(h, ''), 'ERR:' || m);
    end;
    ok := dec = x.expect;
    if ok then pass := pass + 1; else fail := fail + 1; end if;
    out := out || x.tag || ' ' || case when ok then '✓' else '✗(' || dec || ')' end || E'\n';
  end loop;
  perform set_config('request.jwt.claims', '', true);

  -- ═══ G/E/F) الطلبات: الإدراج (الحارس) ثم القبول من المالك (التنفيذ) ═══
  -- t: الرمز، by: f|owner|sys، m: المرساة member_id، w: details.women، ins: المتوقع عند الإدراج (ok افتراضاً)،
  -- dec: المتوقع عند القبول (غيابه = لا قبول)
  -- ═══ C) مراجعة المنتقد ٢٠٢٦-١٢-٠٢: فحوصه التي اخترقت (critic_probe.sql) صارت حالات رفض، وحالة لكل بند ═══
  -- C1/C2 (بند ١): طلبات تمسّ المالك عبر المرجع — العضو يزوّر family_new بـ fatherId = المالك، و husband بـ manId = المالك
  perform set_config('request.jwt.claims', c_m, true);
  set local role authenticated;
  insert into public.admin_requests (member_id, requester_id, request_type, details)
  values (ali_m, ali_m, 'tree_edit', jsonb_build_object('v', 3, 'action', 'add', 'targetMemberId', ali_m, 'parentMemberId', ali_m,
          'notes', 'review-test', 'women', jsonb_build_object('kind', 'wife', 'source', 'family_new', 'nodeId', ali_m,
          'fatherId', v_owner, 'name', 'نورة'))::text)
  returning id into rid;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  insert into public.admin_requests (member_id, requester_id, request_type, details)
  values (afnan_f, ali_m, 'tree_edit', jsonb_build_object('v', 3, 'action', 'add', 'targetMemberId', afnan_f, 'parentMemberId', afnan_f,
          'notes', 'review-test', 'women', jsonb_build_object('kind', 'husband', 'source', 'existing', 'nodeId', afnan,
          'manId', v_owner))::text)
  returning id into v2;
  perform set_config('request.jwt.claims', c_owner, true);
  for x in select * from (values
      ('C1a member forged fatherId=OWNER: decider(monitor)',
       'select private.assert_admin_request_decider(''' || rid || ''', ''monitor'')', 'protected_target'),
      ('C1b member forged fatherId=OWNER: decider(admin)',
       'select private.assert_admin_request_decider(''' || rid || ''', ''admin'')', 'protected_target'),
      ('C1c member forged fatherId=OWNER: decider(owner)',
       'select private.assert_admin_request_decider(''' || rid || ''', ''owner'')', 'ok'),
      ('C1d member forged fatherId=OWNER: apply(monitor)',
       'select private.apply_women_request(' || quote_literal(jsonb_build_object('kind', 'wife', 'source', 'family_new', 'nodeId', ali_m,
         'fatherId', v_owner, 'name', 'نورة')::text) || '::jsonb, ''monitor'')', 'protected_target'),
      ('C2a manId=OWNER: decider(monitor)',
       'select private.assert_admin_request_decider(''' || v2 || ''', ''monitor'')', 'protected_target'),
      ('C2b manId=OWNER: apply(monitor)',
       'select private.apply_women_request(' || quote_literal(jsonb_build_object('kind', 'husband', 'source', 'existing', 'nodeId', afnan,
         'manId', v_owner)::text) || '::jsonb, ''monitor'')', 'protected_target'),
      -- بند ٣: لا أخ زوجاً، ولا عمّة أمّاً أو زوجة
      ('C3 her brother as husband',
       'select private.apply_women_request(' || quote_literal(jsonb_build_object('kind', 'husband', 'source', 'existing', 'nodeId', afnan,
         'manId', afnan_bro)::text) || '::jsonb, ''owner'')', 'women_circular'),
      ('C4 his aunt as mother',
       'select private.apply_women_request(' || quote_literal(jsonb_build_object('kind', 'mother', 'source', 'existing_family',
         'nodeId', aunt_node, 'motherId', aunt)::text) || '::jsonb, ''owner'')', 'women_circular'),
      ('C4b his aunt as wife',
       'select private.apply_women_request(' || quote_literal(jsonb_build_object('kind', 'wife', 'source', 'existing',
         'nodeId', aunt_node, 'womanId', aunt)::text) || '::jsonb, ''owner'')', 'women_circular'),
      -- بند ٤: تصحيح حرف في اسم قديم من كلمتين يمرّ (كان يُرفض)
      ('C5 edit_name typo on 2-word outside name «سعاد الصالح»',
       'select private.apply_women_request(' || quote_literal(jsonb_build_object('kind', 'edit_name', 'nodeId', suad,
         'name', 'سعادة')::text) || '::jsonb, ''owner'')', 'ok')
    ) t(tag, q, expect) loop
    begin
      execute x.q;
      dec := 'ok';
      raise exception 'undo';
    exception when others then
      get stacked diagnostics h = pg_exception_hint, m = message_text;
      if m <> 'undo' then dec := coalesce(nullif(h, ''), 'ERR:' || m); end if;
    end;
    ok := dec = x.expect;
    if ok then pass := pass + 1; else fail := fail + 1; end if;
    out := out || x.tag || ' ' || case when ok then '✓' else '✗(' || dec || ')' end || E'\n';
  end loop;

  -- C6 (بند ٢): زوجة ثانية «سعاد محمد الكندري» ≠ «سعاد الصالح» — تُضاف ولا تُبتلع
  begin
    res := private.apply_women_request(jsonb_build_object('kind', 'wife', 'source', 'outside', 'nodeId', suad_h,
             'name', 'سعاد محمد الكندري'), 'owner');
    dec := case when (res->>'id')::uuid <> suad and res->>'body' like 'تمت إضافة%' then 'ok' else 'swallowed:' || coalesce(res->>'body', '') end;
    raise exception 'undo';
  exception when others then
    get stacked diagnostics h = pg_exception_hint, m = message_text;
    if m <> 'undo' then dec := coalesce(nullif(h, ''), 'ERR:' || m); end if;
  end;
  ok := dec = 'ok';
  if ok then pass := pass + 1; else fail := fail + 1; end if;
  out := out || 'C6 different outside wife same first name is added ' || case when ok then '✓' else '✗(' || dec || ')' end || E'\n';

  -- C7 (بند ١): أسماء details.women من السيرفر، وما أرسله التطبيق يُمسح
  begin
    perform set_config('request.jwt.claims', c_f, true);
    set local role authenticated;
    insert into public.admin_requests (member_id, requester_id, request_type, details)
    values (eyad, v_f, 'tree_edit', jsonb_build_object('v', 3, 'action', 'add', 'targetMemberId', upper(eyad::text),
            'parentMemberId', upper(eyad::text), 'notes', 'review-names', 'women', jsonb_build_object('kind', 'wife',
            'source', 'existing', 'nodeId', eyad, 'womanId', afnan, 'nodeName', 'مزوّر', 'personName', 'مزوّر', 'extraName', 'x'))::text)
    returning id into v;
    reset role;
    select r0.details::jsonb->'women' into wj from public.admin_requests r0 where r0.id = v;
    dec := case when wj->>'nodeName' = private.women_display_name(eyad) and wj->>'personName' = private.women_display_name(afnan)
                     and not wj ? 'extraName' and wj->>'womanId' = afnan::text and wj->>'kind' = 'wife' then 'ok'
                else 'ERR:' || coalesce(wj::text, 'null') end;
    raise exception 'undo';
  exception when others then
    get stacked diagnostics h = pg_exception_hint, m = message_text;
    if m <> 'undo' then dec := coalesce(nullif(h, ''), 'ERR:' || m); end if;
  end;
  ok := dec = 'ok';
  if ok then pass := pass + 1; else fail := fail + 1; end if;
  out := out || 'C7 server names in details.women (app names dropped) ' || case when ok then '✓' else '✗(' || dec || ')' end || E'\n';

  -- C8 (بند ١): «ابن/بنت» القديم تحت زوج العقدة: زوجة للمالك ← المقرِّر (مراقب) يرفض
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into public.women_members (first_name, full_name, gender, husband_id, is_married, sort_order)
    values ('تجربة', 'تجربة زوجة العلي', 'female', v_owner, true, 0)
    returning id into v;
    insert into public.admin_requests (member_id, requester_id, request_type, details)
    values (v_owner, ali_m, 'tree_edit', jsonb_build_object('v', 3, 'action', 'add', 'targetMemberId', v_owner, 'parentMemberId', v_owner,
            'notes', 'review-test', 'women', jsonb_build_object('kind', 'child', 'nodeId', v, 'name', 'ريم', 'gender', 'female'))::text)
    returning id into rid;
    perform private.assert_admin_request_decider(rid, 'monitor');
    dec := 'ok';
    raise exception 'undo';
  exception when others then
    get stacked diagnostics h = pg_exception_hint, m = message_text;
    if m <> 'undo' then dec := coalesce(nullif(h, ''), 'ERR:' || m); end if;
  end;
  ok := dec = 'protected_target';
  if ok then pass := pass + 1; else fail := fail + 1; end if;
  out := out || 'C8 old child kind under OWNER (via his wife): decider(monitor) ' || case when ok then '✓' else '✗(' || dec || ')' end || E'\n';

  -- C9-C11 (بند ٢): البنت — التباس، المخفية، المتوفاة (بنات «لمى» مؤقتة تحت أبي رتاج، تُلغى بعد كل حالة)
  for x in select * from (values
      ('C9 two unmarried «لمى» → women_ambiguous', 'two', false, 'women_ambiguous'),
      ('C10 hidden «لمى» is not linked (new added)', 'hidden', false, 'added'),
      ('C11 deceased «لمى» not linked for a living wife', 'dead', false, 'added'),
      ('C11b deceased «لمى» linked when the request is deceased', 'dead', true, 'linked')
    ) t(tag, setup, req_dead, expect) loop
    begin
      perform set_config('request.jwt.claims', '', true);
      insert into public.women_members (first_name, full_name, parent_id, gender, sort_order, is_hidden_from_tree, is_deceased)
      values ('لمى', 'لمى تجربة', retaj_f, 'female', 90, x.setup = 'hidden', x.setup = 'dead')
      returning id into v;
      if x.setup = 'two' then
        insert into public.women_members (first_name, full_name, parent_id, gender, sort_order)
        values ('لمى', 'لمى تجربة', retaj_f, 'female', 91);
      end if;
      perform set_config('request.jwt.claims', c_owner, true);
      res := private.apply_women_request(jsonb_build_object('kind', 'wife', 'source', 'family_new', 'nodeId', eyad,
               'fatherId', retaj_f, 'name', 'لمى', 'deceased', x.req_dead), 'owner');
      dec := case when (res->>'id')::uuid = v and res->>'body' like 'تم ربط%' then 'linked'
                  when (res->>'id')::uuid <> v and res->>'body' like 'تمت إضافة%' then 'added'
                  else 'other:' || coalesce(res->>'body', '') end;
      raise exception 'undo';
    exception when others then
      get stacked diagnostics h = pg_exception_hint, m = message_text;
      if m <> 'undo' then dec := coalesce(nullif(h, ''), 'ERR:' || m); end if;
    end;
    ok := dec = x.expect;
    if ok then pass := pass + 1; else fail := fail + 1; end if;
    out := out || x.tag || ' ' || case when ok then '✓' else '✗(' || dec || ')' end || E'\n';
  end loop;

  -- C12 (بند ٥): أقفال الأب في المنفّذ (قبولان معاً) — فحص نصّ الدالة
  -- ═══ مراجعة ٢ (٢٠٢٦-١٢-٠٢) ═══
  -- C7b/C7c (بند ٤): أسماء ما يحتاجه النوع فقط، والمخفي «—»
  for x in select * from (values
      ('C7b outside wife: stray womanId/fatherId get no names', 'stray'),
      ('C7c wife/existing with a hidden daughter → personName «—»', 'hidden')
    ) t(tag, setup) loop
    begin
      perform set_config('request.jwt.claims', '', true);
      insert into public.women_members (first_name, full_name, parent_id, gender, sort_order, is_hidden_from_tree)
      values ('مخفية', 'مخفية تجربة', retaj_f, 'female', 92, true)
      returning id into v2;
      perform set_config('request.jwt.claims', c_f, true);
      set local role authenticated;
      insert into public.admin_requests (member_id, requester_id, request_type, details)
      values (eyad, v_f, 'tree_edit', jsonb_build_object('v', 3, 'action', 'add', 'targetMemberId', upper(eyad::text),
              'parentMemberId', upper(eyad::text), 'notes', 'review-names', 'women',
              case when x.setup = 'stray'
                   then jsonb_build_object('kind', 'wife', 'source', 'outside', 'nodeId', eyad, 'name', 'مريم حسن الفلاني',
                                           'womanId', afnan, 'fatherId', v_owner)
                   else jsonb_build_object('kind', 'wife', 'source', 'existing', 'nodeId', eyad, 'womanId', v2) end)::text)
      returning id into v;
      reset role;
      select r0.details::jsonb->'women' into wj from public.admin_requests r0 where r0.id = v;
      dec := case when x.setup = 'stray' and wj->>'nodeName' = private.women_display_name(eyad)
                       and not wj ? 'personName' and not wj ? 'fatherName' then 'ok'
                  when x.setup = 'hidden' and wj->>'personName' = '—' and wj->>'nodeName' = private.women_display_name(eyad) then 'ok'
                  else 'ERR:' || coalesce(wj::text, 'null') end;
      raise exception 'undo';
    exception when others then
      get stacked diagnostics h = pg_exception_hint, m = message_text;
      if m <> 'undo' then dec := coalesce(nullif(h, ''), 'ERR:' || m); end if;
    end;
    ok := dec = 'ok';
    if ok then pass := pass + 1; else fail := fail + 1; end if;
    out := out || x.tag || ' ' || case when ok then '✓' else '✗(' || dec || ')' end || E'\n';
  end loop;

  -- C13 (بند ٣): manId = صاحب الطلب — المقرِّر (مراقب) يقبل، والمنفّذ (مراقب) بعده يقبل أيضاً (يستثنيه كالمقرِّر)
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into public.admin_requests (member_id, requester_id, request_type, details)
    values (farah_f, ali_m, 'tree_edit', jsonb_build_object('v', 3, 'action', 'add', 'targetMemberId', farah_f,
            'parentMemberId', farah_f, 'notes', 'review-test', 'women', jsonb_build_object('kind', 'husband',
            'source', 'existing', 'nodeId', farah, 'manId', ali_m))::text)
    returning id into rid;
    perform set_config('request.jwt.claims', c_owner, true);
    perform private.assert_admin_request_decider(rid, 'monitor');
    res := private.apply_women_request(jsonb_build_object('kind', 'husband', 'source', 'existing', 'nodeId', farah,
             'manId', ali_m), 'monitor');
    dec := case when res->>'body' like 'تم ربط%' and coalesce(current_setting('family.women_requester', true), '') = ''
                then 'ok' else 'other:' || coalesce(res->>'body', '') end;
    raise exception 'undo';
  exception when others then
    get stacked diagnostics h = pg_exception_hint, m = message_text;
    if m <> 'undo' then dec := coalesce(nullif(h, ''), 'ERR:' || m); end if;
  end;
  ok := dec = 'ok';
  if ok then pass := pass + 1; else fail := fail + 1; end if;
  out := out || 'C13 manId = requester: decider(monitor) then apply(monitor) both pass ' || case when ok then '✓' else '✗(' || dec || ')' end || E'\n';
  -- C13b: المنفّذ وحده بلا مقرِّر (طبقة الدفاع الثانية) يرفض — لا استثناء بلا صاحب طلب
  begin
    res := private.apply_women_request(jsonb_build_object('kind', 'husband', 'source', 'existing', 'nodeId', farah,
             'manId', ali_m), 'monitor');
    dec := 'ok';
    raise exception 'undo';
  exception when others then
    get stacked diagnostics h = pg_exception_hint, m = message_text;
    if m <> 'undo' then dec := coalesce(nullif(h, ''), 'ERR:' || m); end if;
  end;
  ok := dec = 'protected_target';
  if ok then pass := pass + 1; else fail := fail + 1; end if;
  out := out || 'C13b apply(monitor) without the decider still protects ' || case when ok then '✓' else '✗(' || dec || ')' end || E'\n';

  -- C14 (بند ٥): طلب يُدرجه أحد الإدارة (خروج الحارس المبكر) تُكتب أسماؤه من السيرفر أيضاً
  begin
    perform set_config('request.jwt.claims', c_owner, true);
    set local role authenticated;
    insert into public.admin_requests (member_id, requester_id, request_type, details)
    values (eyad, v_owner, 'tree_edit', jsonb_build_object('v', 3, 'action', 'add', 'targetMemberId', upper(eyad::text),
            'parentMemberId', upper(eyad::text), 'notes', 'review-names', 'women', jsonb_build_object('kind', 'wife',
            'source', 'existing', 'nodeId', eyad, 'womanId', afnan, 'nodeName', 'مزوّر', 'personName', 'مزوّر'))::text)
    returning id into v;
    reset role;
    select r0.details::jsonb->'women' into wj from public.admin_requests r0 where r0.id = v;
    dec := case when wj->>'nodeName' = private.women_display_name(eyad) and wj->>'personName' = private.women_display_name(afnan)
                then 'ok' else 'ERR:' || coalesce(wj::text, 'null') end;
    raise exception 'undo';
  exception when others then
    get stacked diagnostics h = pg_exception_hint, m = message_text;
    if m <> 'undo' then dec := coalesce(nullif(h, ''), 'ERR:' || m); end if;
  end;
  ok := dec = 'ok';
  if ok then pass := pass + 1; else fail := fail + 1; end if;
  out := out || 'C14 staff-inserted request gets server names ' || case when ok then '✓' else '✗(' || dec || ')' end || E'\n';

  -- C15 (مراجعة ٣): طلب بلا حارس (يُدرجه أحد الإدارة) بميلاد 1990/05/01 يضيف بنتاً زوجةً للمالك — المقرِّر والمنفّذ يرفضان
  perform set_config('request.jwt.claims', '', true);
  wj := jsonb_build_object('kind', 'wife', 'source', 'family_new', 'nodeId', v_owner, 'fatherId', retaj_f, 'name', 'لمى',
                           'birth', '1990/05/01');
  insert into public.admin_requests (member_id, requester_id, request_type, details)
  values (v_owner, ali_m, 'tree_edit', jsonb_build_object('v', 3, 'action', 'add', 'targetMemberId', v_owner,
          'parentMemberId', v_owner, 'notes', 'review-test', 'women', wj)::text)
  returning id into rid;
  for x in select * from (values
      ('C15a bad birth «1990/05/01»: decider(monitor)', 'select private.assert_admin_request_decider(''' || rid || ''', ''monitor'')'),
      ('C15b bad birth «1990/05/01»: apply(monitor)', 'select private.apply_women_request(' || quote_literal(wj::text) || '::jsonb, ''monitor'')')
    ) t(tag, q) loop
    begin
      execute x.q;
      dec := 'ok';
      raise exception 'undo';
    exception when others then
      get stacked diagnostics h = pg_exception_hint, m = message_text;
      if m <> 'undo' then dec := coalesce(nullif(h, ''), 'ERR:' || m); end if;
    end;
    ok := dec = 'bad_payload';
    if ok then pass := pass + 1; else fail := fail + 1; end if;
    out := out || x.tag || ' ' || case when ok then '✓' else '✗(' || dec || ')' end || E'\n';
  end loop;
  -- C16 (مراجعة ٣): المقرِّر يصفّر family.women_requester لكل طلب (طلب بلا شجرة النساء)
  insert into public.admin_requests (member_id, requester_id, request_type, details)
  values (eyad, ali_m, 'tree_edit', jsonb_build_object('v', 3, 'action', 'add', 'notes', 'review-test')::text)
  returning id into rid;
  perform set_config('family.women_requester', ali_m::text, true);
  perform private.assert_admin_request_decider(rid, 'owner');
  ok := coalesce(current_setting('family.women_requester', true), '') = '';
  if ok then pass := pass + 1; else fail := fail + 1; end if;
  out := out || 'C16 decider resets the requester marker on a non-women request ' || case when ok then '✓' else '✗' end || E'\n';

  src := pg_get_functiondef('private.apply_women_relative_request(jsonb,text)'::regprocedure);
  ok := (length(src) - length(replace(src, 'select * into f from public.women_members where id = ref_id for update', '')))
          / length('select * into f from public.women_members where id = ref_id for update') = 2
        and position('where x.id = fa for update' in src) > 0;
  if ok then pass := pass + 1; else fail := fail + 1; end if;
  out := out || 'C12 father rows locked (family_new ×2, mother fa) ' || case when ok then '✓' else '✗' end || E'\n';
  perform set_config('request.jwt.claims', '', true);

  -- C17 (رقعة 20261202110000): «الأم» من العائلة لرتاج تحت عبدالله بالاسم «تجربة»، وتحته «تجربة» بلا زوج
  -- (مؤقتة) — بنتُ رتاج نفسها ← تُربط فتصير أمّاً لأمّها: women_circular ولا كتابة؛ وليست بنتها ← تُربط. تُلغى بعد كل حالة
  -- C17c/C17d (الرقعة 9a): «تجربة» زوجةٌ لأبيها اسامه من قبل وأمّها رتاج — إعادة استعمال «زوجة الأب» نفسها (من العائلة،
  -- ومن خارجها بالاسم الكامل) ← women_circular ولا كتابة
  for x in select * from (values
      ('C17 mother family_new: the same-name daughter to be linked is her own daughter → women_circular, nothing written', true, false, 'family_new', 'women_circular'),
      ('C17b same daughter, not hers → linked', false, false, 'family_new', 'linked'),
      ('C17c mother family_new: the father''s existing same-name wife is her own daughter → women_circular, nothing written', true, true, 'family_new', 'women_circular'),
      ('C17d mother outside: the father''s existing same-name wife is her own daughter → women_circular, nothing written', true, true, 'outside', 'women_circular')
    ) t(tag, own, wife, src, expect) loop
    begin
      perform set_config('request.jwt.claims', '', true);
      if x.src = 'family_new' then
        insert into public.women_members (first_name, full_name, parent_id, mother_id, husband_id, gender, sort_order)
        values ('تجربة', 'تجربة عبدالله المحمدعلي', abdullah, case when x.own then retaj end,
                case when x.wife then retaj_f end, 'female', 93)
        returning id into v;
      else
        insert into public.women_members (first_name, full_name, mother_id, husband_id, gender, sort_order, is_married)
        values ('هيفاء خالد العتيبي', 'هيفاء خالد العتيبي', retaj, retaj_f, 'female', 93, true)
        returning id into v;
      end if;
      perform set_config('request.jwt.claims', c_owner, true);
      begin
        res := private.apply_women_request(case when x.src = 'family_new'
                 then jsonb_build_object('kind', 'mother', 'source', 'family_new', 'nodeId', retaj, 'fatherId', abdullah, 'name', 'تجربة')
                 else jsonb_build_object('kind', 'mother', 'source', 'outside', 'nodeId', retaj, 'name', 'هيفاء خالد العتيبي') end,
                 'owner');
        dec := case when (res->>'id')::uuid = v and res->>'body' like 'تم ربط%' then 'linked'
                    else 'other:' || coalesce(res->>'body', '') end;
      exception when others then
        get stacked diagnostics h = pg_exception_hint, m = message_text;
        dec := coalesce(nullif(h, ''), 'ERR:' || m);
      end;
      if dec <> 'linked' and ((not x.wife and (select husband_id from public.women_members where id = v) is not null)
                              or (select mother_id from public.women_members where id = retaj) is not null) then
        dec := dec || '+written';
      end if;
      raise exception 'undo';
    exception when others then
      get stacked diagnostics h = pg_exception_hint, m = message_text;
      if m <> 'undo' then dec := coalesce(nullif(h, ''), 'ERR:' || m); end if;
    end;
    ok := dec = x.expect;
    if ok then pass := pass + 1; else fail := fail + 1; end if;
    out := out || x.tag || ' ' || case when ok then '✓' else '✗(' || dec || ')' end || E'\n';
  end loop;

  cases := jsonb_build_array(
    -- الحارس عند الإدراج (جلسة فاطمة)
    jsonb_build_object('t','G2 kind_unknown','by','f','m',eyad,'w',jsonb_build_object('kind','aunt','nodeId',eyad),'ins','women_invalid'),
    jsonb_build_object('t','G3 source_unknown','by','f','m',eyad,'w',jsonb_build_object('kind','wife','source','bogus','nodeId',eyad,'name','مريم حسن الفلاني'),'ins','women_invalid'),
    jsonb_build_object('t','G4 name_blank','by','f','m',eyad,'w',jsonb_build_object('kind','wife','source','outside','nodeId',eyad,'name','   '),'ins','women_invalid'),
    jsonb_build_object('t','G5 id_not_uuid','by','f','m',eyad,'w',jsonb_build_object('kind','wife','source','existing','nodeId',eyad,'womanId','abc'),'ins','women_invalid'),
    jsonb_build_object('t','G6 id_unknown','by','f','m',eyad,'w',jsonb_build_object('kind','wife','source','existing','nodeId',eyad,'womanId',rnd),'ins','women_person_not_found'),
    jsonb_build_object('t','G7 anchor_mismatch(new)','by','f','m',retaj_f,'w',jsonb_build_object('kind','wife','source','outside','nodeId',eyad,'name','مريم حسن الفلاني'),'ins','women_anchor_mismatch'),
    jsonb_build_object('t','G7b anchor_mismatch(old_kind)','by','f','m',retaj_f,'w',jsonb_build_object('kind','child','nodeId',eyad,'name','ريم','gender','female'),'ins','women_anchor_mismatch'),
    jsonb_build_object('t','G8 deceased_not_bool','by','f','m',eyad,'w',jsonb_build_object('kind','husband','source','outside','nodeId',fnode,'name','سعد ناصر العلي','deceased','yes'),'ins','women_invalid'),
    jsonb_build_object('t','G9 birth_bad','by','f','m',hamad,'w',jsonb_build_object('kind','mother','source','outside','nodeId',hamad,'name','سارة علي الحسن','birth','2020/01/01'),'ins','women_invalid'),
    jsonb_build_object('t','G10 member_one_word','by','f','m',eyad,'w',jsonb_build_object('kind','wife','source','outside','nodeId',eyad,'name','مريم'),'ins','name_needs_three_parts'),
    jsonb_build_object('t','G10b member_two_words','by','f','m',eyad,'w',jsonb_build_object('kind','wife','source','outside','nodeId',eyad,'name','مريم حسن'),'ins','name_needs_three_parts'),
    jsonb_build_object('t','G10c member_compound_two_units','by','f','m',eyad,'w',jsonb_build_object('kind','husband','source','outside','nodeId',fnode,'name','سعد عبد الله'),'ins','name_needs_three_parts'),
    jsonb_build_object('t','G10d member_al_prefix_two_parts','by','f','m',eyad,'w',jsonb_build_object('kind','husband','source','outside','nodeId',fnode,'name','سعد آل مكتوم'),'ins','name_needs_three_parts'),
    jsonb_build_object('t','G11 father_unknown','by','f','m',eyad,'w',jsonb_build_object('kind','wife','source','family_new','nodeId',eyad,'fatherId',rnd,'name','نورة'),'ins','women_person_not_found'),
    jsonb_build_object('t','G12 man_unknown','by','f','m',farah_f,'w',jsonb_build_object('kind','husband','source','existing','nodeId',farah,'manId',rnd),'ins','women_person_not_found'),
    -- طلب قديم يدوي (نص فقط) يبقى يدوياً: يُقبل بلا كتابة
    jsonb_build_object('t','M1 manual_notes_only','by','sys','m',eyad,'dec','ok'),
    -- الدوائر قبل إضافة الزوج: أبوها زوجاً لها
    jsonb_build_object('t','F7 husband=her_father','by','sys','m',eyad,'w',jsonb_build_object('kind','husband','source','existing','nodeId',fnode,'manId',eyad),'dec','women_circular'),
    -- التنفيذ (جلسة فاطمة)
    jsonb_build_object('t','E1 wife_outside','by','f','m',eyad,'w',jsonb_build_object('kind','wife','source','outside','nodeId',eyad,'name','مريم حسن الفلاني'),'dec','ok'),
    jsonb_build_object('t','E2 wife_outside_dup','by','f','m',eyad,'w',jsonb_build_object('kind','wife','source','outside','nodeId',eyad,'name','مريم  حسن الفلاني'),'dec','ok'),
    jsonb_build_object('t','E2b wife_same_first_name','by','sys','m',eyad,'w',jsonb_build_object('kind','wife','source','outside','nodeId',eyad,'name','صباح علي الصايغ'),'dec','ok'),
    jsonb_build_object('t','E3 mother_outside_reuse','by','f','m',retaj_f,'w',jsonb_build_object('kind','mother','source','outside','nodeId',retaj,'name','منى فاضل عيسى الصايغ'),'dec','ok'),
    jsonb_build_object('t','E4 mother_outside_new','by','f','m',ali_d,'w',jsonb_build_object('kind','mother','source','outside','nodeId',ali_d,'name','سميرة خالد العلي','deceased',true),'dec','ok'),
    jsonb_build_object('t','E5 wife_existing','by','f','m',eyad,'w',jsonb_build_object('kind','wife','source','existing','nodeId',eyad,'womanId',afnan),'dec','ok'),
    jsonb_build_object('t','E6 wife_family_new_links','by','f','m',eyad,'w',jsonb_build_object('kind','wife','source','family_new','nodeId',eyad,'fatherId',hawra_f,'name','حوراء'),'dec','ok'),
    jsonb_build_object('t','E7 wife_family_new_adds','by','f','m',eyad,'w',jsonb_build_object('kind','wife','source','family_new','nodeId',eyad,'fatherId',retaj_f,'name','نورة','birth','1990-05-01'),'dec','ok'),
    jsonb_build_object('t','E8 mother_existing_family','by','f','m',ali_a,'w',jsonb_build_object('kind','mother','source','existing_family','nodeId',ali_a,'motherId',fatma2),'dec','ok'),
    jsonb_build_object('t','E9 mother_family_new_reuse','by','f','m',hamad,'w',jsonb_build_object('kind','mother','source','family_new','nodeId',hamad,'fatherId',hawra_f,'name','حوراء'),'dec','ok'),
    jsonb_build_object('t','E10 mother_family_new_adds','by','f','m',ali_c,'w',jsonb_build_object('kind','mother','source','family_new','nodeId',ali_c,'fatherId',afnan_f,'name','هيا'),'dec','ok'),
    jsonb_build_object('t','F6 husband_is_female','by','sys','m',retaj_f,'w',jsonb_build_object('kind','husband','source','existing','nodeId',retaj,'manId',afnan),'dec','women_wrong_gender'),
    jsonb_build_object('t','F11 husband_not_family_man','by','sys','m',retaj_f,'w',jsonb_build_object('kind','husband','source','existing','nodeId',retaj,'manId',outman),'dec','women_not_family_man'),
    jsonb_build_object('t','E11 husband_outside','by','f','m',eyad,'w',jsonb_build_object('kind','husband','source','outside','nodeId',fnode,'name','خالد محمد العلي'),'dec','ok'),
    jsonb_build_object('t','E12 husband_existing','by','f','m',retaj_f,'w',jsonb_build_object('kind','husband','source','existing','nodeId',retaj,'manId',abdullah),'dec','ok'),
    jsonb_build_object('t','E13 old_kind_child','by','f','m',eyad,'w',jsonb_build_object('kind','child','nodeId',eyad,'name','ريم','gender','female'),'dec','ok'),
    -- الرفض عند التنفيذ
    jsonb_build_object('t','F1 wife_has_other_husband','by','sys','m',eyad,'w',jsonb_build_object('kind','wife','source','existing','nodeId',eyad,'womanId',anisa),'dec','women_has_husband'),
    jsonb_build_object('t','F2 woman_has_husband','by','sys','m',anisa_f,'w',jsonb_build_object('kind','husband','source','outside','nodeId',anisa,'name','سعد ناصر العلي'),'dec','women_has_husband'),
    jsonb_build_object('t','F3 mother_needs_father','by','sys','m',noparent_h,'w',jsonb_build_object('kind','mother','source','outside','nodeId',noparent,'name','سارة علي الحسن'),'dec','women_needs_father'),
    jsonb_build_object('t','F4 father_unknown','by','sys','m',eyad,'w',jsonb_build_object('kind','wife','source','family_new','nodeId',eyad,'fatherId',rnd,'name','نورة'),'dec','women_person_not_found'),
    jsonb_build_object('t','F5 wife_for_a_woman','by','sys','m',eyad,'w',jsonb_build_object('kind','wife','source','outside','nodeId',fnode,'name','سلوى أحمد الحسن'),'dec','women_wrong_gender'),
    jsonb_build_object('t','F8 wife=his_daughter','by','sys','m',eyad,'w',jsonb_build_object('kind','wife','source','existing','nodeId',eyad,'womanId',fnode),'dec','women_circular'),
    jsonb_build_object('t','F9 has_other_mother','by','sys','m',eyad,'w',jsonb_build_object('kind','mother','source','outside','nodeId',fnode,'name','سارة علي الحسن'),'dec','women_has_mother'),
    jsonb_build_object('t','F9b same_mother_again','by','sys','m',eyad,'w',jsonb_build_object('kind','mother','source','outside','nodeId',fnode,'name','صباح المدني الصايغ'),'dec','ok'),
    jsonb_build_object('t','F9c other_mother_same_first_name','by','sys','m',eyad,'w',jsonb_build_object('kind','mother','source','outside','nodeId',fnode,'name','صباح أحمد المدني'),'dec','women_has_mother'),
    jsonb_build_object('t','F10 man_unknown','by','sys','m',farah_f,'w',jsonb_build_object('kind','husband','source','existing','nodeId',farah,'manId',rnd),'dec','women_person_not_found'),
    -- الإدارة ملزمة: طلب المالك باسم واحد يُرفض عند القبول، وبثلاث وحدات يُنفَّذ
    jsonb_build_object('t','F12 owner_one_word_refused','by','owner','m',eyad,'w',jsonb_build_object('kind','wife','source','outside','nodeId',eyad,'name','سلمى'),'dec','name_needs_three_parts'),
    jsonb_build_object('t','F12b owner_three_parts_ok','by','owner','m',eyad,'w',jsonb_build_object('kind','wife','source','outside','nodeId',eyad,'name','سلمى أحمد العلي'),'dec','ok')
  );

  for c in select value from jsonb_array_elements(cases) loop
    rid := null; ins := null; dec := null;
    d := jsonb_build_object('v', 3, 'action', 'add',
                            'targetMemberId', upper(c->>'m'), 'targetMemberName', '-',
                            'parentMemberId', upper(c->>'m'), 'parentMemberName', '-',
                            'notes', 'women-rel-test ' || (c->>'t'));
    if c ? 'w' then
      d := d || jsonb_build_object('women', c->'w');
    end if;
    begin
      if c->>'by' = 'f' then
        perform set_config('request.jwt.claims', c_f, true);
        set local role authenticated;
      elsif c->>'by' = 'owner' then
        perform set_config('request.jwt.claims', c_owner, true);
        set local role authenticated;
      else
        perform set_config('request.jwt.claims', '', true);
      end if;
      insert into public.admin_requests (member_id, requester_id, request_type, details)
      values ((c->>'m')::uuid, case when c->>'by' = 'f' then v_f else v_owner end, 'tree_edit', d::text)
      returning id into rid;
      reset role;
      ins := case when rid is null then 'not_saved' else 'ok' end;
    exception when others then
      get stacked diagnostics h = pg_exception_hint, m = message_text;
      ins := coalesce(nullif(h, ''), 'ERR:' || m);
      rid := null;
    end;
    if rid is not null and c ? 'dec' then
      begin
        perform set_config('request.jwt.claims', c_owner, true);
        set local role authenticated;
        res := public.decide_admin_request(rid, 'approve', null, null);
        reset role;
        dec := 'ok';
      exception when others then
        get stacked diagnostics h = pg_exception_hint, m = message_text;
        dec := coalesce(nullif(h, ''), 'ERR:' || m);
      end;
    end if;
    perform set_config('request.jwt.claims', '', true);
    ok := ins = coalesce(c->>'ins', 'ok') and dec is not distinct from (c->>'dec');
    if ok then pass := pass + 1; else fail := fail + 1; end if;
    out := out || (c->>'t') || ' ' || case when ok then '✓' else '✗(ins=' || ins || ' dec=' || coalesce(dec, '-') || ')' end || E'\n';
  end loop;

  -- ═══ D) ما كُتب فعلاً (مطابق لكتابة الإدارة بيدها) ═══
  select * into x from public.women_members where husband_id = eyad and first_name = 'مريم حسن الفلاني';
  ok := found and x.full_name = 'مريم حسن الفلاني' and x.gender = 'female' and x.parent_id is null and x.is_married
        and x.sort_order = 0 and x.wife_order is null and x.is_outside_family and not x.is_deceased
        and (select count(*) from public.women_members w where w.husband_id = eyad
              and public.child_name_key(split_part(w.first_name, ' ', 1)) = public.child_name_key('مريم')) = 1
        and (select count(*) from public.women_members w where w.husband_id = eyad
              and public.child_name_key(split_part(w.first_name, ' ', 1)) = public.child_name_key('صباح')) = 2
        and exists (select 1 from public.women_members w where w.husband_id = eyad and w.full_name = 'صباح علي الصايغ');
  out := out || 'D1 wife_outside_row(no_dup; «صباح علي الصايغ» ≠ «صباح المدني» added) ' || case when ok then '✓' else '✗' end || E'\n';
  if ok then pass := pass + 1; else fail := fail + 1; end if;

  ok := (select mother_id from public.women_members where id = retaj)
        = (select id from public.women_members where husband_id = retaj_f and first_name like 'منى%' order by created_at limit 1)
        and (select count(*) from public.women_members where husband_id = retaj_f) = 1;
  out := out || 'D2 retaj_mother=father_wife ' || case when ok then '✓' else '✗' end || E'\n';
  if ok then pass := pass + 1; else fail := fail + 1; end if;

  select * into x from public.women_members where husband_id = ali_d_f and first_name = 'سميرة خالد العلي';
  ok := found and x.is_deceased and x.is_married and x.sort_order = 0 and x.full_name = 'سميرة خالد العلي' and x.parent_id is null
        and x.is_outside_family and (select mother_id from public.women_members where id = ali_d) = x.id;
  out := out || 'D3 mother_outside_row ' || case when ok then '✓' else '✗' end || E'\n';
  if ok then pass := pass + 1; else fail := fail + 1; end if;

  ok := exists (select 1 from public.women_members where id = afnan and husband_id = eyad and is_married);
  out := out || 'D4 afnan_wife ' || case when ok then '✓' else '✗' end || E'\n';
  if ok then pass := pass + 1; else fail := fail + 1; end if;

  ok := exists (select 1 from public.women_members where id = hawra and husband_id = eyad and is_married)
        and (select count(*) from public.women_members where parent_id = hawra_f) = hawra_daughters0
        and (select mother_id from public.women_members where id = hamad) = hawra;
  out := out || 'D5 hawra_linked_not_added+hamad_mother ' || case when ok then '✓' else '✗' end || E'\n';
  if ok then pass := pass + 1; else fail := fail + 1; end if;

  select * into x from public.women_members where parent_id = retaj_f and first_name = 'نورة';
  ok := found and x.husband_id = eyad and x.is_married and x.gender = 'female' and x.sort_order = retaj_f_max0 + 1
        and x.birth_date = '1990-05-01' and not x.is_outside_family
        and x.full_name = 'نورة ' || (select coalesce(nullif(btrim(w.full_name), ''), w.first_name) from public.women_members w where w.id = retaj_f);
  out := out || 'D6 wife_family_new_row ' || case when ok then '✓' else '✗' end || E'\n';
  if ok then pass := pass + 1; else fail := fail + 1; end if;

  ok := exists (select 1 from public.women_members where id = fatma2 and husband_id = ali_a_f and is_married)
        and (select mother_id from public.women_members where id = ali_a) = fatma2;
  out := out || 'D7 mother_existing_family ' || case when ok then '✓' else '✗' end || E'\n';
  if ok then pass := pass + 1; else fail := fail + 1; end if;

  select * into x from public.women_members where parent_id = afnan_f and first_name = 'هيا';
  ok := found and x.husband_id = ali_c_f and x.is_married and x.sort_order = afnan_f_max0 + 1 and not x.is_outside_family
        and (select mother_id from public.women_members where id = ali_c) = x.id;
  out := out || 'D8 mother_family_new_row ' || case when ok then '✓' else '✗' end || E'\n';
  if ok then pass := pass + 1; else fail := fail + 1; end if;

  select * into x from public.women_members where full_name = 'خالد محمد العلي' and is_outside_family and gender = 'male'
     and id = (select husband_id from public.women_members where id = fnode);
  ok := found and x.first_name = 'خالد' and x.is_married and x.parent_id is null and x.sort_order = 0 and not x.is_deceased
        and (select is_married from public.women_members where id = fnode);
  out := out || 'D9 husband_outside_row(add_outside_husband) ' || case when ok then '✓' else '✗' end || E'\n';
  if ok then pass := pass + 1; else fail := fail + 1; end if;

  ok := exists (select 1 from public.women_members where id = retaj and husband_id = abdullah and is_married);
  out := out || 'D10 husband_existing ' || case when ok then '✓' else '✗' end || E'\n';
  if ok then pass := pass + 1; else fail := fail + 1; end if;

  ok := (select count(*) from public.women_members where parent_id = eyad and first_name = 'ريم' and gender = 'female') = 1;
  out := out || 'D11 old_child_kind ' || case when ok then '✓' else '✗' end || E'\n';
  if ok then pass := pass + 1; else fail := fail + 1; end if;

  -- إياد: + مريم حسن الفلاني، أفنان، حوراء، نورة، سلمى أحمد العلي — بلا تكرار «صباح» وبلا «سلمى» الواحدة
  select count(*) into n from public.women_members where husband_id = eyad;
  ok := n = eyad_wives0 + 6 and exists (select 1 from public.women_members where husband_id = eyad and first_name = 'سلمى أحمد العلي')
        and not exists (select 1 from public.women_members where husband_id = eyad and btrim(full_name) = 'سلمى');
  out := out || 'D12 eyad_wives=' || n || ' ' || case when ok then '✓' else '✗' end || E'\n';
  if ok then pass := pass + 1; else fail := fail + 1; end if;

  ok := exists (select 1 from public.notifications where target_member_id = v_f and body = 'تمت إضافة «مريم حسن الفلاني» زوجةً لـ«اياد»')
    and exists (select 1 from public.notifications where target_member_id = v_f and body = 'موجودة في الشجرة: «مريم حسن الفلاني» زوجةً لـ«اياد»')
    and exists (select 1 from public.notifications where target_member_id = v_f and body like 'تم تحديد «منى%» أمّاً لـ«رتاج»')
    and exists (select 1 from public.notifications where target_member_id = v_f and body like 'تمت إضافة «هيا» بنتاً لـ«%» وزوجةً لـ«%» وأمّاً لـ«علي»')
    and exists (select 1 from public.notifications where target_member_id = v_f and body like 'تم ربط «فاطمة» زوجةً لـ«%» وأمّاً لـ«علي»')
    and exists (select 1 from public.notifications where target_member_id = v_f and body = 'تمت إضافة «خالد محمد العلي» زوجاً لـ«فاطمة»')
    and exists (select 1 from public.notifications where target_member_id = v_f and body = 'تم ربط «عبدالله» زوجاً لـ«رتاج»');
  out := out || 'D13 notification_bodies ' || case when ok then '✓' else '✗' end || E'\n';
  if ok then pass := pass + 1; else fail := fail + 1; end if;

  select count(*) filter (where status = 'pending'), count(*) filter (where status = 'approved') into n, n0
    from public.admin_requests where details like '%women-rel-test%';
  ok := n = 13 and n0 = 17;   -- F9c يبقى معلّقاً (women_has_mother)
  out := out || 'D14 pending=' || n || ' approved=' || n0 || ' ' || case when ok then '✓' else '✗' end || E'\n';
  if ok then pass := pass + 1; else fail := fail + 1; end if;

  ok := exists (select 1 from public.family_link_history where tbl = 'women_members' and member_id = retaj and col = 'mother_id')
    and exists (select 1 from public.family_link_history where tbl = 'women_members' and member_id = afnan and col = 'husband_id');
  out := out || 'D15 family_link_history ' || case when ok then '✓' else '✗' end || E'\n';
  if ok then pass := pass + 1; else fail := fail + 1; end if;

  -- ═══ W) الكتابة المباشرة من التطبيق (المالك بجلسته — سياسات women_members) ومحفّز الاسم الثلاثي ═══
  for x in select * from (values
      ('W1 admin insert outside wife «وفاء أحمد»',
       c_owner, 'insert into public.women_members (first_name, full_name, husband_id, gender, sort_order, is_married) values (''وفاء أحمد'', ''وفاء أحمد'', ''' || ali_c || ''', ''female'', 0, true)',
       'name_needs_three_parts'),
      ('W1b admin insert «وفاء عبد الله» (two units)',
       c_owner, 'insert into public.women_members (first_name, full_name, husband_id, gender, sort_order, is_married) values (''وفاء عبد الله'', ''وفاء عبد الله'', ''' || ali_c || ''', ''female'', 0, true)',
       'name_needs_three_parts'),
      ('W1c admin insert «وفاء آل سعيد» (two parts)',
       c_owner, 'insert into public.women_members (first_name, full_name, husband_id, gender, sort_order, is_married) values (''وفاء آل سعيد'', ''وفاء آل سعيد'', ''' || ali_c || ''', ''female'', 0, true)',
       'name_needs_three_parts'),
      ('W2 admin insert «وفاء أحمد العلي»',
       c_owner, 'insert into public.women_members (first_name, full_name, husband_id, gender, sort_order, is_married) values (''وفاء أحمد العلي'', ''وفاء أحمد العلي'', ''' || ali_c || ''', ''female'', 0, true)',
       'ok'),
      ('W2b admin outside husband one word (add_outside_husband)',
       c_owner, 'select public.add_outside_husband(''' || farah || ''', ''ناصر'', false)',
       'name_needs_three_parts'),
      ('W3 admin update birth_date on one-word «دلال»',
       c_owner, 'update public.women_members set birth_date = ''1950-01-01'' where id = ''' || dalal || '''',
       'ok'),
      ('W3b admin full-row update, same name, on «دلال»',
       c_owner, 'update public.women_members set full_name = ''دلال'', first_name = ''دلال'', is_outside_family = true, is_deceased = is_deceased where id = ''' || dalal || '''',
       'ok'),
      ('W4 admin rename «دلال» → «دلال أحمد» (old name grows)',
       c_owner, 'update public.women_members set full_name = ''دلال أحمد'', first_name = ''دلال'' where id = ''' || dalal || '''',
       'ok'),
      ('W4b admin rename «دلال أحمد» → «دلال» (shrinks)',
       c_owner, 'update public.women_members set full_name = ''دلال'' where id = ''' || dalal || '''',
       'name_needs_three_parts'),
      ('W5 admin rename «دلال» → «دلال أحمد العلي»',
       c_owner, 'update public.women_members set full_name = ''دلال أحمد العلي'' where id = ''' || dalal || '''',
       'ok'),
      ('W9 admin insert copying «رباب» created_at (old copy bypass)',
       c_owner, 'insert into public.women_members (first_name, full_name, husband_id, gender, sort_order, is_married, created_at) select ''رباب'', ''رباب'', ''' || ali_c || ''', ''female'', 0, true, w.created_at from public.women_members w where w.id = ''' || rabab || '''',
       'name_needs_three_parts'),
      ('W6 server (no user) insert one word',
       '', 'insert into public.women_members (first_name, full_name, husband_id, gender, sort_order, is_married) values (''هيفاء'', ''هيفاء'', ''' || ali_c || ''', ''female'', 0, true)',
       'ok')
    ) t(tag, claims, q, expect) loop
    begin
      perform set_config('request.jwt.claims', x.claims, true);
      if x.claims <> '' then
        set local role authenticated;
      end if;
      execute x.q;
      get diagnostics n = row_count;
      reset role;
      dec := case when n = 1 then 'ok' else 'rows=' || n end;
    exception when others then
      get stacked diagnostics h = pg_exception_hint, m = message_text;
      dec := coalesce(nullif(h, ''), 'ERR:' || m);
    end;
    ok := dec = x.expect;
    if ok then pass := pass + 1; else fail := fail + 1; end if;
    out := out || x.tag || ' ' || case when ok then '✓' else '✗(' || dec || ')' end || E'\n';
  end loop;
  ok := exists (select 1 from public.women_members where husband_id = ali_c and full_name = 'وفاء أحمد العلي' and is_outside_family)
    and (select full_name from public.women_members where id = dalal) = 'دلال أحمد العلي';
  out := out || 'W7 rows_written(outside flag by trigger, rename kept) ' || case when ok then '✓' else '✗' end || E'\n';
  if ok then pass := pass + 1; else fail := fail + 1; end if;

  -- W8 ربط الحساب ينسخ العقدة بمعرّف جديد (repoint_women_node) — نسخة «رباب» القديمة تمرّ بجلسة مستخدم
  perform set_config('request.jwt.claims', c_owner, true);
  v := gen_random_uuid();
  begin
    perform public.repoint_women_node(rabab, v);
    ok := exists (select 1 from public.women_members where id = v and full_name = 'رباب' and is_outside_family);
  exception when others then
    get stacked diagnostics h = pg_exception_hint, m = message_text;
    ok := false;
  end;
  perform set_config('request.jwt.claims', '', true);
  out := out || 'W8 repoint copy of short outside name ' || case when ok then '✓' else '✗(' || coalesce(h, m, '') || ')' end || E'\n';
  if ok then pass := pass + 1; else fail := fail + 1; end if;

  raise exception 'TEST_RESULT: pass=% fail=% %', pass, fail, E'\n' || out;
end
$test$;
