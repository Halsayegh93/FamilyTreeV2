-- تقوية صلاحيات الفريق بعد مراجعة المنتقد (الجولة ٢) على 20261130210000 — قبل أن يمنح المالك أحداً شيئاً.
-- مطبَّق ٢٠٢٦-١٢-٠١ بموافقة المالك (نسخة السيرفر 20261201110226؛ تجربة supabase/tests/staff_permissions_hardening.rollback_test.sql ١٨/١٨). التراجع: supabase/rollback/20261130220000_staff_permissions_hardening_rollback.sql
-- ١) مفاتيح محمية أكثر: كل مفاتيح رسائل الدخول (النصوص وحدود منع الإساءة) والروابط التي يفتحها الأعضاء.
-- ٢) app_settings: روابط المتجر والإشعارات الموقوفة وحدود إرسال الرموز للمالك وحده؛ فرض التحديث لغير المالك بروابط
--    المتاجر فقط؛ «من غيّر» يختمه السيرفر (updated_by، banned_by)؛ إشعار واحد للمالكَين لكل تغيير من غير المالك.
-- ٣) hidden_members_report = المالك أو staff_allows('family').
-- ٤) رسائل الدخول: الأرقام كاملة لمن «رسائل رمز الدخول» مسموحة له، وتنبيهات الرصيد والمحاولات المريبة وقفل الرقم تصله.
-- ٥) الأجهزة: غير المالك لا يرى ولا يمسّ أجهزة المالك أو أحد الفريق (أجهزته هو كما كانت).
-- ٦) من أخفى ومتى ← جدول خاص private.profile_hide_stamps (كان عمودين في profiles يقرؤهما كل عضو).

-- ═══ أداة التبديل المؤقتة (كما في 20261130210000) ═══
create or replace function private.ft_swap_def(p_fn regprocedure, p_md5_before text, p_from text[], p_to text[],
                                               p_md5_after text default null)
returns void
language plpgsql
set search_path to ''
as $function$
declare
  v_def text := pg_get_functiondef(p_fn);
  i int;
  n int;
begin
  if p_md5_before is not null and md5(v_def) <> p_md5_before then
    raise exception '% تغيّرت على السيرفر بعد كتابة هذا الملف (md5 الآن %) — راجعها قبل التطبيق', p_fn, md5(v_def);
  end if;
  for i in 1 .. coalesce(array_length(p_from, 1), 0) loop
    n := (length(v_def) - length(replace(v_def, p_from[i], ''))) / length(p_from[i]);
    if n <> 1 then
      raise exception '%: النص المطلوب تبديله موجود % مرة (المتوقع مرة واحدة): %', p_fn, n, p_from[i];
    end if;
    v_def := replace(v_def, p_from[i], p_to[i]);
  end loop;
  execute v_def;
  if p_md5_after is not null and md5(pg_get_functiondef(p_fn)) <> p_md5_after then
    raise exception '%: بعد التبديل لا تطابق النسخة المحفوظة (md5 %)', p_fn, md5(pg_get_functiondef(p_fn));
  end if;
end;
$function$;
revoke all on function private.ft_swap_def(regprocedure, text, text[], text[], text) from public;

-- الدوال التي تُستبدل كاملة هنا: تأكد أنها هي نفسها وقت كتابة الملف
do $do$
declare r record;
begin
  for r in select * from (values
      ('private.is_protected_config_key(text)', 'c42145728f1faf408a8e4a18dbe6e7bb'),
      ('public.staff_allows_member(text,text,uuid)', 'b839832f59c302aea4c73b8d27902fae'),
      ('private.app_settings_staff_guard()', '5a0b00690e4516cdd7c6020230237426'),
      ('private.banned_phones_staff_guard()', 'e6aee7d5fc6bdbc39612c9455c43a870'),
      ('public.hidden_members_report()', '178282fd6e2a516d9dcc9eeeaca65e44'),
      ('public.profiles_hidden_stamp()', 'e3d00bfc6d0c670a7042e4eb5d64e803')) v(sig, md5) loop
    if md5(pg_get_functiondef(r.sig::regprocedure)) <> r.md5 then
      raise exception '% تغيّرت على السيرفر بعد كتابة هذا الملف — راجعها قبل التطبيق', r.sig;
    end if;
  end loop;
