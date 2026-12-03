-- Owner requested temporary OTP visibility in website SMS administration only.
-- Separate private storage; never place codes in login_attempts, provider logs or overview RPCs.
do $$ declare v_name text; begin
 for v_name in select conname from pg_constraint where conrelid='private.login_code_views'::regclass and contype='c' and pg_get_constraintdef(oid) like '%phone ~%' loop
 execute format('alter table private.login_code_views drop constraint %I',v_name);
 end loop;
end $$;
alter table private.login_code_views add constraint login_code_views_mobile_check check(phone ~ '^(965[4569][0-9]{7}|9665[0-9]{8})$');
create table private.web_login_codes (
 phone text primary key check (phone ~ '^(965[4569][0-9]{7}|9665[0-9]{8})$'),
 code text not null check (code ~ '^[0-9]{6}$'),
 sent_at timestamptz not null,
 expires_at timestamptz not null
);
alter table private.web_login_codes enable row level security;
revoke all on private.web_login_codes from public, anon, authenticated, service_role;
create function public.store_web_login_code(p_phone text, p_code text) returns void
language plpgsql security definer set search_path = '' as $$
begin
 delete from private.web_login_codes where expires_at <= now();
 insert into private.web_login_codes values (p_phone,p_code,clock_timestamp(),clock_timestamp()+interval '60 seconds')
 on conflict(phone) do update set code=excluded.code,sent_at=excluded.sent_at,expires_at=excluded.expires_at;
end;
$$;
revoke all on function public.store_web_login_code(text,text) from public,anon,authenticated;
grant execute on function public.store_web_login_code(text,text) to service_role;
create function public.owner_reveal_web_login_code(p_phone text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_phone text := regexp_replace(coalesce(p_phone,''),'^(\+|00)',''); v_result jsonb;
begin
 if coalesce(public.current_user_role(),'') <> 'owner' or not exists (
  select 1 from public.profiles where id=public.current_profile_id() and role='owner' and status='active'
 ) then raise exception 'غير مصرح' using errcode='42501'; end if;
 if v_phone !~ '^(965[4569][0-9]{7}|9665[0-9]{8})$' then raise exception 'Invalid phone' using errcode='22023'; end if;
 delete from private.web_login_codes c where c.phone=v_phone and (c.expires_at <= now() or exists (
  select 1 from auth.users u where ltrim(u.phone,'+')=c.phone and u.last_sign_in_at >= c.sent_at
 ));
 select jsonb_build_object('code',c.code,'expires_at',c.expires_at,'sent_at',c.sent_at) into v_result
 from private.web_login_codes c where c.phone=v_phone;
 insert into private.login_code_views(phone,viewed_by,result)
 values(v_phone,public.current_profile_id(),case when v_result is null then 'expired' else 'shown' end);
 return coalesce(v_result,'{}'::jsonb);
end;
$$;
revoke all on function public.owner_reveal_web_login_code(text) from public,anon;
grant execute on function public.owner_reveal_web_login_code(text) to authenticated;
select cron.schedule('cleanup-web-login-codes','* * * * *',
 $job$delete from private.web_login_codes c where c.expires_at <= now() or exists (select 1 from auth.users u where ltrim(u.phone,'+')=c.phone and u.last_sign_in_at >= c.sent_at)$job$);
