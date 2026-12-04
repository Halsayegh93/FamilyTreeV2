-- «أسماء ناقصة»: من أضاف الشخص، تقرير بالأسماء ذات الكلمة الواحدة، وطلب تكملة الاسم (٢٠٢٦-١٢-٠١، موافقة المالك
-- «إي، امشِ عليه» على «اي اسم واحد فقط قولي او حط علامة علشان نطلب من العضو الى ضافها يحط اسم الثاني والثالث والعائلة»).
--
-- ١) «من أضافه» في جدول خاص private.women_added_by (node_id → added_by) لا تقرؤه التطبيقات (مراجعة ٢٠٢٦-١٢-٠٢: كان عموداً
--    في women_members يظهر لكل عضو — التطبيقات تقرأ select * فلا يُحجب عمود بلا كسرها — ويقبل كتابة التطبيق). يكتبه
--    trg_women_added_by بعد الإدراج فقط؛ التعديل لا يمسّه، ونسخ العقدة (repoint_women_node، علامة family.repointing)
--    ينقل سجله مع المفاتيح:
--    · قبول طلب (decide_admin_request: الطلبات عبر decide_admin_request_core، وفرعا relative_add/relative_remove) ← صاحب الطلب،
--      بـ set_config('family.request_requester', …) قبل التنفيذ ومسحه بعده؛
--    · وإلا current_profile_id() (الإدارة بيدها، دوال «عائلتي» المباشرة)؛ السيرفر وصيانة SQL ← لا سجل.
--    تعبئة رجعية: من أنشأه طلب relative_add مقبول (الاسم كما في args، والرابط بصاحب الطلب، وأُنشئ بعد الطلب، ومطابقة واحدة) ← صاحبه.
--    الأسماء المخزّنة لا تتغيّر.
-- ٢) public.name_completion_asks — سجل «طلب تكملة الاسم» (قراءة للمالك والمدير والمراقب، لا كتابة من التطبيقات)،
--    ومعه طلب عدنان المرسل يدوياً (إشعار fe3b34d1، ٢٠٢٦-١٢-٠١ ١٣:٣٠).
-- ٣) public.incomplete_names_report() — المالك والمدير والمراقب: كل صف في women_members ليس من الشجرة العامة (معرّفه ليس في
--    profiles)، غير مخفي، واسمه الكامل أقل من ثلاثة أجزاء (الاسم · الأب · العائلة — قرار المالك ٢٠٢٦-١٢-٠١ «اسم ثلاثي»؛
--    الأجزاء بقاعدة العيّنة ٢٠٢٦-١٢-٠١: «عبد/أبو/ابو/بو/آل/بن» + ما بعدها جزء (والمتتالية كلها: «بن عبد الله» جزء)،
--    «المحمد علي» جزء، ولا التصاق لـ«ال…» («زين العابدين» جزءان) — private.name_unit_count): node_id, name, relation,
--    contact_id, contact_name,
--    contact_reason (added | husband | wife | child), asked_at. من نسأل: من أضافه (له حساب وغير متوفى، وليس من الإدارة) ← زوجها
--    (رجل له حساب وغير متوفى) ← زوجته صاحبة الحساب (للزوج من خارج العائلة) ← أكبر أبنائها/بناتها له حساب وغير متوفى
--    ← لا أحد (contact null).
-- (يوم ٢٠٢٦-١٢-٠١ بالقاعدة السابقة «ال…» تلتصق: ٤٩ صفاً — ٤٥ من خارج العائلة: ١٠ بكلمة واحدة و٣٣ بكلمتين و٢ بثلاث كلمات
--  وسطها «ال…»، و٤ من العائلة بلا أب مسجّل أو باسم أب قصير. بقاعدة الأجزاء الحالية يوم ٢٠٢٦-١٢-٠٢ (مع «ابن/بنت/أم»): ٤٧
--  صفاً — ٤٤ من خارج العائلة: ١٠ بكلمة واحدة و٣٣ بكلمتين و١ بثلاث كلمات فيها بادئة، و٣ من العائلة.)
-- ٤) public.ask_complete_name(p_node_id) — المالك والمدير والمراقب: إشعار (kind admin، created_by = المتصل) لجهة السؤال
--    بعنوان حسب القرابة («تكملة اسم زوجتك» / «والدتك» / «زوجك» / «تكملة اسم») ونص بصيغة إشعار عدنان، ويُسجَّل.
--    يرفض (P0001): name_complete (ليس ناقصاً/غير موجود/مخفي)، asked_recently (خلال ٢٤ ساعة)، no_contact. ويرجع
--    {sent_to_id, sent_to_name}. الإشعار يمرّ بمحفّزات الدفع الموجودة.
--
-- تجربة على السيرفر داخل دفعة تُلغى: supabase/tests/incomplete_names.rollback_test.sql
-- التراجع: supabase/rollback/20261201160000_incomplete_names_rollback.sql

