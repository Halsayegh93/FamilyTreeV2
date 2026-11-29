-- تراجع 20261129130000_full_audit_access_holes — يعيد التعريفات الحية قبل الترحيل حرفياً
-- (md5(prosrc): member_access_allows a25c956acb515d127d98b51822bffc3c · find_profiles_by_phone d07777f015b0572e72a978db5be39f7b
--  · app_usage_members 49d3c660c1d23560c14175b283bee462 · guard_admin_request_insert f1a907704f2d3d91c1b193ca966508c7
--  · md5(pg_get_viewdef(members_masked)) fe301df0b95898d39beea74681cd9c77)

drop trigger if exists trg_a0_notifications_member_text on public.notifications;
drop function if exists public.trg_notifications_member_text();
drop trigger if exists trg_zz_profiles_activation_workflow_guard on public.profiles;
drop function if exists private.trg_profiles_activation_workflow_guard();

do $mig$
declare d text := pg_get_functiondef('public.app_usage_members(text)'::regprocedure); n text;
begin
  n := replace(d, $x$where category = p_category and public.current_user_role() in ('owner', 'admin', 'monitor')$x$,
                  $x$where category = p_category and public.is_moderator()$x$);
  if n = d then raise exception 'app_usage_members: النص المرقّع غير موجود'; end if;
  execute n;
end $mig$;

drop policy if exists web_sessions_admin_select on public.web_sessions;
create policy web_sessions_admin_select on public.web_sessions
  for select using (current_user_role() = ANY (ARRAY['owner'::text, 'admin'::text, 'monitor'::text, 'supervisor'::text]));
drop policy if exists web_push_subs_admin_select on public.web_push_subscriptions;
create policy web_push_subs_admin_select on public.web_push_subscriptions
  for select using (current_user_role() = ANY (ARRAY['owner'::text, 'admin'::text, 'monitor'::text, 'supervisor'::text]));

drop policy if exists member_gallery_delete_self_or_moderator on public.member_gallery_photos;
create policy member_gallery_delete_self_or_moderator on public.member_gallery_photos
  for delete
  using ((member_id = (select auth.uid())) OR (current_user_role() = ANY (ARRAY['supervisor'::text, 'monitor'::text, 'admin'::text, 'owner'::text])));
drop policy if exists member_gallery_photos_delete on public.member_gallery_photos;
create policy member_gallery_photos_delete on public.member_gallery_photos
  for delete to authenticated
  using ((created_by = (select auth.uid())) OR is_moderator());

drop policy if exists gallery_delete_own_or_admin on storage.objects;
create policy gallery_delete_own_or_admin on storage.objects
  for delete to authenticated
  using ((bucket_id = 'gallery'::text) AND (((auth.uid())::text = (storage.foldername(name))[1])
         OR (current_user_role() = ANY (ARRAY['owner'::text, 'admin'::text, 'monitor'::text, 'supervisor'::text]))));
drop policy if exists member_gallery_delete_own_or_admin on storage.objects;
create policy member_gallery_delete_own_or_admin on storage.objects
  for delete to authenticated
  using ((bucket_id = 'member-gallery'::text) AND (((auth.uid())::text = (storage.foldername(name))[1])
         OR (current_user_role() = ANY (ARRAY['owner'::text, 'admin'::text, 'monitor'::text, 'supervisor'::text]))));

drop policy if exists avatars_insert_own_or_admin on storage.objects;
create policy avatars_insert_own_or_admin on storage.objects
  for insert to authenticated
  with check (
    (bucket_id = 'avatars'::text) AND ((current_user_role() = ANY (ARRAY['owner'::text, 'admin'::text, 'monitor'::text, 'supervisor'::text]))
      OR ((current_user_role() = ANY (ARRAY['member'::text, 'pending'::text])) AND (avatar_target_id(name) = ANY (ARRAY[auth.uid(), current_profile_id()])))
      OR ((current_user_role() = 'member'::text) AND ((name ~~ (('photo_suggestion_'::text || (auth.uid())::text) || '_%'::text)) OR (name ~~ (('photo_suggestion_'::text || (current_profile_id())::text) || '_%'::text)) OR ((avatar_target_id(name) IS NOT NULL) AND is_descendant_of_caller(avatar_target_id(name))))))
  );
