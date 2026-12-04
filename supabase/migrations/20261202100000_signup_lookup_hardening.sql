-- تسجيل البنت «من العائلة» — الترحيل ١: البحث عن الأب قبل القبول وحقول الأب في طلب الانضمام (مواصفة daughter-onboarding
-- النسخة ٣، §١-٣ و§١-٤ أ٠/أ و§١-٥ و§١-١٠ م١).
--  · private.migration_snapshots — نصّ دالة قبل إعادة إنشائها كاملة (للتراجع).
--  · private.signup_lookups — محاولات البحث (لا قراءة للتطبيقات)، ومفاتيح الحدّ signup_lookup_* في app_config (س٧).
--  · private.is_daughter_family(details) — هل الحمولة «بيانات الأسرة» (قراءة JSON آمنة، لا تفشل على نصّ غير JSON).
--  · private.is_tree_man(id) — رجل في الشجرة: is_family_man + اسم + أب أو أبناء + ليس ملف تسجيل (pending مع دخول) + ليس تجربة.
--  · private.signup_query_words(mode, text) — الكلمات الثلاث (auto: ٢–٤ من اسمها، search: أول ثلاث) بعد حذف أسماء العوائل،
--    كل كلمة حرفان فأكثر؛ وإلا null (= short_query بلا احتساب).
--  · private.signup_lookup_gate(mode) — VOLATILE: المعلّق بالجوال فقط، قفل، حدّ للعضو (ساعة/يوم) وحدّ عام، ثم سطر.
--  · public.search_members_by_name — إعادة إنشاء كاملة (plpgsql، VOLATILE) — الاستثناء الصريح §١-١ البند ٥: الإدارة بالنص
--    الحالي حرفياً، المعلّق بالجوال بقاعدة الكلمات الثلاث المتساوية (≤٣)، وغيرهم صفر صفوف. النصّ القديم محفوظ في
--    private.migration_snapshots وفي ملف التراجع.
--  · public.signup_father_lookup(mode, query) — VOLATILE، المخرج {status, results[{id, full_name}]} فقط.
--  · private.normalize_join_father(details, member, strict) + public.set_my_join_father(...) + رقعة guard_admin_request_insert.
-- التجربة: supabase/tests/signup_lookup_hardening.rollback_test.sql · التراجع: supabase/rollback/20261202100000_signup_lookup_hardening_rollback.sql
-- REST (بانتظار المالك): supabase/tests/rest/signup_lookup_rest.test.mjs

do $chk$
begin
  if to_regprocedure('private.name_unit_count(text)') is null
     or to_regprocedure('private.apply_women_relative_request(jsonb,text)') is null
     or to_regclass('private.women_added_by') is null then
    raise exception 'طبّق 20261201150000_women_relative_requests و20261201160000_incomplete_names أولاً';
  end if;
end
$chk$;

-- ═══ ١) الجداول ═══
create table if not exists private.migration_snapshots (
  name        text primary key,
  fingerprint text not null,
  body        text not null,
  saved_at    timestamptz not null default now()
);
revoke all on private.migration_snapshots from public, anon, authenticated;

create table if not exists private.signup_lookups (
  id      bigserial primary key,
  auth_id uuid not null,
  mode    text not null check (mode in ('auto', 'search', 'match')),
  at      timestamptz not null default clock_timestamp()
);
create index if not exists signup_lookups_auth_at_idx on private.signup_lookups (auth_id, at desc);
create index if not exists signup_lookups_at_idx on private.signup_lookups (at desc);
revoke all on private.signup_lookups from public, anon, authenticated;

-- ═══ ٢) الحدود (س٧ بانتظار المالك — القيمة هنا وحدها) ═══
insert into public.app_config (key, value, default_value, kind, category, label_ar, help_ar, is_public, sort, min_value, max_value)
values
  ('signup_lookup_per_hour', '10'::jsonb, '10'::jsonb, 'int', 'members', 'حدّ البحث عن الأب في الساعة',
   'محاولات المسجّلة في الساعة: البحث عن الأب ومطابقة التسجيل.', false, 220, 1, 100),
  ('signup_lookup_per_day', '20'::jsonb, '20'::jsonb, 'int', 'members', 'حدّ البحث عن الأب في اليوم',
   'محاولات المسجّلة في اليوم.', false, 221, 1, 500),
  ('signup_lookup_global_hour', '300'::jsonb, '300'::jsonb, 'int', 'members', 'حدّ البحث لكل المسجّلين في الساعة',
   'كل المسجّلين معاً في الساعة — بعده «وصلتِ إلى حدّ محاولات البحث».', false, 222, 10, 10000)