-- ═══ ٠) شرط: 20261201150000 مطبَّق (مراجعة ٢ ٢٠٢٦-١٢-٠٢) ═══
-- «من أضافه» يتجاوز نسخ العقدة بعلامة family.repointing التي تضعها رقعة repoint_women_node في 20261201150000 (والعلامة
-- يحتاجها محفّز الاسم الثلاثي هناك أيضاً، فبقيت الرقعة فيه). وتراجع 20261201150000 يرفض ما دام هذا الترحيل مطبَّقاً.
do $chk$
begin
  if position('family.repointing' in pg_get_functiondef('public.repoint_women_node(uuid,uuid)'::regprocedure)) = 0 then
    raise exception 'طبّق 20261201150000_women_relative_requests أولاً (علامة family.repointing في repoint_women_node)';
  end if;
end
$chk$;

-- ═══ ١) من أضافه ═══
create table if not exists private.women_added_by (
  node_id    uuid primary key references public.women_members(id) on update cascade on delete cascade,
  added_by   uuid not null,
  created_at timestamptz not null default now()
);
revoke all on private.women_added_by from public, anon, authenticated;

-- نسخ العقدة إلى عقدة لها سجل (repoint_women_node ينقل كل مفتاح يشير لـ women_members — merge_duplicate_members و
-- merge_member_into_tree): سجل المنقولة يحلّ محلّ سجل الهدف بدل تعارض المفتاح (مراجعة ٢ ٢٠٢٦-١٢-٠٢)
create or replace function private.women_added_by_move()
returns trigger
language plpgsql
security definer
set search_path to ''
as $$
begin
  if new.node_id is distinct from old.node_id then
    delete from private.women_added_by t where t.node_id = new.node_id;
  end if;
  return new;
end;
$$;

revoke all on function private.women_added_by_move() from public, anon, authenticated;

drop trigger if exists trg_women_added_by_move on private.women_added_by;
create trigger trg_women_added_by_move
  before update of node_id on private.women_added_by
  for each row execute function private.women_added_by_move();

create or replace function private.women_set_added_by()
returns trigger
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_req text := nullif(current_setting('family.request_requester', true), '');
  v_by  uuid;
begin
  -- نسخ العقدة بمعرّف جديد: سجلها ينتقل مع المفاتيح (repoint_women_node)
  if coalesce(current_setting('family.repointing', true), '') = 'on' then
    return null;
  end if;
  if v_req is not null then
    v_by := v_req::uuid;                         -- قبول طلب: صاحب الطلب لا المعتمد
  elsif auth.role() = 'service_role'
        or (auth.role() is null and session_user in ('postgres', 'supabase_admin', 'supabase_auth_admin')) then
    v_by := null;                                -- السيرفر وصيانة SQL
  else
    v_by := public.current_profile_id();
  end if;
  if v_by is not null then
    insert into private.women_added_by (node_id, added_by) values (new.id, v_by)
    on conflict (node_id) do nothing;
  end if;
  return null;
