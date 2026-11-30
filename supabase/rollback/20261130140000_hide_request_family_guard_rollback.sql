-- تراجع 20261130140000_hide_request_family_guard: يحذف فحص الأسرة قبل الإخفاء من decide_admin_request_core
do $patch$
declare
  sig  regprocedure := 'private.decide_admin_request_core(uuid,text,text,jsonb)'::regprocedure;
  d    text := pg_get_functiondef(sig);
  old  text := $x$          -- طلب الإخفاء: لا يُخفى من له أسرة مرتبطة (20261130140000)
          if exists (select 1 from public.profiles c where c.id <> tgt and (c.father_id = tgt or c.mother_id = tgt or c.husband_id = tgt))
             or exists (select 1 from public.women_members w where w.parent_id = tgt or w.mother_id = tgt or w.husband_id = tgt) then
            raise exception 'لا يُخفى من له أسرة مرتبطة — صحّح الاسم بدل الإخفاء'
              using errcode = 'P0001', hint = 'family_links_protected';
          end if;
$x$;
  n    int := (length(d) - length(replace(d, old, ''))) / length(old);
begin
  if n <> 1 then
    raise exception 'rollback: النص المتوقع وُجد % مرة بدل 1', n;
  end if;
  execute replace(d, old, '');
end;
$patch$;
