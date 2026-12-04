-- التراجع عن 20261128221000_women_birth_respects_profile_hidden — يعيد الحي كما كان:
-- القيم المحفوظة ترجع لعمود women_members.birth_date (حيث هو فارغ)، ثم تُحذف المشغّلات والدوال والجدول.
drop trigger if exists trg_zz_profile_birth_hidden_to_women on public.profiles;
drop trigger if exists trg_women_birth_mask on public.women_members;
update public.women_members w set birth_date = h.birth_date
  from private.women_hidden_birth h
  where h.woman_id = w.id and w.birth_date is null;
drop function if exists private.trg_profile_birth_hidden_to_women();
drop function if exists private.trg_women_birth_mask();
drop function if exists private.women_birth_owner_hidden(uuid, uuid);
drop table if exists private.women_hidden_birth;
