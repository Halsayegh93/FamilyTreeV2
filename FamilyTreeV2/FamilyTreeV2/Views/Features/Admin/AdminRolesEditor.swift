import Foundation
#if !ADMIN_LOGIC_TEST
import SwiftUI
import Combine
import Supabase
#endif

// MARK: - «صلاحيات الأدوار» — «حسب القسم · حسب العضو» (قرار المالك ٢٠٢٦-١١-٣٠، المواصفة الواحدة للتطبيقين)
//
// في صفحة «الفريق والصلاحيات» (`AdminModeratorsView`) تحت «فريق الإدارة»: عنوان «صلاحيات الأدوار» ← شريط بخيارين «حسب القسم ·
// حسب العضو» ← سطر رمادي «الإطفاء يخفي القسم من لوحة الإدارة فقط…» (`scopeLine`، والصفحتان أ و ب تحت عنوانهما) ← «المالكان
// يرون كل شيء دائماً، لذلك لا صفوف لهما.» ←
//  • «حسب القسم»: الأقسام الستة صفوفاً بمربّعاتها الملوّنة («الفريق والنظام» المدموج صفّان: «الفريق» `team` و«النظام» `app`)،
//    كلٌّ يفتح الصفحة (ب) `AdminSectionPermissionsPage`. «النظام» مفتاح واحد يكتب `areas.app` و`items.app.settings` معاً.
//  • «حسب العضو»: فريق الإدارة النشط (غير المالكين، بلا حسابات التجربة) صفوفاً، كلٌّ يفتح الصفحة (أ) `AdminMemberPermissionsPage`.
// إصلاحات المنتقد ٢ (٢٠٢٦-١١-٣٠): ما لا يملكه الدور أصلاً (`roleCapability`) مفتاحه معطّل مطفأ وتحته «لا يملكها دور المراقب»،
// و«رسائل رمز الدخول» و«الأجهزة» تحتهما «تظهر في «التطبيق والنظام»».
// ← باب «ماذا يقدر كل دور» إلى أدلّة الأدوار (`RoleGuide`).
//
// القيم ثنائية على السيرفر (الترحيل 20261130210000): `edit` مسموح أو `none` غير مسموح — كل `read` قديمة صارت `edit`. البنود
// الأربعة التي كانت للمالك وحده (رسائل رمز الدخول · الأجهزة · التسجيل والمنع · إعدادات التطبيق) صارت قابلة للاختيار — لا قفل
// في المحرّر. يبقى للمالك وحده: المحرّر نفسه، «صلاحيات الأعضاء حسب الفئة»، وتغيير الأدوار.
//
// المنطق الخالص (الصفوف ومفاتيحها، المسار، ما يُكتب، البنود المخفية مع قسمها) يُفحص بلا محاكي:
//   xcrun swiftc -D ADMIN_LOGIC_TEST -o /tmp/re1-logic \
//     FamilyTreeV2/FamilyTreeV2/Views/Features/Admin/AdminContracts.swift \
//     FamilyTreeV2/FamilyTreeV2/Views/Features/Admin/AdminRolesEditor.swift tests/admin-redesign/RE1/main.swift && /tmp/re1-logic
// وصفحتا (أ) و(ب) ودمج الصلاحية الفعلية في AdminPermissionsLogic.swift (tests/admin-redesign/PM1).

