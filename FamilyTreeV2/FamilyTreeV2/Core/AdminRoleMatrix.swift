import Foundation

// MARK: - مين يشوف وش في لوحة الإدارة — من السيرفر (مقترح «أدوار الإدارة» بموافقة المالك ٢٠٢٦-١١-٠٧)
//
// قاعدة المالك: «كل شي يكون على قاعدة البيانات، ما نبي التطبيق كل شوي». الجدول (الدور ← الأقسام الستة وبطاقات «اليوم»
// وصفوف الأقسام، وكل خانة «يشوف ويعدّل» أو «يشوف بس» أو «ما يشوف») مفتاح واحد في `app_config`:
// `admin_role_matrix` (نوع json) يُقرأ عبر `app_config()` (`AppConfigValues`) ويغيّره المالك بـ`set_app_config` بلا بناء.
// شكله: {"admin": {"areas": {"team": "read", …}, "items": {"today.census": "read", …}, "attention_fourth": "messages"},
//        "monitor": {…}, "supervisor": {…}}
// • مفتاح غائب، أو دور غائب، أو خانة غائبة أو قيمتها غير معروفة = الافتراضي المكتوب هنا (= المقترح المعتمد) — خانةً خانة.
// • المالكان (الاثنين) دائماً كل شي — لا يدخلان الجدول، فلا يقفل إعداد خاطئ أحداً منهما خارج اللوحة.
// • منذ ٢٠٢٦-١١-٣٠ (الترحيل 20261130210000، قرار المالك «أ حسب العضو · ب حسب القسم»): القيم ثنائية `edit`/`none` (كل `read`
//   صارت `edit`)، ولا سقف للمالك — قسم «التطبيق» ورسائل الدخول والتسجيل والمنع والأجهزة وإعدادات التطبيق تُفتح بالجدول أو
//   باستثناء لعضو (`admin_member_permissions`)، والسيرفر يفرضها (`staff_allows`). هذا الملف يقرأ قيمة **الدور**؛ ما يراه
//   المستخدم الحالي من الفريق = `my_admin_permissions().effective` (`AdminMyPermissions`) — والجدول قبل وصوله فقط.
// • قدرات الأدوار (`canApproveContent`، `canRegisterMembers`… وحرّاس السيرفر) تبقى تحدّ ما يقدر عليه الدور.

/// مستوى الوصول في خانة
enum AdminAccess: String {
    case edit, read, none

    var canSee: Bool { self != .none }
    var canEdit: Bool { self == .edit }
}

/// الرقم الرابع في «يحتاج انتباهك» — من مجال الدور
enum AdminAttentionFourth: String {
    /// رسائل الأعضاء غير المقروءة (المالك والمدير)
    case messages
    /// «مشكلات الشجرة» (المراقب)
    case treeIssues = "tree_issues"
    /// البلاغات (المشرف)
    case reports
}

/// خانات الجدول غير الأقسام — بطاقات «اليوم» وصفوف داخل الأقسام. المفتاح = الاسم في JSON
enum AdminRoleItem: String, CaseIterable {
    // «اليوم»
    case todayAttention    = "today.attention"
    case todayCensus       = "today.census"
    case todaySystemStatus = "today.system_status"
    case todayMegaphone    = "today.megaphone"
    // الوارد
    case inboxMessages         = "inbox.messages"
    case inboxPhotos           = "inbox.photos"
    case inboxApprovalSettings = "inbox.approval_settings"
    // المناسبات والإعلانات
    case occasionsUpcoming  = "occasions.upcoming"
    case occasionsAnnounce  = "occasions.announce"
    case occasionsCards     = "occasions.cards"
    case occasionsPublished = "occasions.published"
    // المؤشرات
    case metricsFamily    = "metrics.family"
    case metricsApprovals = "metrics.approvals"
    // الفريق والأمان (المفاتيح ثابتة — جدول السيرفر). منذ ٢٠٢٦-١١-٢٨ القسم اسمه «الفريق والصلاحيات»، و`team.usage` بيته
    // «الإحصاءات ← في التطبيق»، و`team.sms`/`team.devices` بيتهما «التطبيق والنظام ← النظام» — الخانات وقيمها كما هي
    case teamMembers      = "team.members"
    case teamUsage        = "team.usage"
    case teamSms          = "team.sms"
    case teamRegistration = "team.registration"
    case teamDevices      = "team.devices"
    // التطبيق
    case appSettings = "app.settings"

