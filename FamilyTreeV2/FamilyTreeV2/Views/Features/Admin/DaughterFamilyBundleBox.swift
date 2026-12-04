import SwiftUI
import Supabase

// MARK: - «بيانات الأسرة — استكمال التسجيل» في «الوارد» (العيّنة ٠٩، مواصفة daughter-onboarding §١-٤ د و§٤)
//
// مربّع بالمنتصف بصدفة مربّعات الانضمام: رأس كحلي (مربّع ذهبي + «بيانات الأسرة» + «استكمال التسجيل · الوقت») بزرّ ✕، والوسط
// يتمرّر: العضوة، «قرار لكل اسم»، وصفّ لكل بند بزرّي ✕/✓. الأسفل ثابت: الملخّص، «طلب معلومات» و«تنفيذ القرارات» (لا يتفعّل حتى
// يُقرَّر كل اسم — س٢)، ثم «كل التفاصيل» و«رفض الطلب كاملاً». التنفيذ يسأل أولاً «تنفيذ القرارات؟» ثم `decide_daughter_family`
// في معاملة واحدة؛ خطأ بند (`detail` = مفتاحه) يظهر على صفّه. القواعد والنصوص: `DaughterFamilyAdminRules`.
// قبل نشر دوال السيرفر: «تعذّر تحميل الطلب» بإعادة المحاولة، ولا كتابة.

extension DSBox {
    /// نسبة ارتفاع مربّع «بيانات الأسرة» من الشاشة (العيّنة ٠٩ — أطول من مربّع الانضمام، وتحت سقف اللوح ٠٫٨٦ من مساحته)
    static let familyBundleHeightShare: CGFloat = 0.76
}

enum DaughterFamilyAdminAPI {
    typealias AR = DaughterFamilyAdminRules

    nonisolated private struct IdParams: Encodable { let p_request_id: String }
    /// الخطأ: الرسالة الرسمية + مفتاح البند (`detail`) إن وُجد
    struct Failure: Error, Equatable {
        let message: String
        let itemKey: String?
        let reload: Bool
        var hint: String? = nil
    }

    static func failure(_ error: Error) -> Failure {
        let pg = error as? PostgrestError
        let hint = pg?.hint
        return Failure(message: AR.message(hint: hint, serverMessage: pg?.message), itemKey: pg?.detail,
                       reload: hint == "request_changed", hint: hint)
    }

    static func load(_ requestId: UUID) async throws -> AR.Payload {
        try await SupabaseConfig.client.rpc("daughter_family_for_admin",
                                            params: IdParams(p_request_id: requestId.uuidString.lowercased())).execute().value
    }

    static func decide(_ requestId: UUID, decisions: [String: String], edits: Int, note: String?) async throws {
        _ = try await SupabaseConfig.client.rpc("decide_daughter_family",
                                                params: AR.DecideParams(p_request_id: requestId.uuidString.lowercased(),
                                                                     p_decisions: decisions, p_edits: edits, p_note: note)).execute()
    }

    static func rejectAll(_ requestId: UUID, reason: String?) async throws {
        _ = try await SupabaseConfig.client.rpc("reject_daughter_family",
                                                params: AR.RejectParams(p_request_id: requestId.uuidString.lowercased(),
                                                                     p_reason: reason)).execute()
    }

    /// «طلب معلومات» = `ask_join_completion` بحقول الخطوات (`mother` · `marriage` · `children`)
    static func ask(_ requestId: UUID, fields: [String], note: String) async throws {
        let n = note.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let params: [String: AnyEncodable] = [
            "p_request_id": AnyEncodable(requestId.uuidString.lowercased()),
            "p_fields": AnyEncodable(fields),
            "p_note": AnyEncodable(n.isEmpty ? nil : n)
        ]
        _ = try await SupabaseConfig.client.rpc("ask_join_completion", params: params).execute()
    }
}

