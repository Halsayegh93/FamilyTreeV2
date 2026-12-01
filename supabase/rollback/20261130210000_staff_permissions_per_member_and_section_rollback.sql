-- تراجع 20261130210000_staff_permissions_per_member_and_section: يعيد كل دالة وسياسة كما كانت حيّة ٢٠٢٦-١١-٣٠ حرفياً،
-- ويعيد admin_role_matrix (القيمة والافتراضي) بـ read كما كان، ويحذف الجدول والدوال الجديدة.
-- • الدوال المبدَّلة أسطرها: يُعكس التبديل ثم يُفحص md5 الناتج مقابل md5 النسخة الحية وقت كتابة الترحيل
--   (pg_get_functiondef) — أي فرق يوقف التراجع كله (يعني أن أحداً عدّل الدالة بعد الترحيل؛ راجعها يدوياً).
-- • الاستثناءات الفردية (admin_member_permissions) تُحذف مع الجدول — لا تُستعاد.
-- • الترتيب مهم: السياسات أولاً (تعتمد على staff_allows)، ثم المشغّلات، ثم الدوال، ثم فاحص الجدول القديم قبل إعادة read.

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
    raise exception '% تغيّرت على السيرفر (md5 الآن %) — راجعها قبل التراجع', p_fn, md5(v_def);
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
    raise exception '%: بعد التراجع لا تطابق النسخة الحية المحفوظة (md5 % والمتوقع %)', p_fn,
      md5(pg_get_functiondef(p_fn)), p_md5_after;
  end if;
end;
$function$;
revoke all on function private.ft_swap_def(regprocedure, text, text[], text[], text) from public;

-- ═══ ١) السياسات كما كانت ═══
alter policy "Owner can update app_settings" on public.app_settings
  using (public.current_user_role() = 'owner'::text)
  with check (public.current_user_role() = 'owner'::text);
alter policy app_settings_meta_write_owner on public.app_settings_meta
  using (public.current_user_role() = 'owner'::text)
  with check (public.current_user_role() = 'owner'::text);
alter policy app_config_history_owner_read on public.app_config_history
  using (coalesce(public.current_user_role(), ''::text) = 'owner'::text);
alter policy content_categories_insert_owner on public.content_categories
  with check (public.current_user_role() = 'owner'::text);
alter policy content_categories_update_owner on public.content_categories
  using (public.current_user_role() = 'owner'::text)
  with check (public.current_user_role() = 'owner'::text);
alter policy family_names_write on public.family_names
  using (public.current_user_role() = 'owner'::text)
  with check (public.current_user_role() = 'owner'::text);
alter policy banned_phones_select on public.banned_phones
  using (public.current_user_role() = 'owner'::text);
alter policy banned_phones_insert on public.banned_phones
  with check (public.current_user_role() = 'owner'::text);
alter policy banned_phones_update on public.banned_phones
  using (public.current_user_role() = 'owner'::text);
alter policy banned_phones_delete on public.banned_phones
  using (public.current_user_role() = 'owner'::text);
alter policy device_tokens_select_self_or_owner on public.device_tokens
  using ((member_id = (select auth.uid() as uid)) or (public.current_user_role() = 'owner'::text));
alter policy device_tokens_owner_delete on public.device_tokens
  using (public.current_user_role() = 'owner'::text);
alter policy device_revocations_select on public.device_revocations
  using ((member_id = (select auth.uid() as uid)) or (public.current_user_role() = 'owner'::text));
alter policy device_revocations_delete on public.device_revocations
  using ((member_id = (select auth.uid() as uid)) or (public.current_user_role() = 'owner'::text));
alter policy device_revocations_insert_owner on public.device_revocations
  with check (public.current_user_role() = 'owner'::text);
alter policy device_revocations_update_owner on public.device_revocations
  using (public.current_user_role() = 'owner'::text)
  with check (public.current_user_role() = 'owner'::text);

-- ═══ ٢) المشغّلات الجديدة ═══
drop trigger if exists trg_banned_phones_staff_guard on public.banned_phones;
drop trigger if exists trg_app_settings_staff_guard on public.app_settings;
drop trigger if exists trg_zz_admin_member_permissions_reset on public.profiles;
drop function if exists private.banned_phones_staff_guard();
drop function if exists private.app_settings_staff_guard();
drop function if exists private.admin_member_permissions_reset();

