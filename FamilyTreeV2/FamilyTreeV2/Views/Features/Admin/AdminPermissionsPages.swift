import SwiftUI
import Combine
import Supabase

// MARK: - الصفحتان (أ) «حسب العضو» و(ب) «حسب القسم» (قرار المالك ٢٠٢٦-١١-٣٠، العيّنة
// reports/app-review/admin-org/permissions-modes-sample.png — الصفوف بمفتاح تشغيل بلا كلمات، الأخضر = مسموح)
//
// (أ) `AdminMemberPermissionsPage` «صلاحيات <الاسم الأول والثاني>» · «<الدور> · ما تغيّره هنا له وحده»: «تغيير الدور» (المالك)
//     ← «الأقسام»: بطاقة لكل قسم، رأسه ثم بنوده، والمفتاح = القيمة **الفعلية** للعضو. القلب يكتب
//     `set_admin_member_permission(member, path, value)`، والقيمة المساوية لدوره تُكتب null (يُمسح الاستثناء). الصفّ المستثنى
//     بنقطة ذهبية + «مختلف عن دوره»؛ بنود قسم مطفأ رمادية «مخفية مع القسم» ← «إرجاع لصلاحيات الدور» (يمسح استثناءاته خانةً خانة
//     بتأكيد) ← «🔒 محرّر الصلاحيات وتغيير الأدوار للمالك وحده دائماً.»
// (ب) `AdminSectionPermissionsPage` «<اسم القسم>» · «من يرى هذا القسم ومن يعدّل فيه»: «حسب الدور» (المدير · المراقب · المشرف:
//     مفتاح القسم، وبنوده تحته حين يكون مشغّلاً — `set_admin_role_matrix_cell`) ← «استثناء لعضو معيّن» (من له استثناء في هذا القسم:
//     الاسم · الدور وسطر ما يختلف، يفتح (أ) على هذا القسم؛ و«＋ إضافة استثناء لعضو» ← المنتقي ← (أ)) ← سطر القفل نفسه.
// الحالات كالمحرّر: هيكل حتى يصل الجدول والاستثناءات، «تعذّر التحميل ↻»، والحفظ معطّل قبلها؛ خانة واحدة في كل كتابة؛ دوّارة في
// الصفّ والباقي معطّل؛ الفشل يرجع القيمة + «لم يُحفظ. أعد المحاولة». كل كتابة تمرّ أولاً بـ`DebugAdminProbe.dryRun` (تجربة دور:
// نجاح مصطنع محلي بلا إرسال). غير المالك يرى نفسه وحده (السيرفر لا يُطلعه على استثناءات غيره) وبلا مفاتيح تُضغط.
// إصلاحات المنتقد ٢ (٢٠٢٦-١١-٣٠): تحت العنوان سطر رمادي «الإطفاء يخفي القسم من لوحة الإدارة فقط…»؛ ما لا يملكه الدور
// (`AdminRolesEditorLogic.roleCapability`) مفتاحه مطفأ معطّل وتحته «لا يملكها دور المراقب»؛ «النظام» مفتاح واحد يكتب `areas.app`
// و`items.app.settings` معاً (التشغيل: البند ثم القسم، والإطفاء: القسم ثم البند)؛ «رسائل رمز الدخول» و«الأجهزة» تحتهما «تظهر في
// «التطبيق والنظام»»؛ (أ) آخرها «يصله التغيير عند فتحه الإدارة أو سحب الصفحة للتحديث.»؛ (ب) رأس الدور «المدير — كل المدراء (N)»
// والاستثناءات لمن يختلف عن دوره فعلاً؛ القوائم والمنتقي للفريق النشط بلا حسابات التجربة.

// MARK: - المخزن (جدول الأدوار + الاستثناءات الفردية) — تملكه صفحة «الفريق والصلاحيات» ويُمرَّر للصفحتين

@MainActor
final class AdminPermissionsStore: ObservableObject {
    typealias Logic = AdminPermissionsLogic
    typealias Role = AdminRolesEditorLogic.Role
    typealias Row = AdminRolesEditorLogic.Row

    @Published private(set) var load: AdminRolesEditorLogic.Load = .loading
    /// استثناءات كل عضو (المفتاح معرّفه بحروف صغيرة) — المالك يقرأ الكل، والفريق صفوفه وحده (RLS)
    @Published private(set) var overrides: [String: Logic.Overrides] = [:]
    /// تجربة دور (DEBUG): خانات الأدوار المكتوبة محلياً بلا إرسال («دور|مجموعة:مفتاح»)
    @Published private var roleOverlay: [String: Bool] = [:]
    private var started = false
    private var configWatch: AnyCancellable?

    init() {
        // جدول الأدوار يصل/يتغيّر في `AppConfigValues` — يعيد رسم الصفحتين
        configWatch = AppConfigValues.shared.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
    }

    func startIfNeeded() async {
        guard !started else { return }
        started = true
        await fetch()
    }

