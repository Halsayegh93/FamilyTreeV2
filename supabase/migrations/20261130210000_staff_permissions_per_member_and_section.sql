-- صلاحيات فريق الإدارة لكل قسم (حسب الدور) أو لكل عضو بعينه — قرار المالك ٢٠٢٦-١١-٣٠.
-- مسودة (لم تُطبَّق). التراجع: supabase/rollback/20261130210000_staff_permissions_per_member_and_section_rollback.sql
--
-- ١) الصلاحية ثنائية: edit («مسموح») أو none («غير مسموح») — لا «يرى فقط». كل read في admin_role_matrix (القيمة
--    والافتراضي) يصير edit مرة واحدة هنا. قدرات الأدوار (canApprove… وحرّاس السيرفر الأخرى) تبقى تحدّ ما يقدر عليه الدور.
-- ٢) الأربعة التي كانت للمالك وحده تُفتح بالجدول أو بالعضو: team.sms «رسائل رمز الدخول» · team.devices «الأجهزة» ·
--    team.registration «التسجيل والمنع» · app.settings «إعدادات التطبيق» (ومعه قسم app). السيرفر يفرضها فعلاً.
-- ٣) يبقى للمالك وحده مهما كان: محرّر الصلاحيات (admin_role_matrix، الصلاحيات الفردية، member_category_access*، وكل مفتاح
--    في private.is_protected_config_key)، الأدوار والفريق، حذف المالك أو دوره، رسالة الاختبار في kwtsms-admin،
--    حظر رقم المالك أو أحد الفريق، فكّ أجهزة المالك، وحدّ أجهزة المالك (owner_max_devices).
-- ٤) القاعدة: private.staff_level(عضو، مفتاح) = المالك (نشط) edit · غير الفريق النشط none · الفريق: الاستثناء الفردي وإلا
--    قيمة الدور في الجدول (value ثم default_value) وإلا none. الخانة items.<قسم>.<…> تمرّ فقط إن كان قسمها (البادئة قبل
--    النقطة: inbox/family/occasions/metrics/team/app) edit أيضاً؛ خانات today.* بلا قسم.
-- ٥) الدوال الطويلة تُبدَّل فيها أسطر الحارس فقط (private.ft_swap_def): يتأكد أن الدالة على السيرفر هي نفسها وقت كتابة
--    الترحيل (md5) وأن كل نص مبدَّل موجود مرة واحدة، وإلا يتوقف الترحيل كله.

-- ═══ أدوات مؤقتة (تُحذف آخر الملف) ═══
create or replace function private.ft_swap_def(p_fn regprocedure, p_md5_before text, p_from text[], p_to text[],
                                               p_md5_after text default null)
returns void
language plpgsql
set search_path to ''
as $function$
declare
  v_def text := pg_get_functiondef(p_fn);
  i int;
  n int;
begin
  if p_md5_before is not null and md5(v_def) <> p_md5_before then
    raise exception '% تغيّرت على السيرفر بعد كتابة هذا الملف (md5 الآن %) — راجعها قبل التطبيق', p_fn, md5(v_def);
  end if;
  for i in 1 .. coalesce(array_length(p_from, 1), 0) loop
    n := (length(v_def) - length(replace(v_def, p_from[i], ''))) / length(p_from[i]);
    if n <> 1 then
      raise exception '%: النص المطلوب تبديله موجود % مرة (المتوقع مرة واحدة): %', p_fn, n, p_from[i];
    end if;
    v_def := replace(v_def, p_from[i], p_to[i]);
  end loop;
  execute v_def;
  if p_md5_after is not null and md5(pg_get_functiondef(p_fn)) <> p_md5_after then
    raise exception '%: بعد التبديل لا تطابق النسخة المحفوظة (md5 %)', p_fn, md5(pg_get_functiondef(p_fn));
  end if;
end;
$function$;
revoke all on function private.ft_swap_def(regprocedure, text, text[], text[], text) from public;

-- ═══ ١) القوائم (مصدر واحد للخانات) ═══
create or replace function private.admin_matrix_areas()
returns text[] language sql immutable set search_path to ''
as $function$
  select array['inbox', 'family', 'occasions', 'metrics', 'team', 'app'];
$function$;

create or replace function private.admin_matrix_items()
returns text[] language sql immutable set search_path to ''
as $function$
  select array[
    'today.attention', 'today.census', 'today.system_status', 'today.megaphone',
    'inbox.messages', 'inbox.photos', 'inbox.approval_settings',
    'occasions.upcoming', 'occasions.announce', 'occasions.cards', 'occasions.published',
    'metrics.family', 'metrics.approvals',
    'team.members', 'team.usage', 'team.sms', 'team.registration', 'team.devices',
    'app.settings'];
$function$;

