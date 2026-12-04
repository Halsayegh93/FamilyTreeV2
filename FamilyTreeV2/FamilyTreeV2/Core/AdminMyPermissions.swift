import Foundation
import Combine
import Supabase

// MARK: - صلاحياتي الفعلية في لوحة الإدارة (الترحيل 20261130210000، قرار المالك ٢٠٢٦-١١-٣٠)
//
// عضو الفريق (مدير · مراقب · مشرف) يسأل السيرفر `my_admin_permissions()` عند تحميل الإدارة وسحبها للتحديث وعند رجوع
// التطبيق للواجهة، ويستعمل `effective` في كل قرار ظهور أو تعديل كان يقرأ جدول الأدوار (الأقسام، البنود، مربّعات «اليوم»،
// الفهرس والبحث، `AdminAreaGate`) عبر `authVM.adminAccess(_:)` (Core/AdminRoleMatrix.swift). المالك كما هو (كل شيء — لا يسأل).
// • آخر ردّ صالح يُحفظ على الجهاز لكل عضو (`AdminPermissionsLogic.SavedPermissions` في UserDefaults — إصلاحات المنتقد ٢):
//   يُستعمل قبل وصول الردّ وبلا اتصال. الفشل يُبقي آخر قيمة؛ وبلا ردّ ولا محفوظ: جدول الأدوار كما كان (لا وميض لما ليس له).
// • القيمة لصاحبها فقط (المعرّف والدور يطابقان المستخدم الحالي — `AdminPermissionsLogic.pick`) — تغيّر الحساب أو الدور يعيدها
//   للجدول حتى تُجلب من جديد.
// • تجربة دور في DEBUG (`-tmpAdminRole` / `-tmpRoleMatrix`): السيرفر يجيب بالحساب الحقيقي، فلا تُسأل ولا يُقرأ المحفوظ.

@MainActor
final class AdminMyPermissions: ObservableObject {
    static let shared = AdminMyPermissions()

    /// آخر ردّ صالح في هذه الجلسة
    @Published private(set) var current: AdminPermissionsLogic.Member?
    private var inFlight: Task<Void, Never>?
    private let saved = AdminPermissionsLogic.SavedPermissions(defaults: .standard)
    /// المحفوظ على الجهاز لكل معرّف — يُقرأ مرة واحدة (لا يُنشر: قراءته داخل رسم الواجهة)
    private var savedById: [String: AdminPermissionsLogic.Member?] = [:]

    private func savedValue(_ id: String) -> AdminPermissionsLogic.Member? {
        if let hit = savedById[id] { return hit }
        let value = saved.load(id)
        savedById[id] = value
        return value
    }

    private func mine(memberId: UUID?, role: FamilyMember.UserRole?) -> AdminPermissionsLogic.Member? {
        guard !DebugAdminProbe.isDryRun, let memberId, let role else { return nil }
        let id = memberId.uuidString.lowercased()
        return AdminPermissionsLogic.pick(current: current, saved: savedValue(id), memberId: id, role: role.rawValue)
    }

    /// الفعلي لهذا المستخدم — nil = لا ردّ ولا محفوظ (أو ليس له، أو تجربة دور) فيُقرأ الجدول
    func effective(memberId: UUID?, role: FamilyMember.UserRole?) -> AdminPermissionsLogic.Levels? {
        mine(memberId: memberId, role: role)?.effective
    }

    /// الرقم الرابع من استثنائي (nil = دوري)
    func attentionFourth(memberId: UUID?, role: FamilyMember.UserRole) -> String? {
        mine(memberId: memberId, role: role)?.overrides.attentionFourth
    }

    /// عند تحميل الإدارة وسحبها ورجوع التطبيق للواجهة — لعضو الفريق فقط
    func refresh(for user: FamilyMember?) async {
        guard let user, [.admin, .monitor, .supervisor].contains(user.role), !DebugAdminProbe.isDryRun else { return }
        if let inFlight { return await inFlight.value }
        let id = user.id.uuidString.lowercased()
        // قبل الردّ: المحفوظ على الجهاز (إن لم يكن في الجلسة ردّ لصاحبه)
        if current?.memberId != id, let stored = savedValue(id) { current = stored }
        let task = Task<Void, Never> { @MainActor in
            do {
                let data = try await SupabaseConfig.client.rpc("my_admin_permissions").execute().data
                if let fresh = self.saved.save(data, for: id) {
                    self.savedById[id] = fresh
                    if fresh != self.current { self.current = fresh }
                } else {
                    Log.warning("[AdminPerms] ردّ my_admin_permissions بلا effective — تبقى آخر قيمة")
                }
            } catch {
                if !ErrorHelper.isCancellation(error) {
                    Log.warning("[AdminPerms] تعذّر جلب صلاحياتي: \(error.localizedDescription) — تبقى آخر قيمة")
                }
            }
        }
        inFlight = task
        await task.value
        inFlight = nil
    }

    /// الخروج من الحساب — المحفوظ على الجهاز يبقى لصاحبه (بمعرّفه ودوره)
    func clear() {
        current = nil
        savedById = [:]
    }
}
