import SwiftUI
import Supabase

// MARK: - «الوارد»: طلب ربط الزوج أو الزوجة من العائلة (العيّنة spouse2.html القسم ٣، المالك ٢٠٢٦-١١-٢٨)
//
// البطاقة نفسها تحمل كل شيء (كما في العيّنة): نوع الطلب ووقته · الاسم · الاسم المكتوب · مقترحات من الشجرة بزرّ «ربط»
// (`link_outside_spouse`)؛ وإن لم يوجد ما يُربط: «الزوجة غير مضافة بالتطبيق» + (الوالد موجود) «إضافة «فلانة» تحت والدها وربط
// الزوج» (`add_daughter_and_link_spouse`) · «اختيار من الشجرة يدوياً» (`DSMemberPickerBox`: بنات العائلة للزوجة، رجال العائلة
// للزوج) · «طلب معلومات من العضو» (`ask_join_completion` بحقل `spouse_name`) · «رفض مع سبب» (`reject_spouse_request`).
// الأزرار وترتيبها: `SpouseLinkRules.actions`.

enum SpouseLinkAdmin {
    static func suggestions(_ requestId: UUID) async throws -> SpouseLinkRules.Suggestions {
        try await SupabaseConfig.client.rpc("spouse_link_suggestions", params: ["p_request_id": requestId.uuidString])
            .execute().value
    }

    static func link(_ requestId: UUID, target: UUID, wifeNode: UUID?) async throws {
        var p: [String: AnyJSON] = ["p_request_id": .string(requestId.uuidString), "p_target_id": .string(target.uuidString)]
        p["p_wife_node_id"] = wifeNode.map { .string($0.uuidString) } ?? .null
        _ = try await SupabaseConfig.client.rpc("link_outside_spouse", params: p).execute()
    }

    static func addUnderFather(_ requestId: UUID, fatherId: UUID, firstName: String) async throws {
        let p: [String: AnyJSON] = ["p_request_id": .string(requestId.uuidString), "p_father_id": .string(fatherId.uuidString),
                                   "p_first_name": .string(firstName)]
        _ = try await SupabaseConfig.client.rpc("add_daughter_and_link_spouse", params: p).execute()
    }

    static func askInfo(_ requestId: UUID, note: String) async throws {
        let n = SignupOriginRules.tidy(note)
        let p: [String: AnyJSON] = ["p_request_id": .string(requestId.uuidString), "p_fields": .array([.string("spouse_name")]),
                                   "p_note": n.isEmpty ? .null : .string(n)]
        _ = try await SupabaseConfig.client.rpc("ask_join_completion", params: p).execute()
    }

    static func reject(_ requestId: UUID, reason: String) async throws {
        let r = SignupOriginRules.tidy(reason)
        let p: [String: AnyJSON] = ["p_request_id": .string(requestId.uuidString), "p_reason": r.isEmpty ? .null : .string(r)]
        _ = try await SupabaseConfig.client.rpc("reject_spouse_request", params: p).execute()
    }

    static func message(_ error: Error) -> String {
        switch (error as? PostgrestError)?.hint ?? "" {
        case "bad_target": return L10n.t("الاختيار ليس في الشجرة بالصفة المطلوبة.", "That person isn't in the tree as required.")
        case "spouse_in_family": return L10n.t("زوجها من العائلة — لا يُكتب فوقه.", "Her husband is from the family — not overwritten.")
        case "spouse_has_account": return L10n.t("مربوط بحساب آخر في التطبيق.", "Linked to another account in the app.")
        case "own_request": return L10n.t("لا تقرّر في طلبك.", "You can't decide your own request.")
        // 20261128191000: نصوص السيرفر العربية
        case "choose_wife":
            return L10n.t("للرجل زوجة في الشجرة — اختر الزوجة أو «زوجة أخرى غير مضافة».", "He has a wife in the tree — choose her or «another wife».")
        case "daughter_exists":
            return AuthViewModel.serverMessage(error, fallback: L10n.t("للأب بنت بهذا الاسم في الشجرة — اربطها هي.",
                                                                       "The father already has a daughter with this name — link her."))
        case "approval_needs_manager", "bad_payload":
            return AuthViewModel.serverMessage(error, fallback: L10n.t("تعذّر الربط.", "Couldn't link."))
        default: return DaughterSons.message(error)
        }
    }
}

