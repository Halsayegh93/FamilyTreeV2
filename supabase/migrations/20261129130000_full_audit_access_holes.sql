-- مطبَّق على الحي 2026-11-29 بعد تجربة (begin…raise exception 'TRIAL' بجلسات حقيقية: بلا ملف، معلّق، مجمّد مؤقت،
-- عضو، «لم يستكمل» مؤقت، «مقيّد»، مالك، مدير، ومراقب ومشرف بدور مؤقت داخل التجربة)
-- فحص شامل ٢٠٢٦-١١-٢٩ (موافقة المالك) — البنود ١ ٢ ٣ ٥ ٦ ٧ ١٠ وجزء السيرفر من ٤:
--  ١) غير المعتمد (بلا ملف، معلّق، مجمّد) لا يقرأ ولا يكتب الأخبار وتعليقاتها وإعجاباتها والتصويت والمشاريع والديوانيات
--     والمكتبة: شرط مقيِّد is_approved_member() على الجداول السبعة، و member_access_allows يرفض بلا فئة (لغير الإدارة؛
--     البلاغ والحظر يبقيان مسموحين).
--  ٢) «لم يستكمل» و«مقيّد» في members_masked: «مقيّد» (الشجرة مقفلة له) يرى صفّه وأقرب أهله فقط، و«لم يستكمل» يرى
--     الشجرة (الأسماء والروابط كما يسمح جدول الصلاحيات) بلا صور ولا آخر ظهور ولا نبذة لغيره. في التخزين: صورته فقط
--     وصور الأخبار (الأخبار ظاهرة لهما).
--  ٣) الصورة المخفية (is_photo_hidden) لا تُقرأ من مستودع avatars إلا لصاحبها ولمن رفعها وللمالك والمدير.
--  ٤) «طلب حذف الحساب» (account_delete) عن صاحبه فقط — حتى من الإدارة (الدالة الطرفية delete-account تعيد الفحص).
--  ٥) find_profiles_by_phone: لغير المالك والمدير (والمسجّل الجديد برقمه) معرّف صاحب الرقم الآخر = معرّف صفري (موجود/غير
--     موجود فقط)، وصفّه هو بمعرّفه الحقيقي — فحص «رقم لعضو آخر» في التطبيقين يعمل كما هو.
--  ٦) حسب جدول الأدوار: صور الأعضاء (avatars) للمالك والمدير، والمراقب لغير المالك والإدارة، والمشرف صورته فقط؛ حذف صور
--     المعرض (member_gallery_photos ومستودعا gallery/member-gallery) بلا المراقب؛ app_usage_members بلا المشرف؛
--     web_sessions و web_push_subscriptions للمالك والمدير.
--  ٧) مسار الموافقات مفعّل: غير المالك والمدير لا يفعّل حساباً معلّقاً بلا طلب انضمام/ربط مقبول (المسار مطفأ = كما كان).
-- ١٠) العضو يرسل لغيره (أبنائه) إشعار «إعجاب/تعليق» فقط والنص من السيرفر؛ لنفسه كما كان.
-- التراجع: supabase/rollback/20261129130000_full_audit_access_holes_rollback.sql

-- ═══ ١) غير المعتمد ═══
do $mig$
declare d text := pg_get_functiondef('public.member_access_allows(text)'::regprocedure); n text;
begin
  n := replace(d, $x$  if v_cat is null or v_cat = 'staff' or p_key is null then return true; end if;
  if private.member_access_protected(p_key) then return true; end if;$x$,
$x$  if v_cat = 'staff' or p_key is null then return true; end if;
  if private.member_access_protected(p_key) then return true; end if;
  -- بلا فئة = غير معتمد (بلا ملف، معلّق، مجمّد، محذوف): لا شيء خارج البلاغ والحظر (20261129130000)
  if v_cat is null then return false; end if;$x$);
  if n = d then raise exception 'member_access_allows: النص المتوقع غير موجود'; end if;
  execute n;
end $mig$;

do $mig$
declare t text;
begin
  foreach t in array array['news', 'news_comments', 'news_likes', 'news_poll_votes', 'projects', 'diwaniyas', 'family_archive'] loop
    execute format('drop policy if exists %I on public.%I', t || '_approved_members_only', t);
    execute format('create policy %I on public.%I as restrictive for all to authenticated
                      using ((select public.is_approved_member())) with check ((select public.is_approved_member()))',
                   t || '_approved_members_only', t);
  end loop;
