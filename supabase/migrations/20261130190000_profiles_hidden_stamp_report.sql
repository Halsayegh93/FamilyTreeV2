-- «المخفيون» في «العائلة» (طلب المالك ٢٠٢٦-١١-٣٠ «حطلي بالادارة بالعائلة المخفيين علشان نعرف منو مخفي منو اخفاه»).
--
-- ١) من أخفاه ومتى في شجرة العائلة: `profiles.hidden_by` · `hidden_at` يختمهما `trg_profiles_hidden_stamp` عند تغيّر
--    `is_hidden_from_tree` (مثل `women_members` منذ 20261112130000). الإظهار يمسحهما. لا يكتبهما أحد بيده: تغييرهما
--    بلا تغيّر الإخفاء يُبقي القيمة القديمة. الإدراج لا يُختم (حساب المرأة يُخفى تلقائياً عند التسجيل — ليس «إخفاء»).
-- ٢) ما قبل اليوم: من أُخفي بطلب «حذف عضو» معتمد يأخذ معتمِد الطلب ووقته (الباقي «غير معروف»).
-- ٣) `hidden_members_report()` للمالك والمدير والمراقب (من يرى «العائلة»): المخفيون من الشجرتين بلا ما يُخفى
--    تلقائياً (حسابات النساء في شجرة العائلة، أبناء البنات، المعلّقون، بيانات التجربة) — الاسم، الشجرة، من أخفاه ومتى،
--    و«بطلب من» إن أُخفي بطلب معتمد، و«أخفاها أهلها» لشجرة النساء.
-- التراجع: supabase/rollback/20261130190000_profiles_hidden_stamp_report_rollback.sql

-- ١) الأعمدة والختم
alter table public.profiles
  add column if not exists hidden_by uuid,
  add column if not exists hidden_at timestamptz;

create or replace function public.profiles_hidden_stamp()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
begin
  -- صيانة الترحيل وحدها (لا مستخدم) تكتب الختم كما هو
  if current_user not in ('authenticated', 'anon')
     and coalesce(current_setting('family.hidden_backfill', true), '') = 'on' then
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
  before update of is_hidden_from_tree, hidden_by, hidden_at on public.profiles
  for each row execute function public.profiles_hidden_stamp();

-- ٢) ما قبل اليوم: طلبات «حذف عضو» (= إخفاء) المعتمدة
select set_config('family.hidden_backfill', 'on', true);
update public.profiles p
   set hidden_by = r.decider, hidden_at = r.decided_at
  from (
    select distinct on (lower((r.details::jsonb) ->> 'targetMemberId'))
           lower((r.details::jsonb) ->> 'targetMemberId') as target,
           coalesce(r.approved_by, r.replied_by) as decider,
           coalesce(r.replied_at, r.approved_at, r.created_at) as decided_at
      from public.admin_requests r
     where r.request_type = 'tree_edit'
       and r.status = 'approved'
       and r.details ~ '^\s*\{'
       and (r.details::jsonb) ->> 'action' = 'delete'
     order by lower((r.details::jsonb) ->> 'targetMemberId'), coalesce(r.replied_at, r.approved_at, r.created_at) desc
  ) r
 where p.id::text = r.target
   and coalesce(p.is_hidden_from_tree, false)
   and p.hidden_by is null;
select set_config('family.hidden_backfill', '', true);

-- ٣) القائمة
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
