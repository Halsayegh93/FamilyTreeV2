import Combine
import Supabase
import SwiftUI

// MARK: - «المكرر والأخطاء» (طلب المالك ٢٠٢٦-١١-٢٧ «ابيك في قسم العائلة توريني قسم المكرر او الاخطاء»)
//
// صفّ ظاهر في جذر «العائلة» تحت «يحتاج مراجعتك» (`AdminIssuesRow`، يختفي حين لا شيء) يفتح هذه الصفحة بثلاث قوائم:
//  ١) «أسماء مكررة» — نفس الأب ونفس الاسم الأول بعد التطبيع (`AdminDuplicateNames`)، شجرة الرجال للجميع وشجرة النساء للمالك
//     والمدير (من يرى النساء في «العائلة»). المجموعة صفّ: الاسم · «أبناء فلان»/«بنات فلان» (شجرة النساء) · كل شخص باسمه الكامل (سطران) وسطر فرق (عدد الأبناء ·
//     الزوج للمرأة · «أُضيف في …») ثم (سنة الميلاد · «له حساب» ·
//     «متوفى») يفتح ورقة العضو (`AdminMemberSheet`) أو مربّع المرأة (`WomanDetailSheet`). «ليسا مكرّرين» على السيرفر للمالك والمدير
//     (`AdminDuplicateDismissStore` + `duplicate_dismissals`، محلي للمراقب؛ فشل الحفظ = تنبيه رسمي). «دمج» واحد أسفل
//     البطاقة بجانبه («خله دمج واحد»، المالك ٢٠٢٦-١١-٢٧؛ المالك والمدير) يفتح «أيّهما يبقى؟» — لا زرّ لحسابين، ولا حيث يرفض
//     السيرفر: متوفى وحيّ أو ميلادان متباعدان (`AdminMergeRules.plan`؛ `AdminMergeBox` + `merge_duplicate_members`).
//     و«حذف» بجانبه حين يكون فيها اسم لا يُفقد بحذفه شيء (بلا أبناء ولا زوج ولا حساب، وبياناته عند الآخر —
//     `AdminMergeRules.deleteCandidates`؛ `AdminDeleteDuplicateBox` بطريق الحذف الموجود، المالك ٢٠٢٦-١١-٢٧).
//  ٢) «مشكلات الشجرة» — الأنواع الخمسة بأعدادها، كلٌّ يفتح قائمتها الموجودة بأزرار إصلاحها
//     (`AdminReviewListPage(.problems, start: .problem(…))`).
//  ٣) «أرقام بدون أسماء» (المالك والمدير) — دخلوا برمز الدخول ولم يكملوا التسجيل: الرقم كاملاً · «سُجّل في …» · «الإشعارات
//     مفعّلة» (جهاز مسجّل في `device_tokens`) · اتصال وواتساب. لا حذف (تُحذف تلقائياً بعد ٣٠ يوماً).

/// «ليسا مكرّرين» — للمالك والمدير على السيرفر (`duplicate_dismissals`، 20261127250000): مشترك بينهما ويبقى بعد تغيير
/// الجهاز. المراقب (يرى شجرة الرجال) يبقى محلياً على جهازه (UserDefaults)، وكذلك الجميع ما دام الجدول لم يُرفع بعد.
/// المفتاح توقيع المجموعة (`AdminDuplicateNames.Group.signature`) — مكرّر جديد يغيّره فتعود المجموعة.
@MainActor
final class AdminDuplicateDismissStore: ObservableObject {
    static let shared = AdminDuplicateDismissStore()

    @Published private(set) var signatures: Set<String> = []
    /// فشل حفظ «ليسا مكرّرين» على السيرفر — الصفحة تعرض التنبيه (`AdminMergeRules.dismissFailedMessage`) ثم تمسحه
    @Published var failure: String?
    private var user: String?
    /// المالك والمدير والجدول موجود على السيرفر
    private var onServer = false
    private var serverMissing = false

    private static func key(_ user: String) -> String { "admin.duplicateDismissed.\(user)" }
    private static let table = "duplicate_dismissals"

    private struct Row: Codable { let group_key: String }

    /// عند فتح الصفحة: المالك والمدير يجلبون من السيرفر في كل مرة (تغييرات الآخر)، وغيرهم من الجهاز
    func activate(user id: UUID?, shared: Bool) {
        let u = id?.uuidString.lowercased() ?? ""
        let switched = u != user
        user = u
        onServer = shared && !serverMissing
        if onServer {
            if switched { signatures = [] }
            Task { await refresh() }
        } else if switched {
            loadLocal()
        }
    }

    func refresh() async {
        guard onServer else { return }
        do {
            let rows: [Row] = try await SupabaseConfig.client.from(Self.table).select("group_key").execute().value
            let loaded = Set(rows.map(\.group_key))
            if loaded != signatures { signatures = loaded }
        } catch {
            fallBackIfMissing(error)
            if !Log.isCancellation(error) { Log.fetchError("[Duplicates] dismissals load failed", error) }
        }
    }

    func dismiss(_ signature: String) {
        guard !signatures.contains(signature) else { return }
        signatures.insert(signature)
        guard onServer else { saveLocal(); return }
        Task {
            do {
                try await SupabaseConfig.client.from(Self.table)
                    .upsert(Row(group_key: signature), onConflict: "group_key", ignoreDuplicates: true)
                    .execute()
            } catch {
                Log.error("[Duplicates] dismiss failed: \(ErrorHelper.description(error))")
                fallBackIfMissing(error)
                if onServer {
                    // لا عودة صامتة: المجموعة ترجع ومعها تنبيه رسمي
                    signatures.remove(signature)
                    failure = AdminMergeRules.dismissFailedMessage
                } else {
                    saveLocal()
                }
            }
        }
    }

    /// «إعادة إظهار ما أخفيته» — المجموعات المخفية كلها (للمالك والمدير: عند الاثنين)
    func reset() {
        guard !signatures.isEmpty else { return }
        let keys = Array(signatures)
        signatures = []
        guard onServer else { saveLocal(); return }
        Task {
            do {
                try await SupabaseConfig.client.from(Self.table).delete().in("group_key", values: keys).execute()
            } catch {
                Log.error("[Duplicates] reset failed: \(ErrorHelper.description(error))")
                await refresh()
            }
        }
    }

