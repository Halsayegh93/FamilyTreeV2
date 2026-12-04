-- «بيانات الأسرة» — الترحيل ٥ (٢٠٢٦-١٢-٠٢): قرار المالك س٤ + ملاحظتا المراجع الأخير (س١ وس١٢).
--  ١) «إبلاغ وفاة» منها: زوجها رجل من الشجرة (البند source = family، زوجاً أو «زواج آخر» — لا زوجها المسجّل ولا زوج من خارج
--     العائلة) اختارت له «متوفى» والشجرة تقول «على قيد الحياة» ← طلب deceased_report واحد في «الوارد»: member_id = هو،
--     requester_id = هي، details نصّ عربي رسمي. داخل معاملة الإرسال نفسها بعد وجود الطلب (private.daughter_family_death_reports
--     من مرساة واحدة في submit_daughter_family). لا يُضاف إن كان عنه أي بلاغ وفاة معلّق (منها أو من غيرها) — الإرسال الثاني
--     والتعديل لا يكرّران. لا يكتب is_deceased أبداً (القبول في decide_admin_request كما كان). «على قيد الحياة» والشجرة تقول
--     «متوفى» ← لا شيء (الشارة reported_deceased للإدارة كما كانت).
--     · الحارس guard_admin_request_insert يمنع deceased_report من الأعضاء — رقعة: يُقبل فقط والعلامة
--       app.daughter_family_death_rpc = on (تضعها الدالة حول إدراجها وحده ثم تفرّغها). أي deceased_report آخر من عضو مرفوض كما كان.
--     · منع التكرار وحدّ الطلبات (trg_zzzz_admin_request_flood_guard): المسار /rpc/submit_daughter_family لا يدخل «منع التكرار»؛
--       إن رُفض بلاغ بحدّ الطلبات (rate_limited) يُتخطّى بصمت — الإرسال لا يفشل، والشارة باقية، والإرسال التالي يحاول ثانية.
--     · الإشعار: مسار الموافقات المفعّل يُشعر بالمستعجل بنفسه (log_admin_request_submitted — deceased_report دائماً urgent) فلا
--       إشعار ثانٍ؛ وإلا إشعار واحد لكل (مالك، مدير، مراقب) مفعّل — ليس هي ولا هو — بنوع deceased_report وrequest_id.
--  ٢) «زواج آخر» للإدارة وحدها (س١): سياسة القراءة على public.woman_other_marriages = المالك والمدير فقط (current_user_role()).
--     كانت: كل من يرى العقدتين في women_members (حتى الزواج المخفي). الدوال (security definer) لا تتأثر.
--  ٣) «الأب / الأم» (س١٢) في نصوص بقيت على الحي: set_mother_visibility («الوالدة غير مسجّلة في الشجرة» ×٢، «للوالدة حساب…»)
--     وadd_daughter_and_link_spouse («للوالد بنت بهذا الاسم…»). «الوالد غير موجود في شجرة العائلة» (spouse_link_fixes سطر ٥٢٢)
--     استُبدل من قبل في 20261202130000 (الزوج ١٦).
--  كل الرقع في private.patch_pairs_20261202140000() (القديم ← الجديد × العدد): الترحيل يستبدل، والتراجع يعكس من الدالة نفسها.
--  المطبَّق يُتخطّى (الجديد موجود بعدده)، والقديم بغير عدده ← يرمي.
-- التجربة: supabase/tests/daughter_family_husband_death_report.rollback_test.sql
-- التراجع: supabase/rollback/20261202140000_daughter_family_husband_death_report_rollback.sql (قبل تراجع 20261202130000)

do $chk$
begin
  if to_regprocedure('public.submit_daughter_family()') is null or to_regclass('public.woman_other_marriages') is null
     or to_regprocedure('private.signup_wording_pairs()') is null then
    raise exception 'طبّق 20261202110000 و20261202120000 و20261202130000 أولاً';
  end if;
end
$chk$;

-- ═══ ١) بلاغ الوفاة من «بيانات الأسرة» ═══
create or replace function private.daughter_family_death_reports(p_request uuid)
returns int
language plpgsql
volatile
security definer
set search_path to ''
as $$
declare
  r      public.admin_requests%rowtype;
  d      jsonb;
  e      jsonb;
  man    uuid;
  her    text;
  man_nm text;
  rid    uuid;
  v_st   text;
  v_pr   text;
  v_ft   boolean;
  h      text;
  n      int := 0;