nonisolated enum AdminRolesEditorLogic {
    /// قيمة الخانة في JSON (`AdminAccess`) — المحرّر يكتب `edit` أو `none` فقط، و`read` القديمة تُعرض مسموحة
    enum Level: String, CaseIterable, Hashable {
        case edit, read, none
    }

    /// مفتاح الصفّ: مسموح = أي قيمة غير `none` (و`read` القديمة مسموحة)
    static func isOn(_ level: Level) -> Bool { level != Level.none }

    /// ما يُكتب للمفتاح: مشغّل = `edit`، مطفأ = `none`
    static func written(on: Bool) -> Level { on ? .edit : Level.none }

    /// الأدوار الثلاثة — المالكان لا يدخلان الجدول
    enum Role: String, CaseIterable, Hashable {
        case admin, monitor, supervisor

        /// كلمة الدور («مدير») — صفوف الفريق وعنوان الصفحة (أ)
        var title: String {
            switch self {
            case .admin:      return L10n.t("مدير", "Admin")
            case .monitor:    return L10n.t("مراقب", "Monitor")
            case .supervisor: return L10n.t("مشرف", "Supervisor")
            }
        }

        /// الدور معرّفاً («المدير») — صفوف «حسب الدور» في الصفحة (ب)
        var definiteTitle: String {
            switch self {
            case .admin:      return L10n.t("المدير", "Admin")
            case .monitor:    return L10n.t("المراقب", "Monitor")
            case .supervisor: return L10n.t("المشرف", "Supervisor")
            }
        }

        /// الجمع معرّفاً («المدراء») — رأس الدور في الصفحة (ب)
        var pluralTitle: String {
            switch self {
            case .admin:      return L10n.t("المدراء", "admins")
            case .monitor:    return L10n.t("المراقبين", "monitors")
            case .supervisor: return L10n.t("المشرفين", "supervisors")
            }
        }

        /// رأس الدور في «حسب الدور»: «المدير — كل المدراء (3)» (العدد = فريقه النشط)
        func headerTitle(count: Int) -> String {
            L10n.t("\(definiteTitle) — كل \(pluralTitle) (\(count))", "\(definiteTitle) — all \(pluralTitle) (\(count))")
        }
    }

    /// مجموعة المفتاح في JSON
    enum Group: String, Hashable {
        case areas, items
    }

    /// صفّ في المحرّر: قسم (رأس بمربّع نوعه) أو بند تحته
    struct Row: Hashable, Identifiable {
        let key: String
        let group: Group
        let title: String

        var id: String { group.rawValue + ":" + key }
        var isHeader: Bool { group == .areas }
    }

    /// الصفوف بترتيب العيّنة، كل بند تحت قسمه على السيرفر (البادئة قبل النقطة): «الفريق والنظام» المدموج صار قسمين —
    /// «الفريق» (`team`: فريق الإدارة · الاستخدام · رسائل رمز الدخول · الأجهزة · التسجيل والمنع) و«النظام» (`app`). كل مفتاح
    /// موجود في جدول السيرفر (`serverAreas`/`serverItems`). «إعدادات التطبيق» (`app.settings`) لا صفّ لها منذ المنتقد ٢:
    /// صفّ «النظام» مفتاح واحد يكتبها مع قسمها (`mergedItems`)
    static var rows: [Row] {
        catalogue.filter { row in !mergedItems.values.contains(row.key) }
    }

    /// كل الخانات بأسمائها (ومنها البند المدموج) — ما يُكتب ويُسمّى
    static var catalogue: [Row] {
        [
            Row(key: "inbox", group: .areas, title: L10n.t("الوارد", "Inbox")),
            Row(key: "inbox.messages", group: .items, title: L10n.t("الرسائل", "Messages")),
            Row(key: "inbox.photos", group: .items, title: L10n.t("الصور المقترحة", "Suggested photos")),
            Row(key: "inbox.approval_settings", group: .items, title: L10n.t("إعدادات الموافقات", "Approval settings")),
            Row(key: "family", group: .areas, title: L10n.t("العائلة", "Family")),
            Row(key: "occasions", group: .areas, title: L10n.t("المناسبات", "Occasions")),
            Row(key: "occasions.upcoming", group: .items, title: L10n.t("القادم", "Coming up")),
            Row(key: "occasions.announce", group: .items, title: L10n.t("الإعلانات", "Announcements")),
            Row(key: "occasions.cards", group: .items, title: L10n.t("بطاقات التهنئة", "Greeting cards")),
            Row(key: "occasions.published", group: .items, title: L10n.t("المنشور", "Published")),
            Row(key: "metrics", group: .areas, title: L10n.t("الإحصاءات", "Statistics")),
            Row(key: "team", group: .areas, title: L10n.t("الفريق", "Team")),
            Row(key: "team.members", group: .items, title: L10n.t("فريق الإدارة", "Admin team")),
            Row(key: "team.usage", group: .items, title: L10n.t("الاستخدام", "Usage")),
            Row(key: "team.sms", group: .items, title: L10n.t("رسائل رمز الدخول", "Sign-in code messages")),
            Row(key: "team.devices", group: .items, title: L10n.t("الأجهزة", "Devices")),
            Row(key: "team.registration", group: .items, title: L10n.t("التسجيل والمنع", "Sign-up and blocking")),
            Row(key: "app", group: .areas, title: L10n.t("النظام", "System")),
            Row(key: "app.settings", group: .items, title: L10n.t("إعدادات التطبيق", "App settings")),
        ]
    }

    // MARK: نسخة من قائمة السيرفر (`private.admin_matrix_areas/items`، الترحيل 20261130210000) — للفحص

    static let serverAreas = ["inbox", "family", "occasions", "metrics", "team", "app"]
    static let serverItems = [
        "today.attention", "today.census", "today.system_status", "today.megaphone",
        "inbox.messages", "inbox.photos", "inbox.approval_settings",
        "occasions.upcoming", "occasions.announce", "occasions.cards", "occasions.published",
        "metrics.family", "metrics.approvals",
        "team.members", "team.usage", "team.sms", "team.registration", "team.devices",
        "app.settings",
    ]
    /// كانت للمالك وحده حتى ٢٠٢٦-١١-٣٠ — صارت تُختار بالدور أو بالعضو (والسيرفر يفرضها: `staff_allows`)
    static let formerlyOwnerOnly = ["team.sms", "team.devices", "team.registration", "app.settings"]

    /// مفاتيح الجدول بلا صفّ هنا (لم تعرضها العيّنة) — قيمها تبقى كما هي على السيرفر
    static var unexposedKeys: [String] {
        let shown = Set(catalogue.map(\.key))
        return serverAreas.filter { !shown.contains($0) } + serverItems.filter { !shown.contains($0) }
    }

    // MARK: «النظام» مفتاح واحد (إصلاحات المنتقد ٢، ٢٠٢٦-١١-٣٠)

    /// القسم ← بنده المدموج: صفّ «النظام» يكتب `areas.app` و`items.app.settings` معاً، ويُعرض «النظام» وحده
    static let mergedItems: [String: String] = ["app": "app.settings"]

    /// الخانات التي يكتبها الصفّ: خانته، ومعها بنده المدموج (لرأس «النظام»)
    static func cells(of row: Row) -> [Row] {
        guard row.isHeader, let item = mergedItems[row.key],
              let itemRow = catalogue.first(where: { $0.key == item && $0.group == .items }) else { return [row] }
        return [row, itemRow]
    }

    /// ترتيب الكتابة الآمن: التشغيل يبدأ بالبند ثم القسم، والإطفاء بالقسم ثم البند — فشل الثانية لا يُظهر شيئاً جديداً
    static func writeOrder(_ cells: [Row], on: Bool) -> [Row] {
        let areas = cells.filter(\.isHeader), items = cells.filter { !$0.isHeader }
        return on ? items + areas : areas + items
    }

    /// قيمة الصفّ: مشغّل حين تكون كل خاناته مشغّلة (لـ«النظام»: القسم والبند معاً)
    static func isOn(_ row: Row, cell: (Row) -> Bool) -> Bool {
        cells(of: row).allSatisfy(cell)
    }

    // MARK: ما لا يملكه الدور أصلاً (إصلاحات المنتقد ٢) — مفتاح معطّل مطفأ و«لا يملكها دور المراقب»

    /// البند ← الأدوار التي تملك عمله (قدرات الأدوار في CLAUDE.md و`RoleGuide` وحرّاس السيرفر). الغائب = كل الأدوار.
    /// • الرسائل: رسائل الأعضاء للمالك والمدير (`can_handle_admin_request` بلا `contact_message` للمراقب والمشرف)
    /// • الصور المقترحة: المالك والمدير والمراقب (`canModerateTree` — المشرف خارج طلبات الشجرة)
    /// • الاستخدام: المالك والمدير (`app_usage_*`، `canViewInsights`)
    /// • القادم · الإعلانات · المنشور: الإعلانات وإرسال الإشعارات للمالك والمدير (`canSendNotifications`،
    ///   `AdminOccasionsLogic.Access.announcements = isAdmin`)
    static let roleCapability: [String: Set<Role>] = [
        "inbox.messages": [.admin],
        "inbox.photos": [.admin, .monitor],
        "occasions.upcoming": [.admin],
        "occasions.announce": [.admin],
        "occasions.published": [.admin],
        "team.usage": [.admin],
    ]

    /// يملك الدور عمل هذا الصفّ؟ (الرأس والبنود غير المذكورة: نعم)
    static func roleCanUse(_ row: Row, _ role: Role?) -> Bool {
        guard let role, let roles = roleCapability[row.key] else { return true }
        return roles.contains(role)
    }

    /// السطر الرمادي تحت صفّ لا يملكه الدور — «لا يملكها دور المراقب»
    static func notOwnedLine(_ role: Role) -> String {
        L10n.t("لا يملكها دور \(role.definiteTitle)", "The \(role.definiteTitle) role doesn’t have this")
    }

    /// البنود التي بيتها «التطبيق والنظام» — سطر رمادي تحتها يقول أين يجدها عضو الفريق
    static let shownInAppAndSystem: Set<String> = ["team.sms", "team.devices"]

    /// «تظهر في «التطبيق والنظام»»
    static var shownInAppAndSystemLine: String {
        L10n.t("تظهر في «التطبيق والنظام»", "Shown in “App & system”")
    }

    /// السطر الرمادي تحت الصفّ (لا يملكه الدور يغلب)، أو nil
    static func note(_ row: Row, role: Role?) -> String? {
        if let role, !roleCanUse(row, role) { return notOwnedLine(role) }
        return shownInAppAndSystem.contains(row.key) ? shownInAppAndSystemLine : nil
    }

    // MARK: القسم وبنوده

    /// القسم الذي يتبعه البند («inbox.messages» ← «inbox») — nil لرأس القسم
    static func area(of row: Row) -> String? {
        guard row.group == .items else { return nil }
        return row.key.split(separator: ".", maxSplits: 1).first.map(String.init)
    }

    /// صفوف القسم: رأسه ثم بنوده بترتيبها
    static func rows(inSection area: String) -> [Row] {
        rows.filter { $0.key == area && $0.isHeader || Self.area(of: $0) == area }
    }

    /// عنوان القسم («الفريق»، «النظام»)
    static func sectionTitle(_ area: String) -> String {
        rows.first { $0.isHeader && $0.key == area }?.title ?? area
    }

    /// الأقسام بترتيبها (صفوف «حسب القسم»)
    static var sections: [String] { rows.filter(\.isHeader).map(\.key) }

    /// بند قسمه مطفأ: رمادي معطّل، وتحت رأس القسم «مخفية مع القسم» (نمط «مخفية مع الشاشة» في صلاحيات الأعضاء)
    /// - areaOn: مفتاح القسم — nil = لا قسم له
    static func hiddenWithArea(_ row: Row, areaOn: Bool?) -> Bool {
        row.group == .items && areaOn == false
    }

    /// رأس قسم مطفأ له بنود تُطفأ معه — يُكتب تحته «مخفية مع القسم» مرة واحدة
    static func showsHiddenLine(_ header: Row, on: Bool) -> Bool {
        header.isHeader && !on && rows.contains { area(of: $0) == header.key }
    }

    /// يُضغط مفتاحه؟ المالك (`canManageRoles`)، وقسمه مشغّل، والبيانات وصلت من السيرفر، والدور يملك عمله — لا بند مقفول
    /// للمالك بعد اليوم
    static func editable(_ row: Row, canManage: Bool, loaded: Bool = true, hiddenWithArea: Bool = false,
                         roleCanUse: Bool = true) -> Bool {
        canManage && loaded && !hiddenWithArea && roleCanUse
    }

    // MARK: الكتابة — خانة واحدة

    /// `p_path` لـ`set_admin_role_matrix_cell` و`set_admin_member_permission`: {'areas','<قسم>'} أو {'items','<بند>'}
    static func cellPath(_ row: Row) -> [String] { [row.group.rawValue, row.key] }

    /// الجدول الكامل من ردّ `set_admin_role_matrix_cell` ({key, value, default_value, is_default, updated_at, updated_by})
    static func matrix(fromResponse root: [String: Any]) -> [String: Any]? {
        root["value"] as? [String: Any]
    }

    /// حال الجلب عند الفتح
    enum Load: Equatable {
        case loading, loaded, failed
        /// الحفظ معطّل حتى تصل البيانات
        var canSave: Bool { self == .loaded }
    }

    /// شريط «حسب القسم · حسب العضو» (القسم أولاً — من اليمين)
    enum Mode: String, CaseIterable, Hashable {
        case bySection, byMember

        var title: String {
            switch self {
            case .bySection: return L10n.t("حسب القسم", "By section")
            case .byMember:  return L10n.t("حسب العضو", "By member")
            }
        }
    }

    // MARK: النصوص (المواصفة الواحدة للتطبيقين — حرفياً)

    static var sectionTitle: String { L10n.t("صلاحيات الأدوار", "Role permissions") }
    /// السطر الرمادي الواحد (المحرّر والصفحتان أ و ب — إصلاحات المنتقد ٢)
    static var scopeLine: String {
        L10n.t("الإطفاء يخفي القسم من لوحة الإدارة فقط. ما يقدر عليه الدور في الشجرة يبقى كما هو — لإيقافه غيّر الدور.",
               "Turning off only hides the section from the admin panel. What the role can do in the tree stays — to stop it, change the role.")
    }
    static var ownersNote: String {
        L10n.t("المالكان يرون كل شيء دائماً، لذلك لا صفوف لهما.", "Owners always see everything, so they have no rows.")
    }
    static var hiddenWithAreaText: String { L10n.t("مخفية مع القسم", "Hidden with the section") }
    static var guidesDoor: String { L10n.t("ماذا يقدر كل دور", "What each role can do") }
    static var allowedWord: String { L10n.t("مسموح", "Allowed") }
    static var notAllowedWord: String { L10n.t("غير مسموح", "Not allowed") }
    static var notSaved: String { L10n.t("لم يُحفظ. أعد المحاولة", "Not saved. Try again") }

    /// القارئ الصوتي على الصفّ: «الرسائل: مسموح» · «الرسائل: غير مسموح»
    static func spoken(_ row: Row, on: Bool) -> String {
        "\(row.title): \(on ? allowedWord : notAllowedWord)"
    }

    /// مفتاح حال الصفّ لدور (الانتظار والفشل)
    static func stateKey(_ role: Role, _ row: Row) -> String { role.rawValue + "|" + row.id }
}

