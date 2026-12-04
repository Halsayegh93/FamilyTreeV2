-- تسجيل البنت «من العائلة» — الترحيل ٢: مسودة «بيانات الأسرة» والإرسال (مواصفة daughter-onboarding النسخة ٣، §١-٢ و§١-٣
-- و§١-٤ ب/ج/هـ/و و§١-٦ و§١-٨ و§١-١٠ م٢، وملاحظات المنتقد §٩).
--  · public.daughter_family_drafts — صفّ لكل عضوة (RLS بلا سياسات: الدوال فقط). حذفه في التراجع يُضيّع المسودات.
--  · مفاتيح daughter_family_* في app_config (القيم الموصى بها «بانتظار المالك» هنا وحدها؛ since = لحظة تطبيق الترحيل — س١٣).
--    daughter_family_enabled مطفأ افتراضياً (يُشغَّل يدوياً لتجربة النسخ الجديدة): مطفأ = لا مسودات ولا بطاقة، وإشعار القبول
--    بنصّه القديم حرفياً. daughter_family_other_marriages_enabled مطفأ: الحفظ والإرسال يرفضان الزيجة الثانية فما فوق.
--    daughter_family_since يُفحص عند الحفظ (rules.pattern + المحفّز trg_app_config_daughter_family_since: تاريخ غير ممكن مثل
--    2026-02-31 يُرفض)، وغيابه أو ما لا يُقرأ وقتاً يرمي bad_config عند القراءة — لا إطفاء صامت.
--  · حلقة في الشجرة (private.daughter_family_kin / kin_up): الزوج والأبناء الموجودون ليسوا هي ولا أحداً من آبائها وأمهاتها
--    صعوداً من الجهتين، ولا أبناء أيّ منهم (الإخوة والأعمام والعمّات والأخوال والخالات)؛ والأم المكتوبة في المسودة تُحسب معها.
--  · private.daughter_family_* (الأهلية، العقدة، زوجات الأب، الأبناء، فحص الشكل، بناء البنود، رسائل الأخطاء) + jsonb_replace_uuid.
--  · public.my_daughter_family() / save_daughter_family_draft / daughter_family_husband_children / submit_daughter_family.
--  · المحفّز trg_daughter_family_request_lock على admin_requests: تغيير الحالة/الحمولة بلا علم app.daughter_family_rpc ←
--    use_family_bundle؛ الحذف يمرّ ويعيد المسودة «مفتوحة» (السحب يُعدّ فقط حين يحذف صاحب الطلب طلبه — §٩ ملاحظة ٢؛
--    التحديث في BEFORE DELETE لا AFTER لأن المفتاح request_id يُفرَّغ بـON DELETE SET NULL). تفريغ requester_id يمرّ فقط من
--    حذف ملف (محفّز المفتاح الأجنبي، pg_trigger_depth() > 1). الأقفال: صفّ المسودة أولاً ثم الطلب (الإرسال والقرار و«طلب
--    معلومات» ask_join_completion).
--  · رقع بمراسٍ (لا نسخ كاملة): link_woman_account، my_completion_ask، my_lineage_status، my_daughter_lineage_status،
--    answer_completion_ask، ask_join_completion، join_completion_field_label، repoint_women_node، finalize_account_deletion،
--    وprivate.apply_women_relative_request (طلب «الأم» العادي: الأم المختارة أو أبوها، أو المرأة الموجودة التي تُربط أو تُعاد
--    بالاسم نفسه، ليست من نسل صاحب الطلب ولا من نسل أبيه ← women_circular، بنفس private.daughter_family_kin_up).
-- التجربة: supabase/tests/daughter_family_drafts.rollback_test.sql · التراجع: supabase/rollback/20261202110000_daughter_family_drafts_rollback.sql

do $chk$
begin
  if to_regprocedure('private.is_tree_man(uuid)') is null or to_regprocedure('private.is_daughter_family(text)') is null then
    raise exception 'طبّق 20261202100000_signup_lookup_hardening أولاً';
  end if;
end
$chk$;

-- ═══ ١) الجدول ═══
create table if not exists public.daughter_family_drafts (
  profile_id    uuid primary key references public.profiles(id) on delete cascade,
  women_node_id uuid references public.women_members(id) on delete set null,
  birth_at_open date,
  status        text not null default 'open' check (status in ('open', 'submitted', 'info_requested', 'rejected', 'done')),
  step          text not null default 'intro' check (step in ('intro', 'mother', 'marriage', 'children', 'review')),
  draft         jsonb not null default '{"v":1}'::jsonb check (pg_column_size(draft) <= 16384),
  request_id    uuid unique references public.admin_requests(id) on delete set null,
  reject_reason text,
  edits         int not null default 0,
  notified_at   timestamptz,
  withdrawals   int not null default 0,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  submitted_at  timestamptz,
  decided_at    timestamptz
);
create index if not exists daughter_family_drafts_node_idx on public.daughter_family_drafts (women_node_id);
alter table public.daughter_family_drafts enable row level security;
revoke all on public.daughter_family_drafts from anon, authenticated;

-- ═══ ٢) الإعدادات (توصيات القسم ٨ «بانتظار المالك» — القيمة هنا وحدها) ═══
insert into public.app_config (key, value, default_value, kind, category, label_ar, help_ar, is_public, sort, min_value, max_value, max_length, rules)
values
  ('daughter_family_enabled', 'false'::jsonb, 'false'::jsonb, 'bool', 'members', 'استكمال «بيانات الأسرة» للبنات',
   'مطفأ افتراضياً حتى تُجرَّب النسخ الجديدة. مفعّل: البنت «من العائلة» بعد قبولها ترى «أكمل بيانات أسرتك» وإشعار القبول باسم الأب. مطفأ: لا مسودات جديدة ولا بطاقة، وإشعار القبول بنصّه القديم.',
   false, 223, null, null, null, '{}'::jsonb),
  ('daughter_family_since', to_jsonb(now()::text), to_jsonb(now()::text), 'text', 'members', 'بيانات الأسرة — لمن قُبلت بعد',
   'الاستكمال لمن قُبل انضمامها بعد هذا الوقت فقط (س١٣). الصيغة: 2026-12-02 10:00:00+03.', false, 224, null, null, 40,
   jsonb_build_object('pattern', '^[0-9]{4}-(0[1-9]|1[0-2])-(0[1-9]|[12][0-9]|3[01])([ T]([01][0-9]|2[0-3]):[0-5][0-9](:[0-5][0-9]([.][0-9]{1,6})?)?)?([+-][0-9]{2}(:?[0-9]{2})?|Z)?$',
                      'pattern_ar', 'وقت غير صالح — مثال: 2026-12-02 10:00:00+03')),
  ('daughter_family_marriage_min_age', '16'::jsonb, '16'::jsonb, 'int', 'members', 'بيانات الأسرة — أقل عمر للزواج والأبناء',
   'دونه بتاريخ الكويت: «الأم» و«المراجعة» فقط.', false, 225, 10, 30, null, '{}'::jsonb),
  ('daughter_family_max_edits', '5'::jsonb, '5'::jsonb, 'int', 'members', 'بيانات الأسرة — حدّ تعديل الطلب',
   'كم مرة تعدّل الطلب المعلّق (والإرسال بعد سحبه).', false, 226, 1, 50, null, '{}'::jsonb),
  ('daughter_family_max_resubmits', '3'::jsonb, '3'::jsonb, 'int', 'members', 'بيانات الأسرة — حدّ إعادة الإرسال',
   'مرات الرفض والسحب معاً قبل «تم بلوغ الحد الأقصى للمحاولات».', false, 227, 1, 20, null, '{}'::jsonb),
  ('daughter_family_max_marriages', '3'::jsonb, '3'::jsonb, 'int', 'members', 'بيانات الأسرة — أقصى عدد للزيجات',
   'الزيجات في المسودة الواحدة.', false, 228, 1, 9, null, '{}'::jsonb),
  ('daughter_family_max_new_children', '20'::jsonb, '20'::jsonb, 'int', 'members', 'بيانات الأسرة — أقصى عدد للأبناء الجدد',
   'الأبناء الجدد في المسودة الواحدة.', false, 229, 1, 50, null, '{}'::jsonb),
  ('daughter_family_other_marriages_enabled', 'false'::jsonb, 'false'::jsonb, 'bool', 'members', 'بيانات الأسرة — «زواج آخر»',
   'مطفأ: الحفظ والإرسال يرفضان الزيجة الثانية فما فوق (الزوج المسجّل يُعدّ الأولى؛ الجدول باقٍ). مفعّل: تُرسل وتُقرَّر.',
   false, 230, null, null, null, '{}'::jsonb)
on conflict (key) do nothing;

-- daughter_family_since: النمط وحده يقبل 2026-02-31 — هنا يُرفض كل ما لا يتحوّل لوقت صحيح (عند الحفظ)
create or replace function private.daughter_family_since_guard()
returns trigger
language plpgsql
set search_path to ''
as $$
declare
  v jsonb;
