-- تراجع 20261202110000_daughter_family_drafts — رقع عكسية بفحص البصمة (لا نسخ كاملة)، ثم حذف الجديد.
-- · لكل دالة مرقّعة: البصمة يجب أن تكون بصمة ما بعد الترحيل (٢٠٢٦-١٢-٠٢)، وبعد الإزالة بصمة الحي قبله؛ وإلا يرمي ولا يغيّر.
--   منها private.apply_women_relative_request (فحص الحلقة في طلب «الأم» العادي) — تُعاد قبل حذف daughter_family_kin_up.
-- · يرفض (ولا يغيّر شيئاً) ما دام في admin_requests طلب «بيانات أسرة» معلّق — قرّر فيه أو احذفه أولاً؛ لا رفض تلقائي.
-- · يرفض ما دام 20261202120000 أو 20261202130000 مطبَّقاً (تراجعهما أولاً).
-- · يُحذف: المحفّزان trg_daughter_family_request_lock وtrg_app_config_daughter_family_since، دوال «بيانات الأسرة»، مفاتيح
--   daughter_family_* في app_config، وجدول
--   public.daughter_family_drafts — **المسودات تضيع**.
do $rb$
declare
  f    record;
  p    record;
  src  text;
  outx text;
  n    int;
  i    int;
