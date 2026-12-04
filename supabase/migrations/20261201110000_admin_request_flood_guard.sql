-- منع تكرار الطلبات + حدّ لعدد الطلبات (٢٠٢٦-١٢-٠١، النسخة الثانية بعد مراجعة المنتقد)
--
-- ١) منع التكرار — للإرسال المباشر من التطبيقات فقط (request.path = /admin_requests):
--    طلب مطابق (نفس المرسل والنوع والشخص والقيمة والتفاصيل) وطلبه الأول ما زال «بانتظار المراجعة».
--    · التطبيق لا يطلب الصف (الآيفون، الموقع — return=minimal): لا يُحفظ مرة ثانية بصمت، فيرى «تم الإرسال».
--    · التطبيق يطلب الصف (الأندرويد — return=representation): يُرفض بـ hint = duplicate_request
--      والأندرويد يعرض «طلبك وصل وهو بانتظار المراجعة».
--    دوال السيرفر (الحظر، الخصوصية، إضافة قريبة …) خارجه: لها منطقها، و block_member كان يفشل به.
--    (حصل قبل: ٤٦ زوج «تغيير اسم» مكرر يوم ٢٠٢٦-٠٣-١٤، و٧ «تغيير رقم»، وبلاغان مكرران.)
-- ٢) حدّ الطلبات — يُعدّ من سجل الإرسال admin_request_events (action = 'sent'، actor_id = الملف)
--    لا من admin_requests: العضو يقدر يسحب طلبه المعلّق فكان يتجاوز العدّ، والسجل لا يُحذف منه.
--    · لكل نوع خلال ساعة: إضافة ابن ٣٠، تعديل الشجرة ٢٠، البلاغات ١٠، إضافة/حذف قريبة ١٠، الباقي ٥.
--    · لكل نوع خلال يوم: الرسائل ١٥، الانضمام ٥.
--    · كل الأنواع خلال يوم: العضو المفعّل ٦٠، المعلّق والمجمّد ١٠.
--    أعلى استعمال حقيقي لعضو: ١٧ في اليوم، ٧ «تعديل شجرة» في الساعة.
--    خارج الحدّ: بلاغ الحظر من block_member (الحظر شرط أبل)، و«إخفاء بياناتي» (حق العضو، تلقائي).
--
-- لا يمس: الإدارة (المالك، المدير، المراقب، المشرف)، السيرفر، صيانة SQL.
-- الاعتماد نفسه محمي من قبل: كل دوال القرار تقفل الطلب وترفض «already_handled».
-- يعمل آخر محفّزات ما قبل الإدراج (trg_zzzz) حتى يقارن التفاصيل بعد تنظيفها في guard_admin_request_insert.
-- تجربة على السيرفر داخل دفعة تُلغى: supabase/tests/admin_request_flood_guard.rollback_test.sql
-- التراجع: supabase/rollback/20261201110000_admin_request_flood_guard_rollback.sql

create index if not exists admin_request_events_actor_sent_idx
  on public.admin_request_events (actor_id, at desc)
  where action = 'sent';

create or replace function private.admin_request_flood_guard()
returns trigger
language plpgsql
security definer
set search_path to ''
as $$
declare
  my_role     text;
  me          uuid;
  v_path      text := coalesce(current_setting('request.path', true), '');
  v_prefer    text := '';
  v_has_prof  boolean;
  v_hour_max  int;
  v_dtype_max int;
  v_day_max   int;
  v_hour      int := 0;
  v_dtype     int := 0;
  v_day       int := 0;
