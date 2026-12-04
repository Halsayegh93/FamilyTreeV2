-- تجربة 20261202130000_signup_wording_father_mother على الحي داخل دفعة تُلغى بالكامل.
-- التشغيل: نصوص 20261202100000 و20261202110000 و20261202120000 و20261202130000 ثم هذا الملف في دفعة واحدة؛ آخر سطر يرمي TEST_RESULT.
-- يفحص: كل نصّ قديم غاب وجديده ظهر مرة واحدة، ولا «الوالد/الوالدة» داخل نصوص الدوال الخمس (خارج التعليقات)، والإعادة
-- (تطبيق الترحيل مرة ثانية) لا تغيّر شيئاً. التراجع يُجرَّب في tests/daughter_onboarding.rollback_check.sql.

do $test$
declare
  x    record;
  src  text;
  body text;
  pass int := 0;
  fail int := 0;
  out  text := '';
  ok   boolean;
  n_o  int;
  n_n  int;
  md   text := '';
  m3_anchor constant text := $a$using errcode = 'P0001', hint = 'use_spouse_flow';
  end if;$a$;
  m3_patch constant text := $a$using errcode = 'P0001', hint = 'use_spouse_flow';
  end if;
  -- 20261202120000: «بيانات الأسرة» تُقرَّر من مربّعها (decide_daughter_family / reject_daughter_family)
  if private.is_daughter_family(r.details) then
    raise exception 'هذا طلب بيانات أسرة — يُعالج من مربّعه في «الوارد» (حدّث التطبيق)' using errcode = 'P0001', hint = 'use_family_bundle';
  end if;$a$;
begin
  -- W1) كل زوج: القديم صفر، والجديد مرة واحدة على الأقل
  for x in select * from private.signup_wording_pairs() order by ord loop
    src := pg_get_functiondef(x.fn);
    n_o := (length(src) - length(replace(src, x.old_text, ''))) / length(x.old_text);
    n_n := (length(src) - length(replace(src, x.new_text, ''))) / length(x.new_text);
    ok := n_o = 0 and n_n >= 1;
    if ok then pass := pass + 1; else fail := fail + 1; end if;
    out := out || 'W1.' || x.ord || ' ' || x.fn || ' ' || case when ok then '✓' else '✗(old=' || n_o || ' new=' || n_n || ')' end || E'\n';
  end loop;

  -- W2) لا «الوالد» داخل أي نصّ (literal) في الدوال الخمس
  for x in select distinct fn from private.signup_wording_pairs() loop
    src := pg_get_functiondef(x.fn);
    body := substr(src, position('$function$' in src));
    select count(*) into n_o from regexp_matches(body, '''([^'']*)''', 'g') m where m[1] like '%الوالد%';
    ok := n_o = 0;
    if ok then pass := pass + 1; else fail := fail + 1; end if;
    out := out || 'W2 ' || x.fn || ' no «الوالد» in literals ' || case when ok then '✓' else '✗(' || n_o || ')' end || E'\n';
  end loop;

  -- W3) السلوك: التسمية الحيّة
  ok := public.join_completion_field_label('mother_name') = 'اسم الأم';
  if ok then pass := pass + 1; else fail := fail + 1; end if;
  out := out || 'W3 join_completion_field_label(mother_name) = اسم الأم ' || case when ok then '✓' else '✗' end || E'\n';

  -- W4) الإعادة لا تغيّر شيئاً (كل الأزواج «مستبدل»)
  ok := true;
  for x in select * from private.signup_wording_pairs() order by ord loop
    src := pg_get_functiondef(x.fn);
    ok := ok and position(x.old_text in src) = 0 and position(x.new_text in src) > 0;
  end loop;
  if ok then pass := pass + 1; else fail := fail + 1; end if;
  out := out || 'W4 re-run is a no-op (every pair already replaced) ' || case when ok then '✓' else '✗' end || E'\n';

  -- البصمات للتراجع
  for x in select distinct fn from private.signup_wording_pairs() order by 1 loop
    md := md || x.fn || '=' || md5(pg_get_functiondef(x.fn)) || E'\n';
  end loop;
  src := pg_get_functiondef('public.decide_lineage_request(uuid,text,text,uuid)'::regprocedure);
  md := md || 'decide_lineage_request alt ('
        || case when position(m3_patch in src) > 0 then 'without 20261202120000' else 'with 20261202120000' end || ')='
        || md5(case when position(m3_patch in src) > 0 then replace(src, m3_patch, m3_anchor) else replace(src, m3_anchor, m3_patch) end);

  raise exception 'TEST_RESULT: pass=% fail=% %', pass, fail, E'\n' || out || 'MD5' || E'\n' || md;
end
$test$;