-- ═══ ٣) الدوال المبدَّلة أسطرها — عكس التبديل + md5 النسخة الحية ═══
select private.ft_swap_def('public.sms_admin_overview()', null,
  array[$n$if not public.staff_allows('team.sms', 'read') then$n$],
  array[$o$if coalesce(public.current_user_role(), '') <> 'owner' then$o$], '44717166708f194699111ae8015105d4');
select private.ft_swap_def('public.sms_balance_status()', null,
  array[$n$if not public.staff_allows('team.sms', 'read') then$n$],
  array[$o$if coalesce(public.current_user_role(), '') <> 'owner' then$o$], '8a834fa22040ffa955620c81c0e5302a');
select private.ft_swap_def('public.sms_login_attempts(integer)', null,
  array[$n$if not public.staff_allows('team.sms', 'read') then$n$],
  array[$o$if coalesce(v_role, '') <> 'owner' then$o$], 'd3e54ef42284aafea523df14eb841b6e');
select private.ft_swap_def('public.owner_sms_login_details(text,integer,bigint)', null,
  array[$n$if not public.staff_allows('team.sms', 'read') then$n$],
  array[$o$if coalesce(public.current_user_role(), '') <> 'owner' then$o$], '9c2be4130cb29f8237c028621c79d181');
select private.ft_swap_def('public.sms_settings_schema()', null,
  array[$n$if not public.staff_allows('team.sms', 'read') then$n$],
  array[$o$if coalesce(public.current_user_role(), '') <> 'owner' then$o$], '8bbb4207695be790362aa6b0614e75ad');
select private.ft_swap_def('public.owner_clear_number_messages(text)', null,
  array[$n$if not public.staff_allows('team.sms', 'edit') then$n$],
  array[$o$if coalesce(public.current_user_role(), '') <> 'owner' then$o$], '8d59acacf885a5e941769ed9539ce5bd');

select private.ft_swap_def('public.set_app_config(text,jsonb)', null,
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
  v_new := case when p_value is null$n$],
  array[$o$  if coalesce(public.current_user_role(), '') <> 'owner' then
    raise exception 'تعديل إعدادات التطبيق للمالك فقط' using errcode = '42501', hint = 'not_allowed';
  end if;$o$,
        $o$  v_new := case when p_value is null$o$], '4d7a97a469a816c9423d1e32b7df534d');