    /// أول فتح و«تعذّر التحميل ↻»: الجدول والاستثناءات من السيرفر معاً (لا افتراضي يتظاهر بأنه قيمته)
    func fetch() async {
        load = .loading
        #if DEBUG
        // `-tmpFailStores roles`: هيكل ٣ ثوانٍ ثم «تعذّر التحميل ↻»
        if DebugAdminProbe.shouldFail(.roles, hasLoaded: false) {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            load = .failed
            return
        }
        #endif
        async let matrix = AppConfigValues.shared.reload(force: true)
        async let rows = fetchOverrides()
        let (matrixOK, fetched) = await (matrix, rows)
        if let fetched { overrides = fetched }
        load = matrixOK && fetched != nil ? .loaded : .failed
    }

    private func fetchOverrides() async -> [String: Logic.Overrides]? {
        do {
            let data = try await SupabaseConfig.client.from("admin_member_permissions")
                .select("member_id,path,value").execute().data
            let rows = (try JSONSerialization.jsonObject(with: data) as? [[String: Any]]) ?? []
            return Logic.overridesByMember(rows: rows)
        } catch {
            if !ErrorHelper.isCancellation(error) {
                Log.warning("[AdminPerms] تعذّر جلب الاستثناءات: \(error.localizedDescription)")
            }
            return nil
        }
    }

    // MARK: القيم

    private static func overlayKey(_ role: Role, _ group: Logic.Group, _ key: String) -> String {
        role.rawValue + "|" + group.rawValue + ":" + key
    }

    /// قيم الدور (الجدول بافتراضه) + ما كُتب محلياً في تجربة دور
    func roleLevels(_ role: Role) -> Logic.Levels {
        var lv = AdminRoleMatrix.levels(for: role.userRole)
        for group in [Logic.Group.areas, .items] {
            let keys = group == .areas ? AdminRolesEditorLogic.serverAreas : AdminRolesEditorLogic.serverItems
            for key in keys {
                if let v = roleOverlay[Self.overlayKey(role, group, key)] { lv.set(group, key, v) }
            }
        }
        return lv
    }

    func overrides(for id: UUID) -> Logic.Overrides {
        overrides[id.uuidString.lowercased()] ?? Logic.Overrides()
    }

    /// صفّ «حسب العضو»: يختلف عن دوره في صفّ يملك الدور عمله
    func differsFromRole(_ id: UUID, role: Role?) -> Bool {
        guard let role else { return false }
        return Logic.differsAnywhere(role: roleLevels(role), roleKind: role, overrides: overrides(for: id))
    }

    /// دور كل عضو وقيم دوره (المعرّف بحروف صغيرة) — لقائمة «استثناء لعضو معيّن»
    func roles(of members: [FamilyMember]) -> [String: (kind: Role?, levels: Logic.Levels)] {
        var out: [String: (kind: Role?, levels: Logic.Levels)] = [:]
        for m in members {
            let kind = Role(userRole: m.role)
            out[m.id.uuidString.lowercased()] = (kind, kind.map(roleLevels) ?? Logic.Levels())
        }
        return out
    }

    // MARK: الكتابة — خانة واحدة (المالك)

    private nonisolated struct RoleParams: Encodable, Sendable {
        let p_role: String
        let p_path: [String]
        let p_value: String
    }

