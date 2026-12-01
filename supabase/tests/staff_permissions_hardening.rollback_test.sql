-- فحوص حماية صلاحيات الفريق (20261130220000_staff_permissions_hardening) على السيرفر الحي — ١٨ فحصاً.
-- التشغيل: الصق الملف في execute_sql. آخر سطر يرمي استثناء فيُلغى كل شيء (الاستثناءات المؤقتة للمدير التجريبي،
-- التعديلات على app_settings، الإشعارات، ختم الإخفاء). النتيجة في نص الخطأ: CHECKS …
-- المتوقع (٢٠٢٦-١٢-٠١): 1 true · 3 true/true/false · 5 و11 و18 rejected:42501 · 6 و7 rows=0 · 8 =0 · 9 edit/edit ·
-- 10 rows=1 · 12 owner_in=true · 13 ok · 14 notices_added=2 updated_by_admin=true · 15 owner_notices=0 · 16 و17 true.
-- المعرّفات: المالك 88d7b2f2، المدير التجريبي 2e4ae135 (private.test_viewers)، عضو عادي متوفى بلا أبناء ee531501.
do $t$
declare
  r text[] := '{}';
  c_owner constant text := '{"sub":"88d7b2f2-aca2-4705-952e-b863def266f8","role":"authenticated","app_metadata":{"profile_id":"88d7b2f2-aca2-4705-952e-b863def266f8"}}';
  c_admin constant text := '{"sub":"2e4ae135-7250-4e07-a62b-8059985a9337","role":"authenticated","app_metadata":{"profile_id":"2e4ae135-7250-4e07-a62b-8059985a9337"}}';
  c_member constant text := '{"sub":"ee531501-e6ef-4074-9e84-d3a9fc1f28e7","role":"authenticated","app_metadata":{"profile_id":"ee531501-e6ef-4074-9e84-d3a9fc1f28e7"}}';
  v_owner constant uuid := '88d7b2f2-aca2-4705-952e-b863def266f8';
  v_admin constant uuid := '2e4ae135-7250-4e07-a62b-8059985a9337';
  v_target constant uuid := 'ee531501-e6ef-4074-9e84-d3a9fc1f28e7';
  n int; m int; n0 int; arr uuid[]; v uuid;