    /// الجدول لم يُرفع بعد → التخزين المحلي كما كان
    private func fallBackIfMissing(_ error: Error) {
        guard ErrorHelper.isMissingTable(error, table: Self.table) else { return }
        serverMissing = true
        onServer = false
        loadLocal()
    }

    private func loadLocal() {
        let raw = UserDefaults.standard.string(forKey: Self.key(user ?? "")) ?? ""
        let loaded = Set(raw.split(separator: "\n").map(String.init))
        if loaded != signatures { signatures = loaded }
    }

    private func saveLocal() {
        guard let user else { return }
        UserDefaults.standard.set(signatures.sorted().joined(separator: "\n"), forKey: Self.key(user))
    }
}

/// ما تعرضه الصفحة ويعدّه صفّها — مكان واحد للحساب
@MainActor
struct AdminIssuesData {
    var men: [AdminDuplicateNames.Group] = []
    var women: [AdminDuplicateNames.Group] = []
    /// «أرقام بدون أسماء» (المالك والمدير فقط) — الأحدث أولاً
    var nameless: [UUID] = []
    /// «متزوجة بلا زوج مربوط» (من يرى شجرة النساء) — بنات العائلة `is_married` بلا `husband_id`
    var marriedNoHusband: [UUID] = []

    var duplicates: Int { men.count + women.count }

    /// - women: شجرة النساء (فارغة = لا تُحسب)
    /// - seesAll: المالك والمدير — شجرة النساء والأرقام
    static func make(members: [FamilyMember], women: [FamilyMember], accounts: AdminAccountsStore,
                     dismissed: Set<String>, seesAll: Bool) -> AdminIssuesData {
        var out = AdminIssuesData()
        let live = members.filter { $0.status != .deleted }
        out.men = AdminDuplicateNames.groups(live.map { .init(id: $0.id, parent: $0.fatherId, firstName: $0.firstName,
                                                               birth: $0.birthDate, added: created($0, accounts: accounts)) },
                                             dismissed: dismissed)
        guard seesAll else { return out }
        if !women.isEmpty {
            // عقد الرجال المنسوخة في شجرة النساء (معرّفها في `profiles`) مكانها شجرة الرجال
            let profileIds = Set(members.map(\.id))
            out.women = AdminDuplicateNames.groups(women.map { .init(id: $0.id, parent: $0.fatherId, firstName: $0.firstName,
                                                                     birth: $0.birthDate,
                                                                     added: $0.createdAt.flatMap(DateParsing.iso)) },
                                                   excluding: profileIds, dismissed: dismissed)
            out.marriedNoHusband = AdminMarriedNoHusband.ids(women.map(Self.woman), excluding: profileIds)
        }
        let review = AppConfigValues.shared.reviewAccountIds
        out.nameless = AdminDuplicateNames.nameless(members.map { m in
            .init(id: m.id, fullName: m.fullName, firstName: m.firstName, pending: m.status == .pending,
                  memberRole: m.role == .member || m.role == .pending, hasFather: m.fatherId != nil,
                  isReview: review.contains(m.id), hasLogin: hasLogin(m.id, accounts: accounts),
                  created: created(m, accounts: accounts))
        })
        return out
    }

    static func woman(_ m: FamilyMember) -> AdminMarriedNoHusband.Woman {
        .init(id: m.id, parent: m.fatherId, mother: m.motherId, isFemale: m.isFemale, isMarried: m.isMarried == true,
              husband: m.husbandId, firstName: m.firstName, fullName: m.fullName,
              sortOrder: m.sortOrder, added: m.createdAt.flatMap(DateParsing.iso))
    }

    /// السجلّ بلا اسم و«معلّق» يُنشأ عند الدخول برمز الدخول — وبعد وصول قوائم الحسابات يُشترط وجوده فيها
    static func hasLogin(_ id: UUID, accounts: AdminAccountsStore) -> Bool {
        guard accounts.loaded else { return true }
        return accounts.info(id) != nil || accounts.outsideSeen[id] != nil
    }

    static func created(_ m: FamilyMember, accounts: AdminAccountsStore) -> Date? {
        accounts.info(m.id)?.created ?? m.createdAt.flatMap(DateParsing.iso)
    }
}

// MARK: - صفّ «العائلة»

/// «المكرر والأخطاء» تحت بطاقة «يحتاج مراجعتك» بشكلها نفسه (`AdminMembersReviewRow`): مربّع الرمز · العنوان · السطر ·
/// حبّة العدد · السهم — بلون التنبيه الهادئ نفسه (لا أحمر: ليست أعطالاً عاجلة)
struct AdminIssuesRow: View {
    let count: Int
    let line: String
    @Environment(\.dynamicTypeSize) private var typeSize

    static var title: String { L10n.t("المكرر والأخطاء", "Duplicates & errors") }