end;
$do$;

-- ═══ ١) المفاتيح المحمية ═══
-- رسائل الدخول (فئة sms كلها): النصوص (رمز الدخول بالعربي والإنجليزي، رسالة حذف الحساب، رسالة الاختبار) وحدود منع
-- الإساءة (القفل، الحد اليومي، رمز واحد لكل، عتبة «مريبة»). والروابط التي يفتحها الأعضاء (الموقع، الخصوصية، الشروط،
-- البريد). الأنماط احتياط لمفاتيح مستقبلية.
create or replace function private.is_protected_config_key(p_key text)
returns boolean language sql immutable set search_path to ''
as $function$
  select p_key is null
      or p_key = any (array['admin_role_matrix', 'member_category_access', 'member_category_access_defaults',
                            'daughter_sons_locked_sections', 'outside_member_locked_sections',
                            'review_account_ids', 'device_limit_exempt_ids',
                            'sms_otp_template', 'sms_otp_template_en', 'account_deleted_sms', 'sms_test_message',
                            'sms_lock_requests', 'sms_lock_window_minutes', 'sms_lock_minutes', 'sms_daily_per_number',
                            'sms_one_code_seconds', 'sms_suspicious_per_hour',
                            'site_url', 'privacy_url', 'privacy_url_en', 'terms_url', 'terms_url_en', 'support_email'])
      or p_key ~ '(role|permission|access|_ids$|^sms_|_sms$|_url$|_url_en$)';
$function$;

-- ═══ ٢) app_settings ═══
-- «من غيّر» يكتبه السيرفر لكل تحديث من مستخدم (لا ما يرسله التطبيق)
create or replace function private.app_settings_stamp_actor()
returns trigger language plpgsql security definer set search_path to ''
as $function$
begin
  if auth.uid() is not null then
    new.updated_by := (select p.id from public.profiles p where p.id = public.current_profile_id());
  end if;
  return new;
end;
$function$;
revoke all on function private.app_settings_stamp_actor() from public;

drop trigger if exists trg_app_settings_stamp_actor on public.app_settings;
create trigger trg_app_settings_stamp_actor
  before update on public.app_settings
  for each row execute function private.app_settings_stamp_actor();

-- للمالك وحده الآن أيضاً: روابط المتجر (*update_url)، إيقاف الإشعارات، وحدود إرسال الرموز وحفظ السجل.
-- «رسائل رمز الدخول» تعدّل عتبات تنبيه الرصيد وتكرارها فقط.
create or replace function private.app_settings_staff_guard()
returns trigger language plpgsql set search_path to ''
as $function$
declare
  v_new jsonb := to_jsonb(new);
  v_old jsonb := to_jsonb(old);
  v_col text;
  v_key text;
begin
  if current_user not in ('anon', 'authenticated') or coalesce(public.current_user_role(), '') = 'owner' then
    return new;
  end if;
  for v_col in select k from jsonb_object_keys(v_new) k where (v_new -> k) is distinct from (v_old -> k) loop
    continue when v_col in ('updated_at', 'updated_by');
    v_key := case
      when v_col in ('sms_low_threshold', 'sms_urgent_threshold', 'sms_low_repeat_hours', 'sms_urgent_repeat_hours')
        then 'team.sms'
      when v_col in ('allow_new_registrations', 'allow_web_registrations') then 'team.registration'
      when v_col = 'max_devices_per_user' then 'team.devices'
      when v_col in ('id', 'sms_sender', 'notifications_paused',
                     'sms_wait_seconds', 'sms_per_number_hour', 'sms_all_hour', 'login_attempts_retention_days')
           or v_col like 'owner\_%' or v_col like '%update\_url' then null   -- للمالك وحده
      else 'app.settings'
    end;
    if v_key is null or not public.staff_allows(v_key, 'edit') then
      raise exception 'تعديل «%» ليس ضمن صلاحياتك', v_col using errcode = '42501', hint = 'not_allowed';
    end if;
  end loop;
  return new;
