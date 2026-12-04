-- تسجيل البنت «من العائلة» — الترحيل ٣: قرار «بيانات الأسرة» من الإدارة (مواصفة daughter-onboarding النسخة ٣، §١-٤ د و§١-٧
-- و§١-٨ و§١-١٠ م٣).
--  · public.daughter_family_items — قرار كل بند ونتيجته (سجلّ دائم بلا مفتاح أجنبي إلى admin_requests).
--  · public.woman_other_marriages — «زواج آخر» (س١ بانتظار المالك — التوصية: جدول الآن، ورسمه في الشجرة بعيّنة لاحقة)، قراءة
--    بشرط ظهور العقدتين في women_members (RLS المرأة نفسها)، كتابة بالدوال فقط؛ ورقعة trg_family_links_protect_delete تعدّه.
--  · private.daughter_family_request_for_decider — التحقق المشترك: الدور، التجربة، النوع، requester = member، صفّ المسودة يشير
--    إلى الطلب نفسه (طلب زوّره أحد الإدارة لا صفّ له ← bad_payload/draft)، العقدة والأب من المسودة لا من الحمولة.
--  · الرتبة لكل بند للصفوف المكتوبة فقط، و«المقرِّر طرف» ← own_request (إلا المالك) — في القرار وفي الرفض الكامل.
--  · private.apply_daughter_family_item — كتابة البند (الأم/الزوج عبر private.apply_women_relative_request). ما دام لا زوج
--    مسجّل، أول زواج مقبول يُنفَّذ زوجاً (husband_id) والباقي «زواج آخر» (الزوج الأول قد يُرفض). حلقة في الشجرة ←
--    family_cycle (private.daughter_family_kin — من جهتي الأب والأم) في الزوج و«زواج آخر» والأبناء الموجودين، وفي الأم:
--    الأم المختارة أو أبوها، أو بنت أبيها بالاسم نفسه (تُربط بدل الإضافة)، ليست من نسلها ولا من نسل أبيها
--    (private.daughter_family_kin_up).
--  · الأقفال بترتيب الإرسال: صفّ المسودة أولاً ثم الطلب. الميلاد والعمر في daughter_family_for_admin للمالك والمدير، أو إن
--    لم يكن الميلاد مخفياً؛ وإلا age_band فقط.
--  · public.daughter_family_for_admin (فحص مسبق مرتّب يُلغى كله بـP0099؛ مع كل رمز فشل precheck_message بنصّ عربي من
--    private.daughter_family_precheck_message) · decide_daughter_family · reject_daughter_family (السبب اختياري).
--  · رقعة decide_lineage_request: «بيانات الأسرة» ← use_family_bundle.
-- التجربة: supabase/tests/daughter_family_decide.rollback_test.sql · التراجع: supabase/rollback/20261202120000_daughter_family_decide_rollback.sql

do $chk$
begin
  if to_regclass('public.daughter_family_drafts') is null or to_regprocedure('private.daughter_family_fail(text,text)') is null
     or to_regprocedure('private.daughter_family_kin(uuid)') is null
     or to_regprocedure('private.daughter_family_kin_up(uuid[])') is null then
    raise exception 'طبّق 20261202110000_daughter_family_drafts أولاً';
  end if;
end
$chk$;

-- ═══ ١) الجداول ═══
create table if not exists public.daughter_family_items (
  request_id  uuid not null,
  profile_id  uuid not null,
  item_key    text not null,
  item_type   text not null,
  decision    text not null check (decision in ('approve', 'reject')),
  result_id   uuid,
  result_body text,
  decided_by  uuid,
  decided_at  timestamptz not null default now(),
  primary key (request_id, item_key)
);
alter table public.daughter_family_items enable row level security;
revoke all on public.daughter_family_items from anon, authenticated;

create table if not exists public.woman_other_marriages (
  id             uuid primary key default gen_random_uuid(),
  woman_id       uuid not null references public.women_members(id),
  husband_id     uuid not null references public.women_members(id),
  sort_order     int not null default 1,
  spouse_shown   boolean not null default true,
  children_shown boolean not null default true,
  created_by     uuid,
  created_at     timestamptz not null default now(),
  unique (woman_id, husband_id)
);
create index if not exists woman_other_marriages_husband_idx on public.woman_other_marriages (husband_id);
alter table public.woman_other_marriages enable row level security;
revoke all on public.woman_other_marriages from anon, authenticated;
grant select on public.woman_other_marriages to authenticated;
drop policy if exists woman_other_marriages_select on public.woman_other_marriages;
create policy woman_other_marriages_select on public.woman_other_marriages
  for select to authenticated
  using (exists (select 1 from public.women_members w where w.id = woman_id)
         and exists (select 1 from public.women_members h where h.id = husband_id));

-- ═══ ٢) التحقق المشترك ═══
create or replace function private.daughter_family_request_for_decider(p_request_id uuid, p_lock boolean)
returns jsonb
language plpgsql
volatile
security definer
set search_path to ''
as $$
declare
  me      uuid := public.current_profile_id();
  my_role text := coalesce(public.current_user_role(), '');
  r       public.admin_requests%rowtype;
  dr      public.daughter_family_drafts%rowtype;
  nid     uuid;
  fa      uuid;
