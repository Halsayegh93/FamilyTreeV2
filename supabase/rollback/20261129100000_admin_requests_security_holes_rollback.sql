-- تراجع 20261129100000_admin_requests_security_holes — يعيد نصّي الحارس و decide_admin_request كما كانا حرفياً
-- (md5(prosrc) قبل الترحيل: الحارس 42065e0e8fba827c8bc6c2cf4ce2504e، القرار 53d10b7e0a86165ab4074c56d36b6834)،
-- ويعيد سياسة القراءة كما كانت، ويحذف الدوال الجديدة.

do $mig$
declare d text := pg_get_functiondef('public.guard_admin_request_insert()'::regprocedure); n text;
begin
  n := replace(d, $x$
    if restricted and tgt is not null and tgt::uuid <> new.member_id then
      raise exception 'لا يمكن إرسال طلب عن غيرك قبل استكمال التسجيل'
        using errcode = '42501', hint = 'restricted_not_self';
    end if;
    -- طلب شجرة النساء المنظّم (20261129100000): العقدة مربوطة بمرساة الطلب، ولا تعديل لعقدة صاحب حساب
    -- دخول أو أحد الإدارة إلا لصاحبها، والمقيّد عقدته فقط
    if d ? 'women' then
      w_prob := private.women_request_problem(d->'women', new.member_id, array[new.requester_id, me, my_profile]);
      if w_prob is not null then
        raise exception 'بيانات شجرة النساء في الطلب لا تطابق صاحبه' using errcode = '42501', hint = w_prob;
      end if;
      if (d->'women'->>'kind') in ('edit_name', 'edit_birth', 'deceased', 'delete', 'set_mother')
         and private.women_node_rank((d->'women'->>'nodeId')::uuid, array[new.requester_id, me, my_profile]) > 0 then
        raise exception 'لا يمكن طلب تعديل بيانات صاحب حساب أو أحد الإدارة — يعدّلها صاحبها أو الإدارة'
          using errcode = '42501', hint = 'protected_target';
      end if;
      if restricted and not private.women_node_is_self((d->'women'->>'nodeId')::uuid, array[new.requester_id, me, my_profile]) then
        raise exception 'لا يمكن إرسال طلب عن غيرك قبل استكمال التسجيل'
          using errcode = '42501', hint = 'restricted_not_self';
      end if;
    end if;$x$, '');
  if n = d then raise exception 'guard_admin_request_insert: نص المستهدف المرقّع غير موجود'; end if;
  d := n;
  n := replace(d, $x$
  -- «لم يستكمل التسجيل» و«مقيّد»: الطلب عن نفسه فقط (20261129100000)
  restricted := coalesce(public.my_member_category(), '') in ('incomplete', 'limited');
  if restricted and new.member_id is distinct from new.requester_id then
    raise exception 'لا يمكن إرسال طلب عن غيرك قبل استكمال التسجيل'
      using errcode = '42501', hint = 'restricted_not_self';
  end if;$x$, '');
  if n = d then raise exception 'guard_admin_request_insert: نص «عن نفسه» المرقّع غير موجود'; end if;
  d := n;
  n := replace(d, $x$  restricted  boolean := false;   -- «لم يستكمل»/«مقيّد» (20261129100000)
  w_prob      text;
$x$, '');
  if n = d then raise exception 'guard_admin_request_insert: نص التعريفات المرقّع غير موجود'; end if;
  execute n;
end $mig$;

do $mig$
declare d text := pg_get_functiondef('public.decide_admin_request(uuid,text,text,jsonb)'::regprocedure); n text;
begin
  n := replace(d, $x$
    -- لا تنفيذ على المالك أو الإدارة أو صاحب حساب دخول إلا بقرار المالك/المدير (20261129100000)
    if found and decision = 'approve' and r.status = 'pending' then
      perform private.assert_admin_request_decider(r.id, my_role);
    end if;$x$, '');
  if n = d then raise exception 'decide_admin_request: نص الفحص المرقّع غير موجود'; end if;
  execute n;
end $mig$;

drop policy if exists admin_requests_select_moderator_or_owner on public.admin_requests;
create policy admin_requests_select_moderator_or_owner on public.admin_requests
  for select
  using (
    (requester_id = (select auth.uid()))
    or (member_id = (select auth.uid()))
    or (current_user_role() = any (array['admin'::text, 'owner'::text]))
    or ((current_user_role() = any (array['supervisor'::text, 'monitor'::text]))
        and (request_type is distinct from 'contact_message'::text))
  );

drop function if exists public.admin_requests_masked();
drop function if exists public.admin_request_needs_mask(text, text, text, jsonb);
drop function if exists public.admin_request_mask_new_value(text, text);
drop function if exists public.admin_request_mask_details(text, text);
drop function if exists public.admin_request_mask_json(jsonb);
drop function if exists public.admin_request_mask_text(text);
drop function if exists private.assert_admin_request_decider(uuid, text);
drop function if exists private.women_request_problem(jsonb, uuid, uuid[]);
drop function if exists private.women_node_is_self(uuid, uuid[]);
drop function if exists private.women_node_rank(uuid, uuid[]);
drop function if exists private.admin_request_target_rank(uuid, uuid[]);
