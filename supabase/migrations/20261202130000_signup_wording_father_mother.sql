-- تسجيل البنت «من العائلة» — الترحيل ٤: «الأب / الأم» بدل «الوالد / الوالدة» في نصوص التسجيل على السيرفر (مواصفة
-- daughter-onboarding النسخة ٣، §٥-٢ ج و§١-١٠ م٤). نصوص فقط — لا تغيير في المنطق.
-- كل نصّ يُستبدل في دالته مرة واحدة بالضبط (العدد مفحوص)، وما استُبدل يُتخطّى، ونصّ غائب بلا بديله ← يرمي.
-- الدوال: answer_completion_ask · join_completion_field_label · submit_outside_lineage · decide_lineage_request ·
-- add_daughter_and_link_spouse. خارج النطاق (س١٢): «الوالد/الوالدة» خارج التسجيل، والتعليقات داخل الدوال.
-- يُطبَّق بعد 20261202110000 (يرقّع answer_completion_ask وjoin_completion_field_label قبله)، وقبل 20261202120000 أو بعده.
-- التجربة: supabase/tests/signup_wording_father_mother.rollback_test.sql · التراجع: supabase/rollback/20261202130000_signup_wording_father_mother_rollback.sql

do $chk$
begin
  if to_regclass('public.daughter_family_drafts') is null then
    raise exception 'طبّق 20261202110000_daughter_family_drafts أولاً';
  end if;
end
$chk$;

-- الأزواج (القديم ← الجديد) في مكان واحد: الترحيل يستبدل، والتراجع يعكس من الدالة نفسها
create or replace function private.signup_wording_pairs()
returns table(ord int, fn regprocedure, old_text text, new_text text)
language sql
stable
set search_path to ''
as $$
  select * from (values
    (1,  'public.answer_completion_ask(jsonb)'::regprocedure, $t$'يُرجى كتابة اسم الوالدة'$t$, $t$'يُرجى كتابة اسم الأم'$t$),
    (2,  'public.answer_completion_ask(jsonb)'::regprocedure, $t$': الوالدة '$t$, $t$': الأم '$t$),
    (3,  'public.answer_completion_ask(jsonb)'::regprocedure, $t$' · الوالد '$t$, $t$' · الأب '$t$),
    (4,  'public.join_completion_field_label(text)'::regprocedure, $t$'اسم الوالدة'$t$, $t$'اسم الأم'$t$),
    (5,  'public.submit_outside_lineage(text)'::regprocedure, $t$'يُرجى كتابة اسم الوالدة'$t$, $t$'يُرجى كتابة اسم الأم'$t$),
    (6,  'public.submit_outside_lineage(text)'::regprocedure,
         $t$'اسم الوالد غير مكتمل في الملف — يُرجى التواصل مع الإدارة'$t$, $t$'اسم الأب غير مكتمل في الملف — يُرجى التواصل مع الإدارة'$t$),
    (7,  'public.submit_outside_lineage(text)'::regprocedure, $t$': الوالدة '$t$, $t$': الأم '$t$),
    (8,  'public.submit_outside_lineage(text)'::regprocedure, $t$' · الوالد '$t$, $t$' · الأب '$t$),
    (9,  'public.submit_outside_lineage(text)'::regprocedure,
         $t$' أرسل اسم الوالدة — يُرجى اختيارها من بنات العائلة'$t$, $t$' أرسل اسم الأم — يُرجى اختيارها من بنات العائلة'$t$),
    (10, 'public.decide_lineage_request(uuid,text,text,uuid)'::regprocedure,
         $t$'يُرجى مراجعة اختيار الوالدة واسم الوالد في التطبيق وإرسال الطلب من جديد.'$t$,
         $t$'يُرجى مراجعة اختيار الأم واسم الأب في التطبيق وإرسال الطلب من جديد.'$t$),
    (11, 'public.decide_lineage_request(uuid,text,text,uuid)'::regprocedure,
         $t$'يُرجى فتح «استكمال التسجيل» ومراجعة اختيار الوالدة والوالد.'$t$,
         $t$'يُرجى فتح «استكمال التسجيل» ومراجعة اختيار الأم والأب.'$t$),
    (12, 'public.decide_lineage_request(uuid,text,text,uuid)'::regprocedure,
         $t$'يُرجى اختيار الوالدة من بنات العائلة قبل الموافقة'$t$, $t$'يُرجى اختيار الأم من بنات العائلة قبل الموافقة'$t$),
    (13, 'public.decide_lineage_request(uuid,text,text,uuid)'::regprocedure,
         $t$'الوالدة محدّدة في الطلب'$t$, $t$'الأم محدّدة في الطلب'$t$),
    (14, 'public.decide_lineage_request(uuid,text,text,uuid)'::regprocedure,
         $t$'تمت إضافتك إلى شجرة النساء تحت الوالدة '$t$, $t$'تمت إضافتك إلى شجرة النساء تحت الأم '$t$),
    (15, 'public.decide_lineage_request(uuid,text,text,uuid)'::regprocedure, $t$' والوالد '$t$, $t$' والأب '$t$),
    (16, 'public.add_daughter_and_link_spouse(uuid,uuid,text)'::regprocedure,
         $t$'الوالد غير موجود في شجرة العائلة'$t$, $t$'الأب غير موجود في شجرة العائلة'$t$)
  ) v(ord, fn, old_text, new_text);
$$;
revoke all on function private.signup_wording_pairs() from public, anon, authenticated;

do $mig$
declare
  f   regprocedure;
  x   record;
  src text;
  out text;
  n   int;
begin
  for f in select distinct t.fn from private.signup_wording_pairs() t loop
    src := pg_get_functiondef(f);
    out := src;
    for x in select * from private.signup_wording_pairs() t where t.fn = f order by t.ord loop
      n := (length(out) - length(replace(out, x.old_text, ''))) / length(x.old_text);
      if n = 0 and position(x.new_text in out) > 0 then
        continue;   -- مستبدل
      end if;
      if n <> 1 then
        raise exception '% «%» found % times — function changed, update this migration', f, x.old_text, n;
      end if;
      out := replace(out, x.old_text, x.new_text);
    end loop;
    if out <> src then
      execute out;
    end if;
  end loop;
end
$mig$;
