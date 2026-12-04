-- مطبَّق على الحي ٢٠٢٦-١١-٢٩ بعد تجربة
-- طلبات انضمام تجريبية للمالك (طلب المالك ٢٠٢٦-١١-٢٩): يجرّب «الوارد» و«ربط» على جواله بلا لمس العائلة الحقيقية.
--
-- القواعد:
--  ١) سجلات التجربة في private.test_records (ملفات، عقد شجرة النساء، طلبات) — تنتهي بعد يوم وتُحذف كلها
--     بمهمة pg_cron «purge-test-records» كل ساعة (تلغي نفسها إذا لم يبق شيء). تنظيف فوري: select private.purge_test_records(true);
--  ٢) لا يراها إلا المالك: سياسات مقيِّدة (restrictive) على profiles · women_members · admin_requests · notifications
--     وجداول الطلبات/السجل، والواجهة members_masked (تتجاوز RLS)، ودوال السيرفر التي تعرض أعضاء أو أعداداً.
--     المصفوفة public.test_ids_hidden_from_me(): فارغة للمالك، ومعرّفات التجربة لغيره (فحص سريع كـ review_account_ids).
--  ٣) لا ربط بين تجربة وحقيقي بأي طريق: حارس على روابط profiles/women_members/external_spouses (الإدراج الجديد المربوط
--     بالتجربة يصير تجربة تلقائياً)، وحارس في أول merge_member_into_tree · adopt_tree_profile · merge_duplicate_members ·
--     link_woman_account. الرسالة: «طلب تجريبي: يُربط بأعضاء التجربة فقط» (hint = test_record).
--  ٤) لا إشعار لأحد عن التجربة إلا المالك (aa00_drop_test_notification قبل كل محفّزات الإشعارات)، وأثناء البذر لا شيء.
--  ٥) البذر خارج هذا الترحيل: select private.seed_test_join_requests();
--
-- التعديل على دوال قائمة بالاستبدال الدقيق على تعريفها الحي (لا نسخ كامل) — التراجع في
-- supabase/rollback/20261129170000_test_join_requests_rollback.sql يعكس كل استبدال.

-- ─── ١) السجل ودوال الفحص ───────────────────────────────────────────
create table if not exists private.test_records (
  id         uuid primary key,
  kind       text not null,
  label      text,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '1 day'
);
alter table private.test_records enable row level security;
revoke all on private.test_records from public, anon, authenticated;

create or replace function public.test_record_ids()
returns uuid[] language sql stable security definer set search_path = '' as $$
  select coalesce(array(select t.id from private.test_records t), '{}'::uuid[]);
$$;

create or replace function public.is_test_record(p_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select p_id is not null and exists (select 1 from private.test_records t where t.id = p_id);
$$;

-- ما يُخفى عن المستخدم الحالي: لا شيء للمالك، ومعرّفات التجربة لغيره (والصيانة بلا مستخدم)
create or replace function public.test_ids_hidden_from_me()
returns uuid[] language sql stable security definer set search_path = '' as $$
  select case when not exists (select 1 from private.test_records) then '{}'::uuid[]
              when coalesce(public.current_user_role(), '') = 'owner' then '{}'::uuid[]
              else public.test_record_ids() end;
$$;

create or replace function private.test_batch_expiry()
returns timestamptz language sql stable security definer set search_path = '' as $$
  select coalesce((select max(t.expires_at) from private.test_records t), now() + interval '1 day');
$$;

revoke all on function public.test_record_ids() from public, anon;
revoke all on function public.is_test_record(uuid) from public, anon;
revoke all on function public.test_ids_hidden_from_me() from public, anon;
grant execute on function public.test_record_ids() to authenticated, service_role;
grant execute on function public.is_test_record(uuid) to authenticated, service_role;
grant execute on function public.test_ids_hidden_from_me() to authenticated, service_role;
revoke all on function private.test_batch_expiry() from public, anon, authenticated;

-- ─── ٢) حارس الروابط: تجربة ↔ تجربة فقط ─────────────────────────────
create or replace function private.trg_test_link_guard()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  n        jsonb := to_jsonb(new);
  o        jsonb := case when tg_op = 'UPDATE' then to_jsonb(old) end;
  cols     text[];
  c        text;
  v        uuid;
  self_t   boolean;
  any_test boolean := false;
  any_real boolean := false;
