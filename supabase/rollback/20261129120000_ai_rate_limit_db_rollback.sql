-- تراجع 20261129120000_ai_rate_limit_db — يحذف الدالة ويعيد صلاحيات الجدول كما كانت قبل الترحيل
-- (كانت anon/authenticated تملك كل الصلاحيات والسياسة تمنعهما فعلياً). أعد نشر claude-ai v67 قبل هذا التراجع.
drop function if exists public.ai_rate_limit_hit(text, int, int);
grant all on table public.ai_rate_limits to anon, authenticated;