/// حمولة الطلب في `admin_requests.details` (للصفّ قبل فتح المربّع)
nonisolated struct DaughterFamilyRequestDetails: Decodable {
    let kind: String?
    let memberName: String?
    let summary: String?
    let treeChanged: Bool?
    let items: [DaughterFamilyAdminRules.Item]?

    var preview: String? {
        guard let husband = items?.first(where: { $0.type == .husband }),
              let name = husband.name, !name.isEmpty else { return summary }
        let source = husband.source == "family" ? "من العائلة" : "من خارج العائلة"
        return "ربط الزوج: \(name) · \(source)"
    }
    enum CodingKeys: String, CodingKey { case kind, memberName = "member_name", summary, treeChanged = "tree_changed", items }

    static func parse(_ details: String?) -> DaughterFamilyRequestDetails? {
        guard let data = details?.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(DaughterFamilyRequestDetails.self, from: data)
    }

    static func isDaughterFamily(_ details: String?) -> Bool { parse(details)?.kind == "daughter_family" }
}

// MARK: - صفّ «الوارد»: «استكمال التسجيل · الأسرة»

struct DaughterFamilyBundleRow: View {
    let request: AdminRequest
    @ObservedObject var adminRequestVM: AdminRequestViewModel
    @State private var open = false
    private typealias A = DaughterFamilyAdminRules.Ar