begin
  if my_role not in ('owner', 'admin', 'monitor') or not public.can_handle_admin_request('lineage_request') then
    perform private.daughter_family_fail('not_allowed');
  end if;
  perform private.assert_test_request_targets(p_request_id);
  -- الأقفال بترتيب submit_daughter_family نفسه: صفّ المسودة أولاً ثم الطلب (قراءة الطلب بلا قفل لمعرفة صاحبته)
  select * into r from public.admin_requests where id = p_request_id;
  if not found or r.request_type is distinct from 'lineage_request' or not private.is_daughter_family(r.details) then
    perform private.daughter_family_fail('request_not_found');
  end if;
  if r.requester_id is distinct from r.member_id then
    perform private.daughter_family_fail('bad_payload', 'requester');
  end if;
  if p_lock then
    select * into dr from public.daughter_family_drafts where profile_id = r.member_id and request_id = r.id for update;
  else
    select * into dr from public.daughter_family_drafts where profile_id = r.member_id and request_id = r.id;
  end if;
  if not found then
    perform private.daughter_family_fail('bad_payload', 'draft');
  end if;
  if p_lock then
    select * into r from public.admin_requests where id = p_request_id for update;
    -- تغيّر بين القراءة والقفل (حُذف أو تبدّلت صاحبته): لا قرار
    if not found or r.request_type is distinct from 'lineage_request' or not private.is_daughter_family(r.details)
       or r.member_id is distinct from dr.profile_id or r.requester_id is distinct from r.member_id then
      perform private.daughter_family_fail('request_changed');
    end if;
  end if;
  if my_role <> 'owner' and (r.requester_id = any (array[auth.uid(), me]) or r.member_id = any (array[auth.uid(), me])) then
    perform private.daughter_family_fail('own_request');
  end if;
  nid := private.daughter_family_node_of(r.member_id, dr.women_node_id);
  select w.parent_id into fa from public.women_members w where w.id = nid;
  if nid is null or fa is null then
    perform private.daughter_family_fail('bad_payload', 'node');
  end if;
  return jsonb_build_object('request_id', r.id, 'member_id', r.member_id, 'node_id', nid, 'father_id', fa,
                            'status', r.status, 'details', r.details::jsonb, 'role', my_role, 'me', me,
                            'birth', coalesce(dr.birth_at_open, (select p.birth_date from public.profiles p where p.id = r.member_id)),
                            'draft_edits', dr.edits);
end;
$$;

-- «المقرِّر طرف»: الزوج/الرجل في أي زواج، أو أحد الأبناء الموجودين، أو أبوها — إلا المالك (يرجع مفتاح البند أو null)
create or replace function private.daughter_family_party_key(p_ctx jsonb, p_items jsonb)
returns text
language sql
stable
security definer
set search_path to ''
as $$
  select case
    when p_ctx ->> 'role' = 'owner' then null
    when (p_ctx ->> 'me')::uuid = (p_ctx ->> 'father_id')::uuid then 'father'
    else (select e.value ->> 'key'
            from jsonb_array_elements(coalesce(p_items, '[]'::jsonb)) with ordinality e(value, o)
           where private.df_uuid(e.value ->> 'man_id') = (p_ctx ->> 'me')::uuid
              or exists (select 1 from jsonb_array_elements_text(coalesce(e.value -> 'ids', '[]'::jsonb)) i
                          where private.df_uuid(i) = (p_ctx ->> 'me')::uuid)
           order by e.o limit 1)
  end;
$$;

-- الرتبة للصفوف التي تُكتب فعلاً (§١-٤ د): ٣ ← المالك وحده، ١–٢ ← المالك والمدير
create or replace function private.daughter_family_check_rank(p_ctx jsonb, p_item jsonb)
returns void
language plpgsql
stable
security definer
set search_path to ''
as $$
declare
  self uuid[] := array[(p_ctx ->> 'member_id')::uuid];
  t    text := p_item ->> 'type';
  rk   int := 0;
  x    text;
begin
  if t = 'mother' and p_item ->> 'source' = 'father_wife' then
    rk := private.women_node_rank((p_ctx ->> 'node_id')::uuid, self);                 -- عقدتها هي ← ٠
  elsif t = 'mother' then
    rk := private.admin_request_target_rank((p_ctx ->> 'father_id')::uuid, self);     -- زوجة للأب
  elsif t in ('husband', 'other_marriage', 'child_new') then
    rk := private.admin_request_target_rank(private.df_uuid(p_item ->> 'man_id'), self);
  elsif t = 'children_existing' then
    for x in select jsonb_array_elements_text(coalesce(p_item -> 'ids', '[]'::jsonb)) loop
      rk := greatest(rk, private.women_node_rank(private.df_uuid(x), self));
    end loop;
  end if;
  if (rk = 3 and p_ctx ->> 'role' <> 'owner') or (rk in (1, 2) and p_ctx ->> 'role' not in ('owner', 'admin')) then
    perform private.daughter_family_fail('protected_target', p_item ->> 'key');
  end if;
end;
$$;

