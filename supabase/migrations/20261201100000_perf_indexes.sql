-- فهارس ناقصة (٢٠٢٦-١٢-٠١)
-- ١) إشعارات العضو مرتبة بالأحدث: أكثر استعلام يطلبه الأعضاء (شاشة الإشعارات).
--    الفهرس القديم (target_member_id, is_read, created_at) يجبر القاعدة تقرأ كل إشعارات العضو ثم ترتبها؛
--    هذا يقرأ أول ٥٠ مباشرة.
create index if not exists idx_notifications_target_created
  on public.notifications (target_member_id, created_at desc);

-- ٢) مفتاح خارجي بلا فهرس (تنبيه مستشار الأداء): من عدّل صلاحية العضو.
create index if not exists idx_admin_member_permissions_updated_by
  on public.admin_member_permissions (updated_by);
