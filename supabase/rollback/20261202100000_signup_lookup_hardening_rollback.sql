-- تراجع 20261202100000_signup_lookup_hardening — رقعة عكسية بفحص البصمة، لا نسخة كاملة لدالة قائمة.
-- · guard_admin_request_insert: تُزال الرقعة إن كانت البصمة 8236368631e73a1ffe8a8b6b8513998e (حالة ما بعد الترحيل)، وبعدها
--   يجب أن تعود 1bb65967c8ee5b85dfb2dc2d37a10902 (الحي ٢٠٢٦-١٢-٠٢)، وإلا يرمي ولا يغيّر شيئاً.
-- · search_members_by_name (الاستثناء §١-١ البند ٥): تُعاد من private.migration_snapshots بعد فحص بصمة النسخة الجديدة
--   (702abcdca3afc3848c4ef4a245600ccd)؛ وإن ضاع الجدول فمن النصّ المكتوب أدناه احتياطاً؛ والنتيجة يجب أن تكون
--   c335ff4b070cdcc94fd104348205379c (language sql، stable — الصلاحيات لا تتغيّر بـCREATE OR REPLACE).
-- · يُحذف الجديد: الدوال السبع، مفاتيح signup_lookup_*، private.signup_lookups (تضيع سجلّات المحاولات)، وسطر اللقطة
--   (والجدول إن فرغ). يرفض ما دام 20261202110000_daughter_family_drafts مطبَّقاً (يستعمل is_tree_man و is_daughter_family).
do $rb$
declare
  src    text;
  snap   text;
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
  orig   text := $orig$CREATE OR REPLACE FUNCTION public.search_members_by_name(p_query text)
 RETURNS TABLE(member_id uuid, full_name text, match_score bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
$orig$;
begin
  if to_regclass('public.daughter_family_drafts') is not null then
    raise exception 'تراجع 20261202110000_daughter_family_drafts أولاً';
  end if;

  src := pg_get_functiondef('public.guard_admin_request_insert()'::regprocedure);
  if position('private.normalize_join_father' in src) > 0 then
    if md5(src) <> '8236368631e73a1ffe8a8b6b8513998e' then
      raise exception 'guard_admin_request_insert changed after 20261202100000 (md5 %) — reverse by hand', md5(src);
    end if;
    execute replace(src, patch, anchor);
    if md5(pg_get_functiondef('public.guard_admin_request_insert()'::regprocedure)) <> '1bb65967c8ee5b85dfb2dc2d37a10902' then
      raise exception 'guard_admin_request_insert reverse patch did not restore the 2026-12-02 text';
    end if;
  end if;

  src := pg_get_functiondef('public.search_members_by_name(text)'::regprocedure);
  if position('signup_lookup_gate' in src) > 0 then
    if md5(src) <> '702abcdca3afc3848c4ef4a245600ccd' then
      raise exception 'search_members_by_name changed after 20261202100000 (md5 %) — restore by hand', md5(src);
    end if;
    if to_regclass('private.migration_snapshots') is not null then
      select s.body into snap from private.migration_snapshots s
       where s.name = '20261202100000:public.search_members_by_name(text)' and md5(s.body) = s.fingerprint;
    end if;
    if snap is null or md5(snap) <> 'c335ff4b070cdcc94fd104348205379c' then
      snap := orig;
    end if;
    if md5(snap) <> 'c335ff4b070cdcc94fd104348205379c' then
      raise exception 'no valid copy of search_members_by_name to restore';
    end if;
    execute snap;
    if md5(pg_get_functiondef('public.search_members_by_name(text)'::regprocedure)) <> 'c335ff4b070cdcc94fd104348205379c' then
      raise exception 'restored search_members_by_name does not match c335ff4b070cdcc94fd104348205379c';
    end if;
  end if;
end
$rb$;

drop function if exists public.set_my_join_father(uuid, text, boolean, text);
drop function if exists private.normalize_join_father(text, uuid, boolean);
drop function if exists public.signup_father_lookup(text, text);
drop function if exists private.signup_lookup_gate(text);
drop function if exists private.signup_query_words(text, text);
drop function if exists private.is_tree_man(uuid);
drop function if exists private.is_daughter_family(text);
delete from public.app_config where key in ('signup_lookup_per_hour', 'signup_lookup_per_day', 'signup_lookup_global_hour');
drop table if exists private.signup_lookups;
do $rb2$
begin
  if to_regclass('private.migration_snapshots') is not null then
    delete from private.migration_snapshots where name = '20261202100000:public.search_members_by_name(text)';
    if not exists (select 1 from private.migration_snapshots) then
      drop table private.migration_snapshots;
    end if;
  end if;
end
$rb2$;
