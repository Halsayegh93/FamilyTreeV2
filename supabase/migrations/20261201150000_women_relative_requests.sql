-- طلبات «الزوجة» و«الأم» و«الزوج» تُنفَّذ عند القبول (قرار المالك ٢٠٢٦-١٢-٠١ «ابي اي احد يضيف زوجة او ام او زوج
-- ويصل الادارة و اقبل عليه ضيفه بالشجرة») + «الاسم الثلاثي» لمن هو من خارج العائلة («اسم ثلاثي لكل اضافات من الادارة او من الاعضاء»).
--
-- كانت هذه الطلبات نصاً يدوياً (tree_edit/add + notes) فيقفلها القبول بلا تنفيذ — ضاعت بذلك ٣ أمهات منذ ١١ نوفمبر.
-- الآن يحمل الطلب `details.women` بنوع جديد، و`decide_admin_request` ينفّذه في المعاملة نفسها عبر
-- `private.apply_women_request` ← `private.apply_women_relative_request` (الأنواع السابقة كما هي حرفياً).
--
-- الحمولة (طلب tree_edit كبقية طلبات شجرة النساء):
--   {"v":3, "action":"add", "targetMemberId":"<المرساة>", "parentMemberId":"<المرساة>", "notes":"…",
--    "women": {"kind":"wife"|"mother"|"husband", "source":"…", "nodeId":"<صاحب القرابة>", …}}
--   المرساة = member_id = أول من له ملف في الشجرة العامة من: nodeId، أبوه، زوجه — وإلا مقدّم الطلب (requestAnchor).
--   nodeId = الشخص الذي تخصّه القرابة (الرجل للزوجة، الابن/البنت للأم، المرأة للزوج) — ليس المرساة.
--   wife    + existing        + womanId  (بنت من العائلة)             → husband_id = nodeId
--   wife    + family_new      + fatherId + name (الاسم الأول)        → بنت جديدة تحت أبيها زوجةً له (أو تُربط بنته بنفس الاسم)
--   wife    + outside         + name (ثلاثي: الاسم·الأب·العائلة)    → زوجة من خارج العائلة (مثل «إضافة زوجة» للإدارة)
--   mother  + existing_family + motherId                            → زوجةٌ لأبي nodeId ثم أمّه
--   mother  + family_new      + fatherId + name                     → بنت جديدة تحت أبيها، زوجةٌ لأبي nodeId، ثم أمّه
--   mother  + outside         + name (ثلاثي: الاسم·الأب·العائلة)    → من خارج العائلة زوجةٌ لأبي nodeId ثم أمّه
--   husband + existing        + manId (رجل في الشجرة العامة)          → husband_id = manId
--   husband + outside         + name (ثلاثي: الاسم·الأب·العائلة)    → نفس كتابات add_outside_husband
--   اختياري: "birth":"YYYY-MM-DD", "deceased":true, "death":"YYYY-MM-DD" (للسجل الجديد فقط).
-- لا تكرار: زوجة/أم بنفس الاسم الأول (child_name_key) تُستعمل هي، وطلب نُفِّذ يدوياً قبل القبول يُقبل بلا كتابة.
-- الكتابات مطابقة لما تكتبه الإدارة بيدها في الآيفون (WomenTreeView .direct): الأعمدة نفسها، wife_order فارغ،
-- is_outside_family للزوجة/الأم من محفّز trg_women_outside_flag (كما في الإدراج اليدوي)، وللزوج صريح كما في add_outside_husband.
-- أخطاء التنفيذ (hint): bad_payload، not_allowed، protected_target، name_too_long، feature_off، women_node_not_found،
-- women_person_not_found، women_father_not_found، women_wrong_gender، women_not_daughter، women_not_family_man،
-- women_circular، women_has_husband، women_needs_father، women_has_mother، women_ambiguous (أكثر من بنت بالاسم نفسه).
-- مراجعة المنتقد ٢٠٢٦-١٢-٠٢: الحماية بأعلى رتبة بين العقدة والمراجع (المقرِّر والمنفّذ)، أسماء الطلب من السيرفر، «نفس
-- الشخص» من خارج العائلة بالاسم الكامل لا الأول، البنت بلا المخفيات/المتوفيات وبلا التباس، لا عمّة ولا أخ زوجاً/أمّاً،
-- قفل الأب عند القبول، تصحيح الأسماء القديمة بلا نقص، وعلامة نسخ في repoint_women_node (رقع في آخر الملف).
-- الحارس عند الإدراج (women_request_problem): women_invalid، women_person_not_found، women_node_not_found،
-- women_anchor_mismatch، name_needs_three_parts. وفيه إصلاح: فحص المرساة كان يمرّ لأي member_id إن كانت العقدة بلا زوج
-- (NULL في المقارنة) — يشمل الأنواع السابقة أيضاً.
--
-- الاسم الثلاثي (قرار المالك ٢٠٢٦-١٢-٠١ «اسم ثلاثي لكل اضافات من الادارة او من الاعضاء»): من هو من خارج العائلة
-- يُكتب بثلاثة أجزاء على الأقل (الاسم · الأب · العائلة؛ «عبد الله» و«بن راشد» و«آل مكتوم» جزء — private.name_unit_count) — للإدارة والأعضاء، والسيرفر
-- وصيانة SQL بلا مستخدم خارجه. hint = name_needs_three_parts. يُفحص:
--   · عند الإرسال: الطلبات الجديدة (outside)، و add_self_wife، و add_self_mother، و women_family_set_husband بالاسم؛
--   · وعلى الجدول نفسه (trg_zy_women_outside_name): كل إدراج لشخص من خارج العائلة وكل تغيير لاسمه — يشمل الكتابة
--     المباشرة من التطبيقات و add_outside_husband والقبول (فطلب معلّق باسم قصير يُرفض عند القبول برسالة الاسم).
-- الأسماء المحفوظة لا تتغيّر، وتعديل عمود آخر في صفّ قديم باسم قصير يمرّ.
--
-- تجربة على السيرفر داخل دفعة تُلغى: supabase/tests/women_relative_requests.rollback_test.sql
-- التراجع: supabase/rollback/20261201150000_women_relative_requests_rollback.sql

-- ═══ ١) الاسم الثلاثي لمن هو من خارج العائلة — للإدارة والأعضاء ═══
-- عدد أجزاء الاسم (قاعدة المالك على العيّنة ٢٠٢٦-١٢-٠١): كل كلمة جزء، إلا البادئات «عبد» و«أبو» و«ابو» و«بو» و«آل»
-- و«بن» و«ابن» و«إبن» و«بنت» و«أم» و«ام» (الأخيرة خمسة بقرار ٢٠٢٦-١٢-٠٢) فتلتصق بالكلمة التي بعدها جزءاً واحداً
-- («عبد الله»، «بن راشد»، «آل مكتوم»، «بنت سعد»، «أم خالد»)، و«المحمد علي» جزء واحد (العائلة بمسافة).
-- الرموز والتطويل «ـ» تُحذف قبل العدّ، والكلمة جزء فقط إن فيها حرف: «هند - العلي» جزءان، «هند . .» جزء.
-- لا التصاق لـ«ال…» بما قبلها: «زين العابدين» جزءان، «حسن الموسى» جزءان، «خالد عبدالله الموسى» ثلاثة،
-- «عبد الله محمد» جزءان، «محمد بن راشد آل مكتوم» ثلاثة (محمد · بن راشد · آل مكتوم).
-- البادئات المتتالية تلتصق كلها بأول كلمة بعدها (قرار ٢٠٢٦-١٢-٠٢): «سعد بن عبد الله» جزءان (سعد · بن عبد الله)،
-- «محمد بن عبد الله آل سعيد» ثلاثة، «أبو عبد الله» جزء واحد.
-- البادئة (أو سلسلة البادئات) في آخر الاسم بلا كلمة بعدها جزء واحد، والاسم الفارغ صفر.
-- المسافات الزائدة والفراغ غير الفاصل تفصل، وعلامات الاتجاه والمحارف الخفية تُحذف.
create or replace function private.name_unit_count(p_name text)
returns integer
language plpgsql
immutable
set search_path to ''
as $$
declare
  raw text[];
  n   integer;
  i   integer := 1;
  cnt integer := 0;
  w   text;