#if !ADMIN_LOGIC_TEST

// MARK: - الواجهة

extension AdminRolesEditorLogic.Role {
    var userRole: FamilyMember.UserRole {
        switch self {
        case .admin:      return .admin
        case .monitor:    return .monitor
        case .supervisor: return .supervisor
        }
    }

    init?(userRole: FamilyMember.UserRole?) {
        switch userRole {
        case .admin:      self = .admin
        case .monitor:    self = .monitor
        case .supervisor: self = .supervisor
        default:          return nil
        }
    }
}

/// «صلاحيات الأدوار» في صفحة «الفريق والصلاحيات»: شريط «حسب القسم · حسب العضو» والصفوف التي تفتح الصفحتين (ب) و(أ)
struct AdminRolesEditor: View {
    typealias Logic = AdminRolesEditorLogic
    /// المالك (`canManageRoles`) — غيره للاطلاع
    let canEdit: Bool
    /// الجدول والاستثناءات الفردية — مرة لكل فتح للصفحة (تملكه الصفحة)
    @ObservedObject var store: AdminPermissionsStore
    @EnvironmentObject private var authVM: AuthViewModel
    @EnvironmentObject private var memberVM: MemberViewModel
    @State private var mode: Logic.Mode = .bySection

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Hub.sectionHeadingGap) {
            AdminSectionLabel(title: Logic.sectionTitle)
            AdminAccessStrip(options: Logic.Mode.allCases.map { ($0, $0.title) }, selection: mode) { mode = $0 }
            // سطر رمادي واحد تحت الشريط: الجدول للظهور فقط
            Text(Logic.scopeLine)
                .dsFont(.subtitle)
                .foregroundColor(DS.Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            AdminRolesNote(icon: "checkmark.shield", text: Logic.ownersNote)
            switch store.load {
            case .loading:
                AdminPageStateCard(.loading(L10n.t("جارٍ تحميل صلاحيات الأدوار…", "Loading role permissions…"), rows: 6))
            case .failed:
                AdminPermissionsFailedCard(title: Logic.sectionTitle) { Task { await store.fetch() } }
            case .loaded:
                switch mode {
                case .bySection: sectionRows
                case .byMember:  memberRows
                }
            }
            guidesDoor
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task { await store.startIfNeeded() }
    }

    // MARK: «حسب القسم»

    private var sectionRows: some View {
        let sections = Logic.sections
        return VStack(spacing: 0) {
            ForEach(Array(sections.enumerated()), id: \.element) { index, area in
                AdminPermissionsDoorRow(
                    square: AdminPermissionsSquare.look(area),
                    title: Logic.sectionTitle(area),
                    subtitle: nil, differs: false,
                    position: DSGroupPosition(index: index, count: sections.count),
                    page: { [store] in AnyView(AdminSectionPermissionsPage(area: area, store: store)) })
            }
        }
    }

    // MARK: «حسب العضو»

    /// فريق الإدارة غير المالكين (للاطلاع: نفسك وحدك — السيرفر لا يُطلع غير المالك على استثناءات غيره)
    private var staff: [FamilyMember] {
        AdminPermissionsStore.staff(memberVM.allMembers, viewer: authVM.currentUser, viewerIsOwner: canEdit)
    }

    @ViewBuilder
    private var memberRows: some View {
        let list = staff
        if list.isEmpty {
            DSEmptyView(L10n.t("لا يوجد أعضاء في فريق الإدارة", "No admin team members"), style: .compact)
                .padding(.vertical, DS.Spacing.sm)
                .frame(maxWidth: .infinity)
                .adminCard()
        } else {
            VStack(spacing: 0) {
                ForEach(Array(list.enumerated()), id: \.element.id) { index, member in
                    let role = Logic.Role(userRole: member.role)
                    let differs = store.differsFromRole(member.id, role: role)
                    AdminPermissionsDoorRow(
                        square: AdminPermissionsSquare.roleLook(member.role),
                        title: AdminPermissionsLogic.twoNames(member.displayFullName),
                        subtitle: role?.title, differs: differs,
                        position: DSGroupPosition(index: index, count: list.count),
                        page: { [store] in AnyView(AdminMemberPermissionsPage(memberId: member.id, store: store)) })
                }
            }
        }
    }

    // MARK: باب «ماذا يقدر كل دور» (أدلّة الأدوار — يقدر / ما يقدر)

    private var guidesDoor: some View {
        AdminSectionCard(spacing: 0) {
            AdminRowsCardBody {
                AdminTapWrap(tap: .page { AnyView(AdminRoleGuidesPage()) }, feel: .row, label: AnyView(
                    HStack(spacing: DS.Spacing.sm) {
                        Text(Logic.guidesDoor)
                            .dsFont(.body)
                            .foregroundColor(DS.Color.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: DS.Spacing.xs)
                        DSChevron()
                    }
                    .padding(.vertical, DS.Spacing.xs)
                    .frame(minHeight: DS.Hub.rowMinHeight)
                    .contentShape(Rectangle())
                ), accessibilityLabel: Logic.guidesDoor)
            }
        }
    }
}