begin
  if not exists (select 1 from private.test_records) then
    return new;
  end if;
  cols := case tg_table_name
            when 'profiles' then array['father_id', 'mother_id', 'husband_id']
            when 'women_members' then array['parent_id', 'mother_id', 'husband_id', 'linked_user_id']
            else array['woman_id', 'husband_profile_id'] end;
  self_t := public.is_test_record((n ->> 'id')::uuid);
  foreach c in array cols loop
    v := nullif(n ->> c, '')::uuid;
    continue when v is null;
    continue when tg_op = 'UPDATE' and (o ->> c) is not distinct from (n ->> c);
    if public.is_test_record(v) then any_test := true; else any_real := true; end if;
  end loop;
  -- sons_ids (profiles): ما أُضيف فقط
  if tg_table_name = 'profiles' and jsonb_typeof(n -> 'sons_ids') = 'array' then
    for v in
      select x::uuid from jsonb_array_elements_text(n -> 'sons_ids') x
      except
      select y::uuid from jsonb_array_elements_text(case when jsonb_typeof(o -> 'sons_ids') = 'array'
                                                         then o -> 'sons_ids' else '[]'::jsonb end) y
    loop
      if public.is_test_record(v) then any_test := true; else any_real := true; end if;
    end loop;
  end if;

  if tg_table_name = 'external_spouses' then
    -- صفّ ربط: الطرفان تجربة أو الطرفان حقيقيان
    if any_test and any_real then
      raise exception 'طلب تجريبي: يُربط بأعضاء التجربة فقط' using errcode = 'P0001', hint = 'test_record';
    end if;
    return new;
  end if;

  if self_t and any_real then
    raise exception 'طلب تجريبي: يُربط بأعضاء التجربة فقط' using errcode = 'P0001', hint = 'test_record';
  end if;
  if not self_t and any_test then
    if tg_op = 'INSERT' and not any_real then
      -- سجل جديد تحت سجل تجربة (ابن، بنت، زوجة) = تجربة، يُحذف معها
      insert into private.test_records (id, kind, label, expires_at)
      values ((n ->> 'id')::uuid, tg_table_name || '_auto', 'أُضيف تحت سجل تجربة', private.test_batch_expiry())
      on conflict (id) do nothing;
    else
      raise exception 'طلب تجريبي: يُربط بأعضاء التجربة فقط' using errcode = 'P0001', hint = 'test_record';
    end if;
  end if;
  return new;
end;
$$;
revoke all on function private.trg_test_link_guard() from public, anon, authenticated;

drop trigger if exists zz_test_link_guard on public.profiles;
create trigger zz_test_link_guard before insert or update of father_id, mother_id, husband_id, sons_ids
  on public.profiles for each row execute function private.trg_test_link_guard();
drop trigger if exists zz_test_link_guard on public.women_members;
create trigger zz_test_link_guard before insert or update of parent_id, mother_id, husband_id, linked_user_id
  on public.women_members for each row execute function private.trg_test_link_guard();
drop trigger if exists zz_test_link_guard on public.external_spouses;
create trigger zz_test_link_guard before insert or update of woman_id, husband_profile_id
  on public.external_spouses for each row execute function private.trg_test_link_guard();

-- طلب عن سجل تجربة = تجربة (يُخفى ويُحذف معه)
create or replace function private.trg_test_request_register()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if exists (select 1 from private.test_records)
     and (public.is_test_record(new.member_id) or public.is_test_record(new.requester_id)) then
    insert into private.test_records (id, kind, label, expires_at)
    values (new.id, 'admin_request', new.request_type, private.test_batch_expiry())
    on conflict (id) do nothing;
  end if;
  return new;
end;
$$;
revoke all on function private.trg_test_request_register() from public, anon, authenticated;
drop trigger if exists aa_test_request_register on public.admin_requests;
create trigger aa_test_request_register before insert on public.admin_requests
  for each row execute function private.trg_test_request_register();

-- ─── ٣) الإشعارات: لا شيء عن التجربة إلا للمالك (ولا شيء أثناء البذر) ────
create or replace function private.trg_drop_test_notification()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from private.test_records) then
    return new;
  end if;
  if not exists (
    select 1 from private.test_records t
     where t.id in (new.target_member_id, new.subject_member_id, new.created_by, new.request_id)
        or (new.details is not null and strpos(lower(new.details::text), t.id::text) > 0)) then
    return new;
  end if;
  if coalesce(current_setting('family.test_seed', true), '') = 'on' then
    return null;
  end if;
  if new.target_member_id is not null
     and exists (select 1 from public.profiles p where p.id = new.target_member_id and p.role = 'owner') then
    return new;
  end if;
  return null;
end;
$$;
revoke all on function private.trg_drop_test_notification() from public, anon, authenticated;
drop trigger if exists aa00_drop_test_notification on public.notifications;
create trigger aa00_drop_test_notification before insert on public.notifications
  for each row execute function private.trg_drop_test_notification();

-- سجل الحذف («أماكن المحذوفين») لا يحفظ سجلات التجربة
create or replace function private.trg_drop_test_delete_log()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if public.is_test_record(new.member_id) then
    return null;
  end if;
  return new;
end;
$$;
revoke all on function private.trg_drop_test_delete_log() from public, anon, authenticated;
drop trigger if exists aa_drop_test_delete_log on public.member_delete_log;
create trigger aa_drop_test_delete_log before insert on public.member_delete_log
  for each row execute function private.trg_drop_test_delete_log();

-- ─── ٤) الظهور: سياسات مقيِّدة (المالك يرى كل شيء — المصفوفة فارغة له) ──
drop policy if exists test_records_owner_only on public.profiles;
create policy test_records_owner_only on public.profiles as restrictive for select to authenticated
  using (id <> all (coalesce((select public.test_ids_hidden_from_me()), '{}'::uuid[])));