-- مفاتيح app_config التي تحدد الصلاحيات أو تحمل معرّفات حسابات: للمالك وحده ولو كان «إعدادات التطبيق» مسموحاً.
-- النمط احتياط لمفاتيح مستقبلية (role / permission / access / …_ids).
create or replace function private.is_protected_config_key(p_key text)
returns boolean language sql immutable set search_path to ''
as $function$
  select p_key is null
      or p_key = any (array['admin_role_matrix', 'member_category_access', 'member_category_access_defaults',
                            'daughter_sons_locked_sections', 'outside_member_locked_sections',
                            'review_account_ids', 'device_limit_exempt_ids'])
      or p_key ~ '(role|permission|access|_ids$)';
$function$;

-- حساب (معرّف ملف، أو معرّف دخول مربوط بملف عبر app_metadata.profile_id) دوره من القائمة
create or replace function private.account_has_role(p_id uuid, p_roles text[])
returns boolean language sql stable set search_path to ''
as $function$
  select p_id is not null and (
    exists (select 1 from public.profiles p where p.id = p_id and p.role = any (p_roles))
    or exists (select 1 from auth.users u
                 join public.profiles p on p.id::text = u.raw_app_meta_data ->> 'profile_id'
                where u.id = p_id and p.role = any (p_roles)));
$function$;

-- رقم يخص المالك أو أحد فريق الإدارة (في الملف أو في حساب الدخول)
create or replace function private.phone_is_privileged(p_phone text)
returns boolean language sql stable set search_path to ''
as $function$
  select exists (select 1 from public.profiles p
                  where p.role in ('owner', 'admin', 'monitor', 'supervisor')
                    and public.phones_match_suffix(p.phone_number, p_phone))
      or exists (select 1 from auth.users u
                  where public.phones_match_suffix(u.phone, p_phone)
                    and private.account_has_role(u.id, array['owner', 'admin', 'monitor', 'supervisor']));
$function$;

revoke all on function private.admin_matrix_areas() from public;
revoke all on function private.admin_matrix_items() from public;
revoke all on function private.is_protected_config_key(text) from public;
revoke all on function private.account_has_role(uuid, text[]) from public;
revoke all on function private.phone_is_privileged(text) from public;

-- ═══ ٢) الصلاحيات الفردية ═══
create table if not exists public.admin_member_permissions (
  member_id  uuid not null references public.profiles(id) on delete cascade,
  path       text not null,
  value      text not null,
  updated_by uuid references public.profiles(id) on delete set null,
  updated_at timestamptz not null default now(),
  primary key (member_id, path),
  constraint admin_member_permissions_path_check
    check (path ~ '^(areas\.[a-z_]+|items\.[a-z_]+\.[a-z_]+|attention_fourth)$'),
  constraint admin_member_permissions_value_check
    check ((path = 'attention_fourth' and value in ('messages', 'tree_issues', 'reports'))
        or (path <> 'attention_fourth' and value in ('edit', 'none')))
);
comment on table public.admin_member_permissions is
  'استثناء فردي فوق جدول الأدوار (admin_role_matrix) لعضو في فريق الإدارة. الكتابة عبر set_admin_member_permission (المالك) فقط.';

alter table public.admin_member_permissions enable row level security;
revoke all on table public.admin_member_permissions from anon, authenticated;
grant select on table public.admin_member_permissions to authenticated;

drop policy if exists admin_member_permissions_select on public.admin_member_permissions;
create policy admin_member_permissions_select on public.admin_member_permissions
  for select to authenticated
  using ((select public.current_user_role()) = 'owner' or member_id = (select public.current_profile_id()));
-- بلا سياسات INSERT/UPDATE/DELETE: الكتابة من الدالة وحدها

-- تغيّر الدور يمسح الاستثناءات (اختيرت للدور السابق)
create or replace function private.admin_member_permissions_reset()
returns trigger language plpgsql security definer set search_path to ''
as $function$
begin
  delete from public.admin_member_permissions o where o.member_id = new.id;
  return null;
end;
$function$;
revoke all on function private.admin_member_permissions_reset() from public;

drop trigger if exists trg_zz_admin_member_permissions_reset on public.profiles;
create trigger trg_zz_admin_member_permissions_reset
  after update of role on public.profiles
  for each row when (old.role is distinct from new.role)
  execute function private.admin_member_permissions_reset();

-- ═══ ٣) القاعدة ═══
-- خانة واحدة: الاستثناء الفردي ثم قيمة الدور ثم الافتراضي؛ أي قيمة غير edit = none (يُغلق عند الشك)
create or replace function private.staff_cell(p_profile uuid, p_role text, p_group text, p_key text)
returns text language sql stable set search_path to ''
as $function$
  select case coalesce(
           (select o.value from public.admin_member_permissions o
             where o.member_id = p_profile and o.path = p_group || '.' || p_key),
           (select c.value -> p_role -> p_group ->> p_key from public.app_config c where c.key = 'admin_role_matrix'),
           (select c.default_value -> p_role -> p_group ->> p_key from public.app_config c where c.key = 'admin_role_matrix'))
         when 'edit' then 'edit' else 'none' end;