drop policy if exists avatars_update_own_or_admin on storage.objects;
create policy avatars_update_own_or_admin on storage.objects
  for update to authenticated
  using (
    (bucket_id = 'avatars'::text) AND ((current_user_role() = ANY (ARRAY['owner'::text, 'admin'::text, 'monitor'::text, 'supervisor'::text]))
      OR ((current_user_role() = ANY (ARRAY['member'::text, 'pending'::text])) AND (avatar_target_id(name) = ANY (ARRAY[auth.uid(), current_profile_id()])))
      OR ((current_user_role() = 'member'::text) AND ((name ~~ (('photo_suggestion_'::text || (auth.uid())::text) || '_%'::text)) OR (name ~~ (('photo_suggestion_'::text || (current_profile_id())::text) || '_%'::text)) OR ((avatar_target_id(name) IS NOT NULL) AND is_descendant_of_caller(avatar_target_id(name))))))
  )
  with check (
    (bucket_id = 'avatars'::text) AND ((current_user_role() = ANY (ARRAY['owner'::text, 'admin'::text, 'monitor'::text, 'supervisor'::text]))
      OR ((current_user_role() = ANY (ARRAY['member'::text, 'pending'::text])) AND (avatar_target_id(name) = ANY (ARRAY[auth.uid(), current_profile_id()])))
      OR ((current_user_role() = 'member'::text) AND ((name ~~ (('photo_suggestion_'::text || (auth.uid())::text) || '_%'::text)) OR (name ~~ (('photo_suggestion_'::text || (current_profile_id())::text) || '_%'::text)) OR ((avatar_target_id(name) IS NOT NULL) AND is_descendant_of_caller(avatar_target_id(name))))))
  );
drop policy if exists avatars_delete_own_or_admin on storage.objects;
create policy avatars_delete_own_or_admin on storage.objects
  for delete to authenticated
  using ((bucket_id = 'avatars'::text) AND ((current_user_role() = ANY (ARRAY['owner'::text, 'admin'::text, 'monitor'::text, 'supervisor'::text])) OR (avatar_target_id(name) = auth.uid())));
drop function if exists public.avatar_staff_write_ok(text);
drop function if exists public.avatar_object_target(text);

create or replace function public.find_profiles_by_phone(p_phone text)
 returns table(id uuid, role text, status text)
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  with target as (
    select right(regexp_replace(coalesce(p_phone, ''), '\D', '', 'g'), 8) as last8
  )
  select p.id, p.role, p.status
  from public.profiles p, target t
  where length(t.last8) = 8
    and right(regexp_replace(coalesce(p.phone_number, ''), '\D', '', 'g'), 8) = t.last8
    -- غير المفعّل (دخول أول، تسجيل) يبحث برقم حسابه فقط
    and (public.is_approved_member()
         or exists (select 1 from auth.users u
                    where u.id = auth.uid()
                      and right(regexp_replace(coalesce(u.phone, ''), '\D', '', 'g'), 8) = t.last8))
  limit 20;
$function$;

do $mig$
declare d text := pg_get_functiondef('public.guard_admin_request_insert()'::regprocedure); n text;
begin
  n := replace(d, $x$
  -- «طلب حذف الحساب» يرسله صاحبه فقط — حتى من الإدارة (20261129130000)
  if new.request_type = 'account_delete'
     and (new.member_id is distinct from new.requester_id
          or (new.requester_id is distinct from me and new.requester_id is distinct from my_profile)) then
    raise exception 'طلب حذف الحساب يرسله صاحب الحساب نفسه' using errcode = '42501', hint = 'not_self_request';
  end if;$x$, '');
  if n = d then raise exception 'guard_admin_request_insert: النص المرقّع غير موجود'; end if;
  execute n;
end $mig$;