/// «تعذّر التحميل ↻» مكان الصفوف — يعيد الجلب وحده (عنوان القسم فوقه يقول ما الذي تعذّر)
struct AdminPermissionsFailedCard: View {
    let title: String
    let retry: () -> Void

    var body: some View {
        HStack(spacing: DS.Spacing.sm) {
            AdminStatePill(health: .failed(lastGood: nil), title: "", tone: .off, retry: retry)
                .accessibilityLabel(Text(verbatim: L10n.t("\(title): تعذّر التحميل", "\(title): couldn't load")))
            Spacer(minLength: 0)
        }
        .padding(.horizontal, DSNoticeMetrics.paddingH)
        .padding(.vertical, DS.Spacing.sm)
        .frame(maxWidth: .infinity, minHeight: DS.Hub.rowMinHeight, alignment: .leading)
        .adminCard(padding: nil)
    }
}

/// مفتاح تشغيل بلا كلمات — صفّ «صلاحيات الأعضاء حسب الفئة» وصفحتا الصلاحيات (مكان واحد): المفتاح الأصلي باللون الأخضر،
/// والمعطّل مع أمّه المطفأة يبدو مطفأً باهتاً (لا أخضر باهت يوحي بأنه ظاهر)، والقارئ الصوتي «العنوان، الكلمة»
struct AdminOnOffSwitch: View {
    let title: String
    let isOn: Bool
    /// يُضغط (الصلاحية، والحفظ، ووصول البيانات)
    let canToggle: Bool
    /// الأم (الشاشة أو القسم) مشغّلة — false يُظهره مطفأً باهتاً بلا ضغط
    var parentOn: Bool = true
    let onWord: String
    let offWord: String
    let set: (Bool) -> Void