/// البطاقة في قائمة «الوارد»
struct OutsideSpouseRequestCard: View {
    let request: AdminRequest
    @ObservedObject var adminRequestVM: AdminRequestViewModel

    var body: some View {
        OutsideSpouseRequestContent(requestId: request.id,
                                    memberName: request.member?.fullName ?? L10n.t("العضو", "the member"),
                                    age: request.createdAt.map { DateHelper.relativeTime(from: $0) },
                                    details: SpouseLinkRules.Details.parse(request.details),
                                    canDecide: adminRequestVM.canHandleRelativeAdd,
                                    men: adminRequestVM.memberVM?.allMembers ?? []) {
            adminRequestVM.lineageRequests.removeAll { $0.id == request.id }
            Task {
                _ = try? await WomenStore.fetch()
                NotificationCenter.default.post(name: .womenMembersChanged, object: nil)
            }
        }
        .padding(DS.Spacing.md)
        .dsCard(padding: nil, radius: DS.Hub.tileRadius)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: DS.Spacing.xsm, leading: DS.Spacing.lg, bottom: DS.Spacing.xsm, trailing: DS.Spacing.lg))
    }
}

struct OutsideSpouseRequestContent: View {
    let requestId: UUID
    let memberName: String
    let age: String?
    let details: SpouseLinkRules.Details?
    let canDecide: Bool
    /// رجال الشجرة (للمنتقي اليدوي عند «الزوج»)
    let men: [FamilyMember]
    let onDone: () -> Void
    /// المعاينة تحقن الاقتراحات (بلا سيرفر)
    var injected: SpouseLinkRules.Suggestions? = nil

    private typealias S = SpouseLinkRules
    private typealias T = SpouseLinkRules.Ar

    @State private var sugg: S.Suggestions?
    @State private var linked = false
    @State private var busy = false
    @State private var errorText: String?
    @State private var confirm: S.Action?
    @State private var pendingPlace: SpouseLinkCandidate?
    @State private var showPicker = false
    @State private var pickerSearch = ""
    @State private var showAsk = false
    @State private var askNote = ""
    @State private var showReject = false
    @State private var reason = ""
    /// اختيار زوجة الرجل قبل ربط «الزوج» (ملاحظة «المنتقد» ٢٠٢٦-١١-٢٨): للرجل زوجة بلا حساب ← يختار المدير، وإلا
    /// كانت تُنشأ عقدة زوجة ثانية لنفس المرأة
    @State private var wifeChoice: WifeChoice?

