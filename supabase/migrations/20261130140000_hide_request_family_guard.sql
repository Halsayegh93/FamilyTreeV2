-- مطبَّق على الحي ٢٠٢٦-١١-٣٠ بموافقة المالك («نعم، أضفه»)
-- «الوارد» الدفعة ٢ — ثغرة المنتقد: قبول طلب «حذف» (= إخفاء من الشجرة) لعضو له أسرة مرتبطة كان يمرّ من السيرفر،
-- والمنع في التطبيقين فقط (نسخة قديمة أو الموقع أو مسار آخر يتخطّاه). الآن `decide_admin_request` يرفضه هو:
-- أي ملف أبوه/أمه/زوجه هو (في `profiles` أو `women_members`) ⇒ P0001، hint = family_links_protected (يعرضه التطبيقان كما هو).
-- لا يمسّ الإخفاء المباشر من ورقة العضو ولا أي مسار آخر — طلبات الإخفاء وحدها.
-- التراجع: supabase/rollback/20261130140000_hide_request_family_guard_rollback.sql

do $patch$
declare
  sig  regprocedure := 'private.decide_admin_request_core(uuid,text,text,jsonb)'::regprocedure;
  d    text := pg_get_functiondef(sig);
  old  text := $x$          update public.profiles set is_hidden_from_tree = true where id = tgt;$x$;
  new  text := $x$          -- طلب الإخفاء: لا يُخفى من له أسرة مرتبطة (20261130140000)
          if exists (select 1 from public.profiles c where c.id <> tgt and (c.father_id = tgt or c.mother_id = tgt or c.husband_id = tgt))
             or exists (select 1 from public.women_members w where w.parent_id = tgt or w.mother_id = tgt or w.husband_id = tgt) then
            raise exception 'لا يُخفى من له أسرة مرتبطة — صحّح الاسم بدل الإخفاء'
              using errcode = 'P0001', hint = 'family_links_protected';
          end if;
          update public.profiles set is_hidden_from_tree = true where id = tgt;$x$;
  n    int := (length(d) - length(replace(d, old, ''))) / length(old);
begin
  if n <> 1 then
    raise exception 'hide_request_family_guard: النص المتوقع وُجد % مرة بدل 1', n;
  end if;
  execute replace(d, old, new);
end;
$patch$;