begin
  foreach v in array array[new.value, new.default_value] loop
    begin
      perform (v #>> '{}')::timestamptz;
    exception when others then
      raise exception 'تاريخ غير ممكن: «%» — مثال: 2026-12-02 10:00:00+03', v #>> '{}' using errcode = '22023', hint = 'bad_value';
    end;
    if v is null or jsonb_typeof(v) <> 'string' or (v #>> '{}')::timestamptz in ('infinity', '-infinity') then
      raise exception 'تاريخ غير ممكن: «%» — مثال: 2026-12-02 10:00:00+03', v #>> '{}' using errcode = '22023', hint = 'bad_value';
    end if;
  end loop;
  return new;
end;
$$;
revoke all on function private.daughter_family_since_guard() from public, anon, authenticated;
drop trigger if exists trg_app_config_daughter_family_since on public.app_config;
create trigger trg_app_config_daughter_family_since
  before insert or update on public.app_config
  for each row when (new.key = 'daughter_family_since')
  execute function private.daughter_family_since_guard();

-- ═══ ٣) المساعدات ═══
-- رسائل الأخطاء في مكان واحد (hint + detail = مفتاح البند أو المسار)
create or replace function private.daughter_family_fail(p_hint text, p_detail text default null)
returns void
language plpgsql
volatile
set search_path to ''
as $$
begin
  raise exception '%', case p_hint
      when 'not_allowed' then 'غير متاح لحسابك'
      when 'not_needed' then 'لا توجد بيانات أسرة مطلوبة'
      when 'bad_payload' then case when p_detail = 'draft' then 'الطلب لا يطابق بيانات العضوة — لا يُنفَّذ.' else 'البيانات غير صالحة' end
      when 'draft_too_large' then 'المسودة كبيرة جداً'
      when 'not_family_man' then 'يُرجى اختيار رجل من شجرة العائلة'
      when 'not_father_wife' then 'ليست من زوجات الأب في الشجرة'
      when 'child_has_mother' then 'أمّه مسجّلة في الشجرة.'
      when 'child_duplicate' then 'الاسم مسجّل تحت الأب نفسه.'
      when 'women_has_husband' then 'لها زوج مسجّل في الشجرة.'
      when 'women_has_mother' then 'لها أم مسجّلة في الشجرة.'
      when 'name_required' then 'يُرجى كتابة الاسم'
      when 'name_too_long' then 'الاسم طويل'
      when 'bad_birth' then 'تاريخ الميلاد غير صحيح'
      when 'daughter_family_edit_limit' then 'تم بلوغ الحد الأقصى لتعديل الطلب — يُرجى انتظار مراجعة الإدارة.'
      when 'resubmit_limit' then 'تم بلوغ الحد الأقصى للمحاولات — يُرجى التواصل مع الإدارة.'
      when 'already_pending' then 'لديك طلب لدى الإدارة — يُرجى انتظار مراجعته'
      when 'request_not_found' then 'الطلب غير موجود'
      when 'already_handled' then 'الطلب عولج من قبل'
      when 'request_changed' then 'عدّلت العضوة البيانات — أُعيد تحميل الطلب.'
      when 'decisions_incomplete' then 'بقي اسم بلا قرار.'
      when 'dependency' then 'يتبع قرار الزوج'
      when 'note_too_long' then 'الملاحظة طويلة — ٢٠٠ حرف على الأكثر'
      when 'own_request' then 'لا تقرّر في طلب يخصّك'
      when 'protected_target' then 'هذا الاسم يخصّ المالك أو أحد الإدارة أو صاحب حساب دخول — القرار فيه للمالك أو المدير'
      when 'test_record' then 'طلب تجريبي: يُنفَّذ على سجلات التجربة فقط'
      when 'use_family_bundle' then 'هذا طلب بيانات أسرة — يُعالج من مربّعه في «الوارد» (حدّث التطبيق)'
      when 'family_cycle' then 'لا يصحّ هذا الاختيار — هو منها أو من آبائها أو أمهاتها (من جهة الأب أو الأم) أو إخوتها أو أعمامها أو أخوالها أو خالاتها.'
      when 'other_marriages_off' then 'إضافة «زواج آخر» غير متاحة حالياً.'
      when 'bad_config' then 'إعداد «بيانات الأسرة» غير صالح — يُرجى مراجعة الإدارة.'
      else 'تعذّر التنفيذ. حاول مرة أخرى.' end
    using errcode = case when p_hint in ('not_allowed', 'own_request', 'protected_target') then '42501'
                         when p_hint in ('bad_payload', 'draft_too_large', 'name_required', 'name_too_long', 'bad_birth',
                                         'note_too_long', 'decisions_incomplete', 'dependency', 'family_cycle',
                                         'other_marriages_off') then '22023'
                         else 'P0001' end,
          hint = p_hint, detail = coalesce(p_detail, '');
end;
$$;

create or replace function private.df_uuid(p text)
returns uuid
language plpgsql
immutable
set search_path to ''
as $$
begin
  return p::uuid;
exception when others then
  return null;
end;
$$;

create or replace function private.df_tidy(p text)
returns text
language sql
immutable
set search_path to ''
as $$
  select btrim(regexp_replace(coalesce(p, ''), '\s+', ' ', 'g'));
$$;

-- نصّ اختياري بطول أقصى
create or replace function private.df_text_ok(p jsonb, p_max int)
returns boolean
language sql
immutable
set search_path to ''
as $$
  select p is null or jsonb_typeof(p) = 'null' or (jsonb_typeof(p) = 'string' and char_length(p #>> '{}') <= p_max);
$$;

create or replace function private.df_date_ok(p jsonb)
returns boolean
language plpgsql
immutable
set search_path to ''
as $$
begin
  if p is null or jsonb_typeof(p) = 'null' then
    return true;
  end if;
  return jsonb_typeof(p) = 'string' and (p #>> '{}') ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' and (p #>> '{}')::date is not null;
exception when others then
  return false;
end;
$$;

-- المعرّفات في المسودة تُحفظ بحروف صغيرة (الآيفون يرسل UUID.uuidString بحروف كبيرة)؛ نصّ لا يُقرأ uuid ← bad_payload
create or replace function private.df_norm_ids(p jsonb, p_keys text[], p_path text)
returns jsonb
language plpgsql
immutable
set search_path to ''
as $$
declare
  k   text;
  out jsonb := '{}'::jsonb;
begin
  foreach k in array p_keys loop
    continue when not p ? k or jsonb_typeof(p -> k) = 'null';
    if jsonb_typeof(p -> k) <> 'string' or private.df_uuid(p ->> k) is null then
      perform private.daughter_family_fail('bad_payload', p_path || '.' || k);
    end if;
    out := out || jsonb_build_object(k, private.df_uuid(p ->> k)::text);
  end loop;
  return out;
end;
$$;

create or replace function private.df_assert_three(p_name text, p_key text)
returns void
language plpgsql
stable
security definer
set search_path to ''
as $$
declare
  h  text;
  m  text;
  st text;
begin
  perform private.assert_outside_name_parts(p_name);
exception when others then
  get stacked diagnostics h = pg_exception_hint, m = message_text, st = returned_sqlstate;
  raise exception '%', m using errcode = st, hint = coalesce(h, ''), detail = p_key;
end;
$$;

-- القيمة تُفحص عند الحفظ (app_config.rules.pattern)؛ وغيابها أو نصّ لا يُقرأ وقتاً (مثل 2026-02-31) يرمي bad_config هنا —
-- خطأ واضح، لا إطفاء صامت
create or replace function private.daughter_family_since()
returns timestamptz
language plpgsql
stable
security definer
set search_path to ''
as $$
declare
  v text := public.config_text('daughter_family_since', null);
begin
  if v is null then
    perform private.daughter_family_fail('bad_config', 'daughter_family_since');
  end if;
  begin
    return v::timestamptz;
  exception when others then
    perform private.daughter_family_fail('bad_config', 'daughter_family_since');
  end;
  return null;
end;
$$;

-- الأصول وأبناؤهم: من p_from (يُعدّون أصولاً) صعوداً عبر الأب (profiles.father_id، women_members.parent_id) والأم
-- (women_members.mother_id) من الجهتين، ثم أبناء كل أصل من الجهتين. حدّ أعلى (٤٠ جيلاً و٢٠٠٠ أصل) يمنع الدوران.
create or replace function private.daughter_family_kin_up(p_from uuid[])
returns uuid[]
language plpgsql
stable
security definer
set search_path to ''
as $$
declare
  anc   uuid[];
  front uuid[];
  nxt   uuid[];
  i     int := 0;
  kin   uuid[];
begin
  select coalesce(array_agg(distinct f.x), '{}') into front from unnest(p_from) f(x) where f.x is not null;
  anc := front;
  while cardinality(front) > 0 and i < 40 and cardinality(anc) < 2000 loop
    select coalesce(array_agg(distinct s.x), '{}') into nxt
      from (select p.father_id as x from public.profiles p where p.id = any (front)
            union all select w.parent_id from public.women_members w where w.id = any (front)
            union all select w.mother_id from public.women_members w where w.id = any (front)) s
     where s.x is not null and not (s.x = any (anc));
    anc := anc || nxt;
    front := nxt;
    i := i + 1;
  end loop;
  select coalesce(array_agg(distinct s.x), '{}') into kin
    from (select unnest(anc) as x
          union all select p.id from public.profiles p where p.father_id = any (anc)
          union all select w.id from public.women_members w where w.parent_id = any (anc) or w.mother_id = any (anc)) s;
  return kin;
end;
$$;

-- «الأقارب الممنوعون» (حلقة في الشجرة): هي، وكل آبائها وأمهاتها صعوداً من الجهتين، وأبناء كل واحد منهم = إخوتها وأعمامها
-- وعمّاتها وأخوالها وخالاتها (وأعمام وأخوال آبائها…). أبناؤها هي ليسوا منهم.
create or replace function private.daughter_family_kin(p_node uuid)
returns uuid[]
language plpgsql
stable
security definer
set search_path to ''
as $$
declare
  kin uuid[];
begin
  if p_node is null then
    return '{}';
  end if;
  select coalesce(array_agg(distinct s.x), '{}') into kin
    from (select p_node as x
          union all select w.linked_user_id from public.women_members w where w.id = p_node
          union all select unnest(private.daughter_family_kin_up(array(
                      select p.father_id from public.profiles p where p.id = p_node
                      union all select w.parent_id from public.women_members w where w.id = p_node
                      union all select w.mother_id from public.women_members w where w.id = p_node)))) s
   where s.x is not null;
  return kin;
end;
$$;

-- دون الحدّ بتاريخ الكويت (لا بتاريخ السيرفر UTC)
create or replace function private.daughter_family_young(p_birth date, p_today date default null)
returns boolean
language sql
stable
security definer
set search_path to ''
as $$
  select p_birth is not null
     and p_birth > (coalesce(p_today, (now() at time zone 'Asia/Kuwait')::date)
                    - make_interval(years => public.config_int('daughter_family_marriage_min_age', 16)))::date;
$$;

-- عقدتها: المحفوظة إن بقيت مربوطة بها، وإلا عقدتها الحالية
create or replace function private.daughter_family_node_of(p_profile uuid, p_hint uuid)
returns uuid
language sql
stable
security definer
set search_path to ''
as $$
  select coalesce(
    (select w.id from public.women_members w where w.id = p_hint and (w.id = p_profile or w.linked_user_id = p_profile)),
    (select w.id from public.women_members w where w.id = p_profile or w.linked_user_id = p_profile
      order by (w.id = p_profile) desc, w.created_at limit 1));
$$;

-- زوجات الأب: زوجته أو أمّ لأحد إخوتها (كفحص set_self_mother)، بلا المخفيات إلا أمّها المسجّلة
create or replace function private.daughter_family_father_wives(p_node uuid)
returns jsonb
language sql
stable
security definer
set search_path to ''
as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', w.id, 'full_name', w.full_name, 'first_name', w.first_name,
                                               'outside', coalesce(w.is_outside_family, false),
                                               'deceased', coalesce(w.is_deceased, false))
                            order by w.wife_order nulls last, w.created_at), '[]'::jsonb)
    from public.women_members n
    join public.women_members w
      on w.id <> n.id and lower(coalesce(w.gender, '')) = 'female'
     and (w.husband_id = n.parent_id
          or exists (select 1 from public.women_members s where s.parent_id = n.parent_id and s.mother_id = w.id))
   where n.id = p_node and n.parent_id is not null
     and (not coalesce(w.is_hidden_from_tree, false) or w.id = n.mother_id)
     and w.id <> all (coalesce(public.test_ids_hidden_from_me(), '{}'::uuid[]));
$$;

-- «زواج آخر» المسجّل (الجدول من 20261202120000 — قبله قائمة فارغة)
create or replace function private.daughter_family_other_marriages(p_node uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path to ''
as $$
declare
  r jsonb;
begin
  if p_node is null or to_regclass('public.woman_other_marriages') is null then
    return '[]'::jsonb;
  end if;
  execute $q$
    select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'man_id', o.husband_id, 'full_name', h.full_name,
                                                 'family', exists (select 1 from public.profiles p where p.id = o.husband_id),
                                                 'deceased', coalesce(h.is_deceased, false))
                              order by o.sort_order, o.created_at), '[]'::jsonb)
      from public.woman_other_marriages o
      join public.women_members h on h.id = o.husband_id
     where o.woman_id = $1$q$
    into r using p_node;
  return r;
