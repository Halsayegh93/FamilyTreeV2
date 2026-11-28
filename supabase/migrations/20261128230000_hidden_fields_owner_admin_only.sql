-- مطبَّق على الحي ٢٠٢٦-١١-٢٨ بعد تجربة begin…raise exception 'TRIAL' (قرار المالك «المراقب و المشرف ما يشوف»).
-- الأرقام والمواليد والصور المخفية وبقية حقول «الفريق» في members_masked = المالك والمدير فقط (كانت is_team:
-- المالك والمدير والمراقب والمشرف). ومعها كل ما يكشف المخفي لغيرهما:
--   • get_member_phone: الرقم المخفي للمالك والمدير وصاحبه فقط.
--   • app_usage_members («الاستخدام»): الرقم المخفي يرجع فارغاً لغير المالك والمدير.
--   • notify_member_change: إشعار «تعديل بيانات» للمراقب والمشرف يكتب «مخفي» مكان قبل/بعد الرقم أو الميلاد
--     لعضو أخفاهما (المالك والمدير يرون القيم كما كانت).
-- حارس الحفظ: المراقب يعدّل الأعضاء فيرى المخفي فارغاً؛ trg_aa_profiles_keep_masked يُبقي القيمة القديمة إذا كتب
-- غير المالك/المدير (ولغير صاحب الملف) فارغاً فوق رقم/ميلاد/صورة مخفية أو فوق البريد ومنصة التسجيل.
-- شجرة النساء لا استثناء فيها للفريق (20261128221000 يفرغ الميلاد المخفي للجميع).

create or replace view public.members_masked as
 WITH me AS MATERIALIZED (
         SELECT auth.uid() AS uid,
            current_profile_id() AS pid,
            (COALESCE(current_user_role(), ''::text) = ANY (ARRAY['owner'::text, 'admin'::text])) AS team,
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

create or replace function private.notif_mask_hidden(p_details jsonb, p_row jsonb, p_women boolean, p_recipient uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select case
    when p_women or p_details is null or jsonb_typeof(p_details -> 'changes') is distinct from 'array'
      or exists (select 1 from public.profiles r where r.id = p_recipient and r.role in ('owner','admin')) then p_details
    when not (coalesce((p_row ->> 'is_phone_hidden')::boolean, false) or coalesce((p_row ->> 'is_birth_date_hidden')::boolean, false)) then p_details
    else jsonb_set(p_details, '{changes}', coalesce((
      select jsonb_agg(case
        when c ->> 'field' = 'phone_number' and coalesce((p_row ->> 'is_phone_hidden')::boolean, false)
          then c || '{"before": "مخفي", "after": "مخفي"}'::jsonb
        when c ->> 'field' = 'birth_date' and coalesce((p_row ->> 'is_birth_date_hidden')::boolean, false)
          then c || '{"before": "مخفي", "after": "مخفي"}'::jsonb
        else c end order by o)
      from jsonb_array_elements(p_details -> 'changes') with ordinality as e(c, o)), '[]'::jsonb))
  end;
$$;
revoke all on function private.notif_mask_hidden(jsonb, jsonb, boolean, uuid) from public, anon, authenticated;

do $fn$
declare d text; n text;
begin
  d := pg_get_functiondef('public.notify_member_change()'::regprocedure);
  n := replace(d, $o$values (admin_id, v_title, v_body, 'admin_edit', v_actor, false, v_details, case when$o$,
                  $o$values (admin_id, v_title, v_body, 'admin_edit', v_actor, false, private.notif_mask_hidden(v_details, v_row, v_women, admin_id), case when$o$);
  if n = d then raise exception 'notify_member_change: snippet not found'; end if;
  execute n;

  d := pg_get_functiondef('public.get_member_phone(uuid)'::regprocedure);
  n := replace(d, $o$public.current_user_role() in ('owner','admin','monitor','supervisor')$o$, $o$public.current_user_role() in ('owner','admin')$o$);
  if n = d then raise exception 'get_member_phone: snippet not found'; end if;
  execute n;

  d := pg_get_functiondef('public.app_usage_members(text)'::regprocedure);
  n := replace(d, $o$select p.id, p.full_name, p.phone_number,$o$, $o$select p.id, p.full_name, p.phone_number, p.is_phone_hidden,$o$);
  n := replace(n, $o$select id, full_name, phone_number, last_seen$o$,
                  $o$select id, full_name, case when not coalesce(is_phone_hidden, false) or public.current_user_role() in ('owner','admin') then phone_number end, last_seen$o$);
  if n = d or position('is_phone_hidden, false) or public.current_user_role()' in n) = 0 then raise exception 'app_usage_members: snippet not found'; end if;
  execute n;
end $fn$;

-- SECURITY INVOKER عمداً: current_user = 'authenticated' يميّز كتابة التطبيقات (داخل definer يصير المالك postgres).
create or replace function private.trg_profiles_keep_masked()
returns trigger language plpgsql security invoker set search_path = '' as $$
begin
  if current_user = 'authenticated'
     and coalesce(public.current_user_role(), '') not in ('owner', 'admin')
     and new.id is distinct from public.current_profile_id()
     and new.id is distinct from auth.uid() then
    if coalesce(old.is_phone_hidden, false) and new.phone_number is null and old.phone_number is not null then
      new.phone_number := old.phone_number;
    end if;
    if coalesce(old.is_birth_date_hidden, false) and new.birth_date is null and old.birth_date is not null then
      new.birth_date := old.birth_date;
    end if;
    if coalesce(old.is_photo_hidden, false) then
      if new.photo_url is null and old.photo_url is not null then new.photo_url := old.photo_url; end if;
      if new.avatar_url is null and old.avatar_url is not null then new.avatar_url := old.avatar_url; end if;
    end if;
    if new.email is null and old.email is not null then new.email := old.email; end if;
    if new.registration_platform is null and old.registration_platform is not null then
      new.registration_platform := old.registration_platform;
    end if;
  end if;
  return new;
end;
$$;
revoke all on function private.trg_profiles_keep_masked() from public, anon, authenticated;

drop trigger if exists trg_aa_profiles_keep_masked on public.profiles;
create trigger trg_aa_profiles_keep_masked
  before update on public.profiles
  for each row execute function private.trg_profiles_keep_masked();