begin
  select * into r from public.admin_requests where id = p_request;
  if not found or r.request_type is distinct from 'lineage_request' or r.status is distinct from 'pending'
     or r.requester_id is null or not private.is_daughter_family(r.details) then
    return 0;
  end if;
  d := r.details::jsonb;
  her := coalesce(nullif(btrim((select p.full_name from public.profiles p where p.id = r.requester_id)), ''),
                  nullif(btrim(d ->> 'member_name'), ''), 'عضوة');
  -- بلاغاتها المعلّقة من «بيانات الأسرة» عن رجل لم يعد «متوفى» في بنودها ← تُسحب (اختارت «متوفى» بالخطأ ثم صحّحت،
  -- أو حذفت الزوج) — مراجعة المنتقد ٢٠٢٦-١٢-٠٢
  delete from public.admin_requests x
   where x.request_type = 'deceased_report' and x.requester_id = r.requester_id and x.status = 'pending'
     and x.details like 'طلب تأكيد وفاة — من «بيانات الأسرة»:%'
     and not exists (select 1
                       from jsonb_array_elements(case when jsonb_typeof(d -> 'items') = 'array' then d -> 'items' else '[]'::jsonb end) y
                      where y.value ->> 'source' = 'family' and y.value ->> 'type' in ('husband', 'other_marriage')
                        and y.value -> 'deceased' = 'true'::jsonb and private.df_uuid(y.value ->> 'man_id') = x.member_id);
  -- البنود من السيرفر (daughter_family_items): source = family لرجل شجرة ليس زوجها المسجّل؛ deceased = اختيارها أو حالة الشجرة
  for e in select x.value
             from jsonb_array_elements(case when jsonb_typeof(d -> 'items') = 'array' then d -> 'items' else '[]'::jsonb end) x
            where x.value ->> 'source' = 'family'
              and x.value ->> 'type' in ('husband', 'other_marriage')
              and x.value -> 'deceased' = 'true'::jsonb
            order by x.value ->> 'man_id' loop   -- ترتيب ثابت للأقفال (إرسالان متزامنان لا يتعارضان)
    man := private.df_uuid(e ->> 'man_id');
    continue when man is null or man = r.requester_id;
    -- بلاغان متزامنان عنه (منها ومن غيرها) لا يتكرّران
    perform pg_advisory_xact_lock(hashtextextended('deceased_report:' || man::text, 0));
    -- الشجرة تقول «على قيد الحياة» فقط
    continue when not exists (select 1 from public.profiles p where p.id = man and not coalesce(p.is_deceased, false));
    -- لها عنه بلاغ من «بيانات الأسرة» قُرِّر من قبل (رُفض) ← لا بلاغ جديد مع كل تعديل؛ تتواصل مع الإدارة
    continue when exists (select 1 from public.admin_requests x
                           where x.request_type = 'deceased_report' and x.member_id = man and x.requester_id = r.requester_id
                             and x.status <> 'pending' and x.details like 'طلب تأكيد وفاة — من «بيانات الأسرة»:%');
    -- بلاغ معلّق عنه من أي أحد ← لا تكرار
    continue when exists (select 1 from public.admin_requests x
                           where x.request_type = 'deceased_report' and x.member_id = man and x.status = 'pending');
    man_nm := coalesce(nullif(btrim((select p.full_name from public.profiles p where p.id = man)), ''),
                       nullif(btrim(e ->> 'name'), ''), '—');
    rid := null;
    perform set_config('app.daughter_family_death_rpc', 'on', true);
    begin
      insert into public.admin_requests (member_id, requester_id, request_type, status, details)
      values (man, r.requester_id, 'deceased_report', 'pending',
              'طلب تأكيد وفاة — من «بيانات الأسرة»: ' || man_nm || '، زوج ' || her)
      returning id, stage, priority, fast_track into rid, v_st, v_pr, v_ft;
    exception when others then
      get stacked diagnostics h = pg_exception_hint;
      perform set_config('app.daughter_family_death_rpc', '', true);
      if coalesce(h, '') not in ('rate_limited', 'duplicate_request') then
        raise;
      end if;
      rid := null;   -- حدّ الطلبات: يُتخطّى، والإرسال التالي يحاول ثانية
    end;
    perform set_config('app.daughter_family_death_rpc', '', true);
    continue when rid is null;
    n := n + 1;
    -- مسار الموافقات المفعّل أشعر بالمستعجل/السريع بنفسه (log_admin_request_submitted) — لا إشعار ثانٍ
    if not (v_st is not null and (coalesce(v_ft, false) or coalesce(v_pr, '') = 'urgent') and public.approvals_workflow_on()) then
      insert into public.notifications (target_member_id, title, body, kind, created_by, request_id, request_type, subject_member_id)
      select s.id, 'طلب تأكيد وفاة', her || ' تطلب تأكيد وفاة زوجها ' || man_nm || ' — من «بيانات الأسرة»',
             'deceased_report', r.requester_id, rid, 'deceased_report', man
        from public.profiles s
       where s.role in ('owner', 'admin', 'monitor') and s.status = 'active' and s.id not in (r.requester_id, man);
    end if;
  end loop;
  return n;