begin
  -- السيرفر وصيانة SQL
  if auth.role() = 'service_role'
     or (auth.role() is null and session_user in ('postgres', 'supabase_admin', 'supabase_auth_admin')) then
    return new;
  end if;
  if auth.uid() is null or new.requester_id is null then
    return new;
  end if;
  my_role := coalesce(public.current_user_role(), 'pending');
  if my_role in ('owner', 'admin', 'monitor', 'supervisor') then
    return new;
  end if;

  me := coalesce(public.current_profile_id(), auth.uid());
  -- قفل لكل عضو داخل المعاملة: ضغطتان بنفس اللحظة ما تعدّيان معاً
  perform pg_advisory_xact_lock(hashtextextended('admin_request_flood:' || me::text, 0));

  -- ١) منع التكرار — الإرسال المباشر من التطبيقات فقط
  if v_path ~ '/admin_requests$' and exists (
    select 1
      from public.admin_requests r
     where r.requester_id in (new.requester_id, me, auth.uid())
       and r.request_type is not distinct from new.request_type
       and r.member_id    is not distinct from new.member_id
       and r.new_value    is not distinct from new.new_value
       and r.details      is not distinct from new.details
       and r.status = 'pending'
  ) then
    begin
      v_prefer := coalesce(nullif(current_setting('request.headers', true), '')::json ->> 'prefer', '');
    exception when others then
      v_prefer := '';
    end;
    if v_prefer ilike '%return=representation%' then
      raise exception 'هذا الطلب أُرسل قبل قليل وهو بانتظار المراجعة.'
        using errcode = 'P0001', hint = 'duplicate_request';
    end if;
    return null;  -- الطلب الأول موجود: لا يُحفظ مرتين، والتطبيق يرى «تم الإرسال»
  end if;

  -- ٢) خارج الحدّ
  if v_path ~ '/rpc/block_member$' then
    return new;  -- بلاغ الحظر: الحظر نفسه يجب أن يُحفظ دائماً
  end if;
  if v_path ~ '/rpc/request_privacy_change$' and new.request_type = 'privacy_request' and new.new_value = 'hide' then
    return new;  -- «إخفاء بياناتي» حق العضو
  end if;

  -- ٣) الحدود
  v_hour_max := case new.request_type
    when 'child_add'       then 30
    when 'tree_edit'       then 20
    when 'content_report'  then 10
    when 'news_report'     then 10
    when 'relative_add'    then 10
    when 'relative_remove' then 10
    else 5
  end;
  v_dtype_max := case new.request_type
    when 'contact_message' then 15
    when 'link_request'    then 5
    else null
  end;
  v_day_max := case when coalesce(public.is_approved_member(), false) then 60 else 10 end;

  select exists (select 1 from public.profiles p where p.id = me) into v_has_prof;
  if v_has_prof then
    -- سجل الإرسال: actor_id = الملف (admin_request_log_event)، ولا يحذفه العضو
    select count(*) filter (where e.at > now() - interval '1 hour'
                              and e.request_type is not distinct from new.request_type),
           count(*) filter (where e.request_type is not distinct from new.request_type),
           count(*)
      into v_hour, v_dtype, v_day
      from public.admin_request_events e
     where e.actor_id = me
       and e.action = 'sent'
       and e.at > now() - interval '1 day';
  else
    -- بلا ملف (نادر): السجل بلا صاحب، فالعدّ من الطلبات نفسها
    select count(*) filter (where r.created_at > now() - interval '1 hour'
                              and r.request_type is not distinct from new.request_type),
           count(*) filter (where r.request_type is not distinct from new.request_type),
           count(*)
      into v_hour, v_dtype, v_day
      from public.admin_requests r
     where r.requester_id in (new.requester_id, me, auth.uid())
       and r.created_at > now() - interval '1 day';
  end if;

  if v_hour >= v_hour_max or (v_dtype_max is not null and v_dtype >= v_dtype_max) then
    raise exception 'أرسلت طلبات كثيرة من هذا النوع خلال وقت قصير. حاول مرة أخرى لاحقاً.'
      using errcode = 'P0001', hint = 'rate_limited';
  end if;
  if v_day >= v_day_max then
    raise exception 'أرسلت طلبات كثيرة اليوم. حاول مرة أخرى غداً.'
      using errcode = 'P0001', hint = 'rate_limited';
  end if;

  return new;
end;
$$;

revoke all on function private.admin_request_flood_guard() from public, anon, authenticated;

drop trigger if exists trg_zzzz_admin_request_flood_guard on public.admin_requests;
create trigger trg_zzzz_admin_request_flood_guard
  before insert on public.admin_requests
  for each row execute function private.admin_request_flood_guard();
