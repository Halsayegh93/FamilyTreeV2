-- تراجع 20261130200000_admin_fixes_after_critic: يعيد الختم والقائمة كما في 20261130190000 ويحذف خانة الصلاحيات الواحدة
drop function if exists public.set_admin_role_matrix_cell(text, text[], text);
drop function if exists public.hidden_members_report();

create or replace function public.hidden_members_report()
returns table (
  id uuid,
  tree text,              -- 'men' شجرة العائلة · 'women' شجرة النساء
  full_name text,
  gender text,
  is_deceased boolean,
  hidden_at timestamptz,
  hidden_by uuid,
  hidden_by_name text,
  hidden_by_family boolean,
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
           r.created_at as asked_at
      from public.admin_requests r
     where r.request_type = 'tree_edit'
       and r.status = 'approved'
       and r.details ~ '^\s*\{'
       and (r.details::jsonb) ->> 'action' = 'delete'
     order by lower((r.details::jsonb) ->> 'targetMemberId'), r.created_at desc
  )
  select p.id, 'men'::text, p.full_name, p.gender, coalesce(p.is_deceased, false),
         p.hidden_at, p.hidden_by, hb.full_name, false,
         rq.full_name, req.asked_at
    from public.profiles p
    left join public.profiles hb on hb.id = p.hidden_by
    left join req on req.target = p.id::text
    left join public.profiles rq on rq.id = req.requester
   where coalesce(p.is_hidden_from_tree, false)
     and p.role is distinct from 'pending'
     and coalesce(lower(p.gender), '') <> 'female'
     and btrim(coalesce(p.full_name, '')) not in ('', 'بدون اسم')
     and not exists (select 1 from public.daughter_son_lineage d where d.profile_id = p.id)
     and not exists (select 1 from private.test_records t where t.id = p.id)
  union all
  select w.id, 'women'::text, w.full_name, w.gender, coalesce(w.is_deceased, false),
         w.hidden_at, w.hidden_by, hb.full_name, coalesce(w.hidden_by_family, false),
         rq.full_name, req.asked_at
    from public.women_members w
    left join public.profiles hb on hb.id = w.hidden_by
    left join req on req.target = w.id::text
    left join public.profiles rq on rq.id = req.requester
   where coalesce(w.is_hidden_from_tree, false)
     and btrim(coalesce(w.full_name, '')) <> ''
     and not exists (select 1 from private.test_records t where t.id = w.id)
   order by 6 desc nulls last, 3;
end;
$function$;

revoke all on function public.hidden_members_report() from public, anon;
grant execute on function public.hidden_members_report() to authenticated;
