import Foundation
import Supabase

// MARK: - قراءة طلبات المراجعة (السيرفر 20261129100000 + 20261129150000، ٢٠٢٦-١١-٢٩)
//
// المراقب والمشرف لا يقرآن من جدول `admin_requests` إلا أنواع مجالهما وبلا الطلبات التي فيها رقم أو ميلاد،
// فطريق القراءة لهما `admin_requests_masked_page(...)` — نفس الصفوف والأعمدة (والتضمين `members_masked!member_id`)
// والرقم والميلاد محجوبان. الفلاتر الأساسية (`AdminRequestsPush`) تُمرَّر للدالة فتُطبَّق قبل الحجب على السيرفر — كانت
// `admin_requests_masked()` (باقية للنسخ القديمة) تحجب الجدول كله ثم يُفلتر. المالك والمدير وغيرهم كما كانوا: الجدول
// نفسه (والفلاتر المتسلسلة بعده تعمل هناك). الكتابة دائماً على الجدول.

nonisolated enum AdminRequestsRead {
    /// المراقب أو المشرف (يُضبط مع `AuthViewModel.currentUser`)
    nonisolated(unsafe) static var masked = false

    static func update(for role: FamilyMember.UserRole?) {
        masked = role == .monitor || role == .supervisor
    }
}

/// فلاتر تُطبَّق داخل `admin_requests_masked_page` قبل الحجب. الفلاتر المتسلسلة بعد `adminRequestsSelect` تبقى كما هي
/// (تُعاد على النتيجة — لا تغيّرها). `limit` يأخذ الأحدث أولاً (created_at تنازلياً) — مرّره فقط مع هذا الترتيب.
nonisolated struct AdminRequestsPush: Encodable, Sendable {
    var p_ids: [String]?
    var p_status: [String]?
    var p_types: [String]?
    var p_member_ids: [String]?
    var p_requester_ids: [String]?
    var p_limit: Int?

    init(ids: [UUID]? = nil, status: [String]? = nil, types: [String]? = nil,
         memberIds: [UUID]? = nil, requesterIds: [String]? = nil, limit: Int? = nil) {
        p_ids = ids?.map(\.uuidString)
        p_status = status
        p_types = types
        p_member_ids = memberIds?.map(\.uuidString)
        p_requester_ids = requesterIds
        p_limit = limit
    }

    static let pending = ["pending"]   // ApprovalStatus.pending
}

extension SupabaseClient {
    /// بديل `from("admin_requests").select(columns)` للقراءة — الفلاتر والترتيب بعده كما هي، و`push` للمحجوب
    nonisolated func adminRequestsSelect(_ columns: String = "*",
                                         push: AdminRequestsPush = AdminRequestsPush()) throws -> PostgrestFilterBuilder {
        guard AdminRequestsRead.masked else {
            return from("admin_requests").select(columns)
        }
        let builder = try rpc("admin_requests_masked_page", params: push)
        _ = builder.select(columns)
        return builder
    }
}
