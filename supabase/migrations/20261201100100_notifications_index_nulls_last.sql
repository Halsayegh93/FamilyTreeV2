-- تصحيح فهرس الإشعارات (٢٠٢٦-١٢-٠١)
-- التطبيقان يرتّبان `created_at desc nulls last` (supabase-swift و supabase-dart يرسلان nullslast افتراضياً)،
-- والفهرس السابق `created_at desc` (= nulls first) لا يعطي هذا الترتيب فكانت القاعدة ترتّب بنفسها.
create index if not exists idx_notifications_target_created_nl
  on public.notifications (target_member_id, created_at desc nulls last);
drop index if exists public.idx_notifications_target_created;
