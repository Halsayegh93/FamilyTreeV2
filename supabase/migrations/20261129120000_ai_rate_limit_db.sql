-- مطبَّق على الحي 2026-11-29 بعد تجربة
-- حدّ طلبات المساعد الذكي (claude-ai) في قاعدة البيانات بدل ذاكرة الدالة (كانت تُصفَّر مع كل تشغيل بارد).
-- الجدول ai_rate_limits موجود (فارغ) بسياسة service_role فقط؛ نسحب صلاحيات anon/authenticated
-- ونضيف دالة ذرّية تحجز محاولة: true = مسموح (وتُسجَّل)، false = تجاوز الحد. للخادم فقط.

revoke all on table public.ai_rate_limits from anon, authenticated;

create or replace function public.ai_rate_limit_hit(p_user text, p_limit int default 10, p_window_seconds int default 60)
returns boolean
language plpgsql
security definer
set search_path = public, pg_temp
as $fn$
declare
  v_count int;
begin
  if p_user is null or length(p_user) = 0 or length(p_user) > 64 then
    raise exception 'invalid user' using errcode = '22023';
  end if;
  if p_limit < 1 or p_limit > 1000 or p_window_seconds < 1 or p_window_seconds > 86400 then
    raise exception 'invalid limit' using errcode = '22023';
  end if;
  -- قفل لكل مستخدم داخل المعاملة: طلبان متزامنان لا يتجاوزان الحد معاً
  perform pg_advisory_xact_lock(hashtextextended('ai_rate_limit:' || p_user, 0));
  delete from public.ai_rate_limits
   where user_id = p_user and created_at < now() - make_interval(secs => p_window_seconds);
  select count(*) into v_count from public.ai_rate_limits
   where user_id = p_user and created_at >= now() - make_interval(secs => p_window_seconds);
  if v_count >= p_limit then
    return false;
  end if;
  insert into public.ai_rate_limits(user_id) values (p_user);
  return true;
end;
$fn$;

revoke all on function public.ai_rate_limit_hit(text, int, int) from public, anon, authenticated;
grant execute on function public.ai_rate_limit_hit(text, int, int) to service_role;
