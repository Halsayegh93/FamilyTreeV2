-- تراجع 20261201150000_women_relative_requests — يعيد التعريفات الحية قبل الترحيل حرفياً (pg_get_functiondef ٢٠٢٦-١٢-٠١)
-- ثم يحذف الدالتين الجديدتين. md5(pg_get_functiondef) بعد التراجع يجب أن يساوي:
--   private.apply_women_request(jsonb,text)                     c0a72ad2f0091088dd92b3e6558299f5
--   private.women_request_problem(jsonb,uuid,uuid[])            19ec546f29e78afa26f62ed186139659
--   public.add_self_wife(text,boolean)                          ca84f85f8b47fa94397c77faffa68300
--   public.add_self_mother(text)                                03e1b21a03341605af3e9066d0913edf
--   public.women_family_set_husband(uuid,text,boolean,boolean)  df86747d41a34b3f490fa1cfff1665fd
--   private.assert_admin_request_decider(uuid,text)             dbcdcf7a0a927059db8024a33cab5431
--   public.guard_admin_request_insert()                         e9abaf3257cb17d2df66b09578e7d807
--   public.repoint_women_node(uuid,uuid)                        b169ac1da99705f37991b70fb6ca4d3a
-- (الثلاث الأخيرة: رقع مراجعة ٢٠٢٦-١٢-٠٢ تُعكس بالاستبدال، ثم تُحذف المساعدات الخمس.)
-- الصلاحيات لا تتغيّر (CREATE OR REPLACE يُبقيها). الطلبات المقبولة بالأنواع الجديدة تبقى كتاباتها في الشجرة.
-- ويحذف محفّز الاسم الثلاثي trg_zy_women_outside_name ودالته، و private.name_unit_count إن لم يكن ترحيل
-- 20261201160000_incomplete_names مطبَّقاً (يستعملها تقرير الأسماء الناقصة).

-- لا تراجع ما دام 20261201160000_incomplete_names مطبَّقاً: «من أضافه» فيه يعتمد على علامة family.repointing التي تضعها
-- رقعة repoint_women_node هنا (مراجعة ٢ ٢٠٢٦-١٢-٠٢). تراجع عنه أولاً.
do $guard$
begin
  if to_regclass('private.women_added_by') is not null then
    raise exception 'تراجع 20261201160000_incomplete_names أولاً (private.women_added_by موجود ويعتمد على علامة النسخ)';
  end if;
end
$guard$;

drop trigger if exists trg_zy_women_outside_name on public.women_members;
drop function if exists private.women_outside_name_guard();

