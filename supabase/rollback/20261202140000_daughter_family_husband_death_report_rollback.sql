-- تراجع 20261202140000_daughter_family_husband_death_report — رقع عكسية بفحص البصمة (لا نسخ كاملة)، ثم حذف الجديد.
-- · البصمات من قسم PLACEHOLDERS في نتيجة supabase/tests/daughter_family_husband_death_report.rollback_test.sql — املأ كل
--   «__MD5_…__» قبل التشغيل (يرفض ولا يغيّر شيئاً ما دام فيه واحد فارغ).
-- · لكل دالة: البصمة الحالية = «بعد الترحيل» ← تُعكس الأزواج (private.patch_pairs_20261202140000) ويُفحص الناتج = «الحيّ قبله»؛
--   = «الحيّ قبله» ← مُعادة من قبل؛ غيرهما ← يرمي ولا يغيّر شيئاً (كل التراجع في معاملة واحدة).
--   الترتيب: submit_daughter_family (يزول نداء private.daughter_family_death_reports) · guard_admin_request_insert ·
--   set_mother_visibility · add_daughter_and_link_spouse (بصمته قبل الترحيل = بصمة ما بعد 20261202130000 في تراجعه، bd0448b6…).
-- · سياسة woman_other_marriages_select تعود بنصّها في 20261202120000 حرفياً (بفحص بصمة pg_get_expr بـsearch_path فارغ).
-- · يُحذف: private.daughter_family_death_reports(uuid) وprivate.patch_pairs_20261202140000().
-- · طلبات deceased_report التي أنشأتها الميزة تبقى طلبات عادية في «الوارد» (قرارها في decide_admin_request كما كان).
-- · شغّله قبل تراجع 20261202130000 (يرفض ما دامت add_daughter_and_link_spouse مرقّعة هنا) ثم 20261202120000 ثم 20261202110000.
do $rb$
declare
  -- كل بصمة هنا مرة واحدة (من قسم PLACEHOLDERS في نتيجة التجربة)
  submit_after constant text := '06b5837f37e4083ef490afba39e68d09';
  submit_live  constant text := '01d207c5d2cc67a9c0f6ec519ae7e07b';
  guard_after  constant text := '2bcbd1ebd12cee7792b675f1eccbfc3f';
  guard_live   constant text := '8236368631e73a1ffe8a8b6b8513998e';
  mvis_after   constant text := 'd8d02dbe04bac79023074e8b39a026ed';
  mvis_live    constant text := '586223c91dd0b913504569b2a71dfcf0';
  adsp_after   constant text := 'dfee788867be6152a46421f492b782fd';
  adsp_live    constant text := 'bd0448b6c6be961bc87f0818145e8acc';   -- = بعد 20261202130000 (تراجعه)؛ التجربة R2 تؤكّده
  pol_after    constant text := 'd95afb597adc1b0e05a36af6d43127f7';
  pol_live     constant text := 'f033f0db9edcd570a29058415fd9a918';
  f      record;
  x      record;
  src    text;
  outx   text;
  n      int;
  q      text;
  old_sp text := current_setting('search_path');
begin
  if to_regprocedure('private.patch_pairs_20261202140000()') is null then
    raise notice '20261202140000 not applied (or already rolled back) — nothing to do';
    return;
  end if;

  -- البصمات مملوءة؟
  if exists (select 1 from unnest(array[submit_after, submit_live, guard_after, guard_live, mvis_after, mvis_live,
                                         adsp_after, adsp_live, pol_after, pol_live]) v(m)
              where v.m !~ '^[0-9a-f]{32}$') then
    raise exception 'fill the __MD5_…__ placeholders from the test output first — nothing changed';
  end if;

  -- ═══ الدوال ═══
  for f in select * from (values
    (1, 'public.submit_daughter_family()'::regprocedure, submit_after, submit_live),
    (2, 'public.guard_admin_request_insert()'::regprocedure, guard_after, guard_live),
    (3, 'public.set_mother_visibility(boolean,boolean)'::regprocedure, mvis_after, mvis_live),
    (4, 'public.add_daughter_and_link_spouse(uuid,uuid,text)'::regprocedure, adsp_after, adsp_live)
  ) t(o, fn, after_md5, live_md5) order by t.o loop
    src := pg_get_functiondef(f.fn);
    if md5(src) = f.live_md5 then
      continue;   -- مُعادة من قبل
    end if;
    if md5(src) <> f.after_md5 then
      raise exception '% changed after 20261202140000 (md5 %) — reverse by hand', f.fn, md5(src);
    end if;
    outx := src;
    for x in select * from private.patch_pairs_20261202140000() p where p.fn = f.fn order by p.ord loop
      n := (length(outx) - length(replace(outx, x.new_text, ''))) / length(x.new_text);
      if n <> x.times then
        raise exception '% pair % found % times (expected %) — reverse by hand', f.fn, x.ord, n, x.times;
      end if;
      outx := replace(outx, x.new_text, x.old_text);
    end loop;
    execute outx;
    if md5(pg_get_functiondef(f.fn)) <> f.live_md5 then
      raise exception '% reverse did not give the live text (md5 %)', f.fn, md5(pg_get_functiondef(f.fn));
    end if;
  end loop;

  -- ═══ سياسة «زواج آخر» ═══
  if to_regclass('public.woman_other_marriages') is not null then
    perform set_config('search_path', '', true);
    select pg_catalog.pg_get_expr(p.polqual, p.polrelid) into q
      from pg_catalog.pg_policy p
     where p.polrelid = 'public.woman_other_marriages'::regclass and p.polname = 'woman_other_marriages_select';
    perform set_config('search_path', old_sp, true);
    if q is null or md5(q) not in (pol_after, pol_live) then
      raise exception 'woman_other_marriages_select changed after 20261202140000 (md5 %) — reverse by hand', md5(coalesce(q, ''));
    end if;
    if md5(q) = pol_after then
      drop policy woman_other_marriages_select on public.woman_other_marriages;
      create policy woman_other_marriages_select on public.woman_other_marriages
        for select to authenticated
        using (exists (select 1 from public.women_members w where w.id = woman_id)
               and exists (select 1 from public.women_members h where h.id = husband_id));
      perform set_config('search_path', '', true);
      select pg_catalog.pg_get_expr(p.polqual, p.polrelid) into q
        from pg_catalog.pg_policy p
       where p.polrelid = 'public.woman_other_marriages'::regclass and p.polname = 'woman_other_marriages_select';
      perform set_config('search_path', old_sp, true);
      if md5(q) <> pol_live then
        raise exception 'restored policy is not the live text (md5 %)', md5(q);
      end if;
    end if;
  end if;

  drop function if exists private.daughter_family_death_reports(uuid);
  drop function if exists private.patch_pairs_20261202140000();
end
$rb$;
