import SwiftUI
import Supabase

// MARK: - مربّعات «طلب انضمام» و«استكمال التسجيل» في «الوارد» (المالك ٢٠٢٦-١١-٢٧، الوحدة R2 — admin-boxes.png)
//
// مربّع صغير في المنتصف (`dsCenterBox`) يتبدّل محتواه خطوة خطوة — نفس شكل مربّعات التسجيل (`SignupStepDots`):
//  البيانات ← «الربط» (اقتراحات بشرائح القيم) ← «تأكيد الربط»، و«عضو جديد» / «بنت جديدة» ← اختيار الوالد ← التأكيد.
// «من خارج العائلة» ← «اعتماد» وحده. «استكمال التسجيل» ← البيانات والاقتراحات ← «ربط بالوالدة» ← التأكيد.
// النداءات هي الموجودة نفسها بصلاحياتها: `mergeMemberIntoTreeMember` (merge_member_into_tree) · `approveMember` (الأب) ·
// `linkWomanAccount` (link_woman_account — «بنت جديدة» عقدتها بمعرّف ملفها منذ 20261127170000) · `DaughterSons.approveJoin`
// (approve_join_as_daughter_son) · `decideLineage(…, motherId:)` (decide_lineage_request). الخطوات والشرائح: `AdminJoinBoxRules`.

/// ما يفتحه المربّع
enum AdminJoinBoxSubject: Identifiable {
    case join(FamilyMember, outside: Bool)
    case completion(AdminRequest)

    var id: String {
        switch self {
        case .join(let m, _): return "join-\(m.id)"
        case .completion(let r): return "completion-\(r.id)"
        }
    }
}

struct AdminJoinBox: View {
    typealias Rules = AdminJoinBoxRules
    typealias T = AdminJoinBoxRules.Ar

    let subject: AdminJoinBoxSubject
    /// الرجل: الأقرب لاسمه من شجرة العائلة (مطابقة الاسم الموجودة في «الوارد»)
    var suggestedMen: [FamilyMember] = []
    /// الأرجح — مختار مسبقاً فقط حين لا لبس (مطابق وحيد، أو تطابق رقم وحيد بلا تعارض — `AdminAllRequestsView.joinPickId`)
    var preselected: UUID? = nil
    /// يُفتح على خطوة الربط بهذا المرشّح مختاراً و«تأكيد الربط» ظاهراً («ربط» من «كل التفاصيل»)
    var confirmPick: UUID? = nil
    /// أعضاء الشجرة الذين رقمهم = رقم المتقدّم (خطة إصلاح «الوارد» ٢٠٢٦-١١-٢٩ البند ١) — أولاً في الاقتراحات بشارة «رقمه مطابق»
    var phoneMatches: [JoinPhoneMatch] = []
    /// مرشّحو «مطابق» (الاسم كاملاً بالترتيب) — شارة «الميلاد مطابق / الاسم فقط» لهم وحدهم، لا لـ«قريب»
    var exactIds: Set<UUID> = []
    var requestAge: String? = nil
    /// يقرّر فيه (ربط/اعتماد) — `canApprove(.joinRequests)` في «الوارد»
    var canDecide: Bool = true
    /// رقم المتقدّمة وأزرار التواصل معها للمالك والمدير وحدهما
    var canSeeFemalePhone: Bool = false
    /// «رفض مع سبب» — nil = لا يملك الرفض
    var onReject: ((String?) -> Void)? = nil
    /// «كل التفاصيل» (مربّع الطلب الطويل: الاتصال، التحويل للمدير، السجل)
    var onDetails: (() -> Void)? = nil
    var onDone: () -> Void
    let onClose: () -> Void
    /// الخطوة الأولى (معاينة التصوير) — البيانات افتراضياً
    var initialStep: Rules.Step = .applicant
    #if DEBUG
    /// معاينة التصوير بلا سيرفر (`-uiPreviewJoinCard joinbox-f…`): الطلب وبنات الأب ورجال الشجرة جاهزة
    var previewSeed: AdminJoinBoxPreviewSeed? = nil
    #endif

    @EnvironmentObject private var memberVM: MemberViewModel
    @EnvironmentObject private var adminRequestVM: AdminRequestViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var step: Rules.Step = .applicant
    /// الخطوة التي فُتح منها التأكيد (للرجوع)
    @State private var confirmFrom: Rules.Step = .link
    @State private var picked: UUID? = nil
    @State private var fatherPick: FamilyMember? = nil
    @State private var fatherSearch = ""
    @State private var busy = false
    @State private var errorText: String? = nil
    @State private var askReason = false
    @State private var reason = ""
    /// «طلب استكمال البيانات»: الحقول المحدّدة والملاحظة
    @State private var missing: Set<Rules.MissingField> = []
    @State private var askNote = ""
    /// جواب `profile_has_login` لكل تطابق رقم (أدقّ من قوائم الاستخدام)
    @State private var phoneLogin: [UUID: Bool] = [:]
    /// «لا يوجد تطابق… سيُضاف عضو جديد» / «رقمه مطابق… تُضيف عضواً جديداً؟» — قبل خطوة «عضو جديد»
    @State private var askNewMember = false
    /// تأكيد «عضو جديد» بالشكل المعتمد (مربّع صغير فوق المربّع) — خطوتا الشكل الجديد
    @State private var showNewMemberBox = false
    /// «تأكيد الربط» قبل الدمج (لا تراجع عنه — قرار المالك ٢٠٢٦-١١-٢٩)
    @State private var showLinkConfirm = false
    /// «مكانه في الشجرة» داخل المربّع نفسه — المرشّح المعروض (link-tree.png)
    @State private var placeFor: UUID? = nil
    /// «أين سيُضاف» — العضو الجديد بين أبناء أبيه
    @State private var newPlaceOpen = false
    /// «بنت جديدة» (new-daughter.png): ١ اختيار الأب · ٢ بنات الأب — ٠ خارجها
    @State private var daughterStage = 0
    @State private var daughterQuery = ""
    @State private var daughterApplied = ""
    @State private var showNewDaughterConfirm = false
    /// «تمت الإضافة» بعد إضافة البنت
    @State private var addedResult = false
    /// «تغيير الأب» (مواصفة daughter-onboarding ٢-٣، العيّنة ٠٢أ/ب): اختيار أب آخر ثم الربط بين بناته — بلا شاشة جديدة
    @State private var changingFather = false
    /// الأب الذي اختارته الإدارة بدل أب الطلب
    @State private var overrideFather: FamilyMember? = nil
    /// «ابحث في الشجرة يدوياً»: حقل بحث بأسماء رجال الشجرة (بلا حساب) — النتائج تُضاف للمرشّحين
    @State private var manualOpen = false
    @State private var manualQuery = ""
    /// ما يُبحث به فعلاً — بعد توقّف الكتابة ٢٥٠ م.ث (لا مسح كل الأعضاء مع كل حرف)
    @State private var manualApplied = ""

    // التحميل
    @State private var loaded = false
    @State private var women: [FamilyMember] = []
    @State private var womanRequest: AdminRequestViewModel.WomanJoinRequestInfo? = nil
    @State private var mothers: [LineageMotherSuggestion] = []

    // MARK: المشتقات

    private var member: FamilyMember? {
        switch subject {
        case .join(let m, _): return m
        case .completion(let r): return r.member ?? memberVM.member(byId: r.memberId)
        }
    }

    private var kind: Rules.Kind {
        switch subject {
        case .join(_, let outside): return Rules.kind(isOutside: outside, isCompletion: false)
        case .completion: return .completion
        }
    }

    private var female: Bool { member?.isFemale == true }
    private var source: Rules.Source { Rules.source(kind, female: female) }

    private var lineage: OutsideLineageDetails? {
        if case .completion(let r) = subject { return OutsideLineageDetails.parse(r.details) }
        return nil
    }

    private var applicantName: String {
        member?.fullName ?? L10n.t("العضو", "the member")
    }

    /// تطابقات الرقم بحساب الدخول المؤكّد من السيرفر إن وصل
    private var phones: [JoinPhoneMatch] {
        // الأنثى تُربط بشجرة النساء — تطابق رقم رجل لا يظهر لها ولا يعطّل اختيار ابنتها
        guard !female else { return [] }
        return phoneMatches.map { p in
            var p = p
            if let known = phoneLogin[p.id] { p.hasLogin = known }
            return p
        }
    }

    private func lockedPhone(_ id: UUID) -> Bool {
        phones.contains { $0.id == id && !$0.linkable }
    }

    /// خطوة «الربط» بلا أي اقتراح ولا تطابق رقم — الزرّ الرئيسي «إضافة عضو جديد للشجرة» بتأكيد
    private var nothingToLink: Bool {
        guard step == .link, kind == .familyJoin else { return false }
        if source == .womenDaughters && !loaded { return false }
        return (usesShell ? shellCandidateList.isEmpty : suggestions.isEmpty) && !linkPhones
    }

    private var applicantFirst: String {
        let f = (member?.firstName ?? "").trimmingCharacters(in: .whitespaces)
        return f.isEmpty ? (applicantName.split(separator: " ").first.map(String.init) ?? applicantName) : f
    }

    // MARK: الجسم

    var body: some View {
        Group {
            if usesShell { shellBody } else { classicBody }
        }
        .background(DS.Color.surface)
        .animation(reduceMotion ? nil : DSMotion.fade, value: step)
        .interactiveDismissDisabled(busy)
        .environment(\.layoutDirection, LanguageManager.shared.layoutDirection)
        .task { await load() }
        .dsAlert(L10n.t("سبب الرفض", "Rejection Reason"), isPresented: $askReason) {
            TextField(L10n.t("اكتب السبب (اختياري)", "Reason (optional)"), text: $reason)
                .dsAlertField()
            Button(L10n.t("إرسال الرفض", "Send Rejection"), role: .destructive) {
                let r = reason.trimmingCharacters(in: .whitespacesAndNewlines)
                onReject?(r.isEmpty ? nil : r)
            }
            Button(L10n.t("إلغاء", "Cancel"), role: .cancel) {}
        } message: {
            Text(L10n.t("سيصل السبب كرسالة إلى مقدّم الطلب.", "The reason will be sent as a message to the requester."))
        }
        // «إضافة عضو جديد» لا تمرّ بلا تأكيد: بلا تطابق (البند ٣)، أو مع تطابق رقم — تأكيد ثانٍ صريح (المكرّر)
        .dsAlert(newMemberAlertTitle, isPresented: $askNewMember) {
            Button(L10n.t("متابعة", "Continue"), role: linkPhones ? .destructive : nil) {
                errorText = nil
                step = .newMember
            }
            Button(L10n.t("إلغاء", "Cancel"), role: .cancel) {}
        } message: {
            Text(newMemberAlertMessage)
        }
    }