-- ═══ ٣) تنفيذ البند (§١-٧) — بهوية المقرِّر (family_link_history)، و«من أضافه» لصاحبة الطلب ═══
create or replace function private.apply_daughter_family_item(p_ctx jsonb, p_item jsonb, p_role text)
returns jsonb
language plpgsql
volatile
security definer
set search_path to ''
as $$
declare
  t      text := p_item ->> 'type';
  src    text := p_item ->> 'source';
  k      text := p_item ->> 'key';
  member uuid := (p_ctx ->> 'member_id')::uuid;
  nid    uuid := (p_ctx ->> 'node_id')::uuid;
  node   public.women_members%rowtype;
  w      public.women_members%rowtype;
  h      public.women_members%rowtype;
  man    uuid;
  x      uuid;
  cid    uuid;
  mom    uuid;
  nm     text;
  par    text;
  dead   boolean := coalesce((p_item ->> 'deceased')::boolean, false);
  res    jsonb;
  n      int := 0;
  kin    uuid[];
begin
  select * into node from public.women_members where id = nid for update;
  if not found or node.parent_id is null then
    perform private.daughter_family_fail('bad_payload', 'node');
  end if;
  kin := private.daughter_family_kin(nid);
  -- ما دام لا زوج مسجّل، أول زواج مقبول يُنفَّذ زوجاً (husband_id) والباقي «زواج آخر» — الزوج الأول في الطلب قد يُرفض
  if t = 'other_marriage' and node.husband_id is null then
    t := 'husband';
  end if;
  man := coalesce(private.df_uuid(p_item ->> 'man_id'), private.df_uuid(p_ctx -> 'men' ->> (p_item ->> 'marriage')));
  -- التجربة تُربط بالتجربة فقط
  foreach x in array array_remove(array[private.df_uuid(p_item ->> 'woman_id'), private.df_uuid(p_item ->> 'father_id'), man]
                                  || coalesce((select array_agg(private.df_uuid(i))
                                                 from jsonb_array_elements_text(coalesce(p_item -> 'ids', '[]'::jsonb)) i), '{}'),
                                  null) loop
    if public.is_test_record(x) is distinct from public.is_test_record(member) then
      perform private.daughter_family_fail('test_record', k);
    end if;
  end loop;

  if t = 'mother' then
    if src = 'father_wife' then
      select * into w from public.women_members where id = private.df_uuid(p_item ->> 'woman_id') for update;
      if not found or lower(coalesce(w.gender, '')) <> 'female'
         or not (w.husband_id = node.parent_id
                 or exists (select 1 from public.women_members s where s.parent_id = node.parent_id and s.mother_id = w.id)) then
        perform private.daughter_family_fail('not_father_wife', k);
      end if;
      if node.mother_id is not null and node.mother_id <> w.id then
        perform private.daughter_family_fail('women_has_mother', k);
      end if;
      if node.mother_id is null then
        -- حلقة: الأم المختارة ليست من نسلها ولا من نسل أبيها (قد تتغيّر الشجرة بعد الإرسال)
        if nid = any (private.daughter_family_kin_up(array[w.id])) then
          perform private.daughter_family_fail('family_cycle', k);
        end if;
        update public.women_members set mother_id = w.id where id = nid;
      end if;
      return jsonb_build_object('id', w.id, 'body', 'تم تحديد «' || coalesce(nullif(btrim(w.full_name), ''), w.first_name, '')
                                || '» أمّاً لـ«' || coalesce(node.first_name, '') || '»');
    end if;
    if src = 'family_new' then
      -- حلقة: أبو الأم ليس من نسلها (مثل ابنها المسجّل) ولا من نسل أبيها
      if nid = any (private.daughter_family_kin_up(array[private.df_uuid(p_item ->> 'father_id')])) then
        perform private.daughter_family_fail('family_cycle', k);
      end if;
      -- حلقة: بنت أبيها بالاسم الأول نفسه تُربط بدل الإضافة — ليست من نسلها (مثل بنتها) ولا من نسل أبيها (قد تتغيّر الشجرة
      -- بعد الإرسال)
      if exists (select 1 from public.women_members c
                  where c.parent_id = private.df_uuid(p_item ->> 'father_id') and lower(coalesce(c.gender, '')) = 'female'
                    and public.child_name_key(split_part(btrim(c.first_name), ' ', 1))
                        = public.child_name_key(split_part(private.df_tidy(p_item ->> 'first_name'), ' ', 1))
                    and nid = any (private.daughter_family_kin_up(array[c.id]))) then
        perform private.daughter_family_fail('family_cycle', k);
      end if;
      perform private.ensure_men_mirror_node(private.df_uuid(p_item ->> 'father_id'));
    end if;
    perform set_config('family.women_requester', member::text, true);
    return private.apply_women_relative_request(jsonb_build_object('kind', 'mother', 'source', src, 'nodeId', nid,
             'fatherId', p_item ->> 'father_id',
             'name', case when src = 'family_new' then p_item ->> 'first_name' else p_item ->> 'name' end,
             'deceased', dead), p_role);
  end if;

  if t = 'husband' then
    perform set_config('family.women_requester', member::text, true);
    if src = 'family' then
      if man = any (kin) then
        perform private.daughter_family_fail('family_cycle', k);
      end if;
      if not private.is_tree_man(man) then
        perform private.daughter_family_fail('not_family_man', k);
      end if;
      perform private.ensure_men_mirror_node(man);
      res := private.apply_women_relative_request(jsonb_build_object('kind', 'husband', 'source', 'existing',
               'nodeId', nid, 'manId', man), p_role);
      update public.women_members set spouse_shown = coalesce((p_item ->> 'visible')::boolean, true) where id = nid;
    else
      res := private.apply_women_relative_request(jsonb_build_object('kind', 'husband', 'source', 'outside',
               'nodeId', nid, 'name', p_item ->> 'name', 'deceased', dead), p_role);
      update public.women_members
         set spouse_shown = coalesce((p_item ->> 'visible')::boolean, true),
             children_shown = coalesce((p_item ->> 'children_visible')::boolean, true)
       where id = nid;
    end if;
    return coalesce(res, '{}'::jsonb) || jsonb_build_object('type', 'husband', 'label', 'الزوج: '
             || coalesce(case when src = 'family' then (select p.full_name from public.profiles p where p.id = man) end,
                         p_item ->> 'name', ''));
  end if;

  if t = 'other_marriage' then
    if src = 'family' then
      if man = any (kin) then
        perform private.daughter_family_fail('family_cycle', k);
      end if;
      if not private.is_tree_man(man) then
        perform private.daughter_family_fail('not_family_man', k);
      end if;
      perform private.ensure_men_mirror_node(man);
      select * into h from public.women_members where id = man;
      if man = node.parent_id or h.mother_id = nid or h.parent_id = node.parent_id then
        perform private.daughter_family_fail('not_family_man', k);
      end if;
    else
      perform private.df_assert_three(p_item ->> 'name', k);
      insert into public.women_members (id, first_name, full_name, gender, parent_id, is_married, is_deceased,
                                        is_outside_family, sort_order)
      values (gen_random_uuid(), split_part(p_item ->> 'name', ' ', 1), p_item ->> 'name', 'male', null, true, dead, true, 0)
      returning * into h;
      man := h.id;
    end if;
    if man = node.husband_id
       or exists (select 1 from public.woman_other_marriages o where o.woman_id = nid and o.husband_id = man) then
      perform private.daughter_family_fail('bad_payload', k);
    end if;
    insert into public.woman_other_marriages (woman_id, husband_id, sort_order, spouse_shown, children_shown, created_by)
    values (nid, man, coalesce((select max(o.sort_order) + 1 from public.woman_other_marriages o where o.woman_id = nid), 1),
            coalesce((p_item ->> 'visible')::boolean, true), coalesce((p_item ->> 'children_visible')::boolean, true),
            public.current_profile_id());
    return jsonb_build_object('id', man, 'body', 'تمت إضافة «' || coalesce(nullif(btrim(h.full_name), ''), h.first_name, '')
                              || '» زواجاً آخر لـ«' || coalesce(node.first_name, '') || '»',
                              'type', 'other_marriage',
                              'label', 'زواج آخر: ' || coalesce(nullif(btrim(h.full_name), ''), h.first_name, ''));
  end if;

  -- حلقة: لا هي ولا أحد آبائها ولا إخوتها (ولا إخوة آبائها) ابناً لها
  if t = 'children_existing'
     and exists (select 1 from jsonb_array_elements_text(coalesce(p_item -> 'ids', '[]'::jsonb)) i where private.df_uuid(i) = any (kin)) then
    perform private.daughter_family_fail('family_cycle', k);
  end if;

  -- الأبناء: أبوهم زوجها (الزوج المسجّل أو زواج آخر) وإلا dependency
  if man is null or not (man = node.husband_id
                         or exists (select 1 from public.woman_other_marriages o where o.woman_id = nid and o.husband_id = man)) then
    perform private.daughter_family_fail('dependency', k);
  end if;

  if t = 'children_existing' then
    for x in select private.df_uuid(i) from jsonb_array_elements_text(coalesce(p_item -> 'ids', '[]'::jsonb)) i loop
      if exists (select 1 from public.profiles p where p.id = x) then
        if (select p.father_id from public.profiles p where p.id = x) is distinct from man then
          perform private.daughter_family_fail('bad_payload', k);
        end if;
        perform private.ensure_men_mirror_node(x);
      elsif (select c.parent_id from public.women_members c where c.id = x) is distinct from man then
        perform private.daughter_family_fail('bad_payload', k);
      end if;
      select c.mother_id into mom from public.women_members c where c.id = x for update;
      if mom is not null and mom <> nid then
        perform private.daughter_family_fail('child_has_mother', k);
      end if;
      if mom is null then
        update public.women_members set mother_id = nid where id = x;
        n := n + 1;
      end if;
    end loop;
    return jsonb_build_object('id', null, 'body', 'تم ربط ' || n || ' من الأبناء بأمّهم «' || coalesce(node.first_name, '') || '»');
  end if;

  if t = 'child_new' then
    nm := private.df_tidy(p_item ->> 'first_name');
    if nm = '' then
      perform private.daughter_family_fail('name_required', k);
    end if;
    if private.df_child_name_taken(man, nm) then
      perform private.daughter_family_fail('child_duplicate', k);
    end if;
    if exists (select 1 from public.profiles p where p.id = man) then
      select p.full_name into par from public.profiles p where p.id = man;
      if p_item ->> 'gender' = 'male' then
        -- فرع الإدارة في add_family_child
        cid := gen_random_uuid();
        insert into public.profiles (id, first_name, full_name, father_id, gender, status, role, is_deceased, birth_date,
                                     sort_order, is_phone_verified, is_hr_member)
        values (cid, nm, btrim(nm || ' ' || coalesce(par, '')), man, 'male', 'active', 'member', dead,
                (p_item ->> 'birth')::date,
                coalesce((select max(c.sort_order) + 1 from public.profiles c where c.father_id = man), 0), false, false);
        perform private.ensure_men_mirror_node(cid);
        update public.women_members set mother_id = nid where id = cid;
      else
        perform private.ensure_men_mirror_node(man);
        insert into public.women_members (first_name, full_name, parent_id, mother_id, gender, birth_date, is_deceased, sort_order)
        values (nm, btrim(nm || ' ' || coalesce(par, '')), man, nid, 'female', (p_item ->> 'birth')::date, dead,
                coalesce((select max(c.sort_order) + 1 from public.women_members c where c.parent_id = man), 0))
        returning id into cid;
      end if;
    else
      -- زوج من خارج العائلة (women_family_add_child_direct)
      select * into h from public.women_members where id = man;
      insert into public.women_members (first_name, full_name, parent_id, mother_id, gender, birth_date, is_deceased, sort_order)
      values (nm, btrim(nm || ' ' || coalesce(nullif(btrim(h.full_name), ''), h.first_name, '')), man, nid,
              case when p_item ->> 'gender' = 'female' then 'female' else 'male' end, (p_item ->> 'birth')::date, dead,
              coalesce((select max(c.sort_order) + 1 from public.women_members c where c.parent_id = man), 0))
      returning id into cid;
    end if;
    return jsonb_build_object('id', cid, 'body', 'تمت إضافة «' || nm || '» '
                              || case when p_item ->> 'gender' = 'female' then 'بنتاً' else 'ابناً' end
                              || ' لـ«' || coalesce(split_part(btrim(coalesce(par, h.full_name, '')), ' ', 1), '') || '»');
  end if;

  perform private.daughter_family_fail('bad_payload', k);
  return null;