    var body: some View {
        let d = DaughterFamilyRequestDetails.parse(request.details)
        Button { open = true } label: {
            HStack(spacing: DS.Spacing.sm) {
                DSFieldIcon(name: "person.3.fill", tint: DS.Color.female)
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(L10n.t(A.inboxRow, "Complete registration · family"))
                        .dsFont(.rowTitle).foregroundColor(DS.Color.textPrimary)
                    Text(request.member?.fullName ?? d?.memberName ?? L10n.t("العضوة", "the member"))
                        .dsFont(.footnote).foregroundColor(DS.Color.textSecondary).dsNameLines()
                    if let s = d?.preview, !s.isEmpty {
                        Text(verbatim: s).dsFont(.caption).foregroundColor(DS.Color.textTertiary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
                if let created = request.createdAt {
                    Text(DateHelper.relativeTime(from: created)).dsFont(.caption).foregroundColor(DS.Color.textTertiary)
                }
                DSChevron()
            }
            .frame(minHeight: DS.Icon.tapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(DSScaleButtonStyle())
        .accessibilityHint(L10n.t("يفتح الطلب", "Opens the request"))
        .padding(DS.Spacing.md)
        .dsCard(padding: nil, radius: DS.Hub.tileRadius)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: DS.Spacing.xsm, leading: DS.Spacing.lg, bottom: DS.Spacing.xsm, trailing: DS.Spacing.lg))
        .dsCenterBox(isPresented: $open) {
            DaughterFamilyBundleBox(requestId: request.id,
                                    when: request.createdAt.map { DateHelper.relativeTime(from: $0) } ?? "",
                                    canDecide: adminRequestVM.canHandleRelativeAdd,
                                    onDone: {
                                        open = false
                                        Task { await adminRequestVM.fetchPolicyRequests() }
                                    },
                                    onClose: { open = false })
        }
    }
}

// MARK: - المربّع

struct DaughterFamilyBundleBox: View {
    typealias AR = DaughterFamilyAdminRules
    private typealias A = DaughterFamilyAdminRules.Ar

    let requestId: UUID
    /// «اليوم 4:40 م»
    let when: String
    var canDecide: Bool = true
    /// معاينة التصوير — لا نداء على السيرفر
    private var isPreview = false
    let onDone: () -> Void
    let onClose: () -> Void

    enum Mode: Equatable { case decide, ask, reject }

    @State private var completedLink = false
    @State private var payload: AR.Payload?
    @State private var decisions: [String: AR.Decision] = [:]
    @State private var loadFailed = false
    /// سبب فشل الفتح من السيرفر (منع الصلاحية…) — nil = «تعذّر تحميل الطلب»
    @State private var loadFailedText: String?
    @State private var loadCanRetry = true
    @State private var busy = false
    @State private var mode: Mode = .decide
    @State private var errorText: String?
    @State private var itemErrors: [String: String] = [:]
    @State private var confirmExecute = false
    @State private var showSpouseConfirm = false
    @State private var askSteps: Set<String> = []
    @State private var note = ""
    @State private var reason = ""
    /// «كل التفاصيل»: الحالة الاجتماعية وعدد التعديلات وطلب المعلومات المفتوح
    @State private var showDetails = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    #if DEBUG
    /// معاينة التصوير (`-uiPreviewFamilyAdmin`)
    init(preview: AR.Payload?, decisions: [String: AR.Decision], mode: Mode = .decide, itemErrors: [String: String] = [:],
         askSteps: Set<String> = [], loadFailedText: String? = nil, when: String) {
        self.requestId = UUID()
        self.when = when
        self.onDone = {}
        self.onClose = {}
        self.isPreview = true
        _payload = State(initialValue: preview)
        _loadFailed = State(initialValue: preview == nil)
        _loadFailedText = State(initialValue: loadFailedText)
        _loadCanRetry = State(initialValue: loadFailedText == nil)
        _decisions = State(initialValue: decisions)
        _mode = State(initialValue: mode)
        _itemErrors = State(initialValue: itemErrors)
        _askSteps = State(initialValue: askSteps)
    }
    #endif

    init(requestId: UUID, when: String, canDecide: Bool, onDone: @escaping () -> Void, onClose: @escaping () -> Void) {
        self.requestId = requestId
        self.when = when
        self.canDecide = canDecide
        self.onDone = onDone
        self.onClose = onClose
    }

    private var boxHeight: CGFloat { UIScreen.main.bounds.height * DSBox.familyBundleHeightShare }
    private var items: [AR.Item] { payload?.items ?? [] }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: DS.Spacing.xsm) {
                    if completedLink {
                        SpouseLinkPlaceSection(requestId: requestId)
                        DSButton("تم", size: .large, action: onDone)
                    } else if let p = payload {
                        switch mode {
                        case .decide:
                            if p.items.contains(where: { $0.type == .husband }) {
                                SpouseLinkPlaceSection(requestId: requestId, candidate: SpouseLinkCandidate())
                            }
                            decideContent(p)
                        case .ask: askContent
                        case .reject: rejectContent
                        }
                    } else if loadFailed {
                        // الرفض بسبب = قفل، والانقطاع = تنبيه — لا رمز «تمّ» على فشل
                        DSEmptyView(loadFailedText ?? L10n.t(A.loadFailed, "Couldn't load the request."),
                                    icon: loadCanRetry ? "exclamationmark.triangle.fill" : "lock.fill",
                                    tint: loadCanRetry ? DS.Color.warning : DS.Color.textSecondary, style: .compact)
                        if loadCanRetry {
                            DSButton(L10n.t("إعادة المحاولة", "Try again"), size: .large) { Task { await load() } }
                        }
                    } else {
                        DSPageLoader(fillsSpace: false)
                    }
                    if let errorText {
                        DSNoteCard(errorText, icon: "exclamationmark.triangle.fill", tint: DS.Color.error)
                    }
                }
                .padding(.horizontal, DS.Spacing.lg).padding(.vertical, DS.Spacing.md)
            }
            if payload != nil && !completedLink { footer }
        }
        .frame(height: boxHeight)
        .background(DS.Color.surface)
        .dsPanelContentHeight(extra: -DS.Spacing.lg)
        .task { if payload == nil && !isPreview { await load() } }
        .dsCenterBox(isPresented: $showSpouseConfirm) {
            SpouseLinkCandidateBox(requestId: requestId, candidate: SpouseLinkCandidate(), onConfirm: {
                showSpouseConfirm = false
                DispatchQueue.main.asyncAfter(deadline: .now() + DSMotion.boxHandoff) { execute() }
            }, onCancel: { showSpouseConfirm = false })
        }
        .dsAlert(L10n.t(A.confirmTitle, "Carry out the decisions?"), isPresented: $confirmExecute) {
            Button(L10n.t(A.execute, "Carry out the decisions")) { execute() }
            Button(L10n.t(A.cancel, "Cancel"), role: .cancel) {}
        } message: {
            Text(L10n.t(A.confirmBody, "What you approved is added to the tree."))
        }
    }

    // MARK: الرأس

    private var header: some View {
        HStack(spacing: DS.Spacing.md) {
            Image(systemName: "person.3.fill")
                .dsGlyph(DS.Glyph.lg, weight: .semibold)
                .foregroundStyle(DS.Color.gradientBand)
                .frame(width: DS.Icon.tapTarget, height: DS.Icon.tapTarget)
                .background(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous).fill(DS.Color.accentLight))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text(L10n.t(A.title, "Family details")).dsFont(.headline).foregroundColor(DS.Color.textOnPrimary)
                Text(verbatim: A.subtitle(when)).dsFont(.caption).foregroundColor(DS.Color.headerSubtitle)
                if payload?.treeChanged == true {
                    Label(L10n.t(A.treeChanged, "The tree changed"), systemImage: "exclamationmark.triangle.fill")
                        .dsFont(.caption).foregroundColor(DS.Color.accentLight)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Spacer(minLength: DS.Spacing.sm)
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .dsGlyph(DS.Glyph.md, weight: .semibold)
                    .foregroundColor(DS.Color.textOnPrimary)
                    .frame(width: DS.Icon.tapTarget, height: DS.Icon.tapTarget)
                    .background(Circle().fill(DS.Color.textOnPrimary.opacity(DS.Opacity.tintStroke)))
                    .contentShape(Circle())
            }
            .buttonStyle(DSScaleButtonStyle())
            .accessibilityLabel(L10n.t("إغلاق", "Close"))
        }
        .padding(.horizontal, DS.Spacing.lg)
        .padding(.vertical, DS.Spacing.smd)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.Color.gradientBand)
        .overlay(alignment: .bottom) { Rectangle().fill(DS.Color.accentLight).frame(height: DS.Border.widthBold) }
    }

    // MARK: القرارات

    @ViewBuilder
    private func decideContent(_ p: AR.Payload) -> some View {
        JoinLinkApplicantCard(name: p.member.fullName, line: AR.whoLine(p.member), female: true)
        if showDetails { detailsCard(p) }
        HStack {
            Text(L10n.t(A.decidePerName, "A decision per name"))
            Spacer()
            Text(verbatim: AR.namesCount(items.count)).monospacedDigit()
        }
        .dsFont(.caption).foregroundColor(DS.Color.textSecondary)
        .padding(.horizontal, DS.Spacing.xxs)
        .padding(.top, DS.Spacing.xxs)
        ForEach(items) { it in
            DaughterFamilyDecisionRow(item: it, decision: decisions[it.key],
                                      blocked: AR.approveBlocked(it, decisions: decisions),
                                      error: itemErrors[it.key], enabled: canDecide && !busy) { d in
                withAnimation(DSMotion.tap) {
                    decisions = AR.applying(decisions[it.key] == d ? nil : d, to: it.key, decisions: decisions, items: items)
                    itemErrors[it.key] = nil
                }
            }
        }
    }

    private func detailsCard(_ p: AR.Payload) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            if let m = p.marital {
                detailRow(L10n.t("الحالة الاجتماعية", "Marital status"),
                          m == "single" ? L10n.t(DaughterFamilyRules.Ar.single, "Not married") : L10n.t(DaughterFamilyRules.Ar.married, "Married"))
            }
            detailRow(L10n.t("تعديلات الطلب", "Request edits"), "\(p.edits)")
            if let ask = p.ask {
                detailRow(L10n.t(A.askInfo, "Ask for details"),
                          ask.fields.compactMap { DaughterFamilyRules.askStepTitle($0) }.joined(separator: "، ") + (ask.note.map { " — " + $0 } ?? ""))
            }
        }
        .padding(DS.Spacing.md)
        .background(RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous).fill(DS.Color.fieldFill))
        .transition(.dsReveal(reduceMotion: reduceMotion))
    }

    private func detailRow(_ k: String, _ v: String) -> some View {
        HStack(alignment: .top) {
            Text(k).dsFont(.footnote).foregroundColor(DS.Color.textSecondary)
            Spacer(minLength: DS.Spacing.sm)
            Text(verbatim: v).dsFont(.callout).foregroundColor(DS.Color.textPrimary).monospacedDigit()
                .multilineTextAlignment(.trailing)
        }
    }

    // MARK: «طلب معلومات» — الخطوات + ملاحظة ≤٢٠٠ (نمط `askMissing`)

    @ViewBuilder
    private var askContent: some View {
        Text(L10n.t(A.askTitle, "What needs reviewing?")).dsFont(.headline).foregroundColor(DS.Color.textPrimary)
        DSChipFlow {
            ForEach(AR.askFields, id: \.self) { f in
                DSChipButton(DaughterFamilyRules.askStepTitle(f) ?? f, isSelected: askSteps.contains(f)) {
                    if askSteps.contains(f) { askSteps.remove(f) } else { askSteps.insert(f) }
                }
            }
        }
        DSComposerField(icon: "text.bubble", label: L10n.t(A.askNote, "A note to the member (optional)"),
                        placeholder: "", text: $note, multiline: true, limit: AR.noteMax)
    }

    // MARK: «رفض الطلب كاملاً» — السبب

    @ViewBuilder
    private var rejectContent: some View {
        Text(L10n.t(A.rejectTitle, "Reason for rejection")).dsFont(.headline).foregroundColor(DS.Color.textPrimary)
        if AR.allRejected(decisions, items: items) {
            Text(L10n.t(A.allRejectedNote, "All names are rejected — write the reason to reject the request.")).dsFont(.footnote)
                .foregroundColor(DS.Color.textSecondary).fixedSize(horizontal: false, vertical: true)
        }
        DSComposerField(icon: "text.bubble", label: L10n.t(A.reasonRequired, "The reason (required)"),
                        placeholder: "", text: $reason, multiline: true, limit: AR.noteMax)
        Text(L10n.t(A.reasonHint, "The reason reaches the member with her details to review.")).dsFont(.footnote)
            .foregroundColor(DS.Color.textTertiary).fixedSize(horizontal: false, vertical: true)
    }

    // MARK: الأسفل الثابت

    @ViewBuilder
    private var footer: some View {
        switch mode {
        case .decide:
            decideFooter
        case .ask:
            modeFooter(primary: L10n.t(A.askSend, "Send the request"), enabled: !askSteps.isEmpty, action: sendAsk)
        case .reject:
            // «إرسال الرفض» لا يتفعّل حتى يُكتب السبب (المالك ٢٠٢٦-١٢-٠٢ س٦)
            modeFooter(primary: L10n.t(A.rejectSend, "Send rejection"), enabled: AR.rejectReasonReady(reason), destructive: true,
                       action: sendReject)
        }
    }

    private func modeFooter(primary: String, enabled: Bool, destructive: Bool = false, action: @escaping () -> Void) -> some View {
        HStack(spacing: DS.Spacing.sm) {
            DSButton(L10n.t(A.cancel, "Cancel"), role: .cancel, fullWidth: false) { switchMode(.decide) }
                .fixedSize(horizontal: true, vertical: false)
            DSButton(primary, role: destructive ? .destructive : nil, isLoading: busy, action: action)
                .disabled(!enabled || busy)
        }
        .padding(.horizontal, DS.Spacing.lg)
        .padding(.vertical, DS.Spacing.sm)
        .background(DS.Color.surface)
        .overlay(alignment: .top) { Rectangle().fill(DS.Color.cardBorder).frame(height: DS.Border.width) }
    }

    /// الملخّص · «طلب معلومات» (رمادي) + «تنفيذ القرارات» (أخضر — رمادي صريح حتى يُقرَّر كل اسم) · «كل التفاصيل» · «رفض الطلب كاملاً»
    private var decideFooter: some View {
        let s = AR.summary(decisions, items: items)
        let ready = canDecide && AR.canExecute(decisions, items: items)
        return VStack(spacing: DS.Spacing.xsm) {
            (Text(verbatim: "\(s.approve) " + L10n.t(A.approveWord, "approved")).fontWeight(.semibold).foregroundColor(DS.Color.textPrimary)
             + Text(verbatim: " · \(s.reject) " + L10n.t(A.rejectWord, "rejected") + " · \(s.undecided) "
                    + L10n.t(A.undecidedWord, "undecided")))
                .dsFont(.caption).monospacedDigit()
                .foregroundColor(DS.Color.textSecondary)
                .frame(maxWidth: .infinity)
            HStack(spacing: DS.Spacing.sm) {
                DSButton(L10n.t(A.askInfo, "Ask for details"), role: .cancel, fullWidth: false) { switchMode(.ask) }
                    .disabled(!canDecide || busy)
                    .fixedSize(horizontal: true, vertical: false)
                if ready {
                    DSButton(L10n.t(A.execute, "Carry out the decisions"), icon: "checkmark", tint: DS.Color.success, isLoading: busy) {
                        // كل الأسماء مرفوضة = رفض الطلب كاملاً بسببه (المالك س٦ — لا رفض بلا سبب)
                        if AR.allRejected(decisions, items: items) { switchMode(.reject) } else if items.contains(where: { $0.type == .husband && decisions[$0.key] == .approve }) { showSpouseConfirm = true } else { confirmExecute = true }
                    }
                    .disabled(busy)
                    .layoutPriority(2)
                } else {
                    // معطّل = رمادي محايد صريح، لا أخضر باهت (كأسفل مربّع الانضمام)
                    Label(L10n.t(A.execute, "Carry out the decisions"), systemImage: "checkmark")
                        .dsFont(.button)
                        .foregroundColor(DS.Color.textOnPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(DSBox.buttonLabelMinScale)
                        .padding(.horizontal, DS.Spacing.md)
                        .frame(maxWidth: .infinity, minHeight: DSBox.buttonHeight)
                        .background(DSBox.buttonShape.fill(DS.Color.textTertiary.opacity(DS.Opacity.disabled)))
                        .layoutPriority(2)
                        .accessibilityAddTraits(.isButton)
                        .accessibilityHint(L10n.t(A.decisionsIncomplete, "A name is still undecided."))
                }
            }
            HStack(spacing: DS.Spacing.xl) {
                footerLink(showDetails ? L10n.t("إخفاء التفاصيل", "Hide details") : L10n.t(A.allDetails, "All details"),
                           tint: DS.Color.info) { withAnimation(reduceMotion ? DSMotion.fade : DSMotion.reveal) { showDetails.toggle() } }
                if canDecide {
                    footerLink(L10n.t(A.rejectAll, "Reject the whole request"), tint: DS.Color.error) { switchMode(.reject) }
                }
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, DS.Spacing.lg)
        .padding(.vertical, DS.Spacing.sm)
        .background(DS.Color.surface)
        .overlay(alignment: .top) { Rectangle().fill(DS.Color.cardBorder).frame(height: DS.Border.width) }
    }

    private func footerLink(_ title: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).dsFont(.chip).foregroundColor(tint)
                .frame(minHeight: DS.Icon.tapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(busy)
    }

    private func switchMode(_ m: Mode) {
        errorText = nil
        withAnimation(reduceMotion ? DSMotion.fade : DSMotion.reveal) { mode = m }
    }

    // MARK: النداءات

    private func load() async {
        loadFailed = false
        do {
            let p = try await DaughterFamilyAdminAPI.load(requestId)
            payload = p
            decisions = AR.initialDecisions(p.items)
        } catch {
            if !ErrorHelper.isCancellation(error) {
                Log.warning("[DaughterFamily] daughter_family_for_admin: \(error.localizedDescription)")
                let pg = error as? PostgrestError
                let f = AR.loadFailure(hint: pg?.hint, serverMessage: pg?.message)
                loadFailedText = f.text
                loadCanRetry = f.canRetry
                loadFailed = true
            }
        }
    }

    /// بعد فشل التنفيذ: يُعاد تحميل الطلب (الفحص المسبق لكل بند) فيظهر السبب على صفّ بنده، وتبقى قرارات المدير لما سواه.
    /// يرجع مفاتيح البنود الفاشلة بعد الإعادة (nil = تعذّرت الإعادة)
    private func reloadAfterFailure() async -> Set<String>? {
        guard let p = try? await DaughterFamilyAdminAPI.load(requestId) else { return nil }
        let kept = decisions
        payload = p
        decisions = AR.reloaded(kept, items: p.items)
        return AR.failedKeys(p.items)
    }

    private func execute() {
        guard let p = payload, AR.canExecute(decisions, items: p.items), NetworkMonitor.shared.requireOnline() else { return }
        busy = true
        errorText = nil
        itemErrors = [:]
        Task {
            defer { busy = false }
            do {
                try await DaughterFamilyAdminAPI.decide(requestId, decisions: AR.payload(decisions, items: p.items),
                                                       edits: p.edits, note: nil)
                DSMomentToast.show(L10n.t(A.executed, "Decisions carried out"))
                if p.items.contains(where: { $0.type == .husband && decisions[$0.key] == .approve }) { completedLink = true } else { onDone() }
            } catch {
                let f = DaughterFamilyAdminAPI.failure(error)
                if let key = f.itemKey, p.items.contains(where: { $0.key == key }) {
                    itemErrors[key] = f.message
                } else {
                    errorText = f.message
                }
                if f.reload {
                    await load()
                } else if f.itemKey == nil, AR.reloadsAfterFailure(hint: f.hint) {
                    // مفتاح البند لا يصل (السيرفر يرسله في `details` و`PostgrestError` يقرأ `detail`) — يُعاد الفحص المسبق؛
                    // تُمسح الرسالة فقط إن ظهر بند فاشل جديد (السبب الآن على صفّه)، وإلا تبقى رسالة السيرفر كما هي
                    let before = AR.failedKeys(p.items)
                    if let after = await reloadAfterFailure(), !after.subtracting(before).isEmpty {
                        errorText = nil
                    }
                }
            }
        }
    }

    private func sendAsk() {
        guard !askSteps.isEmpty, NetworkMonitor.shared.requireOnline() else { return }
        busy = true
        errorText = nil
        Task {
            defer { busy = false }
            do {
                try await DaughterFamilyAdminAPI.ask(requestId, fields: AR.askFields.filter(askSteps.contains), note: note)
                DSMomentToast.show(L10n.t("تم إرسال الطلب", "Request sent"))
                onDone()
            } catch {
                errorText = DaughterFamilyAdminAPI.failure(error).message
            }
        }
    }

    private func sendReject() {
        guard AR.rejectReasonReady(reason), NetworkMonitor.shared.requireOnline() else { return }
        busy = true
        errorText = nil
        let r = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            defer { busy = false }
            do {
                try await DaughterFamilyAdminAPI.rejectAll(requestId, reason: r.isEmpty ? nil : r)
                DSMomentToast.show(L10n.t("تم الرفض", "Rejected"))
                onDone()
            } catch {
                errorText = DaughterFamilyAdminAPI.failure(error).message
            }
        }
    }
}