$function$;

create or replace function private.staff_level(p_profile uuid, p_key text)
returns text language plpgsql stable set search_path to ''
as $function$
declare
  v_role   text;
  v_status text;
  v_area   text;
  v_level  text;
begin
  if p_key is null or not (p_key = any (private.admin_matrix_areas()) or p_key = any (private.admin_matrix_items())) then
    raise exception 'مفتاح صلاحية غير معروف: %', coalesce(p_key, '') using errcode = '22023', hint = 'bad_value';
  end if;
  select p.role, p.status into v_role, v_status from public.profiles p where p.id = p_profile;
  if v_status is distinct from 'active' then
    return 'none';
  end if;
  if v_role = 'owner' then
    return 'edit';
  end if;
  if v_role is null or v_role not in ('admin', 'monitor', 'supervisor') then
    return 'none';
  end if;
  if p_key = any (private.admin_matrix_areas()) then
    return private.staff_cell(p_profile, v_role, 'areas', p_key);
  end if;
  v_level := private.staff_cell(p_profile, v_role, 'items', p_key);
  v_area := split_part(p_key, '.', 1);
  if v_level = 'edit' and v_area = any (private.admin_matrix_areas()) then
    v_level := private.staff_cell(p_profile, v_role, 'areas', v_area);
  end if;
  return v_level;
end;
$function$;
revoke all on function private.staff_cell(uuid, text, text, text) from public;
revoke all on function private.staff_level(uuid, text) from public;

-- للمستخدم الحالي. «read» و«edit» يمرّان معاً حين يكون المستوى الفعلي edit (الصلاحية ثنائية) — الاسمان يبقيان لوضوح الحرّاس
create or replace function public.staff_allows(p_key text, p_level text)
returns boolean language plpgsql stable security definer set search_path to ''
as $function$
begin
  if p_level is null or p_level not in ('read', 'edit') then
    raise exception 'مستوى غير معروف: %', coalesce(p_level, '') using errcode = '22023', hint = 'bad_value';
  end if;
  return private.staff_level(public.current_profile_id(), p_key) = 'edit';
end;
$function$;

-- نفسها مع صاحب الصف: غير المالك لا يمسّ صفوف المالك (أجهزته)
create or replace function public.staff_allows_member(p_key text, p_level text, p_member uuid)
returns boolean language sql stable security definer set search_path to ''
as $function$
  select public.staff_allows(p_key, p_level)
     and (coalesce(public.current_user_role(), '') = 'owner'
          or not private.account_has_role(p_member, array['owner']));
$function$;

revoke all on function public.staff_allows(text, text) from public;
revoke all on function public.staff_allows_member(text, text, uuid) from public;
grant execute on function public.staff_allows(text, text) to anon, authenticated, service_role;
grant execute on function public.staff_allows_member(text, text, uuid) to anon, authenticated, service_role;

-- {member_id, role, overrides: {areas, items, attention_fourth}, effective: {areas, items}}
create or replace function private.admin_permissions_json(p_member uuid)
returns jsonb language sql stable set search_path to ''
as $function$
  select jsonb_build_object(
    'member_id', p_member,
    'role', (select case when p.status = 'active' then p.role else p.status end from public.profiles p where p.id = p_member),
    'overrides', jsonb_strip_nulls(jsonb_build_object(
       'areas', (select jsonb_object_agg(substr(o.path, 7), o.value) from public.admin_member_permissions o
                  where o.member_id = p_member and o.path like 'areas.%'),
       'items', (select jsonb_object_agg(substr(o.path, 7), o.value) from public.admin_member_permissions o
                  where o.member_id = p_member and o.path like 'items.%'),
       'attention_fourth', (select o.value from public.admin_member_permissions o
                             where o.member_id = p_member and o.path = 'attention_fourth'))),
    'effective', jsonb_build_object(
       'areas', (select jsonb_object_agg(a, private.staff_level(p_member, a)) from unnest(private.admin_matrix_areas()) a),
       'items', (select jsonb_object_agg(i, private.staff_level(p_member, i)) from unnest(private.admin_matrix_items()) i)));
$function$;
revoke all on function private.admin_permissions_json(uuid) from public;

-- للتطبيقات: استثناءاتي (بشكل صفّ الدور في الجدول لتُدمج فوقه) والمستوى الفعلي لكل قسم وخانة من السيرفر
create or replace function public.my_admin_permissions()
returns jsonb language sql stable security definer set search_path to ''
as $function$
  select private.admin_permissions_json(public.current_profile_id());
$function$;
revoke all on function public.my_admin_permissions() from public, anon;
grant execute on function public.my_admin_permissions() to authenticated, service_role;