    var body: some View {
        let shown = parentOn && isOn
        Toggle(title, isOn: Binding(get: { shown }, set: set))
            .labelsHidden()
            .tint(DS.Color.toggleOn)
            .disabled(!canToggle || !parentOn)
            .opacity(parentOn ? 1 : DS.Opacity.disabled)
            .accessibilityLabel(Text(verbatim: title))
            .accessibilityValue(Text(verbatim: shown ? onWord : offWord))
    }
}

/// «ماذا يقدر كل دور» — أدلّة الأدوار الموجودة (`RoleGuide`): لكل دور بطاقة بمجاله وما يقدر وما لا يقدر
struct AdminRoleGuidesPage: View {
    var body: some View {
        AdminPage(header: AdminPageHeader(title: AdminRolesEditorLogic.guidesDoor),
                  content: AnyView(VStack(alignment: .leading, spacing: DS.Hub.stackSpacing) {
                      ForEach(RoleGuide.all) { guide in
                          AdminRoleGuideCard(guide: guide)
                      }
                  }))
        .debugStackProbe("AdminRoleGuidesPage", limitKB: DebugStackLimit.page)
    }
}

/// «للمالك فقط» بقفل — حبّة رملية بلا ضغط (مفاتيح `app_config` المحمية في `locked_keys`)
struct AdminOwnerOnlyPill: View {
    var body: some View {
        HStack(spacing: DS.Spacing.xs) {
            Image(systemName: "lock")
                .dsGlyph(DS.Glyph.xs, weight: .semibold)
                .accessibilityHidden(true)
            Text(L10n.t("للمالك فقط", "Owner only"))
                .dsFont(.chip)
                .lineLimit(1)
        }
        .foregroundColor(DS.Color.textTertiary)
        .padding(.horizontal, DS.Spacing.md)
        .frame(minHeight: DS.Hub.accessStripHeight)
        .background(RoundedRectangle(cornerRadius: DS.Hub.accessStripRadius, style: .continuous)
            .fill(DS.Color.cardBackgroundSoft))
        .fixedSize()
        // لا تكبر حتى تضغط العنوان بالخط الكبير
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityElement(children: .combine)
    }
}

