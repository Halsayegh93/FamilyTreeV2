-- التراجع عن 20261129210000_phone_transfer_log: الحارس كما كان، وحذف جدول الأثر
CREATE OR REPLACE FUNCTION public.trg_profiles_free_conflicting_phone()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_conflicting_id uuid;
  v_auth_phone text;
  caller_role text := coalesce(public.current_user_role(), 'anonymous');
begin
  if new.phone_number is null or trim(new.phone_number) = '' then
    return new;
  end if;

  select id into v_conflicting_id
  from public.profiles
  where phone_number = new.phone_number and id <> new.id
  limit 1;

  if v_conflicting_id is null then
    return new;
  end if;

  if exists (
       select 1 from public.profiles h
       where h.id = v_conflicting_id
         and h.role in ('owner', 'admin', 'monitor', 'supervisor')
     )
     or exists (select 1 from auth.users u where u.id = v_conflicting_id)
     or exists (
       select 1 from auth.users u
       where coalesce(u.raw_app_meta_data->>'profile_id', '') = v_conflicting_id::text
     ) then
    raise exception 'phone_in_use' using errcode = '23505',
      hint = 'هذا الرقم مسجّل لعضو آخر';
  end if;

  if not (
       auth.role() = 'service_role'
    or auth.uid() is null
    or caller_role in ('owner', 'admin', 'monitor')
  ) then
    select regexp_replace(coalesce(phone, ''), '[^0-9]', '', 'g') into v_auth_phone
    from auth.users where id = auth.uid();
    if new.id <> auth.uid()
       or v_auth_phone = ''
       or regexp_replace(new.phone_number, '[^0-9]', '', 'g') <> v_auth_phone then
      raise exception 'phone_in_use' using errcode = '23505',
        hint = 'هذا الرقم مسجّل لعضو آخر';
    end if;
  end if;

  update public.profiles set phone_number = null where id = v_conflicting_id;
  return new;
end;
$function$;
drop table if exists public.profile_phone_transfers;
