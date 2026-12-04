-- مطبَّق على الحي 2026-11-29 بعد تجربة (begin…raise exception 'TRIAL' بجلسات حقيقية: عضو، «لم يستكمل»، «مقيّد»،
-- مالك، مالك ثانٍ، مدير، ومراقب ومشرف بدور مؤقت داخل التجربة)
-- سدّ أربع ثغرات في طلبات المراجعة (موافقة المالك ٢٠٢٦-١١-٢٩):
--  ١) طلب شجرة النساء (`details.women.nodeId`) كان يُنفَّذ على أي عقدة: الحارس يربط العقدة بمرساة الطلب
--     (العقدة نفسها أو أبوها أو زوجها أو مقدّم الطلب — كما يرسلها الآيفون والأندرويد)، ويرفض تعديل عقدة صاحب
--     حساب دخول أو أحد الإدارة إلا لصاحبها، والتنفيذ يعيد الفحص.
--  ٢) الموافقة لا تنفّذ طلباً مستهدفه المالك إلا بقرار المالك، ولا مستهدفه أحد الإدارة أو صاحب حساب دخول (غير
--     مقدّم الطلب نفسه) إلا بقرار المالك أو المدير — `hint = protected_target`. الرفض كما هو.
--  ٣) القراءة: المراقب والمشرف يقرآن من الجدول أنواع مجالهما فقط (`can_handle_admin_request`) وبلا الطلبات التي فيها
--     رقم أو ميلاد؛ وطريق القراءة الكامل لهما `admin_requests_masked()` (الرقم والميلاد محجوبان). المالك والمدير
--     وصاحب الطلب كما هم.
--  ٤) «لم يستكمل التسجيل» و«مقيّد» (`my_member_category`) لا يرسلان طلباً إلا عن أنفسهم.
-- التراجع: supabase/rollback/20261129100000_admin_requests_security_holes_rollback.sql

-- ─── أدوات مشتركة ───
-- رتبة المستهدف: ٣ مالك · ٢ أحد الإدارة · ١ صاحب حساب دخول ليس من p_self · ٠ غير محمي
create or replace function private.admin_request_target_rank(p_target uuid, p_self uuid[])
returns integer language sql stable security definer set search_path to '' as $f$
  select case
    when p_target is null then 0
    when exists (select 1 from public.profiles p where p.id = p_target and p.role = 'owner') then 3
    when exists (select 1 from public.profiles p where p.id = p_target and p.role in ('admin', 'monitor', 'supervisor')) then 2
    when not (p_target = any (coalesce(p_self, '{}'::uuid[]))) and public.profile_has_login(p_target) then 1
    else 0
  end;
$f$;

-- رتبة عقدة شجرة النساء = الأعلى بين العقدة نفسها (قد تكون بمعرّف ملف) والحساب المربوط بها
create or replace function private.women_node_rank(p_node uuid, p_self uuid[])
returns integer language sql stable security definer set search_path to '' as $f$
  select greatest(private.admin_request_target_rank(p_node, p_self),
                  coalesce((select private.admin_request_target_rank(w.linked_user_id, p_self)
                              from public.women_members w where w.id = p_node), 0));
$f$;

-- العقدة لصاحب الطلب نفسه؟
create or replace function private.women_node_is_self(p_node uuid, p_self uuid[])
returns boolean language sql stable security definer set search_path to '' as $f$
  select p_node = any (coalesce(p_self, '{}'::uuid[]))
      or exists (select 1 from public.women_members w
                  where w.id = p_node and w.linked_user_id = any (coalesce(p_self, '{}'::uuid[])));
$f$;

-- حمولة شجرة النساء: null = سليمة، وإلا رمز المشكلة
create or replace function private.women_request_problem(p_w jsonb, p_member uuid, p_self uuid[])
returns text language plpgsql stable security definer set search_path to '' as $f$
declare
  uuid_re constant text := '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$';
  node    record;