    /// قسم البند على السيرفر (البادئة قبل النقطة) — nil لبنود «اليوم»
    var area: AdminArea? {
        AdminPermissionsLogic.area(ofItem: rawValue).flatMap(AdminArea.init(rawValue:))
    }
}

@MainActor
enum AdminRoleMatrix {
    /// مفتاح `app_config`
    static let configKey = "admin_role_matrix"

    // MARK: الافتراضي (= المقترح المعتمد، الترحيل 20261107200000، بعد تحويل read → edit في 20261130210000)

    private struct Row {
        let areas: [AdminArea: AdminAccess]
        let items: [AdminRoleItem: AdminAccess]
        let fourth: AdminAttentionFourth
    }

    private static let defaults: [FamilyMember.UserRole: Row] = [
        .admin: Row(
            areas: [.inbox: .edit, .family: .edit, .occasions: .edit, .metrics: .edit, .team: .edit, .app: .none],
            items: [.todayAttention: .edit, .todayCensus: .edit, .todaySystemStatus: .none, .todayMegaphone: .edit,
                    .inboxMessages: .edit, .inboxPhotos: .edit, .inboxApprovalSettings: .edit,
                    .occasionsUpcoming: .edit, .occasionsAnnounce: .edit, .occasionsCards: .edit, .occasionsPublished: .edit,
                    .metricsFamily: .edit, .metricsApprovals: .edit,
                    .teamMembers: .edit, .teamUsage: .edit, .teamSms: .none, .teamRegistration: .none, .teamDevices: .none,
                    .appSettings: .none],
            fourth: .messages),
        .monitor: Row(
            areas: [.inbox: .edit, .family: .edit, .occasions: .edit, .metrics: .edit, .team: .none, .app: .none],
            items: [.todayAttention: .edit, .todayCensus: .edit, .todaySystemStatus: .none, .todayMegaphone: .none,
                    .inboxMessages: .none, .inboxPhotos: .edit, .inboxApprovalSettings: .none,
                    .occasionsUpcoming: .edit, .occasionsAnnounce: .none, .occasionsCards: .none, .occasionsPublished: .none,
                    .metricsFamily: .edit, .metricsApprovals: .none,
                    .teamMembers: .none, .teamUsage: .none, .teamSms: .none, .teamRegistration: .none, .teamDevices: .none,
                    .appSettings: .none],
            fourth: .treeIssues),
        .supervisor: Row(
            areas: [.inbox: .edit, .family: .none, .occasions: .edit, .metrics: .none, .team: .none, .app: .none],
            items: [.todayAttention: .edit, .todayCensus: .none, .todaySystemStatus: .none, .todayMegaphone: .none,
                    .inboxMessages: .none, .inboxPhotos: .none, .inboxApprovalSettings: .none,
                    .occasionsUpcoming: .edit, .occasionsAnnounce: .none, .occasionsCards: .edit, .occasionsPublished: .none,
                    .metricsFamily: .none, .metricsApprovals: .none,
                    .teamMembers: .none, .teamUsage: .none, .teamSms: .none, .teamRegistration: .none, .teamDevices: .none,
                    .appSettings: .none],
            fourth: .reports)
    ]

    // MARK: القراءة

    /// قيمة الدور لقسم (خانته في الجدول — بلا سقف للمالك منذ ٢٠٢٦-١١-٣٠)
    static func access(_ area: AdminArea, for role: FamilyMember.UserRole?) -> AdminAccess {
        guard let role else { return .none }
        if role == .owner { return .edit }
        guard let row = defaults[role] else { return .none }
        return serverValue(role: role, group: "areas", key: area.rawValue) ?? row.areas[area] ?? .none
    }