end;
$$;

revoke all on function private.daughter_family_request_for_decider(uuid, boolean) from public, anon, authenticated;
revoke all on function private.daughter_family_party_key(jsonb, jsonb) from public, anon, authenticated;
revoke all on function private.daughter_family_check_rank(jsonb, jsonb) from public, anon, authenticated;
revoke all on function private.apply_daughter_family_item(jsonb, jsonb, text) from public, anon, authenticated;

-- ═══ ٤) للإدارة ═══
-- نصّ رسمي واضح لرمز الفحص المسبق (يُعرض للإدارة مع الرمز)؛ ok ← null
create or replace function private.daughter_family_precheck_message(p_code text)
returns text
language sql
immutable
set search_path to ''
as $$
  select case
    when p_code is null or p_code = 'ok' then null
    when p_code in ('family_cycle', 'women_circular')
      then 'لا يصحّ هذا البند: الاسم المختار منها أو من آبائها أو أمهاتها أو من أبنائهم (حلقة في الشجرة).'
    when p_code in ('not_family_man', 'women_not_family_man') then 'الاسم المختار ليس من رجال شجرة العائلة.'
    when p_code = 'test_record' then 'طلب تجريبي: يُنفَّذ على سجلات التجربة فقط.'
    when p_code = 'own_request' then 'هذا الطلب يخصّك، والقرار فيه لغيرك من الإدارة.'
    when p_code = 'protected_target'
      then 'هذا البند يخصّ المالك أو أحد الإدارة أو صاحب حساب دخول، والقرار فيه للمالك أو المدير.'
    when p_code = 'depends_failed' then 'يتبع الزواج، والزواج لم يجتز الفحص.'
    when p_code = 'dependency' then 'يتبع قرار الزوج.'
    when p_code = 'not_father_wife' then 'ليست من زوجات الأب في الشجرة.'
    when p_code = 'women_has_mother' then 'لها أم مسجّلة في الشجرة.'
    when p_code = 'women_has_husband' then 'لها زوج مسجّل في الشجرة.'
    when p_code = 'child_has_mother' then 'أمّه مسجّلة في الشجرة.'
    when p_code = 'child_duplicate' then 'الاسم مسجّل تحت الأب نفسه.'
    when p_code = 'women_ambiguous' then 'تحت الأب نفسه أكثر من اسم مطابق، فيُحدَّد الاسم من الشجرة.'
    when p_code = 'women_needs_father' then 'لا أب مسجّل لها في الشجرة.'
    when p_code in ('women_person_not_found', 'women_father_not_found', 'women_node_not_found', 'bad_target')
      then 'الاسم المختار غير موجود في الشجرة.'
    when p_code in ('women_wrong_gender', 'women_not_daughter') then 'الاسم المختار لا يناسب هذا البند في الشجرة.'
    when p_code = 'name_required' then 'الاسم ناقص.'
    when p_code = 'name_too_long' then 'الاسم طويل.'
    when p_code = 'name_needs_three_parts' then 'الاسم يحتاج ثلاثة أجزاء على الأقل.'
    when p_code in ('feature_off', 'other_marriages_off') then 'هذا الخيار مطفأ من الإعدادات.'
    when p_code = 'not_allowed' then 'غير متاح لحسابك.'
    when p_code = 'bad_payload' then 'البيانات لا تطابق الشجرة الحالية.'
    else 'تعذّر التحقق من هذا البند.' end;
