begin;
-- One read-only entry point for pending proposals, stored links and legacy tree requests.
create or replace function public.admin_spouse_request_place(p_request_id uuid)
returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare
 r public.admin_requests%rowtype; d jsonb; s jsonb; x jsonb; target uuid; chosen uuid;
 notes text; header text; typed_name text; host_name text; wife_name text; husband_name text;
 wid uuid; hid uuid; wp uuid; hp uuid; current_husband uuid; n int; src text; result_state text; w jsonb;
begin
 if public.current_profile_id() is null or not coalesce(public.is_approved_member(),false) or coalesce(public.current_user_role(),'') not in ('owner','admin','monitor') then raise exception 'not_authorized' using errcode='42501'; end if;
 select * into r from public.admin_requests where id=p_request_id;
 if not found or not coalesce(public.can_handle_admin_request(r.request_type),false) then raise exception 'not_authorized' using errcode='42501'; end if;
 begin d:=r.details::jsonb; exception when others then return jsonb_build_object('state','not_applicable'); end;
 if r.request_type='lineage_request' and d->>'kind' in ('outside_spouse','daughter_family') then
  if r.status='approved' then return public.admin_spouse_link_place(p_request_id); end if;
  if r.status<>'pending' then return jsonb_build_object('state','not_applicable'); end if;
  if d->>'kind'='daughter_family' then
   if not exists(select 1 from jsonb_array_elements(coalesce(d->'items','[]')) i where i->>'type'='husband') then return jsonb_build_object('state','not_applicable'); end if;
   return public.admin_spouse_link_candidate(p_request_id);
  end if;
  s:=public.spouse_link_suggestions(p_request_id);
  select count(*),min(i->>'id')::uuid into n,target from jsonb_array_elements(coalesce(s->'matches','[]')) i where coalesce((i->>'can_link')::boolean,false);
  if n<>1 then return jsonb_build_object('state','requires_selection'); end if;
  if d->>'relation'='husband' then
   select i into x from jsonb_array_elements(s->'matches') i where (i->>'id')::uuid=target;
   if exists(select 1 from jsonb_array_elements(coalesce(x->'wives','[]')) w where not coalesce((w->>'has_account')::boolean,false)) then return jsonb_build_object('state','requires_selection'); end if;
  end if;
  return public.admin_spouse_link_candidate(p_request_id,target);
 end if;
 w:=d->'women';
 if r.request_type='tree_edit' and d->>'action'='add' and w->>'kind' in ('wife','husband') then
  if r.status not in ('pending','approved') then return jsonb_build_object('state','not_applicable'); end if;
  if w->>'kind'='husband' then
   wid:=private.df_uuid(w->>'nodeId');
   hid:=private.df_uuid(w->>'manId');
   husband_name:=w->>'name';
   if hid is null then
    select husband_id into chosen from public.women_members where id=wid;
    if exists(select 1 from public.women_members where id=chosen and full_name=husband_name) then hid:=chosen; end if;
   end if;
  else
   hid:=private.df_uuid(w->>'nodeId');
   wid:=private.df_uuid(w->>'womanId');wife_name:=w->>'name';
   if w->>'source'='family_new' then
    wp:=private.df_uuid(w->>'fatherId');
    select btrim(coalesce(w->>'name','')||' '||coalesce(full_name,first_name)) into wife_name from public.profiles where id=wp;
   end if;
   if wid is null and r.status='approved' then
    select count(*),min(id::text)::uuid into n,wid from public.women_members where husband_id=hid and full_name=wife_name and lower(coalesce(gender,''))='female';
    if n<>1 then return jsonb_build_object('state','changed'); end if;
   end if;
  end if;
 else
 notes:=d->>'notes';header:=split_part(notes,E'\n',1);
 if r.request_type<>'tree_edit' or d->>'action'<>'add' or header !~ 'طلب (ربط|إضافة) زوج' or r.status not in ('pending','approved') then return jsonb_build_object('state','not_applicable'); end if;
 typed_name:=nullif(btrim(split_part(split_part(notes,E'\nالاسم: ',2),E'\n',1)),'');
 host_name:=nullif(btrim(split_part(split_part(notes,E'\nلـ: ',2),E'\n',1)),'');
 if typed_name is null or host_name is null then return jsonb_build_object('state','missing'); end if;
 if header like '%زوجة%' then
  select count(*),min(id::text)::uuid into n,hid from public.profiles where btrim(full_name)=host_name;
  if n<>1 then return jsonb_build_object('state','requires_selection'); end if;
  select count(*),min(id::text)::uuid into n,wid from public.women_members where lower(coalesce(gender,''))='female' and btrim(full_name)=typed_name;
  if n>1 then return jsonb_build_object('state','requires_selection'); end if;
  wife_name:=typed_name;
 else
  select count(*),min(id::text)::uuid into n,wid from public.women_members where lower(coalesce(gender,''))='female' and btrim(full_name)=host_name;
  if n<>1 then return jsonb_build_object('state','requires_selection'); end if;
  select count(*),min(id::text)::uuid into n,hid from public.profiles where btrim(full_name)=typed_name;
  if n>1 then return jsonb_build_object('state','requires_selection'); end if;
  if hid is null then
   select count(*),min(id::text)::uuid into n,hid from public.women_members where lower(coalesce(gender,''))='male' and btrim(full_name)=typed_name;
   if n>1 then return jsonb_build_object('state','requires_selection'); end if;
  end if;
  husband_name:=typed_name;
 end if;
 end if;
 if wid is not null then select full_name,parent_id,husband_id into wife_name,wp,current_husband from public.women_members where id=wid; end if;
 if hid is not null then
  select full_name,father_id into husband_name,hp from public.profiles where id=hid;
  if not found then select full_name,parent_id into husband_name,hp from public.women_members where id=hid; end if;
 end if;
 src:=case when hid is not null and private.is_family_man(hid) then 'family' else 'outside' end;
 result_state:=case when r.status='pending' then 'proposed' when wid is not null and hid is not null and current_husband=hid then 'linked' else 'changed' end;
 return jsonb_build_object('state',result_state,'source',src,'focus_id',case when result_state='linked' then case when src='family' then hid else wid end end,
 'wife',jsonb_build_object('id',wid,'name',wife_name,'parent_name',coalesce((select full_name from public.profiles where id=wp),(select full_name from public.women_members where id=wp))),
 'husband',jsonb_build_object('id',hid,'name',husband_name,'parent_name',coalesce((select full_name from public.profiles where id=hp),(select full_name from public.women_members where id=hp))),
 'children','[]'::jsonb,'children_count',0);
end; $$;
revoke all on function public.admin_spouse_request_place(uuid) from public,anon,authenticated;
grant execute on function public.admin_spouse_request_place(uuid) to authenticated;
notify pgrst,'reload schema';
commit;