end;
$$;

revoke all on function private.women_set_added_by() from public, anon, authenticated;

drop trigger if exists trg_women_added_by on public.women_members;
create trigger trg_women_added_by
  after insert on public.women_members
  for each row execute function private.women_set_added_by();

-- قبول الطلب: صاحب الطلب يُمرَّر لما يُنشأ في التنفيذ (والباقي كما هو حرفياً)
do $mig$
declare
  src     text := pg_get_functiondef('public.decide_admin_request(uuid,text,text,jsonb)'::regprocedure);
  anchor1 text := $a$    return private.decide_admin_request_core(p_request_id, p_decision, p_reason, p_overrides);$a$;
  patch1  text := $a$    -- «من أضافه» (20261201160000): ما يُنشأ عند القبول يُنسب لصاحب الطلب لا للمعتمد (trg_women_added_by)
    if r.id is not null and decision = 'approve' then
      perform set_config('family.request_requester', coalesce(r.requester_id::text, ''), true);
    end if;
    d := private.decide_admin_request_core(p_request_id, p_decision, p_reason, p_overrides);
    perform set_config('family.request_requester', '', true);
    perform set_config('family.women_requester', '', true);   -- صاحب طلب شجرة النساء (20261201150000) يُمسح بعد التنفيذ
    return d;$a$;
  anchor2 text := $a$                        'app_metadata', json_build_object('profile_id', r.requester_id))::text, true);$a$;
  patch2  text := $a$                        'app_metadata', json_build_object('profile_id', r.requester_id))::text, true);
    perform set_config('family.request_requester', r.requester_id::text, true);   -- 20261201160000$a$;
  anchor3 text := $a$    perform set_config('request.jwt.claims', coalesce(saved, ''), true);$a$;
  patch3  text := $a$    perform set_config('family.request_requester', '', true);
    perform set_config('request.jwt.claims', coalesce(saved, ''), true);$a$;
begin
  if position('family.request_requester' in src) > 0 then
    return;  -- مطبَّق
  end if;
  if (length(src) - length(replace(src, anchor1, ''))) / length(anchor1) <> 1
     or (length(src) - length(replace(src, anchor2, ''))) / length(anchor2) <> 1
     or (length(src) - length(replace(src, anchor3, ''))) / length(anchor3) <> 1 then
    raise exception 'decide_admin_request anchors not found once — function changed, update this migration';
  end if;
  execute replace(replace(replace(src, anchor1, patch1), anchor2, patch2), anchor3, patch3);
end
$mig$;

-- تعبئة رجعية: من أنشأه طلب relative_add مقبول ← صاحب الطلب (المطابقة الوحيدة فقط)
with req as (
  select r.id, r.requester_id, r.created_at, r.details::jsonb as d
    from public.admin_requests r
   where r.request_type = 'relative_add' and r.status = 'approved' and r.requester_id is not null
     and r.details like '{%'
), cand as (
  select q.id, q.requester_id, array_agg(w.id order by w.created_at) as ids
    from req q
    join public.women_members w
      on w.created_at >= q.created_at
     and ((q.d->>'rpc' = 'add_self_wife' and w.husband_id = q.requester_id
           and btrim(w.full_name) = btrim(q.d->'args'->>'p_name'))
       or (q.d->>'rpc' = 'add_self_mother'
           and w.id = (select m.mother_id from public.women_members m where m.id = q.requester_id)
           and btrim(w.full_name) = btrim(q.d->'args'->>'p_name'))
       or (q.d->>'rpc' = 'add_or_link_self_relative' and coalesce(q.d->'args'->>'p_name', '') <> ''
           and w.parent_id = (q.d->'args'->>'p_father_id')::uuid
           and btrim(w.first_name) = btrim(q.d->'args'->>'p_name')))
   group by q.id, q.requester_id
)
insert into private.women_added_by (node_id, added_by)
select c.ids[1], c.requester_id
  from cand c
 where cardinality(c.ids) = 1