    private struct WifeChoice: Identifiable {
        let manId: UUID
        let wives: [S.Wife]
        var id: UUID { manId }
    }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var relation: S.Relation { details?.relation ?? .wife }
    private var matches: [S.Match] { sugg?.matches ?? [] }
    private var fathers: [S.Father] { sugg?.fathers ?? [] }
    private var actions: [S.Action] { S.actions(relation, matches: matches, fathers: fathers) }
    private var typedFirst: String { S.firstName(details?.typedName ?? "") }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            header
            if linked {
                SpouseLinkPlaceSection(requestId: requestId)
                DSButton("تم", size: .large, action: onDone)
            } else if sugg == nil {
                DSPageLoader(fillsSpace: false).padding(.vertical, DS.Spacing.xs)
            } else {
                content.transition(.dsReveal(reduceMotion: reduceMotion))
            }
            if let errorText {
                Text(errorText).dsFont(.footnote).foregroundColor(DS.Color.error)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .animation(reduceMotion ? DSMotion.fade : DSMotion.reveal, value: sugg == nil)
        .task(id: requestId) { await load() }
        .dsCenterBox(item: $pendingPlace) { choice in
            SpouseLinkCandidateBox(requestId: requestId, candidate: choice, onConfirm: {
                pendingPlace = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + DSMotion.boxHandoff) {
                    if let father = choice.fatherId { run(.addUnderFather(father), firstName: choice.firstName) }
                    else if let target = choice.targetId { link(target, wifeNode: choice.wifeNodeId) }
                }
            }, onCancel: { pendingPlace = nil })
        }
        .dsAlert(T.askTitle, isPresented: $showAsk) {
            TextField(T.askNotePlaceholder, text: $askNote).dsAlertField()
            Button(T.askSend) { ask() }
            Button(L10n.t("إلغاء", "Cancel"), role: .cancel) {}
        } message: {
            Text(T.askBody)
        }
        .dsAlert(L10n.t("سبب الرفض", "Rejection Reason"), isPresented: $showReject) {
            TextField(L10n.t("اكتب السبب (اختياري)", "Reason (optional)"), text: $reason).dsAlertField()
            Button(L10n.t("إرسال الرفض", "Send Rejection"), role: .destructive) { reject() }
            Button(L10n.t("إلغاء", "Cancel"), role: .cancel) {}
        }
        .dsCenterBox(isPresented: $showPicker) { picker }
        .dsCenterBox(item: $wifeChoice) { choice in wifeChooser(choice) }
    }

    // MARK: الرأس: النوع والوقت · الاسم · الاسم المكتوب

    private var header: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
            HStack(spacing: DS.Spacing.sm) {
                SignupRingsGlyph(size: DS.Glyph.lg)
                    .foregroundColor(DS.Color.sadu)
                Text(S.inboxTitle(relation)).dsFont(.caption).foregroundColor(DS.Color.textSecondary)
                Spacer(minLength: 0)
                if let age { Text(age).dsFont(.caption).foregroundColor(DS.Color.textTertiary) }
            }
            Text(verbatim: memberName).dsFont(.rowTitle).foregroundColor(DS.Color.textPrimary).dsNameLines()
            if let d = details {
                Text(verbatim: T.typedLine(relation) + d.spouseName)
                    .dsFont(.footnote).foregroundColor(DS.Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: المحتوى حسب الاقتراحات

    @ViewBuilder private var content: some View {
        let linkable = matches.filter(\.canLink)
        if !linkable.isEmpty {
            Text(T.suggestions).dsFont(.sectionTitle).foregroundColor(DS.Color.textSecondary)
            VStack(spacing: 0) {
                ForEach(Array(linkable.enumerated()), id: \.element.id) { i, m in
                    if i > 0 { DSDivider() }
                    matchRow(m)
                }
            }
            .padding(.horizontal, DS.Spacing.sm)
            .background(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous).fill(DS.Color.cardBackgroundSoft))
        }
        if S.notInApp(relation, matches: matches) {
            noteBox(title: T.notInApp(relation), body: T.notInAppBody(relation), tint: DS.Color.warning)
        }
        if let f = fathers.first, actions.contains(.addUnderFather(f.id)) {
            fatherBox(f)
        }
        if canDecide {
            VStack(spacing: DS.Spacing.sm) {
                ForEach(actions.filter { if case .link = $0 { return false }; return true }, id: \.self) { a in
                    actionButton(a)
                }
            }
            Button { reason = ""; showReject = true } label: {
                Text(T.rejectWithReason).dsFont(.chip).foregroundColor(DS.Color.error)
                    .frame(maxWidth: .infinity, minHeight: DS.Icon.tapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(busy)
        }
    }

    private func matchRow(_ m: S.Match) -> some View {
        HStack(spacing: DS.Spacing.sm) {
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text(verbatim: m.fullName).dsFont(.rowTitle).foregroundColor(DS.Color.textPrimary)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                if let h = m.husbandName, !h.isEmpty {
                    Text(verbatim: T.linkedTo(relation) + h).dsFont(.caption).foregroundColor(DS.Color.textTertiary)
                }
            }
            Spacer(minLength: DS.Spacing.sm)
            if canDecide {
                DSChipButton(T.link, icon: "link", tint: DS.Color.success, size: .small, isLoading: busy) {
                    prepare(.link(m.id))
                }
                .disabled(busy)
            }
        }
        .padding(.vertical, DS.Spacing.sm)
    }

    private func noteBox(title: String, body: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
            Text(title).dsFont(.rowTitle).foregroundColor(tint)
            Text(body).dsFont(.footnote).foregroundColor(DS.Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(DS.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
            .fill(tint.opacity(DS.Opacity.tintFillSoft)))
    }

    private func fatherBox(_ f: S.Father) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
            Label {
                Text(T.fatherFound).dsFont(.rowTitle).foregroundColor(DS.Color.textPrimary)
            } icon: {
                Image(systemName: "checkmark.circle.fill").dsGlyph(DS.Glyph.md).foregroundColor(DS.Color.success)
            }
            Text(verbatim: f.fullName).dsFont(.footnote).foregroundColor(DS.Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(DS.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
            .strokeBorder(DS.Color.cardBorderStrong, lineWidth: DS.Border.width))
    }

    @ViewBuilder private func actionButton(_ a: S.Action) -> some View {
        switch a {
        case .addUnderFather:
            DSButton(T.addUnderFather(typedFirst), icon: "person.badge.plus", tint: DS.Color.success, isLoading: busy) {
                prepare(a)
            }
            .disabled(busy)
        case .pickManually:
            DSButton(T.pickManually, icon: "list.bullet", role: .cancel) { pickerSearch = ""; showPicker = true }
                .disabled(busy)
        case .askInfo:
            DSButton(T.askInfo, icon: "questionmark.bubble", role: .cancel) { askNote = ""; showAsk = true }
                .disabled(busy)
        case .link:
            EmptyView()
        }
    }

    // MARK: المنتقي اليدوي

    private var pickerCandidates: [FamilyMember] {
        if relation == .wife {
            let menIds = Set(men.map(\.id))
            return WomenStore.cache.filter { $0.isFemale && $0.fatherId.map(menIds.contains) == true }
        }
        return men.filter { !$0.isFemale && $0.role != .pending }
    }

    private var picker: some View {
        DSMemberPickerBox(title: T.pickManually,
                          subtitle: relation == .wife ? L10n.t("بنات العائلة في شجرة النساء", "Family daughters in the women's tree")
                                                      : L10n.t("رجال العائلة في الشجرة", "Family men in the tree"),
                          icon: relation == .wife ? "person.fill" : "person.fill",
                          candidates: pickerCandidates, search: $pickerSearch,
                          requiresSpecificQuery: false, listsAllWhenEmpty: false,
                          tint: relation == .wife ? DS.Color.female : DS.Color.male,
                          onPick: { m in
                              showPicker = false
                              prepare(.link(m.id))
                          },
                          onCancel: { showPicker = false })
    }

    // MARK: اختيار الزوجة (الزوج من العائلة)

    /// زوجات الرجل: من الاقتراح إن كان منها، وإلا من شجرة النساء المحمّلة (المنتقي اليدوي)
    private func wives(of manId: UUID) -> [S.Wife] {
        if let m = matches.first(where: { $0.id == manId }), !m.wives.isEmpty { return m.wives }
        return WomenStore.cache
            .filter { $0.husbandId == manId && $0.isFemale }
            .map { S.Wife(id: $0.id, fullName: $0.fullName, hasAccount: WomenStore.linkedUserByWoman[$0.id] != nil,
                          isDeceased: $0.isDeceased == true) }
    }

    private func wifeChooser(_ choice: WifeChoice) -> some View {
        DSComposer(title: T.chooseWifeTitle, subtitle: targetName(.link(choice.manId)), icon: "person.2.fill",
                   tint: DS.Color.female, actionTitle: "", showsAction: false, canSubmit: false,
                   onSubmit: {}, onCancel: { wifeChoice = nil }) {
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                Text(T.chooseWifeBody).dsFont(.footnote).foregroundColor(DS.Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 0) {
                    ForEach(Array(choice.wives.enumerated()), id: \.element.id) { i, w in
                        if i > 0 { DSDivider() }
                        wifeRow(w) { pickWife(choice.manId, node: w.id) }
                    }
                }
                .padding(.horizontal, DS.Spacing.sm)
                .background(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous).fill(DS.Color.cardBackgroundSoft))
                DSButton(T.otherWife, icon: "person.badge.plus", role: .cancel) {
                    pickWife(choice.manId, node: S.newWifeNode)
                }
            }
        }
    }

    private func wifeRow(_ w: S.Wife, onPick: @escaping () -> Void) -> some View {
        Button(action: onPick) {
            HStack(spacing: DS.Spacing.sm) {
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(verbatim: w.fullName).dsFont(.rowTitle).foregroundColor(DS.Color.textPrimary)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    let tags = [w.nameMatch ? T.nameMatches : nil, w.isDeceased ? T.deceasedWife : nil].compactMap { $0 }
                    if !tags.isEmpty {
                        Text(verbatim: tags.joined(separator: " · ")).dsFont(.caption).foregroundColor(DS.Color.textTertiary)
                    }
                }
                Spacer(minLength: DS.Spacing.sm)
                Image(systemName: "link").dsGlyph(DS.Glyph.md).foregroundColor(DS.Color.success)
            }
            .padding(.vertical, DS.Spacing.sm)
            .frame(minHeight: DS.Icon.tapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(busy)
    }

    private func pickWife(_ manId: UUID, node: UUID) {
        wifeChoice = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + DSMotion.boxHandoff) { pendingPlace = SpouseLinkCandidate(targetId: manId, wifeNodeId: node) }
    }

    // MARK: التأكيد والتنفيذ

    private var confirmTitle: String {
        if case .addUnderFather = confirm { return T.addUnderFather(typedFirst) }
        return L10n.t("ربط الحساب بالشجرة", "Link the account to the tree")
    }

    private var confirmBody: String {
        let who = targetName(confirm)
        switch confirm {
        case .addUnderFather?:
            return L10n.t("تُضاف «\(typedFirst)» بنتاً لـ«\(who)» في شجرة النساء، ويُربط «\(memberName)» زوجاً لها. لا يمكن التراجع من التطبيق.",
                          "«\(typedFirst)» is added under «\(who)», and «\(memberName)» is linked as her husband.")
        default:
            return relation == .wife
                ? L10n.t("يُربط «\(memberName)» زوجاً لـ«\(who)» في شجرة النساء، ويكتمل تسجيله. لا يمكن التراجع من التطبيق.",
                         "«\(memberName)» is linked as «\(who)»'s husband.")
                : L10n.t("تُربط «\(memberName)» زوجةً لـ«\(who)» في شجرة النساء، ويكتمل تسجيلها. لا يمكن التراجع من التطبيق.",
                         "«\(memberName)» is linked as «\(who)»'s wife.")
        }
    }

    private func targetName(_ a: S.Action?) -> String {
        switch a {
        case .link(let id)?:
            return matches.first { $0.id == id }?.fullName
                ?? pickerCandidates.first { $0.id == id }?.fullName ?? ""
        case .addUnderFather(let id)?:
            return fathers.first { $0.id == id }?.fullName ?? ""
        default:
            return ""
        }
    }

    private func load() async {
        if let injected { sugg = injected; return }
        do {
            sugg = try await SpouseLinkAdmin.suggestions(requestId)
        } catch {
            if ErrorHelper.isCancellation(error) { return }
            sugg = S.Suggestions()
            errorText = SpouseLinkAdmin.message(error)
        }
    }

    private func prepare(_ action: S.Action) {
        guard canDecide, !busy, injected == nil else { return }
        switch action {
        case .link(let target):
            let free = S.linkableWives(wives(of: target))
            if S.needsWifeChoice(relation, wives: free) { wifeChoice = WifeChoice(manId: target, wives: free) }
            else { pendingPlace = SpouseLinkCandidate(targetId: target) }
        case .addUnderFather(let father): pendingPlace = SpouseLinkCandidate(fatherId: father, firstName: typedFirst)
        default: break
        }
    }

    private func run(_ a: S.Action, firstName: String? = nil) {
        confirm = nil
        guard canDecide, !busy, injected == nil else { return }
        if case .link(let id) = a {
            // الزوج: للرجل زوجة بلا حساب ← اختيار الزوجة أولاً (لا تُنشأ عقدة مكرّرة)
            let free = S.linkableWives(wives(of: id))
            if S.needsWifeChoice(relation, wives: free) {
                DispatchQueue.main.asyncAfter(deadline: .now() + DSMotion.boxHandoff) {
                    wifeChoice = WifeChoice(manId: id, wives: free)
                }
                return
            }
            link(id, wifeNode: nil)
            return
        }
        guard NetworkMonitor.shared.requireOnline() else { return }
        busy = true
        errorText = nil
        Task {
            do {
                switch a {
                case .link:
                    busy = false
                    return
                case .addUnderFather(let f):
                    try await SpouseLinkAdmin.addUnderFather(requestId, fatherId: f, firstName: firstName ?? typedFirst)
                default:
                    busy = false
                    return
                }
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                DSMomentToast.show(T.linked)
                linked = true
            } catch {
                errorText = SpouseLinkAdmin.message(error)
            }
            busy = false
        }
    }

    /// الربط نفسه — `wifeNode`: عقدة الزوجة المختارة، أو `newWifeNode` لـ«زوجة أخرى غير مضافة»، أو nil (بلا زوجات)
    private func link(_ id: UUID, wifeNode: UUID?) {
        guard canDecide, !busy, injected == nil, NetworkMonitor.shared.requireOnline() else { return }
        busy = true
        errorText = nil
        Task {
            do {
                try await SpouseLinkAdmin.link(requestId, target: id, wifeNode: wifeNode)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                DSMomentToast.show(T.linked)
                linked = true
            } catch {
                let pg = error as? PostgrestError
                // السيرفر وجد زوجة لم تصل التطبيق ← قائمته هو
                if pg?.hint == "choose_wife" {
                    let free = S.linkableWives(S.wives(fromErrorDetail: pg?.detail))
                    if !free.isEmpty {
                        busy = false
                        wifeChoice = WifeChoice(manId: id, wives: free)
                        return
                    }
                }
                errorText = SpouseLinkAdmin.message(error)
            }
            busy = false
        }
    }

    private func ask() {
        guard canDecide, !busy, injected == nil else { return }
        busy = true
        errorText = nil
        let note = askNote
        Task {
            do {
                try await SpouseLinkAdmin.askInfo(requestId, note: note)
                DSMomentToast.show(L10n.t(AdminJoinBoxRules.Ar.askSent, "Request for missing details sent"))
            } catch {
                errorText = CompletionAsk.message(error)
            }
            busy = false
        }
    }

    private func reject() {
        guard canDecide, !busy, injected == nil else { return }
        busy = true
        errorText = nil
        let r = reason
        Task {
            do {
                try await SpouseLinkAdmin.reject(requestId, reason: r)
                DSMomentToast.show(L10n.t("تم الرفض", "Rejected"))
                onDone()
            } catch {
                errorText = SpouseLinkAdmin.message(error)
            }
            busy = false
        }
    }
}