end;
$$;

-- أبناء الرجل: الأبناء من profiles والبنات (ومن تحت زوج من خارج العائلة) من women_members — بلا المخفيين ولا التجربة،
-- والسنة فقط إن كان الميلاد ظاهراً
create or replace function private.daughter_family_children_of(p_man uuid, p_node uuid)
returns jsonb
language sql
stable
security definer
set search_path to ''
as $$
  with hide as (select coalesce(public.test_ids_hidden_from_me(), '{}'::uuid[]) as ids),
  kids as (
    select p.id, 'male'::text as g,
           coalesce(nullif(btrim(p.first_name), ''), split_part(btrim(coalesce(p.full_name, '')), ' ', 1)) as fn,
           case when not coalesce(p.is_birth_date_hidden, false) then extract(year from p.birth_date)::int end as y,
           coalesce(p.is_deceased, false) as dead,
           (select m.mother_id from public.women_members m where m.id = p.id) as mom,
           coalesce(p.sort_order, 0) as so, p.created_at as ca
      from public.profiles p, hide
     where p.father_id = p_man and lower(coalesce(p.gender, 'male')) <> 'female'
       and not coalesce(p.is_hidden_from_tree, false) and p.id <> all (hide.ids)
    union all
    select w.id, case when lower(coalesce(w.gender, '')) = 'female' then 'female' else 'male' end,
           coalesce(nullif(btrim(w.first_name), ''), split_part(btrim(coalesce(w.full_name, '')), ' ', 1)),
           case when not exists (select 1 from public.profiles h where h.id in (w.id, w.linked_user_id)
                                  and coalesce(h.is_birth_date_hidden, false))
                then extract(year from w.birth_date)::int end,
           coalesce(w.is_deceased, false), w.mother_id, coalesce(w.sort_order, 0), w.created_at
      from public.women_members w, hide
     where w.parent_id = p_man and not coalesce(w.is_hidden_from_tree, false) and w.id <> all (hide.ids)
       and (lower(coalesce(w.gender, '')) = 'female' or not exists (select 1 from public.profiles x where x.id = w.id))
  )
  select coalesce(jsonb_agg(jsonb_build_object('id', k.id, 'gender', k.g, 'first_name', k.fn, 'birth_year', k.y,
                                               'deceased', k.dead,
                                               'mother', case when k.mom is null then 'none' when k.mom = p_node then 'me' else 'other' end)
                            order by k.so, k.ca), '[]'::jsonb)
    from kids k;
$$;

create or replace function private.df_child_name_taken(p_man uuid, p_first text)
returns boolean
language sql
stable
security definer
set search_path to ''
as $$
  select exists (select 1 from public.profiles c
                  where c.father_id = p_man and public.child_name_key(c.first_name) = public.child_name_key(p_first))
      or exists (select 1 from public.women_members c
                  where c.parent_id = p_man and public.child_name_key(c.first_name) = public.child_name_key(p_first));
$$;

-- الشكل (§١-٦) — يرجع المسودة بمعرّفات صغيرة؛ وإلا bad_payload (detail = المسار)
create or replace function private.daughter_family_check_draft(p_draft jsonb)
returns jsonb
language plpgsql
stable
security definer
set search_path to ''
as $$
declare
  d     jsonb := p_draft;
  mo    jsonb;
  ms    jsonb := '[]'::jsonb;
  m     jsonb;
  c     jsonb;
  ids   jsonb;
  mk    text;
  mkeys text[] := '{}';
  ckeys text[];
  n_new int := 0;
  i     int := 0;
