-- التراجع عن 20261129200000_test_admin_account: الحساب يرجع عضواً معلّقاً بلا اسم، وتُعاد الدالتان كما كانتا
create or replace function public.test_ids_hidden_from_me() returns uuid[]
language sql stable security definer set search_path to '' as $f$
  select case when not exists (select 1 from private.test_records) then '{}'::uuid[]
              when coalesce(public.current_user_role(), '') = 'owner' then '{}'::uuid[]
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
     and exists (select 1 from public.profiles p where p.id = new.target_member_id and p.role = 'owner') then
    return new;
  end if;
  return null;
end;
$f$;
drop table if exists private.test_viewers;
update public.profiles set first_name = '', full_name = '', family_name = null, gender = null,
  role = 'member', status = 'pending', is_approved = false, is_hidden_from_tree = false
where id = '2e4ae135-7250-4e07-a62b-8059985a9337';
