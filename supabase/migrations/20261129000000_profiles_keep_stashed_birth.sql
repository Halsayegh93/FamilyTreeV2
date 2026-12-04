-- مطبَّق على الحي 2026-11-29 بعد تجربة (begin…raise exception بجلسة مدير: ميلاد رجلين مخفيين بقي، والمسح العادي يعمل)
-- إصلاح «المنتقد»: بعد 20261128221000 صار ميلاد العقدة المخفي فارغاً في شجرة النساء، وكان الآيفون يكتب هذا
-- الفراغ في profiles.birth_date عند «متوفى»/تاريخ الوفاة من شجرة النساء (WomenStore.updateMirroredProfileLife)
-- فيُمسح الميلاد الحقيقي. الحارس يحمي كل النسخ المنشورة: ملف ميلاده مخفي وله نسخة محفوظة في
-- private.women_hidden_birth → كتابة NULL على الميلاد تُتجاهل (يبقى القديم). لمسحه فعلاً: ألغِ الإخفاء أولاً.
create or replace function private.trg_profiles_keep_stashed_birth() returns trigger
language plpgsql security definer set search_path to '' as $f$
begin
  if new.birth_date is null and old.birth_date is not null
     and coalesce(new.is_birth_date_hidden, false)
     and exists (select 1 from private.women_hidden_birth h
                 join public.women_members w on w.id = h.woman_id
                 where w.id = new.id or w.linked_user_id = new.id) then
    new.birth_date := old.birth_date;
  end if;
  return new;
end $f$;
revoke all on function private.trg_profiles_keep_stashed_birth() from public, anon, authenticated;
drop trigger if exists trg_ab_profiles_keep_stashed_birth on public.profiles;
create trigger trg_ab_profiles_keep_stashed_birth before update of birth_date on public.profiles
  for each row execute function private.trg_profiles_keep_stashed_birth();