CREATE OR REPLACE FUNCTION private.apply_women_request(p_w jsonb, p_role text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  uuid_re  constant text := '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$';
  kind     text := p_w->>'kind';
  node_id  uuid;
  node     public.women_members%rowtype;
  in_prof  boolean;
  nm       text := btrim(regexp_replace(coalesce(p_w->>'name', ''), '\s+', ' ', 'g'));
  fem      boolean := coalesce(p_w->>'gender', 'female') = 'female';
  v_birth  date;
  v_death  date;
  dead     boolean := coalesce((p_w->>'deceased')::boolean, false);
  par      uuid;
  mom      uuid;
  par_full text;
  new_id   uuid;
  was_dead boolean;
  death    jsonb;
begin
  if kind is null or kind not in ('child', 'sister', 'edit_name', 'edit_birth', 'deceased', 'delete', 'set_mother')
     or coalesce(p_w->>'nodeId', '') !~ uuid_re
     or coalesce(p_w->>'gender', 'female') not in ('female', 'male')
     or coalesce(jsonb_typeof(p_w->'deceased'), 'boolean') <> 'boolean' then
    raise exception 'bad_payload' using errcode = '22023', hint = 'bad_payload', detail = 'women';
  end if;
  begin
    v_birth := nullif(btrim(coalesce(p_w->>'birth', '')), '')::date;
    v_death := nullif(btrim(coalesce(p_w->>'death', '')), '')::date;
  exception when others then
    raise exception 'bad_payload' using errcode = '22023', hint = 'bad_payload', detail = 'women.date';
  end;
  node_id := (p_w->>'nodeId')::uuid;
  select * into node from public.women_members where id = node_id for update;
  if not found then
    raise exception 'women_node_not_found' using errcode = 'P0002', hint = 'women_node_not_found';
  end if;
  in_prof := exists (select 1 from public.profiles p where p.id = node_id);

  if kind in ('child', 'sister') then
    if nm = '' then raise exception 'bad_payload' using errcode = '22023', hint = 'bad_payload', detail = 'women.name'; end if;
    if kind = 'sister' then fem := true; end if;
    if lower(coalesce(node.gender, '')) = 'female' then
      if node.husband_id is null then raise exception 'women_needs_husband' using errcode = 'P0001', hint = 'women_needs_husband'; end if;
      par := node.husband_id; mom := node.id;
      if not fem and exists (select 1 from public.profiles p where p.id = par) then
        raise exception 'women_son_in_main_tree' using errcode = 'P0001', hint = 'women_son_in_main_tree';
      end if;
    else
      if not fem then raise exception 'women_son_in_main_tree' using errcode = 'P0001', hint = 'women_son_in_main_tree'; end if;
      par := node.id; mom := null;
    end if;
    select coalesce(nullif(btrim(w.full_name), ''), w.first_name) into par_full from public.women_members w where w.id = par;
    if par_full is null then select p.full_name into par_full from public.profiles p where p.id = par; end if;
    select w.id into new_id from public.women_members w
     where w.parent_id = par and w.mother_id is not distinct from mom and btrim(w.first_name) = split_part(nm, ' ', 1) limit 1;
    if new_id is not null then return jsonb_build_object('body', 'موجود في الشجرة: «' || nm || '»', 'id', new_id); end if;
    insert into public.women_members (first_name, full_name, parent_id, mother_id, gender, birth_date, is_deceased, death_date, sort_order)
    values (split_part(nm, ' ', 1), btrim(split_part(nm, ' ', 1) || ' ' || coalesce(par_full, '')), par, mom,
            case when fem then 'female' else 'male' end, v_birth, dead, case when dead then v_death end,
            coalesce((select max(c.sort_order) + 1 from public.women_members c where c.parent_id = par), 0))
    returning id into new_id;
    return jsonb_build_object('body', 'تمت إضافة «' || split_part(nm, ' ', 1) || '» تحت «' || coalesce(par_full, '') || '»', 'id', new_id);
  end if;

  if kind = 'edit_name' then
    if nm = '' then raise exception 'bad_payload' using errcode = '22023', hint = 'bad_payload', detail = 'women.name'; end if;
    if in_prof then
      update public.profiles set first_name = split_part(nm, ' ', 1),
             full_name = btrim(split_part(nm, ' ', 1) || ' ' || regexp_replace(coalesce(full_name, ''), '^\S+\s*', '')) where id = node_id;
    else
      update public.women_members set first_name = split_part(nm, ' ', 1),
             full_name = btrim(split_part(nm, ' ', 1) || ' ' || regexp_replace(coalesce(full_name, ''), '^\S+\s*', '')) where id = node_id;
      if node.linked_user_id is not null then
        update public.profiles p set first_name = w.first_name, full_name = w.full_name
          from public.women_members w where w.id = node_id and p.id = node.linked_user_id;
      end if;
    end if;
    return jsonb_build_object('body', 'تم تغيير الاسم إلى «' || split_part(nm, ' ', 1) || '»');
  end if;

  if kind = 'edit_birth' then
    if v_birth is null then raise exception 'bad_payload' using errcode = '22023', hint = 'bad_payload', detail = 'women.birth'; end if;
    if in_prof then update public.profiles set birth_date = v_birth where id = node_id;
    else update public.women_members set birth_date = v_birth where id = node_id; end if;
    return jsonb_build_object('body', 'تم تحديث تاريخ الميلاد إلى «' || v_birth::text || '»');
  end if;

  if kind = 'deceased' then
    if in_prof then
      select coalesce(p.is_deceased, false) into was_dead from public.profiles p where p.id = node_id;
      update public.profiles set is_deceased = true, death_date = coalesce(v_death, death_date) where id = node_id;
    else
      was_dead := coalesce(node.is_deceased, false);
      update public.women_members set is_deceased = true, death_date = coalesce(v_death, death_date) where id = node_id;
    end if;
    if not was_dead then
      death := jsonb_build_object('member_id', node_id, 'name', coalesce(nullif(node.full_name, ''), node.first_name),
                                  'is_female', lower(coalesce(node.gender, '')) = 'female',
                                  'death_date', case when v_death is null then null else to_jsonb(v_death::text) end);
    end if;
    return jsonb_build_object('body', 'تم تسجيل وفاة «' || coalesce(node.first_name, '') || '»', 'death', death);
  end if;

  if kind = 'set_mother' then
    if coalesce(p_w->>'motherId', '') !~ uuid_re then
      raise exception 'bad_payload' using errcode = '22023', hint = 'bad_payload', detail = 'women.motherId';
    end if;
    if node.parent_id is null or not exists (
         select 1 from public.women_members w where w.id = (p_w->>'motherId')::uuid and w.husband_id = node.parent_id
            and lower(coalesce(w.gender, '')) = 'female') then
      raise exception 'women_mother_not_wife' using errcode = 'P0001', hint = 'women_mother_not_wife';
    end if;
    update public.women_members set mother_id = (p_w->>'motherId')::uuid where id = node_id;
    return jsonb_build_object('body', 'تم تحديد الأم لـ «' || coalesce(node.first_name, '') || '»');
  end if;

  if kind = 'delete' then
    if p_role not in ('owner', 'admin') then raise exception 'not_allowed' using errcode = '42501', hint = 'not_allowed'; end if;
    if in_prof then raise exception 'women_delete_in_main_tree' using errcode = 'P0001', hint = 'women_delete_in_main_tree'; end if;
    if node.linked_user_id is not null then raise exception 'women_has_account' using errcode = 'P0001', hint = 'women_has_account'; end if;
    -- إخفاء لا حذف (المالك ٢٠٢٦-١١-٣٠ «توحيد الأوامر»): تبقى في السجل مثل شجرة العائلة، ولا تُخفى من لها أسرة مرتبطة
    if exists (select 1 from public.women_members c
                where c.id <> node_id and (c.parent_id = node_id or c.mother_id = node_id or c.husband_id = node_id))
       or exists (select 1 from public.profiles p
                   where p.father_id = node_id or p.mother_id = node_id or p.husband_id = node_id) then
      raise exception 'لا تُخفى من لها أسرة مرتبطة — صحّح الاسم بدل الإخفاء'
        using errcode = 'P0001', hint = 'family_links_protected';
    end if;
    update public.women_members set is_hidden_from_tree = true where id = node_id;
    return jsonb_build_object('body', 'تم إخفاء «' || coalesce(node.first_name, '') || '» من شجرة النساء');
  end if;

  raise exception 'bad_payload' using errcode = '22023', hint = 'bad_payload', detail = 'women.kind';
end;
$function$;

CREATE OR REPLACE FUNCTION private.women_request_problem(p_w jsonb, p_member uuid, p_self uuid[])
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  uuid_re constant text := '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$';
  node    record;
begin
  if p_w is null or jsonb_typeof(p_w) <> 'object'
     or coalesce(p_w->>'kind', '') not in ('child', 'sister', 'edit_name', 'edit_birth', 'deceased', 'delete', 'set_mother')
     or coalesce(p_w->>'nodeId', '') !~ uuid_re then
    return 'women_invalid';
  end if;
  select w.id, w.parent_id, w.husband_id into node from public.women_members w where w.id = (p_w->>'nodeId')::uuid;
  if not found then
    return 'women_node_not_found';
  end if;
  -- مرساة الطلب (member_id) كما يختارها التطبيقان: العقدة، أبوها، زوجها، وإلا مقدّم الطلب
  if p_member is null or not (p_member = node.id or p_member = node.parent_id or p_member = node.husband_id
                              or p_member = any (coalesce(p_self, '{}'::uuid[]))) then
    return 'women_anchor_mismatch';
  end if;
  return null;
end;
$function$;

CREATE OR REPLACE FUNCTION public.add_self_wife(p_name text, p_hidden boolean DEFAULT false)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform private.assert_my_family_allowed();   -- 20261128190000
  if not private.self_relative_needs_request() then
    return private.add_self_wife_direct(p_name, p_hidden);
  end if;
  begin
    perform private.add_self_wife_direct(p_name, p_hidden);
    raise exception 'dry_run' using errcode = 'P0099';
  exception when sqlstate 'P0099' then null;
  end;
  perform private.self_relative_request('add_self_wife',
    jsonb_build_object('p_name', btrim(coalesce(p_name, '')), 'p_hidden', coalesce(p_hidden, false)), 'wife', p_name);
  return null;
end $function$;

CREATE OR REPLACE FUNCTION public.add_self_mother(p_name text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform private.assert_my_family_allowed();   -- 20261128190000
  if not private.self_relative_needs_request() then
    return private.add_self_mother_direct(p_name);
  end if;
  begin
    perform private.add_self_mother_direct(p_name);
    raise exception 'dry_run' using errcode = 'P0099';
  exception when sqlstate 'P0099' then null;
  end;
  perform private.self_relative_request('add_self_mother',
    jsonb_build_object('p_name', btrim(coalesce(p_name, ''))), 'mother', p_name);
  return null;
end $function$;

CREATE OR REPLACE FUNCTION public.women_family_set_husband(p_family_id uuid DEFAULT NULL::uuid, p_name text DEFAULT NULL::text, p_deceased boolean DEFAULT false, p_visible boolean DEFAULT false)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare nm text;
begin
  if not private.self_relative_needs_request() then
    return private.women_family_set_husband_direct(p_family_id, p_name, p_deceased, p_visible);
  end if;
  begin
    perform private.women_family_set_husband_direct(p_family_id, p_name, p_deceased, p_visible);
    raise exception 'dry_run' using errcode = 'P0099';
  exception when sqlstate 'P0099' then null;
  end;
  nm := coalesce(nullif(btrim(coalesce(p_name, '')), ''),
                 (select w.full_name from public.women_members w where w.id = p_family_id));
  perform private.self_relative_request('women_family_set_husband',
    jsonb_build_object('p_family_id', p_family_id, 'p_name', nullif(btrim(coalesce(p_name, '')), ''),
                       'p_deceased', coalesce(p_deceased, false), 'p_visible', coalesce(p_visible, false)),
    'husband', nm);
  return null;
end $function$;

-- رقع مراجعة ٢٠٢٦-١٢-٠٢: عكس الاستبدال (النص نفسه في الترحيل)
do $rb2$
declare
  src text;
  a1  text := $a$          rk := private.women_node_rank((d->'women'->>'nodeId')::uuid, array[r.requester_id]);$a$;
  p1  text := $a$          rk := private.women_request_rank(d->'women', array[r.requester_id], true);   -- 20261201150000
          perform set_config('family.women_requester', coalesce(r.requester_id::text, ''), true);$a$;
  a5  text := $a$        if prob = 'women_anchor_mismatch' then$a$;
  p5  text := $a$        if prob is not null and prob <> 'women_anchor_mismatch' then   -- 20261201150000: أي مشكلة ← لا يُنفَّذ
          raise exception 'بيانات شجرة النساء في الطلب غير صالحة — لا يُنفَّذ'
            using errcode = '22023', detail = 'women.' || prob,
                  hint = case when prob in ('women_person_not_found', 'women_node_not_found') then prob else 'bad_payload' end;
        end if;
        if prob = 'women_anchor_mismatch' then$a$;
  a6  text := $a$  select * into r from public.admin_requests where id = p_request_id for update;$a$;
  p6  text := $a$  select * into r from public.admin_requests where id = p_request_id for update;
  perform set_config('family.women_requester', '', true);   -- 20261201150000: لا استثناء إلا لطلب شجرة النساء$a$;
  a2  text := $a$
begin
$a$;
  p2  text := $a$
begin
  -- أسماء شجرة النساء من السيرفر لكل إدراج — قبل خروج السيرفر والإدارة المبكر (20261201150000)
  new.details := private.women_request_details_names(new.request_type, new.details);
$a$;
  a3  text := $a$  insert into public.women_members
  select (jsonb_populate_record($a$;
  p3  text := $a$  perform set_config('family.repointing', 'on', true);   -- 20261201150000: نسخ لا اسم جديد
  insert into public.women_members
  select (jsonb_populate_record($a$;
  a4  text := $a$  on conflict (id) do nothing;$a$;
  p4  text := $a$  on conflict (id) do nothing;
  perform set_config('family.repointing', '', true);$a$;
begin
  src := pg_get_functiondef('private.assert_admin_request_decider(uuid,text)'::regprocedure);
  if position(p1 in src) > 0 then
    execute replace(replace(replace(src, p1, a1), p5, a5), p6, a6);
  end if;
  src := pg_get_functiondef('public.guard_admin_request_insert()'::regprocedure);
  if position(p2 in src) > 0 then
    execute replace(src, p2, a2);
  end if;
  src := pg_get_functiondef('public.repoint_women_node(uuid,uuid)'::regprocedure);
  if position(p3 in src) > 0 then
    execute replace(replace(src, p3, a3), p4, a4);
  end if;
end
$rb2$;
drop function if exists private.women_request_details_names(text, text);
drop function if exists private.women_request_server_names(jsonb);
drop function if exists private.women_request_public_name(uuid);
drop function if exists private.women_request_rank(jsonb, uuid[], boolean);
drop function if exists private.women_same_outside_name(text, text);
drop function if exists private.women_display_name(uuid);
drop function if exists private.women_father_of(uuid);
drop function if exists private.apply_women_relative_request(jsonb, text);
drop function if exists private.assert_outside_name_parts(text);
do $rb$
begin
  if to_regprocedure('private.incomplete_name_rows(uuid)') is null then
    drop function if exists private.name_unit_count(text);
  end if;
end
$rb$;
