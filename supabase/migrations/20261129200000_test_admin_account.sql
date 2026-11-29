-- مطبَّق على الحي ٢٠٢٦-١١-٢٩ بعد تجربة
-- طلب المالك ٢٠٢٦-١١-٢٩: «خل حساب ٩٤٩٤٢٦٢٣ فعله و خل مدير» — حساب التجربة (المحاكي) يصير مديراً مفعّلاً
-- مخفياً من الشجرة، ويرى طلبات التجربة مثل المالك (private.test_viewers) حتى تُحذف.
create table if not exists private.test_viewers (id uuid primary key, note text, created_at timestamptz default now());
insert into private.test_viewers(id, note) values ('2e4ae135-7250-4e07-a62b-8059985a9337', 'حساب تجربة المالك — مدير')
  on conflict (id) do nothing;

create or replace function public.test_ids_hidden_from_me() returns uuid[]
language sql stable security definer set search_path to '' as $f$
  select case when not exists (select 1 from private.test_records) then '{}'::uuid[]
              when coalesce(public.current_user_role(), '') = 'owner' then '{}'::uuid[]
              when public.current_profile_id() in (select v.id from private.test_viewers v) then '{}'::uuid[]
              else public.test_record_ids() end;
$f$;

create or replace function private.trg_drop_test_notification() returns trigger
language plpgsql security definer set search_path to '' as $f$
begin
  if not exists (select 1 from private.test_records) then
    return new;
  end if;
  if not exists (
       select 1 from private.test_records t
        where t.id in (new.target_member_id, new.subject_member_id, new.created_by, new.request_id)
           or (new.details is not null and strpos(lower(new.details::text), t.id::text) > 0))
     and coalesce(new.title, '') || ' ' || coalesce(new.body, '') !~ '(تجريبي|تجربة —)' then
    return new;
  end if;
  if coalesce(current_setting('family.test_seed', true), '') = 'on' then
    return null;
  end if;
  if new.target_member_id is not null
     and (exists (select 1 from public.profiles p where p.id = new.target_member_id and p.role = 'owner')
          or new.target_member_id in (select v.id from private.test_viewers v)) then
    return new;
  end if;
  return null;
end;
$f$;

update public.profiles set
  first_name = 'تجربة', full_name = 'تجربة — مدير المحاكي المحمدعلي', family_name = 'المحمدعلي',
  gender = 'male', role = 'admin', status = 'active', is_approved = true, is_hidden_from_tree = true
where id = '2e4ae135-7250-4e07-a62b-8059985a9337';
