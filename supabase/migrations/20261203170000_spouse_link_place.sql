-- Exact read-only spouse placement after a successful link. No existing relationships are changed.
begin;
create table if not exists public.admin_spouse_link_places (
 request_id uuid primary key,
 wife_id uuid not null,
 husband_id uuid not null,
 linked_by uuid,
 linked_at timestamptz not null default now()
);
alter table public.admin_spouse_link_places enable row level security;
revoke all on public.admin_spouse_link_places from public,anon,authenticated;
CREATE OR REPLACE FUNCTION public.link_outside_spouse(p_request_id uuid, p_target_id uuid, p_wife_node_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  new_wife constant uuid := '00000000-0000-0000-0000-000000000000';
  me     uuid := public.current_profile_id();
  r      public.admin_requests%rowtype;
  d      jsonb;
  rel    text;
  m      public.profiles%rowtype;
  w      public.women_members%rowtype;
  h      public.women_members%rowtype;
  man    public.profiles%rowtype;
  mfirst text;
  mfull  text;
  node   uuid;
  spouse uuid;
  sname  text;
  wives  jsonb;
  set_husband boolean := false;
begin
  r := private.spouse_request_for_admin(p_request_id);
  perform private.spouse_workflow_guard('link');
  d := r.details::jsonb;
  rel := d->>'relation';
  if p_target_id is null then
    raise exception 'يُرجى اختيار الشخص من الشجرة' using errcode = '22023', hint = 'bad_payload';
  end if;
  if rel is null or rel not in ('wife', 'husband') then
    raise exception 'بيانات الطلب غير مكتملة — يُرجى طلب المعلومات من العضو' using errcode = '22023', hint = 'bad_payload';
  end if;

  select * into m from public.profiles where id = r.requester_id for update;
  if not found then
    raise exception 'صاحب الطلب لم يعد له حساب' using errcode = 'P0001', hint = 'requester_gone';
  end if;
  if coalesce(m.status, '') in ('frozen', 'deleted') then
    raise exception 'الحساب موقوف' using errcode = 'P0001', hint = 'account_frozen';
  end if;
  if m.father_id is not null then
    raise exception 'الحساب مربوط بشجرة الرجال' using errcode = 'P0001', hint = 'has_father';
  end if;
  if exists (select 1 from public.women_members x where x.linked_user_id = m.id or x.id = m.id) then
    raise exception 'الحساب مربوط بشجرة النساء من قبل' using errcode = 'P0001', hint = 'already_linked';
  end if;
  if not exists (select 1 from public.daughter_son_lineage l
                  where l.profile_id = m.id and l.completed_at is null and l.limited_at is null) then
    raise exception 'التسجيل مكتمل' using errcode = 'P0001', hint = 'not_needed';
  end if;
  mfull := btrim(regexp_replace(coalesce(nullif(btrim(m.full_name), ''), m.first_name, ''), '\s+', ' ', 'g'));
  mfirst := coalesce(nullif(btrim(m.first_name), ''), split_part(mfull, ' ', 1));

  if rel = 'wife' then
    -- صاحب الحساب رجل من خارج العائلة ← البنت عقدة في شجرة النساء أبوها رجل من العائلة (٥: الفحص الواحد)
    select * into w from public.women_members where id = p_target_id for update;
    if not found or lower(coalesce(w.gender, '')) <> 'female' or w.parent_id is null
       or not private.is_family_man(w.parent_id) then
      raise exception 'ليست من بنات العائلة في الشجرة' using errcode = 'P0001', hint = 'bad_target';
    end if;
    if w.husband_id is not null then
      select * into h from public.women_members where id = w.husband_id for update;
      if exists (select 1 from public.profiles x where x.id = h.id) then
        raise exception 'زوجها من العائلة — لا يُكتب فوقه' using errcode = 'P0001', hint = 'spouse_in_family';
      end if;
      if h.linked_user_id is not null then
        raise exception 'لزوجها حساب آخر في التطبيق' using errcode = 'P0001', hint = 'spouse_has_account';
      end if;
      update public.women_members
         set linked_user_id = m.id, is_outside_family = true
       where id = h.id;
      node := h.id;
    else
      insert into public.women_members (id, first_name, full_name, gender, parent_id, is_married, is_deceased,
                                        is_outside_family, sort_order, linked_user_id)
      values (m.id, mfirst, mfull, 'male', null, true, false, true, 0, m.id)
      returning id into node;
      update public.women_members set husband_id = node, is_married = true where id = w.id;
    end if;
    spouse := w.id;
    sname := coalesce(nullif(btrim(w.first_name), ''), split_part(coalesce(w.full_name, ''), ' ', 1));
  else
    -- صاحبة الحساب امرأة من خارج العائلة ← الزوج رجل من العائلة (٥)
    if not private.is_family_man(p_target_id) then
      raise exception 'الرجل غير موجود في شجرة العائلة' using errcode = 'P0001', hint = 'bad_target';
    end if;
    select * into man from public.profiles where id = p_target_id;
    perform private.ensure_men_mirror_node(man.id);
    if p_wife_node_id is null then
      -- ٢: له زوجة بلا حساب ← يختار المدير (لا عقدة مكرّرة)
      select jsonb_agg(jsonb_build_object('id', x.id,
                                          'full_name', coalesce(nullif(btrim(x.full_name), ''), x.first_name, ''),
                                          'is_deceased', coalesce(x.is_deceased, false))
                       order by x.wife_order nulls last, x.full_name)
        into wives
        from public.women_members x
       where x.husband_id = man.id and lower(coalesce(x.gender, '')) = 'female' and x.linked_user_id is null;
      if wives is not null then
        raise exception 'للرجل زوجة في الشجرة — يُرجى اختيار الزوجة، أو «زوجة أخرى غير مضافة»'
          using errcode = 'P0001', hint = 'choose_wife', detail = wives::text;
      end if;
    end if;
    if p_wife_node_id is not null and p_wife_node_id <> new_wife then
      select * into w from public.women_members where id = p_wife_node_id for update;
      if not found or w.husband_id is distinct from man.id or lower(coalesce(w.gender, '')) <> 'female' then
        raise exception 'ليست زوجة له في الشجرة' using errcode = 'P0001', hint = 'bad_target';
      end if;
      if w.linked_user_id is not null then
        raise exception 'لها حساب آخر في التطبيق' using errcode = 'P0001', hint = 'spouse_has_account';
      end if;
      update public.women_members set linked_user_id = m.id where id = w.id;
      node := w.id;
    else
      insert into public.women_members (id, first_name, full_name, gender, parent_id, husband_id, is_married, is_deceased,
                                        is_outside_family, sort_order, linked_user_id)
      values (m.id, mfirst, mfull, 'female', null, man.id, true, false, true, 0, m.id)
      returning id into node;
      -- ١١: الزوج في ملفها (العقدة بمعرّف ملفها موجودة فلا ينشئ الانعكاس عقدة ثانية)
      set_husband := m.husband_id is null;
    end if;
    spouse := man.id;
    sname := coalesce(nullif(btrim(man.first_name), ''), split_part(coalesce(man.full_name, ''), ' ', 1));
  end if;

  -- «لم يستكمل التسجيل» يُغلق: الفئة تصير outside_spouse (my_member_category)
  delete from public.daughter_son_lineage where profile_id = m.id;
  update public.profiles
     set role = case when coalesce(role, 'pending') = 'pending' then 'member' else role end,
         status = 'active',
         is_hidden_from_tree = true,
         husband_id = case when set_husband then spouse else husband_id end
   where id = m.id;
  insert into public.admin_spouse_link_places (request_id, wife_id, husband_id, linked_by)
  values (r.id, case when rel = 'wife' then spouse else node end,
          case when rel = 'wife' then node else spouse end, me);
  update public.admin_requests set status = 'approved', replied_by = me, replied_at = now() where id = r.id;
  update public.admin_requests
     set status = 'approved', replied_by = me, replied_at = now()
   where member_id = m.id and request_type in ('join_request', 'link_request') and status = 'pending';

  insert into public.notifications (target_member_id, title, body, kind, created_by, request_id, request_type, subject_member_id)
  values (m.id, 'اكتمل تسجيلك',
          case when coalesce(sname, '') = '' then 'اكتمل تسجيلك، وتم ربط حسابك بالشجرة.'
               when rel = 'wife' then 'اكتمل تسجيلك، وتم ربطك زوجاً ' || private.ar_li(sname) || '.'
               else 'اكتمل تسجيلكِ، وتم ربطكِ زوجةً ' || private.ar_li(sname) || '.' end,
          'admin', me, r.id, 'lineage_request', m.id);

  return jsonb_build_object('ok', true, 'request_id', r.id, 'relation', rel, 'node_id', node, 'spouse_id', spouse);
end;
$function$
;
create or replace function public.admin_spouse_link_place(p_request_id uuid)
returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare
  r public.admin_requests%rowtype;
  d jsonb;
  wife_id uuid;
  husband_id uuid;
  wife public.women_members%rowtype;
  husband public.women_members%rowtype;
  cnt int;
  source text;
  wparent text;
  hparent text;
  hparent_id uuid;
  kids jsonb;
  kid_count int;
begin
  if public.current_profile_id() is null or not coalesce(public.is_approved_member(),false)
     or coalesce(public.current_user_role(),'') not in ('owner','admin','monitor','supervisor') then
    raise exception 'not_authorized' using errcode='42501';
  end if;
  select * into r from public.admin_requests where id=p_request_id;
  if not found or not coalesce(public.can_handle_admin_request(r.request_type),false) then
    raise exception 'not_authorized' using errcode='42501';
  end if;
  if r.request_type <> 'lineage_request' or r.status <> 'approved' then return jsonb_build_object('state','not_applicable'); end if;
  begin d:=r.details::jsonb; exception when others then return jsonb_build_object('state','not_applicable'); end;
  if d->>'kind' = 'daughter_family' then
    select i.result_id into husband_id from public.daughter_family_items i
      where i.request_id=r.id and i.item_type='husband' and i.decision='approve';
    if husband_id is null then return jsonb_build_object('state','not_applicable'); end if;
    wife_id:=private.df_uuid(d->>'node_id');
  elsif d->>'kind' = 'outside_spouse' then
    select p.wife_id,p.husband_id into wife_id,husband_id from public.admin_spouse_link_places p where p.request_id=r.id;
    if not found then
      -- Historical requests have no bookmark: resolve an unambiguous current relationship only.
      if d->>'relation'='husband' then
        select count(*),min(w.id::text)::uuid into cnt,wife_id from public.women_members w
          where lower(coalesce(w.gender,''))='female' and (w.linked_user_id=coalesce(r.requester_id,r.member_id) or w.id=coalesce(r.requester_id,r.member_id));
        if cnt<>1 then return jsonb_build_object('state','unavailable'); end if;
        select w.husband_id into husband_id from public.women_members w where w.id=wife_id;
      elsif d->>'relation'='wife' then
        select count(*),min(h.id::text)::uuid into cnt,husband_id from public.women_members h
          where lower(coalesce(h.gender,''))='male' and (h.linked_user_id=coalesce(r.requester_id,r.member_id) or h.id=coalesce(r.requester_id,r.member_id));
        if cnt<>1 then return jsonb_build_object('state','unavailable'); end if;
        select count(*),min(w.id::text)::uuid into cnt,wife_id from public.women_members w
          where lower(coalesce(w.gender,''))='female' and w.husband_id=husband_id;
        if cnt<>1 then return jsonb_build_object('state','unavailable'); end if;
      else return jsonb_build_object('state','not_applicable'); end if;
    end if;
  else return jsonb_build_object('state','not_applicable'); end if;
  select * into wife from public.women_members w where w.id=wife_id and lower(coalesce(w.gender,''))='female';
  if not found then return jsonb_build_object('state','missing'); end if;
  if wife.husband_id is distinct from husband_id or husband_id is null then return jsonb_build_object('state','changed'); end if;
  select * into husband from public.women_members h where h.id=husband_id and lower(coalesce(h.gender,''))='male';
  if not found then return jsonb_build_object('state','missing'); end if;
  source:=case when husband.is_outside_family then 'outside' when private.is_family_man(husband.id) then 'family' else 'unknown' end;
  hparent_id:=coalesce(husband.parent_id,(select p.father_id from public.profiles p where p.id=husband.id));
  select coalesce((select p.full_name from public.profiles p where p.id=wife.parent_id),
                  (select w.full_name from public.women_members w where w.id=wife.parent_id)) into wparent;
  select coalesce((select p.full_name from public.profiles p where p.id=hparent_id),
                  (select w.full_name from public.women_members w where w.id=hparent_id)) into hparent;
  select count(*) into kid_count from public.women_members c where c.parent_id=husband.id and c.mother_id=wife.id;
  select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'name',coalesce(nullif(btrim(c.full_name),''),c.first_name)) order by c.sort_order nulls last,c.id),'[]'::jsonb)
    into kids from (select * from public.women_members c where c.parent_id=husband.id and c.mother_id=wife.id order by c.sort_order nulls last,c.id limit 3) c;
  return jsonb_build_object('state','linked','request_id',r.id,'source',source,'tree','women','focus_id',case when source='outside' then wife.id else husband.id end,
    'wife',jsonb_build_object('id',wife.id,'name',coalesce(nullif(btrim(wife.full_name),''),wife.first_name),'parent_id',wife.parent_id,'parent_name',wparent),
    'husband',jsonb_build_object('id',husband.id,'name',coalesce(nullif(btrim(husband.full_name),''),husband.first_name),'parent_id',hparent_id,'parent_name',hparent),
    'children',kids,'children_count',kid_count);
end;
$$;
revoke all on function public.admin_spouse_link_place(uuid) from public,anon,authenticated;
grant execute on function public.admin_spouse_link_place(uuid) to authenticated;

notify pgrst, 'reload schema';
commit;