end $mig$;

-- ═══ ٢) «لم يستكمل» و«مقيّد» في members_masked ═══
create or replace view public.members_masked as
 WITH me AS MATERIALIZED (
         SELECT auth.uid() AS uid,
            current_profile_id() AS pid,
            (COALESCE(current_user_role(), ''::text) = ANY (ARRAY['owner'::text, 'admin'::text])) AS team,
            is_approved_member() AS approved,
            member_access_allows('member_details.contact'::text) AS contact_ok,
            (COALESCE(my_member_category(), ''::text) = ANY (ARRAY['incomplete'::text, 'limited'::text])) AS restricted,
            member_access_allows('tree'::text) AS tree_ok
        ), fam AS MATERIALIZED (
         SELECT COALESCE(array_remove(ARRAY[f.father_id, f.mother_id, f.husband_id], NULL::uuid), '{}'::uuid[]) AS ids
           FROM (me
             LEFT JOIN profiles f ON ((f.id = me.pid)))
        )
 SELECT p.id,
    p.first_name,
    p.full_name,
        CASE
            WHEN (((COALESCE(p.is_phone_hidden, false) = false) AND me.contact_ok AND (NOT me.restricted)) OR (p.id = me.uid) OR (p.id = me.pid) OR me.team) THEN p.phone_number
            ELSE NULL::text
        END AS phone_number,
        CASE
            WHEN (((COALESCE(p.is_birth_date_hidden, false) = false) AND (NOT me.restricted)) OR (p.id = me.uid) OR (p.id = me.pid) OR me.team) THEN p.birth_date
            ELSE NULL::date
        END AS birth_date,
    p.death_date,
    p.is_deceased,
    p.role,
    p.father_id,
        CASE
            WHEN (((COALESCE(p.is_photo_hidden, false) = false) AND (NOT me.restricted)) OR (p.id = me.uid) OR (p.id = me.pid) OR me.team) THEN p.photo_url
            ELSE NULL::text
        END AS photo_url,
    p.is_phone_hidden,
    p.is_hidden_from_tree,
    p.sort_order,
        CASE
            WHEN ((NOT me.restricted) OR (p.id = me.uid) OR (p.id = me.pid) OR me.team) THEN p.bio_json
            ELSE NULL::jsonb
        END AS bio_json,
    p.sons_ids,
    p.status,
    p.created_at,
    p.is_married,
        CASE
            WHEN (((COALESCE(p.is_photo_hidden, false) = false) AND (NOT me.restricted)) OR (p.id = me.uid) OR (p.id = me.pid) OR me.team) THEN p.avatar_url
            ELSE NULL::text
        END AS avatar_url,
        CASE
            WHEN ((NOT me.restricted) OR (p.id = me.uid) OR (p.id = me.pid) OR me.team) THEN p.bio
            ELSE NULL::jsonb
        END AS bio,
    p.is_approved,
    p.is_admin,
    p.is_phone_verified,
    p.is_birth_date_hidden,
        CASE
            WHEN ((NOT me.restricted) OR (p.id = me.uid) OR (p.id = me.pid) OR me.team) THEN p.cover_url
            ELSE NULL::text
        END AS cover_url,
    p.badge_enabled,
    p.gender,
    p.updated_by,
    p.updated_at,
    p.is_hr_member,
    p.hr_status,
        CASE
            WHEN ((COALESCE(p.activity_visible, true) AND (NOT me.restricted)) OR (p.id = me.uid) OR (p.id = me.pid) OR me.team) THEN p.last_seen_at
            ELSE NULL::timestamp with time zone
        END AS last_seen_at,
        CASE
            WHEN ((p.id = me.uid) OR (p.id = me.pid) OR me.team) THEN p.registration_platform
            ELSE NULL::text
        END AS registration_platform,
    p.username,
        CASE
            WHEN ((COALESCE(p.activity_visible, true) AND (NOT me.restricted)) OR (p.id = me.uid) OR (p.id = me.pid) OR me.team) THEN p.last_active_at
            ELSE NULL::timestamp with time zone
        END AS last_active_at,
        CASE
            WHEN ((p.id = me.uid) OR (p.id = me.pid) OR me.team) THEN p.current_screen
            ELSE NULL::text
        END AS current_screen,
        CASE
            WHEN ((p.id = me.uid) OR (p.id = me.pid) OR me.team) THEN p.current_screen_source
            ELSE NULL::text
        END AS current_screen_source,
        CASE
            WHEN ((p.id = me.uid) OR me.team) THEN p.email
            ELSE NULL::text
        END AS email,
    p.mother_id,
    p.husband_id,
    p.terms_accepted_at,
    p.family_name,
    p.death_date_unknown,
    p.avatar_unavailable,
    p.is_photo_hidden,
    p.activity_visible
   FROM ((profiles p
     CROSS JOIN me)
     CROSS JOIN fam)
  WHERE ((me.uid IS NOT NULL) AND ((p.id = me.uid) OR (p.id = me.pid)
         OR (me.approved AND ((NOT me.restricted) OR me.tree_ok OR (p.id = ANY (fam.ids)) OR (p.father_id = me.pid)))));