on conflict (key) do nothing;

-- ═══ ٣) المساعدات ═══
create or replace function private.is_daughter_family(p_details text)
returns boolean
language plpgsql
immutable
set search_path to ''
as $$
begin
  if p_details is null or p_details !~ '^\s*\{' then
    return false;
  end if;
  return coalesce((p_details::jsonb) ->> 'kind' = 'daughter_family', false);
exception when others then
  return false;
end;
$$;

create or replace function private.is_tree_man(p_id uuid)
returns boolean
language sql
stable
security definer
set search_path to ''
as $$
  select exists (
    select 1 from public.profiles p
     where p.id = p_id
       and private.is_family_man(p.id)
       and btrim(coalesce(p.full_name, '')) <> ''
       and (p.father_id is not null or exists (select 1 from public.profiles c where c.father_id = p.id))
       and not (coalesce(p.status, '') = 'pending' and public.profile_has_login(p.id))
       and p.id <> all (coalesce(public.test_ids_hidden_from_me(), '{}'::uuid[])));
$$;

create or replace function private.signup_query_words(p_mode text, p_query text)
returns text[]
language plpgsql
stable
security definer
set search_path to ''
as $$
declare
  fam text[];
  w   text[];
  q   text[];
begin
  -- أسماء العوائل بمفتاحها المطبّع بلا مسافات (كالتطبيقين): «الشيخ موسى» لا تحذف «موسى» وحدها
  select coalesce(array_agg(s.k), '{}') into fam
    from (select array_to_string(private.lineage_name_words(f.name), '') as k from public.family_names f
          union
          select array_to_string(private.lineage_name_words('المحمدعلي'), '')) s
   where s.k <> '';
  select coalesce(array_agg(t.x order by t.o), '{}') into w
    from unnest(private.lineage_name_words(p_query)) with ordinality t(x, o)
   where not (t.x = any (fam));
  q := case when p_mode = 'auto' then w[2:4] else w[1:3] end;
  if coalesce(cardinality(q), 0) <> 3 or exists (select 1 from unnest(q) x where char_length(x) < 2) then
    return null;
  end if;
  return q;
end;
$$;

create or replace function private.signup_lookup_gate(p_mode text)
returns void
language plpgsql
volatile
security definer
set search_path to ''
as $$
declare
  uid uuid := auth.uid();
  n_h int;
  n_d int;
  n_g int;
  msg constant text := 'وصلتِ إلى حدّ محاولات البحث. أرسلي اسم الأب للإدارة، أو حاولي لاحقاً.';
begin
  if uid is null or public.current_profile_id() is null
     or coalesce(public.current_user_role(), '') <> 'pending'
     or nullif(btrim(coalesce(auth.jwt() ->> 'phone', '')), '') is null then
    raise exception 'البحث متاح أثناء التسجيل برقم الجوال فقط' using errcode = '42501', hint = 'not_allowed';
  end if;
  if coalesce(p_mode, '') not in ('auto', 'search', 'match') then
    raise exception 'bad_mode' using errcode = '22023', hint = 'bad_mode';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('signup_lookup:' || uid::text, 0));
  delete from private.signup_lookups l where l.at < clock_timestamp() - interval '2 days';
  select count(*) filter (where l.at >= clock_timestamp() - interval '1 hour'), count(*)
    into n_h, n_d
    from private.signup_lookups l
   where l.auth_id = uid and l.at >= clock_timestamp() - interval '1 day';
  if n_h >= public.config_int('signup_lookup_per_hour', 10) or n_d >= public.config_int('signup_lookup_per_day', 20) then
    raise exception '%', msg using errcode = 'P0001', hint = 'rate_limited';
  end if;
  select count(*) into n_g from private.signup_lookups l where l.at >= clock_timestamp() - interval '1 hour';
  if n_g >= public.config_int('signup_lookup_global_hour', 300) then
    raise exception '%', msg using errcode = 'P0001', hint = 'rate_limited_global';
  end if;
  insert into private.signup_lookups (auth_id, mode) values (uid, p_mode);