drop policy if exists test_records_owner_only on public.women_members;
create policy test_records_owner_only on public.women_members as restrictive for select to authenticated
  using (id <> all (coalesce((select public.test_ids_hidden_from_me()), '{}'::uuid[])));

drop policy if exists test_records_owner_only on public.admin_requests;
create policy test_records_owner_only on public.admin_requests as restrictive for select to authenticated
  using (id <> all (coalesce((select public.test_ids_hidden_from_me()), '{}'::uuid[]))
         and coalesce(member_id <> all (coalesce((select public.test_ids_hidden_from_me()), '{}'::uuid[])), true)
         and coalesce(requester_id <> all (coalesce((select public.test_ids_hidden_from_me()), '{}'::uuid[])), true));

drop policy if exists test_records_owner_only on public.notifications;
create policy test_records_owner_only on public.notifications as restrictive for select to authenticated
  using (coalesce(target_member_id <> all (coalesce((select public.test_ids_hidden_from_me()), '{}'::uuid[])), true)
         and coalesce(subject_member_id <> all (coalesce((select public.test_ids_hidden_from_me()), '{}'::uuid[])), true)
         and coalesce(request_id <> all (coalesce((select public.test_ids_hidden_from_me()), '{}'::uuid[])), true));

drop policy if exists test_records_owner_only on public.admin_request_steps;
create policy test_records_owner_only on public.admin_request_steps as restrictive for select to authenticated
  using (coalesce(request_id <> all (coalesce((select public.test_ids_hidden_from_me()), '{}'::uuid[])), true));

drop policy if exists test_records_owner_only on public.admin_request_notes;
create policy test_records_owner_only on public.admin_request_notes as restrictive for select to authenticated
  using (coalesce(request_id <> all (coalesce((select public.test_ids_hidden_from_me()), '{}'::uuid[])), true));

drop policy if exists test_records_owner_only on public.admin_request_events;
create policy test_records_owner_only on public.admin_request_events as restrictive for select to authenticated
  using (coalesce(request_id <> all (coalesce((select public.test_ids_hidden_from_me()), '{}'::uuid[])), true)
         and coalesce(subject_id <> all (coalesce((select public.test_ids_hidden_from_me()), '{}'::uuid[])), true));

drop policy if exists test_records_owner_only on public.family_link_history;
create policy test_records_owner_only on public.family_link_history as restrictive for select to authenticated
  using (member_id <> all (coalesce((select public.test_ids_hidden_from_me()), '{}'::uuid[])));

drop policy if exists test_records_owner_only on public.daughter_son_lineage;
create policy test_records_owner_only on public.daughter_son_lineage as restrictive for select to authenticated
  using (profile_id <> all (coalesce((select public.test_ids_hidden_from_me()), '{}'::uuid[])));

drop policy if exists test_records_owner_only on public.external_spouses;
create policy test_records_owner_only on public.external_spouses as restrictive for select to authenticated
  using (coalesce(woman_id <> all (coalesce((select public.test_ids_hidden_from_me()), '{}'::uuid[])), true)
         and coalesce(husband_profile_id <> all (coalesce((select public.test_ids_hidden_from_me()), '{}'::uuid[])), true));

drop policy if exists test_records_owner_only on public.member_admin_notes;
create policy test_records_owner_only on public.member_admin_notes as restrictive for select to authenticated
  using (member_id <> all (coalesce((select public.test_ids_hidden_from_me()), '{}'::uuid[])));

drop policy if exists test_records_owner_only on public.photo_change_requests;
create policy test_records_owner_only on public.photo_change_requests as restrictive for select to authenticated
  using (member_id <> all (coalesce((select public.test_ids_hidden_from_me()), '{}'::uuid[])));

-- ─── ٥) تعديل الدوال والواجهة القائمة بالاستبدال الدقيق ──────────────
create or replace function private._tjr_patch(p_sig regprocedure, p_from text, p_to text, p_count int default 1)
returns void language plpgsql set search_path = '' as $$
declare
  d text := pg_get_functiondef(p_sig);
  n int := (length(d) - length(replace(d, p_from, ''))) / greatest(length(p_from), 1);
begin
  if n <> p_count then
    raise exception 'test_join_requests: % — النص المتوقع وُجد % مرة بدل %', p_sig, n, p_count;
  end if;
  execute replace(d, p_from, p_to);
end;
$$;

do $patch$
declare
  g_merge text := $g$
  -- طلبات تجريبية (20261129170000): التجربة تُربط بالتجربة فقط
  if public.is_test_record(p_new_member_id) is distinct from public.is_test_record(p_tree_member_id) then
    return jsonb_build_object('success', false, 'hint', 'test_record',
      'message', 'طلب تجريبي: يُربط بأعضاء التجربة فقط');
  end if;
