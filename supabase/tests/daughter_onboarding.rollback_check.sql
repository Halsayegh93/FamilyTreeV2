-- فحص التراجع الكامل (٢٠٢٦-١٢-٠٢): يُشغَّل في دفعة واحدة بعد الترحيلات الأربعة ثم تراجعها بالترتيب 120000 ← 130000 ←
-- 110000 ← 100000 (تراجع ١٢٠٠٠٠ والـ١٣٠٠٠٠ مطبَّق يجرّب حالة «الاثنان معاً»، وتراجع ١٣٠٠٠٠ بعده حالة «بلا ١٢٠٠٠٠»)، وسطر
-- اللقطة محذوف قبل تراجع 100000 ليُجرَّب النصّ الاحتياطي المكتوب في ملفه. يرمي ROLLBACK_RESULT.
-- K6 (رفض التراجع مع طلب معلّق): قبل السلسلة يُنشئ المشغّل طلب «بيانات أسرة» معلّقاً، ويشغّل تراجع 120000 ثم 110000 كلاً
-- في كتلة فرعية تُلغى، ويسجّل رسالة كل رفض في جدول مؤقت _rb_refused(tag, msg) بالوسمين r3 وr2، ثم حالة الطلب بعدهما
-- بالوسم pending_after، ثم يحذف الطلب ويكمل السلسلة. غياب الجدول = K6 ✗.
do $chk$
declare
  x    record;
  pass int := 0;
  fail int := 0;
  out  text := '';
  ok   boolean;
begin
  for x in select * from (values
    ('public.search_members_by_name(text)', 'c335ff4b070cdcc94fd104348205379c'),
    ('public.guard_admin_request_insert()', '1bb65967c8ee5b85dfb2dc2d37a10902'),
    ('public.link_woman_account(uuid,uuid,uuid,text)', '803ed2d958289bf98cc47fce6cd8901d'),
    ('public.my_completion_ask()', '8b9c3f27e19fa1d161e2d64c38a3a29f'),
    ('public.my_lineage_status()', 'ba120b3c58834bfa85a4b124e9bc1a3c'),
    ('public.my_daughter_lineage_status()', 'cbdea011c48fa6abf416d6ef16f1cc54'),
    ('public.answer_completion_ask(jsonb)', '83c46f1b62d4a72005a3579a0f72053e'),
    ('public.ask_join_completion(uuid,text[],text)', '69822ee01571d602a2e53050bd78a581'),
    ('public.join_completion_field_label(text)', 'c4e41921e21678b01cdaed410c409f8b'),
    ('public.repoint_women_node(uuid,uuid)', 'd96ee7e880ea05f59d1ac930673fc5ba'),
    ('public.finalize_account_deletion(uuid)', 'a9efe347dcfce3d6a9cfca1b77c46e96'),
    ('public.decide_lineage_request(uuid,text,text,uuid)', 'a7d291340e75b5814663cdf6bbce778f'),
    ('public.trg_family_links_protect_delete()', '34e5020264d1a32dadbd958fe94c0c25'),
    ('public.submit_outside_lineage(text)', 'ba56890b0a59422b11667af35ea888e6'),
    ('public.add_daughter_and_link_spouse(uuid,uuid,text)', '2bc5bb8409dfa94d5bf13c4da8c43be3'),
    ('private.apply_women_relative_request(jsonb,text)', '172a118823bb1a992be7fb86057ebc4a')
  ) t(fn, md) loop
    ok := md5(pg_get_functiondef(x.fn::regprocedure)) = x.md;
    if ok then pass := pass + 1; else fail := fail + 1; end if;
    out := out || 'K1 ' || x.fn || ' back to live text ' || case when ok then '✓' else '✗' end || E'\n';
  end loop;
  ok := (select l.lanname || '/' || p.provolatile::text from pg_proc p join pg_language l on l.oid = p.prolang
          where p.oid = 'public.search_members_by_name(text)'::regprocedure) = 'sql/s'
        and has_function_privilege('authenticated', 'public.search_members_by_name(text)', 'execute')
        and not has_function_privilege('anon', 'public.search_members_by_name(text)', 'execute');
  if ok then pass := pass + 1; else fail := fail + 1; end if;
  out := out || 'K2 search_members_by_name sql/stable, grants kept ' || case when ok then '✓' else '✗' end || E'\n';
  ok := to_regclass('public.daughter_family_drafts') is null and to_regclass('public.daughter_family_items') is null
        and to_regclass('public.woman_other_marriages') is null and to_regclass('private.signup_lookups') is null
        and to_regclass('private.migration_snapshots') is null;
  if ok then pass := pass + 1; else fail := fail + 1; end if;
  out := out || 'K3 new tables gone ' || case when ok then '✓' else '✗' end || E'\n';
  ok := not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                     where (n.nspname, p.proname) in (('public', 'signup_father_lookup'), ('public', 'set_my_join_father'),
                       ('public', 'my_daughter_family'), ('public', 'save_daughter_family_draft'), ('public', 'submit_daughter_family'),
                       ('public', 'daughter_family_husband_children'), ('public', 'daughter_family_for_admin'),
                       ('public', 'decide_daughter_family'), ('public', 'reject_daughter_family'))
                        or (n.nspname = 'private' and (p.proname like 'daughter_family%' or p.proname like 'df\_%'
                            or p.proname in ('is_tree_man', 'is_daughter_family', 'signup_query_words', 'signup_lookup_gate',
                                             'normalize_join_father', 'jsonb_replace_uuid', 'apply_daughter_family_item',
                                             'signup_wording_pairs'))))
        and not exists (select 1 from pg_trigger where tgname in ('trg_daughter_family_request_lock', 'trg_app_config_daughter_family_since'));
  if ok then pass := pass + 1; else fail := fail + 1; end if;
  out := out || 'K4 new functions and trigger gone ' || case when ok then '✓' else '✗' end || E'\n';
  ok := not exists (select 1 from public.app_config where key like 'daughter_family%' or key like 'signup_lookup%');
  if ok then pass := pass + 1; else fail := fail + 1; end if;
  out := out || 'K5 app_config keys gone ' || case when ok then '✓' else '✗' end || E'\n';
  ok := false;
  if to_regclass('pg_temp._rb_refused') is not null then
    execute $q$select count(*) filter (where tag in ('r3', 'r2') and msg like 'يوجد % طلب «بيانات أسرة» معلّق%') = 2
                      and count(*) filter (where tag = 'pending_after' and msg = 'pending') = 1
                 from pg_temp._rb_refused$q$ into ok;
  end if;
  if ok then pass := pass + 1; else fail := fail + 1; end if;
  out := out || 'K6 rollbacks 120000 and 110000 refused while a family request was pending (left pending) '
         || case when ok then '✓' else '✗' end || E'\n';
  raise exception 'ROLLBACK_RESULT: pass=% fail=% %', pass, fail, E'\n' || out;
end
$chk$;