-- المالك فقط. p_path: {'areas','<قسم>'} | {'items','<خانة>'} | {'attention_fourth'}. p_value null = يرجع لقيمة الدور.
create or replace function public.set_admin_member_permission(p_member uuid, p_path text[], p_value text)
returns jsonb language plpgsql security definer set search_path to ''
as $function$
declare
  v_role   text;
  v_status text;
  v_path   text;
begin
  if coalesce(public.current_user_role(), '') <> 'owner' then
    raise exception 'تعديل الصلاحيات للمالك فقط' using errcode = '42501', hint = 'not_allowed';
  end if;
  select p.role, p.status into v_role, v_status from public.profiles p where p.id = p_member for share;
  if not found then
    raise exception 'العضو غير موجود' using errcode = 'P0002', hint = 'not_found';
  end if;
  if v_role = 'owner' then
    raise exception 'المالك له كل الصلاحيات دائماً — لا صلاحيات فردية له' using errcode = '22023', hint = 'owner_always_full';
  end if;
  if v_role is null or v_role not in ('admin', 'monitor', 'supervisor') or v_status is distinct from 'active' then
    raise exception 'الصلاحيات الفردية لفريق الإدارة النشط فقط' using errcode = '22023', hint = 'not_staff';
  end if;
  if p_path is null or not (
       (array_length(p_path, 1) = 2 and p_path[1] = 'areas' and p_path[2] = any (private.admin_matrix_areas()))
    or (array_length(p_path, 1) = 2 and p_path[1] = 'items' and p_path[2] = any (private.admin_matrix_items()))
    or (array_length(p_path, 1) = 1 and p_path[1] = 'attention_fourth')) then
    raise exception 'خانة غير معروفة' using errcode = '22023', hint = 'bad_value';
  end if;
  if p_value is not null then
    if p_path[1] = 'attention_fourth' then
      if p_value not in ('messages', 'tree_issues', 'reports') then
        raise exception 'قيمة غير معروفة' using errcode = '22023', hint = 'bad_value';
      end if;
    elsif p_value not in ('edit', 'none') then
      raise exception 'قيمة غير معروفة (مسموح edit أو غير مسموح none)' using errcode = '22023', hint = 'bad_value';
    end if;
  end if;

  v_path := array_to_string(p_path, '.');
  if p_value is null then
    delete from public.admin_member_permissions o where o.member_id = p_member and o.path = v_path;
  else
    insert into public.admin_member_permissions as o (member_id, path, value, updated_by, updated_at)
    values (p_member, v_path, p_value,
            (select p.id from public.profiles p where p.id = public.current_profile_id()), now())
    on conflict (member_id, path) do update
      set value = excluded.value, updated_by = excluded.updated_by, updated_at = excluded.updated_at;
  end if;
  return private.admin_permissions_json(p_member);
end;
$function$;
revoke all on function public.set_admin_member_permission(uuid, text[], text) from public, anon;
grant execute on function public.set_admin_member_permission(uuid, text[], text) to authenticated, service_role;

-- ═══ ٤) الجدول: قيم ثنائية بلا سقف «للمالك وحده» ═══
create or replace function private.admin_role_matrix_problem(p jsonb)
 returns text
 language plpgsql
 immutable
 set search_path to ''
as $function$
declare
  v_role  text;
  v_row   jsonb;
  v_key   text;
  v_val   jsonb;
  v_areas constant text[] := private.admin_matrix_areas();
  v_items constant text[] := private.admin_matrix_items();
