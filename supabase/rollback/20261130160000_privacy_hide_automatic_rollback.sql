-- تراجع 20261130160000_privacy_hide_automatic: «إخفاء بياناتي» يرجع طلباً معلّقاً تراجعه الإدارة (الدالة كما كانت)
create or replace function public.request_privacy_change(p_kind text, p_note text DEFAULT NULL::text)
 returns jsonb language plpgsql security definer set search_path to 'public'
as $function$
declare
  me uuid := coalesce(public.current_profile_id(), auth.uid());
  prev boolean;
  rid uuid;
  m_name text;
begin
  if me is null then raise exception 'not_authenticated' using hint = 'not_authenticated'; end if;
  if p_kind not in ('hide', 'delete', 'correct') then raise exception 'bad_kind' using hint = 'bad_payload'; end if;
  select coalesce(is_hidden_from_tree, false), full_name into prev, m_name from public.profiles where id = me;
  insert into public.admin_requests (member_id, requester_id, request_type, status, details, new_value)
  values (me, me, 'privacy_request', 'pending',
          jsonb_build_object('kind', p_kind, 'note', coalesce(p_note, ''), 'prev_hidden', prev)::text, p_kind)
  returning id into rid;
  if p_kind in ('hide', 'delete') then
    perform set_config('family.privacy_hold', 'on', true);
    update public.profiles set is_hidden_from_tree = true where id = me;
    perform set_config('family.privacy_hold', '', true);
  end if;
  insert into public.notifications (target_member_id, title, body, kind, created_by, request_id, request_type)
  values (null, 'طلب خصوصية',
          coalesce(m_name, '') || case p_kind when 'hide' then ' طلب إخفاء بياناته' when 'delete' then ' طلب حذف بياناته من الشجرة'
                                      else ' طلب تصحيح بياناته' end,
          'privacy_request', me, rid, 'privacy_request');
  return jsonb_build_object('ok', true, 'request_id', rid, 'hidden_now', p_kind in ('hide', 'delete'));
end $function$;
