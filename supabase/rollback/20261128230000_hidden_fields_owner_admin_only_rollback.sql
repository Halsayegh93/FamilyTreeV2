-- التراجع عن 20261128230000_hidden_fields_owner_admin_only — يعيد الحي كما كان قبله حرفياً:
-- members_masked بـ team = is_team(auth.uid()) OR is_team(current_profile_id()) (حالة 20261128220000)،
-- والدوال الثلاث بنصّها السابق (استبدال عكسي)، وحذف الحارس ودالة القناع.
drop trigger if exists trg_aa_profiles_keep_masked on public.profiles;
drop function if exists private.trg_profiles_keep_masked();

do $fn$
declare d text; n text;
begin
  d := pg_get_functiondef('public.notify_member_change()'::regprocedure);
  n := replace(d, $o$private.notif_mask_hidden(v_details, v_row, v_women, admin_id)$o$, $o$v_details$o$);
  if n = d then raise exception 'notify_member_change: snippet not found'; end if;
  execute n;

  d := pg_get_functiondef('public.get_member_phone(uuid)'::regprocedure);
  n := replace(d, $o$public.current_user_role() in ('owner','admin') or not r.hidden$o$, $o$public.current_user_role() in ('owner','admin','monitor','supervisor') or not r.hidden$o$);
  if n = d then raise exception 'get_member_phone: snippet not found'; end if;
  execute n;

  d := pg_get_functiondef('public.app_usage_members(text)'::regprocedure);
  n := replace(d, $o$select p.id, p.full_name, p.phone_number, p.is_phone_hidden,$o$, $o$select p.id, p.full_name, p.phone_number,$o$);
  n := replace(n, $o$select id, full_name, case when not coalesce(is_phone_hidden, false) or public.current_user_role() in ('owner','admin') then phone_number end, last_seen$o$,
                  $o$select id, full_name, phone_number, last_seen$o$);
  if n = d then raise exception 'app_usage_members: snippet not found'; end if;
  execute n;
end $fn$;

drop function if exists private.notif_mask_hidden(jsonb, jsonb, boolean, uuid);

create or replace view public.members_masked as
 WITH me AS MATERIALIZED (
         SELECT auth.uid() AS uid,
            current_profile_id() AS pid,
            (is_team(auth.uid()) OR is_team(current_profile_id())) AS team,
            is_approved_member() AS approved,
            member_access_allows('member_details.contact'::text) AS contact_ok,
            COALESCE(my_member_category(), ''::text) = ANY (ARRAY['incomplete'::text, 'limited'::text]) AS restricted
        )
 SELECT p.id,
    p.first_name,
    p.full_name,
        CASE
            WHEN COALESCE(p.is_phone_hidden, false) = false AND me.contact_ok AND NOT me.restricted OR p.id = me.uid OR p.id = me.pid OR me.team THEN p.phone_number
            ELSE NULL::text
        END AS phone_number,
        CASE
            WHEN COALESCE(p.is_birth_date_hidden, false) = false AND NOT me.restricted OR p.id = me.uid OR p.id = me.pid OR me.team THEN p.birth_date
            ELSE NULL::date
        END AS birth_date,
    p.death_date,
    p.is_deceased,
    p.role,
    p.father_id,
        CASE
            WHEN COALESCE(p.is_photo_hidden, false) = false OR p.id = me.uid OR p.id = me.pid OR me.team THEN p.photo_url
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
            WHEN COALESCE(p.is_photo_hidden, false) = false OR p.id = me.uid OR p.id = me.pid OR me.team THEN p.avatar_url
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
            WHEN COALESCE(p.activity_visible, true) OR p.id = me.uid OR p.id = me.pid OR me.team THEN p.last_seen_at
            ELSE NULL::timestamp with time zone
        END AS last_seen_at,
        CASE
            WHEN p.id = me.uid OR p.id = me.pid OR me.team THEN p.registration_platform
            ELSE NULL::text
        END AS registration_platform,
    p.username,
        CASE
            WHEN COALESCE(p.activity_visible, true) OR p.id = me.uid OR p.id = me.pid OR me.team THEN p.last_active_at
            ELSE NULL::timestamp with time zone
        END AS last_active_at,
        CASE
            WHEN p.id = me.uid OR p.id = me.pid OR me.team THEN p.current_screen
            ELSE NULL::text
        END AS current_screen,
        CASE
            WHEN p.id = me.uid OR p.id = me.pid OR me.team THEN p.current_screen_source
            ELSE NULL::text
        END AS current_screen_source,
        CASE
            WHEN p.id = me.uid OR me.team THEN p.email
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
   FROM profiles p
     CROSS JOIN me
  WHERE me.uid IS NOT NULL AND (p.id = me.uid OR me.approved);
