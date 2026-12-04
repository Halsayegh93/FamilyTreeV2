-- Enable Saudi mobile OTP auditing alongside Kuwait; keep auth, permissions and masking unchanged.
-- No OTPs, credentials or message contents are stored by this migration.
begin;
DO $guard$
begin
  if md5(pg_get_functiondef('public.log_login_attempt(text, text)'::regprocedure)) <> 'e3bc1f81722c84520ad8b55b0a61377e' then raise exception 'SMS function changed: log_login_attempt'; end if;
  if md5(pg_get_functiondef('public.owner_sms_login_details(text, integer, bigint)'::regprocedure)) <> 'cc962d3666fb61bc3a486e9da75df638' then raise exception 'SMS function changed: owner_sms_login_details'; end if;
  if md5(pg_get_functiondef('public.owner_clear_number_messages(text)'::regprocedure)) <> 'dbf6aa11c20a370dfc17077a4ebd99c5' then raise exception 'SMS function changed: owner_clear_number_messages'; end if;
  if md5(pg_get_functiondef('public.sms_login_attempts(integer)'::regprocedure)) <> 'e8f8060fe0af362f1529e99a10907ac1' then raise exception 'SMS function changed: sms_login_attempts'; end if;
end;
$guard$;

alter table public.login_attempts drop constraint login_attempts_phone_check;
alter table public.login_attempts add constraint login_attempts_phone_check check (phone ~ '^(965[4569][0-9]{7}|9665[0-9]{8})$');

