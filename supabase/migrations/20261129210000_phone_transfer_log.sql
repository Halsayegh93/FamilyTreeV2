-- مطبَّق على الحي ٢٠٢٦-١١-٢٩ بعد تجربة
-- موافقة المالك ٢٠٢٦-١١-٢٩ («نعم»): حين يسجّل متقدّم برقم عضو في الشجرة بلا حساب، الحارس
-- trg_profiles_free_conflicting_phone ينقل الرقم إليه ويفرّغه من العضو — فيضيع أثر «رقمه مطابق لعضو» قبل
-- مراجعة الطلب، ويُضاف عضو مكرر. الآن يُسجَّل النقل في profile_phone_transfers (من · إلى · الاسم وقتها)،
-- يقرؤه المالك والمدير والمراقب، و«الوارد» في التطبيقين يعرض «رقمه كان مسجّلاً لـ فلان».
create table if not exists public.profile_phone_transfers (
  id bigserial primary key,
  from_profile_id uuid not null,
  from_full_name text,
  to_profile_id uuid not null,
  created_at timestamptz not null default now()
);
create index if not exists profile_phone_transfers_to_idx on public.profile_phone_transfers (to_profile_id);
alter table public.profile_phone_transfers enable row level security;
revoke all on public.profile_phone_transfers from anon;
revoke insert, update, delete on public.profile_phone_transfers from authenticated;
grant select on public.profile_phone_transfers to authenticated;
drop policy if exists profile_phone_transfers_tree_staff on public.profile_phone_transfers;
create policy profile_phone_transfers_tree_staff on public.profile_phone_transfers
  for select to authenticated
  using ((select public.current_user_role()) in ('owner', 'admin', 'monitor'));
comment on table public.profile_phone_transfers is
  'نقل رقم من عضو شجرة بلا حساب إلى متقدّم (trg_profiles_free_conflicting_phone) — للوارد: «رقمه كان مسجّلاً لـ فلان». بلا الرقم نفسه.';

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

  -- أثر النقل قبل التفريغ (٢٠٢٦-١١-٢٩)
  insert into public.profile_phone_transfers (from_profile_id, from_full_name, to_profile_id)
  select v_conflicting_id, p.full_name, new.id from public.profiles p where p.id = v_conflicting_id;

  update public.profiles set phone_number = null where id = v_conflicting_id;
  return new;
end;
$function$;