-- ═══ ٣) الصورة المخفية في التخزين ═══
-- الكائن صورة ملف مخفية؟ (<معرّف>.jpg، مجلد <معرّف>/ للموقع، أو الرابط المحفوظ في avatar_url/photo_url) — الغلاف ليس منها
create or replace function public.storage_avatar_hidden(p_name text)
returns boolean language sql stable security definer set search_path to '' as $f$
  select exists (
    select 1 from public.profiles p
     where coalesce(p.is_photo_hidden, false)
       and ((lower(p_name) not like 'cover\_%' and p.id = public.avatar_target_id(p_name))
            or p.id::text = lower(split_part(p_name, '/', 1))
            or position(('/avatars/' || p_name) in (coalesce(p.avatar_url, '') || ' ' || coalesce(p.photo_url, ''))) > 0));
$f$;
revoke all on function public.storage_avatar_hidden(text) from public, anon;
grant execute on function public.storage_avatar_hidden(text) to authenticated;

drop policy if exists photos_read_members on storage.objects;
create policy photos_read_members on storage.objects
  for select to authenticated
  using (
    (bucket_id = any (array['avatars'::text, 'gallery'::text, 'news'::text, 'family-gallery'::text, 'stories'::text]))
    and (
      ((bucket_id = 'avatars'::text)
       and (public.avatar_target_id(name) = any (array[(select auth.uid()), (select public.current_profile_id())])))
      or (owner_id = ((select auth.uid()))::text)
      or ((select public.current_user_role()) = any (array['owner'::text, 'admin'::text]))
      or ((select public.is_approved_member())
          and ((coalesce((select public.my_member_category()), ''::text) <> all (array['incomplete'::text, 'limited'::text]))
               or (bucket_id = 'news'::text))
          and not ((bucket_id = 'avatars'::text) and public.storage_avatar_hidden(name)))
    )
  );

-- ═══ ٤) «طلب حذف الحساب» عن صاحبه فقط ═══
do $mig$
declare d text := pg_get_functiondef('public.guard_admin_request_insert()'::regprocedure); n text;
begin
  n := replace(d, $x$  if me is null then
    return new;
  end if;$x$,
$x$  if me is null then
    return new;
  end if;
  -- «طلب حذف الحساب» يرسله صاحبه فقط — حتى من الإدارة (20261129130000)
  if new.request_type = 'account_delete'
     and (new.member_id is distinct from new.requester_id
          or (new.requester_id is distinct from me and new.requester_id is distinct from my_profile)) then
    raise exception 'طلب حذف الحساب يرسله صاحب الحساب نفسه' using errcode = '42501', hint = 'not_self_request';
  end if;$x$);
  if n = d then raise exception 'guard_admin_request_insert: نص «بلا دخول» المتوقع غير موجود'; end if;
  execute n;
end $mig$;