end;
$function$;

-- فرض التحديث لغير المالك: رابط المتجر الجديد من App Store أو Google Play أو TestFlight فقط (https)
select private.ft_swap_def('public.set_update_policy(jsonb)', '493ec5f9ca5c14ad9fa5cb3941c62952',
  array[$o$hint = 'bad_url';
    end if;$o$],
  array[$n$hint = 'bad_url';
    end if;
    if v_url is distinct from (v_cur ->> 'update_url') and coalesce(public.current_user_role(), '') <> 'owner'
       and (v_url is null or v_url !~* '^https://(apps\.apple\.com|play\.google\.com|testflight\.apple\.com)(/|$)') then
      raise exception 'رابط المتجر لغير المالك: App Store أو Google Play أو TestFlight فقط' using errcode = '42501', hint = 'store_url_only';
    end if;$n$]);

-- banned_phones: «من منع» يكتبه السيرفر عند الإضافة، وغير المالك لا يحظر رقم المالك أو الفريق (كما كان)
create or replace function private.banned_phones_staff_guard()
returns trigger language plpgsql security definer set search_path to ''
as $function$
begin
  if auth.uid() is not null and tg_op = 'INSERT' then
    new.banned_by := coalesce(public.current_profile_id(), new.banned_by);
  end if;
  if auth.uid() is null or coalesce(public.current_user_role(), '') = 'owner' then
    return new;
  end if;
  if new.is_active is not false and private.phone_is_privileged(new.phone_number) then
    raise exception 'رقم المالك أو أحد فريق الإدارة لا يحظره إلا المالك' using errcode = '42501', hint = 'protected_phone';
  end if;
  return new;
end;
$function$;

-- إشعار للمالكَين (نشطين) لكل جملة تغيّر فيها غير المالك app_settings أو banned_phones — مرة لكل جملة لا لكل صف.
-- الإشعار يُكتب في notifications وحدها (لا يرجع للجدولين، فلا حلقة). النوع staff_change (فئة «النظام» في التطبيقات).
create or replace function private.staff_change_notice()
returns trigger language plpgsql security definer set search_path to ''
as $function$
declare
  v_actor uuid := public.current_profile_id();
  v_name  text;
  v_title text;
  v_body  text;
  v_list  text[];
  v_details jsonb;
begin
  if auth.uid() is null or v_actor is null or coalesce(public.current_user_role(), '') = 'owner' then
    return null;
  end if;
  select coalesce(nullif(btrim(p.full_name), ''), nullif(btrim(p.first_name), ''), 'أحد الفريق') into v_name
    from public.profiles p where p.id = v_actor;
  v_name := coalesce(v_name, 'أحد الفريق');

  if tg_table_name = 'app_settings' then
    select array_agg(distinct e.k order by e.k) into v_list
      from n join o on o.id = n.id
      cross join lateral jsonb_each(to_jsonb(n)) e(k, v)
     where e.v is distinct from (to_jsonb(o) -> e.k) and e.k not in ('updated_at', 'updated_by');
    if v_list is null then return null; end if;
    select string_agg(coalesce(nullif(btrim(m.label_ar), ''), c), '، ' order by c) into v_body
      from unnest(v_list) c left join public.app_settings_meta m on m.column_name = c;
    v_title := 'تغيير في إعدادات التطبيق';
    v_body := 'غيّر ' || v_name || ' إعدادات التطبيق: ' || v_body;
  else
    if tg_op = 'DELETE' then
      select array_agg('…' || right(regexp_replace(coalesce(b.phone_number, ''), '\D', '', 'g'), 4)) into v_list from o b;
    else
      select array_agg('…' || right(regexp_replace(coalesce(b.phone_number, ''), '\D', '', 'g'), 4)) into v_list from n b;
    end if;
    if v_list is null then return null; end if;
    v_title := 'تغيير في الأرقام الممنوعة';
    v_body := case tg_op
      when 'INSERT' then 'منع ' || v_name || case when cardinality(v_list) = 1 then ' رقماً: ' else ' ' || cardinality(v_list) || ' أرقام: ' end
      when 'UPDATE' then 'عدّل ' || v_name || ' منع ' || case when cardinality(v_list) = 1 then 'رقم: ' else cardinality(v_list) || ' أرقام: ' end
      else 'رفع ' || v_name || ' المنع عن ' || case when cardinality(v_list) = 1 then 'رقم: ' else cardinality(v_list) || ' أرقام: ' end
    end || array_to_string(v_list[1:10], '، ');
  end if;

  v_details := jsonb_build_object('type', 'staff_change', 'table', tg_table_name, 'op', lower(tg_op),
                                  'actor', v_actor, 'items', to_jsonb(v_list));
  insert into public.notifications (target_member_id, title, body, kind, created_by, is_read, details)
  select p.id, v_title, left(v_body, 500), 'staff_change', v_actor, false, v_details
    from public.profiles p
   where p.role = 'owner' and p.status = 'active';
  return null;