    /// `p_value` null صريح (يمسح الاستثناء) — لا يُحذف المفتاح من الطلب
    private nonisolated struct MemberParams: Encodable, Sendable {
        let p_member: String
        let p_path: [String]
        let p_value: String?

        enum CodingKeys: String, CodingKey { case p_member, p_path, p_value }

        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(p_member, forKey: .p_member)
            try c.encode(p_path, forKey: .p_path)
            try c.encode(p_value, forKey: .p_value)
        }
    }

    /// صفّ الدور: خانته (و«النظام» خانتاه، بالترتيب الآمن) — يقف عند أول فشل
    func writeRoleRow(_ role: Role, _ row: Row, on: Bool) async -> Bool {
        for cell in Logic.roleWrites(row, on: on, role: roleLevels(role)) {
            guard await writeRole(role, cell, on: on) else { return false }
        }
        return true
    }

    /// صفّ العضو: كل خاناته (`edit`/`none`، أو null حين تساوي دوره) بالترتيب الآمن — يقف عند أول فشل
    func writeMemberRow(_ id: UUID, _ row: Row, on: Bool, role: Role) async -> Bool {
        for w in Logic.memberWrites(row, on: on, role: roleLevels(role), overrides: overrides(for: id)) {
            guard await writeMember(id, group: w.group, key: w.key, value: w.value) else { return false }
        }
        return true
    }

    /// خانة الدور (`set_admin_role_matrix_cell`) — الجدول الكامل في الردّ يُكتب في ذاكرة الإعدادات
    private func writeRole(_ role: Role, _ row: Row, on: Bool) async -> Bool {
        let path = AdminRolesEditorLogic.cellPath(row)
        let value = AdminRolesEditorLogic.written(on: on).rawValue
        if DebugAdminProbe.dryRun("set_admin_role_matrix_cell \(role.rawValue) \(path) = \(value)") {
            roleOverlay[Self.overlayKey(role, row.group, row.key)] = on
            return true
        }
        do {
            let data = try await SupabaseConfig.client
                .rpc("set_admin_role_matrix_cell", params: RoleParams(p_role: role.rawValue, p_path: path, p_value: value))
                .execute().data
            if let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let matrix = AdminRolesEditorLogic.matrix(fromResponse: root) {
                AppConfigValues.shared.store(matrix, forKey: AdminRoleMatrix.configKey)
            } else {
                await AppConfigValues.shared.refresh(force: true)
            }
            return true
        } catch {
            if !ErrorHelper.isCancellation(error) {
                Log.warning("[AdminPerms] تعذّر حفظ \(role.rawValue).\(row.key): \(error.localizedDescription)")
            }
            return false
        }
    }

    /// خانة العضو (`set_admin_member_permission`) — `value` nil يمسح الاستثناء؛ الردّ استثناءاته كما صارت
    func writeMember(_ id: UUID, group: Logic.Group, key: String, value: String?) async -> Bool {
        let path = [group.rawValue, key]
        let member = id.uuidString.lowercased()
        if DebugAdminProbe.dryRun("set_admin_member_permission \(member) \(path) = \(value ?? "null")") {
            overrides[member] = Logic.applying(group, key, value: value, to: overrides(for: id))
            return true
        }
        do {
            let data = try await SupabaseConfig.client
                .rpc("set_admin_member_permission", params: MemberParams(p_member: member, p_path: path, p_value: value))
                .execute().data
            let json = try? JSONSerialization.jsonObject(with: data)
            if let reply = Logic.member(fromJSON: json) {
                overrides[member] = reply.overrides
            } else {
                overrides[member] = Logic.applying(group, key, value: value, to: overrides(for: id))
            }
            return true
        } catch {
            if !ErrorHelper.isCancellation(error) {
                Log.warning("[AdminPerms] تعذّر حفظ \(member).\(path): \(error.localizedDescription)")
            }
            return false
        }
    }

    // MARK: الفريق

    /// فريق الإدارة النشط غير المالكين (المدير ثم المراقب ثم المشرف): حالته «مفعّل»، حيّ، وليس حساب تجربة
    /// (`review_account_ids` أو «تجربة —» — المنتقد ٢). «حسب العضو» و«إضافة استثناء» وعدد الدور منه. لغير المالك: نفسه وحده
    static func staff(_ all: [FamilyMember], viewer: FamilyMember?, viewerIsOwner: Bool) -> [FamilyMember] {
        let order: [FamilyMember.UserRole] = [.admin, .monitor, .supervisor]
        guard viewerIsOwner else {
            guard let viewer, order.contains(viewer.role) else { return [] }
            return [viewer]
        }
        let review = Set(AppConfigValues.shared.reviewAccountIds.map { $0.uuidString.lowercased() })
        return all
            .filter {
                Logic.isListedStaff(role: $0.role.rawValue, status: $0.status?.rawValue, isDeceased: $0.isDeceased == true,
                                    name: $0.fullName, id: $0.id.uuidString, reviewIds: review)
            }
            .sorted { a, b in
                let ai = order.firstIndex(of: a.role) ?? 9, bi = order.firstIndex(of: b.role) ?? 9
                return ai != bi ? ai < bi : a.fullName < b.fullName
            }
    }
}

// MARK: - القطع المشتركة

/// مربّع القسم بلونه (لون قسم اللوحة نفسه — `AdminArea.icon/fill`) ومربّع الدور بلونه (صفوف الفريق)
enum AdminPermissionsSquare {
    static func look(_ area: String) -> (icon: String, fill: Color) {
        guard let a = AdminArea(rawValue: area) else { return ("checkmark.shield.fill", DS.Color.navyFill) }
        return (a.icon, a.fill)
    }

    static func roleLook(_ role: FamilyMember.UserRole) -> (icon: String, fill: Color) {
        switch role {
        case .owner:      return ("checkmark.shield.fill", DS.Color.ownerRoleFill)
        case .admin:      return ("checkmark.shield.fill", DS.Color.adminRoleFill)
        case .monitor:    return ("checkmark.shield.fill", DS.Color.monitorRoleFill)
        case .supervisor: return ("checkmark.shield.fill", DS.Color.supervisorRoleFill)
        case .member, .pending: return ("person.fill", DS.Color.slateFill)
        }
    }
}

/// مربّع ٣٠ برمز أبيض — عائلة مربّعات الأنواع
private struct AdminPermissionsSquareView: View {
    let icon: String
    let fill: Color

    var body: some View {
        Image(systemName: icon)
            .dsGlyph(DS.Glyph.sm, weight: .semibold)
            .foregroundColor(DS.Color.textOnPrimary)
            .frame(width: DS.Hub.iconSquare, height: DS.Hub.iconSquare)
            .background(RoundedRectangle(cornerRadius: DS.Hub.tileIconRadius, style: .continuous).fill(fill))
            .accessibilityHidden(true)
    }
}