begin
  if p is null or jsonb_typeof(p) <> 'object' then
    return 'الجدول يجب أن يكون كائناً بالأدوار';
  end if;
  for v_role, v_row in select * from jsonb_each(p) loop
    if v_role not in ('admin', 'monitor', 'supervisor') then
      return 'دور غير معروف في الجدول: ' || v_role || ' (المالكان دائماً كل شي ولا يدخلان الجدول)';
    end if;
    if jsonb_typeof(v_row) <> 'object' then
      return 'صفّ ' || v_role || ' يجب أن يكون كائناً';
    end if;
    for v_key in select jsonb_object_keys(v_row) loop
      if v_key not in ('areas', 'items', 'attention_fourth') then
        return 'مفتاح غير معروف في صفّ ' || v_role || ': ' || v_key;
      end if;
    end loop;
    if v_row ? 'attention_fourth'
       and coalesce(v_row ->> 'attention_fourth', '') not in ('messages', 'tree_issues', 'reports') then
      return 'الرقم الرابع لـ' || v_role || ' يجب أن يكون messages أو tree_issues أو reports';
    end if;
    if v_row ? 'areas' then
      if jsonb_typeof(v_row -> 'areas') <> 'object' then return 'أقسام ' || v_role || ' يجب أن تكون كائناً'; end if;
      for v_key, v_val in select * from jsonb_each(v_row -> 'areas') loop
        if not (v_key = any (v_areas)) then return 'قسم غير معروف: ' || v_key; end if;
        if jsonb_typeof(v_val) <> 'string' or (v_val #>> '{}') not in ('edit', 'none') then
          return 'قيمة ' || v_role || '.' || v_key || ' يجب أن تكون edit (مسموح) أو none (غير مسموح)';
        end if;
      end loop;
    end if;
    if v_row ? 'items' then
      if jsonb_typeof(v_row -> 'items') <> 'object' then return 'خانات ' || v_role || ' يجب أن تكون كائناً'; end if;
      for v_key, v_val in select * from jsonb_each(v_row -> 'items') loop
        if not (v_key = any (v_items)) then return 'خانة غير معروفة: ' || v_key; end if;
        if jsonb_typeof(v_val) <> 'string' or (v_val #>> '{}') not in ('edit', 'none') then
          return 'قيمة ' || v_role || '.' || v_key || ' يجب أن تكون edit (مسموح) أو none (غير مسموح)';
        end if;
      end loop;
    end if;
  end loop;
  return null;
end;
$function$;

-- تحويل مرة واحدة: read ← edit في القيمة والافتراضي. يتوقف إن تغيّر الجدول بعد كتابة الملف (نسخته في ملف التراجع).
do $do$
declare
  v_pre constant jsonb := '{"admin": {"areas": {"app": "none", "team": "read", "inbox": "edit", "family": "edit", "metrics": "read", "occasions": "edit"}, "items": {"team.sms": "none", "team.usage": "read", "app.settings": "none", "inbox.photos": "edit", "team.devices": "none", "team.members": "read", "today.census": "read", "inbox.messages": "edit", "metrics.family": "read", "occasions.cards": "edit", "today.attention": "read", "today.megaphone": "edit", "metrics.approvals": "read", "team.registration": "none", "occasions.announce": "edit", "occasions.upcoming": "edit", "occasions.published": "read", "today.system_status": "none", "inbox.approval_settings": "read"}, "attention_fourth": "messages"}, "monitor": {"areas": {"app": "none", "team": "none", "inbox": "edit", "family": "edit", "metrics": "read", "occasions": "read"}, "items": {"team.sms": "none", "team.usage": "none", "app.settings": "none", "inbox.photos": "edit", "team.devices": "none", "team.members": "none", "today.census": "read", "inbox.messages": "none", "metrics.family": "read", "occasions.cards": "none", "today.attention": "read", "today.megaphone": "none", "metrics.approvals": "none", "team.registration": "none", "occasions.announce": "none", "occasions.upcoming": "read", "occasions.published": "none", "today.system_status": "none", "inbox.approval_settings": "none"}, "attention_fourth": "tree_issues"}, "supervisor": {"areas": {"app": "none", "team": "none", "inbox": "edit", "family": "none", "metrics": "none", "occasions": "edit"}, "items": {"team.sms": "none", "team.usage": "none", "app.settings": "none", "inbox.photos": "none", "team.devices": "none", "team.members": "none", "today.census": "none", "inbox.messages": "none", "metrics.family": "none", "occasions.cards": "edit", "today.attention": "read", "today.megaphone": "none", "metrics.approvals": "none", "team.registration": "none", "occasions.announce": "none", "occasions.upcoming": "read", "occasions.published": "none", "today.system_status": "none", "inbox.approval_settings": "none"}, "attention_fourth": "reports"}}';
  r public.app_config%rowtype;
begin
  select * into r from public.app_config c where c.key = 'admin_role_matrix' for update;
  if not found then
    raise exception 'admin_role_matrix غير موجود';
  end if;
  if r.value is distinct from v_pre or r.default_value is distinct from v_pre then
    raise exception 'admin_role_matrix تغيّر بعد كتابة هذا الترحيل — حدّث النسخة المحفوظة هنا وفي ملف التراجع أولاً';
  end if;
  update public.app_config c
     set value = replace(c.value::text, '"read"', '"edit"')::jsonb,
         default_value = replace(c.default_value::text, '"read"', '"edit"')::jsonb,
         updated_at = now()
   where c.key = 'admin_role_matrix'
  returning * into r;
  if r.value::text like '%"read"%' or r.default_value::text like '%"read"%' then
    raise exception 'بقي read في admin_role_matrix بعد التحويل';
  end if;
end;
$do$;

-- خانة واحدة في «صلاحيات الأدوار»: edit أو none فقط (الرقم الرابع كما هو). المالك وحده كما كانت.
select private.ft_swap_def('public.set_admin_role_matrix_cell(text,text[],text)', '313ea1f36130a4a31d834f6eef4add74',
  array[$o$elsif p_value is null or p_value not in ('edit', 'read', 'none') then$o$],
  array[$n$elsif p_value is null or p_value not in ('edit', 'none') then$n$]);

-- ═══ ٥) الحرّاس — الدوال ═══
-- team.sms «رسائل رمز الدخول»: القراءة read، والمسح edit. sms_login_attempts يبقي الأرقام كاملة للمالك وحده (v_full).
select private.ft_swap_def('public.sms_admin_overview()', '44717166708f194699111ae8015105d4',
  array[$o$if coalesce(public.current_user_role(), '') <> 'owner' then$o$],
  array[$n$if not public.staff_allows('team.sms', 'read') then$n$]);
select private.ft_swap_def('public.sms_balance_status()', '8a834fa22040ffa955620c81c0e5302a',
  array[$o$if coalesce(public.current_user_role(), '') <> 'owner' then$o$],
  array[$n$if not public.staff_allows('team.sms', 'read') then$n$]);
select private.ft_swap_def('public.sms_login_attempts(integer)', 'd3e54ef42284aafea523df14eb841b6e',
  array[$o$if coalesce(v_role, '') <> 'owner' then$o$],
  array[$n$if not public.staff_allows('team.sms', 'read') then$n$]);
select private.ft_swap_def('public.owner_sms_login_details(text,integer,bigint)', '9c2be4130cb29f8237c028621c79d181',
  array[$o$if coalesce(public.current_user_role(), '') <> 'owner' then$o$],
  array[$n$if not public.staff_allows('team.sms', 'read') then$n$]);
select private.ft_swap_def('public.sms_settings_schema()', '8bbb4207695be790362aa6b0614e75ad',
  array[$o$if coalesce(public.current_user_role(), '') <> 'owner' then$o$],
  array[$n$if not public.staff_allows('team.sms', 'read') then$n$]);
select private.ft_swap_def('public.owner_clear_number_messages(text)', '8d59acacf885a5e941769ed9539ce5bd',
  array[$o$if coalesce(public.current_user_role(), '') <> 'owner' then$o$],
  array[$n$if not public.staff_allows('team.sms', 'edit') then$n$]);

-- app.settings «إعدادات التطبيق»: set_app_config لغير المالك = مفتاح غير محمي، و(إعدادات التطبيق مسموحة، أو مفتاح من
-- فئة sms ورسائل رمز الدخول مسموحة — صفحة «حماية الدخول» تكتبها).
select private.ft_swap_def('public.set_app_config(text,jsonb)', '4d7a97a469a816c9423d1e32b7df534d',
  array[$o$  if coalesce(public.current_user_role(), '') <> 'owner' then
    raise exception 'تعديل إعدادات التطبيق للمالك فقط' using errcode = '42501', hint = 'not_allowed';
  end if;$o$,
        $o$  v_new := case when p_value is null$o$],
  array[$n$  if coalesce(public.current_user_role(), '') <> 'owner' then
    if private.is_protected_config_key(p_key) then
      raise exception 'هذا الإعداد يحدد الصلاحيات — تعديله للمالك وحده' using errcode = '42501', hint = 'owner_only_key';
    end if;
    if not (public.staff_allows('app.settings', 'edit') or public.staff_allows('team.sms', 'edit')) then
      raise exception 'تعديل إعدادات التطبيق ليس ضمن صلاحياتك' using errcode = '42501', hint = 'not_allowed';
    end if;
  end if;$n$,
        $n$  if coalesce(public.current_user_role(), '') <> 'owner' and not public.staff_allows('app.settings', 'edit')
     and not (r.category = 'sms' and public.staff_allows('team.sms', 'edit')) then
    raise exception 'تعديل إعدادات التطبيق ليس ضمن صلاحياتك' using errcode = '42501', hint = 'not_allowed';
  end if;
  v_new := case when p_value is null$n$]);

-- app_config(): الوصف (meta) والفئات لمن «إعدادات التطبيق» مسموحة له، و locked_keys = المفاتيح المحمية لغير المالك
select private.ft_swap_def('public.app_config()', '2accad570c8136787b96603415b8ae65',
  array[$o$  if v_role = 'owner' then
    v_out := v_out || jsonb_build_object(
      'can_edit', v_role = 'owner',$o$],
  array[$n$  if v_role = 'owner' or (v_role in ('admin', 'monitor', 'supervisor') and public.staff_allows('app.settings', 'read')) then
    v_out := v_out || jsonb_build_object(
      'can_edit', public.staff_allows('app.settings', 'edit'),
      'locked_keys', case when v_role = 'owner' then '[]'::jsonb
                          else (select coalesce(jsonb_agg(k.key order by k.key), '[]'::jsonb)
                                  from public.app_config k where private.is_protected_config_key(k.key)) end,$n$]);

select private.ft_swap_def('public.set_update_policy(jsonb)', '0451c99ffa7794a5b38d63bcbcf5dc25',
  array[$o$if coalesce(public.current_user_role(), '') <> 'owner' then
    raise exception '«فرض التحديث» للمالك فقط'$o$],
  array[$n$if not public.staff_allows('app.settings', 'edit') then
    raise exception '«فرض التحديث» ليس ضمن صلاحياتك'$n$]);
select private.ft_swap_def('public.update_policy_admin()', '0776ace9d317ea4c525724615d69e585',
  array[$o$if coalesce(public.current_user_role(), '') <> 'owner' then
    raise exception '«فرض التحديث» للمالك فقط'$o$],
  array[$n$if not public.staff_allows('app.settings', 'read') then
    raise exception '«فرض التحديث» ليس ضمن صلاحياتك'$n$]);
-- «النسخ عند الأعضاء» صفحة اطلاع في قسم التطبيق: قسم app نفسه
select private.ft_swap_def('public.app_build_overview(integer)', '83ae6517a301b0193d04089e32bce53c',
  array[$o$if coalesce(public.current_user_role(), '') <> 'owner' then
    raise exception '«النسخ عند الأعضاء» للمالك فقط'$o$],
  array[$n$if not public.staff_allows('app', 'read') then
    raise exception '«النسخ عند الأعضاء» ليس ضمن صلاحياتك'$n$]);
select private.ft_swap_def('public.delete_content_category(uuid)', 'a3ad7d8d8fd99f1a111f5b9c591e99b9',
  array[$o$if coalesce(public.current_user_role(), '') <> 'owner' then$o$],
  array[$n$if not public.staff_allows('app.settings', 'edit') then$n$]);

-- حساب مراجعة أبل: review_account_ids مفتاح محمي (المالك وحده يحدد الحسابات)، وغير المالك لا يقفل/ينظّف حساب المالك أو الفريق
select private.ft_swap_def('public.set_review_account_access(boolean)', 'f467a8f67c7b7841fb6e4480a17d30d5',
  array[$o$if coalesce(public.current_user_role(), '') <> 'owner' then
    raise exception 'owner only'$o$,
        $o$   where id = any(public.review_account_ids());$o$],
  array[$n$if not public.staff_allows('app.settings', 'edit') then
    raise exception 'not allowed'$n$,
        $n$   where id = any(public.review_account_ids())
     and (coalesce(public.current_user_role(), '') = 'owner'
          or not private.account_has_role(id, array['owner', 'admin', 'monitor', 'supervisor']));$n$]);
select private.ft_swap_def('public.review_account_list()', 'd0834d2135bc3099e40eed08a783e210',
  array[$o$select case when coalesce(public.current_user_role(), '') = 'owner' then$o$],
  array[$n$select case when public.staff_allows('app.settings', 'read') then$n$]);
select private.ft_swap_def('public.review_account_cleanup(integer)', '8a1db5d11cbc5ad76747c567665e046b',
  array[$o$  if auth.uid() is not null and coalesce(public.current_user_role(), '') <> 'owner' then
    raise exception 'owner only' using errcode = '42501';
  end if;$o$],
  array[$n$  if auth.uid() is not null and not public.staff_allows('app.settings', 'edit') then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if auth.uid() is not null and coalesce(public.current_user_role(), '') <> 'owner' then
    ids := array(select x from unnest(ids) x
                  where not private.account_has_role(x, array['owner', 'admin', 'monitor', 'supervisor']));
  end if;$n$]);

-- ═══ ٦) الحرّاس — الجداول ═══
-- app_settings: صف واحد لأقسام مختلفة؛ السياسة تسمح لمن عنده أي من الأربعة، والمشغّل يفحص كل عمود تغيّر (كتابة مباشرة
-- من التطبيق فقط — داخل دوال SECURITY DEFINER لها حارسها). sms_sender للخدمة وحدها كما كان (trg_app_settings_sms_sender_guard).
create or replace function private.app_settings_staff_guard()
returns trigger language plpgsql set search_path to ''
as $function$
declare
  v_new jsonb := to_jsonb(new);
  v_old jsonb := to_jsonb(old);
  v_col text;
  v_key text;
begin
  if current_user not in ('anon', 'authenticated') or coalesce(public.current_user_role(), '') = 'owner' then
    return new;
  end if;
  for v_col in select k from jsonb_object_keys(v_new) k where (v_new -> k) is distinct from (v_old -> k) loop
    continue when v_col in ('updated_at', 'updated_by');
    v_key := case
      when v_col in ('sms_low_threshold', 'sms_urgent_threshold', 'sms_low_repeat_hours', 'sms_urgent_repeat_hours',
                     'sms_wait_seconds', 'sms_per_number_hour', 'sms_all_hour', 'login_attempts_retention_days')
        then 'team.sms'
      when v_col in ('allow_new_registrations', 'allow_web_registrations') then 'team.registration'
      when v_col = 'max_devices_per_user' then 'team.devices'
      when v_col in ('id', 'sms_sender') or v_col like 'owner\_%' then null   -- للمالك وحده
      else 'app.settings'
    end;
    if v_key is null or not public.staff_allows(v_key, 'edit') then
      raise exception 'تعديل «%» ليس ضمن صلاحياتك', v_col using errcode = '42501', hint = 'not_allowed';
    end if;
  end loop;
  return new;
end;
$function$;
revoke all on function private.app_settings_staff_guard() from public;

drop trigger if exists trg_app_settings_staff_guard on public.app_settings;
create trigger trg_app_settings_staff_guard
  before update on public.app_settings
  for each row execute function private.app_settings_staff_guard();

alter policy "Owner can update app_settings" on public.app_settings
  using ((select public.staff_allows('app.settings', 'edit')) or (select public.staff_allows('team.sms', 'edit'))
         or (select public.staff_allows('team.registration', 'edit')) or (select public.staff_allows('team.devices', 'edit')))
  with check ((select public.staff_allows('app.settings', 'edit')) or (select public.staff_allows('team.sms', 'edit'))
              or (select public.staff_allows('team.registration', 'edit')) or (select public.staff_allows('team.devices', 'edit')));
alter policy app_settings_meta_write_owner on public.app_settings_meta
  using ((select public.staff_allows('app.settings', 'edit')))
  with check ((select public.staff_allows('app.settings', 'edit')));
alter policy app_config_history_owner_read on public.app_config_history
  using ((select public.staff_allows('app.settings', 'read')));
alter policy content_categories_insert_owner on public.content_categories
  with check ((select public.staff_allows('app.settings', 'edit')));
alter policy content_categories_update_owner on public.content_categories
  using ((select public.staff_allows('app.settings', 'edit')))
  with check ((select public.staff_allows('app.settings', 'edit')));
alter policy family_names_write on public.family_names
  using ((select public.staff_allows('app.settings', 'edit')))
  with check ((select public.staff_allows('app.settings', 'edit')));

-- team.registration «التسجيل والمنع»: القراءة read، والحظر/فكّه edit. حظر رقم يجمّد صاحبه (freeze_member_on_ban)،
-- فغير المالك لا يحظر رقم المالك أو أحد الفريق (تغيير في الفريق = للمالك وحده).
create or replace function private.banned_phones_staff_guard()
returns trigger language plpgsql security definer set search_path to ''
as $function$
begin
  if auth.uid() is null or coalesce(public.current_user_role(), '') = 'owner' then
    return new;
  end if;
  if new.is_active is not false and private.phone_is_privileged(new.phone_number) then
    raise exception 'رقم المالك أو أحد فريق الإدارة لا يحظره إلا المالك' using errcode = '42501', hint = 'protected_phone';
  end if;
  return new;
end;
$function$;
revoke all on function private.banned_phones_staff_guard() from public;

drop trigger if exists trg_banned_phones_staff_guard on public.banned_phones;
create trigger trg_banned_phones_staff_guard
  before insert or update on public.banned_phones
  for each row execute function private.banned_phones_staff_guard();

alter policy banned_phones_select on public.banned_phones
  using ((select public.staff_allows('team.registration', 'read')));
alter policy banned_phones_insert on public.banned_phones
  with check ((select public.staff_allows('team.registration', 'edit')));
alter policy banned_phones_update on public.banned_phones
  using ((select public.staff_allows('team.registration', 'edit')));
alter policy banned_phones_delete on public.banned_phones
  using ((select public.staff_allows('team.registration', 'edit')));

-- team.devices «الأجهزة»: صفوف العضو نفسه كما كانت؛ القراءة read؛ الحذف وفكّ الجهاز edit ولا يمسّ أجهزة المالك
alter policy device_tokens_select_self_or_owner on public.device_tokens
  using ((member_id = (select auth.uid())) or (select public.staff_allows('team.devices', 'read')));
alter policy device_tokens_owner_delete on public.device_tokens
  using (public.staff_allows_member('team.devices', 'edit', member_id));
alter policy device_revocations_select on public.device_revocations
  using ((member_id = (select auth.uid())) or (select public.staff_allows('team.devices', 'read')));
alter policy device_revocations_delete on public.device_revocations
  using ((member_id = (select auth.uid())) or public.staff_allows_member('team.devices', 'edit', member_id));
alter policy device_revocations_insert_owner on public.device_revocations
  with check (public.staff_allows_member('team.devices', 'edit', member_id));
alter policy device_revocations_update_owner on public.device_revocations
  using (public.staff_allows_member('team.devices', 'edit', member_id))
  with check (public.staff_allows_member('team.devices', 'edit', member_id));

drop function private.ft_swap_def(regprocedure, text, text[], text[], text);

notify pgrst, 'reload schema';