begin
  r := r || ('1 cols_dropped=' || not exists(select 1 from information_schema.columns
           where table_schema = 'public' and table_name = 'profiles' and column_name in ('hidden_by', 'hidden_at')));
  r := r || ('2 stamps=' || (select count(*) from private.profile_hide_stamps));
  r := r || ('3 keys=' || private.is_protected_config_key('sms_otp_template') || '/' || private.is_protected_config_key('site_url')
           || '/' || private.is_protected_config_key('death_alert_days'));

  perform set_config('request.jwt.claims', c_owner, true);
  select count(*) into n from public.hidden_members_report();
  r := r || ('4 report_owner=' || n);

  perform set_config('request.jwt.claims', c_member, true);
  begin
    perform 1 from public.hidden_members_report();
    r := array_append(r, '5 report_member=ALLOWED(bad)');
  exception when others then r := r || ('5 report_member=rejected:' || sqlstate);
  end;

  -- المدير بلا استثناءات
  perform set_config('request.jwt.claims', c_admin, true);
  set local role authenticated;
  begin
    update public.app_settings set notifications_paused = not notifications_paused;
    get diagnostics n = row_count;
    r := r || ('6 admin_paused=ALLOWED rows=' || n);
  exception when others then r := r || ('6 admin_paused=rejected:' || sqlstate);
  end;
  begin
    update public.app_settings set sms_low_threshold = sms_low_threshold + 1;
    get diagnostics n = row_count;
    r := r || ('7 admin_sms_noperm=ALLOWED rows=' || n);
  exception when others then r := r || ('7 admin_sms_noperm=rejected:' || sqlstate);
  end;
  r := r || ('8 dev_hidden_noperm=' || coalesce(array_length(public.device_rows_hidden_from_me(), 1), 0));
  reset role;

  -- المالك يعطي المدير التجريبي «رسائل رمز الدخول» و«الأجهزة» (داخل التجربة فقط)
  perform set_config('request.jwt.claims', c_owner, true);
  begin
    perform public.set_admin_member_permission(v_admin, array['areas', 'team'], 'edit');
    perform public.set_admin_member_permission(v_admin, array['items', 'team.sms'], 'edit');
    perform public.set_admin_member_permission(v_admin, array['items', 'team.devices'], 'edit');
    r := r || ('9 grant sms=' || private.staff_level(v_admin, 'team.sms') || ' dev=' || private.staff_level(v_admin, 'team.devices'));
  exception when others then r := r || ('9 grant=ERR:' || sqlerrm);
  end;

  select count(*) into n0 from public.notifications where kind = 'staff_change';
  perform set_config('request.jwt.claims', c_admin, true);
  set local role authenticated;
  begin
    update public.app_settings set sms_low_threshold = sms_low_threshold + 1;
    get diagnostics n = row_count;
    r := r || ('10 admin_sms_withperm=ALLOWED rows=' || n);
  exception when others then r := r || ('10 admin_sms_withperm=rejected:' || sqlstate || ' ' || sqlerrm);
  end;
  begin
    update public.app_settings set sms_wait_seconds = sms_wait_seconds + 1;
    get diagnostics n = row_count;
    r := r || ('11 admin_wait_seconds=ALLOWED rows=' || n);
  exception when others then r := r || ('11 admin_wait_seconds=rejected:' || sqlstate);
  end;
  arr := public.device_rows_hidden_from_me();
  r := r || ('12 dev_hidden_withperm=' || coalesce(array_length(arr, 1), 0) || ' owner_in=' || (v_owner = any (arr)));
  begin
    perform public.sms_login_attempts(1);
    r := array_append(r, '13 sms_attempts_admin=ok');
  exception when others then r := r || ('13 sms_attempts_admin=ERR:' || sqlstate || ' ' || sqlerrm);
  end;
  reset role;
  r := r || ('14 notices_added=' || ((select count(*) from public.notifications where kind = 'staff_change') - n0)
           || ' updated_by_admin=' || ((select updated_by from public.app_settings limit 1) = v_admin));

  -- المالك يغيّر: لا إشعار، ومن غيّر = المالك
  select count(*) into n0 from public.notifications where kind = 'staff_change';
  perform set_config('request.jwt.claims', c_owner, true);
  set local role authenticated;
  update public.app_settings set sms_low_threshold = sms_low_threshold + 1;
  reset role;
  r := r || ('15 owner_notices=' || ((select count(*) from public.notifications where kind = 'staff_change') - n0)
           || ' updated_by_owner=' || ((select updated_by from public.app_settings limit 1) = v_owner));

  -- ختم الإخفاء في الجدول الخاص
  perform set_config('request.jwt.claims', c_admin, true);
  update public.profiles set is_hidden_from_tree = true where id = v_target;
  select hidden_by into v from private.profile_hide_stamps where profile_id = v_target;
  r := r || ('16 stamp_by_admin=' || coalesce((v = v_admin)::text, 'null'));
  update public.profiles set is_hidden_from_tree = false where id = v_target;
  r := r || ('17 stamp_cleared=' || not exists(select 1 from private.profile_hide_stamps where profile_id = v_target));

  -- العضو العادي لا يقرأ الجدول الخاص
  perform set_config('request.jwt.claims', c_member, true);
  set local role authenticated;
  begin
    perform 1 from private.profile_hide_stamps;
    r := array_append(r, '18 member_reads_stamps=ALLOWED(bad)');
  exception when others then r := r || ('18 member_reads_stamps=rejected:' || sqlstate);
  end;
  reset role;

  raise exception 'CHECKS % ', array_to_string(r, ' | ');
end;
$t$;