begin
  if p_w is null or jsonb_typeof(p_w) <> 'object'
     or coalesce(p_w->>'kind', '') not in ('child', 'sister', 'edit_name', 'edit_birth', 'deceased', 'delete', 'set_mother')
     or coalesce(p_w->>'nodeId', '') !~ uuid_re then
    return 'women_invalid';
  end if;
  select w.id, w.parent_id, w.husband_id into node from public.women_members w where w.id = (p_w->>'nodeId')::uuid;
  if not found then
    return 'women_node_not_found';
  end if;
  -- مرساة الطلب (member_id) كما يختارها التطبيقان: العقدة، أبوها، زوجها، وإلا مقدّم الطلب
  if p_member is null or not (p_member = node.id or p_member = node.parent_id or p_member = node.husband_id
                              or p_member = any (coalesce(p_self, '{}'::uuid[]))) then
    return 'women_anchor_mismatch';
  end if;
  return null;
end;
$f$;

revoke all on function private.admin_request_target_rank(uuid, uuid[]) from public, anon, authenticated;
revoke all on function private.women_node_rank(uuid, uuid[]) from public, anon, authenticated;
revoke all on function private.women_node_is_self(uuid, uuid[]) from public, anon, authenticated;
revoke all on function private.women_request_problem(jsonb, uuid, uuid[]) from public, anon, authenticated;

-- ─── ١ + ٤) حارس الإدراج ───
do $mig$
declare d text := pg_get_functiondef('public.guard_admin_request_insert()'::regprocedure); n text;
begin
  n := replace(d, $x$  uuid_re     constant text :=$x$,
$x$  restricted  boolean := false;   -- «لم يستكمل»/«مقيّد» (20261129100000)
  w_prob      text;
  uuid_re     constant text :=$x$);
  if n = d then raise exception 'guard_admin_request_insert: نص التعريفات المتوقع غير موجود'; end if;
  d := n;
  n := replace(d, $x$  if new.request_type <> 'tree_edit' and new.member_id <> new.requester_id then
    raise exception 'admin_request_not_about_self' using errcode = '42501';
  end if;$x$,
$x$  if new.request_type <> 'tree_edit' and new.member_id <> new.requester_id then
    raise exception 'admin_request_not_about_self' using errcode = '42501';
  end if;
  -- «لم يستكمل التسجيل» و«مقيّد»: الطلب عن نفسه فقط (20261129100000)
  restricted := coalesce(public.my_member_category(), '') in ('incomplete', 'limited');
  if restricted and new.member_id is distinct from new.requester_id then
    raise exception 'لا يمكن إرسال طلب عن غيرك قبل استكمال التسجيل'
      using errcode = '42501', hint = 'restricted_not_self';
  end if;$x$);
  if n = d then raise exception 'guard_admin_request_insert: نص «عن نفسه» المتوقع غير موجود'; end if;
  d := n;
  n := replace(d, $x$      raise exception 'admin_request_tree_edit_target_mismatch' using errcode = '42501';
    end if;$x$,
$x$      raise exception 'admin_request_tree_edit_target_mismatch' using errcode = '42501';
    end if;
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
    end if;$x$);
  if n = d then raise exception 'guard_admin_request_insert: نص المستهدف المتوقع غير موجود'; end if;
  execute n;
end $mig$;

-- ─── ١ + ٢) فحص صاحب القرار قبل التنفيذ ───
create or replace function private.assert_admin_request_decider(p_request_id uuid, p_role text)
returns void language plpgsql security definer set search_path to '' as $f$
declare
  uuid_re constant text := '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$';
  r       public.admin_requests%rowtype;
  d       jsonb;
  act     text;
  t       uuid;
  rk      integer := 0;
  prob    text;
