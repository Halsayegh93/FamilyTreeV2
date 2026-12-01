-- تراجع 20261130220000_staff_permissions_hardening: يعيد كل دالة وسياسة ومشغّل كما كانت بعد 20261130210000 حرفياً
-- (md5 لكل دالة مقابل النسخة الحية وقت كتابة الترحيل)، ويعيد عمودَي profiles.hidden_by / hidden_at ببياناتهما من
-- private.profile_hide_stamps ثم يحذف الجدول. الدوال الكاملة منسوخة حرفياً من 20261130210000 و20261130200000.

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
    raise exception '% تغيّرت على السيرفر (md5 الآن %) — راجعها قبل التراجع', p_fn, md5(v_def);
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
    raise exception '%: بعد التراجع لا تطابق النسخة الحية المحفوظة (md5 % والمتوقع %)', p_fn,
      md5(pg_get_functiondef(p_fn)), p_md5_after;
  end if;
end;
$function$;
revoke all on function private.ft_swap_def(regprocedure, text, text[], text[], text) from public;

-- ═══ السياسات كما في 20261130210000 ═══
alter policy device_tokens_select_self_or_owner on public.device_tokens
  using ((member_id = (select auth.uid())) or (select public.staff_allows('team.devices', 'read')));
alter policy device_revocations_select on public.device_revocations
  using ((member_id = (select auth.uid())) or (select public.staff_allows('team.devices', 'read')));

-- ═══ المشغّلات والدوال الجديدة ═══
drop trigger if exists trg_app_settings_stamp_actor on public.app_settings;
drop trigger if exists trg_app_settings_staff_notice on public.app_settings;
drop trigger if exists trg_banned_phones_staff_notice_ins on public.banned_phones;
drop trigger if exists trg_banned_phones_staff_notice_upd on public.banned_phones;
drop trigger if exists trg_banned_phones_staff_notice_del on public.banned_phones;
drop trigger if exists trg_profiles_hide_stamp on public.profiles;
drop function if exists private.app_settings_stamp_actor();
drop function if exists private.staff_change_notice();
drop function if exists private.profile_hide_stamp();
drop function if exists public.device_rows_hidden_from_me();

-- ═══ الدوال الكاملة كما في 20261130210000 ═══
create or replace function private.is_protected_config_key(p_key text)
returns boolean language sql immutable set search_path to ''
as $function$
  select p_key is null
      or p_key = any (array['admin_role_matrix', 'member_category_access', 'member_category_access_defaults',
                            'daughter_sons_locked_sections', 'outside_member_locked_sections',
                            'review_account_ids', 'device_limit_exempt_ids'])
      or p_key ~ '(role|permission|access|_ids$)';
$function$;

do $do$ begin
  if md5(pg_get_functiondef('private.is_protected_config_key(text)'::regprocedure)) <> 'c42145728f1faf408a8e4a18dbe6e7bb' then
    raise exception 'private.is_protected_config_key(text) بعد التراجع لا يطابق النسخة الحية المحفوظة';
  end if;
end; $do$;

create or replace function public.staff_allows_member(p_key text, p_level text, p_member uuid)
returns boolean language sql stable security definer set search_path to ''
as $function$
  select public.staff_allows(p_key, p_level)
     and (coalesce(public.current_user_role(), '') = 'owner'
          or not private.account_has_role(p_member, array['owner']));
$function$;

do $do$ begin
  if md5(pg_get_functiondef('public.staff_allows_member(text,text,uuid)'::regprocedure)) <> 'b839832f59c302aea4c73b8d27902fae' then
    raise exception 'public.staff_allows_member(text,text,uuid) بعد التراجع لا يطابق النسخة الحية المحفوظة';
  end if;
end; $do$;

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
      when v_col in ('sms_low_threshold', 'sms_urgent_threshold', 'sms_low_repeat_hours', 'sms_urgent_repeat_hours',
                     'sms_wait_seconds', 'sms_per_number_hour', 'sms_all_hour', 'login_attempts_retention_days')
        then 'team.sms'
      when v_col in ('allow_new_registrations', 'allow_web_registrations') then 'team.registration'
      when v_col = 'max_devices_per_user' then 'team.devices'
      when v_col in ('id', 'sms_sender') or v_col like 'owner\_%' then null   -- للمالك وحده
      else 'app.settings'
    end;
    if v_key is null or not public.staff_allows(v_key, 'edit') then
      raise exception 'تعديل «%» ليس ضمن صلاحياتك', v_col using errcode = '42501', hint = 'not_allowed';
    end if;
  end loop;
  return new;
end;
$function$;

do $do$ begin
  if md5(pg_get_functiondef('private.app_settings_staff_guard()'::regprocedure)) <> '5a0b00690e4516cdd7c6020230237426' then
    raise exception 'private.app_settings_staff_guard() بعد التراجع لا يطابق النسخة الحية المحفوظة';
  end if;
end; $do$;

create or replace function private.banned_phones_staff_guard()
returns trigger language plpgsql security definer set search_path to ''
as $function$
begin
  if auth.uid() is null or coalesce(public.current_user_role(), '') = 'owner' then
    return new;
  end if;
  if new.is_active is not false and private.phone_is_privileged(new.phone_number) then
    raise exception 'رقم المالك أو أحد فريق الإدارة لا يحظره إلا المالك' using errcode = '42501', hint = 'protected_phone';
  end if;
  return new;