end;
$$;

revoke all on function private.is_daughter_family(text) from public, anon, authenticated;
revoke all on function private.is_tree_man(uuid) from public, anon, authenticated;
revoke all on function private.signup_query_words(text, text) from public, anon, authenticated;
revoke all on function private.signup_lookup_gate(text) from public, anon, authenticated;

-- ═══ ٤) search_members_by_name — إعادة إنشاء كاملة (الاستثناء §١-١ البند ٥) ═══
do $snap$
declare
  v_def text := pg_get_functiondef('public.search_members_by_name(text)'::regprocedure);
begin
  if position('signup_lookup_gate' in v_def) > 0 then
    return;  -- مطبَّق
  end if;
  if md5(v_def) <> 'c335ff4b070cdcc94fd104348205379c' then
    raise exception 'search_members_by_name changed since 2026-12-02 (md5 %) — update this migration', md5(v_def);
  end if;
  insert into private.migration_snapshots (name, fingerprint, body)
  values ('20261202100000:public.search_members_by_name(text)', md5(v_def), v_def)
  on conflict (name) do nothing;
end
$snap$;

CREATE OR REPLACE FUNCTION public.search_members_by_name(p_query text)
 RETURNS TABLE(member_id uuid, full_name text, match_score bigint)
 LANGUAGE plpgsql
 VOLATILE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
#variable_conflict use_column
declare
  v_role text := coalesce(public.current_user_role(), '');
  q      text[];
begin
  -- الإدارة (مطابقات «الوارد» في التطبيقين): الاستعلام السابق حرفياً
  if v_role in ('owner', 'admin', 'monitor', 'supervisor') then
    return query
  with family as (
    -- أسماء العائلات (المحمدعلي، العلي…) — تأتي في آخر الاسم المكتوب ولا تقع في أول ٤ أجزاء من اسم الشجرة
    select name from public.family_names
    union
    select 'المحمدعلي'
  ),
  query_parts as (
    -- تقسيم اسم المتقدم لأجزاء، إزالة الأقواس + المسافات الزائدة، استبعاد الأجزاء القصيرة
    -- واستبعاد اسم العائلة: كان يحسب جزءاً لا يطابق أبداً فيُسقط تطابقاً صحيحاً
    -- («عبدالله اياد المحمدعلي» ما وجد «عبدالله اياد عبدالحميد…» — ٢٠٢٦-١٠-٠٥)
    select distinct trim(part) as part
    from unnest(
      string_to_array(
        regexp_replace(trim(p_query), '\(.*?\)|\s+', ' ', 'g'),
        ' '
      )
    ) as part
    where length(trim(part)) >= 2
      and trim(part) not in (select name from family)
  ),
  total as (
    select count(*)::int as cnt from query_parts
  ),
  member_top_parts as (
    -- أول 4 أجزاء من اسم كل عضو (الشخص + الأب + الجد + والد الجد)
    -- نزيل الأقواس والمسافات الزائدة لتطابق أنظف
    select
      p.id as mid,
      p.full_name as fname,
      (
        string_to_array(
          regexp_replace(trim(p.full_name), '\(.*?\)|\s+', ' ', 'g'),
          ' '
        )
      )[1:4] as top_parts
    from public.profiles p
    where p.role not in ('pending') and p.id <> all (coalesce((select public.test_ids_hidden_from_me()), '{}'::uuid[]))
      and p.full_name is not null
      and length(trim(p.full_name)) > 0
  ),
  matches as (
    -- exact word match داخل أول 4 أجزاء من اسم العضو
    select
      mtp.mid,
      mtp.fname,
      count(distinct qp.part)::bigint as score
    from member_top_parts mtp
    cross join query_parts qp
    where qp.part = any(mtp.top_parts)
    group by mtp.mid, mtp.fname
  )
  select
    m.mid as member_id,
    m.fname as full_name,
    m.score as match_score
  from matches m, total t
  where m.score >= greatest(2, ceil(t.cnt::numeric * 0.75)::int)
  order by m.score desc, m.fname asc
  limit 10;
    return;
  end if;
  -- المسجّلة المعلّقة بالجوال: الكلمات الثلاث الأولى = أول ثلاث من اسمه في الشجرة، ≤٣، رجال الشجرة فقط (20261202100000)
  -- غيرهم (عضو مفعّل، بريد، بلا ملف): صفر صفوف بلا خطأ
  if v_role <> 'pending' or nullif(btrim(coalesce(auth.jwt() ->> 'phone', '')), '') is null then
    return;
  end if;
  q := private.signup_query_words('search', p_query);
  if q is null then
    return;
  end if;
  perform private.signup_lookup_gate('match');
  return query
    select p.id, p.full_name, 3::bigint
      from public.profiles p
     where lower(coalesce(p.gender, 'male')) <> 'female'
       and not coalesce(p.is_hidden_from_tree, false)
       and btrim(coalesce(p.full_name, '')) <> ''
       and (private.lineage_name_words(p.full_name))[1:3] = q
       and private.is_tree_man(p.id)
     order by p.sort_order, p.full_name
     limit 3;
