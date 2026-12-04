-- تراجع 20261202130000_signup_wording_father_mother — يعكس الأزواج نفسها (private.signup_wording_pairs) بفحص البصمة.
-- · decide_lineage_request يقبل الحالتين (مع 20261202120000: 709ccca8… ← 60d69dfb…، وبدونه: 0b548dea… ← a7d29134…).
-- · ثم تُحذف private.signup_wording_pairs.
do $rb$
declare
  f    record;
  p    record;
  src  text;
  outx text;
  n    int;
  i    int;
begin
  if to_regprocedure('private.signup_wording_pairs()') is null then
    return;   -- غير مطبَّق
  end if;
  for f in select * from (values
    ('public.answer_completion_ask(jsonb)'::regprocedure, array['15c2edbe3043d8ed2dc64e2a0fb460b7'], array['3155b4dfe334c647fbfe102fd1a63835']),
    ('public.join_completion_field_label(text)'::regprocedure, array['23b2e167da53c955035b2cb19f093245'], array['38ca3d3175fd230cbdc0769646e85167']),
    ('public.submit_outside_lineage(text)'::regprocedure, array['648da535286075df26fac458ded6b437'], array['ba56890b0a59422b11667af35ea888e6']),
    ('public.decide_lineage_request(uuid,text,text,uuid)'::regprocedure,
     array['709ccca8d790175c07bd91333486552c', '0b548deadccbb5d167e7c4881008c614'],
     array['60d69dfb0d04fba151d72cc9d599362d', 'a7d291340e75b5814663cdf6bbce778f']),
    ('public.add_daughter_and_link_spouse(uuid,uuid,text)'::regprocedure, array['bd0448b6c6be961bc87f0818145e8acc'], array['2bc5bb8409dfa94d5bf13c4da8c43be3'])
  ) t(fn, before_md5, after_md5) loop
    src := pg_get_functiondef(f.fn);
    if md5(src) = any (f.after_md5) then
      continue;
    end if;
    i := array_position(f.before_md5, md5(src));
    if i is null then
      raise exception '% changed after 20261202130000 (md5 %) — reverse by hand', f.fn, md5(src);
    end if;
    outx := src;
    for p in select * from private.signup_wording_pairs() w where w.fn = f.fn order by w.ord loop
      n := (length(outx) - length(replace(outx, p.new_text, ''))) / length(p.new_text);
      if n <> 1 then
        raise exception '% «%» found % times — reverse by hand', f.fn, p.new_text, n;
      end if;
      outx := replace(outx, p.new_text, p.old_text);
    end loop;
    execute outx;
    if md5(pg_get_functiondef(f.fn)) <> f.after_md5[i] then
      raise exception '% reverse did not give the expected text (md5 %)', f.fn, md5(pg_get_functiondef(f.fn));
    end if;
  end loop;
end
$rb$;

drop function if exists private.signup_wording_pairs();