end;
$function$;

do $do$ begin
  if md5(pg_get_functiondef('private.banned_phones_staff_guard()'::regprocedure)) <> 'e6aee7d5fc6bdbc39612c9455c43a870' then
    raise exception 'private.banned_phones_staff_guard() بعد التراجع لا يطابق النسخة الحية المحفوظة';
  end if;
end; $do$;

-- ═══ الدوال المبدَّلة أسطرها — عكس التبديل + md5 ═══
select private.ft_swap_def('public.set_update_policy(jsonb)', null,
  array[$n$hint = 'bad_url';
    end if;
    if v_url is distinct from (v_cur ->> 'update_url') and coalesce(public.current_user_role(), '') <> 'owner'
       and (v_url is null or v_url !~* '^https://(apps\.apple\.com|play\.google\.com|testflight\.apple\.com)(/|$)') then
      raise exception 'رابط المتجر لغير المالك: App Store أو Google Play أو TestFlight فقط' using errcode = '42501', hint = 'store_url_only';
    end if;$n$],
  array[$o$hint = 'bad_url';
    end if;$o$], '493ec5f9ca5c14ad9fa5cb3941c62952');
select private.ft_swap_def('public.sms_login_attempts(integer)', null,
  array[$n$v_full := v_role = 'owner' or public.staff_allows('team.sms', 'edit');$n$],
  array[$o$v_full := v_role = 'owner';$o$], '5e6b11a182dc4cfe5de83c8a314e3091');
select private.ft_swap_def('public.finish_kwtsms_send(text,text,text,numeric,numeric,text)', null,
  array[$n$where p.status = 'active' and (p.role = 'owner' or private.staff_level(p.id, 'team.sms') = 'edit');$n$],
  array[$o$where p.role = 'owner' and p.status = 'active';$o$], 'e1750f4a4fcc433f768539be31a4eb6c');
select private.ft_swap_def('public.kwtsms_balance_check(numeric)', null,
  array[$n$where p.status = 'active' and (p.role = 'owner' or private.staff_level(p.id, 'team.sms') = 'edit');$n$],
  array[$o$where p.role = 'owner' and p.status = 'active';$o$], '66e3f31eb46f8f510242f2e9fae5b0cc');
select private.ft_swap_def('public.log_login_attempt(text,text)', null,
  array[$n$case when p.role = 'owner' or private.staff_level(p.id, 'team.sms') = 'edit' then substr(p_phone, 4)$n$,
        $n$where p.status = 'active' and (p.role = 'owner' or private.staff_level(p.id, 'team.sms') = 'edit');$n$],
  array[$o$case when p.role = 'owner' then substr(p_phone, 4)$o$,
        $o$where p.role = 'owner' and p.status = 'active';$o$], '953f6031691aa1c9e3394ca76dae9d5b');
select private.ft_swap_def('public.reserve_kwtsms_send(text,text,boolean,integer)', null,
  array[$n$from public.profiles p where p.status = 'active' and (p.role = 'owner' or private.staff_level(p.id, 'team.sms') = 'edit');$n$],
  array[$o$from public.profiles p where p.role = 'owner' and p.status = 'active';$o$], '8e36cf33f447b3596768aee036f12ff5');

-- ═══ عمودا الإخفاء يرجعان إلى profiles ببياناتهما (قبل المشغّل القديم، وإلا أبقى القيم القديمة الفارغة) ═══
alter table public.profiles add column if not exists hidden_by uuid, add column if not exists hidden_at timestamptz;
update public.profiles p
   set hidden_by = s.hidden_by, hidden_at = s.hidden_at
  from private.profile_hide_stamps s
 where s.profile_id = p.id;

drop trigger if exists trg_profiles_hidden_stamp on public.profiles;
create trigger trg_profiles_hidden_stamp
  before insert or update of is_hidden_from_tree, hidden_by, hidden_at on public.profiles
  for each row execute function public.profiles_hidden_stamp();

-- hidden_members_report كما في 20261130200000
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
  if coalesce(public.current_user_role(), '') not in ('owner', 'admin', 'monitor') then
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
         p.hidden_at, p.hidden_by, hb.full_name, false,
         rq.id, rq.full_name, req.asked_at
    from public.profiles p
    left join public.profiles hb on hb.id = p.hidden_by
    left join req on req.target = p.id::text
                 and (p.hidden_at is null or req.decided_at between p.hidden_at - interval '1 hour' and p.hidden_at + interval '1 hour')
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

do $do$ begin
  if md5(pg_get_functiondef('public.hidden_members_report()'::regprocedure)) <> '178282fd6e2a516d9dcc9eeeaca65e44' then
    raise exception 'public.hidden_members_report() بعد التراجع لا يطابق النسخة الحية المحفوظة';
  end if;
end; $do$;

do $do$ begin
  if md5(pg_get_functiondef('public.profiles_hidden_stamp()'::regprocedure)) <> 'e3d00bfc6d0c670a7042e4eb5d64e803' then
    raise exception 'public.profiles_hidden_stamp() بعد التراجع لا يطابق النسخة الحية المحفوظة';
  end if;
end; $do$;

drop table if exists private.profile_hide_stamps;

drop function private.ft_swap_def(regprocedure, text, text[], text[], text);

notify pgrst, 'reload schema';