begin
  -- طلب «بيانات أسرة» معلّق: لا تراجع (التراجع لا يرفض الطلبات تلقائياً — قرّر فيها أو احذفها أولاً)
  if to_regprocedure('private.is_daughter_family(text)') is not null then
    select count(*) into n from public.admin_requests r
     where r.request_type = 'lineage_request' and r.status = 'pending' and private.is_daughter_family(r.details);
    if n > 0 then
      raise exception 'يوجد % طلب «بيانات أسرة» معلّق — قرّر فيه أو احذفه قبل التراجع (التراجع لا يرفض الطلبات تلقائياً)', n
        using errcode = 'P0001', hint = 'pending_family_requests';
    end if;
  end if;
  if to_regclass('public.daughter_family_items') is not null then
    raise exception 'تراجع 20261202120000_daughter_family_decide أولاً';
  end if;
  if to_regprocedure('private.signup_wording_pairs()') is not null then
    raise exception 'تراجع 20261202130000_signup_wording_father_mother أولاً';
  end if;
  for f in select * from (values
    ('public.link_woman_account(uuid,uuid,uuid,text)'::regprocedure, array['248a323ca677aa0737c0467ffc43e808'], array['803ed2d958289bf98cc47fce6cd8901d']),
    ('public.my_completion_ask()'::regprocedure, array['6949b948aa40ae7fcb96a49e696b01d2'], array['8b9c3f27e19fa1d161e2d64c38a3a29f']),
    ('public.my_lineage_status()'::regprocedure, array['0e6a0114bf81316883ec02b8c4dd8f1d'], array['ba120b3c58834bfa85a4b124e9bc1a3c']),
    ('public.my_daughter_lineage_status()'::regprocedure, array['526807827590653b1d7a14997025d60b'], array['cbdea011c48fa6abf416d6ef16f1cc54']),
    ('public.answer_completion_ask(jsonb)'::regprocedure, array['3155b4dfe334c647fbfe102fd1a63835'], array['83c46f1b62d4a72005a3579a0f72053e']),
    ('public.ask_join_completion(uuid,text[],text)'::regprocedure, array['2a198e981affb15b4a22b8b2134dfbb9'], array['69822ee01571d602a2e53050bd78a581']),
    ('public.join_completion_field_label(text)'::regprocedure, array['38ca3d3175fd230cbdc0769646e85167'], array['c4e41921e21678b01cdaed410c409f8b']),
    ('public.repoint_women_node(uuid,uuid)'::regprocedure, array['b083c31dc5e2a322bd42030715a0bf15'], array['d96ee7e880ea05f59d1ac930673fc5ba']),
    ('public.finalize_account_deletion(uuid)'::regprocedure, array['33aabde6b6d94985d4aa09b7cd255243'], array['a9efe347dcfce3d6a9cfca1b77c46e96']),
    -- البصمة بعد الرقعة (٩) تُكتب من أول تشغيل لتجربة daughter_family_drafts (سطر MD5 في آخر نتيجتها)
    ('private.apply_women_relative_request(jsonb,text)'::regprocedure, array['f9b5dad948d4dded290656f219f49454'], array['172a118823bb1a992be7fb86057ebc4a'])
  ) t(fn, before_md5, after_md5) loop
    src := pg_get_functiondef(f.fn);
    if md5(src) = any (f.after_md5) then
      continue;   -- مُعادة من قبل
    end if;
    i := array_position(f.before_md5, md5(src));
    if i is null then
      raise exception '% changed after the migration (md5 %) — reverse by hand', f.fn, md5(src);
    end if;
    outx := src;
    for p in select * from (values
    ('public.link_woman_account(uuid,uuid,uuid,text)'::regprocedure,
     $a$  insert into public.notifications (target_member_id, title, body, kind, created_by)
  values (p.id, 'مرحباً بك في العائلة', 'تم قبول طلب انضمامك وربطك بشجرة النساء', 'join_approved', me);$a$,
     $a$  -- 20261202110000: بنت «من العائلة» لعقدة بأب ← صفّ «بيانات الأسرة»، ونصّ الإشعار باسم الأب (س١١ — النصّ هنا وحده)؛
  -- daughter_family_enabled مطفأ: لا صفّ، والإشعار بنصّه القديم حرفياً
  if public.config_bool('daughter_family_enabled', false) and w.parent_id is not null
     and (position('|family_signup:1' in coalesce(r.details, '')) > 0 or position('|father_' in coalesce(r.details, '')) > 0)
     and position('|outside_family:1' in coalesce(r.details, '')) = 0 then
    insert into public.daughter_family_drafts (profile_id, women_node_id, birth_at_open)
    values (p.id, wid, p.birth_date)
    on conflict (profile_id) do nothing;
  end if;
  insert into public.notifications (target_member_id, title, body, kind, created_by)
  values (p.id, 'مرحباً بك في العائلة',
          case when public.config_bool('daughter_family_enabled', false)
               then coalesce('تم اعتماد انضمامك وربطك بالشجرة مع: '
                             || nullif(btrim((select coalesce(nullif(btrim(fp.full_name), ''), fw.full_name)
                                                from public.women_members fw left join public.profiles fp on fp.id = fw.id
                                               where fw.id = w.parent_id)), ''),
                             'تم قبول طلب انضمامك وربطك بشجرة النساء')
               else 'تم قبول طلب انضمامك وربطك بشجرة النساء' end,
          'join_approved', me);$a$),
    ('public.my_completion_ask()'::regprocedure,
     $a$                        when r.request_type = 'lineage_request' then 'lineage'$a$,
     $a$                        when r.request_type = 'lineage_request' and private.is_daughter_family(r.details) then 'family'
                        when r.request_type = 'lineage_request' then 'lineage'$a$),
    ('public.my_lineage_status()'::regprocedure,
     $a$            where r.request_type = 'lineage_request' and r.requester_id = me.id and r.status = 'pending'$a$,
     $a$            where r.request_type = 'lineage_request' and r.requester_id = me.id and r.status = 'pending'
              and not private.is_daughter_family(r.details)$a$),
    ('public.my_lineage_status()'::regprocedure,
     $a$           where r.request_type = 'lineage_request' and r.requester_id = me.id and r.status = 'rejected'$a$,
     $a$           where r.request_type = 'lineage_request' and r.requester_id = me.id and r.status = 'rejected'
             and not private.is_daughter_family(r.details)$a$),
    ('public.my_daughter_lineage_status()'::regprocedure,
     $a$   where r.request_type = 'lineage_request' and r.requester_id = me and r.status = 'pending'$a$,
     $a$   where r.request_type = 'lineage_request' and r.requester_id = me and r.status = 'pending'
     and not private.is_daughter_family(r.details)$a$),
    ('public.my_daughter_lineage_status()'::regprocedure,
     $a$   where r.request_type = 'lineage_request' and r.requester_id = me and r.status = 'rejected'$a$,
     $a$   where r.request_type = 'lineage_request' and r.requester_id = me and r.status = 'rejected'
     and not private.is_daughter_family(r.details)$a$),
    ('public.answer_completion_ask(jsonb)'::regprocedure,
     $a$  select * into r from public.admin_requests where id = a.request_id for update;$a$,
     $a$  select * into r from public.admin_requests where id = a.request_id for update;
  if r.request_type = 'lineage_request' and private.is_daughter_family(r.details) then   -- 20261202110000
    raise exception 'بيانات الأسرة تُرسل من «أكمل بيانات أسرتك» (حدّث التطبيق)' using errcode = 'P0001', hint = 'use_family_bundle';
  end if;$a$),
    ('public.ask_join_completion(uuid,text[],text)'::regprocedure,
     $a$  select * into r from public.admin_requests where id = p_request_id for update;$a$,
     $a$  perform 1 from public.daughter_family_drafts d where d.request_id = p_request_id for update;   -- 20261202110000
  select * into r from public.admin_requests where id = p_request_id for update;$a$),
    ('public.ask_join_completion(uuid,text[],text)'::regprocedure,
     $a$  allowed := case when is_spouse then array['spouse_name']$a$,
     $a$  allowed := case when r.request_type = 'lineage_request' and private.is_daughter_family(r.details)
                  then array['mother', 'marriage', 'children']   -- 20261202110000
                  when is_spouse then array['spouse_name']$a$),
    ('public.ask_join_completion(uuid,text[],text)'::regprocedure,
     $a$  values (r.id, r.member_id, fields, note, me);$a$,
     $a$  values (r.id, r.member_id, fields, note, me);
  if r.request_type = 'lineage_request' and private.is_daughter_family(r.details) then   -- 20261202110000
    update public.daughter_family_drafts set status = 'info_requested', updated_at = now()
     where request_id = r.id and status = 'submitted';
  end if;$a$),
    ('public.join_completion_field_label(text)'::regprocedure,
     $a$    when 'spouse_name' then 'اسم الزوج أو الزوجة'$a$,
     $a$    when 'spouse_name' then 'اسم الزوج أو الزوجة'
    when 'mother'      then 'الأم'
    when 'marriage'    then 'الزواج'
    when 'children'    then 'الأبناء'$a$),
    ('public.repoint_women_node(uuid,uuid)'::regprocedure,
     $a$begin
  if p_old is null or p_new is null or p_old = p_new$a$,
     $a$begin
  perform private.daughter_family_repoint(p_old, p_new);   -- 20261202110000: «بيانات الأسرة»
  if p_old is null or p_new is null or p_old = p_new$a$),
    ('public.finalize_account_deletion(uuid)'::regprocedure,
     $a$  delete from public.admin_requests where member_id=job.profile_id or requester_id=job.profile_id;$a$,
     $a$  delete from public.daughter_family_drafts where profile_id=job.profile_id;   -- 20261202110000
  delete from public.admin_requests where member_id=job.profile_id or requester_id=job.profile_id;$a$),
    ('private.apply_women_relative_request(jsonb,text)'::regprocedure,
     $a$      if w.id = node.id or w.id = fa or w.parent_id = node.id or w.parent_id = fa or w.parent_id = gfa then
        raise exception 'women_circular' using errcode = 'P0001', hint = 'women_circular';
      end if;$a$,
     $a$      if w.id = node.id or w.id = fa or w.parent_id = node.id or w.parent_id = fa or w.parent_id = gfa then
        raise exception 'women_circular' using errcode = 'P0001', hint = 'women_circular';
      end if;
      if node.id = any (private.daughter_family_kin_up(array[w.id])) then   -- 20261202110000: ولا من نسله ولا من نسل أبيه
        raise exception 'women_circular' using errcode = 'P0001', hint = 'women_circular';
      end if;$a$),
    ('private.apply_women_relative_request(jsonb,text)'::regprocedure,
     $a$          if f.id = node.id or f.id = fa or f.id = gfa then
            raise exception 'women_circular' using errcode = 'P0001', hint = 'women_circular';
          end if;$a$,
     $a$          if f.id = node.id or f.id = fa or f.id = gfa then
            raise exception 'women_circular' using errcode = 'P0001', hint = 'women_circular';
          end if;
          if node.id = any (private.daughter_family_kin_up(array[f.id])) then   -- 20261202110000: أبوها ليس من نسله ولا من نسل أبيه
            raise exception 'women_circular' using errcode = 'P0001', hint = 'women_circular';
          end if;$a$),
    ('private.apply_women_relative_request(jsonb,text)'::regprocedure,
     $a$       order by c.created_at
       limit 1;
      if not found then
        if src = 'family_new' then$a$,
     $a$       order by c.created_at
       limit 1;
      if found and node.id = any (private.daughter_family_kin_up(array[w.id])) then   -- 20261202110000: زوجة الأب المُعادة كذلك
        raise exception 'women_circular' using errcode = 'P0001', hint = 'women_circular';
      end if;
      if not found then
        if src = 'family_new' then$a$),
    ('private.apply_women_relative_request(jsonb,text)'::regprocedure,
     $a$          if found then
            if coalesce(p_role, '') not in ('owner', 'admin') and private.women_node_rank(w.id, '{}'::uuid[]) > 0 then$a$,
     $a$          if found then
            if node.id = any (private.daughter_family_kin_up(array[w.id])) then   -- 20261202110000: البنت المربوطة ليست من نسله ولا من نسل أبيه
              raise exception 'women_circular' using errcode = 'P0001', hint = 'women_circular';
            end if;
            if coalesce(p_role, '') not in ('owner', 'admin') and private.women_node_rank(w.id, '{}'::uuid[]) > 0 then$a$)
    ) pp(fn, anchor, patch) where pp.fn = f.fn loop
      n := (length(outx) - length(replace(outx, p.patch, ''))) / length(p.patch);
      if n <> 1 then
        raise exception '% patch found % times — reverse by hand', f.fn, n;
      end if;
      outx := replace(outx, p.patch, p.anchor);
    end loop;
    execute outx;
    if md5(pg_get_functiondef(f.fn)) <> f.after_md5[i] then
      raise exception '% reverse patch did not give the expected text (md5 %)', f.fn, md5(pg_get_functiondef(f.fn));
    end if;
  end loop;
