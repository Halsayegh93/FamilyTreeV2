import SwiftUI
import Combine

// MARK: - «الفريق والصلاحيات» — مكان واحد (عيّنة تنظيم الإدارة ٢٠٢٦-١١-٣٠، الجزء ٨ — القراران ٢ و٤)
//
// ثلاثة أماكن متفرقة (فريق الإدارة، صلاحيات الأعضاء، قواعد الأعضاء) صارت صفحة واحدة: «فريق الإدارة» (صفّ لكل مسؤول بمربّع
// دوره — الضغط يفتح صفحته (أ) «صلاحيات فلان» وفيها «تغيير الدور» للمالك (قرار المالك ٢٠٢٦-١١-٣٠)، والسحب «إزالة» كما كان) ←
// «صلاحيات الأدوار» (`AdminRolesEditor`: «حسب القسم · حسب العضو» — يعدّله المالك وحده) ← «قواعد الأعضاء» (المالك: «ما تراه كل فئة من الأعضاء» ‹ · «قواعد الأعضاء» ‹ «حدّ التعديلات · لقطة
// الشاشة · تنبيه الصورة» — صفحتاهما الموجودتان). المدير يرى الصفحة للاطلاع. الاسم `AdminModeratorsView` باقٍ لكل من يفتحها (الفهرس، «الإحصاءات»، المربّع).
//
// قبلها — فريق الإدارة بشكل «اليوم» (طلب المالك ٢٠٢٦-١٠-٢٠ «كل الصفحات بنفس شكل «اليوم»»، `AdminPageKit`):
//
// رأس كحلي بعدد كل دور وزرّ «إضافة» للمالك (وشارة «للقراءة» لغيره) ← لكل دور عنوان بعدده ثم أعضاؤه، كل عضو بطاقة
// بيضاء (الصورة · الاسم · مجال الدور · الرقم · شارة الدور) ← بطاقة «صلاحيات الأدوار» (دورك مميّز — كان صفّا «ما يقدر عليه
// كل دور» و«نطاقي» في «الفريق والأمان»، الدفعة ج). «إضافة»: المنتقي الموحّد للعضو (`DSMemberPickerBox`) ثم ورقة الدور
// نفسها (`ChangeRoleSheet`) — بدل مربّع ببحثه الخاص. بقيت `List`
// (`AdminPage(layout: .list)`) لأجل السحب «إزالة» على صفّ المسؤول. الضغط على العضو يفتح «تغيير الدور» للمالك فقط،
// والمالك ونفسك لا يُغيَّران — كل الحراسات والمربّعات والتأكيدات كما كانت تماماً.

struct AdminModeratorsView: View {
    @EnvironmentObject var authVM: AuthViewModel
    @EnvironmentObject var memberVM: MemberViewModel
    @State private var showAddSheet = false
    /// بحث المنتقي الموحّد في «إضافة»
    @State private var pickerSearch = ""
    @State private var memberToChange: FamilyMember?
    @State private var showRoleConfirm = false
    @State private var pendingRole: FamilyMember.UserRole = .member
    @State private var showRemoveConfirm = false
    /// المسؤول المطلوب تغيير دوره — يفتح ورقة اختيار المجال
    @State private var roleChangeTarget: FamilyMember? = nil
    /// جدول «صلاحيات الأدوار» والاستثناءات الفردية من السيرفر — مرة لكل فتح للصفحة، ويُمرَّر للصفحتين (أ) و(ب)
    @StateObject private var permissions = AdminPermissionsStore()
    /// اكتمل أول جلب للأعضاء عند الفتح — قبله «—» في الأرقام وبطاقة تحميل (إن لم يكن الفريق محمّلاً أصلاً)
    @State private var hasLoaded = false
    /// جلب جارٍ (الفتح أو «إعادة المحاولة»)
    @State private var isFetching = false
    /// دخول صفوف الأعضاء (نمط الأخبار والديوانيات) — مرة واحدة، بعد عنوان بطاقتها وخلفيتها
    @State private var rowsAppeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isOwner: Bool {
        authVM.isOwner
    }

