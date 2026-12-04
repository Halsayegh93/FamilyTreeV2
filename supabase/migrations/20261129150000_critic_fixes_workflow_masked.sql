-- مطبَّق على الحي 2026-11-29 بعد تجربة (begin…raise exception 'TRIAL' بجلسات حقيقية: مالك بالدور، مدير، مراقب بدور مؤقت،
-- عضو، anon؛ «مسار الموافقات» شُغِّل وأُطفئ داخل التجربة فقط — app_settings.approvals_workflow لم يتغيّر على الحي)
-- إصلاحات «المنتقد» ٢٠٢٦-١١-٢٩ (جانب السيرفر):
--  ٢) trg_zz_profiles_activation_workflow_guard: المسار مفعّل — يقبل تفعيل حساب طلبُ انضمامه/ربطه معلّق في مرحلة «التنفيذ»
--     (اعتمده المدير؛ التطبيق و link_woman_account يفعّلان ثم يغلقان الطلب)، ولا يمسّ ملفاً بلا حساب دخول («إضافة ابن»،
--     قريب في الشجرة). المسار مطفأ = كما كان حرفياً. التجربة: المراقب — في المراجعة/عند المدير رفض، بعد اعتماد المدير
--     تفعيل ثم إغلاق نجح، بلا طلب رفض، ابن بلا حساب نجح؛ المالك والمدير نجحا؛ مطفأ: الكل نجح كما اليوم.
--  ٨) admin_requests_masked_page(p_ids, p_status, p_types, p_member_ids, p_requester_ids, p_limit, p_offset): الفلاتر تُطبَّق
--     قبل الحجب. نفس الصفوف والحجب (التجربة: md5 مطابق لـ admin_requests_masked() للمراقب والمالك والمدير والعضو، كاملاً
--     ومفلتراً و limit؛ anon 42501). admin_requests_masked() باقية كما هي لنسخة الأندرويد الحالية.
--  ٦) إشعار «إعجاب/تعليق» من عضو: النص المخزّن عربي كباقي إشعارات السيرفر + details.title_en / body_en للعرض بالإنجليزية.
-- التراجع: supabase/rollback/20261129150000_critic_fixes_workflow_masked_rollback.sql

-- ═══ ٢) حارس التفعيل والمسار مفعّل ═══
-- كان يرفض تنفيذ انضمام اعتمده المدير لأن الطلب «معلّق» لحظة التفعيل (التطبيق يفعّل ثم يغلق الطلب، و link_woman_account
-- كذلك)، ويرفض قبول «إضافة ابن» (ملف بلا حساب دخول ولا طلب انضمام). الآن: المعلّق في مرحلة «التنفيذ» (= اعتمده المدير)
-- يكفي، وما بلا حساب دخول (ابن/قريب في الشجرة) خارج الحارس. المسار مطفأ = كما كان حرفياً (يرجع من السطر الأول).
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
  -- ملف بلا حساب دخول (ابن من «إضافة ابن»، قريب أُضيف للشجرة) ليس حساباً ينتظر انضماماً (20261129150000)
  if not public.profile_has_login(new.id) then
    return new;
  end if;
  -- طلب انضمام/ربط معلّق لم يصل «التنفيذ» (لم يعتمده المدير) يمنع؛ ويلزم طلب معتمد أو معلّق في «التنفيذ»
  if exists (select 1 from public.admin_requests r
              where r.member_id = new.id and r.request_type in ('join_request', 'link_request')
                and r.status = 'pending' and coalesce(r.stage, 'review') <> 'execute')
     or not exists (select 1 from public.admin_requests r
                     where r.member_id = new.id and r.request_type in ('join_request', 'link_request')
                       and (r.status = 'approved' or (r.status = 'pending' and r.stage = 'execute'))) then
    raise exception 'الطلب يحتاج اعتماد المدير قبل التنفيذ' using errcode = 'P0001', hint = 'approval_needs_manager';
  end if;
  return new;
end;
$f$;
revoke all on function private.trg_profiles_activation_workflow_guard() from public, anon, authenticated;

