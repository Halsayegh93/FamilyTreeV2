import SwiftUI
import Supabase

// MARK: - خطوة الأب في تسجيل البنت «من العائلة» (مواصفة daughter-onboarding النسخة ٣ §٢-١، العيّنات ٠١ و٠١أ و٠١ب و ح١–ح٤)
//
// بعد «التالي» في مربّع البيانات (النقطة ٣ من ٤): auto بالكلمات ٢–٤ من اسمها ← «هل هذا هو الأب؟» / «أيّهما الأب؟» /
// «البحث عن الأب» / «بيانات الأب» — ثم «أرسل الطلب» = `registerNewUser(… father:)` ← شاشة الانتظار (٤ من ٤).
// القواعد والنصوص والحدود في `DaughterJoinRules`؛ النداء `signup_father_lookup` (لم يُنشر بعد على السيرفر — فشله = «تعذّر البحث»
// بإعادة المحاولة، و«الأب غير موجود في الشجرة» متاح دائماً).

/// نداء `signup_father_lookup(p_mode, p_query)` — كل فشل يتحوّل إلى `DaughterJoinRules.Failure` بـ`hint` السيرفر
enum SignupFatherLookup {
    static func run(mode: String, query: String) async -> DaughterJoinRules.Outcome {
        do {
            let r: DaughterJoinRules.LookupResponse = try await SupabaseConfig.client
                .rpc("signup_father_lookup", params: ["p_mode": AnyEncodable(mode), "p_query": AnyEncodable(query)])
                .execute()
                .value
            return .response(r)
        } catch {
            let hint = (error as? PostgrestError)?.hint
            if !ErrorHelper.isCancellation(error) {
                Log.warning("[SignupFather] signup_father_lookup(\(mode)): \(hint ?? error.localizedDescription)")
            }
            return .failed(DaughterJoinRules.failure(hint: hint))
        }
    }
}

/// حالة خطوة الأب — يملكها التدفّق (`SignupOriginFlow`) فتبقى مع «رجوع» إلى البيانات والعودة
struct SignupFatherMemory: Equatable {
    var screen: DaughterJoinRules.Screen = .loading
    /// الشاشات السابقة داخل الخطوة (زرّ الرجوع في الرأس والمربّع)
    var history: [DaughterJoinRules.Screen] = []
    /// الاسم الذي جرى له auto — غيره (أو nil) = auto من جديد
    var autoName: String? = nil
    var searchText = ""
    /// «إعادة المحاولة» تعيد auto (فشل auto) أو البحث (فشل البحث)
    var retryAuto = false
    var picked: UUID? = nil
    var missingName = ""
    var deceased = false

    mutating func push(_ s: DaughterJoinRules.Screen) {
        history.append(screen)
        screen = s
        picked = nil
    }

    /// شاشة للخلف — false = أول الخطوة (الرجوع إلى البيانات)
    mutating func pop() -> Bool {
        guard let last = history.popLast() else { return false }
        screen = last
        picked = nil
        return true
    }
}

struct SignupFatherBox: View {
    typealias J = DaughterJoinRules
    typealias A = DaughterJoinRules.Ar

    @EnvironmentObject var authVM: AuthViewModel
    /// اسمها كما كتبته في مربّع البيانات
    let name: String
    @Binding var memory: SignupFatherMemory
    let onBack: () -> Void
    let onSend: (DaughterJoinRules.FatherChoice) -> Void
    /// «الأب من خارج العائلة» ← «من خارج العائلة» (س٩)
    let onOutsideFather: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var missingSettled = true