begin
  if jsonb_typeof(d) is distinct from 'object' or d -> 'v' is distinct from '1'::jsonb
     or exists (select 1 from jsonb_object_keys(d) k where k not in ('v', 'mother', 'marital', 'marriages')) then
    perform private.daughter_family_fail('bad_payload', '$');
  end if;

  mo := d -> 'mother';
  if mo is not null and jsonb_typeof(mo) <> 'null' then
    if jsonb_typeof(mo) <> 'object'
       or exists (select 1 from jsonb_object_keys(mo) k
                   where k not in ('source', 'woman_id', 'father_id', 'first_name', 'name', 'deceased'))
       or coalesce(mo ->> 'source', '') not in ('father_wife', 'family_new', 'outside', 'registered')
       or not private.df_text_ok(mo -> 'first_name', 120) or not private.df_text_ok(mo -> 'name', 120)
       or coalesce(jsonb_typeof(mo -> 'deceased'), 'null') not in ('boolean', 'null') then
      perform private.daughter_family_fail('bad_payload', 'mother');
    end if;
    d := jsonb_set(d, '{mother}', mo || private.df_norm_ids(mo, array['woman_id', 'father_id'], 'mother'));
  end if;

  if coalesce(jsonb_typeof(d -> 'marital'), 'null') <> 'null' and coalesce(d ->> 'marital', '') not in ('married', 'single') then
    perform private.daughter_family_fail('bad_payload', 'marital');
  end if;

  if coalesce(jsonb_typeof(d -> 'marriages'), 'null') not in ('array', 'null') then
    perform private.daughter_family_fail('bad_payload', 'marriages');
  end if;
  if jsonb_typeof(d -> 'marriages') = 'array' then
    if jsonb_array_length(d -> 'marriages') > public.config_int('daughter_family_max_marriages', 3) then
      perform private.daughter_family_fail('bad_payload', 'marriages');
    end if;
    for m in select e.value from jsonb_array_elements(d -> 'marriages') e loop
      i := i + 1;
      mk := m ->> 'key';
      if jsonb_typeof(m) <> 'object' or coalesce(mk, '') !~ '^m[1-9]$' or mk = any (mkeys)
         or exists (select 1 from jsonb_object_keys(m) k
                     where k not in ('key', 'source', 'man_id', 'name', 'deceased', 'visible', 'children_none',
                                     'children_existing', 'children_new', 'children_visible'))
         or coalesce(m ->> 'source', 'family') not in ('family', 'outside', 'registered')
         or not private.df_text_ok(m -> 'name', 120)
         or exists (select 1 from unnest(array['deceased', 'visible', 'children_none', 'children_visible']) b
                     where coalesce(jsonb_typeof(m -> b), 'null') not in ('boolean', 'null'))
         or coalesce(jsonb_typeof(m -> 'children_existing'), 'null') not in ('array', 'null')
         or coalesce(jsonb_typeof(m -> 'children_new'), 'null') not in ('array', 'null') then
        perform private.daughter_family_fail('bad_payload', 'marriages.' || coalesce(mk, i::text));
      end if;
      mkeys := mkeys || mk;
      m := m || private.df_norm_ids(m, array['man_id'], mk);
      if jsonb_typeof(m -> 'children_existing') = 'array' then
        if jsonb_array_length(m -> 'children_existing') > 40
           or exists (select 1 from jsonb_array_elements(m -> 'children_existing') e
                       where jsonb_typeof(e) <> 'string' or private.df_uuid(e #>> '{}') is null) then
          perform private.daughter_family_fail('bad_payload', mk || '.children_existing');
        end if;
        select coalesce(jsonb_agg(to_jsonb(s.u::text) order by s.o), '[]'::jsonb) into ids
          from (select private.df_uuid(e #>> '{}') as u, min(t.o) as o
                  from jsonb_array_elements(m -> 'children_existing') with ordinality t(e, o)
                 group by 1) s;
        m := jsonb_set(m, '{children_existing}', ids);
      end if;
      if jsonb_typeof(m -> 'children_new') = 'array' then
        ckeys := '{}';
        for c in select e.value from jsonb_array_elements(m -> 'children_new') e loop
          n_new := n_new + 1;
          if jsonb_typeof(c) <> 'object' or coalesce(c ->> 'key', '') !~ '^c[1-9][0-9]?$' or (c ->> 'key') = any (ckeys)
             or exists (select 1 from jsonb_object_keys(c) k where k not in ('key', 'first_name', 'gender', 'birth', 'deceased'))
             or not private.df_text_ok(c -> 'first_name', 120)
             or coalesce(c ->> 'gender', 'male') not in ('male', 'female')
             or coalesce(jsonb_typeof(c -> 'deceased'), 'null') not in ('boolean', 'null')
             or not private.df_date_ok(c -> 'birth') then
            perform private.daughter_family_fail('bad_payload', mk || '.' || coalesce(c ->> 'key', 'c'));
          end if;
          ckeys := ckeys || (c ->> 'key');
        end loop;
      end if;
      ms := ms || jsonb_build_array(m);
    end loop;
    if n_new > public.config_int('daughter_family_max_new_children', 20) then
      perform private.daughter_family_fail('bad_payload', 'children_new');
    end if;
    if d ->> 'marital' = 'single'
       and exists (select 1 from jsonb_array_elements(ms) e where e.value ->> 'source' is distinct from 'registered') then
      perform private.daughter_family_fail('bad_payload', 'marital');
    end if;
    d := jsonb_set(d, '{marriages}', ms);
  end if;
  return d;
end;
$$;

-- البنود (§١-٦) بترتيب التنفيذ (§١-٧): الأم ← الزيجات ← لكل زواج kids ثم cK؛ بفحوص التنفيذ نفسها بلا كتابة
create or replace function private.daughter_family_items(p_profile uuid, p_node uuid, p_draft jsonb, p_birth date)
returns jsonb
language plpgsql
stable
security definer
set search_path to ''
as $$
declare
  node     public.women_members%rowtype;
  mo       jsonb := p_draft -> 'mother';
  ms       jsonb := case when jsonb_typeof(p_draft -> 'marriages') = 'array' then p_draft -> 'marriages' else '[]'::jsonb end;
  others   jsonb;
  head     jsonb := '[]'::jsonb;
  tail     jsonb := '[]'::jsonb;
  m        jsonb;
  c        jsonb;
  e        jsonb;
  ids      jsonb;
  keep     jsonb;
  kids     jsonb;
  names    text[];
  mk       text;
  ck       text;
  src      text;
  nm       text;
  t_type   text;
  man      uuid;
  man_name text;
  wid      uuid;
  b        date;
  has_h    boolean;
  young    boolean := private.daughter_family_young(p_birth);
  today    date := (now() at time zone 'Asia/Kuwait')::date;
  kin      uuid[] := private.daughter_family_kin(p_node);
  om_on    boolean := public.config_bool('daughter_family_other_marriages_enabled', false);
  n_new    int := 0;
  seen_men uuid[] := '{}';
  seen_kid text[];
  same_ids uuid[];
begin
  select * into node from public.women_members where id = p_node;
  if not found or node.parent_id is null then
    perform private.daughter_family_fail('bad_payload', 'node');
  end if;
  others := private.daughter_family_other_marriages(p_node);

  -- ═══ الأم ═══
  if jsonb_typeof(mo) = 'object' then
    src := mo ->> 'source';
    if src = 'registered' then
      if node.mother_id is null then
        perform private.daughter_family_fail('bad_payload', 'mother');
      end if;
    elsif src = 'father_wife' then
      wid := private.df_uuid(mo ->> 'woman_id');
      if wid is null then
        perform private.daughter_family_fail('bad_payload', 'mother');
      end if;
      if node.mother_id is not null and node.mother_id <> wid then
        perform private.daughter_family_fail('women_has_mother', 'mother');
      end if;
      if not exists (select 1 from jsonb_array_elements(private.daughter_family_father_wives(p_node)) w
                      where (w.value ->> 'id')::uuid = wid) then
        perform private.daughter_family_fail('not_father_wife', 'mother');
      end if;
      -- حلقة: الأم المختارة ليست من نسلها ولا من نسل أبيها — حين تُكتب فقط (أمّها المسجّلة لا تُفحص)
      if node.mother_id is null and p_node = any (private.daughter_family_kin_up(array[wid])) then
        perform private.daughter_family_fail('family_cycle', 'mother');
      end if;
      kin := kin || private.daughter_family_kin_up(array[wid]);   -- الأم المكتوبة: جهتها تُحسب في الحلقة
      if node.mother_id is null then
        head := head || jsonb_build_array(jsonb_build_object('key', 'mother', 'type', 'mother', 'source', 'father_wife',
                  'woman_id', wid, 'name', (select x.full_name from public.women_members x where x.id = wid),
                  'label', 'الأم: ' || coalesce((select x.full_name from public.women_members x where x.id = wid), '')));
      end if;
    elsif src in ('family_new', 'outside') then
      if node.mother_id is not null then
        perform private.daughter_family_fail('women_has_mother', 'mother');
      end if;
      if src = 'family_new' then
        man := private.df_uuid(mo ->> 'father_id');
        if man is null or not private.is_tree_man(man) then
          perform private.daughter_family_fail('not_family_man', 'mother');
        end if;
        -- حلقة: أبو الأم ليس من نسلها (مثل ابنها المسجّل) ولا من نسل أبيها
        if p_node = any (private.daughter_family_kin_up(array[man])) then
          perform private.daughter_family_fail('family_cycle', 'mother');
        end if;
        kin := kin || private.daughter_family_kin_up(array[man]);   -- أبو الأم المكتوبة وأبناؤه (الأخوال والخالات)
        nm := private.df_tidy(mo ->> 'first_name');
        if nm = '' then perform private.daughter_family_fail('name_required', 'mother'); end if;
        if char_length(nm) > 60 then perform private.daughter_family_fail('name_too_long', 'mother'); end if;
        -- حلقة: بنت أبيها بالاسم الأول نفسه تُربط بدل الإضافة (apply_women_relative_request) — ليست من نسلها (مثل بنتها) ولا
        -- من نسل أبيها. جهتها لا تُضاف لـkin: قد لا تكون هي من سيُربط (متزوجة، مخفية…)، والقرار يحسب الحلقة من الشجرة بعد بند الأم
        same_ids := array(select c.id from public.women_members c
                           where c.parent_id = man and lower(coalesce(c.gender, '')) = 'female'
                             and public.child_name_key(split_part(btrim(c.first_name), ' ', 1)) = public.child_name_key(split_part(nm, ' ', 1)));
        if exists (select 1 from unnest(same_ids) s(id) where p_node = any (private.daughter_family_kin_up(array[s.id]))) then
          perform private.daughter_family_fail('family_cycle', 'mother');
        end if;
        man_name := (select p.full_name from public.profiles p where p.id = man);
        head := head || jsonb_build_array(jsonb_build_object('key', 'mother', 'type', 'mother', 'source', 'family_new',
                  'father_id', man, 'first_name', nm, 'deceased', coalesce((mo ->> 'deceased')::boolean, false),
                  'name', nm || ' ' || coalesce(man_name, ''), 'label', 'الأم: ' || nm || ' ' || coalesce(man_name, '')));
      else
        nm := private.df_tidy(mo ->> 'name');
        if nm = '' then perform private.daughter_family_fail('name_required', 'mother'); end if;
        if char_length(nm) > 120 then perform private.daughter_family_fail('name_too_long', 'mother'); end if;
        perform private.df_assert_three(nm, 'mother');
        head := head || jsonb_build_array(jsonb_build_object('key', 'mother', 'type', 'mother', 'source', 'outside',
                  'name', nm, 'deceased', coalesce((mo ->> 'deceased')::boolean, false), 'label', 'الأم: ' || nm));
      end if;
    else
      perform private.daughter_family_fail('bad_payload', 'mother');
    end if;
  end if;

  -- ═══ الزواج ═══
  if p_draft ->> 'marital' = 'single' then
    if node.husband_id is not null
       or exists (select 1 from jsonb_array_elements(ms) x where x.value ->> 'source' is distinct from 'registered') then
      perform private.daughter_family_fail('bad_payload', 'marital');
    end if;
  end if;
  has_h := node.husband_id is not null;
  for m in select x.value from jsonb_array_elements(ms) x loop
    mk := m ->> 'key';
    src := m ->> 'source';
    man := private.df_uuid(m ->> 'man_id');
    if src is null then
      perform private.daughter_family_fail('bad_payload', mk);
    end if;
    if young and src <> 'registered' then
      perform private.daughter_family_fail('bad_payload', 'under_age');
    end if;
    if man is not null and man = any (seen_men) then
      perform private.daughter_family_fail('bad_payload', mk);
    end if;
    if src = 'registered' or (src = 'family' and man is not null
        and (man = node.husband_id or exists (select 1 from jsonb_array_elements(others) o where (o.value ->> 'man_id')::uuid = man))) then
      if man is null or not (man = node.husband_id
                             or exists (select 1 from jsonb_array_elements(others) o where (o.value ->> 'man_id')::uuid = man)) then
        perform private.daughter_family_fail('bad_payload', mk);
      end if;
      man_name := (select x.full_name from public.women_members x where x.id = man);
    elsif src = 'family' then
      -- حلقة في الشجرة: لا أحد من آبائها وأمهاتها (من الجهتين) ولا أبناء أيّ منهم
      if man is not null and man = any (kin) then
        perform private.daughter_family_fail('family_cycle', mk);
      end if;
      if man is null or not private.is_tree_man(man) or man = node.parent_id
         or exists (select 1 from public.women_members s where s.id = man and s.mother_id = p_node) then
        perform private.daughter_family_fail('not_family_man', mk);
      end if;
      t_type := case when has_h then 'other_marriage' else 'husband' end;
      if t_type = 'other_marriage' and not om_on then
        perform private.daughter_family_fail('other_marriages_off', mk);
      end if;
      has_h := true;
      man_name := (select p.full_name from public.profiles p where p.id = man);
      -- deceased دائماً (اختيارها، وإن لم تختر فحالة الشجرة)؛ reported_deceased حين يختلف اختيارها عن الشجرة (س٤: للإدارة)
      e := jsonb_build_object('key', mk, 'type', t_type, 'source', 'family', 'man_id', man, 'name', man_name,
                              'deceased', coalesce((m ->> 'deceased')::boolean,
                                                   (select p.is_deceased from public.profiles p where p.id = man), false),
                              'visible', coalesce((m ->> 'visible')::boolean, true),
                              'children_visible', coalesce((m ->> 'children_visible')::boolean, true),
                              'label', case when t_type = 'husband' then 'الزوج: ' else 'زواج آخر: ' end || coalesce(man_name, ''));
      if (m ->> 'deceased') is not null
         and (m ->> 'deceased')::boolean is distinct from coalesce((select p.is_deceased from public.profiles p where p.id = man), false) then
        e := e || jsonb_build_object('reported_deceased', (m ->> 'deceased')::boolean);   -- س٤: للإدارة فقط
      end if;
      head := head || jsonb_build_array(e);
    else
      nm := private.df_tidy(m ->> 'name');
      if nm = '' then perform private.daughter_family_fail('name_required', mk); end if;
      if char_length(nm) > 120 then perform private.daughter_family_fail('name_too_long', mk); end if;
      perform private.df_assert_three(nm, mk);
      t_type := case when has_h then 'other_marriage' else 'husband' end;
      if t_type = 'other_marriage' and not om_on then
        perform private.daughter_family_fail('other_marriages_off', mk);
      end if;
      has_h := true;
      man := null;
      man_name := nm;
      head := head || jsonb_build_array(jsonb_build_object('key', mk, 'type', t_type, 'source', 'outside', 'name', nm,
                'deceased', coalesce((m ->> 'deceased')::boolean, false),
                'visible', coalesce((m ->> 'visible')::boolean, true),
                'children_visible', coalesce((m ->> 'children_visible')::boolean, true),
                'label', case when t_type = 'husband' then 'الزوج: ' else 'زواج آخر: ' end || nm));
    end if;
    if man is not null then
      seen_men := seen_men || man;
    end if;

    -- الأبناء من هذا الزواج
    ids := case when jsonb_typeof(m -> 'children_existing') = 'array' then m -> 'children_existing' else '[]'::jsonb end;
    if coalesce((m ->> 'children_none')::boolean, false) then
      if jsonb_array_length(ids) > 0 or jsonb_array_length(coalesce(m -> 'children_new', '[]'::jsonb)) > 0 then
        perform private.daughter_family_fail('bad_payload', mk);
      end if;
      continue;
    end if;
    if jsonb_array_length(ids) > 0 then
      if man is null then
        perform private.daughter_family_fail('bad_payload', mk || '.kids');
      end if;
      kids := private.daughter_family_children_of(man, p_node);
      keep := '[]'::jsonb;
      names := '{}';
      for e in select x.value from jsonb_array_elements(ids) x loop
        -- حلقة: لا هي ولا أحد آبائها وأمهاتها ولا أبناء أيّ منهم ابناً لها
        if (e #>> '{}')::uuid = any (kin) then
          perform private.daughter_family_fail('family_cycle', mk || '.kids');
        end if;
        select k.value into c from jsonb_array_elements(kids) k where (k.value ->> 'id')::uuid = (e #>> '{}')::uuid;
        if c is null then
          perform private.daughter_family_fail('bad_payload', mk || '.kids');
        end if;
        if c ->> 'mother' = 'other' then
          perform private.daughter_family_fail('child_has_mother', mk || '.kids');
        end if;
        if c ->> 'mother' = 'none' then
          keep := keep || jsonb_build_array(c ->> 'id');
          names := names || (c ->> 'first_name');
        end if;
      end loop;
      if jsonb_array_length(keep) > 0 then
        tail := tail || jsonb_build_array(jsonb_build_object('key', mk || '.kids', 'type', 'children_existing', 'marriage', mk,
                  'man_id', man, 'man_name', man_name, 'ids', keep, 'names', to_jsonb(names),
                  'label', 'الأبناء من ' || coalesce(man_name, '') || ': ' || array_to_string(names, '، ')));
      end if;
    end if;
    seen_kid := '{}';
    for c in select x.value from jsonb_array_elements(coalesce(m -> 'children_new', '[]'::jsonb)) x loop
      ck := mk || '.' || (c ->> 'key');
      nm := private.df_tidy(c ->> 'first_name');
      if nm = '' then perform private.daughter_family_fail('name_required', ck); end if;
      if char_length(nm) > 60 then perform private.daughter_family_fail('name_too_long', ck); end if;
      if coalesce(c ->> 'gender', '') not in ('male', 'female') then
        perform private.daughter_family_fail('bad_payload', ck);
      end if;
      b := (c ->> 'birth')::date;
      if b is not null and b > today then
        perform private.daughter_family_fail('bad_birth', ck);
      end if;
      n_new := n_new + 1;
      if n_new > public.config_int('daughter_family_max_new_children', 20) then
        perform private.daughter_family_fail('bad_payload', 'children_new');
      end if;
      if public.child_name_key(nm) = any (seen_kid) or (man is not null and private.df_child_name_taken(man, nm)) then
        perform private.daughter_family_fail('child_duplicate', ck);
      end if;
      seen_kid := seen_kid || public.child_name_key(nm);
      tail := tail || jsonb_build_array(jsonb_build_object('key', ck, 'type', 'child_new', 'marriage', mk, 'man_id', man,
                'man_name', man_name, 'first_name', nm, 'gender', c ->> 'gender', 'birth', b,
                'deceased', coalesce((c ->> 'deceased')::boolean, false),
                'name', nm || ' ' || coalesce(man_name, ''), 'label', nm));
    end loop;
  end loop;
  return head || tail;
end;
$$;

create or replace function private.daughter_family_eligible(p_me uuid)
returns boolean
language sql
stable
security definer
set search_path to ''
as $$
  select p_me is not null
     and public.config_bool('daughter_family_enabled', false)
     and public.is_approved_member()
     and public.my_member_category() = 'family_woman'
     and exists (select 1 from public.women_members w
                  where w.id = public.my_women_node() and w.parent_id is not null and private.is_tree_man(w.parent_id))
     and exists (select 1 from public.admin_requests r
                  where r.member_id = p_me and r.request_type in ('link_request', 'join_request') and r.status = 'approved'
                    and coalesce(r.replied_at, r.created_at) >= private.daughter_family_since()
                    and position('|outside_family:1' in coalesce(r.details, '')) = 0);
$$;

-- يستبدل كل نصّ JSON يُقرأ uuid ويساوي p_old (مقارنة بالنوع لا بالنص — الحروف الكبيرة والصغيرة سواء)
create or replace function private.jsonb_replace_uuid(j jsonb, p_old uuid, p_new uuid)
returns jsonb
language plpgsql
immutable
set search_path to ''
as $$
declare
  r jsonb;
begin
  if j is null then
    return null;
  end if;
  case jsonb_typeof(j)
    when 'string' then
      if (j #>> '{}') ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
        if (j #>> '{}')::uuid = p_old then
          return to_jsonb(p_new::text);
        end if;
      end if;
      return j;
    when 'object' then
      select coalesce(jsonb_object_agg(e.key, private.jsonb_replace_uuid(e.value, p_old, p_new)), '{}'::jsonb) into r
        from jsonb_each(j) e;
      return r;
    when 'array' then
      select coalesce(jsonb_agg(private.jsonb_replace_uuid(e.value, p_old, p_new) order by e.o), '[]'::jsonb) into r
        from jsonb_array_elements(j) with ordinality e(value, o);
      return r;
    else
      return j;
  end case;
end;
$$;

-- النقل (repoint_women_node يستدعيها أولاً — §١-٤ هـ): صاحبة المسودة إن انتقل ملفها (و p_new ملف — §٩ ملاحظة ١)، والمعرّف
-- داخل المسودات وحمولة طلبات «بيانات الأسرة» المعلّقة (+ tree_changed) وطلبات الانضمام المعلّقة (نصّ مفصول بـ|)
create or replace function private.daughter_family_repoint(p_old uuid, p_new uuid)
returns void
language plpgsql
volatile
security definer
set search_path to ''
as $$
declare
  k text := lower(p_old::text);
begin
  if p_old is null or p_new is null or p_old = p_new then
    return;
  end if;
  update public.daughter_family_drafts d set profile_id = p_new, updated_at = now()
   where d.profile_id = p_old
     and exists (select 1 from public.profiles x where x.id = p_new)
     and not exists (select 1 from public.daughter_family_drafts y where y.profile_id = p_new);
  update public.daughter_family_drafts d set draft = private.jsonb_replace_uuid(d.draft, p_old, p_new)
   where strpos(lower(d.draft::text), k) > 0;
  perform set_config('app.daughter_family_rpc', 'on', true);
  update public.admin_requests r
     set details = (private.jsonb_replace_uuid(r.details::jsonb, p_old, p_new) || '{"tree_changed": true}'::jsonb)::text
   where r.request_type = 'lineage_request' and r.status = 'pending' and private.is_daughter_family(r.details)
     and strpos(lower(r.details), k) > 0;
  perform set_config('app.daughter_family_rpc', '', true);
  update public.admin_requests r set details = regexp_replace(r.details, '(?i)' || k, p_new::text, 'g')
   where r.request_type = 'link_request' and r.status = 'pending' and strpos(lower(coalesce(r.details, '')), k) > 0;
end;
$$;

revoke all on function private.daughter_family_fail(text, text) from public, anon, authenticated;
revoke all on function private.df_uuid(text) from public, anon, authenticated;
revoke all on function private.df_tidy(text) from public, anon, authenticated;
revoke all on function private.df_text_ok(jsonb, int) from public, anon, authenticated;
revoke all on function private.df_date_ok(jsonb) from public, anon, authenticated;
revoke all on function private.df_norm_ids(jsonb, text[], text) from public, anon, authenticated;
revoke all on function private.df_assert_three(text, text) from public, anon, authenticated;
revoke all on function private.daughter_family_since() from public, anon, authenticated;
revoke all on function private.daughter_family_kin_up(uuid[]) from public, anon, authenticated;
revoke all on function private.daughter_family_kin(uuid) from public, anon, authenticated;
revoke all on function private.daughter_family_young(date, date) from public, anon, authenticated;
revoke all on function private.daughter_family_node_of(uuid, uuid) from public, anon, authenticated;
revoke all on function private.daughter_family_father_wives(uuid) from public, anon, authenticated;
revoke all on function private.daughter_family_other_marriages(uuid) from public, anon, authenticated;
revoke all on function private.daughter_family_children_of(uuid, uuid) from public, anon, authenticated;
revoke all on function private.df_child_name_taken(uuid, text) from public, anon, authenticated;
revoke all on function private.daughter_family_check_draft(jsonb) from public, anon, authenticated;
revoke all on function private.daughter_family_items(uuid, uuid, jsonb, date) from public, anon, authenticated;
revoke all on function private.daughter_family_eligible(uuid) from public, anon, authenticated;
revoke all on function private.jsonb_replace_uuid(jsonb, uuid, uuid) from public, anon, authenticated;
revoke all on function private.daughter_family_repoint(uuid, uuid) from public, anon, authenticated;

-- ═══ ٤) للعضوة ═══
create or replace function public.my_daughter_family()
returns jsonb
language plpgsql
volatile
security definer
set search_path to ''
as $$
declare
  me    uuid := public.current_profile_id();
  dr    public.daughter_family_drafts%rowtype;
  node  public.women_members%rowtype;
  fa    public.profiles%rowtype;
  nid   uuid;
  birth date;
begin
  if me is null or not public.is_approved_member() or not public.config_bool('daughter_family_enabled', false) then
    return null;
  end if;
  select * into dr from public.daughter_family_drafts where profile_id = me for update;
  if not found then
    if not private.daughter_family_eligible(me) then
      return null;
    end if;
    insert into public.daughter_family_drafts (profile_id, women_node_id, birth_at_open)
    values (me, public.my_women_node(), (select p.birth_date from public.profiles p where p.id = me))
    on conflict (profile_id) do nothing;
    select * into dr from public.daughter_family_drafts where profile_id = me for update;
  end if;
  if dr.status = 'done' then
    return null;
  end if;
  nid := private.daughter_family_node_of(me, dr.women_node_id);
  if nid is distinct from dr.women_node_id then
    update public.daughter_family_drafts set women_node_id = nid where profile_id = me;
  end if;
  select * into node from public.women_members where id = nid;
  select * into fa from public.profiles where id = node.parent_id;
  birth := coalesce(dr.birth_at_open, (select p.birth_date from public.profiles p where p.id = me));
  return jsonb_build_object(
    'status', dr.status,
    'steps', case when private.daughter_family_young(birth) then '["mother","review"]'::jsonb
                  else '["mother","marriage","children","review"]'::jsonb end,
    'step', dr.step,
    'draft', dr.draft,
    'updated_at', dr.updated_at,
    'request_id', dr.request_id,
    'reject_reason', dr.reject_reason,
    'ask', (select jsonb_build_object('fields', to_jsonb(a.fields), 'note', a.note, 'asked_at', a.asked_at)
              from public.join_completion_asks a
             where a.request_id = dr.request_id and a.answered_at is null
             order by a.asked_at desc limit 1),
    'edits_left', greatest(public.config_int('daughter_family_max_edits', 5) - dr.edits, 0),
    'other_marriages', public.config_bool('daughter_family_other_marriages_enabled', false),
    'me', jsonb_build_object('node_id', node.id, 'first_name', node.first_name,
                             'full_name', (select p.full_name from public.profiles p where p.id = me)),
    'father', case when fa.id is not null then jsonb_build_object('id', fa.id, 'full_name', fa.full_name,
                     'short', array_to_string((string_to_array(btrim(coalesce(fa.full_name, '')), ' '))[1:3], ' ')) end,
    'father_wives', private.daughter_family_father_wives(nid),
    'registered', jsonb_build_object(
      'mother', (select jsonb_build_object('id', w.id, 'full_name', w.full_name)
                   from public.women_members w where w.id = node.mother_id),
      'husband', (select jsonb_build_object('id', h.id, 'full_name', h.full_name,
                                            'family', exists (select 1 from public.profiles x where x.id = h.id),
                                            'deceased', coalesce(h.is_deceased, false))
                    from public.women_members h where h.id = node.husband_id),
      'other_marriages', private.daughter_family_other_marriages(nid)));
end;
$$;

create or replace function public.save_daughter_family_draft(p_draft jsonb, p_step text)
returns timestamptz
language plpgsql
volatile
security definer
set search_path to ''
as $$
declare
  me uuid := public.current_profile_id();
  dr public.daughter_family_drafts%rowtype;
  d  jsonb;
  t  timestamptz;
begin
  if me is null or not public.is_approved_member() or not public.config_bool('daughter_family_enabled', false) then
    perform private.daughter_family_fail('not_allowed');
  end if;
  perform private.assert_my_family_allowed();
  select * into dr from public.daughter_family_drafts where profile_id = me for update;
  if not found or dr.status = 'done' then
    perform private.daughter_family_fail('not_allowed');
  end if;
  if coalesce(p_step, '') not in ('intro', 'mother', 'marriage', 'children', 'review') then
    perform private.daughter_family_fail('bad_payload', 'step');
  end if;
  if p_draft is null then
    perform private.daughter_family_fail('bad_payload', '$');
  end if;
  if pg_column_size(p_draft) > 16384 then
    perform private.daughter_family_fail('draft_too_large');
  end if;
  d := private.daughter_family_check_draft(p_draft);
  if pg_column_size(d) > 16384 then
    perform private.daughter_family_fail('draft_too_large');
  end if;
  -- «زواج آخر» مطفأ: لا زيجة ثانية فما فوق (الزوج المسجّل يُعدّ الأولى)
  if not public.config_bool('daughter_family_other_marriages_enabled', false)
     and (select count(*) from jsonb_array_elements(case when jsonb_typeof(d -> 'marriages') = 'array'
                                                         then d -> 'marriages' else '[]'::jsonb end) e
           where e.value ->> 'source' is distinct from 'registered')
         + (case when exists (select 1 from public.women_members w
                               where w.id = private.daughter_family_node_of(me, dr.women_node_id) and w.husband_id is not null)
                 then 1 else 0 end) > 1 then
    perform private.daughter_family_fail('other_marriages_off', 'marriages');
  end if;
  update public.daughter_family_drafts set draft = d, step = p_step, updated_at = clock_timestamp()
   where profile_id = me
  returning updated_at into t;
  return t;
end;
$$;

create or replace function public.daughter_family_husband_children(p_man_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path to ''
as $$
declare
  me  uuid := public.current_profile_id();
  dr  public.daughter_family_drafts%rowtype;
  nid uuid;
  ok  boolean;
begin
  if me is null or not public.is_approved_member() then
    perform private.daughter_family_fail('not_allowed');
  end if;
  select * into dr from public.daughter_family_drafts where profile_id = me;
  if not found or dr.status = 'done' or p_man_id is null then
    perform private.daughter_family_fail('not_allowed');
  end if;
  nid := private.daughter_family_node_of(me, dr.women_node_id);
  -- مسموح فقط: رجل محفوظ في مسودتها (عائلي ورجل شجرة)، أو زوجها المسجّل، أو زواج آخر مسجّل
  ok := (exists (select 1 from jsonb_array_elements(case when jsonb_typeof(dr.draft -> 'marriages') = 'array'
                                                         then dr.draft -> 'marriages' else '[]'::jsonb end) m
                  where m.value ->> 'source' = 'family' and private.df_uuid(m.value ->> 'man_id') = p_man_id)
         and private.is_tree_man(p_man_id))
     or exists (select 1 from public.women_members w where w.id = nid and w.husband_id = p_man_id)
     or exists (select 1 from jsonb_array_elements(private.daughter_family_other_marriages(nid)) o
                 where (o.value ->> 'man_id')::uuid = p_man_id);
  if not ok then
    perform private.daughter_family_fail('not_allowed');
  end if;
  return private.daughter_family_children_of(p_man_id, nid);
end;
$$;

create or replace function public.submit_daughter_family()
returns jsonb
language plpgsql
volatile
security definer
set search_path to ''
as $$
declare
  me       uuid := public.current_profile_id();
  dr       public.daughter_family_drafts%rowtype;
  p        public.profiles%rowtype;
  fa       public.profiles%rowtype;
  r        public.admin_requests%rowtype;
  nid      uuid;
  birth    date;
  items    jsonb;
  pending  boolean;
  after_wd boolean;
  resubmit boolean;
  notify   boolean;
  v_edits  int;
  rid      uuid;
  nm       text;
  payload  jsonb;
begin
  perform private.assert_my_family_allowed();
  if me is null or not public.is_approved_member() or not public.config_bool('daughter_family_enabled', false) then
    perform private.daughter_family_fail('not_allowed');
  end if;
  -- إرسالان متزامنان يتسلسلان على صفّ المسودة
  select * into dr from public.daughter_family_drafts where profile_id = me for update;
  if not found then
    perform private.daughter_family_fail('not_allowed');
  end if;
  if dr.status = 'done' then
    perform private.daughter_family_fail('not_needed');
  end if;
  select * into p from public.profiles where id = me;
  nid := private.daughter_family_node_of(me, dr.women_node_id);
  if nid is distinct from dr.women_node_id then
    update public.daughter_family_drafts set women_node_id = nid where profile_id = me;
  end if;
  birth := coalesce(dr.birth_at_open, p.birth_date);
  items := private.daughter_family_items(me, nid, private.daughter_family_check_draft(dr.draft), birth);

  select * into r from public.admin_requests where id = dr.request_id and status = 'pending' for update;
  pending := found;
  if jsonb_array_length(items) = 0 then
    if pending then
      perform private.daughter_family_fail('bad_payload', 'items');
    end if;
    update public.daughter_family_drafts set status = 'done', decided_at = now(), updated_at = now() where profile_id = me;
    return jsonb_build_object('request_id', null, 'done', true);
  end if;
  if exists (select 1 from public.admin_requests x
              where x.request_type = 'lineage_request' and x.requester_id = me and x.status = 'pending'
                and x.id is distinct from dr.request_id) then
    perform private.daughter_family_fail('already_pending');
  end if;

  -- العدّادات في صفّ المسودة (السحب يحذف الطلب): كل إرسال بعد الأول (تعديل المعلّق أو إرسال بعد سحب) = تعديل،
  -- والإرسال بعد رفض أو سحب = إعادة إرسال
  after_wd := not pending and dr.status = 'open' and dr.submitted_at is not null;
  resubmit := not pending and (dr.status = 'rejected' or after_wd);
  v_edits := dr.edits;
  if pending or after_wd then
    if dr.edits >= public.config_int('daughter_family_max_edits', 5) then
      perform private.daughter_family_fail('daughter_family_edit_limit');
    end if;
    v_edits := dr.edits + 1;
  end if;
  if resubmit
     and (select count(*) from public.admin_requests x
           where x.request_type = 'lineage_request' and x.requester_id = me and x.status = 'rejected'
             and x.created_at >= dr.created_at and private.is_daughter_family(x.details)) + dr.withdrawals
         >= public.config_int('daughter_family_max_resubmits', 3) then
    perform private.daughter_family_fail('resubmit_limit');
  end if;
  -- إشعار الإدارة: أول إرسال، وأول إرسال بعد رفض دائماً (§٩ ملاحظة ٣)، وغيرهما كل ٣٠ دقيقة
  notify := dr.status = 'rejected' or dr.notified_at is null or dr.notified_at < now() - interval '30 minutes';

  select * into fa from public.profiles where id = (select w.parent_id from public.women_members w where w.id = nid);
  nm := coalesce(nullif(btrim(p.full_name), ''), 'عضوة');
  payload := jsonb_build_object('v', 1, 'kind', 'daughter_family', 'member_name', nm, 'node_id', nid,
               'father_id', fa.id, 'father_name', fa.full_name, 'marital', dr.draft -> 'marital',
               'age_band', case when private.daughter_family_young(birth) then 'young' else 'adult' end,
               'items', items, 'summary', 'بيانات الأسرة — استكمال التسجيل: ' || nm, 'edits', v_edits,
               'notified_at', case when notify then now() else dr.notified_at end, 'tree_changed', false);

  perform set_config('app.lineage_rpc', 'on', true);
  perform set_config('app.daughter_family_rpc', 'on', true);
  if pending then
    update public.admin_requests set details = payload::text where id = r.id;
    rid := r.id;
  else
    insert into public.admin_requests (member_id, requester_id, request_type, status, details)
    values (me, me, 'lineage_request', 'pending', payload::text)
    returning id into rid;
  end if;
  perform set_config('app.lineage_rpc', '', true);
  perform set_config('app.daughter_family_rpc', '', true);

  if pending then
    update public.join_completion_asks set answered_at = now() where request_id = rid and answered_at is null;
  end if;
  if notify then
    insert into public.notifications (target_member_id, title, body, kind, created_by, request_id, request_type, subject_member_id)
    select s.id,
           case when pending then 'تعديل بيانات الأسرة' else 'بيانات الأسرة — استكمال التسجيل' end,
           nm || case when pending then ' عدّلت بيانات الأسرة' else ' أرسلت بيانات الأسرة — قرار لكل اسم' end,
           'admin', me, rid, 'lineage_request', me
      from public.profiles s
     where s.role in ('owner', 'admin', 'monitor') and s.status = 'active' and s.id <> me;
  end if;
  update public.daughter_family_drafts
     set status = 'submitted', request_id = rid, submitted_at = now(), edits = v_edits, reject_reason = null,
         notified_at = case when notify then now() else notified_at end, step = 'review', updated_at = now()
   where profile_id = me;
  return jsonb_build_object('request_id', rid, 'done', false,
                            'edits_left', greatest(public.config_int('daughter_family_max_edits', 5) - v_edits, 0));
end;
$$;

revoke all on function public.my_daughter_family() from public, anon;
revoke all on function public.save_daughter_family_draft(jsonb, text) from public, anon;
revoke all on function public.daughter_family_husband_children(uuid) from public, anon;
revoke all on function public.submit_daughter_family() from public, anon;
grant execute on function public.my_daughter_family() to authenticated;
grant execute on function public.save_daughter_family_draft(jsonb, text) to authenticated;
grant execute on function public.daughter_family_husband_children(uuid) to authenticated;
grant execute on function public.submit_daughter_family() to authenticated;

-- ═══ ٥) حماية الطلب (§١-٤ هـ) ═══
create or replace function private.daughter_family_request_lock()
returns trigger
language plpgsql
security definer
set search_path to ''
as $$
begin
  if tg_op = 'DELETE' then
    if old.request_type = 'lineage_request' and private.is_daughter_family(old.details) then
      update public.daughter_family_drafts
         set status = 'open',
             withdrawals = withdrawals + case when public.current_profile_id() is not distinct from old.member_id then 1 else 0 end,
             updated_at = now()
       where request_id = old.id and status in ('submitted', 'info_requested');
    end if;
    return old;
  end if;
  if ((old.request_type = 'lineage_request' and private.is_daughter_family(old.details))
      or (new.request_type = 'lineage_request' and private.is_daughter_family(new.details)))
     and (new.status, new.details, new.request_type, new.member_id, new.requester_id, new.new_value)
         is distinct from (old.status, old.details, old.request_type, old.member_id, old.requester_id, old.new_value)
     and coalesce(current_setting('app.daughter_family_rpc', true), '') <> 'on'
     and not (auth.role() is null and session_user in ('postgres', 'supabase_admin'))
     -- نقل ملفها (adopt/merge): صاحبة المسودة انتقلت أولاً، أو حذف ملف يفرّغ requester_id (من محفّز المفتاح الأجنبي وحده:
     -- pg_trigger_depth() > 1 — التفريغ المباشر مرفوض)
     and not ((new.status, new.details, new.request_type, new.new_value)
                is not distinct from (old.status, old.details, old.request_type, old.new_value)
              and (exists (select 1 from public.daughter_family_drafts d
                            where d.request_id = old.id
                              and new.member_id in (old.member_id, d.profile_id)
                              and new.requester_id in (old.requester_id, d.profile_id))
                   or (new.member_id = old.member_id and new.requester_id is null and pg_trigger_depth() > 1))) then
    raise exception 'هذا طلب بيانات أسرة — يُعالج من مربّعه في «الوارد» (حدّث التطبيق)'
      using errcode = 'P0001', hint = 'use_family_bundle';
  end if;
  return new;
end;
$$;

revoke all on function private.daughter_family_request_lock() from public, anon, authenticated;
drop trigger if exists trg_daughter_family_request_lock on public.admin_requests;
create trigger trg_daughter_family_request_lock
  before update or delete on public.admin_requests
  for each row execute function private.daughter_family_request_lock();

-- ═══ ٦) الرقع بمراسٍ — كل مرساة مرة واحدة وإلا يرمي؛ تُتخطّى الرقعة الموجودة ═══
do $mig$
declare
  x   record;
  src text;
  n   int;
begin
  for x in select * from (values
    -- (١) ربط البنت: صفّ المسودة + نصّ الإشعار باسم الأب (س١١)
    ('public.link_woman_account(uuid,uuid,uuid,text)'::regprocedure,
     $a$  insert into public.notifications (target_member_id, title, body, kind, created_by)
  values (p.id, 'مرحباً بك في العائلة', 'تم قبول طلب انضمامك وربطك بشجرة النساء', 'join_approved', me);$a$,
     $a$  -- 20261202110000: بنت «من العائلة» لعقدة بأب ← صفّ «بيانات الأسرة»، ونصّ الإشعار باسم الأب (س١١ — النصّ هنا وحده)؛
  -- daughter_family_enabled مطفأ: لا صفّ، والإشعار بنصّه القديم حرفياً
  if public.config_bool('daughter_family_enabled', false) and w.parent_id is not null
     and (position('|family_signup:1' in coalesce(r.details, '')) > 0 or position('|father_' in coalesce(r.details, '')) > 0)
     and position('|outside_family:1' in coalesce(r.details, '')) = 0 then
    insert into public.daughter_family_drafts (profile_id, women_node_id, birth_at_open)
    values (p.id, wid, p.birth_date)
    on conflict (profile_id) do nothing;
  end if;
  insert into public.notifications (target_member_id, title, body, kind, created_by)
  values (p.id, 'مرحباً بك في العائلة',
          case when public.config_bool('daughter_family_enabled', false)
               then coalesce('تم اعتماد انضمامك وربطك بالشجرة مع: '
                             || nullif(btrim((select coalesce(nullif(btrim(fp.full_name), ''), fw.full_name)
                                                from public.women_members fw left join public.profiles fp on fp.id = fw.id
                                               where fw.id = w.parent_id)), ''),
                             'تم قبول طلب انضمامك وربطك بشجرة النساء')
               else 'تم قبول طلب انضمامك وربطك بشجرة النساء' end,
          'join_approved', me);$a$),
    -- (٢) سؤال الاستكمال: «بيانات الأسرة» kind = family ولا lineage أبداً
    ('public.my_completion_ask()'::regprocedure,
     $a$                        when r.request_type = 'lineage_request' then 'lineage'$a$,
     $a$                        when r.request_type = 'lineage_request' and private.is_daughter_family(r.details) then 'family'
                        when r.request_type = 'lineage_request' then 'lineage'$a$),
    -- (٣) حالة النسب لا ترى «بيانات الأسرة»
    ('public.my_lineage_status()'::regprocedure,
     $a$            where r.request_type = 'lineage_request' and r.requester_id = me.id and r.status = 'pending'$a$,
     $a$            where r.request_type = 'lineage_request' and r.requester_id = me.id and r.status = 'pending'
              and not private.is_daughter_family(r.details)$a$),
    ('public.my_lineage_status()'::regprocedure,
     $a$           where r.request_type = 'lineage_request' and r.requester_id = me.id and r.status = 'rejected'$a$,
     $a$           where r.request_type = 'lineage_request' and r.requester_id = me.id and r.status = 'rejected'
             and not private.is_daughter_family(r.details)$a$),
    ('public.my_daughter_lineage_status()'::regprocedure,
     $a$   where r.request_type = 'lineage_request' and r.requester_id = me and r.status = 'pending'$a$,
     $a$   where r.request_type = 'lineage_request' and r.requester_id = me and r.status = 'pending'
     and not private.is_daughter_family(r.details)$a$),
    ('public.my_daughter_lineage_status()'::regprocedure,
     $a$   where r.request_type = 'lineage_request' and r.requester_id = me and r.status = 'rejected'$a$,
     $a$   where r.request_type = 'lineage_request' and r.requester_id = me and r.status = 'rejected'
     and not private.is_daughter_family(r.details)$a$),
    -- (٤) الجواب على السؤال: «بيانات الأسرة» تُرسل من دالّتها
    ('public.answer_completion_ask(jsonb)'::regprocedure,
     $a$  select * into r from public.admin_requests where id = a.request_id for update;$a$,
     $a$  select * into r from public.admin_requests where id = a.request_id for update;
  if r.request_type = 'lineage_request' and private.is_daughter_family(r.details) then   -- 20261202110000
    raise exception 'بيانات الأسرة تُرسل من «أكمل بيانات أسرتك» (حدّث التطبيق)' using errcode = 'P0001', hint = 'use_family_bundle';
  end if;$a$),
    -- (٥) «طلب معلومات» لـ«بيانات الأسرة»: صفّ المسودة يُقفل أولاً ثم الطلب (ترتيب الإرسال والقرار)، والحقول الأم · الزواج ·
    -- الأبناء، والمسودة info_requested
    ('public.ask_join_completion(uuid,text[],text)'::regprocedure,
     $a$  select * into r from public.admin_requests where id = p_request_id for update;$a$,
     $a$  perform 1 from public.daughter_family_drafts d where d.request_id = p_request_id for update;   -- 20261202110000
  select * into r from public.admin_requests where id = p_request_id for update;$a$),
    ('public.ask_join_completion(uuid,text[],text)'::regprocedure,
     $a$  allowed := case when is_spouse then array['spouse_name']$a$,
     $a$  allowed := case when r.request_type = 'lineage_request' and private.is_daughter_family(r.details)
                  then array['mother', 'marriage', 'children']   -- 20261202110000
                  when is_spouse then array['spouse_name']$a$),
    ('public.ask_join_completion(uuid,text[],text)'::regprocedure,
     $a$  values (r.id, r.member_id, fields, note, me);$a$,
     $a$  values (r.id, r.member_id, fields, note, me);
  if r.request_type = 'lineage_request' and private.is_daughter_family(r.details) then   -- 20261202110000
    update public.daughter_family_drafts set status = 'info_requested', updated_at = now()
     where request_id = r.id and status = 'submitted';
  end if;$a$),
    ('public.join_completion_field_label(text)'::regprocedure,
     $a$    when 'spouse_name' then 'اسم الزوج أو الزوجة'$a$,
     $a$    when 'spouse_name' then 'اسم الزوج أو الزوجة'
    when 'mother'      then 'الأم'
    when 'marriage'    then 'الزواج'
    when 'children'    then 'الأبناء'$a$),
    -- (٦) النقل: المسودة وحمولة الطلبات قبل أي شيء (حتى حين لا عقدة للمعرّف القديم)
    ('public.repoint_women_node(uuid,uuid)'::regprocedure,
     $a$begin
  if p_old is null or p_new is null or p_old = p_new$a$,
     $a$begin
  perform private.daughter_family_repoint(p_old, p_new);   -- 20261202110000: «بيانات الأسرة»
  if p_old is null or p_new is null or p_old = p_new$a$),
    -- (٧) حذف الحساب: صفّ المسودة (الاسم والروابط تبقى)
    ('public.finalize_account_deletion(uuid)'::regprocedure,
     $a$  delete from public.admin_requests where member_id=job.profile_id or requester_id=job.profile_id;$a$,
     $a$  delete from public.daughter_family_drafts where profile_id=job.profile_id;   -- 20261202110000
  delete from public.admin_requests where member_id=job.profile_id or requester_id=job.profile_id;$a$),
    -- (٨) طلب «الأم» العادي (الثقب نفسه حيّ): بنت من العائلة أو أبوها من نسل صاحب الطلب أو من نسل أبيه ← women_circular
    ('private.apply_women_relative_request(jsonb,text)'::regprocedure,
     $a$      if w.id = node.id or w.id = fa or w.parent_id = node.id or w.parent_id = fa or w.parent_id = gfa then
        raise exception 'women_circular' using errcode = 'P0001', hint = 'women_circular';
      end if;$a$,
     $a$      if w.id = node.id or w.id = fa or w.parent_id = node.id or w.parent_id = fa or w.parent_id = gfa then
        raise exception 'women_circular' using errcode = 'P0001', hint = 'women_circular';
      end if;
      if node.id = any (private.daughter_family_kin_up(array[w.id])) then   -- 20261202110000: ولا من نسله ولا من نسل أبيه
        raise exception 'women_circular' using errcode = 'P0001', hint = 'women_circular';
      end if;$a$),
    ('private.apply_women_relative_request(jsonb,text)'::regprocedure,
     $a$          if f.id = node.id or f.id = fa or f.id = gfa then
            raise exception 'women_circular' using errcode = 'P0001', hint = 'women_circular';
          end if;$a$,
     $a$          if f.id = node.id or f.id = fa or f.id = gfa then
            raise exception 'women_circular' using errcode = 'P0001', hint = 'women_circular';
          end if;
          if node.id = any (private.daughter_family_kin_up(array[f.id])) then   -- 20261202110000: أبوها ليس من نسله ولا من نسل أبيه
            raise exception 'women_circular' using errcode = 'P0001', hint = 'women_circular';
          end if;$a$),
    -- (٩) طلب «الأم» العادي: المرأة الموجودة التي تُعاد (زوجة الأب نفسها) أو تُربط (بنت الأب المذكور بالاسم نفسه) ليست من
    -- نسله (مثل بنته) ولا من نسل أبيه ← women_circular، قبل أي كتابة
    ('private.apply_women_relative_request(jsonb,text)'::regprocedure,
     $a$       order by c.created_at
       limit 1;
      if not found then
        if src = 'family_new' then$a$,
     $a$       order by c.created_at
       limit 1;
      if found and node.id = any (private.daughter_family_kin_up(array[w.id])) then   -- 20261202110000: زوجة الأب المُعادة كذلك
        raise exception 'women_circular' using errcode = 'P0001', hint = 'women_circular';
      end if;
      if not found then
        if src = 'family_new' then$a$),
    ('private.apply_women_relative_request(jsonb,text)'::regprocedure,
     $a$          if found then
            if coalesce(p_role, '') not in ('owner', 'admin') and private.women_node_rank(w.id, '{}'::uuid[]) > 0 then$a$,
     $a$          if found then
            if node.id = any (private.daughter_family_kin_up(array[w.id])) then   -- 20261202110000: البنت المربوطة ليست من نسله ولا من نسل أبيه
              raise exception 'women_circular' using errcode = 'P0001', hint = 'women_circular';
            end if;
            if coalesce(p_role, '') not in ('owner', 'admin') and private.women_node_rank(w.id, '{}'::uuid[]) > 0 then$a$)
  ) t(fn, anchor, patch) loop
    src := pg_get_functiondef(x.fn);
    continue when position(x.patch in src) > 0;   -- مطبَّقة
    n := (length(src) - length(replace(src, x.anchor, ''))) / length(x.anchor);
    if n <> 1 then
      raise exception '% anchor found % times — function changed, update this migration', x.fn, n;
    end if;
    execute replace(src, x.anchor, x.patch);
  end loop;
end
$mig$;