-- ═══ ٥) البحث بالرقم ═══
create or replace function public.find_profiles_by_phone(p_phone text)
 returns table(id uuid, role text, status text)
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  with target as (
    select right(regexp_replace(coalesce(p_phone, ''), '\D', '', 'g'), 8) as last8
  ), me as materialized (
    select auth.uid() as uid, public.current_profile_id() as pid,
           coalesce(public.current_user_role(), '') in ('owner', 'admin') as team,
           public.is_approved_member() as approved
  )
  -- المالك والمدير، والمسجّل الجديد (يبحث برقم حسابه فقط): كما كان. غيرهم: «موجود» بمعرّف صفري إلا صفّه هو (20261129130000)
  select case when m.team or not m.approved or p.id = m.uid or p.id = m.pid
              then p.id else '00000000-0000-0000-0000-000000000000'::uuid end,
         case when m.team or not m.approved or p.id = m.uid or p.id = m.pid then p.role end,
         case when m.team or not m.approved or p.id = m.uid or p.id = m.pid then p.status end
  from public.profiles p, target t, me m
  where length(t.last8) = 8
    and right(regexp_replace(coalesce(p.phone_number, ''), '\D', '', 'g'), 8) = t.last8
    -- غير المفعّل (دخول أول، تسجيل) يبحث برقم حسابه فقط
    and (m.approved
         or exists (select 1 from auth.users u
                    where u.id = auth.uid()
                      and right(regexp_replace(coalesce(u.phone, ''), '\D', '', 'g'), 8) = t.last8))
  limit 20;
$function$;

-- ═══ ٦) الأدوار ═══
-- هدف كائن صورة: <معرّف>.jpg / cover_<معرّف> / women_<معرّف> / مجلد <معرّف>/
create or replace function public.avatar_object_target(p_name text)
returns uuid language sql immutable set search_path to '' as $f$
  select coalesce(
    public.avatar_target_id(p_name),
    case when lower(split_part(p_name, '.', 1)) ~ '^women_[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
         then substr(lower(split_part(p_name, '.', 1)), 7)::uuid end,
    case when position('/' in p_name) > 0
          and lower(split_part(p_name, '/', 1)) ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
         then lower(split_part(p_name, '/', 1))::uuid end);
$f$;

-- من يكتب صورة هذا الكائن من الإدارة: المالك والمدير أي صورة، والمراقب لغير المالك والإدارة، وكل واحد صورته
create or replace function public.avatar_staff_write_ok(p_name text)
returns boolean language sql stable security definer set search_path to '' as $f$
  with t as (select public.avatar_object_target(p_name) as id, coalesce(public.current_user_role(), '') as rl)
  select case
    when t.rl in ('owner', 'admin') then true
    when t.rl not in ('monitor', 'supervisor') then false
    when t.id is not null and t.id = any (array[auth.uid(), public.current_profile_id()]) then true
    when t.rl = 'monitor' then not exists (select 1 from public.profiles p
                                            where p.id = t.id and p.role in ('owner', 'admin', 'monitor', 'supervisor'))
    else false
  end
  from t;
$f$;
revoke all on function public.avatar_staff_write_ok(text) from public, anon;
grant execute on function public.avatar_staff_write_ok(text) to authenticated;

drop policy if exists avatars_insert_own_or_admin on storage.objects;
create policy avatars_insert_own_or_admin on storage.objects
  for insert to authenticated
  with check (
    (bucket_id = 'avatars'::text) AND (public.avatar_staff_write_ok(name)
      OR ((current_user_role() = ANY (ARRAY['member'::text, 'pending'::text])) AND (avatar_target_id(name) = ANY (ARRAY[auth.uid(), current_profile_id()])))
      OR ((current_user_role() = 'member'::text) AND ((name ~~ (('photo_suggestion_'::text || (auth.uid())::text) || '_%'::text)) OR (name ~~ (('photo_suggestion_'::text || (current_profile_id())::text) || '_%'::text)) OR ((avatar_target_id(name) IS NOT NULL) AND is_descendant_of_caller(avatar_target_id(name))))))
  );