drop policy if exists photos_read_members on storage.objects;
create policy photos_read_members on storage.objects
  for select to authenticated
  using ((bucket_id = ANY (ARRAY['avatars'::text, 'gallery'::text, 'news'::text, 'family-gallery'::text, 'stories'::text]))
         AND (( SELECT is_approved_member() AS is_approved_member) OR ( SELECT is_team(auth.uid()) AS is_team)
              OR (owner_id = (( SELECT auth.uid() AS uid))::text)
              OR ((bucket_id = 'avatars'::text) AND (avatar_target_id(name) = ANY (ARRAY[( SELECT auth.uid() AS uid), ( SELECT current_profile_id() AS current_profile_id)])))));
drop function if exists public.storage_avatar_hidden(text);

create or replace view public.members_masked as
 WITH me AS MATERIALIZED (
         SELECT auth.uid() AS uid,
            current_profile_id() AS pid,
            (COALESCE(current_user_role(), ''::text) = ANY (ARRAY['owner'::text, 'admin'::text])) AS team,
            is_approved_member() AS approved,
            member_access_allows('member_details.contact'::text) AS contact_ok,
            (COALESCE(my_member_category(), ''::text) = ANY (ARRAY['incomplete'::text, 'limited'::text])) AS restricted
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
            WHEN ((COALESCE(p.is_photo_hidden, false) = false) OR (p.id = me.uid) OR (p.id = me.pid) OR me.team) THEN p.photo_url
            ELSE NULL::text
        END AS photo_url,
    p.is_phone_hidden,
    p.is_hidden_from_tree,
    p.sort_order,
    p.bio_json,
    p.sons_ids,
    p.status,
    p.created_at,
    p.is_married,
        CASE
            WHEN ((COALESCE(p.is_photo_hidden, false) = false) OR (p.id = me.uid) OR (p.id = me.pid) OR me.team) THEN p.avatar_url
            ELSE NULL::text
        END AS avatar_url,
    p.bio,
    p.is_approved,
    p.is_admin,
    p.is_phone_verified,
    p.is_birth_date_hidden,
    p.cover_url,
    p.badge_enabled,
    p.gender,
    p.updated_by,
    p.updated_at,
    p.is_hr_member,
    p.hr_status,
        CASE
            WHEN (COALESCE(p.activity_visible, true) OR (p.id = me.uid) OR (p.id = me.pid) OR me.team) THEN p.last_seen_at
            ELSE NULL::timestamp with time zone
        END AS last_seen_at,
        CASE
            WHEN ((p.id = me.uid) OR (p.id = me.pid) OR me.team) THEN p.registration_platform
            ELSE NULL::text
        END AS registration_platform,
    p.username,
        CASE
            WHEN (COALESCE(p.activity_visible, true) OR (p.id = me.uid) OR (p.id = me.pid) OR me.team) THEN p.last_active_at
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
   FROM (profiles p
     CROSS JOIN me)
  WHERE ((me.uid IS NOT NULL) AND ((p.id = me.uid) OR me.approved));

do $mig$
declare t text;
begin
  foreach t in array array['news', 'news_comments', 'news_likes', 'news_poll_votes', 'projects', 'diwaniyas', 'family_archive'] loop
    execute format('drop policy if exists %I on public.%I', t || '_approved_members_only', t);
  end loop;
end $mig$;

do $mig$
declare d text := pg_get_functiondef('public.member_access_allows(text)'::regprocedure); n text;
begin
  n := replace(d, $x$  if v_cat = 'staff' or p_key is null then return true; end if;
  if private.member_access_protected(p_key) then return true; end if;
  -- بلا فئة = غير معتمد (بلا ملف، معلّق، مجمّد، محذوف): لا شيء خارج البلاغ والحظر (20261129130000)
  if v_cat is null then return false; end if;$x$,
$x$  if v_cat is null or v_cat = 'staff' or p_key is null then return true; end if;
  if private.member_access_protected(p_key) then return true; end if;$x$);
  if n = d then raise exception 'member_access_allows: النص المرقّع غير موجود'; end if;
  execute n;
end $mig$;
