-- Read-only proposed spouse previews and manual options for the admin website.
begin;
create or replace function public.admin_spouse_link_candidate(p_request_id uuid, p_target_id uuid default null, p_wife_node_id uuid default null, p_father_id uuid default null, p_first_name text default null)
returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare
 r public.admin_requests%rowtype; d jsonb; m public.profiles%rowtype;
 w public.women_members%rowtype; h public.women_members%rowtype; man public.profiles%rowtype;
 wife_id uuid; husband_id uuid; wife_name text; husband_name text; wp uuid; hp uuid; wpn text; hpn text; src text; item jsonb;
begin
 if public.current_profile_id() is null or not coalesce(public.is_approved_member(),false) or coalesce(public.current_user_role(),'') not in ('owner','admin','monitor') then raise exception 'not_authorized' using errcode='42501'; end if;
 select * into r from public.admin_requests where id=p_request_id;
 if not found or not coalesce(public.can_handle_admin_request(r.request_type),false) or r.status<>'pending' or r.request_type<>'lineage_request' then raise exception 'الطلب غير متاح للمعاينة' using errcode='42501'; end if;
 begin d:=r.details::jsonb; exception when others then raise exception 'بيانات الطلب غير مكتملة'; end;
 select * into m from public.profiles where id=coalesce(r.requester_id,r.member_id);
 if d->>'kind'='daughter_family' then
  select * into w from public.women_members where id=private.df_uuid(d->>'node_id');
  if not found then raise exception 'العضوة لم تعد في الشجرة'; end if;
  wife_id:=w.id; wife_name:=w.full_name; wp:=w.parent_id;
  select x.value into item from jsonb_array_elements(coalesce(d->'items','[]'::jsonb)) x where x.value->>'type'='husband' limit 1;
  if item is null then raise exception 'لا يوجد بند ربط الزوج في هذا الطلب'; end if;
  src:=item->>'source'; husband_name:=item->>'name';
  if src='family' then
   select * into man from public.profiles where id=private.df_uuid(item->>'man_id');
   if not found then raise exception 'الزوج لم يعد في الشجرة'; end if;
   husband_id:=man.id; husband_name:=man.full_name; hp:=man.father_id;
  end if;
 elsif d->>'kind'='outside_spouse' and d->>'relation'='wife' then
  src:='outside'; husband_id:=m.id; husband_name:=coalesce(nullif(btrim(m.full_name),''),m.first_name);
  if p_father_id is not null then
   if not private.is_family_man(p_father_id) then raise exception 'الوالد غير موجود في شجرة العائلة'; end if;
   select * into man from public.profiles where id=p_father_id;
   if nullif(btrim(p_first_name),'') is null or char_length(p_first_name)>80 then raise exception 'أدخل الاسم الأول للزوجة'; end if;
   wp:=man.id; wife_name:=btrim(p_first_name)||' '||coalesce(man.full_name,man.first_name);
  else
   select * into w from public.women_members where id=p_target_id and lower(coalesce(gender,''))='female';
   if not found or w.parent_id is null or not private.is_family_man(w.parent_id) or w.linked_user_id is not null then raise exception 'الاختيار غير متاح للربط'; end if;
   wife_id:=w.id; wife_name:=w.full_name; wp:=w.parent_id;
   if w.husband_id is not null then
    select * into h from public.women_members where id=w.husband_id;
    if not found or h.linked_user_id is not null or exists(select 1 from public.profiles where id=h.id) then raise exception 'الاختيار مرتبط بحساب آخر'; end if;
    husband_id:=h.id; husband_name:=h.full_name;
   end if;
  end if;
 elsif d->>'kind'='outside_spouse' and d->>'relation'='husband' then
  if not private.is_family_man(p_target_id) then raise exception 'الزوج غير موجود في شجرة العائلة'; end if;
  select * into man from public.profiles where id=p_target_id;
  src:='family'; husband_id:=man.id; husband_name:=man.full_name; hp:=man.father_id;
  if p_wife_node_id is not null and p_wife_node_id<>'00000000-0000-0000-0000-000000000000'::uuid then
   select * into w from public.women_members where id=p_wife_node_id and husband_id=man.id and lower(coalesce(gender,''))='female' and linked_user_id is null;
   if not found then raise exception 'اسم الزوجة المختار غير متاح للربط'; end if;
   wife_id:=w.id;wife_name:=w.full_name;wp:=w.parent_id;
  else
   if p_wife_node_id is null and exists(select 1 from public.women_members where husband_id=man.id and lower(coalesce(gender,''))='female' and linked_user_id is null) then raise exception 'اختر اسم الزوجة في الشجرة أولًا'; end if;
   wife_id:=m.id;wife_name:=coalesce(nullif(btrim(m.full_name),''),m.first_name);
  end if;
 else raise exception 'هذا الطلب ليس طلب ربط زوج أو زوجة'; end if;
 select coalesce((select full_name from public.profiles where id=wp),(select full_name from public.women_members where id=wp)) into wpn;
 select coalesce((select full_name from public.profiles where id=hp),(select full_name from public.women_members where id=hp)) into hpn;
 return jsonb_build_object('state','proposed','source',src,'applicant_name',m.full_name,
 'wife',jsonb_build_object('id',wife_id,'name',wife_name,'parent_name',wpn),
 'husband',jsonb_build_object('id',husband_id,'name',husband_name,'parent_name',hpn));