$g$;
  g_adopt text := $g$
  -- طلبات تجريبية (20261129170000): لا نقل بين تجربة وحقيقي
  if public.is_test_record(p_auth_uid) is distinct from public.is_test_record(p_tree_id) then
    raise warning '[ADOPT] رُفض: سجل تجربة %', p_tree_id;
    return;
  end if;
$g$;
  g_dup text := $g$
  -- طلبات تجريبية (20261129170000): التجربة تُدمج بالتجربة فقط
  if public.is_test_record(p_keep) is distinct from public.is_test_record(p_remove) then
    raise exception 'طلب تجريبي: يُربط بأعضاء التجربة فقط' using errcode = 'P0001', hint = 'test_record';
  end if;
$g$;
  g_woman text := $g$
  -- طلبات تجريبية (20261129170000): التجربة تُربط بالتجربة فقط
  if public.is_test_record(p.id) is distinct from public.is_test_record(wid) then
    raise exception 'طلب تجريبي: يُربط بأعضاء التجربة فقط' using errcode = 'P0001', hint = 'test_record';
  end if;
$g$;
  h text := ' and %s <> all (coalesce((select public.test_ids_hidden_from_me()), ''{}''::uuid[]))';
  vd text;
  a1 text := $a$member_access_allows('tree'::text) AS tree_ok$a$;
  a2 text := $a$WHERE ((me.uid IS NOT NULL) AND ($a$;
begin
  -- الربط والدمج
  perform private._tjr_patch('public.merge_member_into_tree(uuid,uuid)',
    $x$  perform set_config('family.merging', 'on', true);$x$,
    g_merge || $x$  perform set_config('family.merging', 'on', true);$x$);
  perform private._tjr_patch('public.adopt_tree_profile(uuid,uuid)',
    $x$  select * into v_stub from public.profiles where id = p_auth_uid for update;$x$,
    g_adopt || $x$  select * into v_stub from public.profiles where id = p_auth_uid for update;$x$);
  perform private._tjr_patch('public.merge_duplicate_members(uuid,uuid,boolean)',
    $x$  -- ─── أين يعيش الاثنان ───$x$,
    g_dup || $x$  -- ─── أين يعيش الاثنان ───$x$);
  perform private._tjr_patch('public.link_woman_account(uuid,uuid,uuid,text)',
    $x$  -- حساب واحد لكل عقدة، وعقدة واحدة لكل حساب$x$,
    g_woman || $x$  -- حساب واحد لكل عقدة، وعقدة واحدة لكل حساب$x$);

  -- الأعداد والقوائم والبحث (المالك يرى كل شيء)
  perform private._tjr_patch('public.admin_membership_counts()',
    $x$    where p.is_deceased is not true and p.status='active'$x$,
    $x$    where p.is_deceased is not true and p.status='active'$x$ || format(h, 'p.id'));
  perform private._tjr_patch('public.public_family_stats()',
    $x$     where father_id is null and coalesce(btrim(full_name), '') <> ''$x$,
    $x$     where father_id is null and coalesce(btrim(full_name), '') <> ''$x$ || format(h, 'id'));
  perform private._tjr_patch('public.public_family_stats()',
    $x$                 where role <> 'pending' and coalesce(status, '') <> 'frozen'$x$,
    $x$                 where role <> 'pending' and coalesce(status, '') <> 'frozen'$x$ || format(h, 'id'));
  perform private._tjr_patch('public.app_usage_stats()',
    $x$    where coalesce(p.is_deceased, false) = false and p.role <> 'pending'$x$,
    $x$    where coalesce(p.is_deceased, false) = false and p.role <> 'pending'$x$ || format(h, 'p.id'));
  perform private._tjr_patch('public.app_usage_members(text)',
    $x$    where coalesce(p.is_deceased, false) = false and p.role <> 'pending'$x$,
    $x$    where coalesce(p.is_deceased, false) = false and p.role <> 'pending'$x$ || format(h, 'p.id'));
  perform private._tjr_patch('public.search_members_by_name(text)',
    $x$    where p.role not in ('pending')$x$,
    $x$    where p.role not in ('pending')$x$ || format(h, 'p.id'));
  perform private._tjr_patch('public.find_profiles_by_phone(text)',
    $x$  where length(t.last8) = 8$x$,
    $x$  where length(t.last8) = 8$x$ || format(h, 'p.id'));
  perform private._tjr_patch('public.search_men_for_lineage(text)',
    $x$           and p.id <> me$x$,
    $x$           and p.id <> me$x$ || format(h, 'p.id'));
  perform private._tjr_patch('public.search_daughters_for_lineage(text)',
    $x$           and not coalesce(w.is_web_only, false)$x$,
    $x$           and not coalesce(w.is_web_only, false)$x$ || format(h, 'w.id'));
  perform private._tjr_patch('public.lineage_mother_suggestions(uuid)',
    $x$           and not coalesce(w.is_web_only, false)$x$,
    $x$           and not coalesce(w.is_web_only, false)$x$ || format(h, 'w.id'));
  perform private._tjr_patch('public.admin_requests_masked()',
    $x$  where me.uid is not null$x$,
    $x$  where me.uid is not null$x$ || format(h, 'r.id')
      || ' and coalesce(r.member_id <> all (coalesce((select public.test_ids_hidden_from_me()), ''{}''::uuid[])), true)'
      || ' and coalesce(r.requester_id <> all (coalesce((select public.test_ids_hidden_from_me()), ''{}''::uuid[])), true)');
  perform private._tjr_patch('public.admin_requests_masked_page(uuid[],text[],text[],uuid[],uuid[],integer,integer)',
    $x$    where me.uid is not null$x$,
    $x$    where me.uid is not null$x$ || format(h, 'r.id')
      || ' and coalesce(r.member_id <> all (coalesce((select public.test_ids_hidden_from_me()), ''{}''::uuid[])), true)'
      || ' and coalesce(r.requester_id <> all (coalesce((select public.test_ids_hidden_from_me()), ''{}''::uuid[])), true)');
  perform private._tjr_patch('public.approvals_report(timestamp with time zone,timestamp with time zone)',
    $x$where r.created_at >= f and r.created_at < t and public.workflow_specialist_role(r.request_type) is not null$x$,
    $x$where r.created_at >= f and r.created_at < t and public.workflow_specialist_role(r.request_type) is not null$x$
      || format(h, 'r.id'), 2);

  -- members_masked (يملكها postgres فتتجاوز RLS): التجربة للمالك فقط
  vd := pg_get_viewdef('public.members_masked'::regclass);
  if (length(vd) - length(replace(vd, a1, ''))) / length(a1) <> 1
     or (length(vd) - length(replace(vd, a2, ''))) / length(a2) <> 1 then
    raise exception 'test_join_requests: members_masked تغيّرت — راجع الاستبدال';
  end if;
  vd := replace(vd, a1, a1 || ', public.test_ids_hidden_from_me() AS test_hidden');
  vd := replace(vd, a2, 'WHERE ((me.uid IS NOT NULL) AND (p.id <> ALL (me.test_hidden)) AND (');
  execute 'create or replace view public.members_masked as ' || vd;
end;
$patch$;

drop function private._tjr_patch(regprocedure, text, text, int);

-- ─── ٦) التنظيف (فوري أو بعد يوم) ───────────────────────────────────
create or replace function private.unschedule_test_purge()
returns void language plpgsql security definer set search_path = '' as $$
begin
  if exists (select 1 from cron.job where jobname = 'purge-test-records') then
    perform cron.unschedule('purge-test-records');
  end if;
end;
$$;

create or replace function private.purge_test_records(p_force boolean default false)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  ids uuid[];
  ts  text[];
  out jsonb := '{}'::jsonb;
  c   int;
begin
  if not exists (select 1 from private.test_records) then
    perform private.unschedule_test_purge();
    return jsonb_build_object('purged', false, 'reason', 'nothing_left');
  end if;
  if not p_force and not exists (select 1 from private.test_records t where t.expires_at <= now()) then
    return jsonb_build_object('purged', false, 'reason', 'not_expired',
                              'expires_at', (select min(t.expires_at) from private.test_records t));
  end if;

  -- طلبات أُنشئت عن سجلات التجربة ولم تُسجَّل (احتياط)
  insert into private.test_records (id, kind, label)
  select r.id, 'admin_request', 'late'
    from public.admin_requests r
   where r.member_id in (select t.id from private.test_records t)
      or r.requester_id in (select t.id from private.test_records t)
  on conflict (id) do nothing;

  ids := array(select t.id from private.test_records t);
  ts  := array(select t.id::text from private.test_records t);

  -- صيانة مقصودة: فكّ روابط التجربة فيما بينها، بلا سجل حذف ولا إشعار تعديل، وكل إشعار يُسقط
  perform set_config('family.allow_unlink', 'on', true);
  perform set_config('family.merging', 'on', true);
  perform set_config('family.test_seed', 'on', true);

  delete from public.notifications n
   where n.target_member_id = any (ids) or n.subject_member_id = any (ids) or n.created_by = any (ids)
      or n.request_id = any (ids)
      or n.details ->> 'join_request_id' = any (ts)
      or n.details -> 'subject' ->> 'id' = any (ts);
  get diagnostics c = row_count; out := out || jsonb_build_object('notifications', c);

  delete from public.admin_request_events e where e.request_id = any (ids) or e.subject_id = any (ids);
  get diagnostics c = row_count; out := out || jsonb_build_object('request_events', c);

  delete from public.admin_requests r where r.id = any (ids) or r.member_id = any (ids) or r.requester_id = any (ids);
  get diagnostics c = row_count; out := out || jsonb_build_object('admin_requests', c);

  delete from public.external_spouses s where s.woman_id = any (ids) or s.husband_profile_id = any (ids);
  delete from public.daughter_son_lineage d where d.profile_id = any (ids);

  update public.women_members w
     set parent_id = null, mother_id = null, husband_id = null, linked_user_id = null
   where w.id = any (ids)
     and (w.parent_id is not null or w.mother_id is not null or w.husband_id is not null or w.linked_user_id is not null);
  update public.profiles p
     set father_id = null, mother_id = null, husband_id = null
   where p.id = any (ids)
     and (p.father_id is not null or p.mother_id is not null or p.husband_id is not null);

  delete from public.women_members w where w.id = any (ids);
  get diagnostics c = row_count; out := out || jsonb_build_object('women_members', c);
  delete from public.profiles p where p.id = any (ids);
  get diagnostics c = row_count; out := out || jsonb_build_object('profiles', c);

  delete from public.family_link_history h
   where h.member_id = any (ids) or h.old_value = any (ids) or h.new_value = any (ids);
  delete from public.member_delete_log l where l.member_id = any (ids);
  delete from public.admin_request_events e where e.request_id = any (ids) or e.subject_id = any (ids);
  delete from public.notifications n
   where n.target_member_id = any (ids) or n.subject_member_id = any (ids) or n.created_by = any (ids)
      or n.request_id = any (ids);

  delete from private.test_records;
  perform private.unschedule_test_purge();
  return out || jsonb_build_object('purged', true);
end;
$$;

create or replace function private.purge_expired_test_records()
returns jsonb language sql security definer set search_path = '' as $$
  select private.purge_test_records(false);
$$;

revoke all on function private.unschedule_test_purge() from public, anon, authenticated;
revoke all on function private.purge_test_records(boolean) from public, anon, authenticated;
revoke all on function private.purge_expired_test_records() from public, anon, authenticated;

-- ─── ٧) البذر (يُستدعى خارج الترحيل: select private.seed_test_join_requests();) ──
create or replace function private.seed_test_join_requests()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  fam     constant text := 'المحمدعلي';
  v_owner uuid;
  v_prev  text := coalesce(current_setting('request.jwt.claims', true), '');
  -- شجرة التجربة (رجال)
  r_root uuid := gen_random_uuid();   -- تجريبي (الجذر)
  m_a    uuid := gen_random_uuid();   -- سالم تجريبي
  m_n    uuid := gen_random_uuid();   -- ناصر تجريبي
  m_b    uuid := gen_random_uuid();   -- عبدالله سالم تجريبي
  m_h    uuid := gen_random_uuid();   -- حمد سالم تجريبي
  m_k    uuid := gen_random_uuid();   -- خالد عبدالله سالم تجريبي
  m_f1   uuid := gen_random_uuid();   -- فيصل عبدالله (١)
  m_f2   uuid := gen_random_uuid();   -- فيصل عبدالله (٢)
  m_o    uuid := gen_random_uuid();   -- عمر خالد (قاصر)
  m_y    uuid := gen_random_uuid();   -- يوسف ناصر (مطابقة بالرقم)
  -- شجرة النساء (بنات)
  w_noura  uuid := gen_random_uuid(); -- نورة خالد
  w_mariam uuid := gen_random_uuid(); -- مريم سالم
  w_haya   uuid := gen_random_uuid(); -- هيا عبدالله (والدة «استكمال التسجيل»)
  -- طلبات الانضمام
  q uuid[] := array(select gen_random_uuid() from generate_series(1, 11));
  phone_y constant text := '+96550000120';
  rid uuid;
  out jsonb := '[]'::jsonb;