    private var moderators: [FamilyMember] {
        let roleOrder: [FamilyMember.UserRole] = [.owner, .admin, .monitor, .supervisor]
        return memberVM.allMembers
            .filter { $0.role == .owner || $0.role == .admin || $0.role == .monitor || $0.role == .supervisor }
            .filter { $0.isDeceased != true } // المتوفون لا يظهرون في الفريق (طلب المالك)
            .sorted { a, b in
                let aIdx = roleOrder.firstIndex(of: a.role) ?? 99
                let bIdx = roleOrder.firstIndex(of: b.role) ?? 99
                if aIdx != bIdx { return aIdx < bIdx }
                return a.fullName < b.fullName
            }
    }

    var body: some View {
        let team = moderators

        // الرأس ← بطاقات الأعضاء بأدوارهم ← دليل الأدوار: قائمة واحدة تتمرّر معاً
        // (بقيت `List` لأجل السحب «إزالة» على صفّ المسؤول)
        return AdminPage(header: header(team), lead: leadCard(team), layout: .list,
                         content: AnyView(teamContent(team)))
        // «إضافة»: المنتقي الموحّد (قائمة أعضاء طويلة — مربّع طويل) ثم ورقة الدور نفسها لمن اختير
        .dsTallBox(isPresented: $showAddSheet, onDismiss: { pickerSearch = "" }) {
            DSMemberPickerBox(
                title: L10n.t("إضافة لفريق الإدارة", "Add to the admin team"),
                subtitle: L10n.t("اختر العضو، ثم دوره", "Pick the member, then their role"),
                icon: "person.badge.plus",
                candidates: addCandidates,
                search: $pickerSearch,
                emptyTitle: L10n.t("لا يوجد أعضاء", "No members found"),
                rowHint: L10n.t("يختار دوره بعدها", "Then choose their role"),
                onPick: { member in
                    showAddSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { roleChangeTarget = member }
                },
                onCancel: { showAddSheet = false })
        }
        .dsAlert(
            L10n.t("تغيير مستوى الحساب", "Change Account Level"),
            isPresented: $showRoleConfirm,
            presenting: memberToChange
        ) { member in
            Button(L10n.t("تأكيد", "Confirm"), role: .destructive) {
                Task {
                    await memberVM.updateMemberRole(memberId: member.id, newRole: pendingRole)
                }
            }
            Button(L10n.t("إلغاء", "Cancel"), role: .cancel) {}
        } message: { member in
            let roleName: String = {
                switch pendingRole {
                case .admin: return L10n.t("مدير", "Admin")
                case .monitor: return L10n.t("مراقب", "Monitor")
                case .supervisor: return L10n.t("مشرف", "Supervisor")
                default: return L10n.t("عضو", "Member")
                }
            }()
            Text(L10n.t(
                "تغيير مستوى حساب \(member.firstName) إلى \(roleName)؟",
                "Change \(member.firstName)'s account level to \(roleName)?"
            ))
        }
        .dsAlert(
            L10n.t("إزالة الصلاحية", "Remove Permission"),
            isPresented: $showRemoveConfirm,
            presenting: memberToChange
        ) { member in
            Button(L10n.t("إزالة", "Remove"), role: .destructive) {
                Task {
                    await memberVM.updateMemberRole(memberId: member.id, newRole: .member)
                }
            }
            Button(L10n.t("إلغاء", "Cancel"), role: .cancel) {}
        } message: { member in
            Text(L10n.t(
                "إزالة صلاحية \(member.firstName) وتحويله لعضو عادي؟",
                "Remove \(member.firstName)'s permission and set as regular member?"
            ))
        }
        .dsCenterBox(item: $roleChangeTarget) { member in
            ChangeRoleSheet(member: member,
                            title: member.role == .member ? L10n.t("إضافة لفريق الإدارة", "Add to the admin team")
                                                          : L10n.t("تغيير الدور", "Change Role")) { newRole in
                Task { await memberVM.updateMemberRole(memberId: member.id, newRole: newRole) }
            }
            .environmentObject(authVM)
            .environmentObject(memberVM)
        }
        .onAppear {
            Task { await loadTeam() }
        }
        .environment(\.layoutDirection, LanguageManager.shared.layoutDirection)
    }

