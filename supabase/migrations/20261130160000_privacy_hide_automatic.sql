-- مطبَّق على الحي ٢٠٢٦-١١-٣٠ بموافقة المالك («تنفيذه تلقائي» → «الإخفاء بس تلقائي»)
-- «إخفاء بياناتي» يُنفَّذ فوراً بلا مراجعة: الطلب يُسجَّل «مقبول» تلقائياً، وصاحبه يُبلَّغ، والإدارة يصلها إشعار للعلم فقط.
-- «حذف بياناتي من الشجرة» و«تصحيح بياناتي» كما هما: الإدارة تراجعهما من الإشعار.
-- التراجع: supabase/rollback/20261130160000_privacy_hide_automatic_rollback.sql (يعيد الدالة كما كانت حرفياً)

create or replace function public.request_privacy_change(p_kind text, p_note text DEFAULT NULL::text)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  me uuid := coalesce(public.current_profile_id(), auth.uid());
  prev boolean;
  rid uuid;
  m_name text;
  auto boolean := p_kind = 'hide';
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
  if auto then
    -- الإخفاء تلقائي (20261130160000): يُقفل الطلب «مقبول» ويُبلَّغ صاحبه
    update public.admin_requests
       set status = 'approved', admin_reply = 'تلقائي', replied_at = now()
     where id = rid;
    insert into public.notifications (target_member_id, title, body, kind, created_by)
    values (me, 'طلب الخصوصية', 'تم إخفاء بياناتك من الشجرة', 'request_approved', me);
  end if;
  insert into public.notifications (target_member_id, title, body, kind, created_by, request_id, request_type)
  values (null, 'طلب خصوصية',
          coalesce(m_name, '') || case p_kind when 'hide' then ' أخفى بياناته من الشجرة (تلقائياً)'
                                              when 'delete' then ' طلب حذف بياناته من الشجرة'
                                              else ' طلب تصحيح بياناته' end,
          'privacy_request', me, rid, 'privacy_request');
  return jsonb_build_object('ok', true, 'request_id', rid, 'hidden_now', p_kind in ('hide', 'delete'), 'automatic', auto);
end $function$;