    private var families: [String] { Array(FamilyNameCatalog.known) }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            switch memory.screen {
            case .loading: loadingContent
            case .confirmOne(let c): confirmContent(c)
            case .pickMany(let list): pickContent(list)
            case .search(let state): searchContent(state)
            case .missing(let limited): missingContent(limited: limited)
            }
        }
        .animation(reduceMotion ? DSMotion.fade : DSMotion.reveal, value: memory.screen)
        .task(id: name) {
            guard memory.autoName != SignupOriginRules.tidy(name) else { return }
            await runAuto()
        }
        .dsAlert(L10n.t("تعذّر التسجيل", "Registration Failed"),
                 isPresented: Binding(get: { authVM.registrationError != nil },
                                      set: { if !$0 { authVM.registrationError = nil } })) {
            Button(L10n.t("حسناً", "OK")) { authVM.registrationError = nil }
        } message: {
            Text(authVM.registrationError ?? "")
        }
    }

    // MARK: النداءات

    private func runAuto() async {
        let tidyName = SignupOriginRules.tidy(name)
        memory.autoName = tidyName
        memory.history = []
        memory.picked = nil
        // أقل من ثلاث كلمات صالحة بعد حذف العائلة ← البحث فارغاً بلا نداء (السيرفر يقول `short_query` بلا احتساب)
        guard J.autoWords(name: tidyName, families: families) != nil else {
            memory.searchText = ""
            memory.retryAuto = false
            memory.screen = .search(.idle)
            return
        }
        memory.screen = .loading
        let outcome = await SignupFatherLookup.run(mode: "auto", query: tidyName)
        memory.searchText = J.prefillsAfterAuto(outcome) ? J.prefill(name: tidyName, families: families) : ""
        let next = J.afterAuto(outcome)
        memory.retryAuto = next == .search(.error)
        memory.screen = next
    }

    private func runSearch() {
        let q = memory.searchText
        guard J.canSearch(q, families: families) else {
            memory.screen = .search(.needsFull)
            return
        }
        memory.retryAuto = false
        memory.picked = nil
        memory.screen = .search(.loading)
        Task {
            let next = J.afterSearch(await SignupFatherLookup.run(mode: "search", query: SignupOriginRules.tidy(q)))
            if case .missing = next {
                openMissing(next)
            } else {
                memory.screen = next
                // نتيجة واحدة مختارة (العيّنة ٠١أ) — الاثنتان فأكثر بلا اختيار مسبق
                if case .search(.results(let r)) = next, r.count == 1 { memory.picked = r[0].id }
            }
        }
    }

    /// «بيانات الأب» — الاسم يبدأ بما كُتب في البحث (أو الكلمات ٢–٤) ويُعدَّل كما هو
    private func openMissing(_ screen: DaughterJoinRules.Screen = .missing(limited: false)) {
        if SignupOriginRules.tidy(memory.missingName).isEmpty {
            memory.missingName = memory.searchText.isEmpty ? J.prefill(name: name, families: families) : memory.searchText
        }
        memory.push(screen)
    }

    private func toSearch() {
        if memory.searchText.isEmpty { memory.searchText = J.prefill(name: name, families: families) }
        memory.push(.search(.idle))
    }

    private func back() {
        if !memory.pop() { onBack() }
    }

    // MARK: ٠) auto يعمل

    @ViewBuilder
    private var loadingContent: some View {
        SignupBoxTitle(icon: "magnifyingglass", title: L10n.t(A.searchTitle, "Find your father"))
        searchingLine
        SignupFatherSkeleton()
        SignupFatherSkeleton()
    }

    private var searchingLine: some View {
        HStack(spacing: DS.Spacing.sm) {
            ProgressView().scaleEffect(DS.Spinner.chipScale)
            Text(L10n.t(A.searching, "Searching…"))
        }
        .dsFont(.footnote)
        .foregroundColor(DS.Color.textTertiary)
        .accessibilityElement(children: .combine)
    }

    // MARK: ١) «هل هذا هو الأب؟» (٠١)

    @ViewBuilder
    private func confirmContent(_ c: DaughterJoinRules.Candidate) -> some View {
        SignupBoxTitle(icon: "person.fill", title: L10n.t(A.confirmTitle, "Is this your father?"))
        registeredLine(tail: nil)
        SignupFatherCard(name: c.fullName)
        VStack(spacing: DS.Spacing.sm) {
            DSButton(L10n.t(A.yesSend, "Yes, send the request"), icon: "paperplane", size: .large, isLoading: authVM.isLoading) {
                onSend(J.chosen(c, pick: .auto))
            }
            DSButton(L10n.t(A.searchMyself, "No, I'll search myself"), icon: "magnifyingglass", role: .cancel) { toSearch() }
        }
        SignupFatherLink(L10n.t(A.notInTree, "My father isn't in the tree")) { openMissing() }
        SignupFatherShield()
    }

    /// «من اسمك المسجّل: فاطمة **اياد عبدالحميد حسن**» (+ « — اسمان مطابقان.»)
    private func registeredLine(tail: String?) -> some View {
        let line = J.registeredLine(name: name, families: families)
        return (Text(L10n.t(A.fromRegistered, "From your registered name: ")) + Text(verbatim: line.first + " ")
                + Text(verbatim: line.rest).fontWeight(.medium).foregroundColor(DS.Color.textPrimary)
                + Text(verbatim: tail ?? ""))
            .dsFont(.footnote)
            .foregroundColor(DS.Color.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: ٢) «أيّهما الأب؟» (ح١) — بلا اختيار مسبق

    @ViewBuilder
    private func pickContent(_ list: [DaughterJoinRules.Candidate]) -> some View {
        SignupBoxTitle(icon: "person.fill", title: J.manyTitle(list.count))
        registeredLine(tail: J.manyTail(list.count))
        options(list)
        let chosen = list.first { $0.id == memory.picked }
        if let chosen {
            DSButton(L10n.t(A.send, "Send the request"), icon: "paperplane", size: .large, isLoading: authVM.isLoading) {
                onSend(J.chosen(chosen, pick: .auto))
            }
        } else {
            DSButton(L10n.t(A.pickFirst, "Pick your father first"), size: .large) {}
                .disabled(true)
        }
        SignupFatherLink(J.notAmong(list.count)) { toSearch() }
        SignupFatherShield()
    }

    private func options(_ list: [DaughterJoinRules.Candidate]) -> some View {
        VStack(spacing: DS.Spacing.sm) {
            ForEach(list) { c in
                SignupFatherOption(name: c.fullName, selected: memory.picked == c.id) {
                    memory.picked = memory.picked == c.id ? nil : c.id
                }
            }
        }
    }

    // MARK: ٣) «البحث عن الأب» (٠١أ، ح٢–ح٤)

    @ViewBuilder
    private func searchContent(_ state: DaughterJoinRules.SearchState) -> some View {
        SignupBoxTitle(icon: "magnifyingglass", title: L10n.t(A.searchTitle, "Find your father"))
        if [.idle, .needsFull].contains(state) || state.isResults {
            Text(L10n.t(A.searchSub, "Type your father's full name, then pick him."))
                .dsFont(.footnote).foregroundColor(DS.Color.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            DSSearchField(text: $memory.searchText, placeholder: L10n.t(A.missingLabel, "Father's full name"), style: .signup)
                .onSubmit(runSearch)
                .disabled(state == .loading)
            // «يُكتب الاسم الكامل · عدد محاولات البحث محدود» — كهرماني حين ينقص الاسم (بلا نداء)
            Label {
                Text(L10n.t(A.limitLine, "Write the full name · searches are limited")).fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: state == .needsFull ? "exclamationmark.circle" : "info.circle").dsGlyph(DS.Glyph.sm)
            }
            .dsFont(.footnote)
            .foregroundColor(state == .needsFull ? DS.Color.warning : DS.Color.textTertiary)
        }
        switch state {
        case .idle, .needsFull:
            SignupFatherLink(L10n.t(A.notInTree, "My father isn't in the tree")) { openMissing() }
            backAndSend(nil)
        case .loading:
            searchingLine
            SignupFatherSkeleton()
            SignupFatherSkeleton()
            backAndSend(nil, busy: true)
        case .results(let list):
            Text(J.resultsCaption(list.count))
                .dsFont(.footnote).foregroundColor(DS.Color.textTertiary)
                .monospacedDigit()
            options(list)
            SignupFatherLink(L10n.t(A.notInTree, "My father isn't in the tree")) { openMissing() }
            backAndSend(list.first { $0.id == memory.picked })
            SignupFatherShield()
        case .empty:
            SignupFatherEmpty(icon: "magnifyingglass", title: L10n.t(A.noResults, "No results for this name"),
                              message: L10n.t(A.noResultsBody, "Check the full name, or send your father's name to the admins."))
            missingAndBack
        case .tooMany:
            SignupFatherEmpty(icon: "list.bullet", title: L10n.t(A.tooMany, "Too many results — write the full name."), message: nil)
            missingAndBack
        case .error:
            SignupFatherEmpty(icon: "exclamationmark.circle", title: L10n.t(A.searchFailed, "Couldn't search"),
                              message: L10n.t(A.searchFailedBody, "Check your connection, then try again."), error: true)
            VStack(spacing: DS.Spacing.sm) {
                DSButton(L10n.t(A.retry, "Try again"), size: .large) {
                    if memory.retryAuto { Task { await runAuto() } } else { runSearch() }
                }
                DSButton(L10n.t(A.back, "Back"), role: .cancel) { back() }
            }
        }
    }

    private var missingAndBack: some View {
        VStack(spacing: DS.Spacing.sm) {
            DSButton(L10n.t(A.notInTree, "My father isn't in the tree"), size: .large) { openMissing() }
            DSButton(L10n.t(A.back, "Back"), role: .cancel) { back() }
        }
    }

    /// «رجوع» بعرض نصّه و«أرسل الطلب» يأخذ الباقي — معطّل حتى يُختار أب
    private func backAndSend(_ chosen: DaughterJoinRules.Candidate?, busy: Bool = false) -> some View {
        HStack(spacing: DS.Spacing.sm) {
            DSButton(L10n.t(A.back, "Back"), role: .cancel, size: .large, fullWidth: false) { back() }
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(2)
            DSButton(L10n.t(A.send, "Send the request"), icon: "paperplane", size: .large, isLoading: authVM.isLoading) {
                if let chosen { onSend(J.chosen(chosen, pick: .search)) }
            }
            .disabled(chosen == nil || busy)
            .layoutPriority(1)
        }
    }

    // MARK: ٤) «بيانات الأب» (٠١ب) — الأب غير موجود في الشجرة

    @ViewBuilder
    private func missingContent(limited: Bool) -> some View {
        SignupBoxTitle(icon: "person.fill", title: L10n.t(A.missingTitle, "Father's details"))
        if limited {
            DSNoteCard(L10n.t(A.rateLimited, "You've reached the search limit. Send your father's name to the admins, or try later."),
                       icon: "exclamationmark.triangle.fill", tint: DS.Color.warning)
        }
        Text(L10n.t(A.missingSub, "Father not in the tree? The admins add him, then link you to him."))
            .dsFont(.footnote).foregroundColor(DS.Color.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            DSComposerField(icon: "person.fill", label: L10n.t(A.missingLabel, "Father's full name"),
                            placeholder: L10n.t(SignupText.fatherPlaceholder, "Father's three-part name"),
                            text: $memory.missingName, limit: J.missingNameMaxLength, required: true)
            if missingSettled, let e = J.missingNameError(memory.missingName) {
                Label { Text(e).fixedSize(horizontal: false, vertical: true) } icon: {
                    Image(systemName: "exclamationmark.circle.fill").dsGlyph(DS.Glyph.sm)
                }
                .dsFont(.footnote)
                .foregroundColor(DS.Color.error)
                .transition(.dsReveal(reduceMotion: reduceMotion))
            }
            Text(L10n.t(A.missingHint, "Written as typed — nothing is added to it."))
                .dsFont(.footnote).foregroundColor(DS.Color.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        Toggle(isOn: $memory.deceased) {
            Text(L10n.t(A.fatherDeceased, "Father is deceased")).dsFont(.rowTitle).foregroundColor(DS.Color.textPrimary)
        }
        .tint(DS.Color.toggleOn)
        .frame(minHeight: DS.Icon.tapTarget)
        HStack(spacing: DS.Spacing.sm) {
            DSButton(L10n.t(A.back, "Back"), role: .cancel, size: .large, fullWidth: false) { back() }
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(2)
            DSButton(L10n.t(A.send, "Send the request"), icon: "paperplane", size: .large, isLoading: authVM.isLoading) {
                guard J.missingNameValid(memory.missingName) else { return }
                onSend(J.missing(name: memory.missingName, deceased: memory.deceased))
            }
            .disabled(!J.missingNameValid(memory.missingName) || authVM.isLoading)
            .layoutPriority(1)
        }
        SignupFatherOrLine()
        VStack(spacing: DS.Spacing.xs) {
            DSButton(L10n.t(A.outsideFather, "Father is from outside the family"), icon: "link", role: .cancel) { onOutsideFather() }
            Text(L10n.t(A.outsideHint, "You'll continue as «mother from the family» (daughter's daughter)."))
                .dsFont(.footnote).foregroundColor(DS.Color.textTertiary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .fixedSize(horizontal: false, vertical: true)
        }
        SignupFatherShield()
            .onChange(of: memory.missingName) { _ in settleMissing() }
    }

    /// الخطأ تحت الحقل بعد توقّف الكتابة (لا مع كل حرف) — نفس مهلة مربّع البيانات
    private func settleMissing() {
        let snapshot = memory.missingName
        missingSettled = false
        DispatchQueue.main.asyncAfter(deadline: .now() + DSMotionRules.Timing.settle) {
            guard memory.missingName == snapshot else { return }
            withAnimation(reduceMotion ? DSMotion.fade : DSMotion.reveal) { missingSettled = true }
        }
    }
}

private extension DaughterJoinRules.SearchState {
    var isResults: Bool { if case .results = self { return true } else { return false } }
}

// MARK: - القطع

/// بطاقة الأب المقترح (٠١): الحرف الأول في قرص رمادي + الاسم الكامل، على كريمي خفيف بإطار
struct SignupFatherCard: View {
    let name: String

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous)
        HStack(spacing: DS.Spacing.md) {
            SignupLetterAvatar(name: name, size: DS.Icon.tapTarget)
            Text(verbatim: name)
                .dsFont(.body)
                .foregroundColor(DS.Color.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(DS.Spacing.md)
        .background(shape.fill(DS.Color.accentLight.opacity(DS.Opacity.tintFillFaint)))
        .overlay(shape.strokeBorder(DS.Color.cardBorder, lineWidth: DS.Border.width))
        .accessibilityElement(children: .combine)
    }
}

/// خيار أب (ح١، ٠١أ): الحرف الأول + الاسم الكامل + دائرة الاختيار — المختار كريمي بإطار ذهبي و✓
struct SignupFatherOption: View {
    let name: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous)
        Button(action: action) {
            HStack(spacing: DS.Spacing.md) {
                SignupLetterAvatar(name: name, size: DS.Icon.avatar)
                Text(verbatim: name)
                    .dsFont(.body)
                    .foregroundColor(DS.Color.textPrimary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .dsGlyph(DS.Glyph.xl, weight: .regular)
                    .foregroundColor(selected ? DS.Color.accentLight : DS.Color.textTertiary)
                    .background(Circle().fill(DS.Color.surface))
                    .accessibilityHidden(true)
            }
            .padding(DS.Spacing.md)
            .background(shape.fill(selected ? DS.Color.cardBackgroundSoft : DS.Color.surface))
            .overlay(shape.strokeBorder(selected ? DS.Color.accentLight : DS.Color.cardBorder,
                                        lineWidth: selected ? DS.Border.width * 2 : DS.Border.width))
            .animation(DSMotion.tap, value: selected)
            .contentShape(shape)
        }
        .buttonStyle(AdminTilePressStyle())
        .accessibilityLabel(name)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

/// الحرف الأول في قرص رمادي (لا صور في التسجيل)
struct SignupLetterAvatar: View {
    let name: String
    let size: CGFloat

    var body: some View {
        Text(verbatim: String(name.trimmingCharacters(in: .whitespaces).prefix(1)))
            .dsFont(.headline)
            .foregroundColor(DS.Color.textSecondary)
            .frame(width: size, height: size)
            .background(Circle().fill(DS.Color.textTertiary.opacity(DS.Opacity.tintFill)))
            .accessibilityHidden(true)
    }
}

/// رابط نصّي بلون المعلومة («الأب غير موجود في الشجرة»، «الأب ليس منهما») — لمس ٤٤
struct SignupFatherLink: View {
    let title: String
    let action: () -> Void
    init(_ title: String, action: @escaping () -> Void) { self.title = title; self.action = action }

    var body: some View {
        Button(action: action) {
            Text(title)
                .dsFont(.body)
                .foregroundColor(DS.Color.info)
                .frame(maxWidth: .infinity, minHeight: DS.Icon.tapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(DSPressStyle())
    }
}

/// «تؤكّد الإدارة الربط» بدرع صغير في الوسط
struct SignupFatherShield: View {
    var body: some View {
        Label {
            Text(L10n.t(DaughterJoinRules.Ar.adminConfirms, "The admins confirm the link"))
        } icon: {
            Image(systemName: "checkmark.shield").dsGlyph(DS.Glyph.sm)
        }
        .dsFont(.footnote)
        .foregroundColor(DS.Color.textTertiary)
        .frame(maxWidth: .infinity)
    }
}

/// «أو» بين خطّين
struct SignupFatherOrLine: View {
    var body: some View {
        HStack(spacing: DS.Spacing.sm) {
            Rectangle().fill(DS.Color.cardBorder).frame(height: DS.Border.width)
            Text(L10n.t(DaughterJoinRules.Ar.or, "or")).dsFont(.footnote).foregroundColor(DS.Color.textTertiary)
            Rectangle().fill(DS.Color.cardBorder).frame(height: DS.Border.width)
        }
        .accessibilityHidden(true)
    }
}

/// «لا توجد نتائج» / «تعذّر البحث» / «النتائج كثيرة»: قرص برمز + عنوان + سطر
struct SignupFatherEmpty: View {
    let icon: String
    let title: String
    let message: String?
    var error: Bool = false

    var body: some View {
        VStack(spacing: DS.Spacing.xs) {
            Image(systemName: icon)
                .dsGlyph(DS.Glyph.xxl, weight: .regular)
                .foregroundColor(error ? DS.Color.error : DS.Color.textTertiary)
                .frame(width: DS.Icon.state, height: DS.Icon.state)
                .background(Circle().fill((error ? DS.Color.error : DS.Color.textTertiary).opacity(DS.Opacity.tintFill)))
                .padding(.bottom, DS.Spacing.xs)
                .accessibilityHidden(true)
            Text(title).dsFont(.headline).foregroundColor(DS.Color.textPrimary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let message {
                Text(message).dsFont(.footnote).foregroundColor(DS.Color.textTertiary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, DS.Spacing.sm)
        .accessibilityElement(children: .combine)
    }
}

/// صفّ هيكلي أثناء البحث (ح٣)
struct SignupFatherSkeleton: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous)
        let bar = DS.Color.textTertiary.opacity(DS.Opacity.tintFill)
        HStack(spacing: DS.Spacing.md) {
            Circle().fill(bar).frame(width: DS.Icon.avatar, height: DS.Icon.avatar)
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                Capsule().fill(bar).frame(height: DS.Spacing.md)
                Capsule().fill(bar).frame(height: DS.Spacing.md).padding(.trailing, DS.Spacing.xxxl)
            }
        }
        .padding(DS.Spacing.md)
        .overlay(shape.strokeBorder(DS.Color.cardBorder, lineWidth: DS.Border.width))
        .accessibilityHidden(true)
    }
}