end
$rb$;

drop trigger if exists trg_daughter_family_request_lock on public.admin_requests;
drop function if exists private.daughter_family_request_lock();
drop function if exists public.submit_daughter_family();
drop function if exists public.daughter_family_husband_children(uuid);
drop function if exists public.save_daughter_family_draft(jsonb, text);
drop function if exists public.my_daughter_family();
drop function if exists private.daughter_family_repoint(uuid, uuid);
drop function if exists private.jsonb_replace_uuid(jsonb, uuid, uuid);
drop function if exists private.daughter_family_eligible(uuid);
drop function if exists private.daughter_family_items(uuid, uuid, jsonb, date);
drop function if exists private.daughter_family_check_draft(jsonb);
drop function if exists private.df_child_name_taken(uuid, text);
drop function if exists private.daughter_family_children_of(uuid, uuid);
drop function if exists private.daughter_family_other_marriages(uuid);
drop function if exists private.daughter_family_father_wives(uuid);
drop function if exists private.daughter_family_node_of(uuid, uuid);
drop function if exists private.daughter_family_young(date, date);
drop function if exists private.daughter_family_kin(uuid);
drop function if exists private.daughter_family_kin_up(uuid[]);
drop function if exists private.daughter_family_since();
drop function if exists private.df_assert_three(text, text);
drop function if exists private.df_norm_ids(jsonb, text[], text);
drop function if exists private.df_date_ok(jsonb);
drop function if exists private.df_text_ok(jsonb, int);
drop function if exists private.df_tidy(text);
drop function if exists private.df_uuid(text);
drop function if exists private.daughter_family_fail(text, text);
drop trigger if exists trg_app_config_daughter_family_since on public.app_config;
drop function if exists private.daughter_family_since_guard();
delete from public.app_config where key in ('daughter_family_enabled', 'daughter_family_since', 'daughter_family_marriage_min_age',
  'daughter_family_max_edits', 'daughter_family_max_resubmits', 'daughter_family_max_marriages', 'daughter_family_max_new_children',
  'daughter_family_other_marriages_enabled');
drop table if exists public.daughter_family_drafts;