begin
  -- تُحذف المحارف الخفية، ثم الرموز والتطويل «ـ» والتشكيل (يبقى الحرف والرقم والفراغ)، والفراغات تفصل،
  -- والكلمة جزء فقط إن فيها حرف («هند - العلي» جزءان، «هند . .» جزء)
  raw := array(
    select u.t
      from unnest(regexp_split_to_array(btrim(regexp_replace(regexp_replace(regexp_replace(coalesce(p_name, ''),
                    '[​-‏؜﻿]', '', 'g'),
                    '[^A-Za-z0-9À-ɏؠ-ؿف-ي٠-٩ٮ-ۓەۮ-ۼݐ-ݿ\s  -  　]', '', 'g'),
                    '[\s  -  　]+', ' ', 'g')), ' ')) with ordinality as u(t, k)
     where u.t ~ '[A-Za-zÀ-ɏؠ-ؿف-يٮ-ۓەۮۯۺ-ۼݐ-ݿ]'
     order by u.k);
  n := cardinality(raw);
  while i <= n loop
    -- البادئات المتتالية («بن عبد») تلتصق كلها بأول كلمة بعدها؛ وفي آخر الاسم تُحسب جزءاً واحداً
    w := raw[i];
    while i < n and (w in ('عبد', 'أبو', 'ابو', 'بو', 'آل', 'بن', 'ابن', 'إبن', 'بنت', 'أم', 'ام')
                     or (w = 'المحمد' and raw[i + 1] = 'علي')) loop
      i := i + 1;
      w := raw[i];
    end loop;
    i := i + 1;
    cnt := cnt + 1;
  end loop;
  return cnt;
end;
$$;

revoke all on function private.name_unit_count(text) from public, anon, authenticated;

-- الفحص: ثلاث وحدات على الأقل (الاسم · الأب · العائلة). الإدارة والأعضاء ملزمون (قرار المالك ٢٠٢٦-١٢-٠١
-- «اسم ثلاثي لكل اضافات من الادارة او من الاعضاء»)؛ السيرفر وصيانة SQL بلا مستخدم (auth.uid() فارغ) خارجه.
-- الاسم الفارغ له خطأه في كل مسار (name_required / bad_payload) — كما كان.
create or replace function private.assert_outside_name_parts(p_name text)
returns void
language plpgsql
stable
security definer
set search_path to ''
as $$
begin
  if auth.uid() is null then
    return;
  end if;
  if btrim(coalesce(p_name, '')) = '' or private.name_unit_count(p_name) >= 3 then
    return;
  end if;
  raise exception 'اكتب الاسم الثلاثي — الاسم واسم الأب والعائلة.'
    using errcode = 'P0001', hint = 'name_needs_three_parts';
end;
$$;

revoke all on function private.assert_outside_name_parts(text) from public, anon, authenticated;

-- ═══ مساعدات (مراجعة المنتقد ٢٠٢٦-١٢-٠٢) ═══
-- أبو الشخص: من شجرة النساء، وإلا من الشجرة العامة
create or replace function private.women_father_of(p_id uuid)
returns uuid
language sql
stable
security definer
set search_path to ''
as $$
  select coalesce((select w.parent_id from public.women_members w where w.id = p_id),
                  (select p.father_id from public.profiles p where p.id = p_id));
$$;

revoke all on function private.women_father_of(uuid) from public, anon, authenticated;

-- اسم الشخص للعرض: من شجرة النساء، وإلا من الشجرة العامة
create or replace function private.women_display_name(p_id uuid)
returns text
language sql
stable
security definer
set search_path to ''
as $$
  select coalesce((select coalesce(nullif(btrim(w.full_name), ''), w.first_name) from public.women_members w where w.id = p_id),
                  (select p.full_name from public.profiles p where p.id = p_id));
$$;

revoke all on function private.women_display_name(uuid) from public, anon, authenticated;

-- نفس الشخص من خارج العائلة؟ الاسم الكامل بعد التطبيع مطابق، أو القديم بداية الجديد كلمة كلمة
-- («مريم حسن» ← «مريم حسن الفلاني» نفسها؛ «سعاد الصالح» ≠ «سعاد محمد الكندري»؛ «صباح المدني» ≠ «صباح أحمد المدني»)
create or replace function private.women_same_outside_name(p_old text, p_new text)
returns boolean
language sql
stable
set search_path to ''
as $$
  with a as (
    select array(select public.child_name_key(u.x)
                   from unnest(regexp_split_to_array(btrim(regexp_replace(coalesce(p_old, ''), '\s+', ' ', 'g')), ' '))
                        with ordinality as u(x, k)
                  where u.x <> '' order by u.k) as o,
           array(select public.child_name_key(u.x)
                   from unnest(regexp_split_to_array(btrim(regexp_replace(coalesce(p_new, ''), '\s+', ' ', 'g')), ' '))
                        with ordinality as u(x, k)
                  where u.x <> '' order by u.k) as n
  )
  select cardinality(o) > 0 and cardinality(o) <= cardinality(n) and n[1:cardinality(o)] = o from a;
$$;

revoke all on function private.women_same_outside_name(text, text) from public, anon, authenticated;

-- أعلى رتبة حماية بين من يمسّهم طلب شجرة النساء (admin_request_target_rank: ٣ المالك، ٢ الإدارة، ١ له حساب دخول):
-- العقدة (p_with_node)، والشخص المرجعي (womanId/motherId/manId/fatherId)، وأب العقدة في «الأم»، وزوج العقدة الأنثى في
-- «ابن/بنت/أخت» القديمة (الأب الذي يُضاف تحته).
create or replace function private.women_request_rank(p_w jsonb, p_self uuid[], p_with_node boolean default true)
returns integer
language plpgsql
stable
security definer
set search_path to ''
as $$
declare
  uuid_re constant text := '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$';
  kind text := p_w->>'kind';
  nid  uuid;
  ids  uuid[] := '{}';
  k    text;
  x    uuid;
  rk   integer := 0;
begin
  if p_w is null or jsonb_typeof(p_w) <> 'object' or coalesce(p_w->>'nodeId', '') !~ uuid_re then
    return 0;
  end if;
  nid := (p_w->>'nodeId')::uuid;
  if p_with_node then
    ids := ids || nid;
  end if;
  foreach k in array array['womanId', 'motherId', 'manId', 'fatherId'] loop
    if jsonb_typeof(p_w->k) = 'string' and (p_w->>k) ~ uuid_re then
      ids := ids || (p_w->>k)::uuid;
    end if;
  end loop;
  if kind = 'mother' then
    ids := ids || private.women_father_of(nid);
  elsif kind in ('child', 'sister') then
    ids := ids || (select w.husband_id from public.women_members w
                    where w.id = nid and lower(coalesce(w.gender, '')) = 'female');
  end if;
  foreach x in array ids loop
    if x is not null then
      rk := greatest(rk, private.women_node_rank(x, p_self));
    end if;
  end loop;
  return rk;