end; $$;
revoke all on function public.admin_spouse_link_candidate(uuid,uuid,uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.admin_spouse_link_candidate(uuid,uuid,uuid,uuid,text) to authenticated;

create or replace function public.admin_spouse_link_options(p_request_id uuid,p_query text)
returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare r public.admin_requests%rowtype; d jsonb; q text; rows jsonb;
begin
 if public.current_profile_id() is null or not coalesce(public.is_approved_member(),false) or coalesce(public.current_user_role(),'') not in ('owner','admin','monitor') then raise exception 'not_authorized' using errcode='42501'; end if;
 select * into r from public.admin_requests where id=p_request_id;
 if not found or not coalesce(public.can_handle_admin_request(r.request_type),false) or r.status<>'pending' then raise exception 'الطلب غير متاح' using errcode='42501'; end if;
 begin d:=r.details::jsonb; exception when others then raise exception 'بيانات الطلب غير مكتملة'; end;
 if d->>'kind' is distinct from 'outside_spouse' then raise exception 'نوع الطلب غير متاح'; end if;
 q:=translate(lower(btrim(left(coalesce(p_query,''),80))),'أإآٱىة','اااايه');
 if char_length(q)<2 then return public.spouse_link_suggestions(p_request_id); end if;
 if d->>'relation'='husband' then
  select coalesce(jsonb_agg(x.row),'[]'::jsonb) into rows from (
   select jsonb_build_object('id',p.id,'full_name',p.full_name,'can_link',true,'wives',coalesce((select jsonb_agg(jsonb_build_object('id',w.id,'full_name',w.full_name,'has_account',w.linked_user_id is not null)) from public.women_members w where w.husband_id=p.id and lower(coalesce(w.gender,''))='female'),'[]'::jsonb)) as row
   from public.profiles p where private.is_family_man(p.id) and position(q in translate(lower(coalesce(p.full_name,p.first_name,'')),'أإآٱىة','اااايه'))>0 order by p.full_name limit 25) x;
 else
  select coalesce(jsonb_agg(x.row),'[]'::jsonb) into rows from (
   select jsonb_build_object('id',w.id,'full_name',w.full_name,'can_link',w.linked_user_id is null and (w.husband_id is null or (not exists(select 1 from public.profiles p where p.id=w.husband_id) and not exists(select 1 from public.women_members h where h.id=w.husband_id and h.linked_user_id is not null)))) as row
   from public.women_members w where lower(coalesce(w.gender,''))='female' and private.is_family_man(w.parent_id) and position(q in translate(lower(coalesce(w.full_name,w.first_name,'')),'أإآٱىة','اااايه'))>0 order by w.full_name limit 25) x;
 end if;
 return jsonb_build_object('relation',d->>'relation','matches',rows,'fathers','[]'::jsonb);
end; $$;
revoke all on function public.admin_spouse_link_options(uuid,text) from public,anon,authenticated;
grant execute on function public.admin_spouse_link_options(uuid,text) to authenticated;
notify pgrst,'reload schema';
commit;