// MARK: - صفّ قرار (العيّنة ٠٩): النوع · الاسم · الشرائح | ✕ ✓

struct DaughterFamilyDecisionRow: View {
    typealias AR = DaughterFamilyAdminRules
    let item: AR.Item
    let decision: AR.Decision?
    let blocked: Bool
    let error: String?
    let enabled: Bool
    let onDecide: (AR.Decision) -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous)
        let edge: Color = decision == .approve ? DS.Color.success : decision == .reject ? DS.Color.error : DS.Color.cardBorder
        HStack(spacing: DS.Spacing.sm) {
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text(AR.title(item)).dsFont(.caption).foregroundColor(DS.Color.textSecondary)
                Text(verbatim: AR.displayName(item)).dsFont(.body).foregroundColor(DS.Color.textPrimary).monospacedDigit()
                    .fixedSize(horizontal: false, vertical: true)
                DSChipFlow {
                    ForEach(Array(AR.chips(item).enumerated()), id: \.offset) { _, c in
                        JoinLinkChipView(chip: JoinLinkChip(text: c.text, tone: chipTone(c.tone)))
                    }
                }
                switch AR.precheck(item) {
                case .ok:
                    if let error { reasonLine(error) }
                case .dependsFailed:
                    reasonLine(L10n.t(AR.Ar.followsHusband, "Follows the husband's decision"))
                case .failed(let why):
                    reasonLine(why)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            circle(.reject, on: decision == .reject, disabled: !enabled)
            circle(.approve, on: decision == .approve, disabled: !enabled || blocked)
        }
        .padding(.vertical, DS.Spacing.xsm)
        .padding(.leading, DS.Spacing.md)
        .padding(.trailing, DS.Spacing.sm)
        .background(shape.fill(decision == .reject ? DS.Color.error.opacity(DS.Opacity.tintFillFaint)
                               : decision == .approve ? DS.Color.success.opacity(DS.Opacity.tintFillFaint) : DS.Color.surface))
        .overlay(shape.strokeBorder(decision == nil ? edge : edge.opacity(DS.Opacity.selectedStroke),
                                    lineWidth: decision == nil ? DS.Border.width : DS.Border.widthBold))
        .accessibilityElement(children: .contain)
    }

    private func chipTone(_ t: AR.Chip.Tone) -> JoinLinkChip.Tone {
        switch t {
        case .green: return .green
        case .grey: return .grey
        case .info: return .grey
        case .amber: return .amber
        }
    }

    private func reasonLine(_ text: String) -> some View {
        Label { Text(text).fixedSize(horizontal: false, vertical: true) } icon: {
            Image(systemName: "exclamationmark.circle.fill").dsGlyph(DS.Glyph.sm)
        }
        .dsFont(.caption)
        .foregroundColor(DS.Color.error)
    }

    private func circle(_ d: AR.Decision, on: Bool, disabled: Bool) -> some View {
        let fill: Color = d == .approve ? DS.Color.successFill : DS.Color.errorFill
        return Button { onDecide(d) } label: {
            Image(systemName: d == .approve ? "checkmark" : "xmark")
                .dsGlyph(DS.Glyph.lg, weight: .semibold)
                .foregroundColor(on ? DS.Color.textOnPrimary : DS.Color.textTertiary)
                .frame(width: DS.Icon.tapTarget, height: DS.Icon.tapTarget)
                .background(Circle().fill(on ? fill : DS.Color.surface))
                .overlay(Circle().strokeBorder(on ? .clear : DS.Color.cardBorderStrong.opacity(DS.Opacity.tintStroke),
                                               lineWidth: DS.Border.widthBold))
                .contentShape(Circle())
        }
        .buttonStyle(DSScaleButtonStyle())
        .disabled(disabled)
        .opacity(disabled && !on ? DS.Opacity.disabled : 1)
        .accessibilityLabel(d == .approve ? L10n.t(AR.Ar.approve, "Approve") : L10n.t(AR.Ar.reject, "Reject"))
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}
