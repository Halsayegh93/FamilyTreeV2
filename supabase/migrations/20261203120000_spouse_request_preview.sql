-- Clarify spouse request previews without changing linking or approval rules.
begin;
CREATE OR REPLACE FUNCTION public.submit_spouse_link(p_name text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  me      uuid := public.current_profile_id();
  l       public.daughter_son_lineage%rowtype;
  p       public.profiles%rowtype;
  nm      text := btrim(regexp_replace(coalesce(p_name, ''), '\s+', ' ', 'g'));
  fam     text := 'المحمدعلي';
  rel     text;
  me_name text;
  payload jsonb;
  pend    public.admin_requests%rowtype;
  pd      jsonb;
  rid     uuid;
  edited  boolean := false;
  edits   int := 0;
  max_ed  int := greatest(public.config_int('spouse_link_max_edits', 5), 1);
  last_n  timestamptz;
  notify  boolean := true;
begin
  if me is null or not public.is_approved_member() then
    raise exception 'للأعضاء المفعّلين' using errcode = '42501', hint = 'not_allowed';
  end if;
  select * into l from public.daughter_son_lineage where profile_id = me for update;
  if not found or l.completed_at is not null or l.limited_at is not null then
    raise exception 'التسجيل مكتمل' using errcode = 'P0001', hint = 'not_needed';
  end if;
  -- كتب العائلة في آخر الاسم؟ تُحذف — تُضاف «المحمدعلي» ثابتة
  nm := btrim(regexp_replace(nm, '\s+المحمد\s*علي$', ''));
  if coalesce(array_length(string_to_array(nullif(nm, ''), ' '), 1), 0) < 2 then
    raise exception 'يُرجى كتابة الاسم الثنائي على الأقل' using errcode = '22023', hint = 'name_required';
  end if;
  if length(nm) > 120 then
    raise exception 'الاسم طويل' using errcode = '22023', hint = 'name_too_long';
  end if;

  select * into p from public.profiles where id = me;
  rel := case when lower(coalesce(p.gender, '')) = 'female' then 'husband' else 'wife' end;
  me_name := btrim(regexp_replace(coalesce(nullif(btrim(p.full_name), ''), p.first_name, ''), '\s+', ' ', 'g'));
  payload := jsonb_build_object(
    'v', 1,
    'kind', 'outside_spouse',
    'relation', rel,
    'spouse_typed_name', nm,
    'spouse_family', fam,
    'spouse_name', nm || ' ' || fam,
    'member_name', me_name,
    'summary', case rel when 'wife' then 'الزوجة: ' else 'الزوج: ' end || nm || ' ' || fam);

  select * into pend from public.admin_requests r
   where r.request_type = 'lineage_request' and r.requester_id = me and r.status = 'pending'
   order by r.created_at desc limit 1
   for update;
  if found then
    begin
      pd := pend.details::jsonb;
    exception when others then
      pd := null;
    end;
    if pd is null or jsonb_typeof(pd) <> 'object' or pd->>'kind' is distinct from 'outside_spouse' then
      raise exception 'الطلب لدى الإدارة' using errcode = 'P0001', hint = 'already_pending';
    end if;
    -- ٣: حدّ التعديل لكل طلب
    edits := coalesce(case when pd->>'edits' ~ '^\d+$' then (pd->>'edits')::int end, 0);
    if edits >= max_ed then
      raise exception 'تم بلوغ الحد الأقصى لتعديل الطلب (% مرات) — يُرجى انتظار مراجعة الإدارة', max_ed
        using errcode = 'P0001', hint = 'spouse_edit_limit';
    end if;
    edits := edits + 1;
    begin
      last_n := (pd->>'notified_at')::timestamptz;
    exception when others then
      last_n := null;
    end;
    -- ٣: إشعار الإدارة مرة كل ٣٠ دقيقة على الأكثر لنفس الطلب
    notify := last_n is null or last_n <= now() - interval '30 minutes';
    payload := payload || jsonb_build_object('edits', edits,
                                             'notified_at', case when notify then now() else last_n end);
    perform set_config('app.lineage_rpc', 'on', true);
    update public.admin_requests set details = payload::text where id = pend.id;
    perform set_config('app.lineage_rpc', '', true);
    update public.join_completion_asks set answered_at = now() where request_id = pend.id and answered_at is null;
    rid := pend.id;
    edited := true;
  else
    -- ١٠: بعد بلوغ الحدّ لا إرسال جديد (>= بدل >)
    if public.config_int('daughter_sons_max_resubmits', 3) > 0
       and (select count(*) from public.admin_requests r
             where r.request_type = 'lineage_request' and r.requester_id = me and r.status = 'rejected'
               and r.created_at >= l.approved_at) >= public.config_int('daughter_sons_max_resubmits', 3) then
      raise exception 'تم بلوغ الحد الأقصى للمحاولات — يُرجى التواصل مع الإدارة' using errcode = 'P0001', hint = 'resubmit_limit';
    end if;
    payload := payload || jsonb_build_object('edits', 0, 'notified_at', now());
    perform set_config('app.lineage_rpc', 'on', true);
    insert into public.admin_requests (member_id, requester_id, request_type, status, details, new_value)
    values (me, me, 'lineage_request', 'pending', payload::text, null)
    returning id into rid;
    perform set_config('app.lineage_rpc', '', true);
  end if;

  if notify then
    insert into public.notifications (target_member_id, title, body, kind, created_by, request_id, request_type, subject_member_id)
    select s.id,
           case when edited then 'تعديل طلب ربط' else 'طلب ربط جديد' end,
           me_name || case when edited then ' عدّل ' else ' أرسل ' end
             || case rel when 'wife' then 'طلب ربط الزوجة: ' else 'طلب ربط الزوج: ' end || nm || ' ' || fam || ' · من العائلة',
           'admin', me, rid, 'lineage_request', me
      from public.profiles s
     where s.role in ('owner', 'admin', 'monitor') and s.status = 'active' and s.id <> me;
  end if;

  return rid;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.submit_daughter_family()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  me       uuid := public.current_profile_id();
  dr       public.daughter_family_drafts%rowtype;
  p        public.profiles%rowtype;
  fa       public.profiles%rowtype;
  r        public.admin_requests%rowtype;
  nid      uuid;
  birth    date;
  items    jsonb;
  pending  boolean;
  after_wd boolean;
  resubmit boolean;
  notify   boolean;
  v_edits  int;
  rid      uuid;
  nm       text;
  payload  jsonb;
  spouse_preview text;
begin
  perform private.assert_my_family_allowed();
  if me is null or not public.is_approved_member() or not public.config_bool('daughter_family_enabled', false) then
    perform private.daughter_family_fail('not_allowed');
  end if;
  -- إرسالان متزامنان يتسلسلان على صفّ المسودة
  select * into dr from public.daughter_family_drafts where profile_id = me for update;
  if not found then
    perform private.daughter_family_fail('not_allowed');
  end if;
  if dr.status = 'done' then
    perform private.daughter_family_fail('not_needed');
  end if;
  select * into p from public.profiles where id = me;
  nid := private.daughter_family_node_of(me, dr.women_node_id);
  if nid is distinct from dr.women_node_id then
    update public.daughter_family_drafts set women_node_id = nid where profile_id = me;
  end if;
  birth := coalesce(dr.birth_at_open, p.birth_date);
  items := private.daughter_family_items(me, nid, private.daughter_family_check_draft(dr.draft), birth);

  select * into r from public.admin_requests where id = dr.request_id and status = 'pending' for update;
  pending := found;
  if jsonb_array_length(items) = 0 then
    if pending then
      perform private.daughter_family_fail('bad_payload', 'items');
    end if;
    update public.daughter_family_drafts set status = 'done', decided_at = now(), updated_at = now() where profile_id = me;
    return jsonb_build_object('request_id', null, 'done', true);
  end if;
  if exists (select 1 from public.admin_requests x
              where x.request_type = 'lineage_request' and x.requester_id = me and x.status = 'pending'
                and x.id is distinct from dr.request_id) then
    perform private.daughter_family_fail('already_pending');
  end if;

  -- العدّادات في صفّ المسودة (السحب يحذف الطلب): كل إرسال بعد الأول (تعديل المعلّق أو إرسال بعد سحب) = تعديل،
  -- والإرسال بعد رفض أو سحب = إعادة إرسال
  after_wd := not pending and dr.status = 'open' and dr.submitted_at is not null;
  resubmit := not pending and (dr.status = 'rejected' or after_wd);
  v_edits := dr.edits;
  if pending or after_wd then
    if dr.edits >= public.config_int('daughter_family_max_edits', 5) then
      perform private.daughter_family_fail('daughter_family_edit_limit');
    end if;
    v_edits := dr.edits + 1;
  end if;
  if resubmit
     and (select count(*) from public.admin_requests x
           where x.request_type = 'lineage_request' and x.requester_id = me and x.status = 'rejected'
             and x.created_at >= dr.created_at and private.is_daughter_family(x.details)) + dr.withdrawals
         >= public.config_int('daughter_family_max_resubmits', 3) then
    perform private.daughter_family_fail('resubmit_limit');
  end if;
  -- إشعار الإدارة: أول إرسال، وأول إرسال بعد رفض دائماً (§٩ ملاحظة ٣)، وغيرهما كل ٣٠ دقيقة
  notify := dr.status = 'rejected' or dr.notified_at is null or dr.notified_at < now() - interval '30 minutes';

  select * into fa from public.profiles where id = (select w.parent_id from public.women_members w where w.id = nid);
  nm := coalesce(nullif(btrim(p.full_name), ''), 'عضوة');
  select 'ربط الزوج: ' || (e.value ->> 'name') || ' · ' ||
         case when e.value ->> 'source' = 'family' then 'من العائلة' else 'من خارج العائلة' end
    into spouse_preview
    from jsonb_array_elements(items) e
   where e.value ->> 'type' = 'husband' and nullif(btrim(e.value ->> 'name'), '') is not null
   limit 1;
  payload := jsonb_build_object('v', 1, 'kind', 'daughter_family', 'member_name', nm, 'node_id', nid,
               'father_id', fa.id, 'father_name', fa.full_name, 'marital', dr.draft -> 'marital',
               'age_band', case when private.daughter_family_young(birth) then 'young' else 'adult' end,
               'items', items, 'summary', coalesce(spouse_preview, 'بيانات الأسرة — استكمال التسجيل: ' || nm), 'edits', v_edits,
               'notified_at', case when notify then now() else dr.notified_at end, 'tree_changed', false);

  perform set_config('app.lineage_rpc', 'on', true);
  perform set_config('app.daughter_family_rpc', 'on', true);
  if pending then
    update public.admin_requests set details = payload::text where id = r.id;
    rid := r.id;
  else
    insert into public.admin_requests (member_id, requester_id, request_type, status, details)
    values (me, me, 'lineage_request', 'pending', payload::text)
    returning id into rid;
  end if;
  perform set_config('app.lineage_rpc', '', true);
  perform set_config('app.daughter_family_rpc', '', true);

  if pending then
    update public.join_completion_asks set answered_at = now() where request_id = rid and answered_at is null;
  end if;
  if notify then
    insert into public.notifications (target_member_id, title, body, kind, created_by, request_id, request_type, subject_member_id)
    select s.id,
           case when pending then 'تعديل بيانات الأسرة' else 'بيانات الأسرة — استكمال التسجيل' end,
           nm || ' — ' || coalesce(spouse_preview, case when pending then 'عدّلت بيانات الأسرة' else 'أرسلت بيانات الأسرة — قرار لكل اسم' end),
           'admin', me, rid, 'lineage_request', me
      from public.profiles s
     where s.role in ('owner', 'admin', 'monitor') and s.status = 'active' and s.id <> me;
  end if;
  update public.daughter_family_drafts
     set status = 'submitted', request_id = rid, submitted_at = now(), edits = v_edits, reject_reason = null,
         notified_at = case when notify then now() else notified_at end, step = 'review', updated_at = now()
   where profile_id = me;
  perform private.daughter_family_death_reports(rid);   -- 20261202140000: «إبلاغ وفاة» عن زوجها من العائلة (س٤)
  return jsonb_build_object('request_id', rid, 'done', false,
                            'edits_left', greatest(public.config_int('daughter_family_max_edits', 5) - v_edits, 0));
end;
$function$
;
commit;