end;
$$;

revoke all on function private.women_request_rank(jsonb, uuid[], boolean) from public, anon, authenticated;

-- اسم للطلب: المخفي من الشجرة (women_members أو profiles) يُكتب «—» (مراجعة ٢ ٢٠٢٦-١٢-٠٢)
create or replace function private.women_request_public_name(p_id uuid)
returns text
language sql
stable
security definer
set search_path to ''
as $$
  select case
    when p_id is null then null
    when exists (select 1 from public.women_members w where w.id = p_id and coalesce(w.is_hidden_from_tree, false))
      or exists (select 1 from public.profiles p where p.id = p_id and coalesce(p.is_hidden_from_tree, false)) then '—'
    else private.women_display_name(p_id)
  end;
$$;

revoke all on function private.women_request_public_name(uuid) from public, anon, authenticated;

-- أسماء طلب شجرة النساء من السيرفر — فقط ما يحتاجه نوع الطلب ومصدره (مراجعة ٢): العقدة (nodeName) دائماً، والشخص
-- المرجعي (personName) لـ wife/existing (womanId) و mother/existing_family و set_mother (motherId) و husband/existing
-- (manId)، والأب (fatherName) لـ family_new (fatherId) ولـ «الأم» (أبو العقدة). المخفي «—». وكل اسم …Name أرسله
-- التطبيق يُمسح (مثل targetMemberName)؛ «name» المكتوب يبقى.
create or replace function private.women_request_server_names(p_w jsonb)
returns jsonb
language plpgsql
stable
security definer
set search_path to ''
as $$
declare
  uuid_re constant text := '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$';
  kind text := p_w->>'kind';
  src  text := p_w->>'source';
  o    jsonb := '{}'::jsonb;
  k    text;
  v    jsonb;
  nid  uuid;
  rkey text;
  ref  uuid;
  fid  uuid;
begin
  if p_w is null or jsonb_typeof(p_w) <> 'object' then
    return p_w;
  end if;
  for k, v in select e.key, e.value from jsonb_each(p_w) e loop
    if k !~ '^[a-z][A-Za-z]*Name$' then
      o := o || jsonb_build_object(k, v);
    end if;
  end loop;
  if coalesce(p_w->>'nodeId', '') ~ uuid_re then
    nid := (p_w->>'nodeId')::uuid;
  end if;
  rkey := case when kind = 'wife' and src = 'existing' then 'womanId'
               when (kind = 'mother' and src = 'existing_family') or kind = 'set_mother' then 'motherId'
               when kind = 'husband' and src = 'existing' then 'manId' end;
  if rkey is not null and coalesce(p_w->>rkey, '') ~ uuid_re then
    ref := (p_w->>rkey)::uuid;
  end if;
  if src = 'family_new' and coalesce(p_w->>'fatherId', '') ~ uuid_re then
    fid := (p_w->>'fatherId')::uuid;
  elsif kind = 'mother' and nid is not null then
    fid := private.women_father_of(nid);
  end if;
  return o || jsonb_strip_nulls(jsonb_build_object('nodeName', private.women_request_public_name(nid),
                                                   'personName', private.women_request_public_name(ref),
                                                   'fatherName', private.women_request_public_name(fid)));
end;
$$;

revoke all on function private.women_request_server_names(jsonb) from public, anon, authenticated;

-- تفاصيل الطلب بأسماء السيرفر (يستدعيها guard_admin_request_insert أول كل إدراج — قبل خروج السيرفر والإدارة المبكر)
create or replace function private.women_request_details_names(p_type text, p_details text)
returns text
language plpgsql
stable
security definer
set search_path to ''
as $$
declare
  d jsonb;
begin
  if p_type is distinct from 'tree_edit' or p_details is null then
    return p_details;
  end if;
  begin
    d := p_details::jsonb;
  exception when others then
    return p_details;
  end;
  if jsonb_typeof(d) is distinct from 'object' or jsonb_typeof(d->'women') is distinct from 'object' then
    return p_details;
  end if;
  return jsonb_set(d, '{women}', private.women_request_server_names(d->'women'))::text;
end;
$$;

revoke all on function private.women_request_details_names(text, text) from public, anon, authenticated;

-- ═══ ٢) المنفّذ: الزوجة والأم والزوج ═══
create or replace function private.apply_women_relative_request(p_w jsonb, p_role text)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  uuid_re   constant text := '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$';
  kind      text := p_w->>'kind';
  src       text := case when jsonb_typeof(p_w->'source') = 'string' then p_w->>'source' else '' end;
  nm        text := btrim(regexp_replace(coalesce(p_w->>'name', ''), '\s+', ' ', 'g'));
  nm_first  text;
  nm_key    text;
  ref_key   text;
  ref_id    uuid;
  v_birth   date;
  v_death   date;
  dead      boolean;
  node      public.women_members%rowtype;   -- صاحب القرابة (nodeId)
  w         public.women_members%rowtype;   -- الزوجة / الأم / الزوج
  f         public.women_members%rowtype;   -- أبوها (family_new)
  fa        uuid;                           -- أبو صاحب القرابة (الأم)
  fa_name   text;
  par_full  text;
  node_name text;
  w_name    text;
  f_name    text;
  linked    boolean := false;               -- رابط جديد لسجل موجود
  added     boolean := false;               -- سجل جديد
  rk        integer;                        -- رتبة حماية المراجع
  gfa       uuid;                           -- أبو أبي صاحب القرابة (للعمّة)
  cnt       integer;                        -- عدد المرشّحات بالاسم (women_ambiguous)
  v_self    text := nullif(current_setting('family.women_requester', true), '');   -- صاحب الطلب (يضعه المقرِّر)