/// ملاحظة رملية برمزها («المالكان يرون كل شيء دائماً…»، «محرّر الصلاحيات وتغيير الأدوار للمالك وحده دائماً.»)
struct AdminRolesNote: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.sm) {
            Image(systemName: icon)
                .dsGlyph(DS.Glyph.sm, weight: .medium)
                .accessibilityHidden(true)
            Text(text)
                .dsFont(.subtitle)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .foregroundColor(DS.Color.textSecondary)
        .padding(.horizontal, DS.Spacing.md)
        .padding(.vertical, DS.Spacing.sm)
        .background(RoundedRectangle(cornerRadius: DS.Hub.cardRadius, style: .continuous).fill(DS.Color.cardBackgroundSoft))
        .overlay(RoundedRectangle(cornerRadius: DS.Hub.cardRadius, style: .continuous)
            .strokeBorder(DS.Hub.cardStroke, lineWidth: DS.Border.width))
        .accessibilityElement(children: .combine)
    }
}

/// شريط بخيارات قليلة («حسب القسم · حسب العضو» — المختار أبيض بإطار). استثناء معتمد من «لا مبدّلات في الإدارة» لهذا
/// المحرّر وحده
struct AdminAccessStrip<ID: Hashable>: View {
    let options: [(id: ID, title: String)]
    let selection: ID
    let onSelect: (ID) -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DS.Hub.accessStripRadius, style: .continuous)
        HStack(spacing: DS.Spacing.xxs) {
            ForEach(options, id: \.id) { option in
                segment(option)
            }
        }
        .padding(DS.Spacing.xxs)
        .background(shape.fill(DS.Color.cardBackgroundSoft))
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func segment(_ option: (id: ID, title: String)) -> some View {
        let selected = option.id == selection
        let shape = RoundedRectangle(cornerRadius: DS.Hub.accessStripRadius - DS.Spacing.xxs, style: .continuous)
        return Button {
            guard !selected else { return }
            UISelectionFeedbackGenerator().selectionChanged()
            onSelect(option.id)
        } label: {
            Text(option.title)
                .dsFont(selected ? .rowTitle : .body)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundColor(selected ? DS.Color.textPrimary : DS.Color.textSecondary)
                .padding(.horizontal, DS.Spacing.xs)
                .frame(maxWidth: .infinity, minHeight: DS.Hub.roleStripHeight)
                .background {
                    if selected {
                        shape.fill(DS.Color.surface)
                            .overlay(shape.strokeBorder(DS.Hub.frameStroke, lineWidth: DS.Border.width))
                    }
                }
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(option.title))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

#endif
