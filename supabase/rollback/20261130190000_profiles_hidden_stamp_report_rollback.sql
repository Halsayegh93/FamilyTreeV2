-- تراجع 20261130190000_profiles_hidden_stamp_report: قائمة المخفيين وختم «من أخفاه» في شجرة العائلة
drop function if exists public.hidden_members_report();
drop trigger if exists trg_profiles_hidden_stamp on public.profiles;
drop function if exists public.profiles_hidden_stamp();
alter table public.profiles drop column if exists hidden_by, drop column if exists hidden_at;