-- ═══ ٨) قراءة الطلبات المحجوبة بفلاتر على السيرفر ═══
-- admin_requests_masked() يرجّع الجدول كله ثم تُطبَّق فلاتر PostgREST بعده (SECURITY DEFINER لا يُدمج) — يبقى كما هو
-- للنسخ الحالية (الأندرويد). الجديدة تمرّر الفلاتر هنا فتُطبَّق قبل الحجب. نفس الصفوف والأعمدة والحجب حرفياً.
-- الترتيب created_at تنازلياً؛ p_limit = null بلا حد.
create or replace function public.admin_requests_masked_page(
  p_ids           uuid[]  default null,
  p_status        text[]  default null,
  p_types         text[]  default null,
  p_member_ids    uuid[]  default null,
  p_requester_ids uuid[]  default null,
  p_limit         integer default null,
  p_offset        integer default 0)
returns setof public.admin_requests
language sql stable security definer rows 50 set search_path to '' as $f$
  with me as materialized (
    select auth.uid() as uid, public.current_profile_id() as pid, coalesce(public.current_user_role(), '') as rl),
  base as materialized (
    select r.*,
           (me.rl in ('owner', 'admin')
            or r.requester_id = me.uid or r.requester_id = me.pid
            or r.member_id = me.uid or r.member_id = me.pid) as raw_ok
    from public.admin_requests r
    cross join me
    where me.uid is not null
      and (p_ids is null or r.id = any (p_ids))
      and (p_status is null or r.status = any (p_status))
      and (p_types is null or r.request_type = any (p_types))
      and (p_member_ids is null or r.member_id = any (p_member_ids))
      and (p_requester_ids is null or r.requester_id = any (p_requester_ids))
      and (me.rl in ('owner', 'admin')
           or r.requester_id = me.uid or r.requester_id = me.pid
           or r.member_id = me.uid or r.member_id = me.pid
           or (me.rl in ('monitor', 'supervisor') and public.can_handle_admin_request(r.request_type)))
    order by r.created_at desc, r.id
    limit case when p_limit is null then null else greatest(p_limit, 0) end
    offset greatest(coalesce(p_offset, 0), 0))
  select r.id, r.member_id, r.requester_id, r.request_type, r.status,
         case when r.raw_ok then r.details else public.admin_request_mask_details(r.request_type, r.details) end,
         r.created_at,
         case when r.raw_ok then r.new_value else public.admin_request_mask_new_value(r.request_type, r.new_value) end,
         r.admin_reply, r.replied_at, r.replied_by, r.stage, r.stage_since, r.recommendation, r.recommendation_note,
         r.recommended_by, r.recommended_at, r.info_request, r.approved_by, r.approved_at, r.approval_note,
         r.info_fields,
         case when r.raw_ok then r.info_reply else public.admin_request_mask_json(r.info_reply) end,
         r.priority, r.assigned_to, r.assigned_at, r.reminded_at, r.escalated_at, r.fast_track, r.sent_from,
         r.sent_via, r.review_status, r.reviewed_by, r.reviewed_at, r.review_note
  from base r
  order by r.created_at desc, r.id;
$f$;
revoke all on function public.admin_requests_masked_page(uuid[], text[], text[], uuid[], uuid[], integer, integer) from public, anon;
grant execute on function public.admin_requests_masked_page(uuid[], text[], text[], uuid[], uuid[], integer, integer) to authenticated;

-- ═══ ٦) نص «إعجاب/تعليق» بالإنجليزية بجانب العربي ═══
-- العنوان والنص المخزّنان بالعربية كباقي إشعارات السيرفر؛ الإنجليزي في details.title_en / body_en يعرضه التطبيق
-- حين تكون لغته الإنجليزية (الإشعار الفوري يبقى بالنص المخزّن كغيره)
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
  sender := nullif(sender, '');
  if new.kind = 'news_like' then
    new.title := 'إعجاب جديد';
    new.body  := coalesce(sender, 'عضو') || ' أعجب بخبرك';
    new.details := coalesce(new.details, '{}'::jsonb)
      || jsonb_build_object('title_en', 'New like', 'body_en', coalesce(sender, 'A member') || ' liked your post');
  else
    new.title := 'تعليق جديد';
    new.body  := coalesce(sender, 'عضو') || ' علّق على خبرك';
    new.details := coalesce(new.details, '{}'::jsonb)
      || jsonb_build_object('title_en', 'New comment', 'body_en', coalesce(sender, 'A member') || ' commented on your post');
  end if;
  new.created_by := me;
  return new;
end;
$f$;
revoke all on function public.trg_notifications_member_text() from public, anon, authenticated;