    /// قيمة الدور لخانة (خانتها وحدها — قسمها لا يدخل هنا؛ المحرّر يعرض الخانة كما هي، والقراءة للمستخدم تضربها بقسمها)
    static func access(_ item: AdminRoleItem, for role: FamilyMember.UserRole?) -> AdminAccess {
        guard let role else { return .none }
        if role == .owner { return .edit }
        guard let row = defaults[role] else { return .none }
        return serverValue(role: role, group: "items", key: item.rawValue) ?? row.items[item] ?? .none
    }

    /// قيم الدور كلها (الأقسام الستة والبنود) — للصفحتين (أ) و(ب) ودمج الاستثناء فوقها
    static func levels(for role: FamilyMember.UserRole) -> AdminPermissionsLogic.Levels {
        var out = AdminPermissionsLogic.Levels()
        for area in AdminArea.allCases { out.areas[area.rawValue] = access(area, for: role).canSee }
        for item in AdminRoleItem.allCases { out.items[item.rawValue] = access(item, for: role).canSee }
        return out
    }

    /// الرقم الرابع في «يحتاج انتباهك»
    static func attentionFourth(for role: FamilyMember.UserRole?, memberId: UUID? = nil) -> AdminAttentionFourth {
        guard let role, role != .owner, let row = defaults[role] else { return .messages }
        // استثناء العضو نفسه (`admin_member_permissions.attention_fourth`) يغلب الدور
        if let raw = AdminMyPermissions.shared.attentionFourth(memberId: memberId, role: role),
           let v = AdminAttentionFourth(rawValue: raw) {
            return v
        }
        if let raw = roleObject(role)?["attention_fourth"] as? String, let v = AdminAttentionFourth(rawValue: raw) {
            return v
        }
        return row.fourth
    }

    // MARK: من السيرفر

    private static func roleObject(_ role: FamilyMember.UserRole) -> [String: Any]? {
        #if DEBUG
        // أداة الفحص T0 (`-tmpRoleMatrix`): جدول تجريبي يحلّ محلّ جدول السيرفر في النسخة التجريبية فقط
        if let o = DebugAdminProbe.roleMatrixOverride(role.rawValue) { return o }
        #endif
        return (AppConfigValues.shared.values[configKey] as? [String: Any])?[role.rawValue] as? [String: Any]
    }

    private static func serverValue(role: FamilyMember.UserRole, group: String, key: String) -> AdminAccess? {
        guard let raw = (roleObject(role)?[group] as? [String: Any])?[key] as? String else { return nil }
        return AdminAccess(rawValue: raw)
    }
}

// MARK: - اختصارات على المستخدم الحالي

extension AuthViewModel {
    /// وصولك لقسم من أقسام اللوحة — `canModerate` شرط أول. المالك كل شيء؛ الفريق: الفعلي من السيرفر
    /// (`my_admin_permissions()` — دورك + استثناؤك)، وقبل وصوله (أو في تجربة دور) جدول الأدوار كما كان
    func adminAccess(_ area: AdminArea) -> AdminAccess {
        guard canModerate else { return .none }
        let role = currentUser?.role
        if role == .owner { return .edit }
        if let effective = AdminMyPermissions.shared.effective(memberId: currentUser?.id, role: role) {
            return effective.areas[area.rawValue] == true ? .edit : .none
        }
        return AdminRoleMatrix.access(area, for: role)
    }

    /// وصولك لخانة — مثل القسم، والبند يمرّ مع قسمه فقط (قاعدة السيرفر)
    func adminAccess(_ item: AdminRoleItem) -> AdminAccess {
        guard canModerate else { return .none }
        let role = currentUser?.role
        if role == .owner { return .edit }
        if let effective = AdminMyPermissions.shared.effective(memberId: currentUser?.id, role: role) {
            return effective.items[item.rawValue] == true ? .edit : .none
        }
        let own = AdminRoleMatrix.access(item, for: role).canSee
        let area = item.area.map { AdminRoleMatrix.access($0, for: role).canSee }
        return AdminPermissionsLogic.itemAllowed(itemValue: own, areaValue: area) ? .edit : .none
    }

    /// يشوف الخانة (اختصار)
    func adminSees(_ item: AdminRoleItem) -> Bool { adminAccess(item).canSee }
}