$$;
revoke all on function private.daughter_family_precheck_message(text) from public, anon, authenticated;

create or replace function public.daughter_family_for_admin(p_request_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path to ''
as $$
declare
  ctx    jsonb := private.daughter_family_request_for_decider(p_request_id, false);
  d      jsonb := ctx -> 'details';
  items  jsonb := coalesce(ctx -> 'details' -> 'items', '[]'::jsonb);
  party  text := private.daughter_family_party_key(ctx, coalesce(ctx -> 'details' -> 'items', '[]'::jsonb));
  res    jsonb := '{}'::jsonb;
  men    jsonb := '{}'::jsonb;
  failed text[] := '{}';
  it     jsonb;
  k      text;
  out    jsonb;
  h      text;
  member uuid := (ctx ->> 'member_id')::uuid;
  -- الميلاد والعمر للمالك والمدير، أو إن لم يكن مخفياً؛ وإلا age_band وحده
  show_b boolean := ctx ->> 'role' in ('owner', 'admin')
                    or not coalesce((select p.is_birth_date_hidden from public.profiles p where p.id = (ctx ->> 'member_id')::uuid), false);
begin
  -- فحص مسبق واحد مرتّب: كل البنود كأنها مقبولة، كل بند في نقطة حفظ؛ ثم يُلغى كل شيء (P0099)
  begin
    perform set_config('family.request_requester', member::text, true);
    for it in select e.value from jsonb_array_elements(items) with ordinality e(value, o) order by e.o loop
      k := it ->> 'key';
      if (it ->> 'marriage') = any (failed) then
        res := res || jsonb_build_object(k, 'depends_failed');
        failed := failed || k;
        continue;
      end if;
      if party is not null then
        res := res || jsonb_build_object(k, 'own_request');
        continue;
      end if;
      begin
        perform private.daughter_family_check_rank(ctx, it);
        out := private.apply_daughter_family_item(ctx || jsonb_build_object('men', men), it, ctx ->> 'role');
        if it ->> 'type' in ('husband', 'other_marriage') then
          men := men || jsonb_build_object(k, out ->> 'id');
        end if;
        res := res || jsonb_build_object(k, 'ok');
      exception when others then
        get stacked diagnostics h = pg_exception_hint;
        res := res || jsonb_build_object(k, coalesce(nullif(h, ''), 'error'));
        failed := failed || k;
      end;
    end loop;
    raise exception 'precheck' using errcode = 'P0099';
  exception when sqlstate 'P0099' then
    null;
  end;

  return jsonb_build_object(
    'request_id', p_request_id,
    'status', ctx ->> 'status',
    'member', (select jsonb_build_object('id', p.id, 'full_name', p.full_name, 'first_name', p.first_name,
                                         'birth_date', case when show_b then (ctx ->> 'birth')::date end,
                                         'age', case when show_b then public.age_years((ctx ->> 'birth')::date) end,
                                         'node_id', ctx ->> 'node_id')
                 from public.profiles p where p.id = member),
    'father', (select jsonb_build_object('id', p.id, 'full_name', p.full_name)
                 from public.profiles p where p.id = (ctx ->> 'father_id')::uuid),
    'marital', d -> 'marital', 'age_band', d -> 'age_band', 'edits', d -> 'edits',
    'tree_changed', coalesce(d -> 'tree_changed', 'false'::jsonb), 'summary', d -> 'summary',
    'party', party,
    'ask', (select jsonb_build_object('fields', to_jsonb(a.fields), 'note', a.note, 'asked_at', a.asked_at)
              from public.join_completion_asks a
             where a.request_id = p_request_id and a.answered_at is null
             order by a.asked_at desc limit 1),
    'items', (select coalesce(jsonb_agg(e.value || jsonb_build_object(
                'precheck', res -> (e.value ->> 'key'),
                'precheck_message', private.daughter_family_precheck_message(res ->> (e.value ->> 'key')),
                'current_name', coalesce(
                   (select w.full_name from public.women_members w
                     where w.id = coalesce(private.df_uuid(e.value ->> 'woman_id'), private.df_uuid(e.value ->> 'man_id'))),
                   (select p.full_name from public.profiles p where p.id = private.df_uuid(e.value ->> 'father_id'))),
                'current_children', (select jsonb_agg(jsonb_build_object('id', i, 'name',
                                        coalesce((select p.full_name from public.profiles p where p.id = private.df_uuid(i)),
                                                 (select w.full_name from public.women_members w where w.id = private.df_uuid(i)))))
                                       from jsonb_array_elements_text(coalesce(e.value -> 'ids', '[]'::jsonb)) i))
                order by e.o), '[]'::jsonb)
                from jsonb_array_elements(items) with ordinality e(value, o)));
end;
$$;

create or replace function public.decide_daughter_family(p_request_id uuid, p_decisions jsonb, p_edits int, p_note text default null)
returns jsonb
language plpgsql
volatile
security definer
set search_path to ''
as $$
declare
  ctx     jsonb;
  items   jsonb;
  it      jsonb;
  k       text;
  v       text;
  party   text;
  any_ok  boolean := false;
  note    text := nullif(private.df_tidy(p_note), '');
  men     jsonb := '{}'::jsonb;
  res     jsonb := '{}'::jsonb;
  out     jsonb;
  ok_l    text[] := '{}';
  no_l    text[] := '{}';
  member  uuid;
  rid     uuid;
  me      uuid := public.current_profile_id();
  h       text;
  m       text;
  st      text;
begin
  ctx := private.daughter_family_request_for_decider(p_request_id, true);
  if ctx ->> 'status' <> 'pending' then
    perform private.daughter_family_fail('already_handled');
  end if;
  items := coalesce(ctx -> 'details' -> 'items', '[]'::jsonb);
  member := (ctx ->> 'member_id')::uuid;
  rid := (ctx ->> 'request_id')::uuid;
  if p_edits is distinct from (ctx -> 'details' ->> 'edits')::int then
    perform private.daughter_family_fail('request_changed');
  end if;
  if jsonb_typeof(p_decisions) is distinct from 'object' then
    perform private.daughter_family_fail('bad_payload', 'decisions');
  end if;
  for it in select e.value from jsonb_array_elements(items) e loop
    v := p_decisions ->> (it ->> 'key');
    if v is null then
      perform private.daughter_family_fail('decisions_incomplete', it ->> 'key');
    end if;
    if v not in ('approve', 'reject') then
      perform private.daughter_family_fail('bad_payload', it ->> 'key');
    end if;
    any_ok := any_ok or v = 'approve';
  end loop;
  if exists (select 1 from jsonb_object_keys(p_decisions) x
              where not exists (select 1 from jsonb_array_elements(items) i where i.value ->> 'key' = x)) then
    perform private.daughter_family_fail('bad_payload', 'decisions');
  end if;
  -- بند أبناء مقبول وزواجه (إن كان له بند) مرفوض
  for it in select e.value from jsonb_array_elements(items) e
             where e.value ->> 'marriage' is not null and p_decisions ->> (e.value ->> 'key') = 'approve'
               and p_decisions ->> (e.value ->> 'marriage') = 'reject' loop
    perform private.daughter_family_fail('dependency', it ->> 'key');
  end loop;
  if char_length(coalesce(note, '')) > 200 then
    perform private.daughter_family_fail('note_too_long');
  end if;
  perform private.spouse_workflow_guard(case when any_ok then 'approve' else 'reject' end);
  party := private.daughter_family_party_key(ctx, items);
  if party is not null then
    perform private.daughter_family_fail('own_request', party);
  end if;
  for it in select e.value from jsonb_array_elements(items) e where p_decisions ->> (e.value ->> 'key') = 'approve' loop
    perform private.daughter_family_check_rank(ctx, it);
  end loop;

  -- التنفيذ بالترتيب في المعاملة نفسها؛ أي خطأ يُلغي الكل ويُرمى بمفتاح البند
  perform set_config('family.request_requester', member::text, true);
  for it in select e.value from jsonb_array_elements(items) with ordinality e(value, o) order by e.o loop
    k := it ->> 'key';
    v := p_decisions ->> k;
    out := null;
    if v = 'approve' then
      begin
        out := private.apply_daughter_family_item(ctx || jsonb_build_object('men', men), it, ctx ->> 'role');
      exception when others then
        get stacked diagnostics h = pg_exception_hint, m = message_text, st = returned_sqlstate;
        raise exception '%', m using errcode = st, hint = coalesce(nullif(h, ''), 'error'), detail = k;
      end;
      if it ->> 'type' in ('husband', 'other_marriage') then
        men := men || jsonb_build_object(k, out ->> 'id');
      end if;
      ok_l := ok_l || coalesce(out ->> 'label', it ->> 'label', k);
    else
      no_l := no_l || coalesce(it ->> 'label', k);
    end if;
    -- النوع المنفَّذ (زواج آخر قد يُنفَّذ زوجاً)
    insert into public.daughter_family_items (request_id, profile_id, item_key, item_type, decision, result_id, result_body, decided_by)
    values (rid, member, k, coalesce(out ->> 'type', it ->> 'type'), v, private.df_uuid(out ->> 'id'), out ->> 'body', me);
    res := res || jsonb_build_object(k, jsonb_build_object('decision', v, 'type', coalesce(out ->> 'type', it ->> 'type'),
                                                           'id', out ->> 'id', 'body', out ->> 'body'));
  end loop;
  perform set_config('family.request_requester', '', true);
  perform set_config('family.women_requester', '', true);

  perform set_config('app.daughter_family_rpc', 'on', true);
  update public.admin_requests
     set status = case when any_ok then 'approved' else 'rejected' end, replied_by = me, replied_at = now(), admin_reply = note
   where id = rid;
  perform set_config('app.daughter_family_rpc', '', true);
  update public.daughter_family_drafts
     set status = case when any_ok then 'done' else 'rejected' end,
         reject_reason = case when any_ok then null else note end,
         decided_at = now(), edits = 0, updated_at = now()
   where profile_id = member;
  insert into public.notifications (target_member_id, title, body, kind, created_by, request_id, request_type)
  values (member,
          case when any_ok then 'تم اعتماد بيانات الأسرة' else 'لم تُعتمد بيانات الأسرة' end,
          case when any_ok
               then 'اعتمدت الإدارة: ' || coalesce(nullif(array_to_string(ok_l, '، '), ''), '—')
                    || coalesce(E'\nلم يُعتمد: ' || nullif(array_to_string(no_l, '، '), ''), '')
                    || coalesce(E'\nالسبب: ' || note, '')
               else 'يُرجى مراجعة البيانات وإرسالها من جديد.' || coalesce(E'\nالسبب: ' || note, '') end,
          case when any_ok then 'admin' else 'request_rejected' end, me, rid, 'lineage_request');
  return jsonb_build_object('ok', true, 'request_id', rid, 'status', case when any_ok then 'approved' else 'rejected' end,
                            'results', res);
end;
$$;

create or replace function public.reject_daughter_family(p_request_id uuid, p_reason text default null)
returns jsonb
language plpgsql
volatile
security definer
set search_path to ''
as $$
declare
  ctx    jsonb := private.daughter_family_request_for_decider(p_request_id, true);
  reason text := nullif(private.df_tidy(p_reason), '');
  member uuid := (ctx ->> 'member_id')::uuid;
  me     uuid := public.current_profile_id();
  party  text;
begin
  if ctx ->> 'status' <> 'pending' then
    perform private.daughter_family_fail('already_handled');
  end if;
  perform private.spouse_workflow_guard('reject');
  if char_length(coalesce(reason, '')) > 200 then
    perform private.daughter_family_fail('note_too_long');
  end if;
  -- «المقرِّر طرف» كما في decide_daughter_family: لا يرفض الطلب كله (ويُنقص محاولاتها) — قبل أي كتابة
  party := private.daughter_family_party_key(ctx, coalesce(ctx -> 'details' -> 'items', '[]'::jsonb));
  if party is not null then
    perform private.daughter_family_fail('own_request', party);
  end if;
  insert into public.daughter_family_items (request_id, profile_id, item_key, item_type, decision, decided_by)
  select p_request_id, member, e.value ->> 'key', e.value ->> 'type', 'reject', me
    from jsonb_array_elements(coalesce(ctx -> 'details' -> 'items', '[]'::jsonb)) e
  on conflict (request_id, item_key) do nothing;
  perform set_config('app.daughter_family_rpc', 'on', true);
  update public.admin_requests set status = 'rejected', admin_reply = reason, replied_by = me, replied_at = now()
   where id = p_request_id;
  perform set_config('app.daughter_family_rpc', '', true);
  update public.daughter_family_drafts
     set status = 'rejected', reject_reason = reason, decided_at = now(), edits = 0, updated_at = now()
   where profile_id = member;
  insert into public.notifications (target_member_id, title, body, kind, created_by, request_id, request_type)
  values (member, 'لم تُعتمد بيانات الأسرة',
          'يُرجى مراجعة البيانات وإرسالها من جديد.' || coalesce(E'\nالسبب: ' || reason, ''),
          'request_rejected', me, p_request_id, 'lineage_request');
  return jsonb_build_object('ok', true, 'request_id', p_request_id, 'status', 'rejected');
end;
$$;

revoke all on function public.daughter_family_for_admin(uuid) from public, anon;
revoke all on function public.decide_daughter_family(uuid, jsonb, int, text) from public, anon;
revoke all on function public.reject_daughter_family(uuid, text) from public, anon;
grant execute on function public.daughter_family_for_admin(uuid) to authenticated;
grant execute on function public.decide_daughter_family(uuid, jsonb, int, text) to authenticated;
grant execute on function public.reject_daughter_family(uuid, text) to authenticated;

-- ═══ ٥) الرقع بمراسٍ ═══
do $mig$
declare
  x   record;
  src text;
  n   int;
