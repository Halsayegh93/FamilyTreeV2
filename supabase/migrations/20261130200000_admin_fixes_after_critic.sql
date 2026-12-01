-- إصلاحات المنتقد على عمل ٢٠٢٦-١١-٣٠ (الإدارة):
-- ١) ختم «من أخفاه» عند الإضافة أيضاً (كان من يضيف سجلاً مخفياً يكتب `hidden_by` باسم غيره)، والتجاوز للصيانة بلا مستخدم
--    فقط (`auth.uid()` فارغ) — شرط `current_user` لا يعمل داخل SECURITY DEFINER.
-- ٢) `hidden_members_report()`: بلا حسابات التجربة (`private.test_viewers`)، و«بطلب من» بمعرّف صاحب الطلب
--    (`requested_by`) لا بالاسم، ومن طلب قريب من وقت الإخفاء فقط (إخفاء يدوي بعد إظهار لا يُنسب لطلب قديم).
-- ٣) `set_admin_role_matrix_cell(p_role, p_path, p_value)`: محرّر «صلاحيات الأدوار» يغيّر خانة واحدة على السيرفر بقفل
--    الصف — كان التطبيق يرسل الجدول كاملاً من ذاكرته فيمسح ما لم يُحمَّل أو يلغي تعديل المالك الثاني.
-- التراجع: supabase/rollback/20261130200000_admin_fixes_after_critic_rollback.sql

-- ١) الختم
create or replace function public.profiles_hidden_stamp()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
begin
  -- صيانة الترحيل وحدها (بلا مستخدم) تكتب الختم كما هو
  if auth.uid() is null and coalesce(current_setting('family.hidden_backfill', true), '') = 'on' then
    return new;
  end if;
  if tg_op = 'INSERT' then
    if coalesce(new.is_hidden_from_tree, false) then
      new.hidden_by := public.current_profile_id();
      new.hidden_at := now();
    else
      new.hidden_by := null;
      new.hidden_at := null;
    end if;
    return new;
  end if;
  if new.is_hidden_from_tree is not distinct from old.is_hidden_from_tree then
    new.hidden_by := old.hidden_by;
    new.hidden_at := old.hidden_at;
    return new;
  end if;
  if coalesce(new.is_hidden_from_tree, false) then
    new.hidden_by := public.current_profile_id();
    new.hidden_at := now();
  else
    new.hidden_by := null;
    new.hidden_at := null;
  end if;
  return new;
end;
$function$;

drop trigger if exists trg_profiles_hidden_stamp on public.profiles;
create trigger trg_profiles_hidden_stamp
  before insert or update of is_hidden_from_tree, hidden_by, hidden_at on public.profiles
  for each row execute function public.profiles_hidden_stamp();

-- ٢) القائمة
drop function if exists public.hidden_members_report();
create function public.hidden_members_report()
returns table (
  id uuid,
  tree text,
  full_name text,
  gender text,
  is_deceased boolean,
  hidden_at timestamptz,
  hidden_by uuid,
  hidden_by_name text,
  hidden_by_family boolean,
  requested_by uuid,
  requested_by_name text,
  requested_at timestamptz
)
language plpgsql
stable
security definer
set search_path to ''
as $function$
begin
  if coalesce(public.current_user_role(), '') not in ('owner', 'admin', 'monitor') then
    raise exception 'not_allowed' using errcode = '42501', hint = 'not_allowed';
  end if;

  return query
  with req as (
    select distinct on (lower((r.details::jsonb) ->> 'targetMemberId'))
           lower((r.details::jsonb) ->> 'targetMemberId') as target,
           r.member_id as requester,
           r.created_at as asked_at,
           coalesce(r.replied_at, r.approved_at, r.created_at) as decided_at
      from public.admin_requests r
     where r.request_type = 'tree_edit'
       and r.status = 'approved'
       and r.details ~ '^\s*\{'
       and (r.details::jsonb) ->> 'action' = 'delete'
     order by lower((r.details::jsonb) ->> 'targetMemberId'), coalesce(r.replied_at, r.approved_at, r.created_at) desc
  )
  select p.id, 'men'::text, p.full_name, p.gender, coalesce(p.is_deceased, false),
         p.hidden_at, p.hidden_by, hb.full_name, false,
         rq.id, rq.full_name, req.asked_at
    from public.profiles p
    left join public.profiles hb on hb.id = p.hidden_by
    left join req on req.target = p.id::text
                 and (p.hidden_at is null or req.decided_at between p.hidden_at - interval '1 hour' and p.hidden_at + interval '1 hour')
    left join public.profiles rq on rq.id = req.requester
   where coalesce(p.is_hidden_from_tree, false)
     and p.role is distinct from 'pending'
     and coalesce(lower(p.gender), '') <> 'female'
     and btrim(coalesce(p.full_name, '')) not in ('', 'بدون اسم')
     and not exists (select 1 from public.daughter_son_lineage d where d.profile_id = p.id)
     and not exists (select 1 from private.test_records t where t.id = p.id)
     and not exists (select 1 from private.test_viewers v where v.id = p.id)
  union all
  select w.id, 'women'::text, w.full_name, w.gender, coalesce(w.is_deceased, false),
         w.hidden_at, w.hidden_by, hb.full_name, coalesce(w.hidden_by_family, false),
         rq.id, rq.full_name, req.asked_at
    from public.women_members w
    left join public.profiles hb on hb.id = w.hidden_by
    left join req on req.target = w.id::text
                 and (w.hidden_at is null or req.decided_at between w.hidden_at - interval '1 hour' and w.hidden_at + interval '1 hour')
    left join public.profiles rq on rq.id = req.requester
   where coalesce(w.is_hidden_from_tree, false)
     and btrim(coalesce(w.full_name, '')) <> ''
     and not exists (select 1 from private.test_records t where t.id = w.id)
     and not exists (select 1 from private.test_viewers v where v.id = w.id)
   order by 6 desc nulls last, 3;