select private.ft_swap_def('public.app_config()', null,
  array[$n$  if v_role = 'owner' or (v_role in ('admin', 'monitor', 'supervisor') and public.staff_allows('app.settings', 'read')) then
    v_out := v_out || jsonb_build_object(
      'can_edit', public.staff_allows('app.settings', 'edit'),
      'locked_keys', case when v_role = 'owner' then '[]'::jsonb
                          else (select coalesce(jsonb_agg(k.key order by k.key), '[]'::jsonb)
                                  from public.app_config k where private.is_protected_config_key(k.key)) end,$n$],
  array[$o$  if v_role = 'owner' then
    v_out := v_out || jsonb_build_object(
      'can_edit', v_role = 'owner',$o$], '2accad570c8136787b96603415b8ae65');

select private.ft_swap_def('public.set_update_policy(jsonb)', null,
  array[$n$if not public.staff_allows('app.settings', 'edit') then
    raise exception '«فرض التحديث» ليس ضمن صلاحياتك'$n$],
  array[$o$if coalesce(public.current_user_role(), '') <> 'owner' then
    raise exception '«فرض التحديث» للمالك فقط'$o$], '0451c99ffa7794a5b38d63bcbcf5dc25');
select private.ft_swap_def('public.update_policy_admin()', null,
  array[$n$if not public.staff_allows('app.settings', 'read') then
    raise exception '«فرض التحديث» ليس ضمن صلاحياتك'$n$],
  array[$o$if coalesce(public.current_user_role(), '') <> 'owner' then
    raise exception '«فرض التحديث» للمالك فقط'$o$], '0776ace9d317ea4c525724615d69e585');
select private.ft_swap_def('public.app_build_overview(integer)', null,
  array[$n$if not public.staff_allows('app', 'read') then
    raise exception '«النسخ عند الأعضاء» ليس ضمن صلاحياتك'$n$],
  array[$o$if coalesce(public.current_user_role(), '') <> 'owner' then
    raise exception '«النسخ عند الأعضاء» للمالك فقط'$o$], '83ae6517a301b0193d04089e32bce53c');
select private.ft_swap_def('public.delete_content_category(uuid)', null,
  array[$n$if not public.staff_allows('app.settings', 'edit') then$n$],
  array[$o$if coalesce(public.current_user_role(), '') <> 'owner' then$o$], 'a3ad7d8d8fd99f1a111f5b9c591e99b9');

select private.ft_swap_def('public.set_review_account_access(boolean)', null,
  array[$n$if not public.staff_allows('app.settings', 'edit') then
    raise exception 'not allowed'$n$,
        $n$   where id = any(public.review_account_ids())
     and (coalesce(public.current_user_role(), '') = 'owner'
          or not private.account_has_role(id, array['owner', 'admin', 'monitor', 'supervisor']));$n$],
  array[$o$if coalesce(public.current_user_role(), '') <> 'owner' then
    raise exception 'owner only'$o$,
        $o$   where id = any(public.review_account_ids());$o$], 'f467a8f67c7b7841fb6e4480a17d30d5');
select private.ft_swap_def('public.review_account_list()', null,
  array[$n$select case when public.staff_allows('app.settings', 'read') then$n$],
  array[$o$select case when coalesce(public.current_user_role(), '') = 'owner' then$o$], 'd0834d2135bc3099e40eed08a783e210');
select private.ft_swap_def('public.review_account_cleanup(integer)', null,
  array[$n$  if auth.uid() is not null and not public.staff_allows('app.settings', 'edit') then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if auth.uid() is not null and coalesce(public.current_user_role(), '') <> 'owner' then
    ids := array(select x from unnest(ids) x
                  where not private.account_has_role(x, array['owner', 'admin', 'monitor', 'supervisor']));
  end if;$n$],
  array[$o$  if auth.uid() is not null and coalesce(public.current_user_role(), '') <> 'owner' then
    raise exception 'owner only' using errcode = '42501';
  end if;$o$], '8a1db5d11cbc5ad76747c567665e046b');

select private.ft_swap_def('public.set_admin_role_matrix_cell(text,text[],text)', null,
  array[$n$elsif p_value is null or p_value not in ('edit', 'none') then$n$],
  array[$o$elsif p_value is null or p_value not in ('edit', 'read', 'none') then$o$], '313ea1f36130a4a31d834f6eef4add74');

-- ═══ ٤) فاحص الجدول كما كان (بالسقف و read) — قبل إعادة القيم ═══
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
  v_areas constant text[] := array['inbox', 'family', 'occasions', 'metrics', 'team', 'app'];
  v_items constant text[] := array[
    'today.attention', 'today.census', 'today.system_status', 'today.megaphone',
    'inbox.messages', 'inbox.photos', 'inbox.approval_settings',
    'occasions.upcoming', 'occasions.announce', 'occasions.cards', 'occasions.published',
    'metrics.family', 'metrics.approvals',
    'team.members', 'team.usage', 'team.sms', 'team.registration', 'team.devices',
    'app.settings'];
  v_owner_only constant text[] := array['app.settings', 'team.sms', 'team.registration', 'team.devices'];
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
        if jsonb_typeof(v_val) <> 'string' or (v_val #>> '{}') not in ('edit', 'read', 'none') then
          return 'قيمة ' || v_role || '.' || v_key || ' يجب أن تكون edit أو read أو none';
        end if;
        if v_key = 'app' and (v_val #>> '{}') <> 'none' then
          return 'قسم «التطبيق» للمالك وحده — لا يُفتح لـ' || v_role;
        end if;
      end loop;
    end if;
    if v_row ? 'items' then
      if jsonb_typeof(v_row -> 'items') <> 'object' then return 'خانات ' || v_role || ' يجب أن تكون كائناً'; end if;
      for v_key, v_val in select * from jsonb_each(v_row -> 'items') loop
        if not (v_key = any (v_items)) then return 'خانة غير معروفة: ' || v_key; end if;
        if jsonb_typeof(v_val) <> 'string' or (v_val #>> '{}') not in ('edit', 'read', 'none') then
          return 'قيمة ' || v_role || '.' || v_key || ' يجب أن تكون edit أو read أو none';
        end if;
        if v_key = any (v_owner_only) and (v_val #>> '{}') <> 'none' then
          return v_key || ' يحرسه السيرفر للمالك وحده — لا يُفتح لـ' || v_role;
        end if;
      end loop;
    end if;
  end loop;
  return null;
end;
$function$;

do $do$
begin
  if md5(pg_get_functiondef('private.admin_role_matrix_problem(jsonb)'::regprocedure)) <> '7690f93a648f909147cc1732d2a17840' then
    raise exception 'admin_role_matrix_problem بعد التراجع لا يطابق النسخة الحية المحفوظة';
  end if;
end;
$do$;

-- ═══ ٥) admin_role_matrix كما كان قبل التحويل (القيمة = الافتراضي، ٢٠٢٦-١١-٣٠) ═══
do $do$
declare
  v_pre constant jsonb := '{"admin": {"areas": {"app": "none", "team": "read", "inbox": "edit", "family": "edit", "metrics": "read", "occasions": "edit"}, "items": {"team.sms": "none", "team.usage": "read", "app.settings": "none", "inbox.photos": "edit", "team.devices": "none", "team.members": "read", "today.census": "read", "inbox.messages": "edit", "metrics.family": "read", "occasions.cards": "edit", "today.attention": "read", "today.megaphone": "edit", "metrics.approvals": "read", "team.registration": "none", "occasions.announce": "edit", "occasions.upcoming": "edit", "occasions.published": "read", "today.system_status": "none", "inbox.approval_settings": "read"}, "attention_fourth": "messages"}, "monitor": {"areas": {"app": "none", "team": "none", "inbox": "edit", "family": "edit", "metrics": "read", "occasions": "read"}, "items": {"team.sms": "none", "team.usage": "none", "app.settings": "none", "inbox.photos": "edit", "team.devices": "none", "team.members": "none", "today.census": "read", "inbox.messages": "none", "metrics.family": "read", "occasions.cards": "none", "today.attention": "read", "today.megaphone": "none", "metrics.approvals": "none", "team.registration": "none", "occasions.announce": "none", "occasions.upcoming": "read", "occasions.published": "none", "today.system_status": "none", "inbox.approval_settings": "none"}, "attention_fourth": "tree_issues"}, "supervisor": {"areas": {"app": "none", "team": "none", "inbox": "edit", "family": "none", "metrics": "none", "occasions": "edit"}, "items": {"team.sms": "none", "team.usage": "none", "app.settings": "none", "inbox.photos": "none", "team.devices": "none", "team.members": "none", "today.census": "none", "inbox.messages": "none", "metrics.family": "none", "occasions.cards": "edit", "today.attention": "read", "today.megaphone": "none", "metrics.approvals": "none", "team.registration": "none", "occasions.announce": "none", "occasions.upcoming": "read", "occasions.published": "none", "today.system_status": "none", "inbox.approval_settings": "none"}, "attention_fourth": "reports"}}';
begin
  update public.app_config c
     set value = v_pre, default_value = v_pre, updated_at = now()
   where c.key = 'admin_role_matrix';
  if not found then
    raise exception 'admin_role_matrix غير موجود';
  end if;
end;
$do$;

-- ═══ ٦) الجديد ═══
drop function if exists public.set_admin_member_permission(uuid, text[], text);
drop function if exists public.my_admin_permissions();
drop function if exists public.staff_allows_member(text, text, uuid);
drop function if exists public.staff_allows(text, text);
drop function if exists private.admin_permissions_json(uuid);
drop function if exists private.staff_level(uuid, text);
drop function if exists private.staff_cell(uuid, text, text, text);
drop function if exists private.phone_is_privileged(text);
drop function if exists private.account_has_role(uuid, text[]);
drop function if exists private.is_protected_config_key(text);
drop function if exists private.admin_matrix_items();
drop function if exists private.admin_matrix_areas();
drop table if exists public.admin_member_permissions;

drop function private.ft_swap_def(regprocedure, text, text[], text[], text);

notify pgrst, 'reload schema';