end;
$function$;
revoke all on function private.staff_change_notice() from public;

drop trigger if exists trg_app_settings_staff_notice on public.app_settings;
create trigger trg_app_settings_staff_notice
  after update on public.app_settings
  referencing old table as o new table as n
  for each statement execute function private.staff_change_notice();
drop trigger if exists trg_banned_phones_staff_notice_ins on public.banned_phones;
create trigger trg_banned_phones_staff_notice_ins
  after insert on public.banned_phones
  referencing new table as n
  for each statement execute function private.staff_change_notice();
drop trigger if exists trg_banned_phones_staff_notice_upd on public.banned_phones;
create trigger trg_banned_phones_staff_notice_upd
  after update on public.banned_phones
  referencing old table as o new table as n
  for each statement execute function private.staff_change_notice();
drop trigger if exists trg_banned_phones_staff_notice_del on public.banned_phones;
create trigger trg_banned_phones_staff_notice_del
  after delete on public.banned_phones
  referencing old table as o
  for each statement execute function private.staff_change_notice();

-- ═══ ٤) رسائل الدخول للفريق ═══
select private.ft_swap_def('public.sms_login_attempts(integer)', '5e6b11a182dc4cfe5de83c8a314e3091',
  array[$o$v_full := v_role = 'owner';$o$],
  array[$n$v_full := v_role = 'owner' or public.staff_allows('team.sms', 'edit');$n$]);
-- التنبيهات: المالكان ومن «رسائل رمز الدخول» مسموحة له فعلياً (الدور أو الاستثناء، مع قسمه)
select private.ft_swap_def('public.finish_kwtsms_send(text,text,text,numeric,numeric,text)', 'e1750f4a4fcc433f768539be31a4eb6c',
  array[$o$where p.role = 'owner' and p.status = 'active';$o$],
  array[$n$where p.status = 'active' and (p.role = 'owner' or private.staff_level(p.id, 'team.sms') = 'edit');$n$]);
select private.ft_swap_def('public.kwtsms_balance_check(numeric)', '66e3f31eb46f8f510242f2e9fae5b0cc',
  array[$o$where p.role = 'owner' and p.status = 'active';$o$],
  array[$n$where p.status = 'active' and (p.role = 'owner' or private.staff_level(p.id, 'team.sms') = 'edit');$n$]);
select private.ft_swap_def('public.log_login_attempt(text,text)', '953f6031691aa1c9e3394ca76dae9d5b',
  array[$o$case when p.role = 'owner' then substr(p_phone, 4)$o$,
        $o$where p.role = 'owner' and p.status = 'active';$o$],
  array[$n$case when p.role = 'owner' or private.staff_level(p.id, 'team.sms') = 'edit' then substr(p_phone, 4)$n$,
        $n$where p.status = 'active' and (p.role = 'owner' or private.staff_level(p.id, 'team.sms') = 'edit');$n$]);