begin
  if kind is null or kind not in ('wife', 'mother', 'husband')
     or coalesce(p_w->>'nodeId', '') !~ uuid_re
     or not ((kind = 'wife' and src in ('existing', 'family_new', 'outside'))
          or (kind = 'mother' and src in ('existing_family', 'family_new', 'outside'))
          or (kind = 'husband' and src in ('existing', 'outside')))
     or coalesce(jsonb_typeof(p_w->'deceased'), 'null') not in ('boolean', 'null') then
    raise exception 'bad_payload' using errcode = '22023', hint = 'bad_payload', detail = 'women';
  end if;
  -- مثل سياسات الكتابة في women_members و add_outside_husband: المالك والمدير والمراقب
  if coalesce(p_role, '') not in ('owner', 'admin', 'monitor') then
    raise exception 'not_allowed' using errcode = '42501', hint = 'not_allowed';
  end if;
  -- التواريخ بنمط الحارس، والاسم نص (مراجعة ٣): طلب تُدرجه الإدارة لا يمرّ بالحارس
  if coalesce(jsonb_typeof(p_w->'birth'), 'null') not in ('string', 'null')
     or coalesce(jsonb_typeof(p_w->'death'), 'null') not in ('string', 'null')
     or coalesce(p_w->>'birth', '') !~ '^([0-9]{4}-[0-9]{2}-[0-9]{2})?$'
     or coalesce(p_w->>'death', '') !~ '^([0-9]{4}-[0-9]{2}-[0-9]{2})?$'
     or (src in ('family_new', 'outside') and jsonb_typeof(p_w->'name') is distinct from 'string') then
    raise exception 'bad_payload' using errcode = '22023', hint = 'bad_payload', detail = 'women.fields';
  end if;
  -- حماية المراجع (مراجعة ٢٠٢٦-١٢-٠٢): أعلى رتبة بين الشخص المرجعي وأب العقدة («الأم») — كما في assert_admin_request_decider
  -- (العقدة نفسها يفحصها المقرِّر). صاحب الطلب مستثنى كما في المقرِّر (مراجعة ٢): يضعه assert_admin_request_decider في
  -- المعاملة (family.women_requester) ويُمسح هنا بعد قراءته — بلا مقرِّر لا استثناء
  perform set_config('family.women_requester', '', true);
  rk := private.women_request_rank(p_w, case when v_self is null then '{}'::uuid[] else array[v_self::uuid] end, false);
  if (rk = 3 and coalesce(p_role, '') <> 'owner') or (rk in (1, 2) and coalesce(p_role, '') not in ('owner', 'admin')) then
    raise exception 'protected_target' using errcode = '42501', hint = 'protected_target';
  end if;
  begin
    v_birth := nullif(btrim(coalesce(p_w->>'birth', '')), '')::date;
    v_death := nullif(btrim(coalesce(p_w->>'death', '')), '')::date;
  exception when others then
    raise exception 'bad_payload' using errcode = '22023', hint = 'bad_payload', detail = 'women.date';
  end;
  dead := coalesce((p_w->>'deceased')::boolean, false);
  ref_key := case
    when src = 'family_new' then 'fatherId'
    when kind = 'wife' and src = 'existing' then 'womanId'
    when kind = 'mother' and src = 'existing_family' then 'motherId'
    when kind = 'husband' and src = 'existing' then 'manId'
  end;
  if ref_key is not null then
    if coalesce(p_w->>ref_key, '') !~ uuid_re then
      raise exception 'bad_payload' using errcode = '22023', hint = 'bad_payload', detail = 'women.' || ref_key;
    end if;
    ref_id := (p_w->>ref_key)::uuid;
  end if;
  if src in ('family_new', 'outside') then
    if nm = '' then
      raise exception 'bad_payload' using errcode = '22023', hint = 'bad_payload', detail = 'women.name';
    end if;
    if length(nm) > 120 then
      raise exception 'الاسم طويل' using errcode = '22023', hint = 'name_too_long';
    end if;
  end if;
  nm_first := split_part(nm, ' ', 1);
  nm_key := public.child_name_key(nm_first);

  select * into node from public.women_members where id = (p_w->>'nodeId')::uuid for update;
  if not found then
    raise exception 'women_node_not_found' using errcode = 'P0002', hint = 'women_node_not_found';
  end if;
  node_name := coalesce(nullif(btrim(node.first_name), ''), node.full_name);

  -- ═══ زوجة لرجل ═══
  if kind = 'wife' then
    if lower(coalesce(node.gender, '')) <> 'male'
       or exists (select 1 from public.profiles p where p.id = node.id and lower(coalesce(p.gender, 'male')) = 'female') then
      raise exception 'women_wrong_gender' using errcode = 'P0001', hint = 'women_wrong_gender';
    end if;

    if src = 'existing' then
      -- بنت من العائلة موجودة (WomenStore.setHusbandId)
      select * into w from public.women_members where id = ref_id for update;
      if not found then
        raise exception 'women_person_not_found' using errcode = 'P0002', hint = 'women_person_not_found';
      end if;
      if lower(coalesce(w.gender, '')) <> 'female' then
        raise exception 'women_wrong_gender' using errcode = 'P0001', hint = 'women_wrong_gender';
      end if;
      if w.parent_id is null then
        raise exception 'women_not_daughter' using errcode = 'P0001', hint = 'women_not_daughter';
      end if;
      -- لا دوائر: ليست هو، ولا أمّه، ولا بنته، ولا أخته، ولا عمّته
      if w.id = node.id or w.id = node.mother_id or w.parent_id = node.id or w.parent_id = node.parent_id
         or w.parent_id = private.women_father_of(node.parent_id) then
        raise exception 'women_circular' using errcode = 'P0001', hint = 'women_circular';
      end if;
      if w.husband_id is distinct from node.id then
        if w.husband_id is not null then
          raise exception 'women_has_husband' using errcode = 'P0001', hint = 'women_has_husband';
        end if;
        if coalesce(p_role, '') not in ('owner', 'admin') and private.women_node_rank(w.id, '{}'::uuid[]) > 0 then
          raise exception 'protected_target' using errcode = '42501', hint = 'protected_target';
        end if;
        update public.women_members set husband_id = node.id, is_married = true where id = w.id;
        linked := true;
      end if;

    elsif src = 'family_new' then
      select * into f from public.women_members where id = ref_id for update;   -- قبولان معاً لا يكرّران
      if not found then
        raise exception 'women_father_not_found' using errcode = 'P0002', hint = 'women_father_not_found';
      end if;
      if lower(coalesce(f.gender, 'male')) <> 'male' then
        raise exception 'women_wrong_gender' using errcode = 'P0001', hint = 'women_wrong_gender';
      end if;
      -- لا دوائر: ليست بنته ولا أخته ولا عمّته
      if f.id = node.id or f.id = node.parent_id or f.id = private.women_father_of(node.parent_id) then
        raise exception 'women_circular' using errcode = 'P0001', hint = 'women_circular';
      end if;
      -- بنت لأبيها بنفس الاسم الأول: زوجته أصلاً، أو بلا زوج فتُربط بدل الإضافة — بلا المخفيات، ولا متوفاة إلا لطلب
      -- عن متوفاة، وأكثر من واحدة بلا زوج ← women_ambiguous (مراجعة ٢٠٢٦-١٢-٠٢)
      select * into w from public.women_members c
       where c.parent_id = f.id and lower(coalesce(c.gender, '')) = 'female'
         and public.child_name_key(split_part(btrim(c.first_name), ' ', 1)) = nm_key
         and c.husband_id = node.id and not coalesce(c.is_hidden_from_tree, false)
       order by c.sort_order, c.created_at
       limit 1;
      if not found then
        select count(*) into cnt from public.women_members c
         where c.parent_id = f.id and lower(coalesce(c.gender, '')) = 'female'
           and public.child_name_key(split_part(btrim(c.first_name), ' ', 1)) = nm_key
           and c.husband_id is null and not coalesce(c.is_hidden_from_tree, false)
           and (dead or not coalesce(c.is_deceased, false));
        if cnt > 1 then
          raise exception 'women_ambiguous' using errcode = 'P0001', hint = 'women_ambiguous';
        end if;
        select * into w from public.women_members c
         where c.parent_id = f.id and lower(coalesce(c.gender, '')) = 'female'
           and public.child_name_key(split_part(btrim(c.first_name), ' ', 1)) = nm_key
           and c.husband_id is null and not coalesce(c.is_hidden_from_tree, false)
           and (dead or not coalesce(c.is_deceased, false))
         limit 1
         for update;
      end if;
      if found then
        if w.husband_id is null then
          if coalesce(p_role, '') not in ('owner', 'admin') and private.women_node_rank(w.id, '{}'::uuid[]) > 0 then
            raise exception 'protected_target' using errcode = '42501', hint = 'protected_target';
          end if;
          update public.women_members set husband_id = node.id, is_married = true where id = w.id;
          linked := true;
        end if;
      else
        -- «أضفها تحت أبيها» للإدارة (WomenStore.addChild … isMarried, husbandId) بتسمية نوع child
        par_full := coalesce(nullif(btrim(f.full_name), ''), f.first_name);
        if par_full is null then
          select p.full_name into par_full from public.profiles p where p.id = f.id;
        end if;
        insert into public.women_members (first_name, full_name, parent_id, gender, birth_date, is_deceased, death_date,
                                          sort_order, is_married, husband_id)
        values (nm_first, btrim(nm_first || ' ' || coalesce(par_full, '')), f.id, 'female', v_birth, dead,
                case when dead then v_death end,
                coalesce((select max(c.sort_order) + 1 from public.women_members c where c.parent_id = f.id), 0),
                true, node.id)
        returning * into w;
        added := true;
      end if;
      f_name := coalesce(nullif(btrim(f.first_name), ''), f.full_name);

    else
      -- من خارج العائلة (WomenStore.addWife … isMarried: true، و add_self_wife_direct): الاسم كما كُتب. نفس الشخص
      -- بالاسم الكامل فقط (women_same_outside_name) — لا بالاسم الأول (مراجعة ٢٠٢٦-١٢-٠٢)
      select * into w from public.women_members c
       where c.husband_id = node.id and lower(coalesce(c.gender, '')) = 'female'
         and not coalesce(c.is_hidden_from_tree, false)
         and private.women_same_outside_name(coalesce(nullif(btrim(c.full_name), ''), c.first_name), nm)
       order by c.created_at
       limit 1;
      if not found then
        insert into public.women_members (first_name, full_name, husband_id, gender, sort_order,
                                          birth_date, is_deceased, death_date, is_married)
        values (nm, nm, node.id, 'female', 0, v_birth, dead, case when dead then v_death end, true)
        returning * into w;
        added := true;
      end if;
    end if;

    w_name := coalesce(nullif(btrim(w.first_name), ''), w.full_name);
    return jsonb_build_object('id', w.id, 'body', case
      when added and src = 'family_new' then
        'تمت إضافة «' || w_name || '» بنتاً لـ«' || coalesce(f_name, '') || '» وزوجةً لـ«' || node_name || '»'
      when added then 'تمت إضافة «' || w_name || '» زوجةً لـ«' || node_name || '»'
      when linked then 'تم ربط «' || w_name || '» زوجةً لـ«' || node_name || '»'
      else 'موجودة في الشجرة: «' || w_name || '» زوجةً لـ«' || node_name || '»' end);
  end if;

  -- ═══ أمّ لابن/بنت ═══ (زوجةٌ لأبيه ثم أمّه — الأب = node.parent_id)
  if kind = 'mother' then
    fa := node.parent_id;
    if fa is null then
      raise exception 'women_needs_father' using errcode = 'P0001', hint = 'women_needs_father';
    end if;
    perform 1 from public.women_members x where x.id = fa for update;   -- قبولان معاً لا يكرّران (مراجعة ٢٠٢٦-١٢-٠٢)
    gfa := private.women_father_of(fa);
    select coalesce(nullif(btrim(x.first_name), ''), x.full_name) into fa_name from public.women_members x where x.id = fa;

    -- له أم مسجّلة: نفس الطلب منفَّذ (موجودة)، وغيرها لا تُستبدل
    if node.mother_id is not null then
      select * into w from public.women_members where id = node.mother_id;
      w_name := coalesce(nullif(btrim(w.first_name), ''), w.full_name);
      if (src = 'existing_family' and node.mother_id = ref_id)
         or (src = 'family_new' and w.parent_id = ref_id
             and public.child_name_key(split_part(btrim(coalesce(w.first_name, '')), ' ', 1)) = nm_key)
         or (src = 'outside' and private.women_same_outside_name(coalesce(nullif(btrim(w.full_name), ''), w.first_name), nm)) then
        return jsonb_build_object('id', w.id, 'body', 'موجودة في الشجرة: «' || coalesce(w_name, '') || '» أمّاً لـ«' || node_name || '»');
      end if;
      raise exception 'women_has_mother' using errcode = 'P0001', hint = 'women_has_mother';
    end if;

    if src = 'existing_family' then
      -- بنت من العائلة (linkFamilyMother / add_or_link_self_relative 'mother')
      select * into w from public.women_members where id = ref_id for update;
      if not found then
        raise exception 'women_person_not_found' using errcode = 'P0002', hint = 'women_person_not_found';
      end if;
      if lower(coalesce(w.gender, '')) <> 'female' then
        raise exception 'women_wrong_gender' using errcode = 'P0001', hint = 'women_wrong_gender';
      end if;
      if w.parent_id is null then
        raise exception 'women_not_daughter' using errcode = 'P0001', hint = 'women_not_daughter';
      end if;
      -- لا دوائر: ليست هو، ولا أباه، ولا بنته، ولا أخته، ولا عمّته
      if w.id = node.id or w.id = fa or w.parent_id = node.id or w.parent_id = fa or w.parent_id = gfa then
        raise exception 'women_circular' using errcode = 'P0001', hint = 'women_circular';
      end if;
      if w.husband_id is not null and w.husband_id <> fa then
        raise exception 'women_has_husband' using errcode = 'P0001', hint = 'women_has_husband';
      end if;
      if w.husband_id is null then
        if coalesce(p_role, '') not in ('owner', 'admin') and private.women_node_rank(w.id, '{}'::uuid[]) > 0 then
          raise exception 'protected_target' using errcode = '42501', hint = 'protected_target';
        end if;
        update public.women_members set husband_id = fa, is_married = true where id = w.id;
        linked := true;
      end if;
    else
      -- للأب زوجة هي نفسها (لا تكرار): من العائلة بنت الأب المذكور بنفس الاسم الأول، ومن خارجها بالاسم الكامل
      select * into w from public.women_members c
       where c.husband_id = fa and lower(coalesce(c.gender, '')) = 'female'
         and not coalesce(c.is_hidden_from_tree, false)
         and ((src = 'family_new' and c.parent_id = ref_id
               and public.child_name_key(split_part(btrim(c.first_name), ' ', 1)) = nm_key)
           or (src = 'outside'
               and private.women_same_outside_name(coalesce(nullif(btrim(c.full_name), ''), c.first_name), nm)))
       order by c.created_at
       limit 1;
      if not found then
        if src = 'family_new' then
          select * into f from public.women_members where id = ref_id for update;   -- قبولان معاً لا يكرّران
          if not found then
            raise exception 'women_father_not_found' using errcode = 'P0002', hint = 'women_father_not_found';
          end if;
          if lower(coalesce(f.gender, 'male')) <> 'male' then
            raise exception 'women_wrong_gender' using errcode = 'P0001', hint = 'women_wrong_gender';
          end if;
          -- لا دوائر: الأم ليست بنته ولا أخته ولا عمّته
          if f.id = node.id or f.id = fa or f.id = gfa then
            raise exception 'women_circular' using errcode = 'P0001', hint = 'women_circular';
          end if;
          f_name := coalesce(nullif(btrim(f.first_name), ''), f.full_name);
          -- بنت لأبيها بنفس الاسم وبلا زوج ← تُربط بدل الإضافة — بلا المخفيات، ولا متوفاة إلا لطلب عن متوفاة،
          -- وأكثر من واحدة ← women_ambiguous (مراجعة ٢٠٢٦-١٢-٠٢)
          select count(*) into cnt from public.women_members c
           where c.parent_id = f.id and lower(coalesce(c.gender, '')) = 'female' and c.husband_id is null
             and public.child_name_key(split_part(btrim(c.first_name), ' ', 1)) = nm_key
             and not coalesce(c.is_hidden_from_tree, false) and (dead or not coalesce(c.is_deceased, false));
          if cnt > 1 then
            raise exception 'women_ambiguous' using errcode = 'P0001', hint = 'women_ambiguous';
          end if;
          select * into w from public.women_members c
           where c.parent_id = f.id and lower(coalesce(c.gender, '')) = 'female' and c.husband_id is null
             and public.child_name_key(split_part(btrim(c.first_name), ' ', 1)) = nm_key
             and not coalesce(c.is_hidden_from_tree, false) and (dead or not coalesce(c.is_deceased, false))
           order by c.sort_order, c.created_at
           limit 1
           for update;
          if found then
            if coalesce(p_role, '') not in ('owner', 'admin') and private.women_node_rank(w.id, '{}'::uuid[]) > 0 then
              raise exception 'protected_target' using errcode = '42501', hint = 'protected_target';
            end if;
            update public.women_members set husband_id = fa, is_married = true where id = w.id;
            linked := true;
          else
            -- addMotherUnderFather للإدارة: بنت لأبيها (add_family_child) ثم زوجةٌ للأب (setHusbandId)
            par_full := coalesce(nullif(btrim(f.full_name), ''), f.first_name);
            if par_full is null then
              select p.full_name into par_full from public.profiles p where p.id = f.id;
            end if;
            insert into public.women_members (first_name, full_name, parent_id, gender, birth_date, is_deceased, death_date,
                                              sort_order, is_married, husband_id)
            values (nm_first, btrim(nm_first || ' ' || coalesce(par_full, '')), f.id, 'female', v_birth, dead,
                    case when dead then v_death end,
                    coalesce((select max(c.sort_order) + 1 from public.women_members c where c.parent_id = f.id), 0),
                    true, fa)
            returning * into w;
            added := true;
          end if;
        else
          -- من خارج العائلة (WomenStore.addMother … husbandId: الأب): الاسم كما كُتب
          insert into public.women_members (first_name, full_name, gender, sort_order, birth_date, is_deceased, death_date,
                                            is_married, husband_id)
          values (nm, nm, 'female', 0, v_birth, dead, case when dead then v_death end, true, fa)
          returning * into w;
          added := true;
        end if;
      end if;
    end if;

    update public.women_members set mother_id = w.id where id = node.id;
    w_name := coalesce(nullif(btrim(w.first_name), ''), w.full_name);
    return jsonb_build_object('id', w.id, 'body', case
      when added and src = 'family_new' then
        'تمت إضافة «' || w_name || '» بنتاً لـ«' || coalesce(f_name, '') || '» وزوجةً لـ«' || coalesce(fa_name, '')
        || '» وأمّاً لـ«' || node_name || '»'
      when added or linked then
        case when added then 'تمت إضافة «' else 'تم ربط «' end || w_name || '» زوجةً لـ«' || coalesce(fa_name, '')
        || '» وأمّاً لـ«' || node_name || '»'
      else 'تم تحديد «' || w_name || '» أمّاً لـ«' || node_name || '»' end);
  end if;

  -- ═══ زوج لامرأة ═══
  if lower(coalesce(node.gender, '')) <> 'female' then
    raise exception 'women_wrong_gender' using errcode = 'P0001', hint = 'women_wrong_gender';
  end if;
  -- لها زوج مسجّل: نفس الطلب منفَّذ (موجود)، وغيره لا يُستبدل
  if node.husband_id is not null then
    select * into w from public.women_members where id = node.husband_id;
    w_name := coalesce(nullif(btrim(w.first_name), ''), w.full_name);
    if (src = 'existing' and node.husband_id = ref_id)
       or (src = 'outside' and private.women_same_outside_name(coalesce(nullif(btrim(w.full_name), ''), w.first_name), nm)) then
      return jsonb_build_object('id', w.id, 'body', 'موجود في الشجرة: «' || coalesce(w_name, '') || '» زوجاً لـ«' || node_name || '»');
    end if;
    raise exception 'women_has_husband' using errcode = 'P0001', hint = 'women_has_husband';
  end if;

  if src = 'existing' then
    -- رجل من الشجرة العامة (pickHusband / women_family_set_husband_direct)
    select * into w from public.women_members where id = ref_id;
    if not found then
      raise exception 'women_person_not_found' using errcode = 'P0002', hint = 'women_person_not_found';
    end if;
    if lower(coalesce(w.gender, 'male')) <> 'male'
       or exists (select 1 from public.profiles p where p.id = w.id and lower(coalesce(p.gender, 'male')) = 'female') then
      raise exception 'women_wrong_gender' using errcode = 'P0001', hint = 'women_wrong_gender';
    end if;
    if not exists (select 1 from public.profiles p where p.id = w.id) then
      raise exception 'women_not_family_man' using errcode = 'P0001', hint = 'women_not_family_man';
    end if;
    -- لا دوائر: ليس هي، ولا أباها، ولا ابنها، ولا أخاها
    if w.id = node.id or w.id = node.parent_id or w.mother_id = node.id
       or (node.parent_id is not null and private.women_father_of(w.id) = node.parent_id) then
      raise exception 'women_circular' using errcode = 'P0001', hint = 'women_circular';
    end if;
    update public.women_members set husband_id = w.id, is_married = true where id = node.id;
    linked := true;
  else
    -- نفس كتابات public.add_outside_husband (والميلاد/الوفاة إن أُرسلا)
    if not public.config_bool('daughter_sons_enabled', true) then
      raise exception 'الخيار مطفأ من الإعدادات' using errcode = 'P0001', hint = 'feature_off';
    end if;
    insert into public.women_members (id, first_name, full_name, gender, parent_id, is_married, is_deceased,
                                      is_outside_family, sort_order, birth_date, death_date)
    values (gen_random_uuid(), split_part(nm, ' ', 1), nm, 'male', null, true, dead, true, 0,
            v_birth, case when dead then v_death end)
    returning * into w;
    update public.women_members set husband_id = w.id, is_married = true where id = node.id;
    added := true;
  end if;
  w_name := case when added then nm else coalesce(nullif(btrim(w.first_name), ''), w.full_name) end;
  return jsonb_build_object('id', w.id, 'body',
    case when added then 'تمت إضافة «' else 'تم ربط «' end || w_name || '» زوجاً لـ«' || node_name || '»');
