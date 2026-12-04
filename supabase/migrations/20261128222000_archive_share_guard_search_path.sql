-- مطبَّق على الحي ٢٠٢٦-١١-٢٨ بعد تجربة begin…raise exception 'TRIAL' (موافقة المالك «طبق التصليحات»).
-- تنبيه الفحص الأمني function_search_path_mutable — الوحيد في المشروع. الدالة تكتب public. صراحة فالسلوك نفسه:
-- التجربة: تبديل «السماح بالحفظ والمشاركة» للمالك والمدير (ورافع الملف المدير) يعمل قبل وبعد، والعضو الرافع
-- لا يغيّر (٠ صفوف) قبل وبعد، وتعديل العنوان كما هو.
alter function public.trg_family_archive_allow_share_guard() set search_path = public;