select private.ft_swap_def('public.reserve_kwtsms_send(text,text,boolean,integer)', '8e36cf33f447b3596768aee036f12ff5',
  array[$o$from public.profiles p where p.role = 'owner' and p.status = 'active';$o$],
  array[$n$from public.profiles p where p.status = 'active' and (p.role = 'owner' or private.staff_level(p.id, 'team.sms') = 'edit');$n$]);

-- ═══ ٥) الأجهزة: صفوف المالك والفريق للمالك وحده ═══
create or replace function public.staff_allows_member(p_key text, p_level text, p_member uuid)
returns boolean language sql stable security definer set search_path to ''
as $function$
  select public.staff_allows(p_key, p_level)
     and (coalesce(public.current_user_role(), '') = 'owner'
          or not private.account_has_role(p_member, array['owner', 'admin', 'monitor', 'supervisor']));
$function$;

-- معرّفات (الملف وحساب الدخول المربوط) للمالك والفريق: تُستثنى من قراءة الأجهزة لغير المالك. لمن لا يرى الأجهزة: فارغة.
create or replace function public.device_rows_hidden_from_me()
returns uuid[] language sql stable security definer set search_path to ''
as $function$
  select case
    when coalesce(public.current_user_role(), '') = 'owner' or not public.staff_allows('team.devices', 'read')
      then '{}'::uuid[]
    else array(
      select p.id from public.profiles p where p.role in ('owner', 'admin', 'monitor', 'supervisor')
      union
      select u.id from auth.users u
        join public.profiles p on p.id::text = u.raw_app_meta_data ->> 'profile_id'
       where p.role in ('owner', 'admin', 'monitor', 'supervisor'))
  end;
$function$;
revoke all on function public.device_rows_hidden_from_me() from public, anon;
grant execute on function public.device_rows_hidden_from_me() to authenticated, service_role;

alter policy device_tokens_select_self_or_owner on public.device_tokens
  using ((member_id = (select auth.uid()))
         or ((select public.staff_allows('team.devices', 'read'))
             and member_id <> all (coalesce((select public.device_rows_hidden_from_me()), '{}'::uuid[]))));
alter policy device_revocations_select on public.device_revocations
  using ((member_id = (select auth.uid()))
         or ((select public.staff_allows('team.devices', 'read'))
             and member_id <> all (coalesce((select public.device_rows_hidden_from_me()), '{}'::uuid[]))));

-- ═══ ٦) من أخفى ومتى ← جدول خاص ═══
create table if not exists private.profile_hide_stamps (
  profile_id uuid primary key references public.profiles(id) on delete cascade,
  hidden_by  uuid,
  hidden_at  timestamptz
);
revoke all on table private.profile_hide_stamps from public, anon, authenticated;

insert into private.profile_hide_stamps (profile_id, hidden_by, hidden_at)
select p.id, p.hidden_by, p.hidden_at from public.profiles p
 where p.hidden_by is not null or p.hidden_at is not null
on conflict (profile_id) do nothing;

-- القواعد نفسها: الإخفاء يختمه السيرفر بمن أخفى (current_profile_id) ووقته — عند الإضافة والتعديل؛ الإظهار يمسح الختم؛
-- صيانة بلا مستخدم مع family.hidden_backfill = on لا تختم.
create or replace function private.profile_hide_stamp()
returns trigger language plpgsql security definer set search_path to ''
as $function$
begin
  if auth.uid() is null and coalesce(current_setting('family.hidden_backfill', true), '') = 'on' then
    return null;
  end if;
  if tg_op = 'UPDATE' and new.is_hidden_from_tree is not distinct from old.is_hidden_from_tree then
    return null;
  end if;
  if coalesce(new.is_hidden_from_tree, false) then
    insert into private.profile_hide_stamps as s (profile_id, hidden_by, hidden_at)
    values (new.id, public.current_profile_id(), now())
    on conflict (profile_id) do update set hidden_by = excluded.hidden_by, hidden_at = excluded.hidden_at;
  else
    delete from private.profile_hide_stamps s where s.profile_id = new.id;
  end if;
  return null;
end;
$function$;
revoke all on function private.profile_hide_stamp() from public;