end;
$function$;

revoke all on function public.hidden_members_report() from public, anon;
grant execute on function public.hidden_members_report() to authenticated;

-- ٣) خانة واحدة في «صلاحيات الأدوار»
-- p_role: admin | monitor | supervisor
-- p_path: {'areas','<area>'} | {'items','<item>'} | {'attention_fourth'}
-- p_value: edit | read | none (و messages | tree_issues | reports لـ attention_fourth)
-- يرجع الجدول الكامل بعد التعديل (القيمة كما يرجعها `set_app_config`). القيود والسقف (التطبيق للمالك) يفحصها
-- `private.app_config_problem` وحارس `trg_app_config_role_matrix_guard` كما في `set_app_config`.
create or replace function public.set_admin_role_matrix_cell(p_role text, p_path text[], p_value text)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  r     public.app_config%rowtype;
  v     jsonb;
  v_msg text;
begin
  if coalesce(public.current_user_role(), '') <> 'owner' then
    raise exception 'تعديل إعدادات التطبيق للمالك فقط' using errcode = '42501', hint = 'not_allowed';
  end if;
  if p_role is null or p_role not in ('admin', 'monitor', 'supervisor') then
    raise exception 'دور غير معروف' using errcode = '22023', hint = 'bad_value';
  end if;
  if p_path is null or not (
       (array_length(p_path, 1) = 2 and p_path[1] in ('areas', 'items') and coalesce(p_path[2], '') <> '')
       or (array_length(p_path, 1) = 1 and p_path[1] = 'attention_fourth')) then
    raise exception 'خانة غير معروفة' using errcode = '22023', hint = 'bad_value';
  end if;
  if p_path[1] = 'attention_fourth' then
    if p_value is null or p_value not in ('messages', 'tree_issues', 'reports') then
      raise exception 'قيمة غير معروفة' using errcode = '22023', hint = 'bad_value';
    end if;
  elsif p_value is null or p_value not in ('edit', 'read', 'none') then
    raise exception 'قيمة غير معروفة' using errcode = '22023', hint = 'bad_value';
  end if;

  select * into r from public.app_config c where c.key = 'admin_role_matrix' for update;
  if not found then
    raise exception 'إعداد غير معروف: admin_role_matrix' using errcode = 'P0002', hint = 'unknown_key';
  end if;

  v := coalesce(r.value, r.default_value, '{}'::jsonb);
  if jsonb_typeof(v -> p_role) is distinct from 'object' then
    v := jsonb_set(v, array[p_role], '{}'::jsonb, true);
  end if;
  if array_length(p_path, 1) = 2 and jsonb_typeof(v -> p_role -> p_path[1]) is distinct from 'object' then
    v := jsonb_set(v, array[p_role, p_path[1]], '{}'::jsonb, true);
  end if;
  v := jsonb_set(v, array[p_role] || p_path, to_jsonb(p_value), true);

  v_msg := private.app_config_problem(r.kind, v, r.min_value, r.max_value, r.max_length, r.rules);
  if v_msg is not null then
    raise exception '%', v_msg using errcode = '22023', hint = 'bad_value';
  end if;

  update public.app_config c
     set value = v, updated_at = now(),
         updated_by = (select p.id from public.profiles p where p.id = public.current_profile_id())
   where c.key = 'admin_role_matrix'
  returning * into r;
  return jsonb_build_object('key', r.key, 'value', r.value, 'default_value', r.default_value,
                            'is_default', r.value = r.default_value, 'updated_at', r.updated_at, 'updated_by', r.updated_by);
end;
$function$;

revoke all on function public.set_admin_role_matrix_cell(text, text[], text) from public, anon;
grant execute on function public.set_admin_role_matrix_cell(text, text[], text) to authenticated;
