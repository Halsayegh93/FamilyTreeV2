-- تراجع 20261129170000_test_join_requests — بعد تراجع 20261129180000 إن كان مطبَّقاً.
-- ١) يحذف بيانات التجربة ويوقف مهمة التنظيف، ٢) يعكس الاستبدالات حرفياً (والواجهة members_masked)، ٣) يحذف ما أُضيف.

select private.purge_test_records(true);
select private.unschedule_test_purge();

drop trigger if exists zz_test_link_guard on public.profiles;
drop trigger if exists zz_test_link_guard on public.women_members;
drop trigger if exists zz_test_link_guard on public.external_spouses;
drop trigger if exists aa_test_request_register on public.admin_requests;
drop trigger if exists aa00_drop_test_notification on public.notifications;
drop trigger if exists aa_drop_test_delete_log on public.member_delete_log;

drop policy if exists test_records_owner_only on public.profiles;
drop policy if exists test_records_owner_only on public.women_members;
drop policy if exists test_records_owner_only on public.admin_requests;
drop policy if exists test_records_owner_only on public.notifications;
drop policy if exists test_records_owner_only on public.admin_request_steps;
drop policy if exists test_records_owner_only on public.admin_request_notes;
drop policy if exists test_records_owner_only on public.admin_request_events;
drop policy if exists test_records_owner_only on public.family_link_history;
drop policy if exists test_records_owner_only on public.daughter_son_lineage;
drop policy if exists test_records_owner_only on public.external_spouses;
drop policy if exists test_records_owner_only on public.member_admin_notes;
drop policy if exists test_records_owner_only on public.photo_change_requests;

create or replace function private._tjr_patch(p_sig regprocedure, p_from text, p_to text, p_count int default 1)
returns void language plpgsql set search_path = '' as $$
declare
  d text := pg_get_functiondef(p_sig);
  n int := (length(d) - length(replace(d, p_from, ''))) / greatest(length(p_from), 1);
begin
  if n <> p_count then
    raise exception 'rollback: % — النص المتوقع وُجد % مرة بدل %', p_sig, n, p_count;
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
  hr text := ' and coalesce(r.member_id <> all (coalesce((select public.test_ids_hidden_from_me()), ''{}''::uuid[])), true)'
          || ' and coalesce(r.requester_id <> all (coalesce((select public.test_ids_hidden_from_me()), ''{}''::uuid[])), true)';
  vd text;
  a1 text := $a$member_access_allows('tree'::text) AS tree_ok$a$;
begin
  perform private._tjr_patch('public.merge_member_into_tree(uuid,uuid)', g_merge, '');
  perform private._tjr_patch('public.adopt_tree_profile(uuid,uuid)', g_adopt, '');
  perform private._tjr_patch('public.merge_duplicate_members(uuid,uuid,boolean)', g_dup, '');
  perform private._tjr_patch('public.link_woman_account(uuid,uuid,uuid,text)', g_woman, '');

  perform private._tjr_patch('public.admin_membership_counts()', format(h, 'p.id'), '');
  perform private._tjr_patch('public.public_family_stats()', format(h, 'id'), '', 2);
  perform private._tjr_patch('public.app_usage_stats()', format(h, 'p.id'), '');
  perform private._tjr_patch('public.app_usage_members(text)', format(h, 'p.id'), '');
  perform private._tjr_patch('public.search_members_by_name(text)', format(h, 'p.id'), '');
  perform private._tjr_patch('public.find_profiles_by_phone(text)', format(h, 'p.id'), '');
  perform private._tjr_patch('public.search_men_for_lineage(text)', format(h, 'p.id'), '');
  perform private._tjr_patch('public.search_daughters_for_lineage(text)', format(h, 'w.id'), '');
  perform private._tjr_patch('public.lineage_mother_suggestions(uuid)', format(h, 'w.id'), '');
  perform private._tjr_patch('public.admin_requests_masked()', format(h, 'r.id') || hr, '');
  perform private._tjr_patch('public.admin_requests_masked_page(uuid[],text[],text[],uuid[],uuid[],integer,integer)', format(h, 'r.id') || hr, '');
  perform private._tjr_patch('public.approvals_report(timestamp with time zone,timestamp with time zone)', format(h, 'r.id'), '', 2);

  -- members_masked: يُرجع بلا عمود test_hidden ولا شرطه (pg_get_viewdef يكتبهما بلا public.)
  vd := pg_get_viewdef('public.members_masked'::regclass);
  vd := regexp_replace(vd, ',\s*test_ids_hidden_from_me\(\) AS test_hidden', '');
  vd := replace(vd, '(p.id <> ALL (me.test_hidden)) AND ', '');
  if position('test_hidden' in vd) > 0 then
    raise exception 'rollback: members_masked — لم يُزَل test_hidden';
  end if;
  execute 'create or replace view public.members_masked as ' || vd;
end;
$patch$;

drop function private._tjr_patch(regprocedure, text, text, int);

drop function if exists private.seed_test_join_requests();
drop function if exists private.purge_expired_test_records();
drop function if exists private.purge_test_records(boolean);
drop function if exists private.unschedule_test_purge();
drop function if exists private.trg_drop_test_delete_log();
drop function if exists private.trg_drop_test_notification();
drop function if exists private.trg_test_request_register();
drop function if exists private.trg_test_link_guard();
drop function if exists private.test_batch_expiry();
drop function if exists public.test_ids_hidden_from_me();
drop function if exists public.is_test_record(uuid);
drop function if exists public.test_record_ids();
drop table if exists private.test_records;