#if DEBUG
/// معاينة التصوير (`-uiPreviewSignup admin-spouse[-found]`): الحالتان — الزوجة غير مضافة والوالد موجود، أو مقترحة بزرّ «ربط»
struct OutsideSpouseRequestPreview: View {
    let found: Bool

    var body: some View {
        let details = SpouseLinkRules.Details.parse(
            #"{"kind":"outside_spouse","relation":"wife","spouse_typed_name":"فاطمة أحمد زيد حسن","spouse_name":"فاطمة أحمد زيد حسن المحمدعلي"}"#)
        var s = SpouseLinkRules.Suggestions()
        if found {
            s.matches = [SpouseLinkRules.Match(id: UUID(), fullName: "فاطمة أحمد زيد حسن علي حسين حسن محمدعلي حسن المحمدعلي",
                                               fatherId: UUID(), canLink: true, wifeNodeId: nil)]
        }
        s.fathers = [SpouseLinkRules.Father(id: UUID(), fullName: "أحمد زيد حسن علي حسين حسن محمدعلي حسن المحمدعلي")]
        return ScrollView {
            OutsideSpouseRequestContent(requestId: UUID(), memberName: "محمد حسن حسين الكندري", age: L10n.t("قبل ساعة", "1h ago"),
                                        details: details, canDecide: true, men: [], onDone: {}, injected: s)
                .padding(DS.Spacing.md)
                .dsCard(padding: nil, radius: DS.Hub.tileRadius)
                .padding(DS.Spacing.lg)
        }
        .background(DS.Hub.background.ignoresSafeArea())
        .environment(\.layoutDirection, LanguageManager.shared.layoutDirection)
    }
}
#endif