end;
$$;

revoke all on function private.apply_women_relative_request(jsonb, text) from public, anon, authenticated;

-- ═══ ٣) apply_women_request: الأنواع الثلاثة إلى المنفّذ الجديد، والباقي كما هو حرفياً ═══
do $mig$
declare
  src    text := pg_get_functiondef('private.apply_women_request(jsonb,text)'::regprocedure);
  anchor text := $a$begin
  if kind is null or kind not in ('child', 'sister', 'edit_name', 'edit_birth', 'deceased', 'delete', 'set_mother')$a$;
  patch  text := $a$begin
  -- الزوجة والأم والزوج (٢٠٢٦-١٢-٠١): منفّذ مستقل — الأنواع السابقة كما هي
  if kind in ('wife', 'mother', 'husband') then
    return private.apply_women_relative_request(p_w, p_role);
  end if;
  if kind is null or kind not in ('child', 'sister', 'edit_name', 'edit_birth', 'deceased', 'delete', 'set_mother')$a$;
begin
  if position('apply_women_relative_request' in src) > 0 then
    return;  -- مطبَّق
  end if;
  if position(anchor in src) = 0 then
    raise exception 'apply_women_request anchor not found — function changed, update this migration';
  end if;
  execute replace(src, anchor, patch);
end
$mig$;