end;
$function$;

-- ═══ ٥) البحث عن الأب ═══
create or replace function public.signup_father_lookup(p_mode text, p_query text)
returns jsonb
language plpgsql
volatile
security definer
set search_path to ''
as $$
declare
  q   text[];
  n   int;
  res jsonb;
begin
  if coalesce(p_mode, '') not in ('auto', 'search') then
    raise exception 'bad_mode' using errcode = '22023', hint = 'bad_mode';
  end if;
  q := private.signup_query_words(p_mode, p_query);
  if q is null then
    return jsonb_build_object('status', 'short_query', 'results', '[]'::jsonb);
  end if;
  perform private.signup_lookup_gate(p_mode);
  select count(*), coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'full_name', s.full_name)
                                      order by s.sort_order, s.full_name), '[]'::jsonb)
    into n, res
    from (select p.id, p.full_name, p.sort_order
            from public.profiles p
           where lower(coalesce(p.gender, 'male')) <> 'female'
             and not coalesce(p.is_hidden_from_tree, false)
             and btrim(coalesce(p.full_name, '')) <> ''
             and (private.lineage_name_words(p.full_name))[1:3] = q
             and private.is_tree_man(p.id)
           order by p.sort_order, p.full_name
           limit 4) s;
  if n >= 4 then
    return jsonb_build_object('status', 'too_many', 'results', '[]'::jsonb);
  end if;
  return jsonb_build_object('status', 'ok', 'results', res);
end;
$$;

revoke all on function public.signup_father_lookup(text, text) from public, anon;
grant execute on function public.signup_father_lookup(text, text) to authenticated;

-- ═══ ٦) حقول الأب في طلب الانضمام (§١-٥) ═══
-- strict (فيه father_pick — النسخ الجديدة): أنثى «من العائلة»، father_id رجل شجرة (والاسم من السيرفر) أو father_missing
-- (+ father_deceased:1). بلا father_pick (القديمة): لا رفض أبداً — father_id باقٍ، legacy أو legacy_invalid.
-- الحقول تُوضع قبل أول |family_signup أو |matched_ids.
create or replace function private.normalize_join_father(p_details text, p_member uuid, p_strict boolean)
returns text
language plpgsql
stable
security definer
set search_path to ''
as $$
declare
  uuid_re constant text := '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$';
  segs   text[] := string_to_array(coalesce(p_details, ''), '|');
  head   text := coalesce((string_to_array(coalesce(p_details, ''), '|'))[1], '');
  pre    text[] := '{}';
  post   text[] := '{}';
  fld    jsonb := '{}';
  dup    boolean := false;
  s      text;
  k      text;
  i      int;
  fid    uuid;
  fname  text;
  miss   text;
  outf   text[];