CREATE OR REPLACE FUNCTION public.log_login_attempt(p_phone text, p_outcome text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_keep    int;
  v_id      bigint;
  v_profile uuid;
  v_n       int;
  v_name    text;
begin
  if p_phone is null or p_phone !~ '^(965[4569][0-9]{7}|9665[0-9]{8})$'
     or p_outcome is null or p_outcome not in ('sent', 'failed', 'unknown', 'blocked', 'test') then
    raise exception 'Invalid login attempt' using errcode = '22023';
  end if;
  v_profile := public.login_attempt_profile_id(p_phone);
  insert into public.login_attempts (phone, profile_id, outcome)
  values (p_phone, v_profile, p_outcome)
  returning id into v_id;
  select a.login_attempts_retention_days into v_keep
    from public.app_settings a order by a.updated_at desc limit 1;
  delete from public.login_attempts
   where id in (select a.id from public.login_attempts a
                 where a.created_at < now() - make_interval(days => coalesce(v_keep, 30))
                 order by a.created_at limit 200);

  -- تنبيه «محاولات دخول مريبة» — بأفضل جهد: أي خطأ هنا يتراجع وحده ولا يصل للدالة الطرفية
  begin
    select count(*) into v_n from public.login_attempts a
     where a.phone = p_phone and a.created_at > now() - interval '60 minutes';
    -- القفل غير منتظِر: محاولة متزامنة لنفس الرقم تتركه لصاحبة القفل
    if v_n >= public.config_int('sms_suspicious_per_hour', 5) and pg_catalog.pg_try_advisory_xact_lock(20261020, pg_catalog.hashtext(p_phone)) then
      -- عبارة منفصلة بعد القفل (لقطة جديدة) ترى تنبيهاً التزم للتو
      if not exists (select 1 from public.login_attempts a
                      where a.phone = p_phone and a.alerted
                        and a.created_at > now() - interval '12 hours') then
        update public.login_attempts set alerted = true where id = v_id;
        select coalesce(nullif(btrim(p.full_name), ''), nullif(btrim(p.first_name), '')) into v_name
          from public.profiles p where p.id = v_profile;
        insert into public.notifications (target_member_id, title, body, kind, created_by, is_read)
        select p.id, 'محاولات دخول مريبة',
               coalesce(v_name, 'رقم غير مسجّل') || ' طلب رمز الدخول ' || v_n || ' مرات خلال ساعة — +' || left(p_phone, 3) || ' '
               || case when p.role = 'owner' or private.staff_level(p.id, 'team.sms') = 'edit' then substr(p_phone, 4)
                       else substr(p_phone, 4, 4) || '••' || right(p_phone, 2) end,
               'sms_suspicious', null, false
          from public.profiles p
         where p.status = 'active' and (p.role = 'owner' or private.staff_level(p.id, 'team.sms') = 'edit');
      end if;
    end if;
  exception when others then
    raise warning 'log_login_attempt: suspicious alert skipped (%)', sqlstate;
  end;
end;
$function$;

CREATE OR REPLACE FUNCTION public.owner_sms_login_details(p_phone text, p_days integer DEFAULT 7, p_before bigint DEFAULT NULL::bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_phone text := regexp_replace(coalesce(p_phone, ''), '^(\+|00)', '');
  v_keep int; v_days int; v_from timestamptz; v_before_at timestamptz;
  v_items jsonb; v_total int; v_remaining int; v_next bigint; v_member jsonb; v_views jsonb; v_view_count int;
  v_summary jsonb; v_active_code jsonb;
  v_peak int; v_threshold int;
begin
  if not public.staff_allows('team.sms', 'read') then
    raise exception 'غير مصرح' using errcode = '42501';
  end if;
  if v_phone !~ '^(965[4569][0-9]{7}|9665[0-9]{8})$' then
    raise exception 'Invalid phone' using errcode = '22023';
  end if;
  select coalesce(a.login_attempts_retention_days, 30) into v_keep
    from public.app_settings a order by a.updated_at desc limit 1;
  v_keep := coalesce(v_keep, 30);
  v_days := least(greatest(coalesce(p_days, 7), 1), v_keep);
  v_from := (((now() at time zone 'Asia/Kuwait')::date) - (v_days - 1))::timestamp at time zone 'Asia/Kuwait';
  if p_before is not null then
    select a.created_at into v_before_at from public.login_attempts a where a.id = p_before and a.phone = v_phone;
    if not found then raise exception 'Invalid cursor' using errcode = '22023'; end if;
  end if;

  select jsonb_build_object('id', p.id,
    'name', coalesce(nullif(btrim(p.full_name), ''), nullif(btrim(p.first_name), '')),
    'status', p.status)
    into v_member from public.profiles p where p.id = public.login_attempt_profile_id(v_phone);
  select count(*) into v_total from public.login_attempts a where a.phone = v_phone and a.created_at >= v_from;
  select coalesce(max(x.n), 0) into v_peak from (select count(*) n from public.login_attempts a
    where a.phone = v_phone and a.created_at >= v_from group by date_trunc('hour', a.created_at)) x;
  v_threshold := public.config_int('sms_suspicious_per_hour', 5);
  select jsonb_build_object('phone', '+' || left(v_phone, 3) || ' ' || substr(v_phone, 4), 'phone_e164', '+' || v_phone,
    'name', v_member ->> 'name', 'profile_id', v_member ->> 'id', 'member_status', v_member ->> 'status',
    'is_member', v_member is not null, 'attempts_in_window', count(*),
    'max_in_hour', v_peak, 'suspicious', v_peak >= v_threshold,
    'attempts_today', count(*) filter (where a.created_at >= (now() at time zone 'Asia/Kuwait')::date::timestamp at time zone 'Asia/Kuwait'),
    'sent', count(*) filter (where a.outcome = 'sent'), 'failed', count(*) filter (where a.outcome = 'failed'),
    'blocked', count(*) filter (where a.outcome = 'blocked'), 'unknown', count(*) filter (where a.outcome = 'unknown'),
    'test', count(*) filter (where a.outcome = 'test'), 'first_at', min(a.created_at), 'last_at', max(a.created_at),
    'last_outcome', (array_agg(a.outcome order by a.created_at desc, a.id desc))[1],
    'last_sign_in_at', (select max(u.last_sign_in_at) from auth.users u where u.phone = v_phone),
    'logged_in', coalesce((select max(u.last_sign_in_at) from auth.users u where u.phone = v_phone) >= min(a.created_at), false))
    into v_summary from public.login_attempts a where a.phone = v_phone and a.created_at >= v_from;
  select jsonb_build_object('sent_at', c.sent_at, 'expires_at', c.expires_at) into v_active_code
    from private.login_codes c where c.phone = v_phone and private.login_code_valid(c.phone, c.sent_at, c.expires_at);
  select count(*) into v_remaining from public.login_attempts a
   where a.phone = v_phone and a.created_at >= v_from
     and (p_before is null or (a.created_at, a.id) < (v_before_at, p_before));
  select coalesce(jsonb_agg(x.j order by x.created_at desc, x.id desc), '[]'::jsonb) into v_items
    from (select a.id, a.created_at, jsonb_build_object('id', a.id, 'recorded_at', a.created_at,
      'outcome', a.outcome, 'alerted', a.alerted, 'details', a.sms_details) j
      from public.login_attempts a where a.phone = v_phone and a.created_at >= v_from
        and (p_before is null or (a.created_at, a.id) < (v_before_at, p_before))
      order by a.created_at desc, a.id desc limit 50) x;
  if v_remaining > 50 then
    v_next := (v_items -> (jsonb_array_length(v_items) - 1) ->> 'id')::bigint;
  end if;

  select count(*) into v_view_count from private.login_code_views v where v.phone = v_phone and v.viewed_at >= v_from;
  select coalesce(jsonb_agg(x.j order by x.viewed_at desc, x.id desc), '[]'::jsonb) into v_views
    from (select v.id, v.viewed_at, jsonb_build_object('id', v.id, 'at', v.viewed_at, 'result', v.result,
      'by', coalesce(nullif(btrim(p.full_name), ''), nullif(btrim(p.first_name), ''))) j
      from private.login_code_views v left join public.profiles p on p.id = v.viewed_by
      where v.phone = v_phone and v.viewed_at >= v_from order by v.viewed_at desc, v.id desc limit 20) x;
  return jsonb_build_object('phone_e164', '+' || v_phone, 'days', v_days, 'from', v_from,
    'generated_at', now(), 'retention_days', v_keep, 'member', v_member,
    'last_sign_in_at', (select max(u.last_sign_in_at) from auth.users u where u.phone = v_phone),
    'summary', v_summary, 'active_code', v_active_code,
    'total', v_total, 'items', v_items, 'next_before', v_next, 'code_views', v_views, 'code_view_count', v_view_count);
end;
$function$;

CREATE OR REPLACE FUNCTION public.owner_clear_number_messages(p_phone text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_phone text := regexp_replace(coalesce(p_phone, ''), '^(\+|00)', '');
  v_attempts int; v_codes int;
begin
  if not public.staff_allows('team.sms', 'edit') then
    raise exception 'غير مصرح' using errcode = '42501';
  end if;
  if v_phone !~ '^(965[4569][0-9]{7}|9665[0-9]{8})$' then
    raise exception 'Invalid phone' using errcode = '22023';
  end if;
  delete from public.login_attempts where phone = v_phone;
  get diagnostics v_attempts = row_count;
  delete from private.login_code_history where phone = v_phone;
  get diagnostics v_codes = row_count;
  delete from private.login_codes where phone = v_phone;
  return jsonb_build_object('ok', true, 'cleared_attempts', v_attempts, 'cleared_codes', v_codes);
end;
$function$;

CREATE OR REPLACE FUNCTION public.sms_login_attempts(p_days integer DEFAULT 7)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_role   text := public.current_user_role();
  v_full   boolean;
  v_keep   int := coalesce((select a.login_attempts_retention_days from public.app_settings a
                             order by a.updated_at desc limit 1), 30);
  v_days   int := least(greatest(coalesce(p_days, 7), 1), v_keep);
  v_today  date := (now() at time zone 'Asia/Kuwait')::date;
  v_from   timestamptz;
  v_midnight timestamptz;
  v_items  jsonb;
  v_totals jsonb;
begin
  if not public.staff_allows('team.sms', 'read') then
    raise exception 'غير مصرح' using errcode = '42501';
  end if;
  v_full := v_role = 'owner' or public.staff_allows('team.sms', 'edit');
  v_midnight := v_today::timestamp at time zone 'Asia/Kuwait';
  v_from := (v_today - (v_days - 1))::timestamp at time zone 'Asia/Kuwait';

  with g as (
    select a.phone,
           count(*)                                              as attempts,
           count(*) filter (where a.created_at >= v_midnight)    as today,
           count(*) filter (where a.outcome = 'sent')            as sent,
           count(*) filter (where a.outcome = 'blocked')         as blocked,
           count(*) filter (where a.outcome = 'failed')          as failed,
           count(*) filter (where a.outcome = 'unknown')         as unknown,
           count(*) filter (where a.outcome = 'test')            as test,
           min(a.created_at)                                     as first_at,
           max(a.created_at)                                     as last_at,
           (array_agg(a.outcome order by a.created_at desc, a.id desc))[1] as last_outcome,
           (array_agg(a.profile_id order by a.created_at desc, a.id desc)
              filter (where a.profile_id is not null))[1]       as stored_profile
      from public.login_attempts a
     where a.created_at >= v_from
     group by a.phone
  ), h as (
    select x.phone, max(x.n) as max_in_hour
      from (select a.phone, count(*) as n
              from public.login_attempts a
             where a.created_at >= v_from
             group by a.phone, date_trunc('hour', a.created_at)) x
     group by x.phone
  ), r as (
    select g.*, h.max_in_hour, p.id as profile_id, p.full_name, p.first_name, p.status as member_status,
           (select max(u.last_sign_in_at) from auth.users u where u.phone = g.phone) as last_sign_in_at
      from g
      join h on h.phone = g.phone
      left join lateral (
        select pp.id, pp.full_name, pp.first_name, pp.status
          from public.profiles pp
         where pp.id = coalesce(public.login_attempt_profile_id(g.phone), g.stored_profile)
      ) p on true
  )
  select
    jsonb_build_object(
      'phones', count(*),
      'attempts', coalesce(sum(r.attempts), 0),
      'unknown_numbers', count(*) filter (where r.profile_id is null),
      'suspicious', count(*) filter (where r.max_in_hour >= public.config_int('sms_suspicious_per_hour', 5))),
    coalesce((select jsonb_agg(j order by t.last_at desc, t.phone)
                from (select r2.last_at, r2.phone, jsonb_build_object(
                        'phone', '+' || left(r2.phone, 3) || ' ' || case when v_full then substr(r2.phone, 4)
                                                 else substr(r2.phone, 4, 4) || '••' || right(r2.phone, 2) end,
                        'phone_e164', case when v_full then '+' || r2.phone end,
                        'profile_id', r2.profile_id,
                        'name', coalesce(nullif(btrim(r2.full_name), ''), nullif(btrim(r2.first_name), '')),
                        'is_member', r2.profile_id is not null,
                        'member_status', r2.member_status,
                        'attempts_today', r2.today,
                        'attempts_in_window', r2.attempts,
                        'sent', r2.sent,
                        'blocked', r2.blocked,
                        'failed', r2.failed,
                        'unknown', r2.unknown,
                        'test', r2.test,
                        'first_at', r2.first_at,
                        'last_at', r2.last_at,
                        'last_outcome', r2.last_outcome,
                        'logged_in', coalesce(r2.last_sign_in_at >= r2.first_at, false),
                        'last_sign_in_at', r2.last_sign_in_at,
                        'max_in_hour', r2.max_in_hour,
                        'suspicious', r2.max_in_hour >= public.config_int('sms_suspicious_per_hour', 5)) j
                        from r r2
                       order by r2.last_at desc, r2.phone
                       limit 200) t), '[]'::jsonb)
    into v_totals, v_items
    from r;

  return jsonb_build_object(
    'days', v_days,
    'masked', not v_full,
    'retention_days', v_keep,
    'generated_at', now(),
    'totals', v_totals,
    'items', v_items);
end;
$function$;

commit;
