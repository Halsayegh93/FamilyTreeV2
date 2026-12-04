-- التراجع عن 20261128210000_profiles_hide_phone_birth_columns — يعيد الحالة الحية كما كانت ٢٠٢٦-١١-٢٨ حرفياً:
-- relacl: anon=arwdDxtm/postgres, authenticated=arwdDxtm/postgres (SELECT على الجدول كله)،
-- وصلاحية عمود صريحة واحدة: phone_number → anon=r/postgres.
-- revoke على الجدول يسحب صلاحيات الأعمدة معه، ثم تُعاد صلاحية الجدول.
revoke select on public.profiles from authenticated, anon;
grant select on public.profiles to authenticated, anon;
grant select (phone_number) on public.profiles to anon;
