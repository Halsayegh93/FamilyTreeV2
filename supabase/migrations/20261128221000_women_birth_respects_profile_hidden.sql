-- مطبَّق على الحي ٢٠٢٦-١١-٢٨ بعد تجربة begin…raise exception 'TRIAL' (موافقة المالك «طبق و صلح»).
-- الثغرة: «إخفاء تاريخ الميلاد» في الملف لا يصل شجرة النساء — التطبيقات تقرأ women_members مباشرة
-- (select() في الآيفون والأندرويد، وRealtime)، وفيها الميلاد نسخة: عقدة المرأة المربوطة (linked_user_id)،
-- ومرآة الابن الذكر (id = معرّف ملفه، تكتبها sync_profile_update_to_women). وقت الترحيل: ٣ صفوف (امرأة + رجلان).
-- الحل من السيرفر لكل النسخ بلا تعديل تطبيق: ما دام صاحب الملف مخفياً ميلاده يبقى women_members.birth_date فارغاً
-- والقيمة محفوظة في private.women_hidden_birth، وتعود عند إلغاء الإخفاء (أو فكّ الربط).
-- الإدارة وصاحبة الملف يرون الميلاد من ملفها (members_masked)، لا على عقدة شجرة النساء.

create table if not exists private.women_hidden_birth (
  woman_id   uuid primary key references public.women_members(id) on delete cascade deferrable initially deferred,
  birth_date date not null,
  stashed_at timestamptz not null default now()
);
revoke all on private.women_hidden_birth from public, anon, authenticated;

create or replace function private.women_birth_owner_hidden(p_id uuid, p_linked uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.profiles p
    where (p.id = p_id or p.id = p_linked) and coalesce(p.is_birth_date_hidden, false)
  );
$$;
revoke all on function private.women_birth_owner_hidden(uuid, uuid) from public, anon, authenticated;

-- كل كتابة على عقدة صاحبها مخفيّ الميلاد (التطبيقات، مرآة الملف، الإدارة): القيمة تُحفظ جانباً والعمود فارغ.
create or replace function private.trg_women_birth_mask()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if private.women_birth_owner_hidden(new.id, new.linked_user_id) then
    if new.birth_date is not null then
      insert into private.women_hidden_birth (woman_id, birth_date) values (new.id, new.birth_date)
      on conflict (woman_id) do update set birth_date = excluded.birth_date, stashed_at = now();
      new.birth_date := null;
    end if;
  elsif tg_op = 'UPDATE' and new.linked_user_id is distinct from old.linked_user_id and new.birth_date is null then
    -- فُكّ ربطها بملف مخفيّ الميلاد ← ترجع قيمتها
    select h.birth_date into new.birth_date from private.women_hidden_birth h where h.woman_id = new.id;
    delete from private.women_hidden_birth where woman_id = new.id;
  elsif new.birth_date is not null then
    delete from private.women_hidden_birth where woman_id = new.id;
  end if;
  return new;
end;
$$;
revoke all on function private.trg_women_birth_mask() from public, anon, authenticated;

drop trigger if exists trg_women_birth_mask on public.women_members;
create trigger trg_women_birth_mask
  before insert or update of birth_date, linked_user_id on public.women_members
  for each row execute function private.trg_women_birth_mask();

-- تبديل «إخفاء تاريخ الميلاد» في الملف يصل عقدته في شجرة النساء.
create or replace function private.trg_profile_birth_hidden_to_women()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.is_birth_date_hidden is not distinct from old.is_birth_date_hidden then
    return null;
  end if;
  if coalesce(new.is_birth_date_hidden, false) then
    insert into private.women_hidden_birth (woman_id, birth_date)
      select w.id, w.birth_date from public.women_members w
      where (w.id = new.id or w.linked_user_id = new.id) and w.birth_date is not null
    on conflict (woman_id) do update set birth_date = excluded.birth_date, stashed_at = now();
    update public.women_members w set birth_date = null
      where (w.id = new.id or w.linked_user_id = new.id) and w.birth_date is not null;
  else
    update public.women_members w set birth_date = h.birth_date
      from private.women_hidden_birth h
      where h.woman_id = w.id and (w.id = new.id or w.linked_user_id = new.id) and w.birth_date is null;
    delete from private.women_hidden_birth h
      using public.women_members w
      where h.woman_id = w.id and (w.id = new.id or w.linked_user_id = new.id);
  end if;
  return null;
end;
$$;
revoke all on function private.trg_profile_birth_hidden_to_women() from public, anon, authenticated;

drop trigger if exists trg_zz_profile_birth_hidden_to_women on public.profiles;
create trigger trg_zz_profile_birth_hidden_to_women
  after update of is_birth_date_hidden on public.profiles
  for each row execute function private.trg_profile_birth_hidden_to_women();

-- الصفوف الحالية (بلا جلسة مستخدم: لا إشعارات «تعديل بيانات»)
insert into private.women_hidden_birth (woman_id, birth_date)
  select w.id, w.birth_date from public.women_members w
  where w.birth_date is not null and private.women_birth_owner_hidden(w.id, w.linked_user_id)
on conflict (woman_id) do update set birth_date = excluded.birth_date, stashed_at = now();
update public.women_members w set birth_date = null
  where w.birth_date is not null and private.women_birth_owner_hidden(w.id, w.linked_user_id);