on conflict (node_id) do nothing;

-- ═══ ٢) سجل طلبات تكملة الاسم ═══
create table if not exists public.name_completion_asks (
  id              uuid primary key default gen_random_uuid(),
  node_id         uuid not null references public.women_members(id) on update cascade on delete cascade,
  asked_member_id uuid,
  asked_by        uuid,
  asked_at        timestamptz not null default now()
);
create index if not exists name_completion_asks_node_idx on public.name_completion_asks (node_id, asked_at desc);
alter table public.name_completion_asks enable row level security;
revoke all on public.name_completion_asks from public, anon, authenticated;
grant select on public.name_completion_asks to authenticated;
drop policy if exists name_completion_asks_staff_select on public.name_completion_asks;
create policy name_completion_asks_staff_select on public.name_completion_asks
  for select to authenticated
  using (public.current_user_role() in ('owner', 'admin', 'monitor'));

-- طلب عدنان المرسل يدوياً (إشعار fe3b34d1). ملاحظة ٢٠٢٦-١٢-٠١ ١٣:٥٥: حُذف صفّ «اماني» ad39549f وحلّت محلّه
-- «اماني جاسم محمد …» 08bc5f6f (اسم كامل) — فلا يُسجَّل شيء إن لم يعد الصف موجوداً
insert into public.name_completion_asks (node_id, asked_member_id, asked_by, asked_at)
select 'ad39549f-4d0d-4cfa-b695-572d27d538b2', 'd4bc675f-8c32-4b9f-bf40-9dc8774c23b7', '88d7b2f2-aca2-4705-952e-b863def266f8',
       coalesce((select n.created_at from public.notifications n where n.id = 'fe3b34d1-f177-4794-9704-6d60c1abeab3'),
                '2026-12-01 13:30:59.846782+00'::timestamptz)
 where exists (select 1 from public.women_members w where w.id = 'ad39549f-4d0d-4cfa-b695-572d27d538b2')
   and not exists (select 1 from public.name_completion_asks a where a.node_id = 'ad39549f-4d0d-4cfa-b695-572d27d538b2');

-- ═══ ٣) الأسماء الناقصة (داخلية: التقرير والطلب) ═══
-- عدّ أجزاء الاسم (نفس تعريف 20261201150000_women_relative_requests وشرح قاعدته — كل ترحيل يعمل وحده)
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

create or replace function private.incomplete_name_rows(p_node uuid default null)
returns table (node_id uuid, name text, gender text, relation text, rel_kind text,
               contact_id uuid, contact_name text, contact_reason text, asked_at timestamptz)