-- ═══ مراجعة المنتقد (٢٠٢٦-١٢-٠٢): رقع على دوال حية (الباقي فيها كما هو حرفياً) ═══
-- أ) assert_admin_request_decider: رتبة طلب شجرة النساء = أعلى رتبة بين العقدة والشخص المرجعي وأب العقدة («الأم») وزوج
--    العقدة الأنثى («ابن/بنت/أخت» القديمة) — private.women_request_rank. كان يفحص nodeId وحده: عضو يرسل family_new
--    بـ fatherId = المالك فيقبله المراقب (بنت تحت المالك)، أو husband/existing بـ manId = المالك.
-- ب) guard_admin_request_insert: أول كل إدراج (قبل خروج السيرفر والإدارة المبكر) details.women بأسماء السيرفر
--    (nodeName/personName/fatherName بما يحتاجه النوع، والمخفي «—») ويُمسح ما أرسله التطبيق.
--    والمقرِّر يترك صاحب الطلب في المعاملة (family.women_requester) ليستثنيه المنفّذ كما يستثنيه هو.
-- ج) repoint_women_node: علامة المعاملة family.repointing حول نسخ العقدة (بدل استثناء created_at القابل للتجاوز).
do $mig$
declare
  src text;
  a1  text := $a$          rk := private.women_node_rank((d->'women'->>'nodeId')::uuid, array[r.requester_id]);$a$;
  p1  text := $a$          rk := private.women_request_rank(d->'women', array[r.requester_id], true);   -- 20261201150000
          perform set_config('family.women_requester', coalesce(r.requester_id::text, ''), true);$a$;
  a5  text := $a$        if prob = 'women_anchor_mismatch' then$a$;
  p5  text := $a$        if prob is not null and prob <> 'women_anchor_mismatch' then   -- 20261201150000: أي مشكلة ← لا يُنفَّذ
          raise exception 'بيانات شجرة النساء في الطلب غير صالحة — لا يُنفَّذ'
            using errcode = '22023', detail = 'women.' || prob,
                  hint = case when prob in ('women_person_not_found', 'women_node_not_found') then prob else 'bad_payload' end;
        end if;
        if prob = 'women_anchor_mismatch' then$a$;
  a6  text := $a$  select * into r from public.admin_requests where id = p_request_id for update;$a$;
  p6  text := $a$  select * into r from public.admin_requests where id = p_request_id for update;
  perform set_config('family.women_requester', '', true);   -- 20261201150000: لا استثناء إلا لطلب شجرة النساء$a$;
  a2  text := $a$
