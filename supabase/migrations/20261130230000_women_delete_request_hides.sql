-- «طلب حذف» في شجرة النساء يصير «إخفاء من الشجرة» (المالك ٢٠٢٦-١١-٣٠: «ابيك توحد … طبق المقترح»): مثل شجرة العائلة،
-- العقدة تُخفى (`is_hidden_from_tree`، يختمها `trg_women_hidden_stamp` بمن قرّر) وتبقى في السجل، ولا تُخفى من لها أسرة
-- مرتبطة (أبناء/بنات/زوج/زوجة — `family_links_protected`) كحارس طلب الإخفاء في شجرة العائلة (20261130140000).
-- تعديل سطرين في `private.apply_women_request` فقط (فرع `delete`)؛ يتوقف إن تغيّرت الدالة.
-- التراجع: supabase/rollback/20261130230000_women_delete_request_hides_rollback.sql
do $mig$
declare d text;
  old_block text := $o$    delete from public.women_members where id = node_id;
    return jsonb_build_object('body', 'تم حذف «' || coalesce(node.first_name, '') || '» من شجرة النساء');$o$;
  new_block text := $n$    -- إخفاء لا حذف (المالك ٢٠٢٦-١١-٣٠ «توحيد الأوامر»): تبقى في السجل مثل شجرة العائلة، ولا تُخفى من لها أسرة مرتبطة
    if exists (select 1 from public.women_members c
                where c.id <> node_id and (c.parent_id = node_id or c.mother_id = node_id or c.husband_id = node_id))
       or exists (select 1 from public.profiles p
                   where p.father_id = node_id or p.mother_id = node_id or p.husband_id = node_id) then
      raise exception 'لا تُخفى من لها أسرة مرتبطة — صحّح الاسم بدل الإخفاء'
        using errcode = 'P0001', hint = 'family_links_protected';
    end if;
    update public.women_members set is_hidden_from_tree = true where id = node_id;
    return jsonb_build_object('body', 'تم إخفاء «' || coalesce(node.first_name, '') || '» من شجرة النساء');$n$;
begin
  d := pg_get_functiondef('private.apply_women_request(jsonb,text)'::regprocedure);
  if position(old_block in d) = 0 then raise exception 'apply_women_request changed — stop'; end if;
  execute replace(d, old_block, new_block);
end $mig$;