drop trigger if exists trg_profiles_hidden_stamp on public.profiles;
drop trigger if exists trg_profiles_hide_stamp on public.profiles;
create trigger trg_profiles_hide_stamp
  after insert or update of is_hidden_from_tree on public.profiles
  for each row execute function private.profile_hide_stamp();

-- ٣ + ٦) القائمة: المالك أو staff_allows('family')، والختم من الجدول الخاص
create or replace function public.hidden_members_report()
returns table (
  id uuid,
  tree text,
  full_name text,
  gender text,
  is_deceased boolean,
  hidden_at timestamptz,
  hidden_by uuid,
  hidden_by_name text,
  hidden_by_family boolean,
  requested_by uuid,
  requested_by_name text,
  requested_at timestamptz
)
language plpgsql
stable
security definer
set search_path to ''
as $function$
begin
  if not public.staff_allows('family', 'read') then
    raise exception 'not_allowed' using errcode = '42501', hint = 'not_allowed';
  end if;

  return query
  with req as (
    select distinct on (lower((r.details::jsonb) ->> 'targetMemberId'))
           lower((r.details::jsonb) ->> 'targetMemberId') as target,
           r.member_id as requester,
           r.created_at as asked_at,
           coalesce(r.replied_at, r.approved_at, r.created_at) as decided_at
      from public.admin_requests r
     where r.request_type = 'tree_edit'
       and r.status = 'approved'
       and r.details ~ '^\s*\{'
       and (r.details::jsonb) ->> 'action' = 'delete'
     order by lower((r.details::jsonb) ->> 'targetMemberId'), coalesce(r.replied_at, r.approved_at, r.created_at) desc
  )
  select p.id, 'men'::text, p.full_name, p.gender, coalesce(p.is_deceased, false),
         hs.hidden_at, hs.hidden_by, hb.full_name, false,
         rq.id, rq.full_name, req.asked_at
    from public.profiles p
    left join private.profile_hide_stamps hs on hs.profile_id = p.id
    left join public.profiles hb on hb.id = hs.hidden_by
    left join req on req.target = p.id::text
                 and (hs.hidden_at is null or req.decided_at between hs.hidden_at - interval '1 hour' and hs.hidden_at + interval '1 hour')
    left join public.profiles rq on rq.id = req.requester
   where coalesce(p.is_hidden_from_tree, false)
     and p.role is distinct from 'pending'
     and coalesce(lower(p.gender), '') <> 'female'
     and btrim(coalesce(p.full_name, '')) not in ('', 'بدون اسم')
     and not exists (select 1 from public.daughter_son_lineage d where d.profile_id = p.id)
     and not exists (select 1 from private.test_records t where t.id = p.id)
     and not exists (select 1 from private.test_viewers v where v.id = p.id)
  union all
  select w.id, 'women'::text, w.full_name, w.gender, coalesce(w.is_deceased, false),
         w.hidden_at, w.hidden_by, hb.full_name, coalesce(w.hidden_by_family, false),
         rq.id, rq.full_name, req.asked_at
    from public.women_members w
    left join public.profiles hb on hb.id = w.hidden_by
    left join req on req.target = w.id::text
                 and (w.hidden_at is null or req.decided_at between w.hidden_at - interval '1 hour' and w.hidden_at + interval '1 hour')
    left join public.profiles rq on rq.id = req.requester
   where coalesce(w.is_hidden_from_tree, false)
     and btrim(coalesce(w.full_name, '')) <> ''
     and not exists (select 1 from private.test_records t where t.id = w.id)
     and not exists (select 1 from private.test_viewers v where v.id = w.id)
   order by 6 desc nulls last, 3;
end;
$function$;

-- العمودان يخرجان من profiles (لا واجهة ولا فهرس ولا قيد يعتمد عليهما؛ المشغّل القديم حُذف أعلاه).
-- public.profiles_hidden_stamp() تبقى بلا مشغّل (يعيدها التراجع).
alter table public.profiles drop column if exists hidden_by, drop column if exists hidden_at;

drop function private.ft_swap_def(regprocedure, text, text[], text[], text);

notify pgrst, 'reload schema';
