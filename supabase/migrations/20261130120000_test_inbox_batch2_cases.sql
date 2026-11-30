-- مطبَّق على الحي ٢٠٢٦-١١-٣٠ (بيانات تجربة فقط — للمالك وحساب المحاكي، تُنظَّف تلقائياً مع بقية التجربة)
-- حالات «الوارد» الدفعة ٢ الناقصة (batch2.png): امتداد 20261129180000_test_requests_all_types.
--
--  ١) إخفاء عضو بلا أسرة وليس مكرّراً: «طلال يوسف» (أُضيف بالخطأ).
--  ٢) مكرّر: «سامي ناصر» مرتين — القديم له ابن «راشد»، والجديد بلا أبناء ← طلب إخفاء الجديد.
--  ٣) إخفاء ممنوع: «جاسم ناصر» له ابنان (بدر، سعد) وبنت في شجرة النساء (هند).
--  ٤) بلاغان إضافيان على التعليق نفسه (٣ بلاغات على تعليق واحد) من مبلّغين مختلفين.
--  ٥) «إضافة ابن» ×٧ إضافية (٨ مع زياد): عادية، ومكرّر محتمل (بدر تحت جاسم)، ومكرّر داخل القائمة (مبارك ×٢ تحت عمر)،
--     واسم ناقص (بلا اسم تحت ناصر). وزياد يصير «زياد» بلا بادئة التجربة (البادئة كانت تُقرأ كاسم أول).
-- التشغيل: select private.seed_test_inbox_batch2();  (بعد seed_test_join_requests و seed_test_request_types)
-- التنظيف: مع البقية — select private.purge_test_records(true);

create or replace function private.seed_test_inbox_batch2()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  fam   constant text := 'المحمدعلي';
  m_n   uuid := private.test_id('ناصر');
  m_y   uuid := private.test_id('يوسف');
  m_h   uuid := private.test_id('حمد');
  m_o   uuid := private.test_id('عمر');
  rq    uuid := (select t.id from private.test_records t where t.kind = 'type_member' and t.label = 'مقدّم الطلبات' limit 1);
  ziad  uuid := (select t.id from private.test_records t where t.kind = 'type_member' and t.label = 'ابن مضاف' limit 1);
  cmt   uuid := (select t.id from private.test_records t where t.kind = 'type_comment' limit 1);
  talal uuid := gen_random_uuid();
  sami1 uuid := gen_random_uuid();
  sami2 uuid := gen_random_uuid();
  rashed uuid := gen_random_uuid();
  jasim uuid := gen_random_uuid();
  badr  uuid := gen_random_uuid();
  saad  uuid := gen_random_uuid();
  hind  uuid := gen_random_uuid();
  c_salem uuid := gen_random_uuid();
  c_fahad uuid := gen_random_uuid();
  c_naif  uuid := gen_random_uuid();
  c_badr  uuid := gen_random_uuid();
  c_mub1  uuid := gen_random_uuid();
  c_mub2  uuid := gen_random_uuid();
  c_empty uuid := gen_random_uuid();
  exp   timestamptz := private.test_batch_expiry();
  rec   record;