begin
  for i in 2 .. coalesce(array_length(segs, 1), 1) loop
    s := segs[i];
    k := split_part(s, ':', 1);
    if k like 'father\_%' then
      dup := dup or fld ? k;
      fld := fld || jsonb_build_object(k, substr(s, length(k) + 2));
    elsif cardinality(post) > 0 or k in ('family_signup', 'matched_ids') then
      post := post || s;
    else
      pre := pre || s;
    end if;
  end loop;

  if p_strict then
    if dup
       or exists (select 1 from jsonb_object_keys(fld) x
                   where x not in ('father_id', 'father_name', 'father_pick', 'father_missing', 'father_deceased'))
       or lower(coalesce((select p.gender from public.profiles p where p.id = p_member), '')) <> 'female'
       or not ('family_signup:1' = any (pre || post))
       or 'outside_family:1' = any (pre || post) then
      raise exception 'bad_payload' using errcode = '22023', hint = 'bad_payload', detail = 'father';
    end if;
    if fld ->> 'father_pick' in ('auto', 'search') then
      if fld ? 'father_missing' or fld ? 'father_deceased' or not fld ? 'father_id' then
        raise exception 'bad_payload' using errcode = '22023', hint = 'bad_payload', detail = 'father';
      end if;
      if (fld ->> 'father_id') !~ uuid_re or not private.is_tree_man((fld ->> 'father_id')::uuid) then
        raise exception 'الأب المختار غير موجود في الشجرة.' using errcode = 'P0001', hint = 'bad_father';
      end if;
      fid := (fld ->> 'father_id')::uuid;
      select replace(btrim(p.full_name), '|', ' ') into fname from public.profiles p where p.id = fid;
      outf := array['father_id:' || fid::text, 'father_name:' || fname, 'father_pick:' || (fld ->> 'father_pick')];
    elsif fld ->> 'father_pick' = 'missing' then
      if fld ? 'father_id' or fld ? 'father_name' or coalesce(fld ->> 'father_deceased', '1') <> '1' then
        raise exception 'bad_payload' using errcode = '22023', hint = 'bad_payload', detail = 'father';
      end if;
      miss := btrim(regexp_replace(coalesce(fld ->> 'father_missing', ''), '\s+', ' ', 'g'));
      if miss = '' then
        raise exception 'يُرجى كتابة اسم الأب كاملاً.' using errcode = '22023', hint = 'name_required';
      end if;
      if char_length(miss) > 120 then
        raise exception 'الاسم طويل' using errcode = '22023', hint = 'name_too_long';
      end if;
      outf := array['father_missing:' || miss]
              || case when fld ? 'father_deceased' then array['father_deceased:1'] else '{}'::text[] end
              || array['father_pick:missing'];
    else
      raise exception 'bad_payload' using errcode = '22023', hint = 'bad_payload', detail = 'father';
    end if;
  else
    if coalesce(fld ->> 'father_id', '') ~ uuid_re and private.is_tree_man((fld ->> 'father_id')::uuid) then
      select replace(btrim(p.full_name), '|', ' ') into fname from public.profiles p where p.id = (fld ->> 'father_id')::uuid;
      fld := fld || jsonb_build_object('father_name', fname, 'father_pick', 'legacy');
    else
      fld := (fld - 'father_name') || jsonb_build_object('father_pick', 'legacy_invalid');
    end if;
    select array_agg(e.key || ':' || e.value
                     order by case e.key when 'father_id' then 1 when 'father_name' then 2 when 'father_pick' then 9 else 5 end, e.key)
      into outf
      from jsonb_each_text(fld) e;
  end if;
  return array_to_string(array[head] || pre || outf || post, '|');
end;
$$;

revoke all on function private.normalize_join_father(text, uuid, boolean) from public, anon, authenticated;

-- «تعديل الطلب» للمسجّلة: حقول الأب في طلبها المعلّق نفسه. اختيار رجل (auto/search) يمرّ بـsignup_lookup_gate('search')،
-- والطلب داخل مسار الموافقات (stage) ← request_in_review
create or replace function public.set_my_join_father(p_father_id uuid, p_missing_name text, p_deceased boolean, p_pick text)
returns void
language plpgsql
volatile
security definer
set search_path to ''
as $$
declare
  me   uuid := public.current_profile_id();
  pick text := lower(btrim(coalesce(p_pick, '')));
  r    public.admin_requests%rowtype;
  base text;
  f    text;