    /// مرشّحو «إضافة»: الأعضاء الأحياء غير الموقوفين بلا دور إداري — نفس تصفية المربّع السابق
    private var addCandidates: [FamilyMember] {
        memberVM.allMembers
            .filter { $0.role == .member && $0.isDeceased != true && $0.status != .frozen }
            .sorted { $0.fullName < $1.fullName }
    }

    // MARK: - التحميل

    /// نفس جلب الفتح السابق تماماً (`fetchAllMembers(force: true)`) — ويحفظ اكتماله لبطاقتي التحميل والخطأ
    private func loadTeam() async {
        isFetching = true
        await memberVM.fetchAllMembers(force: true)
        isFetching = false
        hasLoaded = true
    }

    /// أول تحميل (أو «إعادة المحاولة») ولا فريق محمّل بعد
    private func isInitialLoading(_ team: [FamilyMember]) -> Bool {
        team.isEmpty && (isFetching || !hasLoaded)
    }

    /// الجلب انتهى بلا أعضاء وفشل (بلا اتصال مثلاً) — القائمة الفارغة هنا ليست «لا يوجد فريق»
    private func loadFailed(_ team: [FamilyMember]) -> Bool {
        team.isEmpty && hasLoaded && !isFetching && memberVM.membersLoadFailed
    }

    // MARK: - الرأس الكحلي

    /// «الفريق والصلاحيات» · «إضافة» للمالك (بيت الإضافة الوحيد) · «للاطلاع فقط» لغيره
    private func header(_ team: [FamilyMember]) -> AdminPageHeader {
        AdminPageHeader(
            title: L10n.t("الفريق والصلاحيات", "Team and permissions"),
            readOnly: !isOwner,
            actions: isOwner ? [AdminPageAction(symbol: "plus", label: L10n.t("إضافة", "Add"),
                                                tap: .action { showAddSheet = true })] : [])
    }

    // MARK: - محتوى القائمة

    /// أول بطاقة (تصعد فوق الرأس): التحميل، أو تعذّره، أو «لا يوجد أعضاء» — والفريق المحمّل بلا بطاقة فوق الرأس
    private func leadCard(_ team: [FamilyMember]) -> AnyView? {
        if isInitialLoading(team) {
            return AnyView(AdminPageStateCard(.loading(L10n.t("جارٍ تحميل فريق الإدارة…", "Loading the admin team…"))))
        }
        if loadFailed(team) {
            return AnyView(AdminPageStateCard(.error(L10n.t("تعذّر تحميل فريق الإدارة", "Couldn't load the admin team"),
                                                     message: L10n.t("تحقّق من اتصالك وحاول مرة أخرى",
                                                                     "Check your connection and try again"),
                                                     retry: { Task { await loadTeam() } })))
        }
        if team.isEmpty {
            return AnyView(emptyState
                .padding(.vertical, DS.Spacing.sm)
                .frame(maxWidth: .infinity)
                .adminCard())
        }
        return nil
    }

    /// «فريق الإدارة» (بطاقة صفوف) ← «صلاحيات الأدوار» ← «قواعد الأعضاء» (المالك)
    @ViewBuilder
    private func teamContent(_ team: [FamilyMember]) -> some View {
        if !team.isEmpty {
            AdminSectionLabel(title: L10n.t("فريق الإدارة", "Admin team"))
                // العنوان يظهر مع الصفوف (بعد التحميل) — فتبدأ الصفوف بعده
                .onAppear(perform: startRowsCascade)
                .adminPageRow(top: DS.Hub.stackSpacing, bottom: DSNoticeMetrics.headerGap)
            ForEach(Array(team.enumerated()), id: \.element.id) { i, member in
                moderatorRow(member: member, position: DSGroupPosition(index: i, count: team.count))
                    .dsCardCascade(i, appeared: rowsAppeared)
                    .adminPageRow(top: 0, bottom: 0)
            }
        }
        // محرّر «مين يشوف وش» — يعدّله المالك وحده، والمدير يقرؤه
        AnyView(AdminRolesEditor(canEdit: authVM.canManageRoles, store: permissions))
            .adminPageRow(top: DS.Hub.stackSpacing, bottom: DS.Spacing.xs)
        if isOwner {
            AnyView(memberRulesSection)
                .adminPageRow(top: DS.Hub.stackSpacing, bottom: DS.Spacing.xs)
        }
    }