end;
$$;
revoke all on function private.daughter_family_death_reports(uuid) from public, anon, authenticated;

-- ═══ ٢) الرقع (القديم ← الجديد × العدد) — في مكان واحد للترحيل والتراجع والتجربة ═══
create or replace function private.patch_pairs_20261202140000()
returns table(ord int, fn regprocedure, old_text text, new_text text, times int)
language sql
stable
set search_path to ''
as $$
  select * from (values
    -- (١) الإرسال: بعد وجود الطلب وتحديث المسودة، قبل الرجوع
    (1, 'public.submit_daughter_family()'::regprocedure,
     $t$  return jsonb_build_object('request_id', rid, 'done', false,$t$,
     $t$  perform private.daughter_family_death_reports(rid);   -- 20261202140000: «إبلاغ وفاة» عن زوجها من العائلة (س٤)
  return jsonb_build_object('request_id', rid, 'done', false,$t$, 1),
    -- (٢) الحارس: قبل خروج الإدارة المبكر (فيسري على كل الأدوار)
    (2, 'public.guard_admin_request_insert()'::regprocedure,
     $t$  if caller_role in ('owner','admin','monitor','supervisor') then
    return new;
  end if;$t$,
     $t$  -- 20261202140000: «إبلاغ وفاة» من «بيانات الأسرة» (عن زوجها من العائلة، لا عن نفسها) يبنيه السيرفر كله في
  -- private.daughter_family_death_reports وحدها؛ أي deceased_report آخر من عضو ممنوع كما كان
  if new.request_type = 'deceased_report' and coalesce(current_setting('app.daughter_family_death_rpc', true), '') = 'on' then
    new.status      := 'pending';
    new.admin_reply := null;
    new.replied_at  := null;
    new.replied_by  := null;
    new.created_at  := now();
    return new;
  end if;
  if caller_role in ('owner','admin','monitor','supervisor') then
    return new;
  end if;$t$, 1),
    -- (٣) «الأب / الأم» (س١٢)
    (3, 'public.set_mother_visibility(boolean,boolean)'::regprocedure,
     $t$'الوالدة غير مسجّلة في الشجرة'$t$, $t$'الأم غير مسجّلة في الشجرة'$t$, 2),
    (4, 'public.set_mother_visibility(boolean,boolean)'::regprocedure,
     $t$'للوالدة حساب في التطبيق، والاختيار لها'$t$, $t$'للأم حساب في التطبيق، والاختيار لها'$t$, 1),
    (5, 'public.add_daughter_and_link_spouse(uuid,uuid,text)'::regprocedure,
     $t$'للوالد بنت بهذا الاسم في الشجرة — اربطها هي بدل إضافة بنت جديدة'$t$,
     $t$'للأب بنت بهذا الاسم في الشجرة — اربطها هي بدل إضافة بنت جديدة'$t$, 1)
  ) v(ord, fn, old_text, new_text, times);
$$;
revoke all on function private.patch_pairs_20261202140000() from public, anon, authenticated;

do $mig$
declare
  f     regprocedure;
  x     record;
  src   text;
  outx  text;
  n_old int;
  n_new int;
begin
  for f in select distinct t.fn from private.patch_pairs_20261202140000() t loop
    src := pg_get_functiondef(f);
    outx := src;
    for x in select * from private.patch_pairs_20261202140000() t where t.fn = f order by t.ord loop
      n_new := (length(outx) - length(replace(outx, x.new_text, ''))) / length(x.new_text);
      continue when n_new = x.times;   -- مطبَّقة
      n_old := (length(outx) - length(replace(outx, x.old_text, ''))) / length(x.old_text);
      if n_new <> 0 or n_old <> x.times then
        raise exception '% pair % found % times (expected %, new text % times) — function changed, update this migration',
          f, x.ord, n_old, x.times, n_new;
      end if;
      outx := replace(outx, x.old_text, x.new_text);
    end loop;
    if outx <> src then
      execute outx;
    end if;
  end loop;
end
$mig$;

-- ═══ ٣) «زواج آخر» للإدارة وحدها (س١) ═══
drop policy if exists woman_other_marriages_select on public.woman_other_marriages;
create policy woman_other_marriages_select on public.woman_other_marriages
  for select to authenticated
  using (public.current_user_role() in ('owner', 'admin'));