begin
  if me is null or coalesce(public.current_user_role(), '') <> 'pending' then
    raise exception 'not_allowed' using errcode = '42501', hint = 'not_allowed';
  end if;
  if lower(coalesce((select p.gender from public.profiles p where p.id = me), '')) <> 'female' then
    raise exception 'not_female' using errcode = 'P0001', hint = 'not_female';
  end if;
  select * into r from public.admin_requests a
   where a.request_type = 'link_request' and a.status = 'pending' and a.requester_id = me and a.member_id = me
     and position('|family_signup:1' in coalesce(a.details, '')) > 0
     and position('|outside_family:1' in coalesce(a.details, '')) = 0
   order by a.created_at desc
   limit 1
   for update;
  if not found then
    raise exception 'الطلب غير موجود' using errcode = 'P0001', hint = 'request_not_found';
  end if;
  -- داخل مسار الموافقات (stage): لا تعديل من المسجّلة
  if r.stage is not null then
    raise exception 'الطلب قيد المراجعة لدى الإدارة — لا يُعدَّل الآن.' using errcode = 'P0001', hint = 'request_in_review';
  end if;
  if (pick in ('auto', 'search') and p_father_id is null) or pick not in ('auto', 'search', 'missing') then
    raise exception 'bad_payload' using errcode = '22023', hint = 'bad_payload', detail = 'father';
  end if;
  -- اختيار رجل من الشجرة = محاولة بحث: يمرّ بالحدّ نفسه (signup_lookups)
  if pick in ('auto', 'search') then
    perform private.signup_lookup_gate('search');
  end if;
  base := array_to_string(array(select t.s from unnest(string_to_array(r.details, '|')) with ordinality t(s, o)
                                 where t.o = 1 or t.s not like 'father\_%' order by t.o), '|');
  f := case when pick = 'missing'
            then '|father_missing:' || replace(coalesce(p_missing_name, ''), '|', ' ')
                 || case when coalesce(p_deceased, false) then '|father_deceased:1' else '' end || '|father_pick:missing'
            else '|father_id:' || p_father_id::text || '|father_pick:' || pick end;
  perform set_config('app.join_father_rpc', 'on', true);
  update public.admin_requests set details = private.normalize_join_father(base || f, me, true) where id = r.id;
  perform set_config('app.join_father_rpc', '', true);
end;
$$;

revoke all on function public.set_my_join_father(uuid, text, boolean, text) from public, anon;
grant execute on function public.set_my_join_father(uuid, text, boolean, text) to authenticated;

-- ═══ ٧) رقعة الحارس — بعد caller_role أي قبل خروج الإدارة المبكر، فتسري على كل الأدوار ═══
do $mig$
declare
  src    text := pg_get_functiondef('public.guard_admin_request_insert()'::regprocedure);
  anchor text := $a$  caller_role := coalesce(public.current_user_role(), 'pending');$a$;
  patch  text := $a$  caller_role := coalesce(public.current_user_role(), 'pending');
  -- 20261202100000: «بيانات الأسرة» تُنشئها submit_daughter_family وحدها (للإدارة أيضاً)، وحقول الأب في طلب الانضمام من السيرفر
  if new.request_type = 'lineage_request' and private.is_daughter_family(new.details)
     and coalesce(current_setting('app.daughter_family_rpc', true), '') <> 'on' then
    raise exception 'admin_request_type_not_allowed' using errcode = '42501', hint = 'admin_request_type_not_allowed';
  end if;
  if new.request_type = 'link_request' and position('|father_' in coalesce(new.details, '')) > 0 then
    new.details := private.normalize_join_father(new.details, new.member_id, position('|father_pick:' in new.details) > 0);
  end if;$a$;
begin
  if position('private.normalize_join_father' in src) > 0 then
    return;  -- مطبَّق
  end if;
  if (length(src) - length(replace(src, anchor, ''))) / length(anchor) <> 1 then
    raise exception 'guard_admin_request_insert anchor not found once — function changed, update this migration';
  end if;
  execute replace(src, anchor, patch);
end
$mig$;