    /// «قواعد الأعضاء» (المالك — كانتا «صلاحيات الأعضاء» و«قواعد الأعضاء» في مكانين): صفّا باب إلى صفحتيهما الموجودتين
    private var memberRulesSection: some View {
        VStack(alignment: .leading, spacing: DS.Hub.sectionHeadingGap) {
            AdminSectionLabel(title: L10n.t("قواعد الأعضاء", "Member rules"))
            AdminSectionCard(spacing: 0) {
                AdminRowsCardBody {
                    rulesDoor(L10n.t("ما تراه كل فئة من الأعضاء", "What each member category sees")) {
                        AnyView(AdminTeamGroupPage())
                    }
                    // «قواعد الأعضاء» (كانت «حدّ التعديلات الذاتية»): الحدّ ولقطة الشاشة وتنبيه الصورة — «اعتماد الأخبار» انتقل
                    // إلى «الأقسام والقوائم» (إصلاحات المنتقد ٢٠٢٦-١١-٣٠)
                    rulesDoor(L10n.t("قواعد الأعضاء", "Member rules"),
                              subtitle: L10n.t("حدّ التعديلات · لقطة الشاشة · تنبيه الصورة",
                                               "Edit limit · Screenshots · Photo reminder")) {
                        AnyView(AdminAppGroupHost(tile: .rules).adminArea(.app))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func rulesDoor(_ title: String, subtitle: String? = nil, page: @escaping () -> AnyView) -> some View {
        AdminTapWrap(tap: .page(page), feel: .row, label: AnyView(
            HStack(spacing: DS.Spacing.sm) {
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(title)
                        .dsFont(.body)
                        .foregroundColor(DS.Color.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let subtitle {
                        Text(subtitle)
                            .dsFont(.subtitle)
                            .foregroundColor(DS.Color.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: DS.Spacing.xs)
                DSChevron()
            }
            .padding(.vertical, DS.Spacing.xs)
            .frame(minHeight: subtitle == nil ? DS.Hub.rowMinHeight : DS.Hub.rowMinHeightTwoLines)
            .contentShape(Rectangle())
        ), accessibilityLabel: [title, subtitle].compactMap { $0 }.joined(separator: L10n.t("، ", ", ")))
    }

    /// الصفوف تبدأ بعد عنوان أول بطاقة وخلفيتها (٢)، فيبقى كل صف بعد عنوان بطاقته وخلفيتها:
    /// الرأس ← عنوان البطاقة ← صفوفها. مرة واحدة؛ «تقليل الحركة»: تلاشٍ فوري بلا انتظار.
    private func startRowsCascade() {
        guard !rowsAppeared else { return }
        guard !reduceMotion else { rowsAppeared = true; return }
        DispatchQueue.main.asyncAfter(deadline: .now() + DSMotion.staggerDelay(2, base: DSMotion.sectionsOnPage)) {
            rowsAppeared = true
        }
    }

    // MARK: - Moderator Row

    /// صفّ المسؤول (العيّنة): مربّع دوره بلونه ← «الاسم (أنت)» (أول أربعة أجزاء) ← «الدور · يرى كل شيء دائماً» للمالك، أو
    /// «الدور · مجاله القصير» من أدلّة الأدوار (`RoleGuide.shortMandate`) ← رقمه للمالك (كما كان)، وسهم لمن تُفتح صفحته.
    /// الضغط يفتح صفحته (أ) «صلاحيات فلان» (المالك: كل الفريق غير المالكين؛ غيره: نفسه للاطلاع)، و«تغيير الدور» فيها وفي
    /// الضغط المطوّل، والسحب «إزالة» — للمالك وحده كما كانا
    private func moderatorRow(member: FamilyMember, position: DSGroupPosition) -> some View {
        let isSelf = member.id == authVM.currentUser?.id
        let canChange = isOwner && !isSelf && member.role != .owner
        let opensPage = member.role != .owner && (canChange || isSelf)
        let look = Self.roleLook(member.role)
        let short = AdminHiddenMembersLogic.shortName(member.displayFullName, parts: 4)
        let name = isSelf ? L10n.t("\(short) (أنت)", "\(short) (you)") : short
        let detail = member.role == .owner ? L10n.t("يرى كل شيء دائماً", "Always sees everything")
                                           : (RoleGuide.forRole(member.role)?.shortMandate ?? "")
        let model = AdminInboxRowModel(name: name, avatarName: "", typeIcon: "checkmark.shield.fill", typeFill: look.fill,
                                       typeWord: look.word, typeInk: look.ink, time: "", ask: detail)
        // رقم الهاتف للمالك كما كان قبل العيّنة (المدير يطّلع بلا أرقام)
        let phone = isOwner ? member.phoneNumber.flatMap { $0.isEmpty ? nil : KuwaitPhone.display($0) } : nil

        let row = AdminInboxRow(model: model, position: position, trailing: opensPage ? AnyView(DSChevron()) : nil,
                                footer: phone.map { AnyView(Self.phoneLine($0)) })
            .contentShape(Rectangle())
        let memberId = member.id
        let store = permissions
        return AdminTapWrap(tap: opensPage ? .page { AnyView(AdminMemberPermissionsPage(memberId: memberId, store: store)) } : .none,
                            feel: .row, label: AnyView(row))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(opensPage ? .isButton : [])
        .accessibilityHint(opensPage ? L10n.t("يفتح صلاحياته", "Opens their permissions") : "")
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            // لا يمكن تعديل نفسك + فقط المالك يقدر يتحكم
            if canChange {
                Button(role: .destructive) {
                    memberToChange = member
                    showRemoveConfirm = true
                } label: {
                    Label(L10n.t("إزالة", "Remove"), systemImage: "minus.circle.fill")
                }
            }
        }
        .contextMenu {
            if canChange {
                Button {
                    roleChangeTarget = member
                } label: {
                    Label(L10n.t("تغيير الدور", "Change role"), systemImage: "person.badge.key.fill")
                }
                Button(role: .destructive) {
                    memberToChange = member
                    showRemoveConfirm = true
                } label: {
                    Label(L10n.t("إزالة الصلاحية", "Remove role"), systemImage: "minus.circle.fill")
                }
            }
        }
    }

    /// سطر الرقم تحت المجال — يبقى بترتيبه من اليسار داخل سطر عربي
    private static func phoneLine(_ phone: String) -> some View {
        HStack(spacing: DS.Spacing.xs) {
            Image(systemName: "phone.fill")
                .dsGlyph(DS.Glyph.micro, weight: .semibold)
                .accessibilityHidden(true)
            Text(verbatim: "\u{2066}\(phone)\u{2069}")
                .dsFont(.subtitle)
                .monospacedDigit()
        }
        .foregroundColor(DS.Color.textTertiary)
    }

    /// كلمة الدور ولونه (مربّع ثابت بالوضعين، وكلمة تتبدّل مع الداكن)
    private static func roleLook(_ role: FamilyMember.UserRole) -> (word: String, fill: Color, ink: Color) {
        switch role {
        case .owner:      return (L10n.t("مالك", "Owner"), DS.Color.ownerRoleFill, DS.Color.ownerRole)
        case .admin:      return (L10n.t("مدير", "Admin"), DS.Color.adminRoleFill, DS.Color.adminRole)
        case .monitor:    return (L10n.t("مراقب", "Monitor"), DS.Color.monitorRoleFill, DS.Color.monitorRole)
        case .supervisor: return (L10n.t("مشرف", "Supervisor"), DS.Color.supervisorRoleFill, DS.Color.supervisorRole)
        case .member, .pending: return (L10n.t("عضو", "Member"), DS.Color.slateFill, DS.Color.slate)
        }
    }

    // MARK: - Empty State

    /// لا أحد في الفريق — «إضافة» للمالك كما كانت
    private var emptyState: some View {
        DSEmptyView(L10n.t("لا يوجد أعضاء في فريق الإدارة", "No admin team members"),
                    message: isOwner ? L10n.t("أضف مديراً أو مراقباً أو مشرفاً", "Add an admin, monitor or supervisor") : nil,
                    actionTitle: isOwner ? L10n.t("إضافة", "Add") : nil,
                    actionIcon: "plus",
                    style: .compact, action: isOwner ? { showAddSheet = true } : nil)
    }
}

// MARK: - ورقة تغيير الدور (طلب المالك)
//
// الدور صار مجال عمل لا درجة، فالتغيير صار اختيار مجال من بطاقات واضحة
// بدل أسهم «ترقية/تنزيل». كل خيار يعرض مجاله وأهم ما يقدر عليه.

struct ChangeRoleSheet: View {
    let member: FamilyMember
    /// «تغيير الدور»، أو «إضافة لفريق الإدارة» لعضو اختير من المنتقي
    let title: String
    /// يُستدعى عند التأكيد بالدور الجديد
    let onSelect: (FamilyMember.UserRole) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selected: FamilyMember.UserRole
    @State private var showConfirm = false

    private let options: [FamilyMember.UserRole] = [.admin, .monitor, .supervisor, .member]

    init(member: FamilyMember, title: String = L10n.t("تغيير الدور", "Change Role"),
         onSelect: @escaping (FamilyMember.UserRole) -> Void) {
        self.member = member
        self.title = title
        self.onSelect = onSelect
        _selected = State(initialValue: member.role)
    }

    var body: some View {
        // نفس هيكل المربّعات الموحّد (طلب المالك): العضو، ثم بطاقات الأدوار كصفوف
        // بعلامة اختيار — المختارة تعرض كل «يقدر» و«ما يقدر» — ثم «حفظ» يطلب التأكيد
        DSComposer(
            title: title,
            subtitle: member.displayFullName,
            icon: "person.badge.key.fill",
            tint: DS.Color.actionNavy,
            actionTitle: L10n.t("حفظ", "Save"),
            canSubmit: selected != member.role,
            // دور مختار غير دوره الحالي ولم يُحفظ → «إلغاء» يسأل قبل التجاهل (توصية أبل)
            hasUnsavedChanges: selected != member.role,
            onSubmit: { showConfirm = true },
            onCancel: { dismiss() }
        ) {
            memberSection
            rolesSection
        }
        .dsAlert(L10n.t("تأكيد تغيير الدور", "Confirm Role Change"), isPresented: $showConfirm) {
            Button(L10n.t("تأكيد", "Confirm")) {
                onSelect(selected)
                dismiss()
            }
            Button(L10n.t("إلغاء", "Cancel"), role: .cancel) {}
        } message: {
            Text(L10n.t(
                "\(member.firstName) يصبح «\(roleTitle(selected))» — \(RoleGuide.forRole(selected)?.mandate ?? "")",
                "\(member.firstName) becomes «\(roleTitle(selected))» — \(RoleGuide.forRole(selected)?.mandate ?? "")"
            ))
        }
        .environment(\.layoutDirection, LanguageManager.shared.layoutDirection)
    }

    // MARK: العضو ودوره الحالي

    private var memberSection: some View {
        DSComposerSection(title: L10n.t("العضو", "Member"), icon: "person.fill",
                          tint: AppSection.admin.ink, index: 0) {
            HStack(spacing: DS.Spacing.sm) {
                memberAvatar
                    .accessibilityHidden(true)   // الصورة زخرفة — الاسم يُقرأ بعدها

                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(member.displayFullName)
                        .dsFieldFont(.headlineCompact)
                        .foregroundColor(DS.Color.fieldLabel)
                        .lineLimit(2)
                    Text(L10n.t("دوره الحالي: ", "Current role: ") + roleTitle(member.role))
                        .dsFieldFont(.subtitle)
                        .foregroundColor(DS.Color.fieldValue)
                }
                Spacer(minLength: 0)
            }
            .dsRowBox()
            .accessibilityElement(children: .combine)
        }
    }

    /// صورة العضو الموحّدة
    private var memberAvatar: some View {
        DSMemberAvatar(name: member.firstName, avatarUrl: member.avatarUrl,
                       size: DS.Icon.avatar, roleColor: AppSection.admin.ink)
    }

    // MARK: بطاقات الأدوار

    private var rolesSection: some View {
        DSComposerSection(title: L10n.t("اختر الدور", "Choose a role"), icon: "person.badge.key.fill",
                          tint: AppSection.admin.ink, index: 1) {
            VStack(spacing: DS.Spacing.sm) {
                ForEach(options, id: \.self) { role in
                    if let guide = RoleGuide.forRole(role) {
                        Button { selected = role } label: {
                            roleOption(role: role, guide: guide)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected == role ? .isSelected : [])
                    }
                }
            }
        }
    }

    /// بطاقة دور بشكل صفوف المربّعات: رمز الدور + اسمه + مجاله + علامة اختيار،
    /// والمختارة تتوسّع بكل ما يقدر عليه وما لا يقدر
    private func roleOption(role: FamilyMember.UserRole, guide: RoleGuide) -> some View {
        let isSelected = selected == role
        return VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            HStack(spacing: DS.Spacing.sm) {
                DSFieldIcon(name: guide.icon, tint: guide.color)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(guide.title)
                        .dsFieldFont(.rowTitle)
                        .foregroundColor(DS.Color.fieldLabel)
                    Text(guide.mandate)
                        .dsFieldFont(.calloutCompact)
                        .foregroundColor(DS.Color.fieldValue)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                // للعين فقط — «محدّد» يُعلن من صفة isSelected على البطاقة
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .dsGlyph(DS.Glyph.xl, weight: .semibold)
                    .foregroundColor(isSelected ? guide.color : DS.Color.textTertiary.opacity(DS.Opacity.disabled))
                    .accessibilityHidden(true)
            }

            if isSelected {
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Rectangle()
                        .fill(DS.Color.textTertiary.opacity(DS.Opacity.border))
                        .frame(height: DS.Border.width)
                        .padding(.bottom, DS.Spacing.xxs)
                    scopeCaption(L10n.t("مسموح", "Allowed"), color: DS.Color.success)
                    ForEach(guide.can, id: \.self) { text in
                        RoleScopeLineRow(text: text, allowed: true)
                    }
                    if !guide.cannot.isEmpty {
                        scopeCaption(L10n.t("غير مسموح", "Not allowed"), color: DS.Color.textTertiary)
                            .padding(.top, DS.Spacing.xxs)
                        ForEach(guide.cannot, id: \.self) { text in
                            RoleScopeLineRow(text: text, allowed: false)
                        }
                    }
                }
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .dsRowBox()
        .overlay(
            RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
                .strokeBorder(guide.color.opacity(isSelected ? DS.Opacity.selectedStroke : 0), lineWidth: DS.Border.widthBold)
        )
        .contentShape(Rectangle())
        .animation(DS.Anim.snappy, value: selected)
    }

    private func scopeCaption(_ text: String, color: Color) -> some View {
        Text(text)
            .dsFont(.label)
            .foregroundColor(color)
    }

    private func roleTitle(_ role: FamilyMember.UserRole) -> String {
        RoleGuide.forRole(role)?.title ?? L10n.t("عضو", "Member")
    }
}

// MARK: - أسطر مجال الدور بخط المربّعات (خاصة بهذا الملف)

/// سطر «يقدر» / «ما يقدر» — نصوص `RoleGuide` نفسها
private struct RoleScopeLineRow: View {
    let text: String
    let allowed: Bool

    var body: some View {
        HStack(alignment: .top, spacing: DS.Spacing.xsm) {
            Image(systemName: allowed ? "checkmark.circle.fill" : "xmark.circle.fill")
                .dsGlyph(DS.Glyph.sm)
                .foregroundColor(allowed ? DS.Color.success : DS.Color.textTertiary)
                .padding(.top, DS.Spacing.xxs)
            Text(text)
                .dsFieldFont(.calloutCompact)
                .foregroundColor(DS.Color.fieldValue)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        // القارئ الصوتي: العلامة (✓/✗) تحمل المعنى — تُقرأ «يقدر: …» أو «ما يقدر: …» سطراً واحداً
        .accessibilityElement(children: .ignore)
        .accessibilityLabel((allowed ? L10n.t("مسموح", "Allowed") : L10n.t("غير مسموح", "Not allowed")) + ": " + text)
    }
}
