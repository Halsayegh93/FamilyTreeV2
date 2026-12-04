-- Read-only per-item outcomes for the website's admin request audit.
begin;
-- Recognize the website SSR client without changing any client authentication headers.
CREATE OR REPLACE FUNCTION public.trg_admin_request_sent_info()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  src   jsonb;
  clean jsonb;
  e     jsonb;
  ic    text;
  ti    text;
  raw   text;
  h     jsonb;
  ci    text;
  plat  text;
  ver   text;
  bld   text;
  me    uuid;
  safe  constant text := '^[0-9A-Za-z][0-9A-Za-z._+-]{0,19}create or replace function public.admin_request_family_results(p_request_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path to ''
as $$
declare
  request_type text;
  result jsonb;
begin
  if public.current_profile_id() is null
     or not coalesce(public.is_approved_member(), false)
     or coalesce(public.current_user_role(), '') not in ('owner', 'admin', 'monitor', 'supervisor') then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  select r.request_type into request_type from public.admin_requests r where r.id = p_request_id;
  if not found or not coalesce(public.can_handle_admin_request(request_type), false) then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object(
    'item_key', i.item_key, 'item_type', i.item_type, 'decision', i.decision,
    'result_body', i.result_body, 'decided_by', i.decided_by, 'decided_at', i.decided_at)
    order by i.decided_at, i.item_key), '[]'::jsonb)
    into result from public.daughter_family_items i where i.request_id = p_request_id;
  return result;
end;
$$;
revoke all on function public.admin_request_family_results(uuid) from public, anon, authenticated;
grant execute on function public.admin_request_family_results(uuid) to authenticated;
commit;
;
begin
  if tg_op = 'UPDATE' then
    new.sent_from := old.sent_from;
    new.sent_via  := old.sent_via;
    if old.status is not distinct from 'pending' and new.status is distinct from 'pending' then
      if new.replied_at is null then
        new.replied_at := now();
      end if;
      if new.replied_by is null then
        me := public.current_profile_id();
        if me is not null and exists (select 1 from public.profiles p where p.id = me) then
          new.replied_by := me;
        end if;
      end if;
    end if;
    return new;
  end if;
  src := new.sent_from;
  new.sent_from := null;
  begin
    if jsonb_typeof(src) = 'array' and jsonb_array_length(src) between 1 and 5 then
      clean := '[]'::jsonb;
      for e in select value from jsonb_array_elements(src) loop
        if jsonb_typeof(e) is distinct from 'object'
           or jsonb_typeof(e -> 'icon') is distinct from 'string'
           or jsonb_typeof(e -> 'title') is distinct from 'string' then
          clean := null;
          exit;
        end if;
        ic := btrim(e ->> 'icon');
        ti := btrim(regexp_replace(e ->> 'title', '\s+', ' ', 'g'));
        if ti = '' or char_length(ti) > 120 or char_length(ic) > 40 or ic !~ '^[A-Za-z0-9._-]*create or replace function public.admin_request_family_results(p_request_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path to ''
as $$
declare
  request_type text;
  result jsonb;
begin
  if public.current_profile_id() is null
     or not coalesce(public.is_approved_member(), false)
     or coalesce(public.current_user_role(), '') not in ('owner', 'admin', 'monitor', 'supervisor') then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  select r.request_type into request_type from public.admin_requests r where r.id = p_request_id;
  if not found or not coalesce(public.can_handle_admin_request(request_type), false) then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object(
    'item_key', i.item_key, 'item_type', i.item_type, 'decision', i.decision,
    'result_body', i.result_body, 'decided_by', i.decided_by, 'decided_at', i.decided_at)
    order by i.decided_at, i.item_key), '[]'::jsonb)
    into result from public.daughter_family_items i where i.request_id = p_request_id;
  return result;
end;
$$;
revoke all on function public.admin_request_family_results(uuid) from public, anon, authenticated;
grant execute on function public.admin_request_family_results(uuid) to authenticated;
commit;
 then
          clean := null;
          exit;
        end if;
        clean := clean || jsonb_build_array(jsonb_build_object('icon', ic, 'title', ti));
      end loop;
      new.sent_from := clean;
    end if;
  exception when others then
    new.sent_from := null;
  end;
  begin
    raw := nullif(btrim(coalesce(current_setting('request.headers', true), '')), '');
    if raw is not null then
      begin
        h := raw::jsonb;
      exception when others then
        h := null;
      end;
    end if;
    if h is null or jsonb_typeof(h) is distinct from 'object' then
      new.sent_via := jsonb_build_object('platform', 'server', 'at', now());
    else
      ci   := nullif(left(regexp_replace(coalesce(h ->> 'x-client-info', ''), '[^ -~]', '', 'g'), 60), '');
      plat := lower(btrim(coalesce(h ->> 'x-app-platform', '')));
      if plat not in ('ios', 'android', 'web') then
        plat := case
          when lower(coalesce(ci, '')) like 'supabase-swift%' then 'ios'
          when lower(coalesce(ci, '')) like 'supabase-dart%'
            or lower(coalesce(ci, '')) like 'supabase-flutter%' then 'android'
          when lower(coalesce(ci, '')) like 'supabase-js%'
            or lower(coalesce(ci, '')) like 'supabase-ssr%' then 'web'
          else 'unknown' end;
      end if;
      if coalesce(auth.role(), '') = 'service_role' then
        plat := 'server';
      end if;
      ver := btrim(coalesce(h ->> 'x-app-version', ''));
      bld := btrim(coalesce(h ->> 'x-app-build', ''));
      new.sent_via := jsonb_strip_nulls(jsonb_build_object(
        'platform',    plat,
        'app_version', case when ver ~ safe then ver end,
        'app_build',   case when bld ~ safe then bld end,
        'client',      ci,
        'at',          now()));
    end if;
  exception when others then
    new.sent_via := jsonb_build_object('platform', 'unknown', 'at', now());
  end;
  return new;
end;
$function$
;
create or replace function public.admin_request_family_results(p_request_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path to ''
as $$
declare
  request_type text;
  result jsonb;
begin
  if public.current_profile_id() is null
     or not coalesce(public.is_approved_member(), false)
     or coalesce(public.current_user_role(), '') not in ('owner', 'admin', 'monitor', 'supervisor') then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  select r.request_type into request_type from public.admin_requests r where r.id = p_request_id;
  if not found or not coalesce(public.can_handle_admin_request(request_type), false) then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object(
    'item_key', i.item_key, 'item_type', i.item_type, 'decision', i.decision,
    'result_body', i.result_body, 'decided_by', i.decided_by, 'decided_at', i.decided_at)
    order by i.decided_at, i.item_key), '[]'::jsonb)
    into result from public.daughter_family_items i where i.request_id = p_request_id;
  return result;
end;
$$;
revoke all on function public.admin_request_family_results(uuid) from public, anon, authenticated;
grant execute on function public.admin_request_family_results(uuid) to authenticated;
commit;
