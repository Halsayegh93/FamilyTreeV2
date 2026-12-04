import Foundation

// MARK: - MembersCopyGuard — نسخة الأعضاء المحفوظة ودور المشاهد (٢٠٢٦-١٢-٠١)
// `members_masked` يُظهر الأرقام والمواليد والصور المخفية للمالك والمدير وحدهما. النسخة المحفوظة على الجهاز تحمل دور
// المشاهد يوم جُلبت (`CacheManager.save(…, viewerRole:)`)، فنسخة حُفظت بدور غير الدور الحالي (خُفّض مدير إلى عضو) تُحذف
// ولا تُعرض — وبلا اتصال تبقى النسخة معروضة ما دام الهاتف بلا اتصال، فلا تُعرض أصلاً بلا دور. وإن عُرف الدور بعد عرضها
// (ردّ فحص الملف من الخادم) ولم يطابق: تسقط من الذاكرة والقرص وتُجلب القائمة من جديد. نسخة الأندرويد:
// `lib/core/data/members_cache.dart`. وبعد عرض النسخة: فشل جلب الخادم يُعاد تلقائياً بمهلة متزايدة ٥ث، ١٥ث، ٦٠ث، ثم كل
// ٥ دقائق — حتى تصل قائمة الخادم أو تتغيّر الجلسة.
// منطق خالص (Foundation فقط)، يستعمله `MemberViewModel`. فحص بلا محاكي:
//   xcrun swiftc -o /tmp/members-copy-role FamilyTreeV2/FamilyTreeV2/Core/CacheManager.swift \
//     FamilyTreeV2/FamilyTreeV2/Core/MembersCopyGuard.swift tests/members-copy-role/main.swift && /tmp/members-copy-role

nonisolated struct MembersCopyGuard: Equatable {
    /// مهل إعادة الجلب بعد فشلٍ والنسخة المحفوظة ظاهرة — الأخيرة تتكرّر
    static let retryDelays: [TimeInterval] = [5, 15, 60, 300]

    /// الدور الذي جُلبت به القائمة الظاهرة (من النسخة المحفوظة أو من آخر جلب كامل)
    private(set) var listRole: String?
    /// القائمة الظاهرة هي النسخة المحفوظة (لم تصل قائمة الخادم بعد في هذه الجلسة)
    private(set) var fromSavedCopy = false
    /// آخر دور للمشاهد أكّده الخادم في هذه الجلسة
    private(set) var serverRole: String?
    private(set) var retryAttempt = 0

    init() {}

    enum CopyDecision: Equatable {
        case show
        /// تُحذف من القرص ولا تُعرض
        case discard
    }

    /// قُرئت النسخة المحفوظة بدورها: بلا دور (نسخة قديمة) أو بدور غير الدور الذي أكّده الخادم → تُحذف.
    /// قبل أن يُعرف الدور تُعرض (هي آخر ما قاله الخادم لهذا الحساب).
    mutating func savedCopyLoaded(role: String?) -> CopyDecision {
        guard let role = Self.clean(role) else { return .discard }
        if let serverRole, serverRole != role { return .discard }
        listRole = role
        fromSavedCopy = true
        retryAttempt = 0
        return .show
    }

    enum RoleChange: Equatable {
        case none
        /// القائمة الظاهرة هي النسخة المحفوظة بدور آخر: تسقط من الذاكرة والقرص، ثم جلب من جديد
        case dropSavedCopy
        /// القائمة الظاهرة جُلبت بالدور السابق: النسخة على القرص تُحذف ولا حفظ حتى تصل قائمة الدور الجديد
        case refetch
    }

    /// عرف الخادم دور المشاهد (فحص الملف، صفّه في جلب كامل أو تحديث حيّ)
    mutating func roleConfirmed(_ role: String?) -> RoleChange {
        guard let role = Self.clean(role) else { return .none }
        serverRole = role
        guard let listRole, listRole != role else { return .none }
        if fromSavedCopy {
            self.listRole = nil
            fromSavedCopy = false
            retryAttempt = 0
            return .dropSavedCopy
        }
        return .refetch
    }

    /// وصلت قائمة الخادم كاملة؛ `viewerRole` = دور المشاهد في الرد نفسه (صفّه)، وإلا آخر دور أكّده الخادم
    mutating func serverListArrived(viewerRole: String?) {
        if let role = Self.clean(viewerRole) { serverRole = role }
        listRole = Self.clean(viewerRole) ?? serverRole
        fromSavedCopy = false
        retryAttempt = 0
    }

    /// الدور الذي تُحفظ به القائمة — nil = لا حفظ (الدور غير معروف، أو القائمة بدور سابق)
    var saveRole: String? {
        guard let listRole else { return nil }
        if let serverRole, serverRole != listRole { return nil }
        return listRole
    }

    /// فشل الجلب (أو بلا اتصال) والنسخة المحفوظة ظاهرة → يُعاد تلقائياً
    var retriesAfterFailure: Bool { fromSavedCopy }

    /// مهلة إعادة الجلب التالية: ٥ث، ١٥ث، ٦٠ث، ثم كل ٥ دقائق
    mutating func nextRetryDelay() -> TimeInterval {
        let delay = Self.retryDelays[min(retryAttempt, Self.retryDelays.count - 1)]
        retryAttempt += 1
        return delay
    }

    private static func clean(_ role: String?) -> String? {
        guard let role = role?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !role.isEmpty else { return nil }
        return role
    }
}