/// «• مختلف عن دوره» بالذهبي
private struct AdminDiffersMark: View {
    var body: some View {
        HStack(spacing: DS.Spacing.xs) {
            Circle().fill(DS.Color.accentLight).frame(width: DS.Spacing.xsm, height: DS.Spacing.xsm)
            Text(AdminPermissionsLogic.differsText)
                .dsFont(.subtitle)
                .foregroundColor(DS.Color.accent)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityHidden(true)
    }
}

/// صفّ باب في بطاقة صفوف: مربّع · العنوان (وسطره) · «مختلف عن دوره» · سهم — يدفع صفحته
struct AdminPermissionsDoorRow: View {
    let square: (icon: String, fill: Color)
    let title: String
    let subtitle: String?
    let differs: Bool
    var subtitleGold: Bool = false
    let position: DSGroupPosition
    let page: () -> AnyView

    var body: some View {
        AdminTapWrap(tap: .page(page), feel: .row, label: AnyView(
            HStack(spacing: DS.Spacing.sm) {
                AdminPermissionsSquareView(icon: square.icon, fill: square.fill)
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(title)
                        .dsFont(.rowTitle)
                        .foregroundColor(DS.Color.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let subtitle {
                        Text(subtitle)
                            .dsFont(.subtitle)
                            .foregroundColor(subtitleGold ? DS.Color.accent : DS.Color.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if differs { AdminDiffersMark() }
                }
                Spacer(minLength: DS.Spacing.xs)
                DSChevron()
            }
            .padding(.horizontal, DSNoticeMetrics.paddingH)
            .padding(.vertical, DS.Spacing.sm)
            .frame(maxWidth: .infinity, minHeight: subtitle == nil && !differs ? DS.Hub.rowMinHeight : DS.Hub.rowMinHeightTwoLines,
                   alignment: .leading)
            .contentShape(Rectangle())
            .dsGroupedRow(position, radius: DS.Hub.cardRadius, dividerInset: 0)
        ), accessibilityLabel: [title, subtitle, differs ? AdminPermissionsLogic.differsText : nil]
            .compactMap { $0 }.joined(separator: L10n.t("، ", ", ")))
    }
}

/// صفّ بمفتاح تشغيل: رأس قسم (مربّعه) أو بند (مُزاح تحت نصّ رأسه). العنوان يلتفّ والمفتاح في طرف الصفّ (والخط الكبير كذلك)
private struct AdminPermissionSwitchRow: View {
    let title: String
    let isHeader: Bool
    var square: (icon: String, fill: Color)? = nil
    let isOn: Bool
    let canToggle: Bool
    /// أمّه مشغّلة — false: رمادي مطفأ «مخفية مع القسم»
    var parentOn: Bool = true
    var differs: Bool = false
    var hiddenLine: Bool = false
    /// سطر رمادي تحت العنوان: «لا يملكها دور المراقب» (المفتاح معطّل مطفأ) أو «تظهر في «التطبيق والنظام»»
    var note: String? = nil
    var saving: Bool = false
    var failed: Bool = false
    let position: DSGroupPosition
    let set: (Bool) -> Void
    var retry: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            HStack(spacing: DS.Spacing.sm) {
                if let square {
                    AdminPermissionsSquareView(icon: square.icon, fill: isOn ? square.fill : DS.Color.slateFill)
                }
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(title)
                        .dsFont(isHeader ? .rowTitle : .body)
                        .foregroundColor(parentOn ? DS.Color.textPrimary : DS.Color.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let note {
                        Text(note)
                            .dsFont(.subtitle)
                            .foregroundColor(DS.Color.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if differs { AdminDiffersMark() }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityHidden(true)
                if saving {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityLabel(L10n.t("جارٍ الحفظ", "Saving"))
                }
                AdminOnOffSwitch(title: title, isOn: isOn, canToggle: canToggle, parentOn: parentOn,
                                 onWord: AdminRolesEditorLogic.allowedWord, offWord: AdminRolesEditorLogic.notAllowedWord,
                                 set: set)
                    .accessibilityLabel(Text(verbatim: AdminPermissionsLogic.spoken(title, on: parentOn && isOn,
                                                                                   differs: differs, note: note)))
                    .accessibilityValue(Text(""))
            }
            .padding(.leading, isHeader ? 0 : DS.Hub.iconSquare + DS.Spacing.sm)
            if hiddenLine {
                Text(AdminRolesEditorLogic.hiddenWithAreaText)
                    .dsFont(.subtitle)
                    .foregroundColor(DS.Color.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, DS.Hub.iconSquare + DS.Spacing.sm)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if failed {
                Button(action: retry) {
                    Text(AdminRolesEditorLogic.notSaved)
                        .dsFont(.subtitle)
                        .foregroundColor(DS.Color.error)
                        .frame(maxWidth: .infinity, minHeight: DS.Icon.tapTarget, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, DSNoticeMetrics.paddingH)
        .padding(.vertical, DS.Spacing.sm)
        .frame(maxWidth: .infinity, minHeight: DS.Hub.rowMinHeight, alignment: .leading)
        .dsGroupedRow(position, radius: DS.Hub.cardRadius, dividerInset: 0,
                      highlight: isHeader ? DS.Hub.accessHeaderFill : nil)
        .accessibilityElement(children: .contain)
    }
}

/// سطر رمادي بعرض الصفحة — «الإطفاء يخفي القسم…» تحت العنوان، و«يصله التغيير…» آخر (أ)
private struct AdminPermissionsGreyLine: View {
    let text: String

    var body: some View {
        Text(text)
            .dsFont(.subtitle)
            .foregroundColor(DS.Color.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// حالة صفّ أثناء الحفظ وبعد فشله — المشترك بين الصفحتين
private struct AdminPermissionsSaveState {
    /// القيمة المختارة حتى يصل الردّ
    var pending: [String: Bool] = [:]
    /// الصفّ الذي يُحفظ الآن — الباقي معطّل
    var saving: String?
    /// آخر فشل: الصفّ والقيمة المطلوبة
    var failure: (key: String, on: Bool)?
}

// MARK: - (أ) «صلاحيات فلان»

struct AdminMemberPermissionsPage: View {
    typealias Logic = AdminPermissionsLogic
    typealias E = AdminRolesEditorLogic

    let memberId: UUID
    @ObservedObject var store: AdminPermissionsStore
    /// يُمرَّر إليه عند الفتح من (ب) — مفتاح القسم
    var scrollTo: String? = nil
    @EnvironmentObject private var authVM: AuthViewModel
    @EnvironmentObject private var memberVM: MemberViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var state = AdminPermissionsSaveState()
    @State private var roleChangeTarget: FamilyMember?
    @State private var confirmReset = false
    @State private var resetting = false
    @State private var resetFailed = false
    @State private var scrolled = false

    /// العضو (نفسك بدورك المعروض في تجربة دور)
    private var member: FamilyMember? {
        if memberId == authVM.currentUser?.id { return authVM.currentUser }
        return memberVM.member(byId: memberId)
    }

    private var role: E.Role? { E.Role(userRole: member?.role) }
    private var isSelf: Bool { memberId == authVM.currentUser?.id }
    /// المالك يعدّل غيره من الفريق بعد وصول البيانات
    private var canEdit: Bool { authVM.canManageRoles && !isSelf && role != nil && store.load.canSave }
    private var name: String { Logic.twoNames(member?.displayFullName ?? "") }

    var body: some View {
        AdminPage(header: header, content: AnyView(content))
            .dsCenterBox(item: $roleChangeTarget) { target in
                ChangeRoleSheet(member: target) { newRole in changeRole(target, to: newRole) }
                    .environmentObject(authVM)
                    .environmentObject(memberVM)
            }
            .dsAlert(Logic.resetConfirmTitle, isPresented: $confirmReset) {
                Button(L10n.t("إلغاء", "Cancel"), role: .cancel) {}
                Button(Logic.resetVerb, role: .destructive) { reset() }
            } message: {
                Text(Logic.resetConfirmMessage(name, role?.title ?? ""))
            }
            .task { await store.startIfNeeded() }
            .debugStackProbe("AdminMemberPermissionsPage", limitKB: DebugStackLimit.page)
    }

    private var header: AdminPageHeader {
        AdminPageHeader(title: Logic.memberPageTitle(name),
                        subtitle: Logic.memberPageSubtitle(role?.title ?? ""),
                        readOnly: !authVM.canManageRoles)
    }

    private var content: some View {
        ScrollViewReader { proxy in
            VStack(alignment: .leading, spacing: DS.Hub.stackSpacing) {
                AdminPermissionsGreyLine(text: Logic.clarityLine)
                switch store.load {
                case .loading:
                    AdminPageStateCard(.loading(L10n.t("جارٍ تحميل الصلاحيات…", "Loading permissions…"), rows: 6))
                case .failed:
                    AdminPermissionsFailedCard(title: Logic.memberPageTitle(name)) { Task { await store.fetch() } }
                case .loaded:
                    if let role {
                        if authVM.canManageRoles && !isSelf { roleCard(role) }
                        VStack(alignment: .leading, spacing: DS.Hub.sectionHeadingGap) {
                            AdminSectionLabel(title: Logic.sectionsLabel)
                            ForEach(E.sections, id: \.self) { area in
                                sectionCard(area, role: role).id(area)
                            }
                        }
                        if authVM.canManageRoles && !isSelf { resetButton }
                        AdminPermissionsGreyLine(text: Logic.memberFooterLine)
                    } else {
                        DSNoteCard(L10n.t("لم يعد في فريق الإدارة.", "No longer on the admin team."), icon: "person.fill.xmark")
                            .adminCard()
                    }
                }
                AdminRolesNote(icon: "lock", text: Logic.ownerOnlyFooter)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .onAppear { scroll(proxy) }
            .onChange(of: store.load) { _ in scroll(proxy) }
        }
    }

    /// يمرّر إلى قسم (ب) مرة واحدة بعد وصول البيانات
    private func scroll(_ proxy: ScrollViewProxy) {
        guard let scrollTo, !scrolled, store.load == .loaded else { return }
        scrolled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            withAnimation(DS.Anim.smooth) { proxy.scrollTo(scrollTo, anchor: .top) }
        }
    }

    // MARK: «تغيير الدور» (المالك)

    private func roleCard(_ role: E.Role) -> some View {
        let member = member
        return AdminSectionCard(spacing: 0) {
            AdminRowsCardBody {
                AdminTapWrap(tap: .action { roleChangeTarget = member }, feel: .row, label: AnyView(
                    HStack(spacing: DS.Spacing.sm) {
                        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                            Text(Logic.changeRole)
                                .dsFont(.body)
                                .foregroundColor(DS.Color.textPrimary)
                            Text(role.title)
                                .dsFont(.subtitle)
                                .foregroundColor(DS.Color.textTertiary)
                        }
                        Spacer(minLength: DS.Spacing.xs)
                        DSChevron()
                    }
                    .padding(.vertical, DS.Spacing.xs)
                    .frame(minHeight: DS.Hub.rowMinHeightTwoLines)
                    .contentShape(Rectangle())
                ), accessibilityLabel: Logic.changeRole + L10n.t("، ", ", ") + role.title)
            }
        }
    }

    private func changeRole(_ target: FamilyMember, to newRole: FamilyMember.UserRole) {
        if DebugAdminProbe.dryRun("update_member_role \(target.id) → \(newRole.rawValue)") { return }
        Task {
            await memberVM.updateMemberRole(memberId: target.id, newRole: newRole)
            // تغيّر الدور يمسح استثناءاته على السيرفر — من جديد، وخارج الفريق لا صفحة له
            await store.fetch()
            if ![.admin, .monitor, .supervisor].contains(newRole) { dismiss() }
        }
    }

    // MARK: القسم وبنوده

    private func sectionCard(_ area: String, role: E.Role) -> some View {
        let rows = E.rows(inSection: area)
        let roleLv = store.roleLevels(role)
        let o = store.overrides(for: memberId)
        let areaOn = value(rows[0], roleLv: roleLv, o: o)
        return VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                switchRow(row, area: area, areaOn: areaOn, role: role, roleLv: roleLv, o: o,
                          position: DSGroupPosition(index: index, count: rows.count))
            }
        }
    }

    /// المعروض: المختار حتى يصل الردّ، وإلا قيمته الفعلية (الاستثناء وإلا الدور؛ «النظام» بخانتيه)
    private func value(_ row: E.Row, roleLv: Logic.Levels, o: Logic.Overrides) -> Bool {
        if let p = state.pending[row.id] { return p }
        return Logic.rowValue(row, role: roleLv, overrides: o)
    }

    private func switchRow(_ row: E.Row, area: String, areaOn: Bool, role: E.Role, roleLv: Logic.Levels,
                           o: Logic.Overrides, position: DSGroupPosition) -> some View {
        // ما لا يملكه دوره: مطفأ معطّل و«لا يملكها دور المراقب» (المنتقد ٢)
        let owned = E.roleCanUse(row, role)
        let on = owned && value(row, roleLv: roleLv, o: o)
        let hidden = E.hiddenWithArea(row, areaOn: areaOn)
        return AdminPermissionSwitchRow(
            title: row.title, isHeader: row.isHeader,
            square: row.isHeader ? AdminPermissionsSquare.look(area) : nil,
            isOn: on,
            canToggle: E.editable(row, canManage: canEdit, hiddenWithArea: hidden, roleCanUse: owned)
                && state.saving == nil && !resetting,
            parentOn: !hidden,
            differs: owned && state.pending[row.id] == nil && Logic.rowDiffers(row, role: roleLv, overrides: o),
            hiddenLine: E.showsHiddenLine(row, on: on),
            note: E.note(row, role: role),
            saving: state.saving == row.id,
            failed: state.failure?.key == row.id,
            position: position,
            set: { choose($0, row: row, role: role) },
            retry: { if let f = state.failure, f.key == row.id { choose(f.on, row: row, role: role) } })
    }

    private func choose(_ on: Bool, row: E.Row, role: E.Role) {
        guard canEdit, state.saving == nil, E.roleCanUse(row, role) else { return }
        state.failure = nil
        state.pending[row.id] = on
        state.saving = row.id
        Task {
            // خانة واحدة، و«النظام» خانتاه معاً (null لما يساوي دوره)
            let ok = await store.writeMemberRow(memberId, row, on: on, role: role)
            state.pending[row.id] = nil
            state.saving = nil
            if !ok {
                state.failure = (row.id, on)
                UIAccessibility.post(notification: .announcement, argument: E.notSaved)
            }
        }
    }

    // MARK: «إرجاع لصلاحيات الدور»

    private var resetButton: some View {
        let hasOverrides = !store.overrides(for: memberId).cells.isEmpty
        return VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            DSButton(Logic.resetButton, icon: "arrow.uturn.backward", role: .cancel, isLoading: resetting) {
                confirmReset = true
            }
            .disabled(!hasOverrides || !canEdit || state.saving != nil || resetting)
            if resetFailed {
                Button { reset() } label: {
                    Text(E.notSaved)
                        .dsFont(.subtitle)
                        .foregroundColor(DS.Color.error)
                        .frame(maxWidth: .infinity, minHeight: DS.Icon.tapTarget, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// كل استثناءاته خانةً خانة (null لكل واحدة — لا كتابة جماعية)
    private func reset() {
        guard canEdit, !resetting else { return }
        resetting = true
        resetFailed = false
        Task {
            var ok = true
            for cell in store.overrides(for: memberId).cells {
                if !(await store.writeMember(memberId, group: cell.group, key: cell.key, value: nil)) { ok = false; break }
            }
            resetting = false
            resetFailed = !ok
            if !ok { UIAccessibility.post(notification: .announcement, argument: E.notSaved) }
        }
    }
}

// MARK: - (ب) «<اسم القسم>»

struct AdminSectionPermissionsPage: View {
    typealias Logic = AdminPermissionsLogic
    typealias E = AdminRolesEditorLogic

    let area: String
    @ObservedObject var store: AdminPermissionsStore
    @EnvironmentObject private var authVM: AuthViewModel
    @EnvironmentObject private var memberVM: MemberViewModel
    @State private var state = AdminPermissionsSaveState()
    @State private var showPicker = false
    @State private var pickerSearch = ""
    @State private var picked: FamilyMember?
    @State private var openPicked = false

    private var title: String { E.sectionTitle(area) }
    private var canEdit: Bool { authVM.canManageRoles && store.load.canSave }

    var body: some View {
        AdminPage(header: AdminPageHeader(title: title, subtitle: Logic.sectionPageSubtitle,
                                          readOnly: !authVM.canManageRoles),
                  content: AnyView(content))
            .dsTallBox(isPresented: $showPicker, onDismiss: { pickerSearch = "" }) {
                DSMemberPickerBox(
                    title: L10n.t("إضافة استثناء لعضو", "Add an exception for a member"),
                    subtitle: title,
                    icon: "person.badge.key.fill",
                    candidates: staff,
                    search: $pickerSearch,
                    emptyTitle: L10n.t("لا يوجد أعضاء في فريق الإدارة", "No admin team members"),
                    onPick: { member in
                        showPicker = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                            picked = member
                            openPicked = true
                        }
                    },
                    onCancel: { showPicker = false })
            }
            .navigationDestination(isPresented: $openPicked) {
                if let picked {
                    AdminMemberPermissionsPage(memberId: picked.id, store: store, scrollTo: area)
                        .adminBackTitle(title)
                        .adminArea(.team)
                }
            }
            .task { await store.startIfNeeded() }
            .debugStackProbe("AdminSectionPermissionsPage", limitKB: DebugStackLimit.page)
    }

    private var staff: [FamilyMember] {
        AdminPermissionsStore.staff(memberVM.allMembers, viewer: authVM.currentUser, viewerIsOwner: authVM.canManageRoles)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: DS.Hub.stackSpacing) {
            AdminPermissionsGreyLine(text: Logic.clarityLine)
            switch store.load {
            case .loading:
                AdminPageStateCard(.loading(L10n.t("جارٍ تحميل الصلاحيات…", "Loading permissions…"), rows: 6))
            case .failed:
                AdminPermissionsFailedCard(title: title) { Task { await store.fetch() } }
            case .loaded:
                VStack(alignment: .leading, spacing: DS.Hub.sectionHeadingGap) {
                    AdminSectionLabel(title: Logic.byRoleLabel)
                    byRoleCard
                }
                exceptions
            }
            AdminRolesNote(icon: "lock", text: Logic.ownerOnlyFooter)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: «حسب الدور»

    /// لكل دور صفّ القسم، وبنوده تحته حين يكون مشغّلاً
    private var byRoleCard: some View {
        let rows = E.rows(inSection: area)
        let header = rows[0]
        let items = Array(rows.dropFirst())
        var lines: [(role: E.Role, row: E.Row)] = []
        for role in E.Role.allCases {
            lines.append((role, header))
            if roleValue(role, header) { lines += items.map { (role, $0) } }
        }
        let counts = roleCounts
        return VStack(spacing: 0) {
            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                roleRow(line.role, line.row, count: counts[line.role] ?? 0,
                        position: DSGroupPosition(index: index, count: lines.count))
            }
        }
    }

    /// فريق كل دور النشط (بلا حسابات التجربة) — رقم رأسه «المدير — كل المدراء (N)»، للمالك وللمطّلع سواء
    private var roleCounts: [E.Role: Int] {
        let active = AdminPermissionsStore.staff(memberVM.allMembers, viewer: nil, viewerIsOwner: true)
        var out: [E.Role: Int] = [:]
        for m in active { if let r = E.Role(userRole: m.role) { out[r, default: 0] += 1 } }
        return out
    }

    /// المعروض: المختار حتى يصل الردّ، وإلا قيمة الدور («النظام» بخانتيه)
    private func roleValue(_ role: E.Role, _ row: E.Row) -> Bool {
        if let p = state.pending[E.stateKey(role, row)] { return p }
        let lv = store.roleLevels(role)
        return E.isOn(row) { lv.value($0.group, $0.key) ?? false }
    }

    private func roleRow(_ role: E.Role, _ row: E.Row, count: Int, position: DSGroupPosition) -> some View {
        let key = E.stateKey(role, row)
        // ما لا يملكه الدور: مطفأ معطّل و«لا يملكها دور المراقب» (المنتقد ٢)
        let owned = E.roleCanUse(row, role)
        return AdminPermissionSwitchRow(
            title: row.isHeader ? role.headerTitle(count: count) : row.title,
            isHeader: row.isHeader,
            square: row.isHeader ? AdminPermissionsSquare.roleLook(role.userRole) : nil,
            isOn: owned && roleValue(role, row),
            canToggle: E.editable(row, canManage: canEdit, roleCanUse: owned) && state.saving == nil,
            note: E.note(row, role: role),
            saving: state.saving == key,
            failed: state.failure?.key == key,
            position: position,
            set: { choose($0, role: role, row: row) },
            retry: { if let f = state.failure, f.key == key { choose(f.on, role: role, row: row) } })
    }

    private func choose(_ on: Bool, role: E.Role, row: E.Row) {
        guard canEdit, state.saving == nil, E.roleCanUse(row, role), on != roleValue(role, row) else { return }
        let key = E.stateKey(role, row)
        state.failure = nil
        state.pending[key] = on
        state.saving = key
        Task {
            // خانة واحدة، و«النظام» خانتاه معاً بالترتيب الآمن
            let ok = await store.writeRoleRow(role, row, on: on)
            state.pending[key] = nil
            state.saving = nil
            if !ok {
                state.failure = (key, on)
                UIAccessibility.post(notification: .announcement, argument: E.notSaved)
            }
        }
    }

    // MARK: «استثناء لعضو معيّن»

    @ViewBuilder
    private var exceptions: some View {
        let team = staff
        // من يختلف عن دوره في هذا القسم فقط — استثناء كل قيمه مثل دوره لا يُذكر (المنتقد ٢)
        let ids = Logic.membersWithOverrides(inSection: area, members: team.map { $0.id.uuidString.lowercased() },
                                             roles: store.roles(of: team), overrides: store.overrides)
        let members = ids.compactMap { id in team.first { $0.id.uuidString.lowercased() == id } }
        let owner = authVM.canManageRoles
        if owner || !members.isEmpty {
            let count = members.count + (owner ? 1 : 0)
            VStack(alignment: .leading, spacing: DS.Hub.sectionHeadingGap) {
                AdminSectionLabel(title: Logic.exceptionsLabel)
                VStack(spacing: 0) {
                    ForEach(Array(members.enumerated()), id: \.element.id) { index, member in
                        let role = E.Role(userRole: member.role)
                        AdminPermissionsDoorRow(
                            square: AdminPermissionsSquare.roleLook(member.role),
                            title: Logic.twoNames(member.displayFullName) + (role.map { " · " + $0.title } ?? ""),
                            subtitle: role.map { Logic.diffLine(section: area, role: store.roleLevels($0), roleKind: $0,
                                                                overrides: store.overrides(for: member.id)) },
                            differs: false, subtitleGold: true,
                            position: DSGroupPosition(index: index, count: count),
                            page: { [store, area] in
                                AnyView(AdminMemberPermissionsPage(memberId: member.id, store: store, scrollTo: area))
                            })
                    }
                    if owner {
                        addRow(position: DSGroupPosition(index: count - 1, count: count))
                    }
                }
            }
        }
    }

    private func addRow(position: DSGroupPosition) -> some View {
        Button { showPicker = true } label: {
            Text(Logic.addException)
                .dsFont(.rowTitle)
                .foregroundColor(canEdit ? DS.Color.primary : DS.Color.textTertiary)
                .frame(maxWidth: .infinity, minHeight: DS.Hub.rowMinHeight, alignment: .leading)
                .padding(.horizontal, DSNoticeMetrics.paddingH)
                .padding(.vertical, DS.Spacing.xs)
                .contentShape(Rectangle())
                .dsGroupedRow(position, radius: DS.Hub.cardRadius, dividerInset: 0)
        }
        .buttonStyle(AdminRowPressStyle())
        .disabled(!canEdit)
    }
}