language sql
stable
security definer
set search_path to ''
as $$
  with inc as (
    select w.id, w.gender, w.parent_id, w.husband_id, ab.added_by,
           btrim(regexp_replace(coalesce(nullif(btrim(w.full_name), ''), w.first_name, ''), '\s+', ' ', 'g')) as nm
      from public.women_members w
      left join private.women_added_by ab on ab.node_id = w.id
     where (p_node is null or w.id = p_node)
       and not w.is_hidden_from_tree
       and not exists (select 1 from public.profiles p where p.id = w.id)
  )
  select i.id, i.nm, i.gender, rel.relation, rel.kind, ct.id, ct.full_name, ct.reason, ak.asked_at
    from inc i
    -- القرابة: زوجة ← زوج ← أم ← ابنة/ابن (أول ثلاث كلمات من اسم القريب)
    left join lateral (
      select x.relation, x.kind
        from (
          select 1 as o, 'زوجة «' || array_to_string((regexp_split_to_array(btrim(coalesce(nullif(btrim(h.full_name), ''), h.first_name, '')), '\s+'))[1:3], ' ') || '»' as relation,
                 'wife' as kind, h.created_at as t
            from public.women_members h
           where lower(coalesce(i.gender, '')) = 'female' and h.id = i.husband_id
          union all
          select 2, 'زوج «' || array_to_string((regexp_split_to_array(btrim(coalesce(nullif(btrim(s.full_name), ''), s.first_name, '')), '\s+'))[1:3], ' ') || '»',
                 'husband', s.created_at
            from public.women_members s
           where lower(coalesce(i.gender, '')) <> 'female' and s.husband_id = i.id
          union all
          select 3, 'أم «' || array_to_string((regexp_split_to_array(btrim(coalesce(nullif(btrim(c.full_name), ''), c.first_name, '')), '\s+'))[1:3], ' ') || '»',
                 'mother', c.created_at
            from public.women_members c
           where lower(coalesce(i.gender, '')) = 'female' and c.mother_id = i.id
          union all
          select 4, case when lower(coalesce(i.gender, '')) = 'female' then 'ابنة «' else 'ابن «' end
                    || array_to_string((regexp_split_to_array(btrim(coalesce(nullif(btrim(f.full_name), ''), f.first_name, '')), '\s+'))[1:3], ' ') || '»',
                 'child', f.created_at
            from public.women_members f
           where f.id = i.parent_id
        ) x
       order by x.o, x.t
       limit 1
    ) rel on true
    -- من نسأل: من أضافه (ليس من الإدارة) ← زوجها ← زوجته (للزوج من خارج العائلة) ← أكبر أبنائها (له حساب دخول وغير متوفى)
    left join lateral (
      select y.id, y.full_name, y.reason
        from (
          select 1 as o, p.id, p.full_name, 'added' as reason, null::date as b, 0 as s
            from public.profiles p
           where p.id = i.added_by and not coalesce(p.is_deceased, false)
             and coalesce(p.role, 'member') not in ('owner', 'admin', 'monitor', 'supervisor')
             and public.account_auth_id(p.id) is not null
          union all
          select 2, p.id, p.full_name, 'husband', null::date, 0
            from public.profiles p
           where p.id = i.husband_id and lower(coalesce(p.gender, 'male')) <> 'female'
             and not coalesce(p.is_deceased, false) and public.account_auth_id(p.id) is not null
          union all
          select 3, p.id, p.full_name, 'wife', null::date, 0
            from public.women_members c
            join public.profiles p on p.id = c.id or p.id = c.linked_user_id
           where lower(coalesce(i.gender, '')) <> 'female' and c.husband_id = i.id
             and not coalesce(p.is_deceased, false) and not coalesce(c.is_deceased, false)
             and public.account_auth_id(p.id) is not null
          union all
          select 4, p.id, p.full_name, 'child', coalesce(p.birth_date, c.birth_date), c.sort_order
            from public.women_members c
            join public.profiles p on p.id = c.id or p.id = c.linked_user_id
           where c.mother_id = i.id and not coalesce(p.is_deceased, false) and not coalesce(c.is_deceased, false)
             and public.account_auth_id(p.id) is not null
        ) y
       order by y.o, y.b nulls last, y.s
       limit 1
    ) ct on true
    left join lateral (
      select max(a.asked_at) as asked_at from public.name_completion_asks a where a.node_id = i.id
    ) ak on true
   where i.nm <> '' and private.name_unit_count(i.nm) < 3
$$;

revoke all on function private.incomplete_name_rows(uuid) from public, anon, authenticated;

-- ═══ التقرير ═══
create or replace function public.incomplete_names_report()
returns table (node_id uuid, name text, relation text, contact_id uuid, contact_name text,
               contact_reason text, asked_at timestamptz)
language plpgsql
stable
security definer
set search_path to ''
as $$
begin
  if coalesce(public.current_user_role(), '') not in ('owner', 'admin', 'monitor') then
    raise exception 'للمالك والمدير والمراقب' using errcode = '42501', hint = 'not_allowed';
  end if;
  return query
    select r.node_id, r.name, r.relation, r.contact_id, r.contact_name, r.contact_reason, r.asked_at
      from private.incomplete_name_rows(null) r
     order by r.asked_at nulls first, r.name;