begin
  select * into r from public.admin_requests where id = p_request_id for update;
  if not found then
    return;
  end if;
  if r.request_type = 'tree_edit' then
    begin
      d := r.details::jsonb;
    exception when others then
      d := null;
    end;
    if d is not null and jsonb_typeof(d) = 'object' then
      if jsonb_typeof(d->'women') = 'object' then
        prob := private.women_request_problem(d->'women', r.member_id, array[r.requester_id]);
        if prob = 'women_anchor_mismatch' then
          raise exception 'بيانات شجرة النساء في الطلب لا تطابق صاحبه — لا يُنفَّذ'
            using errcode = '22023', hint = 'bad_payload', detail = 'women.nodeId';
        end if;
        if prob is null then
          rk := private.women_node_rank((d->'women'->>'nodeId')::uuid, array[r.requester_id]);
        end if;
      else
        act := case d->>'action' when 'إضافة' then 'add' when 'تعديل اسم' then 'edit_name' when 'حذف' then 'delete'
               else d->>'action' end;
        if act = 'add' then
          if coalesce(d->>'parentMemberId', '') ~ uuid_re then t := (d->>'parentMemberId')::uuid; end if;
        elsif coalesce(d->>'targetMemberId', '') ~ uuid_re then
          t := (d->>'targetMemberId')::uuid;
        end if;
        rk := private.admin_request_target_rank(t, array[r.requester_id]);
      end if;
    end if;
  elsif r.request_type in ('deceased_report', 'name_change', 'family_change', 'phone_change', 'photo_suggestion') then
    rk := private.admin_request_target_rank(r.member_id, array[r.requester_id]);
  end if;
  if rk = 3 and coalesce(p_role, '') <> 'owner' then
    raise exception 'هذا الطلب يخصّ المالك — القرار فيه للمالك فقط'
      using errcode = '42501', hint = 'protected_target';
  elsif rk in (1, 2) and coalesce(p_role, '') not in ('owner', 'admin') then
    raise exception 'هذا الطلب يخصّ أحد الإدارة أو عضواً له حساب دخول — القرار فيه للمالك أو المدير'
      using errcode = '42501', hint = 'protected_target';
  end if;
end;
$f$;
revoke all on function private.assert_admin_request_decider(uuid, text) from public, anon, authenticated;

do $mig$
declare d text := pg_get_functiondef('public.decide_admin_request(uuid,text,text,jsonb)'::regprocedure); n text;
begin
  n := replace(d, $x$  if not found or r.request_type not in ('relative_add', 'relative_remove') then
    return private.decide_admin_request_core(p_request_id, p_decision, p_reason, p_overrides);
  end if;$x$,
$x$  if not found or r.request_type not in ('relative_add', 'relative_remove') then
    -- لا تنفيذ على المالك أو الإدارة أو صاحب حساب دخول إلا بقرار المالك/المدير (20261129100000)
    if found and decision = 'approve' and r.status = 'pending' then
      perform private.assert_admin_request_decider(r.id, my_role);
    end if;
    return private.decide_admin_request_core(p_request_id, p_decision, p_reason, p_overrides);
  end if;$x$);
  if n = d then raise exception 'decide_admin_request: نص التحويل للنواة المتوقع غير موجود'; end if;
  execute n;
end $mig$;

-- ─── ٣) حجب الرقم والميلاد عن غير المالك والمدير ───
create or replace function public.admin_request_mask_text(p text)
returns text language sql immutable set search_path to '' as $f$
  select case when p is null then null else
    regexp_replace(
      regexp_replace(
        regexp_replace(p, '[0-9٠-٩]{4}[-/.][0-9٠-٩]{1,2}[-/.][0-9٠-٩]{1,2}', '••••', 'g'),
        '[0-9٠-٩]{1,2}[-/.][0-9٠-٩]{1,2}[-/.][0-9٠-٩]{4}', '••••', 'g'),
      '\+?[0-9٠-٩](?:[0-9٠-٩ ]|-(?=[0-9٠-٩])){5,}[0-9٠-٩]', '••••', 'g')
  end;
$f$;

create or replace function public.admin_request_mask_json(p jsonb)
returns jsonb language plpgsql immutable set search_path to '' as $f$
declare
  k   text;
  out jsonb;
begin
  if p is null or jsonb_typeof(p) <> 'object' then
    return p;
  end if;
  out := p - array['newPhone', 'newBirthDate', 'phone', 'phone_number', 'phoneNumber', 'phone_e164',
                   'birth', 'birth_date', 'birthDate', 'p_birth', 'p_birth_date', 'p_phone'];
  -- «تعديل ميلاد/رقم» قد يحمل القيمة في newName (احتياط الآيفون القديم)
  if coalesce(p->>'action', '') in ('edit_phone', 'edit_birth') then
    out := out - 'newName';
  end if;
  foreach k in array array['notes', 'note', 'summary', 'text'] loop
    if jsonb_typeof(out->k) = 'string' then
      out := jsonb_set(out, array[k], to_jsonb(public.admin_request_mask_text(out->>k)));
    end if;
  end loop;
  foreach k in array array['women', 'args'] loop
    if jsonb_typeof(out->k) = 'object' then
      out := jsonb_set(out, array[k], public.admin_request_mask_json(out->k));
    end if;
  end loop;
  return out;
end;
$f$;