begin
  for x in select * from (values
    -- «بيانات الأسرة» لا تُقرَّر من دالة النسب
    ('public.decide_lineage_request(uuid,text,text,uuid)'::regprocedure,
     $a$using errcode = 'P0001', hint = 'use_spouse_flow';
  end if;$a$,
     $a$using errcode = 'P0001', hint = 'use_spouse_flow';
  end if;
  -- 20261202120000: «بيانات الأسرة» تُقرَّر من مربّعها (decide_daughter_family / reject_daughter_family)
  if private.is_daughter_family(r.details) then
    raise exception 'هذا طلب بيانات أسرة — يُعالج من مربّعه في «الوارد» (حدّث التطبيق)' using errcode = 'P0001', hint = 'use_family_bundle';
  end if;$a$),
    -- «زواج آخر» يُعدّ في حماية روابط العائلة (رسالة عربية بدل خطأ المفتاح الأجنبي)
    ('public.trg_family_links_protect_delete()'::regprocedure,
     $a$       and (w.parent_id = v_id or w.mother_id = v_id or w.husband_id = v_id));$a$,
     $a$       and (w.parent_id = v_id or w.mother_id = v_id or w.husband_id = v_id));

  -- «زواج آخر» (20261202120000)
  v_count := v_count + (select count(*) from public.woman_other_marriages o where o.woman_id = v_id or o.husband_id = v_id);$a$)
  ) t(fn, anchor, patch) loop
    src := pg_get_functiondef(x.fn);
    continue when position(x.patch in src) > 0;   -- مطبَّقة
    n := (length(src) - length(replace(src, x.anchor, ''))) / length(x.anchor);
    if n <> 1 then
      raise exception '% anchor found % times — function changed, update this migration', x.fn, n;
    end if;
    execute replace(src, x.anchor, x.patch);
  end loop;
end
$mig$;