begin
  if exists (select 1 from private.test_records) then
    raise exception 'توجد بيانات تجربة — نظّفها أولاً: select private.purge_test_records(true);';
  end if;
  select p.id into v_owner from public.profiles p
   where p.role = 'owner' and p.status = 'active' order by p.created_at limit 1;
  if v_owner is null then
    raise exception 'لا يوجد مالك مفعّل';
  end if;

  perform set_config('family.test_seed', 'on', true);

  insert into private.test_records (id, kind, label)
  values (r_root, 'tree_man', 'تجريبي'), (m_a, 'tree_man', 'سالم'), (m_n, 'tree_man', 'ناصر'),
         (m_b, 'tree_man', 'عبدالله'), (m_h, 'tree_man', 'حمد'), (m_k, 'tree_man', 'خالد'),
         (m_f1, 'tree_man', 'فيصل ١'), (m_f2, 'tree_man', 'فيصل ٢'), (m_o, 'tree_man', 'عمر'),
         (m_y, 'tree_man', 'يوسف'),
         (w_noura, 'tree_woman', 'نورة'), (w_mariam, 'tree_woman', 'مريم'), (w_haya, 'tree_woman', 'هيا');
  insert into private.test_records (id, kind, label)
  select q[i], 'join_profile', 'طلب ' || i from generate_series(1, 11) i;

  -- ─ شجرة التجربة: جذر منفصل في آخر الترتيب (لا يصير أول جذر في شجرة المالك) ─
  insert into public.profiles (id, first_name, full_name, family_name, gender, role, status,
                               is_hidden_from_tree, sort_order, is_deceased, is_married)
  values (r_root, 'تجريبي', 'تجريبي ' || fam, fam, 'male', 'member', 'active', false, 9999, true, true);
  insert into public.women_members (id, first_name, full_name, gender, sort_order, is_deceased)
  values (r_root, 'تجريبي', 'تجريبي ' || fam, 'male', 9999, true);

  insert into public.profiles (id, first_name, full_name, family_name, father_id, gender, role, status,
                               is_hidden_from_tree, sort_order, is_deceased, is_married, birth_date, phone_number)
  values
    (m_a,  'سالم',   'سالم تجريبي ' || fam,               fam, r_root, 'male', 'member', 'active', false, 0, true,  true,  null, null),
    (m_n,  'ناصر',   'ناصر تجريبي ' || fam,               fam, r_root, 'male', 'member', 'active', false, 1, true,  true,  null, null);
  insert into public.profiles (id, first_name, full_name, family_name, father_id, gender, role, status,
                               is_hidden_from_tree, sort_order, is_deceased, is_married, birth_date, phone_number)
  values
    (m_b,  'عبدالله', 'عبدالله سالم تجريبي ' || fam,      fam, m_a, 'male', 'member', 'active', false, 0, false, true,  '1960-01-01', null),
    (m_h,  'حمد',    'حمد سالم تجريبي ' || fam,           fam, m_a, 'male', 'member', 'active', false, 1, false, false, '1970-01-01', null),
    (m_y,  'يوسف',   'يوسف ناصر تجريبي ' || fam,          fam, m_n, 'male', 'member', 'active', false, 0, false, false, '1985-01-01', phone_y);
  insert into public.profiles (id, first_name, full_name, family_name, father_id, gender, role, status,
                               is_hidden_from_tree, sort_order, is_deceased, is_married, birth_date, phone_number)
  values
    (m_k,  'خالد',   'خالد عبدالله سالم تجريبي ' || fam,  fam, m_b, 'male', 'member', 'active', false, 0, false, true,  '1988-01-01', null),
    (m_f1, 'فيصل',   'فيصل عبدالله سالم تجريبي ' || fam,  fam, m_b, 'male', 'member', 'active', false, 1, false, false, '1990-01-01', null),
    (m_f2, 'فيصل',   'فيصل عبدالله سالم تجريبي ' || fam,  fam, m_b, 'male', 'member', 'active', false, 2, false, false, '1992-01-01', null);
  insert into public.profiles (id, first_name, full_name, family_name, father_id, gender, role, status,
                               is_hidden_from_tree, sort_order, is_deceased, is_married, birth_date, phone_number)
  values
    (m_o,  'عمر',    'عمر خالد عبدالله سالم تجريبي ' || fam, fam, m_k, 'male', 'member', 'active', false, 0, false, false, '2017-01-01', null);

  insert into public.women_members (id, first_name, parent_id, gender, sort_order)
  values (w_noura, 'نورة', m_k, 'female', 10), (w_mariam, 'مريم', m_a, 'female', 10), (w_haya, 'هيا', m_b, 'female', 10);

  -- ─ طلبات الانضمام (كما يكتبها التطبيق: ملف معلّق مخفي + طلب link_request) ─
  insert into public.profiles (id, first_name, full_name, family_name, father_id, gender, role, status,
                               is_hidden_from_tree, sort_order, is_deceased, is_married, birth_date, phone_number, created_at)
  values
    (q[1],  'خالد عبدالله سالم تجريبي', 'خالد عبدالله سالم تجريبي ' || fam, fam, null, 'male',   'pending', 'pending', true, 0, false, false, '1990-05-10', '+96550000101', now() - interval '11 minutes'),
    (q[2],  'فيصل عبدالله سالم تجريبي', 'فيصل عبدالله سالم تجريبي ' || fam, fam, null, 'male',   'pending', 'pending', true, 0, false, false, '1991-02-02', '+96550000102', now() - interval '10 minutes'),
    (q[3],  'مشعل ناصر تجريبي',         'مشعل ناصر تجريبي ' || fam,         fam, m_n,  'male',   'pending', 'pending', true, 0, false, false, '1998-07-07', '+96550000103', now() - interval '9 minutes'),
    (q[4],  'نورة خالد عبدالله تجريبي', 'نورة خالد عبدالله تجريبي ' || fam, fam, null, 'female', 'pending', 'pending', true, 0, false, false, '2000-01-15', '+96550000104', now() - interval '8 minutes'),
    (q[5],  'مريم سالم تجريبي',         'مريم سالم تجريبي ' || fam,         fam, null, 'female', 'pending', 'pending', true, 0, false, false, '1999-09-09', '+96550000105', now() - interval '7 minutes'),
    (q[6],  'خالد عبدالله تجريبي',      'خالد عبدالله تجريبي الموسى',       'الموسى', null, 'male',   'pending', 'pending', true, 0, false, false, '1993-03-03', '+96550000106', now() - interval '6 minutes'),
    (q[7],  'سارة محمد تجريبي',         'سارة محمد تجريبي الرشيد',          'الرشيد', null, 'female', 'pending', 'pending', true, 0, false, false, '1996-06-06', '+96550000107', now() - interval '5 minutes'),
    (q[8],  'عمر خالد عبدالله تجريبي',  'عمر خالد عبدالله تجريبي ' || fam,  fam, null, 'male',   'pending', 'pending', true, 0, false, false, '2017-04-04', '+96550000108', now() - interval '4 minutes'),
    (q[9],  'يعقوب ناصر تجريبي',        'يعقوب ناصر تجريبي ' || fam,        fam, null, 'male',   'pending', 'pending', true, 0, false, false, '1994-04-04', phone_y,        now() - interval '3 minutes'),
    (q[10], 'سعود فهد تجريبي',          'سعود فهد تجريبي الموسى',           'الموسى', null, 'male',   'pending', 'pending', true, 0, false, false, '1992-08-08', '+96550000109', now() - interval '2 minutes'),
    (q[11], 'دانة علي تجريبي',          'دانة علي تجريبي الرشيد',           'الرشيد', null, 'female', 'pending', 'pending', true, 0, false, false, '1997-10-10', '+96550000110', now() - interval '1 minutes');

  insert into public.admin_requests (member_id, requester_id, request_type, status, details, created_at)
  values
    (q[1], q[1], 'link_request', 'pending',
     'طلب ربط — وُجدت 1 مطابقة محتملة|family_signup:1|matched_ids:' || upper(m_k::text), now() - interval '11 minutes'),
    (q[2], q[2], 'link_request', 'pending',
     'طلب ربط — وُجدت 2 مطابقة محتملة|family_signup:1|matched_ids:' || upper(m_f1::text) || ',' || upper(m_f2::text), now() - interval '10 minutes'),
    (q[3], q[3], 'link_request', 'pending',
     'طلب انضمام جديد — لا توجد مطابقات بالاسم في الشجرة|family_signup:1', now() - interval '9 minutes'),
    (q[4], q[4], 'link_request', 'pending',
     'طلب انضمام جديد — لا توجد مطابقات بالاسم في الشجرة|father_id:' || m_k::text || '|father_name:خالد عبدالله سالم تجريبي|family_signup:1',
     now() - interval '8 minutes'),
    (q[5], q[5], 'link_request', 'pending',
     'طلب انضمام جديد — لا توجد مطابقات بالاسم في الشجرة|family_signup:1', now() - interval '7 minutes'),
    (q[6], q[6], 'link_request', 'pending', 'طلب انضمام — من خارج العائلة|outside_family:1', now() - interval '6 minutes'),
    (q[7], q[7], 'link_request', 'pending', 'طلب انضمام — من خارج العائلة|outside_family:1', now() - interval '5 minutes'),
    (q[8], q[8], 'link_request', 'pending',
     'طلب ربط — وُجدت 1 مطابقة محتملة|family_signup:1|matched_ids:' || upper(m_o::text), now() - interval '4 minutes'),
    (q[9], q[9], 'link_request', 'pending',
     'طلب ربط — وُجدت 1 مطابقة محتملة|family_signup:1|matched_ids:' || upper(m_y::text), now() - interval '3 minutes'),
    (q[10], q[10], 'link_request', 'pending', 'طلب انضمام — من خارج العائلة|outside_family:1', now() - interval '2 minutes'),
    (q[11], q[11], 'link_request', 'pending', 'طلب انضمام — من خارج العائلة|outside_family:1', now() - interval '1 minutes');

  -- ─ «استكمال التسجيل»: قبول «من خارج العائلة» بيد المالك ثم إرسال صاحب الحساب — بالدوال الحقيقية ─
  perform set_config('request.jwt.claims',
    jsonb_build_object('sub', v_owner, 'role', 'authenticated')::text, true);
  perform public.approve_join_as_daughter_son(q[10]);
  perform public.approve_join_as_daughter_son(q[11]);

  perform set_config('request.jwt.claims',
    jsonb_build_object('sub', q[10], 'role', 'authenticated')::text, true);
  perform public.submit_outside_lineage('هيا عبدالله سالم تجريبي');

  perform set_config('request.jwt.claims',
    jsonb_build_object('sub', q[11], 'role', 'authenticated')::text, true);
  perform public.submit_spouse_link('حمد سالم تجريبي');

  perform set_config('request.jwt.claims', v_prev, true);

  -- ─ كل شيء ينتهي معاً بعد يوم، ومهمة التنظيف كل ساعة ─
  update private.test_records set expires_at = now() + interval '1 day';
  perform private.unschedule_test_purge();
  perform cron.schedule('purge-test-records', '17 * * * *', 'select private.purge_expired_test_records()');

  perform set_config('family.test_seed', '', true);

  return jsonb_build_object(
    'tree_men', (select count(*) from private.test_records where kind like 'tree_man%'),
    'tree_women', (select count(*) from private.test_records where kind like 'tree_woman%'),
    'join_profiles', (select count(*) from private.test_records where kind = 'join_profile'),
    'admin_requests', (select count(*) from private.test_records where kind = 'admin_request'),
    'expires_at', (select min(expires_at) from private.test_records));
end;
$$;
revoke all on function private.seed_test_join_requests() from public, anon, authenticated;