create or replace function public.admin_request_mask_details(p_type text, p_details text)
returns text language plpgsql immutable set search_path to '' as $f$
declare
  d jsonb;
  m jsonb;
begin
  if p_details is null then
    return null;
  end if;
  begin
    d := p_details::jsonb;
  exception when others then
    d := null;
  end;
  if d is not null and jsonb_typeof(d) = 'object' then
    m := public.admin_request_mask_json(d);
    return case when m = d then p_details else m::text end;
  end if;
  -- نص عادي: الأرقام لطلب تغيير الرقم فقط (طلبات الانضمام فيها معرّفات)، والتواريخ دائماً
  if coalesce(p_type, '') = 'phone_change' then
    return public.admin_request_mask_text(p_details);
  end if;
  return regexp_replace(
           regexp_replace(p_details, '[0-9٠-٩]{4}[-/.][0-9٠-٩]{1,2}[-/.][0-9٠-٩]{1,2}', '••••', 'g'),
           '[0-9٠-٩]{1,2}[-/.][0-9٠-٩]{1,2}[-/.][0-9٠-٩]{4}', '••••', 'g');
end;
$f$;

create or replace function public.admin_request_mask_new_value(p_type text, p_new text)
returns text language sql immutable set search_path to '' as $f$
  select case when coalesce(p_type, '') = 'phone_change' then null else p_new end;
$f$;

-- فيه ما يُحجب؟ (يقرؤه شرط القراءة: المراقب والمشرف لا يقرآن هذه الصفوف من الجدول مباشرة)
create or replace function public.admin_request_needs_mask(p_type text, p_new text, p_details text, p_info jsonb)
returns boolean language sql immutable set search_path to '' as $f$
  select p_new is distinct from public.admin_request_mask_new_value(p_type, p_new)
      or p_details is distinct from public.admin_request_mask_details(p_type, p_details)
      or p_info is distinct from public.admin_request_mask_json(p_info);
$f$;

-- طريق القراءة المحجوب: نفس صفوف الجدول وأعمدته (يُضمَّن members_masked!member_id كالجدول)
create or replace function public.admin_requests_masked()
returns setof public.admin_requests
language sql stable security definer set search_path to '' rows 500 as $f$
  with me as materialized (
    select auth.uid() as uid, public.current_profile_id() as pid, coalesce(public.current_user_role(), '') as rl)
  select r.id, r.member_id, r.requester_id, r.request_type, r.status,
         case when v.raw then r.details else public.admin_request_mask_details(r.request_type, r.details) end,
         r.created_at,
         case when v.raw then r.new_value else public.admin_request_mask_new_value(r.request_type, r.new_value) end,
         r.admin_reply, r.replied_at, r.replied_by, r.stage, r.stage_since, r.recommendation, r.recommendation_note,
         r.recommended_by, r.recommended_at, r.info_request, r.approved_by, r.approved_at, r.approval_note,
         r.info_fields,
         case when v.raw then r.info_reply else public.admin_request_mask_json(r.info_reply) end,
         r.priority, r.assigned_to, r.assigned_at, r.reminded_at, r.escalated_at, r.fast_track, r.sent_from,
         r.sent_via, r.review_status, r.reviewed_by, r.reviewed_at, r.review_note
  from public.admin_requests r
  cross join me
  cross join lateral (
    select (me.rl in ('owner', 'admin')
            or r.requester_id = me.uid or r.requester_id = me.pid
            or r.member_id = me.uid or r.member_id = me.pid) as raw) v
  where me.uid is not null
    and (v.raw or (me.rl in ('monitor', 'supervisor') and public.can_handle_admin_request(r.request_type)));
$f$;
revoke all on function public.admin_requests_masked() from public, anon;
grant execute on function public.admin_requests_masked() to authenticated;

drop policy if exists admin_requests_select_moderator_or_owner on public.admin_requests;
create policy admin_requests_select_moderator_or_owner on public.admin_requests
  for select
  using (
    (requester_id = (select auth.uid()))
    or (member_id = (select auth.uid()))
    or (current_user_role() = any (array['admin'::text, 'owner'::text]))
    or ((current_user_role() = any (array['supervisor'::text, 'monitor'::text]))
        and can_handle_admin_request(request_type)
        and not admin_request_needs_mask(request_type, new_value, details, info_reply))
  );
