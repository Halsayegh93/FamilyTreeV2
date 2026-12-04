-- تراجع 20261202120000_daughter_family_decide — رقعتان عكسيتان بفحص البصمة، ثم حذف الجديد.
-- · decide_lineage_request يقبل الحالتين (بلا 20261202130000: 60d69dfb… ← a7d29134…، ومعه: 709ccca8… ← 0b548dea…).
-- · يرفض (ولا يغيّر شيئاً) ما دام في admin_requests طلب «بيانات أسرة» معلّق — قرّر فيه أو احذفه أولاً؛ لا رفض تلقائي.
-- · trg_family_links_protect_delete تُعاد قبل حذف الجدول (كانت تعدّ «زواج آخر»).
-- · يُحذف: دوال القرار، public.daughter_family_items (**سجلّ القرارات يضيع**) وpublic.woman_other_marriages (**«زواج آخر»
--   المسجّل يضيع** — صدّره قبل التراجع إن كان فيه صفوف). الطلبات المعلّقة تبقى بلا قرار حتى يُعاد الترحيل.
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
  for f in select * from (values
    ('public.decide_lineage_request(uuid,text,text,uuid)'::regprocedure,
     array['60d69dfb0d04fba151d72cc9d599362d', '709ccca8d790175c07bd91333486552c'],
     array['a7d291340e75b5814663cdf6bbce778f', '0b548deadccbb5d167e7c4881008c614']),
    ('public.trg_family_links_protect_delete()'::regprocedure, array['625beb6afe25dc02979257bb2240e063'], array['34e5020264d1a32dadbd958fe94c0c25'])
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
    ('public.decide_lineage_request(uuid,text,text,uuid)'::regprocedure,
     $a$using errcode = 'P0001', hint = 'use_spouse_flow';
  end if;$a$,
     $a$using errcode = 'P0001', hint = 'use_spouse_flow';
  end if;
  -- 20261202120000: «بيانات الأسرة» تُقرَّر من مربّعها (decide_daughter_family / reject_daughter_family)
  if private.is_daughter_family(r.details) then
    raise exception 'هذا طلب بيانات أسرة — يُعالج من مربّعه في «الوارد» (حدّث التطبيق)' using errcode = 'P0001', hint = 'use_family_bundle';
  end if;$a$),
    ('public.trg_family_links_protect_delete()'::regprocedure,
     $a$       and (w.parent_id = v_id or w.mother_id = v_id or w.husband_id = v_id));$a$,
     $a$       and (w.parent_id = v_id or w.mother_id = v_id or w.husband_id = v_id));

  -- «زواج آخر» (20261202120000)
  v_count := v_count + (select count(*) from public.woman_other_marriages o where o.woman_id = v_id or o.husband_id = v_id);$a$)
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

drop function if exists public.reject_daughter_family(uuid, text);
drop function if exists public.decide_daughter_family(uuid, jsonb, int, text);
drop function if exists public.daughter_family_for_admin(uuid);
drop function if exists private.daughter_family_precheck_message(text);
drop function if exists private.apply_daughter_family_item(jsonb, jsonb, text);
drop function if exists private.daughter_family_check_rank(jsonb, jsonb);
drop function if exists private.daughter_family_party_key(jsonb, jsonb);
drop function if exists private.daughter_family_request_for_decider(uuid, boolean);
drop table if exists public.woman_other_marriages;
drop table if exists public.daughter_family_items;