    var body: some View {
        NavigationLink {
            AdminLazyPage {
                AnyView(AdminIssuesPage().adminBackTitle(AdminArea.family.title).adminArea(.family))
            }
        } label: {
            HStack(spacing: DS.Spacing.md) {
                Image(systemName: "person.2.badge.gearshape")
                    .dsGlyph(DS.Glyph.lg, weight: .medium)
                    .foregroundColor(DS.Color.warning)
                    .frame(width: DS.Icon.rowLarge, height: DS.Icon.rowLarge)
                    .background(RoundedRectangle(cornerRadius: DS.Hub.tileIconRadius, style: .continuous)
                        .fill(DS.Color.warning.opacity(DS.Opacity.tintFill)))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(Self.title)
                        .dsFont(.hubSection)
                        .foregroundColor(DS.Color.textPrimary)
                    Text(verbatim: line)
                        .dsFont(.subtitle)
                        .foregroundColor(DS.Color.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                    if typeSize.isAccessibilitySize {
                        pill.padding(.top, DS.Spacing.xs)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !typeSize.isAccessibilitySize { pill }
                Image(systemName: L10n.isArabic ? "chevron.left" : "chevron.right")
                    .dsGlyph(DS.Glyph.sm, weight: .semibold)
                    .foregroundColor(DS.Color.textTertiary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, DS.Hub.cardPadding)
            .padding(.vertical, DS.Spacing.smd)
            .frame(maxWidth: .infinity, minHeight: DS.Hub.familyReviewMinHeight, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(AdminMembersFramePressStyle(radius: DS.Hub.familyReviewRadius))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(Self.title): \(AdminNumberText.grouped(count))، \(line)"))
        .accessibilityHint(L10n.t("يفتح الأسماء المكررة ومشكلات الشجرة", "Opens duplicates and tree problems"))
        .accessibilityAddTraits(.isButton)
    }

    private var pill: some View {
        Text(verbatim: AdminNumberText.grouped(count))
            .dsFont(.badge)
            .monospacedDigit()
            .foregroundColor(DS.Color.warning)
            .lineLimit(1)
            .padding(.horizontal, DS.Spacing.smd)
            .frame(minHeight: DS.Hub.familyReviewPill)
            .background(Capsule().fill(DS.Color.warning.opacity(DS.Opacity.tintFill)))
            .fixedSize()
    }

    /// «أسماء مكررة · مشكلات الشجرة · أرقام بدون أسماء» — ما فيه أحد فقط
    static func line(duplicates: Int, problems: Int, nameless: Int, marriedNoHusband: Int = 0) -> String {
        var parts: [String] = []
        if duplicates > 0 { parts.append(L10n.t("أسماء مكررة \(duplicates)", "Duplicate names \(duplicates)")) }
        if problems > 0 { parts.append(L10n.t("مشكلات الشجرة \(problems)", "Tree problems \(problems)")) }
        if nameless > 0 { parts.append(L10n.t("أرقام بدون أسماء \(nameless)", "Numbers without names \(nameless)")) }
        if marriedNoHusband > 0 {
            parts.append(L10n.t("متزوجة بلا زوج \(marriedNoHusband)", "Married, no husband \(marriedNoHusband)"))
        }
        return parts.joined(separator: " · ")
    }
}

// MARK: - الصفحة

struct AdminIssuesPage: View {
    @EnvironmentObject private var authVM: AuthViewModel
    @EnvironmentObject private var memberVM: MemberViewModel
    @EnvironmentObject private var appSettingsVM: AppSettingsViewModel
    @ObservedObject private var accounts = AdminAccountsStore.shared
    @ObservedObject private var sons = DaughterSonsIndex.shared
    @ObservedObject private var dismissed = AdminDuplicateDismissStore.shared
    /// «الإشعارات مفعّلة» = جهاز مسجّل برمز صالح في `device_tokens` (لا فئة الاستخدام)
    @ObservedObject private var devices = AdminDeviceReachStore.shared
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var index = AdminMembersIndex.empty
    /// مدخلات آخر بناء — نداء بلا تغيير لا يعيد البناء (Sentry FAMILYTREE-B: كل `onChange` و`reload` كان يعيد بناء القوائم
    /// كلها على الخيط الرئيسي، وتغيّر الحسابات يطلق اثنين معاً)
    @State private var builtKey: RebuildKey?
    /// يزيد مع كل وصول لشجرة النساء (جزء من المفتاح)
    @State private var womenVersion = 0
    @State private var data = AdminIssuesData()
    @State private var women: [FamilyMember] = WomenStore.cache
    @State private var sheet: AdminMemberSheetContext?
    @State private var selectedWoman: FamilyMember?
    /// عدد الأبناء لكل معرّف (شجرة الرجال بالأب، شجرة النساء بالأصل أو الأم) — يفرّق بين المكرّرين
    @State private var menChildren: [UUID: Int] = [:]
    @State private var womenChildren: [UUID: Int] = [:]
    /// «دمج» — الاسم الذي يُحذف ومن يمكن الدمج فيه (`AdminMergeBox`)
    @State private var merge: AdminMergeContext?
    /// «حذف» الاسم الفارغ — المرشّحون (`AdminDeleteDuplicateBox`)
    @State private var deleteBox: AdminDeleteDuplicateContext?
    /// «متزوجة بلا زوج مربوط» مفتوحة؟ — تبدأ من حال الجلسة (`AdminMarriedFold.isOpen`)
    @State private var marriedOpen = AdminMarriedFold.isOpen

    init() {}

    // حارس المكدس: الصفحة والمربّعات طبقات خلف `AnyView`
    var body: some View {
        AnyView(page)
            .debugStackProbe("AdminIssuesPage")
    }

    private var page: some View {
        AdminPage(header: header, content: AnyView(content))
            .adminArea(.family)
            .dsTallBox(item: $sheet) { context in
                AdminMemberSheet(ids: context.ids, start: context.start)
            }
            .modifier(AdminWomanDetailCover(woman: $selectedWoman, women: women, me: authVM.currentUser,
                                            canEdit: authVM.canEditMembers && authVM.adminCanEdit(.family),
                                            canDelete: authVM.canDeleteMembers && authVM.adminCanEdit(.family),
                                            canAnnounceDeath: authVM.isAdmin, canModerate: authVM.canModerate,
                                            onChanged: { await loadWomen(force: true) }))
            .dsCenterBox(item: $merge) { context in
                AdminMergeBox(context: context, onMerged: { await reload(force: true) }, onClose: { merge = nil })
            }
            .dsCenterBox(item: $deleteBox) { context in
                AdminDeleteDuplicateBox(context: context, check: { await deleteExtrasCheck($0) },
                                        perform: { await deleteDuplicate($0) }, onClose: { deleteBox = nil })
            }
            .refreshable { await reload(force: true) }
            .task { await reload(force: false) }
            .onChange(of: memberVM.membersVersion) { _ in rebuild() }
            .onChange(of: accounts.accounts) { _ in rebuild() }
            .onChange(of: accounts.loaded) { _ in rebuild() }
            .onChange(of: sons.ids) { _ in rebuild() }
            .onChange(of: dismissed.signatures) { _ in rebuild() }
            .dsAlert(L10n.t("تعذّر الحفظ", "Couldn't save"),
                     isPresented: Binding(get: { dismissed.failure != nil }, set: { if !$0 { dismissed.failure = nil } })) {
                Button(L10n.t("حسناً", "OK"), role: .cancel) { dismissed.failure = nil }
            } message: {
                Text(verbatim: L10n.t(dismissed.failure ?? AdminMergeRules.dismissFailedMessage,
                                      "Couldn't save “Not duplicates”. Check your connection and try again."))
            }
    }

    private var seesAll: Bool { authVM.isAdmin }
    private var canEdit: Bool { authVM.canEditMembers && authVM.adminCanEdit(.family) }
    /// «دمج» للمالك والمدير (السيرفر يرفض غيرهما)
    private var canMerge: Bool { authVM.isAdmin && authVM.adminCanEdit(.family) }
    /// «حذف» الاسم الفارغ — صلاحية حذف الأعضاء، وشجرة النساء محمّلة (لعدّ البنات والزوجات)
    private var canDeleteEmpty: Bool { authVM.canDeleteMembers && authVM.adminCanEdit(.family) && !women.isEmpty }

    private var header: AdminPageHeader {
        AdminPageHeader(title: AdminIssuesRow.title,
                        subtitle: L10n.t("أسماء مكررة تحت الأب نفسه، ومشكلات في الشجرة، ومتزوجات بلا زوج مربوط، وأرقام لم تكمل التسجيل",
                                         "Same name under one father, tree problems, married women with no husband linked, and numbers that didn't finish signing up"),
                        readOnly: !authVM.adminCanEdit(.family))
    }

    private func reload(force: Bool) async {
        dismissed.activate(user: authVM.currentUser?.id, shared: authVM.isAdmin)
        if memberVM.allMembers.isEmpty || force { await memberVM.fetchAllMembers(force: force) }
        rebuild()
        await sons.refresh()
        await accounts.refresh(force: force)
        if seesAll {
            await loadWomen(force: force)
            await devices.refresh(force: force)
        }
        rebuild()
    }

    private func loadWomen(force: Bool) async {
        if !force, !women.isEmpty { return }
        do {
            women = try await WomenStore.fetch()
            womenVersion += 1
            rebuild()
        } catch {
            if !Log.isCancellation(error) { Log.fetchError("[AdminIssuesPage] women tree load failed", error) }
        }
    }

    struct RebuildKey: Equatable {
        let membersVersion: Int
        let members: Int
        let accountsLoaded: Bool
        let accounts: [UUID: AdminAccountInfo]
        let outsideSeen: Set<UUID>
        let sons: Set<UUID>
        let dismissed: Set<String>
        let women: Int
        let seesAll: Bool
        let review: Set<UUID>
    }

    private func rebuild() {
        let key = RebuildKey(membersVersion: memberVM.membersVersion, members: memberVM.allMembers.count,
                             accountsLoaded: accounts.loaded, accounts: accounts.accounts,
                             outsideSeen: Set(accounts.outsideSeen.keys), sons: sons.ids,
                             dismissed: dismissed.signatures, women: womenVersion, seesAll: seesAll,
                             review: AppConfigValues.shared.reviewAccountIds)
        guard key != builtKey || memberVM.allMembers.isEmpty else { return }
        builtKey = key
        let names = appSettingsVM
        // الصفحة تقرأ من الفهرس الأعداد وحدها («مشكلات الشجرة» و`built`) — بلا ترتيب ولا نصّ بحث
        index = AdminMembersIndex.build(members: memberVM.allMembers, accounts: accounts.accounts,
                                        accountsReady: accounts.loaded, daughterSons: sons.ids, countsOnly: true,
                                        branchName: { names.branchName(for: $0) })
        data = AdminIssuesData.make(members: memberVM.allMembers, women: women, accounts: accounts,
                                    dismissed: dismissed.signatures, seesAll: seesAll)
        var men: [UUID: Int] = [:]
        for m in memberVM.allMembers where m.status != .deleted {
            if let f = m.fatherId { men[f, default: 0] += 1 }
        }
        menChildren = men
        var wc: [UUID: Int] = [:]
        for w in women {
            for parent in Set([w.fatherId, w.motherId].compactMap { $0 }) { wc[parent, default: 0] += 1 }
        }
        womenChildren = wc
    }

    // MARK: المحتوى

    private var content: some View {
        VStack(alignment: .leading, spacing: DS.Hub.sectionGap) {
            if memberVM.membersLoadFailed && memberVM.allMembers.isEmpty {
                AdminPageStateCard(.error(L10n.t("تعذّر تحميل الأعضاء", "Couldn't load members"),
                                          message: L10n.t("تحقّق من اتصالك وحاول مرة أخرى", "Check your connection and try again"),
                                          retry: { Task { await reload(force: true) } }))
            } else if !index.built {
                AdminPageStateCard(.loading(L10n.t("جارٍ تحميل القوائم…", "Loading the lists…"), rows: 5))
            } else {
                AnyView(duplicatesSection)
                AnyView(problemsSection)
                if seesAll { AnyView(marriedSection) }
                if seesAll { AnyView(namelessSection) }
            }
        }
    }

    // MARK: ١) أسماء مكررة

    private var duplicatesSection: some View {
        let groups = data.men.map { ($0, false) } + data.women.map { ($0, true) }
        return VStack(alignment: .leading, spacing: DS.Hub.sectionHeadingGap) {
            AdminSectionLabel(title: L10n.t("أسماء مكررة", "Duplicate names"),
                              trailing: groups.isEmpty ? nil : AdminNumberText.grouped(groups.count))
            if groups.isEmpty {
                emptyLine(L10n.t("لا أسماء مكررة تحت أب واحد", "No repeated names under one father"))
            } else if seesAll && !women.isEmpty {
                // الرجال والنساء قسمان كقائمة «العائلة» (طلب المالك ٢٠٢٦-١١-٣٠ «كل شي بالعائلة يكون على هذا الطريقة»)
                ForEach([false, true], id: \.self) { inWomen in
                    let part = inWomen ? data.women : data.men
                    AdminSectionLabel(title: inWomen ? L10n.t("النساء", "Women") : L10n.t("الرجال", "Men"),
                                      trailing: AdminNumberText.grouped(part.count))
                    if part.isEmpty {
                        emptyLine(L10n.t("لا أسماء مكررة", "No repeated names"))
                    } else {
                        ForEach(part, id: \.id) { group in
                            AnyView(groupCard(group, inWomen: inWomen))
                        }
                    }
                }
            } else {
                ForEach(groups, id: \.0.id) { group, inWomen in
                    AnyView(groupCard(group, inWomen: inWomen))
                }
            }
            footnote(seesAll
                     ? L10n.t("«ليسا مكرّرين» يخفي المجموعة عند المالك والمدير، وتعود إن أُضيف شخص آخر بالاسم نفسه.",
                              "«Not duplicates» hides the group for the owner and admins; it returns if another person with the name is added.")
                     : L10n.t("«ليسا مكرّرين» يخفي المجموعة عندك أنت فقط، وتعود إن أُضيف شخص آخر بالاسم نفسه.",
                              "«Not duplicates» hides the group on your device only; it returns if another person with the name is added."))
            if !dismissed.signatures.isEmpty {
                Button {
                    dismissed.reset()
                } label: {
                    Text(L10n.t("إعادة إظهار ما أخفيته", "Show hidden groups again"))
                        .dsFont(.subtitle)
                        .foregroundColor(DS.Color.primary)
                        .frame(minHeight: DS.Icon.tapTarget)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func groupCard(_ group: AdminDuplicateNames.Group, inWomen: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.sm) {
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(verbatim: group.name)
                        .dsFont(.hubSection)
                        .foregroundColor(DS.Color.textPrimary)
                    Text(verbatim: fatherLine(group, inWomen: inWomen))
                        .dsFont(.subtitle)
                        .foregroundColor(DS.Color.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if inWomen {
                    AdminMemberTagPill(tag: AdminMemberTag(text: L10n.t("شجرة النساء", "Women's tree"), tone: .daughterSon))
                }
            }
            .padding(.bottom, DS.Spacing.sm)
            ForEach(Array(group.ids.enumerated()), id: \.element) { n, id in
                AdminRowDivider(inset: 0)
                AnyView(personRow(id, number: n + 1, in: group, inWomen: inWomen))
            }
            AdminRowDivider(inset: 0)
            HStack {
                Spacer(minLength: 0)
                AdminPillRow {
                    AdminPillButton(title: L10n.t("ليسا مكرّرين", "Not duplicates"), icon: "checkmark", style: .soft,
                                    height: DS.Hub.pillHeightCard) {
                        withAnimation(reduceMotion ? nil : DS.Anim.snappy) { dismissed.dismiss(group.signature) }
                    }
                    .accessibilityHint(seesAll ? L10n.t("يخفي هذه المجموعة عند المالك والمدير", "Hides this group for the owner and admins")
                                                : L10n.t("يخفي هذه المجموعة عندك أنت فقط", "Hides this group on your device only"))
                    // «دمج» واحد للبطاقة (لا على كل صفّ) — المربّع يسأل «أيّهما يبقى؟»
                    if canMerge, let plan = mergePlan(group, inWomen: inWomen) {
                        AdminPillButton(title: L10n.t(AdminMergeRules.buttonTitle, "Merge"), icon: "arrow.triangle.merge",
                                        style: .navy, height: DS.Hub.pillHeightCard) {
                            startMerge(group, plan: plan, inWomen: inWomen)
                        }
                        .accessibilityLabel(Text(verbatim: L10n.t("دمج «\(group.name)»", "Merge “\(group.name)”")))
                        .accessibilityHint(L10n.t("يسأل أيّهما يبقى، ثم يحذف المكرر وينقل ما يخصّه", "Asks which one stays, then removes the duplicate and moves what it has"))
                    }
                    // «حذف» بجانبه حين يكون في المجموعة اسم لا يُفقد بحذفه شيء
                    if canDeleteEmpty, case let ids = deleteCandidates(group, inWomen: inWomen), !ids.isEmpty {
                        AdminPillButton(title: L10n.t(AdminMergeRules.deleteButtonTitle, "Delete"), icon: "trash",
                                        style: .reject, height: DS.Hub.pillHeightCard) {
                            deleteBox = AdminDeleteDuplicateContext(
                                candidates: ids.map { mergePerson($0, in: group, inWomen: inWomen) }, signature: group.signature)
                        }
                        .accessibilityLabel(Text(verbatim: L10n.t("حذف المكرر الفارغ من «\(group.name)»", "Delete the empty duplicate of “\(group.name)”")))
                        .accessibilityHint(L10n.t("لا توجد بيانات تُفقد", "No data is lost"))
                    }
                }
            }
            .padding(.top, DS.Spacing.sm)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .adminCard()
    }

    private func personRow(_ id: UUID, number: Int, in group: AdminDuplicateNames.Group, inWomen: Bool) -> some View {
        let person = inWomen ? women.first { $0.id == id } : memberVM.member(byId: id)
        let tags = person.map { chips($0, inWomen: inWomen) } ?? []
        let facts = person.map { differences($0, inWomen: inWomen) } ?? []
        return AnyView(personButton(id, number: number, in: group, inWomen: inWomen, person: person, tags: tags, facts: facts))
    }

    private func personButton(_ id: UUID, number: Int, in group: AdminDuplicateNames.Group, inWomen: Bool,
                              person: FamilyMember?, tags: [AdminMemberTag], facts: [String]) -> some View {
        Button {
            open(id, in: group, inWomen: inWomen)
        } label: {
            HStack(spacing: DS.Spacing.md) {
                Text(verbatim: AdminNumberText.grouped(number))
                    .dsFont(.badge)
                    .monospacedDigit()
                    .foregroundColor(DS.Color.textSecondary)
                    .frame(width: DS.Icon.row, height: DS.Icon.row)
                    .background(Circle().fill(DS.Color.textTertiary.opacity(DS.Opacity.tintFill)))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text(verbatim: person?.fullName.isEmpty == false ? person!.fullName : group.name)
                        .dsFont(.hubRow)
                        .foregroundColor(DS.Color.textPrimary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    if !facts.isEmpty {
                        Text(verbatim: facts.joined(separator: " · "))
                            .dsFont(.subtitle)
                            .monospacedDigit()
                            .foregroundColor(DS.Color.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if !tags.isEmpty {
                        DSChipFlow(spacing: DS.Spacing.xs, lineSpacing: DS.Spacing.xs) {
                            ForEach(tags, id: \.text) { AdminMemberTagPill(tag: $0) }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                DSChevron()
            }
            .padding(.vertical, DS.Spacing.smd)
            .frame(minHeight: DS.Hub.rowMinHeightTwoLines)
            .contentShape(Rectangle())
        }
        .buttonStyle(AdminRowPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityHint(L10n.t("يفتح بيانات العضو", "Opens the member details"))
    }

    // MARK: دمج

    /// له حساب دخول؟ (شجرة النساء: مربوطة بحساب أو ملف في `profiles`)
    private func hasLogin(_ id: UUID, inWomen: Bool) -> Bool {
        if inWomen { return WomenStore.linkedUserByWoman[id] != nil || memberVM.member(byId: id) != nil }
        guard let m = memberVM.member(byId: id) else { return true }
        return accounts.info(id) != nil || m.status == .frozen
    }

    private func isStaff(_ id: UUID, inWomen: Bool) -> Bool {
        guard !inWomen, let role = memberVM.member(byId: id)?.role else { return false }
        return [.owner, .admin, .monitor, .supervisor].contains(role)
    }

    /// خطة «دمج» للبطاقة — nil = لا زرّ (حسابان، الإدارة، قبل وصول الحسابات، أو يرفض السيرفر كل زوج)
    private func mergePlan(_ group: AdminDuplicateNames.Group, inWomen: Bool) -> AdminMergeRules.Plan? {
        let login = Set(group.ids.filter { hasLogin($0, inWomen: inWomen) })
        let staff = Set(group.ids.filter { isStaff($0, inWomen: inWomen) })
        var facts: [UUID: AdminMergeRules.Facts] = [:]
        for gid in group.ids {
            guard let m = inWomen ? women.first(where: { $0.id == gid }) : memberVM.member(byId: gid) else { continue }
            facts[gid] = AdminMergeRules.Facts(deceased: m.isDeceased == true,
                                               birthYear: AdminMergeRules.year(fromBirthDate: m.birthDate))
        }
        return AdminMergeRules.plan(group: group.ids, hasLogin: login, staff: staff, facts: facts,
                                    accountsReady: inWomen || accounts.loaded)
    }

    /// المرشّحون لـ«حذف»: بلا أبناء ولا بنات ولا زوج/زوجة ولا حساب ولا إدارة، وبياناتهم كلها عند آخر متوافق
    private func deleteCandidates(_ group: AdminDuplicateNames.Group, inWomen: Bool) -> [UUID] {
        var records: [UUID: AdminMergeRules.Record] = [:]
        for id in group.ids {
            guard let m = inWomen ? women.first(where: { $0.id == id }) : memberVM.member(byId: id) else { continue }
            let children: Int
            let spouses: Int
            if inWomen {
                children = womenChildren[id] ?? 0
                spouses = (m.husbandId == nil ? 0 : 1) + women.filter { $0.husbandId == id }.count
            } else {
                children = (menChildren[id] ?? 0) + women.filter { $0.fatherId == id }.count
                spouses = women.filter { $0.husbandId == id }.count + memberVM.allMembers.filter { $0.husbandId == id }.count
            }
            func has(_ v: String?) -> Bool { !(v ?? "").trimmingCharacters(in: .whitespaces).isEmpty }
            records[id] = AdminMergeRules.Record(
                children: children, spouses: spouses,
                hasLogin: hasLogin(id, inWomen: inWomen), isStaff: isStaff(id, inWomen: inWomen),
                birth: has(m.birthDate), death: has(m.deathDate),
                photo: has(m.avatarUrl) || has(m.photoURL), phone: has(m.phoneNumber), bio: !(m.bio ?? []).isEmpty,
                cover: has(m.coverUrl),
                facts: AdminMergeRules.Facts(deceased: m.isDeceased == true,
                                             birthYear: AdminMergeRules.year(fromBirthDate: m.birthDate)),
                addedAt: m.createdAt.flatMap(DateParsing.iso),
                // الأم: في ملفه، أو في عقدته بشجرة النساء (الرجال)
                mother: m.motherId ?? (inWomen ? nil : women.first(where: { $0.id == id })?.motherId))
        }
        // شجرة الرجال: قائمة الحسابات لازم تصل قبل الحكم بـ«بلا حساب»
        guard inWomen || accounts.loaded else { return [] }
        return AdminMergeRules.deleteCandidates(group: group.ids, records: records)
    }

    /// فحص ما قبل التأكيد: صور المعرض والطلبات المعلّقة عنه لا تُحمَّل في الصفحة — عدّ سريع. nil = لا شيء يُفقد،
    /// وإلا الرسالة (ومعها يبقى «حذف» معطّلاً؛ «دمج» ينقلها). عقد شجرة النساء ليست في `profiles` فلا صور ولا طلبات لها.
    private func deleteExtrasCheck(_ id: UUID) async -> String? {
        guard memberVM.member(byId: id) != nil else { return nil }
        do {
            let photos = try await SupabaseConfig.client.from("member_gallery_photos")
                .select("id", head: true, count: .exact).eq("member_id", value: id.uuidString).execute().count ?? 0
            let requests = try await SupabaseConfig.client.from("admin_requests")
                .select("id", head: true, count: .exact).eq("member_id", value: id.uuidString)
                .eq("status", value: "pending").execute().count ?? 0
            return photos + requests > 0 ? AdminMergeRules.deleteBlockedMessage : nil
        } catch {
            Log.error("[Duplicates] delete pre-check failed: \(ErrorHelper.description(error))")
            return AdminMergeRules.deleteCheckFailedMessage
        }
    }

    /// الحذف بطريق الإدارة الموجود — nil = نجح، وإلا رسالة رسمية
    private func deleteDuplicate(_ id: UUID) async -> String? {
        if women.contains(where: { $0.id == id }) && memberVM.member(byId: id) == nil {
            do {
                try await WomenStore.delete(id: id)
            } catch {
                Log.error("[Duplicates] women delete failed: \(ErrorHelper.description(error))")
                let pg = error as? PostgrestError
                return AdminMergeRules.deleteMessage(hint: pg?.hint ?? pg?.code)
            }
            await loadWomen(force: true)
            return nil
        }
        guard await memberVM.deleteMember(memberId: id) else {
            // السبب من hint/code السيرفر (family_links_protected، 42501…) لا من نصّ الرسالة
            return AdminMergeRules.deleteMessage(hint: memberVM.lastDeleteFailure)
        }
        await reload(force: true)
        return nil
    }

    private func mergePerson(_ id: UUID, in group: AdminDuplicateNames.Group, inWomen: Bool) -> AdminMergePerson {
        let person = inWomen ? women.first { $0.id == id } : memberVM.member(byId: id)
        let name = person.map { $0.fullName.isEmpty ? group.name : $0.fullName } ?? group.name
        let lines = (person.map { differences($0, inWomen: inWomen) } ?? [])
            + (person.map { chips($0, inWomen: inWomen).map(\.text) } ?? [])
        return AdminMergePerson(id: id, name: name, facts: lines.joined(separator: " · "))
    }

    private func startMerge(_ group: AdminDuplicateNames.Group, plan: AdminMergeRules.Plan, inWomen: Bool) {
        merge = AdminMergeContext(people: group.ids.map { mergePerson($0, in: group, inWomen: inWomen) },
                                  plan: plan, signature: group.signature)
    }

    /// سنة الميلاد · «له حساب» · «متوفى» — ما يفرّق بين الاثنين
    private func chips(_ m: FamilyMember, inWomen: Bool) -> [AdminMemberTag] {
        var out: [AdminMemberTag] = []
        if let raw = m.birthDate, raw.count >= 4, let year = Int(raw.prefix(4)), year > 1000 {
            out.append(AdminMemberTag(text: L10n.t("مواليد \(year)", "Born \(year)")))
        }
        let account = inWomen ? WomenStore.linkedUserByWoman[m.id] != nil
                              : (accounts.info(m.id) != nil || m.status == .frozen)
        if account { out.append(AdminMemberTag(text: L10n.t("له حساب", "Has an account"), tone: .family)) }
        if m.isDeceased == true { out.append(AdminMemberTag(text: L10n.t("متوفى", "Deceased"))) }
        return out
    }

    /// ما يفرّق بين شخصين بلا ميلاد ولا حساب: عدد الأبناء · الزوج (للمرأة) · «أُضيف في …» بتوقيت الكويت
    private func differences(_ m: FamilyMember, inWomen: Bool) -> [String] {
        var out: [String] = []
        let kids = (inWomen ? womenChildren[m.id] : menChildren[m.id]) ?? 0
        let female = inWomen || m.isFemale
        out.append(AdminDuplicateNames.childrenLine(kids, female: female))
        if female, let hid = m.husbandId {
            let husband = women.first { $0.id == hid } ?? memberVM.member(byId: hid)
            if let husband {
                let name = husband.shortFullName.isEmpty ? husband.fullName : husband.shortFullName
                if !name.isEmpty { out.append(L10n.t("الزوج: \(name)", "Husband: \(name)")) }
            }
        }
        if let added = AdminDuplicateNames.addedLine(m.createdAt.flatMap(DateParsing.iso)) { out.append(added) }
        return out
    }

    /// «أبناء فلان» (شجرة الرجال) أو «بنات فلان» (شجرة النساء) — الأب من الشجرة نفسها (شجرة النساء: عقدتها أو ملفه)
    private func fatherLine(_ group: AdminDuplicateNames.Group, inWomen: Bool) -> String {
        let parent = group.parent
        let father = (inWomen ? women.first { $0.id == parent } : nil) ?? memberVM.member(byId: parent)
        guard let father else { return L10n.t("الأب غير معروف", "Unknown father") }
        let name = father.shortFullName.isEmpty ? father.fullName : father.shortFullName
        // صفوف شجرة النساء كلها إناث (عقد الرجال المنسوخة مستبعدة من التجميع)
        return inWomen ? L10n.t("بنات \(name)", "Daughters of \(name)") : L10n.t("أبناء \(name)", "Children of \(name)")
    }

    private func open(_ id: UUID, in group: AdminDuplicateNames.Group, inWomen: Bool) {
        if inWomen {
            selectedWoman = women.first { $0.id == id }
        } else {
            sheet = AdminMemberSheetContext(ids: group.ids, start: group.ids.firstIndex(of: id) ?? 0)
        }
    }

    // MARK: ٢) مشكلات الشجرة

    private var problemsSection: some View {
        let counts = AdminMemberProblem.allCases.map { p in (p, index.rows(.problems, AdminMemberSub(rawValue: p.rawValue) ?? .all).count) }
        let busy = counts.filter { $0.1 > 0 }
        let total = index.rows(.problems, .all).count
        return VStack(alignment: .leading, spacing: DS.Hub.sectionHeadingGap) {
            AdminSectionLabel(title: L10n.t("مشكلات الشجرة", "Tree problems"),
                              trailing: total > 0 ? AdminNumberText.grouped(total) : nil)
            if busy.isEmpty {
                emptyLine(L10n.t("لا مشكلات في الشجرة", "No tree problems"))
            } else {
                AdminRowsCard(dividerInset: AdminRowDivider.iconInset) {
                    ForEach(busy, id: \.0) { problem, n in
                        let face = AdminListRow(icon: problem.icon, tint: DS.Color.error, title: problem.title,
                                                subtitle: problem.fixTitle) {
                            AdminRowValue(text: AdminNumberText.grouped(n))
                        }
                        AdminTapWrap(tap: .page {
                                        AnyView(AdminReviewListPage(review: .problems, branchSet: nil, start: .problem(problem)))
                                     },
                                     feel: .row, label: AnyView(face),
                                     accessibilityLabel: "\(problem.title): \(AdminNumberText.grouped(n))")
                    }
                }
            }
        }
    }

    // MARK: ٣) متزوجة بلا زوج مربوط

    private var marriedSection: some View {
        let rows = data.marriedNoHusband.compactMap { id in women.first { $0.id == id } }
        let title = L10n.t("متزوجة بلا زوج مربوط", "Married, no husband linked")
        let count = rows.isEmpty ? nil : AdminNumberText.grouped(rows.count)
        return VStack(alignment: .leading, spacing: DS.Hub.sectionHeadingGap) {
            // منطوية (طلب المالك ٢٠٢٦-١١-٢٩): العنوان والعدد والسهم، والضغط يفتح ويطوي — الحال للجلسة وحدها
            Button {
                withAnimation(reduceMotion ? nil : DS.Anim.smooth) { marriedOpen.toggle() }
                AdminMarriedFold.isOpen = marriedOpen
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.sm) {
                    AdminSectionLabel(title: title, trailing: count)
                    Image(systemName: "chevron.down")
                        .dsGlyph(DS.Glyph.sm, weight: .semibold)
                        .foregroundColor(DS.Color.textTertiary)
                        .rotationEffect(.degrees(marriedOpen ? 180 : 0))
                        .accessibilityHidden(true)
                }
                .frame(minHeight: DS.Icon.tapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(count.map { "\(title)، \($0)" } ?? title)
            .accessibilityValue(marriedOpen ? L10n.t("مفتوحة", "Expanded") : L10n.t("منطوية", "Collapsed"))
            .accessibilityHint(marriedOpen ? L10n.t("يطوي القائمة", "Collapses the list") : L10n.t("يفتح القائمة", "Expands the list"))
            .accessibilityAddTraits(.isButton)
            if marriedOpen {
                VStack(alignment: .leading, spacing: DS.Hub.sectionHeadingGap) {
                    if rows.isEmpty {
                        emptyLine(L10n.t("كل المتزوجات مربوطات بأزواجهن", "Every married woman is linked to her husband"))
                    } else {
                        AdminRowsCard(dividerInset: 0) {
                            ForEach(rows) { w in
                                AnyView(marriedRow(w))
                            }
                        }
                    }
                    footnote(L10n.t("بنات العائلة المكتوب أنهن متزوجات ولا زوج مربوطاً بهن. اضغط الاسم لربط الزوج من بياناتها.",
                                    "Family daughters marked as married with no husband linked. Tap a name to link the husband."))
                }
                .transition(reduceMotion ? .identity : .opacity.combined(with: .move(edge: .top)))
            }
        }
        .clipped()
    }

    /// «شهد صلاح عبدالحميد» + «لها أبناء» — الأب والجد من شجرة النساء أو ملفاتهم
    private func marriedName(_ w: FamilyMember) -> String {
        func person(_ id: UUID?) -> FamilyMember? {
            guard let id else { return nil }
            return women.first { $0.id == id } ?? memberVM.member(byId: id)
        }
        let father = person(w.fatherId)
        let grand = person(father?.fatherId)
        return AdminMarriedNoHusband.displayName(first: w.firstName, father: father?.firstName,
                                                 grandfather: grand?.firstName, fullName: w.fullName)
    }

    private func marriedRow(_ w: FamilyMember) -> some View {
        let name = marriedName(w)
        let kids = AdminMarriedNoHusband.childCount(w.id, in: women.map(AdminIssuesData.woman))
        return Button {
            selectedWoman = w
        } label: {
            HStack(spacing: DS.Spacing.md) {
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text(verbatim: name)
                        .dsFont(.hubRow)
                        .foregroundColor(DS.Color.textPrimary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    if kids > 0 {
                        AdminMemberTagPill(tag: AdminMemberTag(text: L10n.t("لها أبناء", "Has children"), tone: .family))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                DSChevron()
            }
            .padding(.vertical, DS.Spacing.smd)
            .frame(minHeight: DS.Hub.rowMinHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(AdminRowPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityHint(L10n.t("يفتح بياناتها لربط الزوج", "Opens her details to link the husband"))
    }

    // MARK: ٤) أرقام بدون أسماء

    private var namelessSection: some View {
        let rows = data.nameless.compactMap { memberVM.member(byId: $0) }
        return VStack(alignment: .leading, spacing: DS.Hub.sectionHeadingGap) {
            AdminSectionLabel(title: L10n.t("أرقام بدون أسماء", "Numbers without names"),
                              trailing: rows.isEmpty ? nil : AdminNumberText.grouped(rows.count))
            if rows.isEmpty {
                emptyLine(L10n.t("لا أرقام بدون أسماء", "No numbers without names"))
            } else {
                AdminRowsCard(dividerInset: 0) {
                    ForEach(rows) { m in
                        AnyView(namelessRow(m))
                    }
                }
            }
            footnote(L10n.t("دخلوا برمز الدخول ولم يكملوا نموذج التسجيل. تُحذف تلقائياً بعد 30 يوماً إن لم يُستكمل التسجيل ولم يُرسل أي طلب.",
                            "They entered the login code but never filled the sign-up form. Removed automatically after 30 days if sign-up isn't completed and no request was sent."))
        }
    }

    private func namelessRow(_ m: FamilyMember) -> some View {
        let line = AdminDuplicateNames.registeredLine(AdminIssuesData.created(m, accounts: accounts))
        let push = devices.rows?.contains { $0.memberId == m.id && $0.isValid } == true
        return HStack(spacing: DS.Spacing.md) {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text(verbatim: KuwaitPhone.display(m.phoneNumber))
                    .dsFont(.hubRow)
                    .monospacedDigit()
                    .foregroundColor(DS.Color.textPrimary)
                    .environment(\.layoutDirection, .leftToRight)
                    .textSelection(.enabled)
                HStack(spacing: DS.Spacing.sm) {
                    if let line {
                        Text(verbatim: line)
                            .dsFont(.subtitle)
                            .monospacedDigit()
                            .foregroundColor(DS.Color.textTertiary)
                    }
                    if push {
                        AdminMemberTagPill(tag: AdminMemberTag(text: L10n.t("الإشعارات مفعّلة", "Notifications on"), tone: .family))
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: DS.Spacing.xs) {
                if let tel = KuwaitPhone.telURL(m.phoneNumber) {
                    AdminReviewCircleButton(symbol: "phone.fill", tint: DS.Color.sea,
                                            label: L10n.t("اتصال", "Call")) { openURL(tel) }
                }
                if let wa = KuwaitPhone.whatsappURL(m.phoneNumber) {
                    AdminReviewCircleButton(symbol: "message.fill", tint: DS.Color.success,
                                            label: L10n.t("واتساب", "WhatsApp")) { openURL(wa) }
                }
            }
        }
        .padding(.vertical, DS.Spacing.smd)
        .frame(minHeight: DS.Hub.rowMinHeightTwoLines)
    }

    // MARK: قطع صغيرة

    private func emptyLine(_ text: String) -> some View {
        HStack(spacing: DS.Spacing.sm) {
            Image(systemName: "checkmark.circle.fill")
                .dsGlyph(DS.Glyph.md, weight: .medium)
                .foregroundColor(DS.Color.success)
                .accessibilityHidden(true)
            Text(text)
                .dsFont(.body)
                .foregroundColor(DS.Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: DS.Hub.rowMinHeight, alignment: .leading)
        .adminCard()
    }

    private func footnote(_ text: String) -> some View {
        Text(text)
            .dsFont(.subtitle)
            .foregroundColor(DS.Color.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, DS.Spacing.xxs)
    }
}

/// «متزوجة بلا زوج مربوط» منطوية أو مفتوحة — للجلسة وحدها (تبدأ منطوية مع كل تشغيل، لا تُحفظ على الجهاز)
enum AdminMarriedFold {
    @MainActor static var isOpen = false
}
