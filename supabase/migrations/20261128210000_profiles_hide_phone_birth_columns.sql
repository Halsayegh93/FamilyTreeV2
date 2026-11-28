-- لم يُطبَّق على الحي بعد — جُرِّب ٢٠٢٦-١١-٢٨ داخل begin…raise exception 'TRIAL' (يتراجع تلقائياً).
-- الثغرة: أي عضو مسجّل يقرأ phone_number و birth_date المخفيّين مباشرة من profiles (و Realtime ينشرهما)،
-- متجاوزاً members_masked. الإصلاح: صلاحيات على مستوى العمود — كل الأعمدة ما عدا الاثنين.
--
-- نتيجة التجربة (عضو · مقيّد · المالك · المدير · مراقب مؤقت):
--   • قراءة رقم/ميلاد الآخرين من profiles ← 42501 للكل؛ select * ← 42501.
--   • members_masked: أعداد الأرقام والمواليد الظاهرة لكل دور قبل = بعد، والرقم والميلاد الذاتيان يظهران.
--   • قراءات التطبيقات بأعمدة محددة، والتعديل/الإضافة/الحذف بلا إرجاع أو بإرجاع id ← تعمل.
--   • ما ينكسر: أي تعديل/حذف يرجع الصف كاملاً (RETURNING *) — وهذا كل تعديلات الآيفون في كل
--     نسخه المنشورة (supabase-swift يجعل update/delete = return=representation افتراضياً)،
--     وفلتر phone_number في تسجيل الموقع، وقائمة أعمدة family-files في إدارة الموقع.
--
-- شرط التطبيق: نسخة الآيفون التي تكتب returning: .minimal منشورة، والتحديث الإجباري مرفوع إليها
-- (app_settings.ios_min_build)، والموقع منشور بإصلاحه. الحارس أدناه يرفض التطبيق قبل ذلك.
-- أي عمود جديد في profiles بعد هذا الترحيل لا يُقرأ من التطبيقات حتى يُضاف له grant select صراحة.

do $guard$
declare v_min int; v_need int := 52;
begin
  select coalesce(ios_min_build, 0) into v_min from public.app_settings limit 1;
  if v_min < v_need then
    raise exception 'profiles_hide_phone_birth_columns: ios_min_build=% < % — انشر نسخة الآيفون بـ returning: .minimal وارفع التحديث الإجباري أولاً', v_min, v_need;
  end if;
end $guard$;

revoke select on public.profiles from authenticated, anon;

grant select (
  id, first_name, full_name, death_date, is_deceased, role, father_id, photo_url,
  is_phone_hidden, is_hidden_from_tree, sort_order, bio_json, sons_ids, status, created_at,
  is_married, avatar_url, bio, is_approved, is_admin, is_phone_verified, is_birth_date_hidden,
  cover_url, badge_enabled, gender, updated_by, updated_at, is_hr_member, hr_status,
  last_seen_at, registration_platform, username, last_active_at, current_screen,
  current_screen_source, email, mother_id, husband_id, terms_accepted_at, family_name,
  death_date_unknown, avatar_unavailable, notification_prefs, terms_accepted_version,
  is_photo_hidden, frozen_reason, activity_visible
) on public.profiles to authenticated, anon;