begin
  if m_n is null or rq is null or cmt is null then
    raise exception 'شغّل أولاً: seed_test_join_requests() ثم seed_test_request_types()';
  end if;
  if exists (select 1 from private.test_records where kind like 'b2_%') then
    raise exception 'حالات الدفعة ٢ موجودة — لا تكرار';
  end if;
  perform set_config('family.test_seed', 'on', true);

  insert into private.test_records (id, kind, label, expires_at)
  values (talal, 'b2_member', 'طلال — إخفاء بلا أسرة', exp),
         (sami1, 'b2_member', 'سامي ١ — يبقى', exp),
         (sami2, 'b2_member', 'سامي ٢ — مكرّر', exp),
         (rashed, 'b2_member', 'راشد بن سامي ١', exp),
         (jasim, 'b2_member', 'جاسم — له أسرة', exp),
         (badr, 'b2_member', 'بدر بن جاسم', exp),
         (saad, 'b2_member', 'سعد بن جاسم', exp),
         (hind, 'b2_woman', 'هند بنت جاسم', exp),
         (c_salem, 'b2_child', 'سالم (إضافة ابن)', exp),
         (c_fahad, 'b2_child', 'فهد (إضافة ابن)', exp),
         (c_naif, 'b2_child', 'نايف (إضافة ابن)', exp),
         (c_badr, 'b2_child', 'بدر مكرّر (إضافة ابن)', exp),
         (c_mub1, 'b2_child', 'مبارك ١ (إضافة ابن)', exp),
         (c_mub2, 'b2_child', 'مبارك ٢ (إضافة ابن)', exp),
         (c_empty, 'b2_child', 'بلا اسم (إضافة ابن)', exp);

  -- الأعضاء (رجال الشجرة)
  insert into public.profiles (id, first_name, full_name, family_name, father_id, gender, role, status,
                               is_hidden_from_tree, sort_order, is_deceased, is_married, created_at)
  values (talal, 'طلال', 'طلال يوسف ناصر تجريبي ' || fam, fam, m_y, 'male', 'member', 'active', false, 9, false, false, now() - interval '3 days'),
         (sami1, 'سامي', 'سامي ناصر تجريبي ' || fam, fam, m_n, 'male', 'member', 'active', false, 10, false, true, '2024-03-10'),
         (sami2, 'سامي', 'سامي ناصر تجريبي ' || fam, fam, m_n, 'male', 'member', 'active', false, 11, false, false, now() - interval '2 days'),
         (jasim, 'جاسم', 'جاسم ناصر تجريبي ' || fam, fam, m_n, 'male', 'member', 'active', false, 12, false, true, '2023-05-01');
  insert into public.profiles (id, first_name, full_name, family_name, father_id, gender, role, status,
                               is_hidden_from_tree, sort_order, is_deceased, is_married, created_at)
  values (rashed, 'راشد', 'راشد سامي ناصر تجريبي ' || fam, fam, sami1, 'male', 'member', 'active', false, 1, false, false, '2024-06-01'),
         (badr, 'بدر', 'بدر جاسم ناصر تجريبي ' || fam, fam, jasim, 'male', 'member', 'active', false, 1, false, false, '2023-06-01'),
         (saad, 'سعد', 'سعد جاسم ناصر تجريبي ' || fam, fam, jasim, 'male', 'member', 'active', false, 2, false, false, '2023-06-01');
  insert into public.women_members (id, first_name, full_name, parent_id, gender, sort_order)
  values (hind, 'هند', 'هند جاسم ناصر تجريبي ' || fam, jasim, 'female', 3);

  -- ١–٣) طلبات الإخفاء
  perform private.test_tree_edit(rq, talal, 'delete', jsonb_build_object('reason', 'أُضيف بالخطأ — ليس من الفرع'), now() - interval '35 minutes');
  perform private.test_tree_edit(rq, sami2, 'delete', jsonb_build_object('reason', 'مكرر — نفس الشخص باسم «سامي ناصر»'), now() - interval '55 minutes');
  perform private.test_tree_edit(rq, jasim, 'delete', jsonb_build_object('reason', 'الاسم مكتوب خطأ'), now() - interval '75 minutes');

  -- ٤) بلاغان آخران على التعليق نفسه
  insert into public.admin_requests (member_id, requester_id, request_type, status, details, new_value, created_at)
  values (m_h, m_h, 'content_report', 'pending', '[تعليق] تجربة — تعليق للتبليغ عنه — السبب: إساءة لعضو', cmt::text, now() - interval '3 hours'),
         (m_n, m_n, 'content_report', 'pending', '[تعليق] تجربة — تعليق للتبليغ عنه — السبب: محتوى غير لائق', cmt::text, now() - interval '4 hours');

  -- ٥) «إضافة ابن»: زياد بلا البادئة + سبعة جدد (معلّقون كما يكتبهم التطبيق: عضو، حالته معلّق)
  update public.profiles set first_name = 'زياد', full_name = 'زياد حمد سالم تجريبي ' || fam where id = ziad;
  insert into public.profiles (id, first_name, full_name, family_name, father_id, gender, role, status,
                               is_hidden_from_tree, sort_order, is_deceased, is_married)
  values (c_salem, 'سالم', 'سالم جاسم ناصر تجريبي ' || fam, fam, jasim, 'male', 'member', 'pending', false, 4, false, false),
         (c_fahad, 'فهد', 'فهد حمد سالم تجريبي ' || fam, fam, m_h, 'male', 'member', 'pending', false, 7, false, false),
         (c_naif, 'نايف', 'نايف يوسف ناصر تجريبي ' || fam, fam, m_y, 'male', 'member', 'pending', false, 2, false, false),
         (c_badr, 'بدر', 'بدر جاسم ناصر تجريبي ' || fam, fam, jasim, 'male', 'member', 'pending', false, 5, false, false),
         (c_mub1, 'مبارك', 'مبارك عمر خالد تجريبي ' || fam, fam, m_o, 'male', 'member', 'pending', false, 1, false, false),
         (c_mub2, 'مبارك', 'مبارك عمر خالد تجريبي ' || fam, fam, m_o, 'male', 'member', 'pending', false, 2, false, false),
         (c_empty, '', '', fam, m_n, 'male', 'member', 'pending', false, 13, false, false);
  for rec in
    select * from (values (c_salem, jasim, 'سالم', 50), (c_fahad, m_h, 'فهد', 65), (c_naif, m_y, 'نايف', 80),
                          (c_badr, jasim, 'بدر', 95), (c_mub1, m_o, 'مبارك', 110), (c_mub2, m_o, 'مبارك', 112),
                          (c_empty, m_n, '', 125)) v(child, father, nm, mins)
  loop
    insert into public.admin_requests (member_id, requester_id, request_type, status, details, new_value, created_at)
    values (rec.father, rec.father, 'child_add', 'pending', 'تمت إضافة ابن جديد: ' || rec.nm || ' (حي).',
            rec.child::text, now() - (rec.mins || ' minutes')::interval);
  end loop;

  update private.test_records t set kind = 'b2_request'
   where t.kind = 'admin_request'
     and t.id in (select r.id from public.admin_requests r
                   where r.member_id in (talal, sami2, jasim, m_h, m_n, m_y, m_o, c_salem)
                     and r.request_type in ('tree_edit', 'content_report', 'child_add'));
  perform set_config('family.test_seed', '', true);

  return jsonb_build_object(
    'tree_edit_delete', (select count(*) from public.admin_requests r where r.request_type = 'tree_edit' and r.new_value = 'delete'
                          and r.status = 'pending' and public.is_test_record(r.member_id)),
    'comment_reports', (select count(*) from public.admin_requests r where r.request_type = 'content_report' and r.new_value = cmt::text and r.status = 'pending'),
    'child_add', (select count(*) from public.admin_requests r where r.request_type = 'child_add' and r.status = 'pending' and public.is_test_record(r.member_id)));
end;
$$;
revoke all on function private.seed_test_inbox_batch2() from public, anon, authenticated;