    private var classicBody: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                if let dot = Rules.dotIndex(kind, step: step) {
                    SignupStepDots(count: Rules.steps(kind).count, current: dot)
                }
                content
                if let errorText {
                    DSNoteCard(errorText, icon: "exclamationmark.triangle.fill", tint: DS.Color.error)
                }
                buttons
            }
            .padding(DS.Spacing.lg)
            .id(step == .confirm ? "confirm" : "\(step)")
            .transition(.opacity)
            .dsPanelContentHeight(extra: 0)
        }
    }

    // MARK: الشكل المعتمد (link-box.png) — خطوتا الرجل في «من العائلة»

    private var usesShell: Bool {
        kind == .familyJoin && (step == .applicant || step == .link)
    }

    /// ٥٦٠ نقطة، أو أقل على الشاشات الصغيرة
    private var shellHeight: CGFloat { min(560, UIScreen.main.bounds.height * 0.78) }

    private var shellBody: some View {
        VStack(spacing: 0) {
            JoinLinkHeader(title: shellTitle, subtitle: shellSubtitle,
                           step: step == .link || changingFather ? 1 : 0, currentLabel: shellStepLabel,
                           stepLabels: daughterStage > 0
                               ? [L10n.t("✓ البيانات", "✓ Details"),
                                  daughterStage == 1 ? L10n.t("٢ الأب", "2 Father") : L10n.t("✓ الأب", "✓ Father"),
                                  L10n.t("٣ التأكيد", "3 Confirm")] : nil,
                           stepIndex: daughterStage == 1 ? 1 : 2,
                           icon: shellIcon,
                           firstLabel: female ? L10n.t("١ البيانات", "1 Details") : nil,
                           onClose: onClose)
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: DS.Spacing.md) {
                    if let pid = placeFor, let c = shellCandidateList.first(where: { $0.id == pid }),
                       let m = shellMen.first(where: { $0.id == pid }) {
                        placeContent(c, m)
                    } else if newPlaceOpen, let f = newMemberUnder {
                        newPlaceContent(f)
                    } else if changingFather || daughterStage == 1 {
                        daughterFatherContent
                    } else if daughterStage == 2, let f = fatherPick {
                        daughterListContent(f)
                    } else {
                    // التواصل في مكان واحد: بداية الربط (خطوة «البيانات») — المالك ٢٠٢٦-١١-٢٩
                    JoinLinkApplicantCard(name: applicantName, line: shellApplicantLine,
                                          phone: step == .applicant && canDecide && (!female || canSeeFemalePhone) ? member?.phoneNumber : nil,
                                          female: female,
                                          trailing: changeFatherInCard ? (L10n.t(DaughterJoinRules.Ar.change, "Change"), { startChangeFather() }) : nil)
                    phoneNoteCard
                    if step == .applicant {
                        VStack(spacing: 0) {
                            ForEach(Array(dataRows.enumerated()), id: \.offset) { i, row in
                                if i > 0 { Divider() }
                                dataRow(row.label, row.value)
                            }
                        }
                        // «الأب الذي اختارته من الشجرة» + «تغيير الأب» (٠٢أ) أو «الأب غير موجود في الشجرة» (س١٧)
                        if female { chosenFatherBlock }
                    } else {
                        shellCandidates
                    }
                    }
                    if let errorText {
                        DSNoteCard(errorText, icon: "exclamationmark.triangle.fill", tint: DS.Color.error)
                    }
                }
                .padding(DS.Spacing.lg)
                .id("\(step)-\(placeFor?.uuidString ?? "")-\(newPlaceOpen)-\(daughterStage)-\(changingFather)")
                .transition(.opacity)
            }
            shellFooter
        }
        .frame(height: shellHeight)
        // اللوح بارتفاع المربّع نفسه (يقرأ القياس ويضيف هامشه) — زواياه على المربّع لا فوقه
        .dsPanelContentHeight(extra: -DS.Spacing.lg)
        .overlay {
            if showNewMemberBox {
                ZStack {
                    DS.Color.textPrimary.opacity(DS.Opacity.tintStroke)
                        .onTapGesture { showNewMemberBox = false }
                    JoinNewMemberConfirm(subtitle: newMemberBoxSubtitle, sentence: newMemberBoxSentence,
                                         under: newMemberUnder?.chainThreeName,
                                         onBack: { showNewMemberBox = false },
                                         onConfirm: {
                                             showNewMemberBox = false
                                             errorText = nil
                                             openNewPlace()
                                         })
                }
                .transition(.opacity)
            }
        }
        .overlay {
            if showLinkConfirm, let p = pickedCandidate {
                ZStack {
                    DS.Color.textPrimary.opacity(DS.Opacity.tintStroke)
                        .onTapGesture { showLinkConfirm = false }
                    let warn = linkConfirmWarning(p)
                    JoinNewMemberConfirm(title: L10n.t("تأكيد الربط", "Confirm link"),
                                         subtitle: L10n.t("لا يمكن التراجع عن الربط", "Linking can't be undone"),
                                         sentence: Text(L10n.t("سيُربط حساب \(applicantTwoNames) بسجلّ ", "\(applicantTwoNames)'s account will be linked to "))
                                             + Text(verbatim: p.threeNames).fontWeight(.semibold)
                                             + Text(verbatim: female ? linkConfirmHusband(p.id) : "")
                                             + Text(female ? L10n.t(" في شجرة النساء. لا يمكن التراجع عن الربط.", " in the women's tree. This can't be undone.")
                                                           : L10n.t(" في الشجرة. لا يمكن التراجع عن الربط.", " in the tree. This can't be undone.")),
                                         under: nil, warning: warn, linkIcon: warn == nil,
                                         confirmTitle: female ? L10n.t("نعم، اربطها", "Yes, link her") : L10n.t("نعم، اربطه", "Yes, link him"),
                                         onBack: { showLinkConfirm = false },
                                         onConfirm: {
                                             showLinkConfirm = false
                                             confirmFrom = .link
                                             execute(.link)
                                         })
                }
                .transition(.opacity)
            }
        }
        .overlay {
            if showNewDaughterConfirm, let f = fatherPick {
                ZStack {
                    DS.Color.textPrimary.opacity(DS.Opacity.tintStroke)
                        .onTapGesture { showNewDaughterConfirm = false }
                    let same = sameNameDaughter(of: f)
                    JoinNewMemberConfirm(title: L10n.t("إضافة بنت جديدة؟", "Add a new daughter?"),
                                         subtitle: L10n.t("تأكيد أخير", "Final check"),
                                         sentence: Text(L10n.t("ستُضاف ", "")) + Text(verbatim: applicantFirstWord).fontWeight(.semibold)
                                             + Text(L10n.t(" بنتاً جديدة تحت ", " will be added as a new daughter under "))
                                             + Text(verbatim: f.chainThreeName).fontWeight(.semibold)
                                             + Text(L10n.t(" في شجرة النساء، ويُربط حسابها بها.", " in the women's tree, and her account linked to it.")),
                                         under: nil,
                                         confirmTitle: L10n.t("نعم، أضفها", "Yes, add her"),
                                         footnote: same.map { L10n.t("له بنت باسم «\(first($0))» — اخترت أنها شخص آخر.",
                                                                     "He has a daughter named «\(first($0))» — you chose she's someone else.") },
                                         onBack: { showNewDaughterConfirm = false },
                                         onConfirm: {
                                             showNewDaughterConfirm = false
                                             confirmFrom = .newMember
                                             execute(.addAndLink)
                                         })
                }
                .transition(.opacity)
            }
        }
        .overlay {
            if addedResult {
                ZStack {
                    DS.Color.textPrimary.opacity(DS.Opacity.tintStroke)
                    JoinAddedResult(subtitle: JoinNameCompare.threeNames(applicantName, family: member?.familyName)
                                        + L10n.t(" · شجرة النساء", " · women's tree"),
                                    sentence: Text(L10n.t("أُضيفت ", "")) + Text(verbatim: applicantFirstWord).fontWeight(.semibold)
                                        + Text(L10n.t(" تحت ", " was added under "))
                                        + Text(verbatim: fatherPick?.chainThreeName ?? "").fontWeight(.semibold)
                                        + Text(L10n.t("، وفُعِّل حسابها، ووصلها إشعار القبول.", ", her account is active, and she was notified.")),
                                    onOpenTree: {
                                        onDone()
                                        TreeTabContainer.openWomenOnAppear = true
                                        NotificationCenter.default.post(name: .openWomenTree, object: nil)
                                    },
                                    onNext: { onDone() })
                }
                .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : DSMotion.fade, value: showNewMemberBox)
        .animation(reduceMotion ? nil : DSMotion.fade, value: showLinkConfirm)
        .animation(reduceMotion ? nil : DSMotion.fade, value: showNewDaughterConfirm)
        .animation(reduceMotion ? nil : DSMotion.fade, value: addedResult)
    }

    /// «المتقدّم · ذكر» (المالك ٢٠٢٦-١١-٢٩) — المتقدّمة: «مواليد 1998 · 28 سنة · قبل ساعة» ثم «الأب الذي اختارته: …» (٠٢أ/ب)
    private var shellApplicantLine: String {
        guard female else { return L10n.t("المتقدّم", "Applicant") + " · " + L10n.t(T.male, "Male") }
        let head = L10n.t("المتقدّمة", "Applicant")
        if step == .applicant {
            let parts = [member.flatMap { JoinCardInfo.birthText($0) }, requestAge].compactMap { $0 }
            return parts.isEmpty ? head + " · " + L10n.t(T.female, "Female") : parts.joined(separator: " · ")
        }
        if let f = chosenFatherName {
            return L10n.t(DaughterJoinRules.Ar.applicantFather(f), "Applicant · father she chose: \(f)")
        }
        if case .missing(let n, _) = adminFather {
            return head + " · " + L10n.t(DaughterJoinRules.Ar.missingFather(n), "Father not in the tree — she wrote: «\(n)»")
        }
        return head + " · " + L10n.t("لم تختر أباً — بحث بالاسم", "No father chosen — name search")
    }

    /// «تغيير» في بطاقة المتقدّمة بخطوة الربط (٠٢ب) — حين يقرّر ولها أب (مختار أو غير موجود)
    private var changeFatherInCard: Bool {
        guard female, kind == .familyJoin, step == .link, canDecide, !changingFather, daughterStage == 0 else { return false }
        return adminFather != .none
    }

    /// سطر «تغيير الأب» في بطاقة المتقدّمة أثناء اختيار الأب
    private var changeFatherLine: String {
        if case .missing(let n, _) = adminFather {
            return L10n.t(DaughterJoinRules.Ar.missingFather(n), "Father not in the tree — she wrote: «\(n)»")
        }
        if let f = chosenFatherName { return L10n.t(DaughterJoinRules.Ar.applicantFather(f), "Applicant · father she chose: \(f)") }
        return L10n.t("المتقدّمة · لم تختر أباً", "Applicant · no father chosen")
    }

    /// كتلة الأب في خطوة البيانات (٠٢أ): الاسم الكامل وكلماته المطابقة لاسمها خضراء + «الأب والجد مطابقان»، أو «الأب غير موجود»
    @ViewBuilder
    private var chosenFatherBlock: some View {
        switch adminFather {
        case .chosen(_, let n):
            let full = chosenFather?.fullName ?? n ?? ""
            if !full.isEmpty {
                let families = Array(FamilyNameCatalog.known)
                JoinChosenFatherBlock(content: .chosen(
                    words: DaughterJoinRules.fatherWords(father: full, applicant: applicantName, families: families),
                    matches: DaughterJoinRules.fatherAndGrandfatherMatch(father: full, applicant: applicantName, families: families)),
                    onChange: kind == .familyJoin && canDecide ? { startChangeFather() } : nil)
            }
        case .missing(let n, let dead):
            JoinChosenFatherBlock(content: .missing(name: n, deceased: dead),
                                  onChange: kind == .familyJoin && canDecide ? { startChangeFather() } : nil)
        case .none:
            EmptyView()
        }
    }

    // MARK: الأنثى بالشكل نفسه (link-box-female.png · new-daughter.png)

    /// الأب الذي اختارته عند التسجيل — من طلبها، أو من «تغيير الأب»
    private var chosenFather: FamilyMember? { overrideFather ?? womanRequest?.fatherId.flatMap(man) }

    /// معرّف الأب: «تغيير الأب» ثم أب الطلب (`legacy_invalid` وغير الموجود بلا معرّف)
    private var chosenFatherId: UUID? { overrideFather?.id ?? womanRequest?.fatherId }

    private var chosenFatherName: String? {
        if let f = chosenFather { return JoinNameCompare.threeNames(f.fullName, family: f.familyName) }
        let n = (womanRequest?.fatherName ?? "").trimmingCharacters(in: .whitespaces)
        return n.isEmpty ? nil : n
    }

    /// ما يعرضه مربّع البيانات عن الأب: المختار من الشجرة، أو «الأب غير موجود» (س١٧)، أو لا شيء (طلب قديم بلا أب، `legacy_invalid`)
    private var adminFather: DaughterJoinRules.AdminFather {
        if let f = overrideFather { return .chosen(id: f.id, name: f.fullName) }
        return DaughterJoinRules.adminFather(womanRequest?.father)
    }

    /// رجل الشجرة بمعرّفه (والمعاينة بلا سيرفر)
    private func man(_ id: UUID) -> FamilyMember? {
        if let m = memberVM.member(byId: id) { return m }
        #if DEBUG
        return previewSeed?.men.first { $0.id == id }
        #else
        return nil
        #endif
    }

    /// رجال الشجرة للبحث عن الأب
    private var menPool: [FamilyMember] {
        #if DEBUG
        if let seed = previewSeed { return memberVM.allMembers + seed.men }
        #endif
        return memberVM.allMembers
    }

    /// «الأب الذي اختارته» — كلمتان للعناوين القصيرة («بنات اياد عبدالحميد»)
    private var chosenFatherTwoNames: String? {
        if let f = chosenFather { return AdminJoinBoxRules.displayWords(f.fullName).prefix(2).joined(separator: " ") }
        return chosenFatherName.map { AdminJoinBoxRules.displayWords($0).prefix(2).joined(separator: " ") }
    }

    /// «تغيير الأب»: البحث برجال الشجرة مملوءاً بالاسم المكتوب (الأب غير موجود) أو باسم الأب الحالي
    private func startChangeFather() {
        errorText = nil
        placeFor = nil
        let seed: String
        switch adminFather {
        case .missing(let n, _): seed = n
        case .chosen(_, let n): seed = AdminJoinBoxRules.displayWords(n ?? chosenFather?.fullName ?? "").prefix(3).joined(separator: " ")
        case .none: seed = (member.map { JoinNameCompare.typedWords($0) } ?? []).dropFirst().prefix(2).joined(separator: " ")
        }
        daughterQuery = seed
        daughterApplied = seed
        fatherPick = nil
        withAnimation(reduceMotion ? nil : DSMotion.fade) { changingFather = true }
    }

    /// الأب المختار في «تغيير الأب» ← الربط بين بناته
    private func applyChangedFather() {
        guard let f = fatherPick else { return }
        overrideFather = f
        changingFather = false
        picked = nil
        step = .link
        preselectDaughter()
    }

    /// اختيار مسبق: بنت واحدة فقط باسمها الأول تحت الأب، بلا حساب لغيرها، ولا أخت بنفس الاسم
    private func preselectDaughter() {
        guard picked == nil, confirmPick == nil, let fid = chosenFatherId, let m = member else { return }
        let key = NameMatcher.linkKey(m.nameUnits.first ?? m.firstName)
        let same = daughters(of: fid).filter { NameMatcher.linkKey(first($0)) == key }
        if same.count == 1, let w = same.first, !womanLocked(w) { picked = w.id }
    }

    private func womanLookup(_ id: UUID) -> FamilyMember? {
        man(id) ?? women.first { $0.id == id }
    }

    /// بنات رجل في شجرة النساء (`parent_id`)
    private func daughters(of id: UUID) -> [FamilyMember] {
        women.filter { $0.isFemale && $0.fatherId == id }.sorted { ($0.sortOrder ?? 0) < ($1.sortOrder ?? 0) }
    }

    /// المرشّحات: بنات الأب الذي اختارته، وإلا بحث بالاسم في شجرة النساء
    private var femalePeople: [FamilyMember] {
        guard let m = member else { return [] }
        // «ابحث في شجرة النساء يدوياً» (العيّنة a3): نتائج البحث وحدها
        if manualOpen { return manualResults }
        var out: [FamilyMember]
        if let fid = chosenFatherId {
            out = daughters(of: fid)
        } else {
            let families = NameMatcher.familyKeys()
            let applicant = NameMatcher.chain(m.fullName, families: families)
            out = women.filter(\.isFemale).compactMap { w -> (FamilyMember, NameMatcher.Result)? in
                let r = NameMatcher.compare(applicant, NameMatcher.chain(w.fullName, families: families))
                return r.isStrong ? (w, r) : nil
            }
            .sorted { NameMatcher.ranksBefore($0.1, $1.1) }.prefix(8).map(\.0)
        }
        let shown = Set(out.map(\.id))
        return out + manualResults.filter { !shown.contains($0.id) }
    }

    private func womanLocked(_ w: FamilyMember) -> Bool {
        guard let m = member else { return false }
        if w.isDeceased == true { return true }
        #if DEBUG
        if previewSeed?.locked.contains(w.id) == true { return true }
        #endif
        return WomenStore.linkedUserByWoman[w.id].map { $0 != m.id } ?? false
    }

    /// بطاقة مرشّحة: الاسم كاملاً بالكلمة المختلفة حمراء، «الاسم مطابق» / «الأب أو الجد مختلف»، الزوج حين يتشابه اسمان، والحساب
    private func womanCandidate(_ w: FamilyMember, among list: [FamilyMember]) -> JoinLinkCandidate? {
        guard let applicant = member else { return nil }
        let r = JoinNameCompare.compare(w, applicant: applicant, member: womanLookup)
        var chips: [JoinLinkChip] = []
        if r.firstSame {
            chips += Self.lineageChips(r, nameChip: L10n.t("الاسم مطابق", "Name matches"))
        } else if r.steps.prefix(2).contains(where: { !$0.ok }) {
            chips.append(JoinLinkChip(text: L10n.t("الأب أو الجد مختلف", "Father or grandfather differs"), tone: .amber))
        }
        let key = NameMatcher.linkKey(first(w))
        if list.filter({ NameMatcher.linkKey(first($0)) == key }).count > 1 {
            if let h = w.husbandId.flatMap(womanLookup) {
                chips.append(JoinLinkChip(text: L10n.t("زوجة: \(h.chainThreeName)", "Wife of \(h.chainThreeName)"), tone: .grey))
            } else {
                chips.append(JoinLinkChip(text: L10n.t("بلا زوج مسجّل", "No husband recorded"), tone: .grey))
            }
        }
        if let y = JoinMatchTiers.year(w.birthDate).flatMap({ Int($0) }), let g = r.birthGap {
            chips.append(abs(g) <= 2 ? JoinLinkChip(text: L10n.t("مواليد \(y)", "Born \(y)"), tone: .green)
                         : JoinLinkChip(text: L10n.t("مواليد \(y) · بفرق " + JoinNameCompare.years(abs(g)), "Born \(y) · \(abs(g)) yrs apart"), tone: .red))
        }
        let locked = womanLocked(w)
        let dead = w.isDeceased == true
        chips.append(JoinLinkChip(text: dead ? L10n.t("متوفاة", "Deceased")
                                  : locked ? L10n.t("لها حساب دخول", "Has a login") : L10n.t("بلا حساب", "No account"), tone: .grey))
        return JoinLinkCandidate(id: w.id, name: r, spokenName: w.fullName, chips: chips,
                                 lockReason: dead ? L10n.t("متوفاة — لا يمكن الربط بها", "Deceased — can't link to her")
                                     : locked ? L10n.t("لها حساب دخول — لا يمكن الربط بها", "She has a login — can't link to her") : nil,
                                 threeNames: JoinNameCompare.threeNames(w.fullName, family: w.familyName),
                                 birthYear: JoinMatchTiers.year(w.birthDate))
    }

    /// بنتان فأكثر باسمها الأول تحت الأب الذي اختارته
    private var sameNameSisters: Int {
        guard let fid = chosenFatherId, let m = member else { return 0 }
        let key = NameMatcher.linkKey(m.nameUnits.first ?? m.firstName)
        return daughters(of: fid).filter { NameMatcher.linkKey(first($0)) == key }.count
    }

    /// بنت الأب بنفس اسمها (لتنبيه «بنت جديدة»)
    private func sameNameDaughter(of f: FamilyMember) -> FamilyMember? {
        guard let m = member else { return nil }
        let key = NameMatcher.linkKey(m.nameUnits.first ?? m.firstName)
        return daughters(of: f.id).first { NameMatcher.linkKey(first($0)) == key }
    }

    /// «بنت جديدة بدل الربط»: الأب الذي اختارته ← بناته، وإلا اختيار الأب أولاً
    private func openNewDaughter() {
        errorText = nil
        placeFor = nil
        if let f = chosenFather {
            fatherPick = f
            daughterStage = 2
        } else {
            let typed = member.map(JoinNameCompare.typedWords) ?? []
            daughterQuery = typed.dropFirst().prefix(2).joined(separator: " ")
            daughterApplied = daughterQuery
            fatherPick = daughterFatherResults.first
            daughterStage = 1
        }
    }

    /// رجال الشجرة بالاسم المكتوب — مع عدد بناتهم في شجرة النساء
    private var daughterFatherResults: [FamilyMember] {
        let q = daughterApplied.trimmingCharacters(in: .whitespaces)
        guard q.count >= 2 else { return [] }
        let men = menPool.filter { !$0.isFemale && $0.role != .pending && $0.hasName }
        return Array(NameSearch.filter(men, query: q) { $0.fullName }.prefix(8))
    }

    private func daughtersCountText(_ n: Int) -> String {
        switch n {
        case 0: return L10n.t("بلا بنات", "No daughters")
        case 1: return L10n.t("له بنت واحدة", "One daughter")
        case 2: return L10n.t("له بنتان", "Two daughters")
        case 3...10: return L10n.t("له \(n) بنات", "\(n) daughters")
        default: return L10n.t("له \(n) بنتاً", "\(n) daughters")
        }
    }

    @ViewBuilder
    private var daughterFatherContent: some View {
        JoinLinkApplicantCard(name: applicantName, line: changingFather ? changeFatherLine
                                                    : L10n.t("المتقدّمة · لم تختر أباً", "Applicant · no father chosen"), female: true)
        if changingFather, case .missing = adminFather {
            DSNoteCard(L10n.t(DaughterJoinRules.Ar.missingGuide, "Add the father from «Tree» with the admin tools, then pick him from «Change father»."),
                       icon: "info.circle.fill", tint: DS.Color.info)
        }
        DSSearchField(text: $daughterQuery, placeholder: L10n.t("اسم الأب", "Father's name"))
            .task(id: daughterQuery) {
                try? await Task.sleep(nanoseconds: 250_000_000)
                if !Task.isCancelled { daughterApplied = daughterQuery }
            }
        let list = daughterFatherResults
        HStack {
            Text(L10n.t("رجال في الشجرة بهذا الاسم", "Men in the tree with this name"))
            Spacer(minLength: DS.Spacing.sm)
            Text(L10n.t("\(list.count) نتائج", "\(list.count) results"))
        }
        .dsFont(.caption)
        .foregroundColor(DS.Color.textTertiary)
        ForEach(list) { m in
            let on = fatherPick?.id == m.id
            let shape = RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous)
            Button { fatherPick = m } label: {
                HStack(spacing: DS.Spacing.md) {
                    Image(systemName: on ? "largecircle.fill.circle" : "circle")
                        .dsGlyph(DS.Glyph.xl, weight: .regular)
                        .foregroundColor(on ? DS.Color.successFill : DS.Color.cardBorderStrong)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                        Text(verbatim: m.fullName).dsFont(.rowTitle).fontWeight(.semibold)
                            .foregroundColor(DS.Color.textPrimary).lineLimit(2)
                        Text((m.isDeceased == true ? L10n.t("متوفى · ", "Deceased · ") : "") + daughtersCountText(daughters(of: m.id).count))
                            .dsFont(.caption).foregroundColor(DS.Color.textTertiary)
                    }
                    Spacer(minLength: 0)
                }
                .padding(DS.Spacing.md)
                .background(shape.fill(on ? DS.Color.success.opacity(DS.Opacity.tintFillFaint) : DS.Color.surface))
                .overlay(shape.strokeBorder(on ? DS.Color.successFill : DS.Color.cardBorder,
                                            lineWidth: on ? DS.Border.widthBold : DS.Border.width))
                .contentShape(shape)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        }
    }

    @ViewBuilder
    private func daughterListContent(_ f: FamilyMember) -> some View {
        JoinLinkApplicantCard(name: applicantName,
                              line: L10n.t("المتقدّمة · الأب: \(f.chainThreeName)", "Applicant · father: \(f.chainThreeName)"),
                              female: true)
        let list = daughters(of: f.id)
        let same = sameNameDaughter(of: f)
        if let same {
            DSNoteCard(L10n.t("له بنت بنفس الاسم: «\(JoinNameCompare.threeNames(same.fullName, family: same.familyName))» — تأكّد أنها ليست هي قبل الإضافة.",
                              "He has a daughter with the same name: «\(JoinNameCompare.threeNames(same.fullName, family: same.familyName))» — make sure it isn't her before adding."),
                       icon: "exclamationmark.triangle.fill", tint: DS.Color.warning)
        }
        HStack {
            Text(L10n.t("بنات \(f.chainThreeName) الحاليّات", "\(f.chainThreeName)'s current daughters"))
            Spacer(minLength: DS.Spacing.sm)
            Text(daughtersCountText(list.count))
        }
        .dsFont(.caption)
        .foregroundColor(DS.Color.textTertiary)
        if list.isEmpty {
            DSNoteCard(L10n.t("لا بنات له في شجرة النساء بعد.", "He has no daughters in the women's tree yet."),
                       icon: "info.circle.fill", tint: DS.Color.info)
        }
        ForEach(list) { d in
            let isSame = d.id == same?.id
            let shape = RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous)
            HStack(spacing: DS.Spacing.sm) {
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(verbatim: d.fullName).dsFont(.rowTitle).fontWeight(isSame ? .semibold : .regular)
                        .foregroundColor(DS.Color.textPrimary).lineLimit(2)
                    Text(verbatim: [d.husbandId.flatMap(womanLookup).map { L10n.t("زوجة: \($0.chainThreeName)", "Wife of \($0.chainThreeName)") },
                                    d.isDeceased == true ? L10n.t("متوفاة", "Deceased")
                                        : womanLocked(d) ? L10n.t("لها حساب", "Has an account") : L10n.t("بلا حساب", "No account")]
                        .compactMap { $0 }.joined(separator: " · "))
                        .dsFont(.caption).foregroundColor(DS.Color.textTertiary)
                }
                Spacer(minLength: 0)
                if isSame {
                    DSStatusChip(text: L10n.t("نفس الاسم", "Same name"), tint: DS.Color.warning, size: .mini)
                }
            }
            .padding(DS.Spacing.md)
            .background(shape.fill(isSame ? DS.Color.warning.opacity(DS.Opacity.tintFillFaint) : DS.Color.surface))
            .overlay(shape.strokeBorder(isSame ? DS.Color.warning.opacity(DS.Opacity.tintStroke) : DS.Color.cardBorder,
                                        lineWidth: DS.Border.width))
            .accessibilityElement(children: .combine)
        }
    }

    /// شرائح النسب من روابط الآباء: الأب والجد مطابقان (أخضر، أو `nameChip`) · مختلف · غير مسجّل — وجدّ الأب المختلف وحده
    /// شريحة كهرمانية مستقلّة لا تقلب الحكم
    static func lineageChips(_ r: JoinNameCompare.Result, nameChip: String?) -> [JoinLinkChip] {
        if r.steps.prefix(2).contains(where: { !$0.ok }) {
            return [JoinLinkChip(text: L10n.t("الأب أو الجد مختلف", "Father or grandfather differs"), tone: .amber)]
        }
        if r.steps.isEmpty { return [JoinLinkChip(text: L10n.t("الأب والجد غير مسجّلين", "Father and grandfather not in the tree"), tone: .amber)] }
        if r.steps.count == 1 { return [JoinLinkChip(text: L10n.t("الجد غير مسجّل", "Grandfather not in the tree"), tone: .amber)] }
        var out: [JoinLinkChip] = []
        if let nameChip { out.append(JoinLinkChip(text: nameChip, tone: .green)) }
        if r.steps.count > 2, !r.steps[2].ok { out.append(JoinLinkChip(text: L10n.t("جدّ الأب مختلف", "Great-grandfather differs"), tone: .amber)) }
        return out
    }

    /// المرشّحون مرة واحدة لكل تغيّر في مدخلاتهم (لا لكل قراءة في الرسم — المنتقد ٢٠٢٦-١١-٢٩)
    private final class CandidateCache {
        var key = ""
        var list: [JoinLinkCandidate] = []
    }
    @State private var candidateCache = CandidateCache()

    private var shellCandidateList: [JoinLinkCandidate] {
        let key = phones.map { "\($0.id)\($0.hasLogin.map { String($0) } ?? "?")" }.joined()
            + suggestedMen.map(\.id.uuidString).joined() + manualApplied + "\(memberVM.allMembers.count)"
            + "\(women.count)-\(chosenFatherId?.uuidString ?? "")-\(manualOpen)"
        if candidateCache.key == key { return candidateCache.list }
        // المقفولون (متوفاة/له حساب) آخر القائمة — بعد القابلين للربط، والترتيب داخل كلٍّ كما هو
        let built = buildCandidateList()
        let list = built.filter { $0.lockReason == nil } + built.filter { $0.lockReason != nil }
        candidateCache.key = key
        candidateCache.list = list
        return list
    }

    /// المرشّحون بالشكل الجديد: تطابق الرقم أولاً ثم مطابقات الاسم — والحقائق القصيرة (النسب من روابط الآباء)
    private func buildCandidateList() -> [JoinLinkCandidate] {
        guard let applicant = member else { return [] }
        if female {
            let list = femalePeople
            return list.compactMap { womanCandidate($0, among: list) }
        }
        let men = shellMen
        let lookup: (UUID) -> FamilyMember? = { memberVM.member(byId: $0) }
        return men.map { m in
            let r = JoinNameCompare.compare(m, applicant: applicant, member: lookup)
            let phone = phones.first { $0.id == m.id }
            var chips: [JoinLinkChip] = []
            if let phone {
                chips.append(JoinLinkChip(text: JoinPhoneMatcher.badge, tone: phone.confident ? .solidGreen : .solidAmber))
            }
            if phone != nil && r.firstDiffers {
                chips.append(JoinLinkChip(text: L10n.t("الاسم الأول مختلف", "First name differs"), tone: .amber))
            }
            chips += Self.lineageChips(r, nameChip: phone != nil && r.firstDiffers ? nil
                                           : L10n.t("الأب والجد مطابقان", "Father and grandfather match"))
            let year = JoinMatchTiers.year(m.birthDate)
            // الميلاد فقط حين يُعرف للطرفين — بفرق أكثر من سنتين أحمر
            if let y = year.flatMap({ Int($0) }), let g = r.birthGap {
                let d = -g
                if abs(d) <= 2 {
                    chips.append(JoinLinkChip(text: L10n.t("مواليد \(y)", "Born \(y)"), tone: .green))
                } else {
                    let gap = d > 0 ? L10n.t("أكبر " + JoinNameCompare.byYears(d), "\(d) yrs older") : L10n.t("أصغر " + JoinNameCompare.byYears(-d), "\(-d) yrs younger")
                    chips.append(JoinLinkChip(text: L10n.t("مواليد \(y) · ", "Born \(y) · ") + gap, tone: .red))
                }
            }
            let locked = phone.map { $0.hasLogin == true } ?? false
            if locked {
                chips.append(JoinLinkChip(text: L10n.t("له حساب دخول", "Has a login"), tone: .grey))
            } else if phone == nil || phone?.hasLogin == false {
                chips.append(JoinLinkChip(text: L10n.t("بلا حساب", "No account"), tone: .grey))
            }
            return JoinLinkCandidate(id: m.id, name: r, spokenName: m.fullName, chips: chips,
                                     lockReason: locked ? JoinPhoneMatcher.loginLocked : nil,
                                     threeNames: JoinNameCompare.threeNames(m.fullName, family: m.familyName),
                                     birthYear: year)
        }
    }

    @ViewBuilder
    private var shellCandidates: some View {
        let list = shellCandidateList
        if female && sameNameSisters >= 2 {
            DSNoteCard(L10n.t("بنتان بنفس الاسم تحت نفس الأب — تأكّد من الزوج قبل الاختيار.",
                              "Two daughters with the same name under the same father — check the husband before picking."),
                       icon: "exclamationmark.triangle.fill", tint: DS.Color.warning)
        }
        HStack {
            if female && manualOpen {
                Text(L10n.t(DaughterJoinRules.Ar.manualHeader, "Search the women's tree"))
            } else if female {
                Text(chosenFatherId != nil
                     ? L10n.t(DaughterJoinRules.Ar.daughtersOf(chosenFatherTwoNames ?? ""), "\(chosenFatherTwoNames ?? "")'s daughters in the women's tree")
                     : L10n.t("أسماء مشابهة في شجرة النساء", "Similar names in the women's tree"))
            } else {
                Text(L10n.t("اختر سجلّه في الشجرة", "Pick his record in the tree"))
            }
            Spacer(minLength: DS.Spacing.sm)
            Text(female && manualOpen ? ""
                 : female && chosenFatherId != nil ? DaughterJoinRules.daughtersCount(list.count, sameName: sameNameSisters)
                 : female && sameNameSisters >= 2 ? L10n.t("بنتان بنفس الاسم", "Two with the same name")
                 : list.count == 0 ? L10n.t("لا تطابق", "No match")
                 : list.count == 1 ? (female ? L10n.t("واحدة", "One") : L10n.t("تطابق واحد", "One match"))
                 : list.count == 2 ? (female ? L10n.t("اثنتان", "Two") : L10n.t("مرشّحان", "Two candidates"))
                 : (female ? L10n.t("\(list.count) بنات", "\(list.count) daughters") : L10n.t("\(list.count) مرشّحين", "\(list.count) candidates")))
        }
        .dsFont(.caption)
        .foregroundColor(DS.Color.textTertiary)
        // المتقدّمة: حقل البحث اليدوي تحت عنوانه والنتائج تحته (العيّنة a3)
        if female && manualOpen { manualField }
        if list.isEmpty && !(female && manualOpen) {
            DSNoteCard(female ? L10n.t("لا توجد بنت بهذا الاسم في شجرة النساء. الموافقة تُضيفها بنتاً جديدة بعد التأكيد.",
                                       "No daughter with this name in the women's tree. Approving adds her as a new daughter after confirmation.")
                              : L10n.t("لا يوجد تطابق في الشجرة. الموافقة تُضيفه عضواً جديداً بعد التأكيد.",
                                       "No match in the tree. Approving adds him as a new member after confirmation."),
                       icon: "person.badge.plus", tint: DS.Color.warning)
        }
        ForEach(Array(list.enumerated()), id: \.element.id) { i, c in
            // بنات الأب الذي اختارته: بلا «مكانها في الشجرة» — الأب معروف (العيّنات ٠٢ب وa1–a3)
            JoinLinkCandidateCard(candidate: c, selected: picked == c.id, onTap: {
                picked = picked == c.id ? nil : c.id
            }, onPlace: female && chosenFatherId != nil ? nil : { placeFor = c.id }, female: female)
            .dsStaggerIn(i)
        }
        if manualOpen {
            if !female { manualField }
        } else {
            JoinLinkManualRow(title: female ? L10n.t("ابحث في شجرة النساء يدوياً", "Search the women's tree manually")
                                            : L10n.t("ابحث في الشجرة يدوياً", "Search the tree manually")) { manualOpen = true }
        }
    }

    private var manualField: some View {
        DSSearchField(text: $manualQuery, placeholder: L10n.t("اسم صاحب السجلّ", "Name of the record"))
            .task(id: manualQuery) {
                try? await Task.sleep(nanoseconds: 250_000_000)
                if !Task.isCancelled { manualApplied = manualQuery }
            }
    }

    /// نتائج البحث اليدوي: رجال الشجرة الأحياء بلا رقم ولا حساب (نفس شرط مرشّحي الربط)
    private var manualResults: [FamilyMember] {
        let q = manualApplied.trimmingCharacters(in: .whitespaces)
        guard manualOpen, q.count >= 2, let m = member else { return [] }
        if female {
            return Array(NameSearch.filter(women.filter(\.isFemale), query: q) { $0.fullName }.prefix(6))
        }
        let accounts = AdminAccountsStore.shared
        let men = memberVM.allMembers.filter { x in
            !x.isFemale && x.role != .pending && x.id != m.id && x.hasName && x.isDeceased != true
                && (x.phoneNumber ?? "").trimmingCharacters(in: .whitespaces).isEmpty && accounts.info(x.id) == nil
        }
        return Array(NameSearch.filter(men, query: q) { $0.fullName }.prefix(6))
    }

    private var pickedCandidate: JoinLinkCandidate? {
        guard let picked else { return nil }
        if let c = shellCandidateList.first(where: { $0.id == picked }) { return c.lockReason == nil ? c : nil }
        // «ربط بها» من بنات أب آخر اختير في «بنت جديدة»
        if female, let w = women.first(where: { $0.id == picked }), let c = womanCandidate(w, among: [w]), c.lockReason == nil { return c }
        return nil
    }

    @ViewBuilder
    private var shellFooter: some View {
        if let pid = placeFor, let c = shellCandidateList.first(where: { $0.id == pid }),
           let m = shellMen.first(where: { $0.id == pid }) {
            placeFooter(c, matches: placeTree(m).matches)
        } else if newPlaceOpen, let f = newMemberUnder {
            JoinLinkFooter(summary: nil, rejectEnabled: canDecide,
                           primaryTitle: L10n.t("إضافة \(applicantFirstWord) هنا", "Add \(applicantFirstWord) here"),
                           primaryGreen: true, primaryEnabled: canDecide, busy: busy,
                           links: [(L10n.t("‹ رجوع للبيانات", "‹ Back to details"), { newPlaceOpen = false; errorText = nil; step = .applicant }),
                                   (L10n.t("اختيار أب آخر", "Pick another father"), { newPlaceOpen = false; errorText = nil; step = .newMember })],
                           onReject: onReject == nil ? nil : { reason = ""; askReason = true },
                           onPrimary: { fatherPick = f; confirmFrom = .newMember; execute(.addAndLink) })
        } else if changingFather {
            // «تغيير الأب» ← بنات الأب المختار في خطوة الربط
            JoinStepFooter(summary: fatherPick.map { f in Text(L10n.t("الأب: ", "Father: ")) + Text(verbatim: f.chainThreeName).fontWeight(.semibold) },
                           leadingTitle: L10n.t("رجوع", "Back"),
                           onLeading: { withAnimation(reduceMotion ? nil : DSMotion.fade) { changingFather = false } },
                           primaryTitle: L10n.t("التالي: الربط", "Next: link"), primaryGreen: false,
                           primaryEnabled: canDecide && fatherPick != nil, busy: busy,
                           onPrimary: { applyChangedFather() })
        } else if daughterStage == 1 {
            JoinStepFooter(summary: fatherPick.map { f in Text(L10n.t("ستُضاف تحت ", "Will be added under ")) + Text(verbatim: f.chainThreeName).fontWeight(.semibold) },
                           leadingTitle: L10n.t("رجوع", "Back"), onLeading: { daughterStage = 0 },
                           primaryTitle: L10n.t("التالي", "Next"), primaryGreen: false,
                           primaryEnabled: canDecide && fatherPick != nil, busy: busy,
                           onPrimary: { daughterStage = 2 })
        } else if daughterStage == 2, let f = fatherPick {
            let same = sameNameDaughter(of: f)
            JoinStepFooter(summary: same == nil ? Text(L10n.t("ستُضاف بنتاً جديدة تحت ", "Will be added as a new daughter under ")) + Text(verbatim: f.chainThreeName).fontWeight(.semibold)
                                               : Text(L10n.t("إن كانت هي: اربطها بها بدل الإضافة", "If it's her: link to her instead of adding")),
                           leadingTitle: same == nil ? L10n.t("رجوع", "Back") : L10n.t("ربط بها", "Link to her"),
                           leadingOutline: same != nil,
                           onLeading: {
                               if let same {
                                   // بنتان فأكثر بالاسم نفسه: الرجوع للقائمة للاختيار بالزوج؛ وواحدة: مباشرة (والتأكيد يذكر زوجها)
                                   let key = NameMatcher.linkKey(first(same))
                                   let twins = daughters(of: f.id).filter { NameMatcher.linkKey(first($0)) == key }
                                   daughterStage = 0
                                   step = .link
                                   if twins.count >= 2 || womanLocked(same) {
                                       picked = nil
                                   } else {
                                       picked = same.id
                                       showLinkConfirm = true
                                   }
                               } else {
                                   daughterStage = chosenFather == nil ? 1 : 0
                               }
                           },
                           primaryTitle: L10n.t("إضافة بنت جديدة", "Add a new daughter"), primaryGreen: true,
                           primaryEnabled: canDecide && womanRequest != nil, busy: busy,
                           links: chosenFather == nil ? [(L10n.t("‹ اختيار أب آخر", "‹ Pick another father"), { daughterStage = 1 })]
                                                      : [(L10n.t("‹ رجوع للربط", "‹ Back to linking"), { daughterStage = 0 })],
                           onPrimary: { showNewDaughterConfirm = true })
        } else if step == .applicant {
            // المتقدّمة: كتلة الأب تقول ما بعدها — بلا سطر الملخّص (العيّنة ٠٢أ)
            JoinLinkFooter(summary: female ? nil : Text(L10n.t("راجع البيانات ثم انتقل لاختيار سجلّه في الشجرة.",
                                                "Review the details, then pick his record in the tree.")),
                           rejectEnabled: canDecide, primaryTitle: L10n.t(T.toLink, "Next: link"),
                           primaryGreen: false, primaryEnabled: canDecide, busy: busy,
                           links: shellApplicantLinks,
                           onReject: onReject == nil ? nil : { reason = ""; askReason = true },
                           onPrimary: { errorText = nil; step = .link })
        } else if nothingToLink {
            JoinLinkFooter(summary: Text(female ? L10n.t("لا يوجد سجلّ لها في شجرة النساء.", "She has no record in the women's tree.")
                                                : L10n.t("لا يوجد سجلّ له في الشجرة.", "He has no record in the tree.")),
                           rejectEnabled: canDecide,
                           primaryTitle: female ? L10n.t("إضافة بنت جديدة لشجرة النساء", "Add a new daughter to the women's tree")
                                                : L10n.t("إضافة عضو جديد للشجرة", "Add a new member to the tree"),
                           primaryGreen: true, primaryEnabled: canDecide, busy: busy,
                           links: [(L10n.t("‹ رجوع للبيانات", "‹ Back to details"), { errorText = nil; step = .applicant })],
                           onReject: onReject == nil ? nil : { reason = ""; askReason = true },
                           onPrimary: { if female { openNewDaughter() } else { openNewPlace() } })
        } else {
            let pick = pickedCandidate
            // كل المرشّحات مقفولة (لها حساب/متوفاة) — «لا سجلّ متاح للربط» (العيّنة a2)
            let noneLinkable = female && !shellCandidateList.isEmpty && shellCandidateList.allSatisfy { $0.lockReason != nil }
            let summary: Text = pick.map { p in
                Text(female ? L10n.t("سيُربط حسابها بسجلّ ", "Her account will be linked to ") : L10n.t("سيُربط حسابه بسجلّ ", "His account will be linked to "))
                + Text(verbatim: p.threeNames).fontWeight(.semibold).foregroundColor(DS.Color.textPrimary)
                + Text(female && !manualOpen ? L10n.t(" في شجرة النساء", " in the women's tree") : "")
            } ?? Text(noneLinkable ? L10n.t(DaughterJoinRules.Ar.noneAvailable, "No record available to link")
                                   : L10n.t("لم تختر سجلاً بعد", "No record picked yet"))
            JoinLinkFooter(summary: summary, rejectEnabled: canDecide,
                           primaryTitle: pick.map { female ? L10n.t(DaughterJoinRules.Ar.confirmLink, "Confirm link")
                                                           : L10n.t("ربط بـ \($0.threeNames)", "Link to \($0.threeNames)") }
                               ?? L10n.t("اختر الشخص الصحيح", "Pick the right person"),
                           primaryGreen: true, primaryEnabled: canDecide && pick != nil, busy: busy,
                           links: [(L10n.t("‹ رجوع للبيانات", "‹ Back to details"), { errorText = nil; step = .applicant }),
                                   (female ? L10n.t("بنت جديدة بدل الربط", "New daughter instead") : L10n.t("عضو جديد بدل الربط", "New member instead"), {
                                       errorText = nil
                                       if female { openNewDaughter() }
                                       else if linkPhones { showNewMemberBox = true } else { openNewPlace() }
                                   })],
                           onReject: onReject == nil ? nil : { reason = ""; askReason = true },
                           primaryIcon: female && pick != nil ? "link" : nil,
                           onPrimary: { showLinkConfirm = true })
        }
    }

    private var shellApplicantLinks: [(title: String, action: () -> Void)] {
        var out: [(title: String, action: () -> Void)] = []
        if let onDetails { out.append((L10n.t(T.details, "All details"), onDetails)) }
        if canDecide { out.append((L10n.t(T.askMissing, "Request missing details"), { errorText = nil; step = .askMissing })) }
        // المتقدّمة: «طلب استكمال البيانات» أولاً (العيّنة ٠٢أ)
        return female ? out.reversed() : out
    }

    // MARK: «مكانه في الشجرة» و«أين سيُضاف» (link-tree.png)

    private var shellTitle: String {
        if placeFor != nil { return female ? L10n.t("مكانها في الشجرة", "Her place in the tree") : L10n.t("مكانه في الشجرة", "His place in the tree") }
        if changingFather { return L10n.t(DaughterJoinRules.Ar.changeFather, "Change father") }
        if daughterStage > 0 { return L10n.t("بنت جديدة", "New daughter") }
        // المتقدّمة في خطوة البيانات: «طلب انضمام» (العيّنة ٠٢أ)، وفي الربط «ربط بشجرة النساء» (٠٢ب)
        if female && step == .applicant { return L10n.t(T.joinTitle, "Join request") }
        if female { return L10n.t("ربط بشجرة النساء", "Link in the women's tree") }
        // بلا تطابق رقم هذه الصفحة هي التأكيد نفسه (المنتقد ٢٠٢٦-١١-٢٩)
        if newPlaceOpen { return linkPhones ? L10n.t("أين سيُضاف", "Where he'll be added") : L10n.t("تأكيد الإضافة", "Confirm adding") }
        return L10n.t("ربط بالشجرة", "Link to the tree")
    }

    private var shellIcon: String {
        if changingFather || daughterStage > 0 { return "person.fill" }
        return female && step == .applicant ? "person.badge.plus" : "link"
    }

    private var shellSubtitle: String {
        if let pid = placeFor, let m = shellMen.first(where: { $0.id == pid }) { return m.fullName }
        if newPlaceOpen { return applicantName }
        if changingFather { return L10n.t("اختر أباها من الشجرة", "Pick her father from the tree") }
        if daughterStage == 1 { return L10n.t("اختر أباها أولاً", "Pick her father first") }
        if daughterStage == 2 { return L10n.t("تحقّق من بنات الأب", "Check the father's daughters") }
        if female {
            let origin: String
            if case .missing = adminFather, overrideFather == nil {
                origin = L10n.t(T.fromFamily, "From the family") + " · " + L10n.t(DaughterJoinRules.Ar.inboxFatherMissing, "Father not in the tree")
            } else {
                origin = loaded && chosenFatherId == nil ? L10n.t("لم تختر أباً", "No father chosen") : L10n.t(T.fromFamily, "From the family")
            }
            // خطوة البيانات: «أنثى · من العائلة · اليوم 11:20 ص» (٠٢أ)؛ الربط: «طلب انضمام · أنثى · من العائلة» (٠٢ب)
            if step == .applicant {
                return ([L10n.t(T.female, "Female"), origin] + [requestTime].compactMap { $0 }).joined(separator: " · ")
            }
            return L10n.t(T.joinTitle, "Join request") + " · " + L10n.t(T.female, "Female") + " · " + origin
        }
        return L10n.t(T.joinTitle, "Join request") + " · "
            + (kind == .outsideJoin ? L10n.t(T.fromOutside, "From outside the family") : L10n.t(T.fromFamily, "From the family"))
    }

    /// «اليوم 11:20 ص» — وقت الطلب في رأس خطوة البيانات للمتقدّمة
    private var requestTime: String? {
        guard let d = DateParsing.iso(member?.createdAt) else { return nil }
        // «اليوم 11:20 ص» بساعة «الوارد» نفسها (`AdminInboxClock`)، وإلا «منذ …»
        if Calendar.current.isDateInToday(d) { return L10n.t("اليوم ", "Today ") + AdminInboxClock.text(d) }
        return DateHelper.relativeTime(from: d)
    }

    private var shellStepLabel: String? {
        if changingFather { return L10n.t("٢ الربط — اختر الأب", "2 Link — pick the father") }
        if placeFor != nil { return female ? L10n.t("٢ الربط — تحقّق من مكانها", "2 Link — check her place") : L10n.t("٢ الربط — تحقّق من مكانه", "2 Link — check his place") }
        if female && step == .link { return L10n.t("٢ الربط — اختر سجلّها", "2 Link — pick her record") }
        if newPlaceOpen { return L10n.t("٢ إضافة عضو جديد", "2 Add a new member") }
        return nil
    }

    private var applicantFirstWord: String { member?.nameUnits.first ?? applicantFirst }

    /// «عضو جديد»: صفحة «أين سيُضاف» إن عُرف أب مطابق، وإلا اختيار الوالد
    private func openNewPlace() {
        errorText = nil
        placeFor = nil
        if let f = newMemberUnder {
            fatherPick = f
            newPlaceOpen = true
        } else {
            step = .newMember
        }
    }

    /// رجال المرشّحين كما في القائمة (تطابق الرقم ثم الاسم ثم البحث اليدوي)
    private var shellMen: [FamilyMember] {
        if female { return femalePeople }
        let phoneIds = Set(phones.map(\.id))
        var men = phones.compactMap(\.member) + suggestedMen.filter { !phoneIds.contains($0.id) }
        let shown = Set(men.map(\.id))
        men += manualResults.filter { !shown.contains($0.id) }
        return men
    }

    private func first(_ m: FamilyMember) -> String { m.nameUnits.first ?? m.firstName }

    private func sons(of id: UUID) -> [FamilyMember] {
        memberVM.allMembers.filter { $0.fatherId == id && !$0.isFemale && $0.role != .pending }
            .sorted { ($0.sortOrder ?? 0) < ($1.sortOrder ?? 0) }
    }

    private struct PlaceTree {
        let ancestors: [JoinMiniNode]
        let row: [JoinMiniNode]
        let matches: Bool
        /// «الجد في الشجرة «سالم»، والمتقدّم كتب «عبدالله»» — أول اختلاف
        let difference: (label: String, tree: String, typed: String)?
    }

    /// الأب والجد وجدّ الأب من روابط الآباء، كلٌّ أمام ما كتبه المتقدّم في موضعه، ثم السجلّ وإخوته
    private func placeTree(_ m: FamilyMember) -> PlaceTree {
        let typed = member.map(JoinNameCompare.typedWords) ?? []
        let key = NameMatcher.linkKey
        let labels = [L10n.t("الأب", "Father"), L10n.t("الجد", "Grandfather"), L10n.t("جدّ الأب", "Great-grandfather")]
        var chain: [FamilyMember] = []
        var cur = m
        for _ in 0..<3 {
            guard let fid = cur.fatherId, let f = memberVM.member(byId: fid) else { break }
            chain.append(f)
            cur = f
        }
        // أول اختلاف من الأب صعوداً (الأقرب أوضح)، وإلا الاسم الأول
        var diff: (label: String, tree: String, typed: String)? = nil
        for (i, a) in chain.enumerated() where i + 1 < typed.count && key(first(a)) != key(typed[i + 1]) {
            diff = (labels[i], first(a), typed[i + 1])
            break
        }
        if diff == nil, typed.count > 0, key(first(m)) != key(typed[0]) {
            diff = (L10n.t("الاسم الأول", "The first name"), first(m), typed[0])
        }
        var ancestors: [JoinMiniNode] = []
        for (i, a) in chain.enumerated().reversed() {
            let pos = i + 1
            let differs = pos < typed.count && key(first(a)) != key(typed[pos])
            var caption = labels[i]
            if i == 1 { caption += L10n.t(" · \(sons(of: a.id).count) أبناء", " · \(sons(of: a.id).count) sons") }
            if differs { caption = labels[i] + (female ? L10n.t(" — المتقدّمة: \(typed[pos])", " — applicant: \(typed[pos])")
                                                       : L10n.t(" — المتقدّم: \(typed[pos])", " — applicant: \(typed[pos])")) }
            ancestors.append(JoinMiniNode(id: a.id.uuidString, name: first(a), caption: caption,
                                          style: differs ? .differs : (i == 2 ? .faded : .normal)))
        }
        let year = JoinMatchTiers.year(m.birthDate)
        var row = [JoinMiniNode(id: m.id.uuidString, name: first(m),
                                caption: year.map { L10n.t("مواليد \($0)", "Born \($0)") } ?? L10n.t("هذا السجلّ", "This record"),
                                style: .target)]
        if let fid = m.fatherId {
            let brothers = (female ? daughters(of: fid) : sons(of: fid)).filter { $0.id != m.id }
            let sib = female ? L10n.t("أخت", "Sister") : L10n.t("أخ", "Brother")
            row += brothers.prefix(3).map { JoinMiniNode(id: $0.id.uuidString, name: first($0), caption: sib, style: .normal) }
            if brothers.count > 3 {
                row.append(JoinMiniNode(id: "more", name: "+\(brothers.count - 3)",
                                        caption: female ? L10n.t("أخوات", "Sisters") : L10n.t("إخوة", "Brothers"), style: .normal))
            }
        }
        // مطابق = الاسم الأول والأب والجد (روابط الآباء) — جدّ الأب المختلف يبقى أحمر في الشجرة وتنبيهاً، لا يغيّر الحكم
        let r = member.map { JoinNameCompare.compare(m, applicant: $0, member: womanLookup) }
        return PlaceTree(ancestors: ancestors, row: row, matches: (r?.firstSame ?? false) && (r?.fatherAndGrandfatherSame ?? false),
                         difference: diff)
    }

    @ViewBuilder
    private func placeContent(_ c: JoinLinkCandidate, _ m: FamilyMember) -> some View {
        let t = placeTree(m)
        HStack {
            Text(t.matches ? (female ? L10n.t("أبوها وأخواتها كما في الشجرة", "Her father and sisters as in the tree")
                                     : L10n.t("عمّه وإخوته كما في الشجرة", "His uncle and brothers as in the tree"))
                           : L10n.t("فرع مختلف", "A different branch"))
            Spacer(minLength: DS.Spacing.sm)
            Text(t.matches ? L10n.t("الأب والجد مطابقان", "Father and grandfather match") : L10n.t("الأب أو الجد مختلف", "Father or grandfather differs"))
        }
        .dsFont(.caption)
        .foregroundColor(DS.Color.textTertiary)
        JoinMiniTree(ancestors: t.ancestors, row: t.row,
                     legend: t.matches ? [(.target, female ? L10n.t("سيُربط بها", "Will be linked") : L10n.t("سيُربط به", "Will be linked")),
                                          (.normal, L10n.t("في الشجرة", "In the tree"))]
                                       : [(.differs, L10n.t("يختلف عن المتقدّم", "Differs from applicant")), (.target, L10n.t("السجلّ", "The record"))])
        if t.ancestors.isEmpty {
            DSNoteCard(L10n.t("لا أب مسجّلاً لهذا السجلّ في الشجرة — تحقّق من المتقدّم قبل الاختيار.",
                              "This record has no father in the tree — check with the applicant before picking."),
                       icon: "info.circle.fill", tint: DS.Color.info)
        } else if t.matches {
            DSNoteCard(L10n.t((female ? "المتقدّمة كتبت" : "المتقدّم كتب") + " «\(JoinNameCompare.threeNames(applicantName, family: member?.familyName))» — يطابق هذا الفرع.",
                              "The applicant wrote «\(JoinNameCompare.threeNames(applicantName, family: member?.familyName))» — this branch matches."),
                       icon: "checkmark.seal.fill", tint: DS.Color.success)
            if let d = t.difference {
                DSNoteCard(L10n.t("\(d.label) في الشجرة «\(d.tree)»، و" + (female ? "المتقدّمة كتبت" : "المتقدّم كتب") + " «\(d.typed)» — تحقّق منه.",
                                  "\(d.label) in the tree is «\(d.tree)», the applicant wrote «\(d.typed)» — check it."),
                           icon: "exclamationmark.triangle.fill", tint: DS.Color.warning)
            }
        } else if let d = t.difference {
            DSNoteCard(L10n.t("\(d.label) في الشجرة «\(d.tree)»، و" + (female ? "المتقدّمة كتبت" : "المتقدّم كتب") + " «\(d.typed)» — غالباً شخص آخر.",
                              "\(d.label) in the tree is «\(d.tree)», the applicant wrote «\(d.typed)» — probably someone else."),
                       icon: "exclamationmark.triangle.fill", tint: DS.Color.warning)
        }
        if let r = c.lockReason {
            DSNoteCard(r, icon: "lock.fill", tint: DS.Color.slate)
        }
    }

    private func placeFooter(_ c: JoinLinkCandidate, matches: Bool) -> some View {
        VStack(spacing: DS.Spacing.sm) {
            Group {
                if matches {
                    Text(female ? L10n.t("سيُربط حسابها بسجلّ ", "Her account will be linked to ") : L10n.t("سيُربط حسابه بسجلّ ", "His account will be linked to "))
                    + Text(verbatim: c.threeNames).fontWeight(.semibold).foregroundColor(DS.Color.textPrimary)
                } else {
                    Text(L10n.t("تحقّق قبل الاختيار", "Check before picking"))
                }
            }
            .dsFont(.caption)
            .foregroundColor(DS.Color.textSecondary)
            .frame(maxWidth: .infinity)
            HStack(spacing: DS.Spacing.sm) {
                Button { placeFor = nil } label: {
                    AdminBoxActionFace(title: L10n.t("‹ رجوع للقائمة", "‹ Back to list"), style: .plain, fills: false)
                }
                .buttonStyle(DSPressStyle())
                if c.lockReason == nil {
                    let pick = { picked = c.id; placeFor = nil }
                    if matches {
                        DSButton(L10n.t("اختيار هذا السجلّ", "Pick this record"), tint: DS.Color.success, action: pick)
                            .frame(maxWidth: .infinity)
                    } else {
                        Button(action: pick) {
                            Text(L10n.t("اختياره رغم الاختلاف", "Pick it despite the difference"))
                                .dsFont(.button)
                                .foregroundColor(DS.Color.primary)
                                .lineLimit(1)
                                .minimumScaleFactor(DSBox.buttonLabelMinScale)
                                .frame(maxWidth: .infinity, minHeight: DSBox.buttonHeight)
                                .overlay(DSBox.buttonShape.strokeBorder(DS.Color.primary, lineWidth: DS.Border.widthBold))
                                .contentShape(DSBox.buttonShape)
                        }
                        .buttonStyle(DSPressStyle())
                    }
                }
            }
        }
        .padding(.horizontal, DS.Spacing.lg)
        .padding(.vertical, DS.Spacing.sm)
        .background(DS.Color.surface)
        .overlay(alignment: .top) { Rectangle().fill(DS.Color.cardBorder).frame(height: DS.Border.width) }
    }

    @ViewBuilder
    private func newPlaceContent(_ f: FamilyMember) -> some View {
        HStack {
            Text(L10n.t("تحت الأب المطابق لاسم أبيه", "Under the father matching his father's name"))
            Spacer(minLength: DS.Spacing.sm)
            Text(L10n.t("لا تطابق", "No match"))
        }
        .dsFont(.caption)
        .foregroundColor(DS.Color.textTertiary)
        let brothers = sons(of: f.id)
        let row = brothers.prefix(3).map { JoinMiniNode(id: $0.id.uuidString, name: first($0), caption: L10n.t("أخ", "Brother"), style: .normal) }
            + (brothers.count > 3 ? [JoinMiniNode(id: "more", name: "+\(brothers.count - 3)", caption: L10n.t("إخوة", "Brothers"), style: .normal)] : [])
            + [JoinMiniNode(id: "new", name: applicantFirstWord, caption: L10n.t("سيُضاف هنا", "Added here"), style: .newMember)]
        JoinMiniTree(ancestors: [JoinMiniNode(id: f.id.uuidString, name: first(f), caption: L10n.t("الأب", "Father"), style: .normal)],
                     row: row, legend: [(.newMember, L10n.t("العضو الجديد", "The new member"))])
        let fatherTwo = AdminJoinBoxRules.displayWords(f.fullName).prefix(2).joined(separator: " ")
        DSNoteCard(L10n.t("تأكيد الإضافة: سيُضاف «\(applicantFirstWord)» ابناً تحت «\(fatherTwo)» بجانب إخوته، ويُربط حسابه به.",
                          "Confirm adding: «\(applicantFirstWord)» will be added as a son under «\(fatherTwo)» next to his brothers, and his account linked to it."),
                   icon: "info.circle.fill", tint: DS.Color.info)
    }

    /// « (زوجة: فلان)» / « (بلا زوج مسجّل)» — يميّز البنت في «تأكيد الربط»
    private func linkConfirmHusband(_ id: UUID) -> String {
        guard let w = women.first(where: { $0.id == id }) else { return "" }
        if let h = w.husbandId.flatMap(womanLookup) { return L10n.t(" (زوجة: \(h.chainThreeName))", " (wife of \(h.chainThreeName))") }
        return L10n.t(" (بلا زوج مسجّل)", " (no husband recorded)")
    }

    /// «يعقوب ناصر» — أول اسمين للمتقدّم
    private var applicantTwoNames: String {
        let w = AdminJoinBoxRules.displayWords(applicantName)
        return w.prefix(2).joined(separator: " ")
    }

    /// تنبيه المرشّح المختار إن كان غير أكيد: تطابق رقم باسم أول آخر (نصّ التنبيه نفسه)، أو «اسم مشابه»
    private func linkConfirmWarning(_ c: JoinLinkCandidate) -> String? {
        if let p = phones.first(where: { $0.id == c.id }), !p.confident { return phoneNote }
        if !(c.name.firstSame && c.name.fatherAndGrandfatherSame) {
            let a = c.name.applicantAtFirstDiff.map { L10n.t(" (المتقدّم: \($0))", " (applicant: \($0))") } ?? ""
            return L10n.t("الأب أو الجد مختلف عمّا كتبه المتقدّم", "Father or grandfather differs from what the applicant typed") + a
        }
        return nil
    }

    /// الوالد المحتمل لـ«سيُضاف تحت» — أقرب مطابق لاسم أبيه وجدّه
    private var newMemberUnder: FamilyMember? { fatherPick ?? fatherCandidates.first }

    private var newMemberBoxSubtitle: String {
        linkPhones ? L10n.t("بدل الربط بسجلّ موجود", "Instead of linking an existing record")
                   : L10n.t("لا يوجد تطابق في الشجرة", "No match in the tree")
    }

    private var newMemberBoxSentence: Text {
        if linkPhones, let p = phones.first(where: { $0.member != nil }) {
            let first = member?.nameUnits.first ?? applicantFirst
            return Text(L10n.t("رقم «\(first)» كان مسجّلاً لـ ", "«\(first)»'s number was registered to "))
                + Text(verbatim: p.shortName).fontWeight(.semibold)
                + Text(L10n.t(". إن أضفته عضواً جديداً فقد يصير في الشجرة شخصان لنفس الإنسان.",
                              ". Adding him as new may put the same person in the tree twice."))
        }
        return Text(L10n.t("لا يوجد تطابق في الشجرة. سيُضاف عضو جديد باسم «\(applicantName)».",
                           "No match in the tree. A new member named «\(applicantName)» will be added."))
    }

    /// تطابق رقم في شجرة الرجال يُربط به — للأنثى والخارج تنبيه فقط
    private var linkPhones: Bool { source == .familyTree && phones.contains { $0.member != nil } }

    private var newMemberAlertTitle: String {
        !linkPhones
            ? (female ? L10n.t("إضافة بنت جديدة", "Add a new daughter") : L10n.t("إضافة عضو جديد", "Add a new member"))
            : L10n.t("رقمه مطابق لعضو في الشجرة", "Phone matches a tree member")
    }

    private var newMemberAlertMessage: String {
        if linkPhones, let p = phones.first(where: { $0.member != nil }) {
            return L10n.t("رقم «\(applicantFirst)» مطابق لرقم «\(p.displayName)» في الشجرة. إضافته عضواً جديداً قد تُنشئ اسماً مكرّراً. هل تتابع؟",
                          "«\(applicantFirst)»'s phone matches «\(p.displayName)» in the tree. Adding a new member may create a duplicate. Continue?")
        }
        return female
            ? L10n.t("لا يوجد تطابق في شجرة النساء. ستُضاف بنت جديدة باسم «\(applicantName)». هل تتابع؟",
                     "No match in the women's tree. A new daughter named «\(applicantName)» will be added. Continue?")
            : L10n.t("لا يوجد تطابق في الشجرة. سيُضاف عضو جديد باسم «\(applicantName)». هل تتابع؟",
                     "No match in the tree. A new member named «\(applicantName)» will be added. Continue?")
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case .applicant:
            title(kind == .completion ? L10n.t(T.completionTitle, "Complete registration") : L10n.t(T.joinTitle, "Join request"))
            applicantBlock
            if kind == .completion { suggestionsBlock }
            if kind == .outsideJoin {
                Text(L10n.t(T.outsideNote, "After approval the app asks: «Is the mother from the family?»."))
                    .dsFont(.footnote).foregroundColor(DS.Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        case .link:
            title(L10n.t(T.linkTitle, "Link"))
            if female { applicantHeader(compact: true) }
            phoneNoteCard
            suggestionsBlock
        case .newMember:
            title(Rules.title(.newMember, female: female))
            newMemberBlock
        case .confirm:
            title(L10n.t(T.confirmTitle, "Confirm link"))
            confirmBlock
        case .askMissing:
            title(L10n.t(T.askMissing, "Request missing details"))
            applicantHeader(compact: true)
            askBlock
        }
    }

    // MARK: «طلب استكمال البيانات»

    @ViewBuilder
    private var askBlock: some View {
        Text(L10n.t(T.askPrompt, "Tick the missing details:"))
            .dsFont(.footnote).foregroundColor(DS.Color.textSecondary)
        VStack(spacing: 0) {
            ForEach(Array(Rules.askFields(kind).enumerated()), id: \.element) { i, f in
                if i > 0 { Divider() }
                askRow(f)
            }
        }
        .overlay(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
            .strokeBorder(DS.Color.cardBorder, lineWidth: DS.Border.width))
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous))
        DSComposerField(icon: "text.bubble", label: L10n.t(T.askNote, "Note to the member (optional)"),
                        placeholder: L10n.t("مثال: يُرجى كتابة الاسم الرباعي كاملاً", "e.g. Please write the full four-part name"),
                        text: $askNote, limit: Rules.askNoteLimit)
        if missing.isEmpty {
            Text(L10n.t(T.mustTickOne, "Tick at least one item."))
                .dsFont(.footnote).foregroundColor(DS.Color.textTertiary)
        } else {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text(L10n.t(T.askPreview, "Notification text:")).dsFont(.footnote).foregroundColor(DS.Color.textTertiary)
                Text(verbatim: Rules.askMessage(missing, note: askNote))
                    .dsFont(.rowTitle).foregroundColor(DS.Color.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(L10n.t(T.askConfirmLine, "The member gets this notification, and the request stays pending until they send the details."))
                    .dsFont(.footnote).foregroundColor(DS.Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(DS.Spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous).fill(DS.Color.cardBackgroundSoft))
        }
    }

    /// صفّ تحديد: مربّع ✓ + الاسم الرسمي — المحدّد بعلامة وإطار، لا باللون وحده
    private func askRow(_ f: Rules.MissingField) -> some View {
        let on = missing.contains(f)
        return Button {
            if on { missing.remove(f) } else { missing.insert(f) }
        } label: {
            HStack(spacing: DS.Spacing.md) {
                Image(systemName: on ? "checkmark.square.fill" : "square")
                    .dsGlyph(DS.Glyph.xl)
                    .foregroundColor(on ? DS.Color.primary : DS.Color.textTertiary)
                    .accessibilityHidden(true)
                Text(Rules.fieldLabel(f)).dsFont(.rowTitle).foregroundColor(DS.Color.textPrimary)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, DS.Spacing.md)
            .frame(minHeight: DS.Icon.tapTarget)
            .background(on ? DS.Color.cardBackgroundSoft : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Rules.fieldLabel(f))
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    private func title(_ text: String) -> some View {
        Text(text)
            .dsFont(.headline)
            .foregroundColor(DS.Color.textPrimary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: ١) بيانات صاحب الطلب

    private var originTag: (text: String, fill: Color) {
        switch kind {
        case .familyJoin: return (L10n.t(T.fromFamily, "From the family"), DS.Color.primaryFill)
        case .outsideJoin: return (L10n.t(T.fromOutside, "From outside the family"), DS.Color.palmFill)
        case .completion: return (L10n.t(T.completionTag, "Complete registration"), DS.Color.goldFill)
        }
    }

    private func applicantHeader(compact: Bool) -> some View {
        let tag = originTag
        let sub = applicantSubline
        return VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            // الأصل واضح أعلى التفاصيل (طلب المالك ٢٠٢٦-١١-٢٩): شارة الصفّ نفسها بمقاسها العادي — شجرة/رابط
            if kind == .completion {
                Text(tag.text)
                    .dsFont(.badge)
                    .foregroundColor(DS.Color.textOnPrimary)
                    .padding(.horizontal, DS.Spacing.sm)
                    .padding(.vertical, DS.Spacing.xxs)
                    .background(Capsule().fill(tag.fill))
            } else {
                JoinOriginChip(outside: kind == .outsideJoin, size: .regular)
            }
            HStack(spacing: DS.Spacing.md) {
                // لا صورة لأنثى أبداً — الحرف الأول بدلها
                DSMemberAvatar(name: applicantName, avatarUrl: female ? nil : member?.avatarUrl,
                               size: compact ? DS.Icon.rowLarge : DS.Icon.avatar,
                               roleColor: female ? DS.Color.female : DS.Color.brand)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(verbatim: applicantName)
                        .dsFont(.rowTitle).fontWeight(.semibold)
                        .foregroundColor(DS.Color.textPrimary)
                        .dsNameLines()
                    if !sub.isEmpty {
                        Text(verbatim: sub)
                            .dsFont(.caption).foregroundColor(DS.Color.textTertiary)
                            .monospacedDigit()
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// «رقمه مطابق لعضو في الشجرة: فلان» — قبل أي قرار، لكل أنواع الانضمام
    private var phoneNote: String? {
        guard kind != .completion, !phones.isEmpty else { return nil }
        let p = phones.first { $0.member != nil } ?? phones[0]
        let names = phones.map(\.displayName).joined(separator: "، ")
        var text = p.transferred
            ? (female ? L10n.t("رقمها كان مسجّلاً لـ \(names) في الشجرة.", "Her number was registered to \(names) in the tree.")
                      : JoinPhoneMatcher.transferredLine(names) + L10n.t(" في الشجرة.", " in the tree."))
            : female
            ? L10n.t("رقمها مطابق لرقم عضو في الشجرة: \(names).", "Her phone matches a tree member: \(names).")
            : L10n.t("رقمه مطابق لعضو في الشجرة: \(names).", "Phone matches a tree member: \(names).")
        if p.inWomenTree {
            text += L10n.t(" لا ربط بها من هنا.", " Not linkable from here.")
        } else if p.member == nil {
            text += L10n.t(" لم يعد هذا الاسم في الشجرة — لا شيء للربط به.", " That name is no longer in the tree — nothing to link.")
        } else if source == .familyTree, p.nameDiffers, !p.lineageDiffers {
            // والميلاد حين يُعرف للطرفين ويفرق (المنتقد ٢٠٢٦-١١-٢٩)
            let birth: String = {
                guard p.birthDiffers, let g = p.comparison?.birthGap else { return "" }
                return L10n.t("، والميلاد يفرق " + JoinNameCompare.years(abs(g)), ", and births are \(abs(g)) years apart")
            }()
            return L10n.t("رقمه كان مسجّلاً لـ «\(p.shortName)» — نفس الأب والجد لكن الاسم الأول مختلف\(birth). قد يكون أخاه: تأكّد قبل الربط.",
                          "His number was registered to «\(p.shortName)» — same father and grandfather but another first name\(birth). Could be his brother: check before linking.")
        } else if source == .familyTree, !p.confident {
            // الاسم أو الميلاد مختلف (عيّنة المنتقد): «رقمه كان مسجّلاً لـ «يوسف ناصر» في الشجرة. الاسم والميلاد مختلفان — تأكّد قبل الربط»
            let head = p.transferred
                ? L10n.t("رقمه كان مسجّلاً لـ «\(p.shortName)» في الشجرة.", "His number was registered to «\(p.shortName)» in the tree.")
                : L10n.t("رقمه مطابق لرقم «\(p.shortName)» في الشجرة.", "His phone matches «\(p.shortName)» in the tree.")
            let diff = p.nameDiffers && p.birthDiffers ? L10n.t("الاسم والميلاد مختلفان", "Name and birth year differ")
                : p.nameDiffers ? L10n.t("الاسم مختلف", "Name differs") : L10n.t("الميلاد مختلف", "Birth year differs")
            return head + " " + diff + L10n.t(" — تأكّد قبل الربط", " — check before linking")
        } else if source == .familyTree {
            text += p.linkable
                ? L10n.t(" يُربط به ولا يُضاف عضو جديد.", " Link to him instead of adding a new member.")
                : (p.hasLogin == true ? " " + JoinPhoneMatcher.loginLocked + "." : "")
        }
        return text
    }

    /// مؤكّد = أخضر، غير مؤكّد أو تنبيه فقط = كهرماني — في خطوة البيانات وأعلى خطوة الربط
    @ViewBuilder
    private var phoneNoteCard: some View {
        if let note = phoneNote {
            DSNoteCard(note, icon: "phone.badge.checkmark",
                       tint: source == .familyTree && phones.contains(where: \.confident) ? DS.Color.success : DS.Color.warning)
        }
    }

    /// «ذكر · مواليد 1999 · 26 سنة · قبل ساعتين» — «استكمال التسجيل»: «الأم من العائلة»
    private var applicantSubline: String {
        if kind == .completion { return L10n.t("الأم من العائلة", "Mother from the family") }
        guard let m = member else { return "" }
        var parts = [m.isFemale ? L10n.t(T.female, "Female") : L10n.t(T.male, "Male")]
        if let b = JoinCardInfo.birthText(m) { parts.append(b) }
        if let requestAge { parts.append(requestAge) }
        return parts.joined(separator: " · ")
    }

    private var applicantBlock: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            applicantHeader(compact: false)
            phoneNoteCard
            VStack(spacing: 0) {
                ForEach(Array(dataRows.enumerated()), id: \.offset) { i, row in
                    if i > 0 { Divider() }
                    dataRow(row.label, row.value)
                }
            }
        }
    }

    private var dataRows: [(label: String, value: String)] {
        if kind == .completion {
            let d = lineage
            return [(L10n.t(T.motherTyped, "Mother's name as typed"),
                     SignupOriginRules.tidy((d?.motherTypedName ?? "") + " " + (d?.motherFamily ?? ""))),
                    (L10n.t(T.father, "Father"), d?.fatherName ?? "")]
        }
        guard let m = member else { return [] }
        var rows: [(String, String)] = [(kind == .outsideJoin ? L10n.t(T.threeName, "Three-part name")
                                                             : L10n.t(T.fullName, "Four-part name"), m.fullName)]
        if kind == .outsideJoin {
            rows.append((L10n.t(T.family, "Family"), (m.familyName ?? "").trimmingCharacters(in: .whitespaces)))
        }
        if let d = DateHelper.parse(String((m.birthDate ?? "").prefix(10))) {
            rows.append((L10n.t(T.birth, "Birth date"), d.formatted(.dateTime.day(.twoDigits).month(.twoDigits).year())))
        }
        return rows
    }

    private func dataRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.md) {
            Text(label).dsFont(.footnote).foregroundColor(DS.Color.textTertiary)
            Spacer(minLength: DS.Spacing.sm)
            Text(verbatim: value.isEmpty ? "—" : value)
                .dsFont(.rowTitle).foregroundColor(DS.Color.textPrimary)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(minHeight: DS.Icon.tapTarget)
        .accessibilityElement(children: .combine)
    }

    // MARK: ٢) الاقتراحات

    /// الاقتراح: الاسم الكامل (كلماته المطابقة للطلب خضراء) + شريحة الميلاد (والزوج للمرأة حين يفرّق)
    private struct Suggestion: Identifiable {
        let id: UUID
        let fullName: String
        let words: [Rules.NameWord]
        let chips: [Rules.Chip]
        /// رقمه = رقم المتقدّم (يظهر أولاً بشارة «رقمه مطابق»)
        var phoneMatch = false
        /// له حساب دخول — يظهر ولا يُختار
        var locked = false
        /// «الاسم مختلف · الميلاد مختلف» تحت اسم تطابق الرقم (كهرماني)
        var difference: String? = nil
        /// «الأم: نورة» حين تُعرف
        var mother: String? = nil
        /// اسم مكرّر بين المرشّحين: «الميلاد مطابق» (true) / «الاسم فقط» (false)
        var birthTag: Bool? = nil

        init(_ c: Rules.Candidate, among: [Rules.Candidate], expect: Rules.Expect, women: Bool) {
            id = c.id
            fullName = Rules.spokenName(c)
            words = Rules.nameWords(c, expect: expect)
            chips = Rules.chips(c, among: among, expect: expect, women: women)
        }

        /// القارئ الصوتي: الاسم الكامل ثم الشرائح
        var spoken: String {
            var parts = [fullName]
            if phoneMatch { parts.append(JoinPhoneMatcher.badge) }
            if let difference { parts.append(difference) }
            parts += chips.map(Rules.spoken)
            if let mother { parts.append(mother) }
            if let birthTag { parts.append(birthTag ? JoinPhoneMatcher.birthMatchesTag : JoinPhoneMatcher.nameOnlyTag) }
            if locked { parts.append(JoinPhoneMatcher.loginLocked) }
            return parts.joined(separator: "، ")
        }
    }

    private var suggestionsTitle: String {
        switch source {
        case .familyTree: return L10n.t(T.familySuggestions, "Suggestions from the family tree")
        case .womenDaughters, .motherSuggestions: return L10n.t(T.womenSuggestions, "Suggestions from the women's tree")
        case .none: return ""
        }
    }

    private var expect: Rules.Expect {
        if kind == .completion {
            let d = lineage
            return Rules.Expect(typedName: d?.motherTypedName ?? "", birthYear: nil, expectedHusband: d?.fatherName)
        }
        return Rules.Expect(typedName: applicantName, birthYear: Rules.birthYear(member?.birthDate), expectedHusband: nil)
    }

    private var candidates: [Rules.Candidate] {
        switch source {
        case .familyTree:
            // تطابق الرقم أولاً، ثم مطابقات الاسم (بلا تكرار)
            let phoneIds = Set(phones.map(\.id))
            return (phones.compactMap(\.member) + suggestedMen.filter { !phoneIds.contains($0.id) })
                .map { Rules.candidate(id: $0.id, fullName: $0.fullName, birthDate: $0.birthDate, husband: nil) }
        case .womenDaughters:
            return womenSuggestions.map { w in
                let husband = w.husbandId.flatMap { id in memberVM.member(byId: id)?.chainThreeName
                    ?? women.first { $0.id == id }?.fullName }
                return Rules.candidate(id: w.id, fullName: w.fullName, birthDate: w.birthDate,
                                       husband: husband.map { MotherPickRules.shortName($0) })
            }
        case .motherSuggestions:
            return mothers.map { s in
                Rules.candidate(id: s.id, fullName: s.fullName, birthDate: nil,
                                husband: s.husbandName.map { MotherPickRules.shortName($0) })
            }
        case .none:
            return []
        }
    }

    private var suggestions: [Suggestion] {
        let all = candidates
        let phoneIds = source == .familyTree ? Set(phones.map(\.id)) : []
        let men = source == .familyTree ? phones.compactMap(\.member) + suggestedMen : []
        // الاسم نفسه لأكثر من مرشّح ← شارة الميلاد تفرّق بينهم
        let nameKey = { (c: Rules.Candidate) in Rules.words(c.fullName).joined(separator: " ") }
        let repeated = Dictionary(grouping: all, by: nameKey).filter { $0.value.count > 1 }
        return all.map { c in
            var s = Suggestion(c, among: all, expect: expect, women: source != .familyTree)
            s.phoneMatch = phoneIds.contains(c.id)
            s.locked = s.phoneMatch && lockedPhone(c.id)
            if s.phoneMatch { s.difference = phones.first { $0.id == c.id }?.differenceLine }
            if source == .familyTree, let mid = men.first(where: { $0.id == c.id })?.motherId,
               let mom = (WomenStore.cache.first { $0.id == mid } ?? memberVM.member(byId: mid)) {
                let first = mom.nameUnits.first ?? mom.firstName
                if !first.isEmpty { s.mother = L10n.t("الأم: \(first)", "Mother: \(first)") }
            }
            if repeated[nameKey(c)] != nil, exactIds.contains(c.id) {
                s.birthTag = c.birthYear != nil && c.birthYear == expect.birthYear
            }
            return s
        }
    }

    /// بنات الأب (من طلبها إن اختارته) ثم الأقرب لاسمها في شجرة النساء — بلا المربوطة بحساب آخر
    private var womenSuggestions: [FamilyMember] {
        guard let m = member else { return [] }
        let families = NameMatcher.familyKeys()
        let applicant = NameMatcher.chain(m.fullName, families: families)
        let free = women.filter { w in
            w.isFemale && (WomenStore.linkedUserByWoman[w.id].map { $0 == m.id } ?? true)
        }
        var out: [FamilyMember] = []
        if let fid = womanRequest?.fatherId {
            let firstKey = Rules.words(m.firstName.isEmpty ? m.fullName : m.firstName).first
            out = free.filter { $0.fatherId == fid && Rules.words($0.firstName.isEmpty ? $0.fullName : $0.firstName).first == firstKey }
        }
        let skip = Set(out.map(\.id))
        let scored: [(FamilyMember, NameMatcher.Result)] = free.compactMap { w in
            guard !skip.contains(w.id), !applicant.isEmpty else { return nil }
            let r = NameMatcher.compare(applicant, NameMatcher.chain(w.fullName, families: families))
            return r.isStrong ? (w, r) : nil
        }
        out += scored.sorted { NameMatcher.ranksBefore($0.1, $1.1) }.prefix(8).map(\.0)
        return out
    }

    @ViewBuilder
    private var suggestionsBlock: some View {
        Text(suggestionsTitle).dsFont(.footnote).foregroundColor(DS.Color.textTertiary)
        let list = suggestions
        if !loaded && source != .familyTree {
            DSPageLoader(L10n.t("جارٍ البحث", "Searching"), fillsSpace: false)
        } else if list.isEmpty {
            Text(L10n.t(T.noSuggestions, "No suggestions for this name."))
                .dsFont(.footnote).foregroundColor(DS.Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            VStack(spacing: 0) {
                ForEach(Array(list.enumerated()), id: \.element.id) { i, s in
                    // المقترحات تصعد تباعاً مرة عند ظهور الخطوة — «تقليل الحركة»: تلاشٍ
                    VStack(spacing: 0) {
                        if i > 0 { Divider() }
                        suggestionRow(s, selected: picked == s.id) {
                            guard !s.locked else { return }
                            picked = picked == s.id ? nil : s.id
                        }
                    }
                    .dsStaggerIn(i)
                }
            }
            .background(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous).fill(DS.Color.surface))
            .overlay(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
                .strokeBorder(DS.Color.cardBorder, lineWidth: DS.Border.width))
            .clipShape(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous))
            if let warn = motherWarning {
                DSNoteCard(warn, icon: "exclamationmark.triangle.fill", tint: DS.Color.warning)
            }
        }
    }

    /// «استكمال التسجيل»: الوالدة المختارة لها زوج غير الوالد (نفس تنبيه البطاقة السابقة)
    private var motherWarning: String? {
        guard kind == .completion, let s = mothers.first(where: { $0.id == picked }), s.husbandId != nil, !s.husbandMatches
        else { return nil }
        return s.husbandInFamily
            ? L10n.t("زوجها من العائلة — يُربط صاحب الطلب تحت أبيه في الشجرة، لا هنا.",
                     "Her husband is from the family — link the requester under his father in the tree instead.")
            : L10n.t("لها زوج مسجّل باسم آخر «\(s.husbandName ?? "")» — صحّح الشجرة أولاً أو ارفض الطلب.",
                     "She has a different recorded husband «\(s.husbandName ?? "")» — fix the tree first or reject.")
    }

    private func suggestionRow(_ s: Suggestion, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: DS.Spacing.md) {
                DSMemberAvatar(name: s.fullName, avatarUrl: nil, size: DS.Icon.row,
                               roleColor: source == .familyTree ? DS.Color.brand : DS.Color.female)
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    if s.phoneMatch {
                        DSStatusChip(text: JoinPhoneMatcher.badge, icon: "phone.fill", tint: DS.Color.success, size: .mini)
                    }
                    AdminFullNameText(words: s.words)
                    if let d = s.difference {
                        Text(d).dsFont(.footnote).fontWeight(.medium)
                            .foregroundColor(DS.Color.warning)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if !s.chips.isEmpty { AdminValueChips(chips: s.chips) }
                    if let mom = s.mother {
                        Text(mom).dsFont(.caption).foregroundColor(DS.Color.textSecondary)
                    }
                    if let tag = s.birthTag {
                        DSStatusChip(text: tag ? JoinPhoneMatcher.birthMatchesTag : JoinPhoneMatcher.nameOnlyTag,
                                     tint: tag ? DS.Color.success : DS.Color.warning, size: .mini)
                    }
                    if s.locked {
                        Text(JoinPhoneMatcher.loginLocked)
                            .dsFont(.footnote).foregroundColor(DS.Color.error)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: s.locked ? "lock.fill" : selected ? "checkmark.circle.fill" : "circle")
                    .dsGlyph(DS.Glyph.xl)
                    .foregroundColor(selected ? DS.Color.primary : DS.Color.textTertiary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, DS.Spacing.md)
            .padding(.vertical, DS.Spacing.sm)
            .frame(minHeight: DS.Icon.tapTarget)
            // المختار: علامة ✓ وإطار — لا باللون وحده. الإطار والخلفية داخلان قليلاً عن إطار القائمة فلا يتقاطعان
            // في الركن (ملاحظة المنتقد)
            .background(RoundedRectangle(cornerRadius: DS.Radius.sm, style: .continuous)
                .fill(selected ? DS.Color.cardBackgroundSoft : Color.clear)
                .padding(DS.Spacing.xxs))
            .overlay(RoundedRectangle(cornerRadius: DS.Radius.sm, style: .continuous)
                .strokeBorder(selected ? DS.Color.primary : Color.clear, lineWidth: DS.Border.widthBold)
                .padding(DS.Spacing.xxs))
            // الاختيار: ✓ والإطار يتبدّلان بتباطؤ سريع لا قفزة
            .animation(reduceMotion ? DSMotion.fade : DSMotion.tap, value: selected)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(s.locked ? DS.Opacity.disabled : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(s.spoken)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    // MARK: ٣) عضو جديد / بنت جديدة — اختيار الوالد

    private var fatherCandidates: [FamilyMember] {
        guard let m = member else { return [] }
        let men = memberVM.allMembers.filter { !$0.isFemale && $0.role != .pending && $0.hasName && $0.id != m.id }
        let q = fatherSearch.trimmingCharacters(in: .whitespaces)
        if !q.isEmpty { return Array(NameSearch.filter(men, query: q) { $0.fullName }.prefix(20)) }
        let families = NameMatcher.familyKeys()
        let chain = Array(NameMatcher.chain(m.fullName, families: families).dropFirst())
        guard !chain.isEmpty else { return [] }
        return men.compactMap { x -> (FamilyMember, NameMatcher.Result)? in
            let r = NameMatcher.compare(chain, NameMatcher.chain(x.fullName, families: families))
            return r.isStrong ? (x, r) : nil
        }
        .sorted { NameMatcher.ranksBefore($0.1, $1.1) }
        .prefix(6).map(\.0)
    }

    @ViewBuilder
    private var newMemberBlock: some View {
        Text(L10n.t(T.pickFather, "Pick the father from the family tree"))
            .dsFont(.footnote).foregroundColor(DS.Color.textTertiary)
        DSSearchField(text: $fatherSearch, placeholder: L10n.t("اسم الأب", "Father's name"))
        let list = fatherCandidates
        // الوالد يقابل الاسم المكتوب بعد الاسم الأول: والده = جد صاحب الطلب
        let fatherExpect = Rules.Expect(typedName: applicantName.split(separator: " ").dropFirst().joined(separator: " "),
                                        birthYear: nil, expectedHusband: nil)
        let built = list.map { Rules.candidate(id: $0.id, fullName: $0.fullName, birthDate: $0.birthDate, husband: nil) }
        if built.isEmpty {
            Text(L10n.t(T.noSuggestions, "No suggestions for this name."))
                .dsFont(.footnote).foregroundColor(DS.Color.textSecondary)
        } else {
            VStack(spacing: 0) {
                ForEach(Array(built.enumerated()), id: \.element.id) { i, c in
                    // المقترحات تصعد تباعاً مرة (نتيجة البحث الجديدة فقط تدخل) — «تقليل الحركة»: تلاشٍ
                    VStack(spacing: 0) {
                        if i > 0 { Divider() }
                        suggestionRow(Suggestion(c, among: built, expect: fatherExpect, women: false),
                                      selected: fatherPick?.id == c.id) {
                            fatherPick = fatherPick?.id == c.id ? nil : list.first { $0.id == c.id }
                        }
                    }
                    .dsStaggerIn(i)
                }
            }
            .overlay(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
                .strokeBorder(DS.Color.cardBorder, lineWidth: DS.Border.width))
            .clipShape(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous))
        }
        if let f = fatherPick {
            Text(female
                 ? L10n.t("تُضاف «\(applicantFirst)» بنتاً لـ«\(f.firstName)» في شجرة النساء، ويُربط حسابها بها.",
                          "«\(applicantFirst)» is added as \(f.firstName)'s daughter in the women's tree and her account is linked to her.")
                 : L10n.t("يُقيَّد «\(applicantFirst)» ابناً لـ«\(f.firstName)» في الشجرة ويُفعَّل حسابه.",
                          "«\(applicantFirst)» is recorded as \(f.firstName)'s son and his account is activated."))
                .dsFont(.footnote).foregroundColor(DS.Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: ٤) التأكيد

    private var targetLine: String {
        if confirmFrom == .newMember, let f = fatherPick {
            return female ? L10n.t("بنت جديدة لـ«\(f.chainThreeName)»", "New daughter of «\(f.chainThreeName)»")
                          : L10n.t("ابن «\(f.chainThreeName)»", "Son of «\(f.chainThreeName)»")
        }
        switch source {
        case .familyTree:
            return (phones.compactMap(\.member) + suggestedMen).first { $0.id == picked }?.fullName ?? ""
        case .womenDaughters:
            return women.first { $0.id == picked }?.fullName ?? ""
        case .motherSuggestions:
            return mothers.first { $0.id == picked }.map { L10n.t("الأم: ", "Mother: ") + $0.fullName } ?? ""
        case .none:
            return ""
        }
    }

    private var confirmBlock: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            if !targetLine.isEmpty {
                Text(verbatim: "«\(applicantName)» ← \(targetLine)")
                    .dsFont(.rowTitle).foregroundColor(DS.Color.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(L10n.t(T.confirmLine, "The account will be linked to the tree record — this can't be undone from the app."))
                .dsFont(.footnote).foregroundColor(DS.Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(DS.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous).fill(DS.Color.cardBackgroundSoft))
    }

    // MARK: الأزرار

    private func enabled(_ action: Rules.Action) -> Bool {
        guard canDecide, !busy else { return false }
        switch action {
        case .link, .linkMother:
            guard let picked, !lockedPhone(picked) else { return false }
            return motherWarning == nil
        case .addAndLink: return fatherPick != nil && (!female || womanRequest != nil)
        case .confirm: return true
        case .toLink, .newMember: return true
        case .approveOutside: return true
        case .askMissing: return true
        case .sendAsk: return Rules.canSendAsk(missing, note: askNote)
        }
    }

    /// لماذا الزرّ الرئيسي معطّل — سطر رسمي تحته بدل زرّ صامت
    private func disabledReason(_ action: Rules.Action) -> String? {
        guard canDecide, !busy, !enabled(action) else { return nil }
        switch action {
        case .link where step == .link:
            // الزرّ نفسه يقول «اختر الشخص الصحيح» — لا سطر مكرّر
            return nil
        case .link, .linkMother:
            return motherWarning == nil ? L10n.t(T.pickSuggestion, "Pick one of the suggestions.") : nil
        case .addAndLink:
            return fatherPick == nil ? L10n.t(T.pickFatherFirst, "Pick the father.") : nil
        default:
            return nil
        }
    }

    @ViewBuilder
    private var buttons: some View {
        let primary = Rules.primary(kind, step: step)
        VStack(spacing: DS.Spacing.sm) {
            if let why = disabledReason(primary) {
                Text(why).dsFont(.footnote).foregroundColor(DS.Color.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if step == .confirm || step == .newMember || step == .askMissing {
                HStack(spacing: DS.Spacing.sm) {
                    DSButton(L10n.t(step == .confirm ? T.cancel : T.back, step == .confirm ? "Cancel" : "Back"),
                             role: .cancel) {
                        errorText = nil
                        step = step == .confirm ? confirmFrom : (step == .askMissing ? .applicant : .link)
                    }
                    .disabled(busy)
                    DSButton(Rules.title(primary, female: female), tint: Self.executes(primary) ? DS.Color.success : nil,
                             isLoading: busy) { run(primary) }
                        .disabled(!enabled(primary))
                }
            } else if canDecide {
                if nothingToLink {
                    // بلا أي تطابق: «إضافة عضو جديد للشجرة» بتأكيد (البند ٣) — بدل «ربط» معطّل و«عضو جديد» بجانبه
                    DSButton(female ? L10n.t("إضافة بنت جديدة لشجرة النساء", "Add a new daughter to the women's tree")
                                    : L10n.t("إضافة عضو جديد للشجرة", "Add a new member to the tree"),
                             tint: DS.Color.success) {
                        askNewMember = true
                    }
                    .disabled(busy)
                } else {
                    DSButton(primaryTitle(primary), tint: Self.executes(primary) ? DS.Color.success : nil,
                             isLoading: busy) { run(primary) }
                        .disabled(!enabled(primary))
                    if let second = Rules.secondary(kind, step: step) {
                        DSButton(Rules.title(second, female: female), role: .cancel) {
                            // عضو جديد مع تطابق رقم = تأكيد ثانٍ صريح (لا مكرّر بلا قصد)
                            if second == .newMember && linkPhones { askNewMember = true } else { run(second) }
                        }
                        .disabled(busy)
                    }
                }
            }
            if step != .confirm && step != .newMember && step != .askMissing {
                footerLinks
                // «إغلاق» واضح كبقية مربّعات الطلبات (طلب المالك ٢٠٢٦-١١-٢٩) — زرّ «إلغاء» الخفيف أسفل المربّع
                DSButton(L10n.t("إغلاق", "Close"), role: .cancel, action: onClose)
                    .disabled(busy)
            }
        }
    }

    /// الزرّ المنفّذ أخضر (خطة إصلاح «الوارد» البند ١٣ مبكّراً)؛ «التالي» وما ينقل لخطوة يبقى كحلياً
    private static func executes(_ action: Rules.Action) -> Bool {
        action == .confirm || action == .approveOutside
    }

    /// «ربط» بلا اختيار في خطوة الربط: «اختر الشخص الصحيح» (معطّل) — لا يُختار أحد نيابةً عن المراجع
    private func primaryTitle(_ action: Rules.Action) -> String {
        if step == .link, action == .link, picked == nil || picked.map(lockedPhone) == true {
            return L10n.t("اختر الشخص الصحيح", "Pick the right person")
        }
        return Rules.title(action, female: female)
    }

    private var footerLinks: some View {
        HStack(spacing: DS.Spacing.lg) {
            if let onDetails, step == .applicant {
                textLink(L10n.t(T.details, "All details"), tint: AppSection.admin.ink, action: onDetails)
            }
            if onReject != nil {
                textLink(L10n.t(T.rejectWithReason, "Reject with reason"), tint: DS.Color.error) {
                    reason = ""
                    askReason = true
                }
            }
        }
        .frame(maxWidth: .infinity)
        .disabled(busy)
    }

    private func textLink(_ text: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).dsFont(.chip).foregroundColor(tint)
                .frame(minHeight: DS.Icon.tapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: التنفيذ

    private func run(_ action: Rules.Action) {
        errorText = nil
        if let next = Rules.next(after: action) {
            if next == .confirm { confirmFrom = step }
            if next == .link || next == .newMember { picked = next == .link ? picked : picked }
            step = next
            return
        }
        switch action {
        case .approveOutside: execute(.approveOutside)
        case .sendAsk: execute(.sendAsk)
        case .confirm: execute(confirmFrom == .newMember ? .addAndLink : (kind == .completion ? .linkMother : .link))
        default: break
        }
    }

    private func execute(_ what: Rules.Action) {
        guard canDecide, !busy, let m = member else { return }
        if DebugAdminProbe.dryRun("join box \(what) \(subject.id)") {
            errorText = L10n.t("تجربة: لم يُرسل شيء للسيرفر.", "Dry run: nothing was sent.")
            return
        }
        busy = true
        Task {
            let failure = await call(what, member: m)
            busy = false
            if let failure {
                errorText = failure
            } else {
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                // «بنت جديدة»: مربّع «تمت الإضافة» بزرَّي «فتح في شجرة النساء» و«الطلب التالي» (new-daughter.png ٤)
                if what == .addAndLink && female && usesShell {
                    addedResult = true
                    return
                }
                DSMomentToast.show(what == .approveOutside ? L10n.t("تم الاعتماد", "Approved")
                                   : what == .sendAsk ? L10n.t(T.askSent, "Request for missing details sent")
                                   : L10n.t("تم الربط", "Linked"))
                onDone()
            }
        }
    }

    /// نداءات السيرفر الموجودة — nil = نجح
    private func call(_ what: Rules.Action, member m: FamilyMember) async -> String? {
        switch what {
        case .sendAsk:
            let requestId: UUID?
            if case .completion(let r) = subject {
                requestId = r.id
            } else {
                requestId = await adminRequestVM.fetchWomanJoinRequest(for: m.id)?.requestId
            }
            guard let requestId else {
                return L10n.t("لا يوجد طلب معلّق لهذا الحساب — ربما عولج من قبل.",
                              "No pending request for this account — it may have been handled already.")
            }
            do {
                try await CompletionAsk.ask(requestId: requestId, fields: missing, note: askNote)
                return nil
            } catch {
                return CompletionAsk.message(error)
            }
        case .approveOutside:
            do {
                try await DaughterSons.approveJoin(memberId: m.id)
                await DaughterSonsIndex.shared.refresh(force: true)
                await OutsideJoinStore.shared.refresh(force: true)
                await memberVM.fetchAllMembers(force: true)
                return nil
            } catch {
                return DaughterSons.message(error)
            }
        case .linkMother:
            guard case .completion(let r) = subject else { return nil }
            let ok = await adminRequestVM.decideLineage(r, approve: true, reason: nil, motherId: picked)
            return ok ? nil : takeError()
        case .link where female, .addAndLink where female:
            guard let info = womanRequest else {
                return L10n.t("لا يوجد طلب انضمام معلّق لهذا الحساب — ربما عولج من قبل.",
                              "No pending join request for this account — it may have been handled already.")
            }
            let newDaughter = what == .addAndLink
            return await adminRequestVM.linkWomanAccount(requestId: info.requestId, memberId: m.id,
                                                         womanId: newDaughter ? nil : picked,
                                                         fatherId: newDaughter ? fatherPick?.id : nil,
                                                         // الاسم الأول وحده («انتصار») لا ما سجّله التسجيل في first_name («انتصار حسن علي») —
                                                         // عقدة شجرة النساء تعرض first_name فكانت تظهر بثلاثة أسماء (٢٠٢٦-١١-٣٠)
                                                         name: newDaughter ? applicantFirstWord : nil)
        case .link:
            guard let target = picked else { return nil }
            await adminRequestVM.mergeMemberIntoTreeMember(newMemberId: m.id, existingTreeMemberId: target)
            let result = adminRequestVM.mergeResult
            adminRequestVM.mergeResult = nil
            switch result {
            case .success?: return nil
            case .failure(let msg)?: return msg
            case nil:
                // قاصر: مربّع «اطلب موافقة ولي الأمر» يظهر — يُغلق هذا المربّع
                onClose()
                return takeError() ?? ""
            }
        case .addAndLink:
            await adminRequestVM.approveMember(memberId: m.id, fatherId: fatherPick?.id)
            if let e = takeError() { return e }
            return memberVM.member(byId: m.id)?.role == .pending
                ? L10n.t("تعذّر قبول العضو. حاول مرة أخرى.", "Couldn't approve the member. Try again.") : nil
        default:
            return nil
        }
    }

    /// خطأ نموذج العرض يظهر هنا داخل المربّع (لا تنبيه ثانٍ تحته)
    private func takeError() -> String? {
        let e = adminRequestVM.errorMessage
        adminRequestVM.errorMessage = nil
        return e
    }

    // MARK: التحميل

    private func load() async {
        guard !loaded else { return }
        if initialStep != .applicant { step = initialStep }
        if picked == nil, !female, let preselected,
           suggestedMen.contains(where: { $0.id == preselected }) || phoneMatches.contains(where: { $0.id == preselected && $0.linkable }) {
            picked = preselected
        }
        if let id = confirmPick {
            picked = id
            step = .link
            showLinkConfirm = true
        }
        // حساب الدخول لكل تطابق رقم من السيرفر نفسه (`profile_has_login`) — القوائم قد تفوّت بعضهم
        for p in phoneMatches where p.member != nil {
            if let has = await memberVM.profileHasLogin(p.id) {
                phoneLogin[p.id] = has
                if has, picked == p.id { picked = nil }
            }
        }
        switch source {
        case .womenDaughters:
            #if DEBUG
            if let seed = previewSeed {
                womanRequest = seed.request
                women = seed.women
                if let q = seed.manualQuery {
                    manualOpen = true
                    manualQuery = q
                    manualApplied = q
                    picked = manualResults.first.map(\.id)
                }
                if seed.changingFather { startChangeFather(); fatherPick = daughterFatherResults.first }
                preselectDaughter()
                loaded = true
                return
            }
            #endif
            if let m = member { womanRequest = await adminRequestVM.fetchWomanJoinRequest(for: m.id) }
            women = (try? await WomenStore.fetch()) ?? WomenStore.cache
            // اختيار مسبق: بنت واحدة فقط باسمها الأول تحت الأب الذي اختارته، بلا حساب لغيرها، ولا أخت بنفس الاسم
            preselectDaughter()
        case .motherSuggestions:
            if case .completion(let r) = subject {
                do {
                    mothers = try await SupabaseConfig.client
                        .rpc("lineage_mother_suggestions", params: ["p_request_id": r.id.uuidString]).execute().value
                    let matching = mothers.filter(\.husbandMatches)
                    if picked == nil, matching.count == 1 { picked = matching[0].id }
                } catch {
                    if !ErrorHelper.isCancellation(error) {
                        Log.warning("[JoinBox] lineage_mother_suggestions: \(error.localizedDescription)")
                    }
                }
            }
        case .familyTree, .none:
            women = WomenStore.cache
        }
        loaded = true
    }
}

// MARK: - «الأب الذي اختارته من الشجرة» (مواصفة daughter-onboarding ٢-٣، العيّنة ٠٢أ؛ س١٧)

/// كتلة الأب في خطوة البيانات للمتقدّمة «من العائلة»: الاسم الكامل وكلماته المطابقة لاسمها خضراء + «الأب والجد مطابقان»،
/// أو «الأب غير موجود في الشجرة — كتبت: «…»» + «متوفى» + سطر الإرشاد — و«تغيير الأب» في طرفها
struct JoinChosenFatherBlock: View {
    enum Content: Equatable {
        case chosen(words: [DaughterJoinRules.FatherWord], matches: Bool)
        case missing(name: String, deceased: Bool)
    }

    let content: Content
    /// «تغيير الأب» — nil لمن لا يقرّر
    let onChange: (() -> Void)?

    private typealias A = DaughterJoinRules.Ar

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous)
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.xs) {
                Image(systemName: isMissing ? "person.fill.questionmark" : "tree")
                    .dsGlyph(DS.Glyph.sm, weight: .semibold)
                    .foregroundColor(isMissing ? DS.Color.warning : DS.Color.palm)
                    .accessibilityHidden(true)
                Text(title)
                    .dsFont(.footnote)
                    .foregroundColor(DS.Color.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: DS.Spacing.sm)
                if let onChange {
                    Button(action: onChange) {
                        Text(L10n.t(A.changeFather, "Change father"))
                            .dsFont(.chip)
                            .foregroundColor(DS.Color.info)
                            .frame(minHeight: DS.Icon.tapTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.vertical, -DS.Spacing.sm)
                }
            }
            switch content {
            case .chosen(let words, let matches):
                words.enumerated().reduce(Text(verbatim: "")) { acc, item in
                    let (i, w) = item
                    return acc + Text(verbatim: (i > 0 ? " " : "") + w.text)
                        .foregroundColor(w.matches ? DS.Color.success : DS.Color.textPrimary)
                        .fontWeight(w.matches ? .medium : .regular)
                }
                .dsFont(.rowTitle)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(words.map(\.text).joined(separator: " "))
                JoinLinkChipView(chip: JoinLinkChip(text: matches ? L10n.t(A.fatherGrandMatch, "Father and grandfather match")
                                                              : L10n.t(A.fatherGrandDiffers, "Father or grandfather differs"),
                                                    tone: matches ? .green : .amber))
            case .missing(_, let deceased):
                if deceased {
                    JoinLinkChipView(chip: JoinLinkChip(text: L10n.t(A.missingDeceased, "Deceased"), tone: .grey))
                }
                Text(L10n.t(A.missingGuide, "Add the father from «Tree» with the admin tools, then pick him from «Change father»."))
                    .dsFont(.caption)
                    .foregroundColor(DS.Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(DS.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(DS.Color.accentLight.opacity(DS.Opacity.tintFillFaint)))
        .overlay(shape.strokeBorder(DS.Color.cardBorder, lineWidth: DS.Border.width))
    }

    private var isMissing: Bool { if case .missing = content { return true } else { return false } }

    private var title: String {
        switch content {
        case .chosen: return L10n.t(A.chosenFather, "Father she chose from the tree")
        case .missing(let n, _): return L10n.t(A.missingFather(n), "Father not in the tree — she wrote: «\(n)»")
        }
    }
}

// MARK: - الاسم الكامل: كلماته المطابقة للطلب خضراء

/// الاسم الكامل واضحاً (سطران إن لزم)، والكلمة المطابقة لجزء اسم الطلب خضراء وأعرض قليلاً؛ القارئ الصوتي يقرأ الاسم كاملاً
struct AdminFullNameText: View {
    let words: [AdminJoinBoxRules.NameWord]

    var body: some View {
        words.enumerated().reduce(Text(verbatim: "")) { acc, item in
            let (i, w) = item
            let piece = Text(verbatim: (i > 0 ? " " : "") + w.text)
                .foregroundColor(w.matches ? DS.Color.success : DS.Color.textPrimary)
                .fontWeight(w.matches ? .semibold : .regular)
            return acc + piece
        }
        .dsFont(.rowTitle)
        .lineLimit(2)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityLabel(words.map(\.text).joined(separator: " "))
    }
}

// MARK: - الشرائح: الميلاد و«الزوج: …»

/// «خالد · سعود · 1999 (· الزوج)» — كل قيمة شريحة صغيرة؛ المطابقة لبيانات الطلب خضراء بعلامة ✓، بلا تسميات رمادية،
/// والقارئ الصوتي يقرأ التسمية مع القيمة («الوالد خالد، مطابق»)
struct AdminValueChips: View {
    let chips: [AdminJoinBoxRules.Chip]

    var body: some View {
        DSChipFlow(spacing: DS.Spacing.xs) {
            ForEach(Array(chips.enumerated()), id: \.offset) { _, c in
                HStack(spacing: DS.Spacing.xxs) {
                    if c.matches {
                        Image(systemName: "checkmark")
                            .dsGlyph(DS.Glyph.micro, weight: .bold)
                            .accessibilityHidden(true)
                    }
                    Text(verbatim: AdminJoinBoxRules.chipText(c))
                        .dsFont(.caption)
                        .monospacedDigit()
                        .lineLimit(1)
                }
                .foregroundColor(c.matches ? DS.Color.success : DS.Color.textSecondary)
                .padding(.horizontal, DS.Spacing.sm)
                .padding(.vertical, DS.Spacing.xxs)
                .background(Capsule().fill(c.matches ? DS.Color.success.opacity(DS.Opacity.tintFill)
                                                     : DS.Color.cardBackgroundSoft))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(AdminJoinBoxRules.spoken(c))
            }
        }
    }
}