drop policy if exists avatars_update_own_or_admin on storage.objects;
create policy avatars_update_own_or_admin on storage.objects
  for update to authenticated
  using (
    (bucket_id = 'avatars'::text) AND (public.avatar_staff_write_ok(name)
      OR ((current_user_role() = ANY (ARRAY['member'::text, 'pending'::text])) AND (avatar_target_id(name) = ANY (ARRAY[auth.uid(), current_profile_id()])))
      OR ((current_user_role() = 'member'::text) AND ((name ~~ (('photo_suggestion_'::text || (auth.uid())::text) || '_%'::text)) OR (name ~~ (('photo_suggestion_'::text || (current_profile_id())::text) || '_%'::text)) OR ((avatar_target_id(name) IS NOT NULL) AND is_descendant_of_caller(avatar_target_id(name))))))
  )
  with check (
    (bucket_id = 'avatars'::text) AND (public.avatar_staff_write_ok(name)
      OR ((current_user_role() = ANY (ARRAY['member'::text, 'pending'::text])) AND (avatar_target_id(name) = ANY (ARRAY[auth.uid(), current_profile_id()])))
      OR ((current_user_role() = 'member'::text) AND ((name ~~ (('photo_suggestion_'::text || (auth.uid())::text) || '_%'::text)) OR (name ~~ (('photo_suggestion_'::text || (current_profile_id())::text) || '_%'::text)) OR ((avatar_target_id(name) IS NOT NULL) AND is_descendant_of_caller(avatar_target_id(name))))))
  );
drop policy if exists avatars_delete_own_or_admin on storage.objects;
create policy avatars_delete_own_or_admin on storage.objects
  for delete to authenticated
  using ((bucket_id = 'avatars'::text) AND (public.avatar_staff_write_ok(name) OR (avatar_target_id(name) = auth.uid())));

drop policy if exists gallery_delete_own_or_admin on storage.objects;
create policy gallery_delete_own_or_admin on storage.objects
  for delete to authenticated
  using ((bucket_id = 'gallery'::text) AND (((auth.uid())::text = (storage.foldername(name))[1])
         OR (current_user_role() = ANY (ARRAY['owner'::text, 'admin'::text, 'supervisor'::text]))));
drop policy if exists member_gallery_delete_own_or_admin on storage.objects;
create policy member_gallery_delete_own_or_admin on storage.objects
  for delete to authenticated
  using ((bucket_id = 'member-gallery'::text) AND (((auth.uid())::text = (storage.foldername(name))[1])
         OR (current_user_role() = ANY (ARRAY['owner'::text, 'admin'::text, 'supervisor'::text]))));

drop policy if exists member_gallery_delete_self_or_moderator on public.member_gallery_photos;
create policy member_gallery_delete_self_or_moderator on public.member_gallery_photos
  for delete
  using ((member_id = (select auth.uid())) OR (current_user_role() = ANY (ARRAY['supervisor'::text, 'admin'::text, 'owner'::text])));
drop policy if exists member_gallery_photos_delete on public.member_gallery_photos;
create policy member_gallery_photos_delete on public.member_gallery_photos
  for delete to authenticated
  using ((created_by = (select auth.uid())) OR (current_user_role() = ANY (ARRAY['supervisor'::text, 'admin'::text, 'owner'::text])));

drop policy if exists web_sessions_admin_select on public.web_sessions;
create policy web_sessions_admin_select on public.web_sessions
  for select using (current_user_role() = ANY (ARRAY['owner'::text, 'admin'::text]));
drop policy if exists web_push_subs_admin_select on public.web_push_subscriptions;
create policy web_push_subs_admin_select on public.web_push_subscriptions
  for select using (current_user_role() = ANY (ARRAY['owner'::text, 'admin'::text]));

do $mig$
declare d text := pg_get_functiondef('public.app_usage_members(text)'::regprocedure); n text;
begin
  n := replace(d, $x$where category = p_category and public.is_moderator()$x$,
                  $x$where category = p_category and public.current_user_role() in ('owner', 'admin', 'monitor')$x$);
  if n = d then raise exception 'app_usage_members: النص المتوقع غير موجود'; end if;
  execute n;
end $mig$;

-- ═══ ٧) التفعيل والمسار مفعّل ═══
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
drop trigger if exists trg_zz_profiles_activation_workflow_guard on public.profiles;
create trigger trg_zz_profiles_activation_workflow_guard
  before update on public.profiles
  for each row execute function private.trg_profiles_activation_workflow_guard();

-- ═══ ١٠) إشعار العضو لغيره ═══
-- SECURITY INVOKER: current_user = authenticated للإدراج المباشر من التطبيق فقط؛ دوال السيرفر (SECURITY DEFINER) التي
-- تُشعر الإدارة من جلسة عضو تمرّ كما هي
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
drop trigger if exists trg_a0_notifications_member_text on public.notifications;
create trigger trg_a0_notifications_member_text
  before insert on public.notifications
  for each row execute function public.trg_notifications_member_text();