end;
$$;

revoke all on function public.incomplete_names_report() from public, anon;
grant execute on function public.incomplete_names_report() to authenticated;

-- ═══ ٤) طلب تكملة الاسم ═══
create or replace function public.ask_complete_name(p_node_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $$
declare
  me      uuid := public.current_profile_id();
  r       record;
  w       public.women_members%rowtype;
  fem     boolean;
  v_who   text;
  v_title text;
  v_body  text;
begin
  if coalesce(public.current_user_role(), '') not in ('owner', 'admin', 'monitor') then
    raise exception 'للمالك والمدير والمراقب' using errcode = '42501', hint = 'not_allowed';
  end if;
  -- ضغطتان معاً لا ترسلان إشعارين
  perform pg_advisory_xact_lock(hashtextextended('ask_complete_name:' || coalesce(p_node_id::text, ''), 0));
  select * into r from private.incomplete_name_rows(p_node_id) limit 1;
  if p_node_id is null or not found then
    raise exception 'الاسم ليس ناقصاً' using errcode = 'P0001', hint = 'name_complete';
  end if;
  if r.asked_at is not null and r.asked_at > now() - interval '24 hours' then
    raise exception 'طُلبت تكملة هذا الاسم خلال ٢٤ ساعة' using errcode = 'P0001', hint = 'asked_recently';
  end if;
  if r.contact_id is null then
    raise exception 'لا يوجد عضو نسأله' using errcode = 'P0001', hint = 'no_contact';
  end if;

  select * into w from public.women_members where id = p_node_id;
  fem := lower(coalesce(w.gender, '')) = 'female';
  -- العنوان حسب قرابة جهة السؤال من الشخص
  if r.contact_id = w.husband_id then
    v_title := 'تكملة اسم زوجتك';
    v_who := 'زوجتك';
  elsif fem and exists (select 1 from public.women_members c
                         where c.mother_id = w.id and r.contact_id in (c.id, c.linked_user_id)) then
    v_title := 'تكملة اسم والدتك';
    v_who := 'والدتك';
  elsif not fem and exists (select 1 from public.women_members s
                             where s.husband_id = w.id and r.contact_id in (s.id, s.linked_user_id)) then
    v_title := 'تكملة اسم زوجك';
    v_who := 'زوجك';
  else
    v_title := 'تكملة اسم';
    v_who := null;
  end if;
  v_body := case
    when v_who is not null and fem then
      v_who || ' مسجّلة في الشجرة باسم «' || r.name || '» فقط. نرجو إرسال اسمها الكامل (اسمها واسم أبيها وجدّها والعائلة) من «تواصل معنا».'
    when v_who is not null then
      v_who || ' مسجّل في الشجرة باسم «' || r.name || '» فقط. نرجو إرسال اسمه الكامل (اسمه واسم أبيه وجدّه والعائلة) من «تواصل معنا».'
    when fem then
      '«' || r.name || '» مسجّلة في الشجرة باسم ناقص. نرجو إرسال اسمها الكامل (اسمها واسم أبيها وجدّها والعائلة) من «تواصل معنا».'
    else
      '«' || r.name || '» مسجّل في الشجرة باسم ناقص. نرجو إرسال اسمه الكامل (اسمه واسم أبيه وجدّه والعائلة) من «تواصل معنا».'
  end;

  insert into public.notifications (target_member_id, title, body, kind, created_by)
  values (r.contact_id, v_title, v_body, 'admin', me);
  insert into public.name_completion_asks (node_id, asked_member_id, asked_by)
  values (p_node_id, r.contact_id, me);

  return jsonb_build_object('sent_to_id', r.contact_id, 'sent_to_name', r.contact_name);
end;
$$;

revoke all on function public.ask_complete_name(uuid) from public, anon;
grant execute on function public.ask_complete_name(uuid) to authenticated;