begin
$a$;
  p2  text := $a$
begin
  -- أسماء شجرة النساء من السيرفر لكل إدراج — قبل خروج السيرفر والإدارة المبكر (20261201150000)
  new.details := private.women_request_details_names(new.request_type, new.details);
$a$;
  a3  text := $a$  insert into public.women_members
  select (jsonb_populate_record($a$;
  p3  text := $a$  perform set_config('family.repointing', 'on', true);   -- 20261201150000: نسخ لا اسم جديد
  insert into public.women_members
  select (jsonb_populate_record($a$;
  a4  text := $a$  on conflict (id) do nothing;$a$;
  p4  text := $a$  on conflict (id) do nothing;
  perform set_config('family.repointing', '', true);$a$;
begin
  src := pg_get_functiondef('private.assert_admin_request_decider(uuid,text)'::regprocedure);
  if position('women_request_rank' in src) = 0 then
    if (length(src) - length(replace(src, a1, ''))) / length(a1) <> 1
       or (length(src) - length(replace(src, a5, ''))) / length(a5) <> 1
       or (length(src) - length(replace(src, a6, ''))) / length(a6) <> 1 then
      raise exception 'assert_admin_request_decider anchors not found once — function changed, update this migration';
    end if;
    execute replace(replace(replace(src, a1, p1), a5, p5), a6, p6);
  end if;
  src := pg_get_functiondef('public.guard_admin_request_insert()'::regprocedure);
  if position('women_request_details_names' in src) = 0 then
    if (length(src) - length(replace(src, a2, ''))) / length(a2) <> 1 then
      raise exception 'guard_admin_request_insert anchor not found once — function changed, update this migration';
    end if;
    execute replace(src, a2, p2);
  end if;
  src := pg_get_functiondef('public.repoint_women_node(uuid,uuid)'::regprocedure);
  if position('family.repointing' in src) = 0 then
    if (length(src) - length(replace(src, a3, ''))) / length(a3) <> 1
       or (length(src) - length(replace(src, a4, ''))) / length(a4) <> 1 then
      raise exception 'repoint_women_node anchors not found once — function changed, update this migration';
    end if;
    execute replace(replace(src, a3, p3), a4, p4);
  end if;
end
$mig$;

-- ═══ ٤) الحارس عند الإدراج: الأنواع الثلاثة بحقولها + الاسم الثلاثي (الأنواع السابقة كما هي) ═══
create or replace function private.women_request_problem(p_w jsonb, p_member uuid, p_self uuid[])
returns text
language plpgsql
stable
security definer
set search_path to ''
as $function$
declare
  uuid_re constant text := '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$';
  date_re constant text := '^([0-9]{4}-[0-9]{2}-[0-9]{2})?$';
  node    record;
  kind    text;
  src     text;
  ref_key text;
  nm      text;
begin
  if p_w is null or jsonb_typeof(p_w) <> 'object'
     or coalesce(p_w->>'kind', '') not in ('child', 'sister', 'edit_name', 'edit_birth', 'deceased', 'delete', 'set_mother',
                                           'wife', 'mother', 'husband')
     or coalesce(p_w->>'nodeId', '') !~ uuid_re then
    return 'women_invalid';
  end if;
  kind := p_w->>'kind';
  -- الزوجة والأم والزوج (20261201150000): المصدر معروف، معرّفه uuid موجود، والاسم للمصادر النصية
  if kind in ('wife', 'mother', 'husband') then
    src := case when jsonb_typeof(p_w->'source') = 'string' then p_w->>'source' end;
    if src is null
       or not ((kind = 'wife' and src in ('existing', 'family_new', 'outside'))
            or (kind = 'mother' and src in ('existing_family', 'family_new', 'outside'))
            or (kind = 'husband' and src in ('existing', 'outside'))) then
      return 'women_invalid';
    end if;
    ref_key := case
      when src = 'family_new' then 'fatherId'
      when kind = 'wife' and src = 'existing' then 'womanId'
      when kind = 'mother' and src = 'existing_family' then 'motherId'
      when kind = 'husband' and src = 'existing' then 'manId'
    end;
    if ref_key is not null
       and (jsonb_typeof(p_w->ref_key) is distinct from 'string' or (p_w->>ref_key) !~ uuid_re) then
      return 'women_invalid';
    end if;
    if src in ('family_new', 'outside') then
      if jsonb_typeof(p_w->'name') is distinct from 'string' then
        return 'women_invalid';
      end if;
      nm := btrim(regexp_replace(p_w->>'name', '\s+', ' ', 'g'));
      if nm = '' or length(nm) > 120 then
        return 'women_invalid';
      end if;
    end if;
    if coalesce(jsonb_typeof(p_w->'deceased'), 'null') not in ('boolean', 'null')
       or coalesce(jsonb_typeof(p_w->'birth'), 'null') not in ('string', 'null')
       or coalesce(jsonb_typeof(p_w->'death'), 'null') not in ('string', 'null')
       or coalesce(p_w->>'birth', '') !~ date_re
       or coalesce(p_w->>'death', '') !~ date_re then
      return 'women_invalid';
    end if;
    if ref_key is not null
       and not exists (select 1 from public.women_members w where w.id = (p_w->>ref_key)::uuid) then
      return 'women_person_not_found';
    end if;
  end if;
  select w.id, w.parent_id, w.husband_id into node from public.women_members w where w.id = (p_w->>'nodeId')::uuid;
  if not found then
    return 'women_node_not_found';
  end if;
  -- مرساة الطلب (member_id) كما يختارها التطبيقان: العقدة، أبوها، زوجها، وإلا مقدّم الطلب.
  -- إصلاح (20261201150000): كانت المقارنة بلا coalesce — عقدة بلا زوج (husband_id فارغ) تعطي NULL فيمرّ أي member_id
  -- (كل الرجال والبنات غير المتزوجات). لا طلب منظّم محفوظ يتأثر (٠ طلبات women في admin_requests يوم ٢٠٢٦-١٢-٠١).
  if p_member is null or not coalesce(p_member = node.id or p_member = node.parent_id or p_member = node.husband_id
                                      or p_member = any (coalesce(p_self, '{}'::uuid[])), false) then
    return 'women_anchor_mismatch';
  end if;
  -- من خارج العائلة: الاسم الثلاثي (يرفع الخطأ برسالته، hint = name_needs_three_parts)
  if src = 'outside' then
    perform private.assert_outside_name_parts(nm);
  end if;
  return null;
end;
$function$;

-- ═══ ٥) دوال «عائلتي» التي تُنشئ شخصاً من خارج العائلة بالاسم: الاسم الثلاثي عند الإرسال ═══
-- (الدوال الداخلية _direct كما هي: القبول من الإدارة ينفّذ الطلبات المعلّقة بأسمائها)
create or replace function public.add_self_wife(p_name text, p_hidden boolean default false)
returns uuid
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  perform private.assert_my_family_allowed();   -- 20261128190000
  perform private.assert_outside_name_parts(p_name);   -- 20261201150000 الاسم الثلاثي
  if not private.self_relative_needs_request() then
    return private.add_self_wife_direct(p_name, p_hidden);
  end if;
  begin
    perform private.add_self_wife_direct(p_name, p_hidden);
    raise exception 'dry_run' using errcode = 'P0099';
  exception when sqlstate 'P0099' then null;
  end;
  perform private.self_relative_request('add_self_wife',
    jsonb_build_object('p_name', btrim(coalesce(p_name, '')), 'p_hidden', coalesce(p_hidden, false)), 'wife', p_name);
  return null;
end $function$;

create or replace function public.add_self_mother(p_name text)
returns uuid
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  perform private.assert_my_family_allowed();   -- 20261128190000
  perform private.assert_outside_name_parts(p_name);   -- 20261201150000 الاسم الثلاثي
  if not private.self_relative_needs_request() then
    return private.add_self_mother_direct(p_name);
  end if;
  begin
    perform private.add_self_mother_direct(p_name);
    raise exception 'dry_run' using errcode = 'P0099';
  exception when sqlstate 'P0099' then null;
  end;
  perform private.self_relative_request('add_self_mother',
    jsonb_build_object('p_name', btrim(coalesce(p_name, ''))), 'mother', p_name);
  return null;
end $function$;

create or replace function public.women_family_set_husband(p_family_id uuid default null::uuid, p_name text default null::text,
                                                           p_deceased boolean default false, p_visible boolean default false)
returns uuid
language plpgsql
security definer
set search_path to 'public'
as $function$
declare nm text;
begin
  -- زوج من خارج العائلة بالاسم: الاسم الثلاثي (20261201150000)
  if p_family_id is null then
    perform private.assert_outside_name_parts(p_name);
  end if;
  if not private.self_relative_needs_request() then
    return private.women_family_set_husband_direct(p_family_id, p_name, p_deceased, p_visible);
  end if;
  begin
    perform private.women_family_set_husband_direct(p_family_id, p_name, p_deceased, p_visible);
    raise exception 'dry_run' using errcode = 'P0099';
  exception when sqlstate 'P0099' then null;
  end;
  nm := coalesce(nullif(btrim(coalesce(p_name, '')), ''),
                 (select w.full_name from public.women_members w where w.id = p_family_id));
  perform private.self_relative_request('women_family_set_husband',
    jsonb_build_object('p_family_id', p_family_id, 'p_name', nullif(btrim(coalesce(p_name, '')), ''),
                       'p_deceased', coalesce(p_deceased, false), 'p_visible', coalesce(p_visible, false)),
    'husband', nm);
  return null;
end $function$;

-- ═══ ٦) الكتابة المباشرة من التطبيقات (الإدارة تضيف الأزواج بكتابة مباشرة لا بدالة): الاسم الثلاثي على الجدول نفسه ═══
-- «من خارج العائلة» = is_outside_family بعد محفّزَي العلامة (trg_women_outside_flag / _male_flag — يعملان قبله أبجدياً):
-- الزوجة أو الأم بلا أب في الشجرة، والزوج من خارج العائلة، ومن يعلّمه المحفّز. يُفحص:
--   · الإدراج — إلا نسخة سجل موجود بمعرّف جديد (repoint_women_node عند ربط الحساب: created_at والاسم نفسهما)؛
--   · التعديل الذي يغيّر الاسم فقط — تعديل عمود آخر أو تعليم «من خارج العائلة» بلا تغيير الاسم يمرّ
--     (٤٥ اسماً قديماً أقل من ثلاث وحدات يوم ٢٠٢٦-١٢-٠١).
-- السيرفر وصيانة SQL بلا مستخدم خارجه (assert_outside_name_parts).
create or replace function private.women_outside_name_guard()
returns trigger
language plpgsql
security definer
set search_path to ''
as $$
declare
  nm   text := coalesce(nullif(btrim(new.full_name), ''), new.first_name);
  oldn text;
  oc   integer;
begin
  if not coalesce(new.is_outside_family, false) then
    return new;
  end if;
  -- نسخ العقدة بمعرّف جديد: repoint_women_node تضع علامة المعاملة family.repointing حول النسخ (لا اسم جديد)
  if coalesce(current_setting('family.repointing', true), '') = 'on' then
    return new;
  end if;
  if tg_op = 'UPDATE' then
    oldn := coalesce(nullif(btrim(old.full_name), ''), old.first_name, '');
    -- تصحيح اسم قديم يمرّ ما دام لا ينقص (مراجعة ٢٠٢٦-١٢-٠٢): أجزاء الجديد ≥ أقلّ(٣، أجزاء القديم)؛ القديم الفارغ = ٣
    oc := private.name_unit_count(oldn);
    if oc = 0 then
      oc := 3;
    end if;
    if btrim(regexp_replace(coalesce(nm, ''), '\s+', ' ', 'g')) = btrim(regexp_replace(oldn, '\s+', ' ', 'g'))
       or private.name_unit_count(nm) >= least(3, oc) then
      return new;
    end if;
  end if;
  perform private.assert_outside_name_parts(nm);
  return new;
end;
$$;

revoke all on function private.women_outside_name_guard() from public, anon, authenticated;

drop trigger if exists trg_zy_women_outside_name on public.women_members;
create trigger trg_zy_women_outside_name
  before insert or update of full_name, first_name, is_outside_family on public.women_members
  for each row execute function private.women_outside_name_guard();
