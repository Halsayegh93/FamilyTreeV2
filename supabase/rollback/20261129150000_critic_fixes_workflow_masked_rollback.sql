-- تراجع 20261129150000_critic_fixes_workflow_masked — يعيد تعريفات 20261129130000 حرفياً ويحذف الدالة الجديدة

drop function if exists public.admin_requests_masked_page(uuid[], text[], text[], uuid[], uuid[], integer, integer);

create or replace function private.trg_profiles_activation_workflow_guard()
returns trigger language plpgsql security definer set search_path to '' as $f$
begin
  -- الطلب من التطبيقات (جلسة مستخدم)؛ الدالة SECURITY DEFINER فـ current_user هنا مالكها
  if coalesce(auth.role(), '') <> 'authenticated' or not public.approvals_workflow_on() then
    return new;
  end if;
  if not ((coalesce(old.role, '') = 'pending' and coalesce(new.role, '') <> 'pending')
          or (coalesce(old.status, '') = 'pending' and coalesce(new.status, '') = 'active')) then
    return new;
  end if;
  if coalesce(public.current_user_role(), '') in ('owner', 'admin') then
    return new;
  end if;
  if not exists (select 1 from public.admin_requests r
                  where r.member_id = new.id and r.request_type in ('join_request', 'link_request')
                    and r.status = 'approved')
     or exists (select 1 from public.admin_requests r
                 where r.member_id = new.id and r.request_type in ('join_request', 'link_request')
                   and r.status = 'pending') then
    raise exception 'الطلب يحتاج اعتماد المدير قبل التنفيذ' using errcode = 'P0001', hint = 'approval_needs_manager';
  end if;
  return new;
end;
$f$;
revoke all on function private.trg_profiles_activation_workflow_guard() from public, anon, authenticated;

create or replace function public.trg_notifications_member_text()
returns trigger language plpgsql set search_path to '' as $f$
declare
  me     uuid := public.current_profile_id();
  sender text;
begin
  if current_user <> 'authenticated'
     or coalesce(public.current_user_role(), '') in ('owner', 'admin', 'monitor', 'supervisor')
     or new.target_member_id is null
     or new.target_member_id = any (array[auth.uid(), me]) then
    return new;
  end if;
  if coalesce(new.kind, '') not in ('news_like', 'news_comment') then
    raise exception 'لا يمكن إرسال هذا الإشعار' using errcode = '42501', hint = 'notification_kind_not_allowed';
  end if;
  select coalesce(nullif(btrim(p.first_name), ''), split_part(btrim(coalesce(p.full_name, '')), ' ', 1), '')
    into sender from public.profiles p where p.id = me;
  sender := coalesce(nullif(sender, ''), 'عضو');
  if new.kind = 'news_like' then
    new.title := 'إعجاب جديد';
    new.body  := sender || ' أعجب بخبرك';
  else
    new.title := 'تعليق جديد';
    new.body  := sender || ' علّق على خبرك';
  end if;
  new.created_by := me;
  return new;
end;
$f$;
revoke all on function public.trg_notifications_member_text() from public, anon, authenticated;
