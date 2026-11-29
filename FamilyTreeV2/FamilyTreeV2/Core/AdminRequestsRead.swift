import Foundation
import Supabase

// MARK: - قراءة طلبات المراجعة (السيرفر 20261129100000، ٢٠٢٦-١١-٢٩)
//
// المراقب والمشرف لا يقرآن من جدول `admin_requests` إلا أنواع مجالهما وبلا الطلبات التي فيها رقم أو ميلاد،
// فطريق القراءة لهما `admin_requests_masked()` — نفس الصفوف والأعمدة (والتضمين `members_masked!member_id`)
// والرقم والميلاد محجوبان. المالك والمدير وغيرهم كما كانوا: الجدول نفسه. الكتابة دائماً على الجدول.

nonisolated enum AdminRequestsRead {
    /// المراقب أو المشرف (يُضبط مع `AuthViewModel.currentUser`)
    nonisolated(unsafe) static var masked = false

    static func update(for role: FamilyMember.UserRole?) {
        masked = role == .monitor || role == .supervisor
    }
}

extension SupabaseClient {
    /// بديل `from("admin_requests").select(columns)` للقراءة — الفلاتر والترتيب بعده كما هي
    nonisolated func adminRequestsSelect(_ columns: String = "*") throws -> PostgrestFilterBuilder {
        guard AdminRequestsRead.masked else {
            return from("admin_requests").select(columns)
        }
        let builder = try rpc("admin_requests_masked")
        _ = builder.select(columns)
        return builder
    }
}
