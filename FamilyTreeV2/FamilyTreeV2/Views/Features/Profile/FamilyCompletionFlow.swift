import SwiftUI

// MARK: - «استكمال التسجيل» للبنت بعد القبول (مواصفة daughter-onboarding النسخة ٣ §٢-١، العيّنات j10 · ٠٣–٠٧)
//
// صدفة التسجيل نفسها (`SignupBoxShell`، «عائلة المحمدعلي / استكمال التسجيل») برأس فيه «رجوع» وحده (س٨)، والمربّع:
// البداية ← الأم ← الزواج ← الأبناء ← المراجعة ← «وصل طلبك». «التالي» يحفظ المسودة على السيرفر ثم ينتقل، و«أكمل لاحقاً» يحفظ
// ويغلق، وفشل الحفظ سطر «لم تُحفظ المسودة» ويبقى ما كُتب. «تعديل» في المراجعة يرجع للخطوة ثم إلى المراجعة.
// القواعد والنصوص: `DaughterFamilyRules`، والمتجر: `DaughterFamilyStore`.

struct FamilyCompletionFlow: View {
    typealias R = DaughterFamilyRules
    private typealias A = DaughterFamilyRules.Ar

    @ObservedObject private var store = DaughterFamilyStore.shared
    @State private var draft = R.Draft()
    @State private var step: R.Step = .intro
    /// «وصل طلبك» بعد الإرسال
    @State private var sent = false
    /// فُتحت الخطوة من «تعديل» في المراجعة
    @State private var returnToReview = false
    @State private var saving = false
    /// آخر حفظ انقطع — سطر «لم تُحفظ المسودة — تحقّقي من الاتصال» في أعلى المربّع
    @State private var saveFailed = false
    /// رفض السيرفر للحفظ أو الإرسال — نصّه الرسمي فوق الأزرار
    @State private var saveError: String?
    @State private var submitError: String?
    /// سؤال «هل هي …؟» مفتوح في خطوة الأم — «التالي» ينتظر الجواب
    @State private var motherAsking = false
    @State private var loaded = false
    @State private var forward = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// المعاينة تفتح قائمة «إظهار الزوج» (٠٤ج)
    @State private var previewDropdown = false

    #if DEBUG
    /// معاينة التصوير: الخطوة والمسودة جاهزتان
    init(previewStep: R.Step? = nil, sent: Bool = false, draft: R.Draft? = nil, dropdownOpen: Bool = false,
         saveFailed: Bool = false) {
        if let previewStep { _step = State(initialValue: previewStep); _loaded = State(initialValue: true) }
        if let draft { _draft = State(initialValue: draft) }
        _sent = State(initialValue: sent)
        _previewDropdown = State(initialValue: dropdownOpen)
        _saveFailed = State(initialValue: saveFailed)
    }
    #else
    init() {}
    #endif

    private var state: R.State? { store.state }
    private var steps: [R.Step] {
        guard let s = state else { return R.fullSteps }
        return R.steps(server: s.serverSteps, marital: draft.marital, registeredHusband: s.hasRegisteredHusband)
    }
    private var today: String { DateHelper.format(Date()) }

    var body: some View {
        let transition = AnyTransition.dsStep(forward: forward, rtl: LanguageManager.shared.layoutDirection == .rightToLeft,
                                              reduceMotion: reduceMotion)
        SignupBoxShell(subtitle: L10n.t(A.shellSubtitle, "Complete registration"), step: nil,
                       onSignOut: nil, onBack: headerBack, lift: DSBox.signupBoxLift) {
            ZStack(alignment: .top) {
                content
                    .id(sent ? "sent" : step.rawValue)
                    .transition(transition)
            }
        }
        .onAppear {
            load()
            // اختفت الحالة (أُطفئت الميزة أو اكتملت) قبل الفتح — لا مؤشر تحميل بلا نهاية
            if state == nil { close() }
        }
        .onChange(of: state == nil) { gone in if gone { close() } }
    }

    @ViewBuilder
    private var content: some View {
        if let s = state {
            if sent {
                AnyView(FamilySentBox(onEdit: { sent = false; go(to: .review, forward: false) }, onDone: close))
            } else {
                switch step {
                case .intro:
                    AnyView(FamilyIntroBox(state: s, steps: steps, onStart: start, onLater: close))
                case .mother, .marriage, .children, .review:
                    AnyView(stepBox(s))
                }
            }
        } else {
            // لحظة الإغلاق فقط (الحالة اختفت) — `onChange` يغلق الصدفة
            Color.clear.frame(height: DS.Icon.tapTarget)
        }
    }

    @ViewBuilder
    private func stepBox(_ s: R.State) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            FamilyDraftTopRow(saved: s.updatedAt != nil || s.started, failed: saveFailed, onLater: later)
            FamilyStepsBar(steps: steps, current: step)
            switch step {
            case .mother:
                AnyView(FamilyMotherStep(state: s, draft: $draft, asking: $motherAsking))
            case .marriage:
                AnyView(FamilyMarriageStep(state: s, draft: $draft, dropdownOpen: previewDropdown))
            case .children:
                AnyView(FamilyChildrenStep(state: s, draft: $draft))
            case .review, .intro:
                AnyView(FamilyReviewStep(state: s, draft: draft, error: submitError, onEdit: edit))
            }
            if let saveError {
                DSNoteCard(saveError, icon: "exclamationmark.triangle.fill", tint: DS.Color.error)
            }
            if step == .review {
                FamilyNavButtons(title: L10n.t(A.sendToAdmin, "Send to the admins"), icon: "paperplane", enabled: true,
                                 busy: saving, onBack: back, onNext: send)
            } else {
                FamilyNavButtons(enabled: canNext, busy: saving, onBack: back, onNext: next)
            }
        }
    }

    private var canNext: Bool {
        guard let s = state else { return false }
        return R.canNext(step, draft: draft, registeredMother: s.hasRegisteredMother, registeredHusband: s.hasRegisteredHusband,
                         motherAsking: motherAsking, today: today)
    }

    // MARK: التنقّل

    private func load() {
        guard !loaded, let s = state else { return }
        loaded = true
        draft = R.withRegisteredHusband(s.draft, s.registered.husband)
        step = store.openAt ?? .intro
    }

    private func go(to s: R.Step, forward f: Bool) {
        forward = f
        DispatchQueue.main.async {
            withAnimation(reduceMotion ? DSMotion.fade : DSMotion.stepIn) { step = s }
        }
    }

    private func headerBack() {
        if sent { close(); return }
        if step == .intro { close() } else { back() }
    }

    private func back() {
        saveFailed = false
        saveError = nil
        submitError = nil
        if returnToReview && step != .review {
            returnToReview = false
            go(to: .review, forward: false)
        } else if let p = R.previous(before: step, in: steps) {
            go(to: p, forward: false)
        } else {
            go(to: .intro, forward: false)
        }
    }

    private func start() {
        go(to: steps.first ?? .mother, forward: true)
    }

    private func next() {
        guard canNext, !saving else { return }
        let target: R.Step = {
            if returnToReview {
                // بعد «متزوجة» يلزم «الأبناء» إن ظهرت، وإلا المراجعة
                if step == .marriage, steps.contains(.children) { return .children }
                return .review
            }
            return R.next(after: step, in: steps) ?? .review
        }()
        if target == .review { returnToReview = false }
        saving = true
        Task {
            let ok = apply(await store.save(draft, step: target))
            saving = false
            if ok {
                draft = R.cleaned(draft)
                go(to: target, forward: true)
            }
        }
    }

    /// نتيجة الحفظ على المربّع: الانقطاع سطر أعلى المربّع، ورفض السيرفر نصّه فوق الأزرار — وما كُتب يبقى
    private func apply(_ outcome: DaughterFamilyStore.SaveOutcome) -> Bool {
        switch outcome {
        case .saved:
            saveFailed = false
            saveError = nil
            return true
        case .offline:
            saveFailed = true
            saveError = nil
        case .rejected(let message):
            saveFailed = false
            saveError = message
        }
        return false
    }

    private func edit(_ s: R.Step) {
        returnToReview = true
        submitError = nil
        go(to: s, forward: false)
    }

    /// «أكمل لاحقاً»: يحفظ ويغلق — الفشل يبقي المربّع بسطره
    private func later() {
        guard !saving else { return }
        saving = true
        Task {
            let ok = apply(await store.save(draft, step: step))
            saving = false
            if ok { close() }
        }
    }

    private func send() {
        guard !saving else { return }
        submitError = nil
        saving = true
        Task {
            // آخر ما كُتب يُحفظ قبل الإرسال
            guard apply(await store.save(draft, step: .review)) else { saving = false; return }
            let outcome = await store.submit()
            saving = false
            switch outcome {
            case .sent:
                withAnimation(reduceMotion ? DSMotion.fade : DSMotion.stepIn) { sent = true }
            case .completed:
                // كل ما كتبته مسجّل في الشجرة: لا طلب — رسالة نجاح قصيرة ويُغلق، ويعود «الأسرة»
                DSMomentToast.show(L10n.t(A.familyComplete, "Family details complete"), moment: .success, section: nil)
                close()
            case .offline: break
            case .failed(let message): submitError = message
            }
        }
    }

    private func close() { store.close() }
}

// MARK: - البداية (j10)

struct FamilyIntroBox: View {
    let state: DaughterFamilyRules.State
    let steps: [DaughterFamilyRules.Step]
    let onStart: () -> Void
    let onLater: () -> Void
    private typealias A = DaughterFamilyRules.Ar

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            SignupBoxTitle(icon: "checkmark", title: L10n.t(A.introTitle, "Your request was accepted"), tint: DS.Color.successFill)
            Text(DaughterFamilyRules.isShort(steps) ? L10n.t(A.introSubShort, "Your family details remain — two short steps.")
                                                    : L10n.t(A.introSub, "Your family details remain — four short steps."))
                .dsFont(.footnote).foregroundColor(DS.Color.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
            if let f = state.father {
                fatherLine(f.short ?? DaughterFamilyRules.short(f.fullName))
            }
            stepsCard
            FamilyInfoLine(text: L10n.t(A.draftNote, "Answers are saved as a draft — finish any time."),
                           icon: "checkmark.circle", tint: DS.Color.textTertiary, iconTint: DS.Color.success)
            VStack(spacing: DS.Spacing.sm) {
                Button(action: onStart) {
                    HStack(spacing: DSBox.buttonSpacing) {
                        Text(L10n.t(A.start, "Start"))
                        Image(systemName: L10n.isArabic ? "chevron.left" : "chevron.right").dsGlyph(DS.Glyph.md, weight: .semibold)
                    }
                }
                .buttonStyle(DSBoxButtonStyle(size: .large))
                DSButton(L10n.t(A.later, "Finish later"), icon: "clock", role: .cancel, action: onLater)
            }
        }
    }

    /// «الأب: **اياد عبدالحميد حسن** — مربوط» على أخضر خفيف
    private func fatherLine(_ short: String) -> some View {
        HStack(spacing: DS.Spacing.sm) {
            Image(systemName: "link").dsGlyph(DS.Glyph.md, weight: .semibold).accessibilityHidden(true)
            (Text(L10n.t(A.fatherLinkedPrefix, "Father: ")) + Text(verbatim: short).fontWeight(.semibold)
             + Text(L10n.t(A.linkedSuffix, " — linked")))
                .dsFont(.callout)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .foregroundColor(DS.Color.success)
        .padding(.horizontal, DS.Spacing.md)
        .frame(minHeight: DS.Icon.tapTarget)
        .background(RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous).fill(DS.Color.success.opacity(DS.Opacity.tintFillSoft)))
    }

    private var stepsCard: some View {
        let shape = RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous)
        return VStack(spacing: 0) {
            ForEach(Array(steps.enumerated()), id: \.offset) { i, s in
                if i > 0 { Rectangle().fill(DS.Color.cardBorder).frame(height: DS.Border.width).padding(.horizontal, DS.Spacing.md) }
                row(i + 1, s)
            }
        }
        .background(shape.fill(DS.Color.surface))
        .overlay(shape.strokeBorder(DS.Color.cardBorder, lineWidth: DS.Border.width))
    }

    private func row(_ n: Int, _ s: DaughterFamilyRules.Step) -> some View {
        let (title, sub, glyph, tint): (String, String, SignupGlyph, Color) = {
            switch s {
            case .mother: return (L10n.t(A.introMother, "Mother"), L10n.t(A.introMotherSub, "From your father's wives in the tree"),
                                  .symbol("person.fill"), DS.Color.femaleFill)
            case .marriage: return (L10n.t(A.introMarriage, "Marriage"), L10n.t(A.introMarriageSub, "Married or not married"),
                                    .rings, DS.Color.saduFill)
            case .children: return (L10n.t(A.introChildren, "Children"), L10n.t(A.introChildrenSub, "From the tree, or add new"),
                                    .symbol("person.2.fill"), DS.Color.palmFill)
            case .review, .intro: return (L10n.t(A.introReview, "Review and send"),
                                          L10n.t(A.introReviewSub, "Nothing reaches the admins before it"),
                                          .symbol("doc.fill"), DS.Color.primaryFill)
            }
        }()
        return HStack(spacing: DS.Spacing.md) {
            glyph.view(size: glyph == .rings ? DS.Glyph.sm : DS.Glyph.md)
                .foregroundColor(DS.Color.textOnPrimary)
                .frame(width: DS.Icon.avatar, height: DS.Icon.avatar)
                .background(Circle().fill(tint))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text(verbatim: FamilyNumerals.text(n) + " " + title).dsFont(.rowTitle).foregroundColor(DS.Color.textPrimary)
                Text(sub).dsFont(.footnote).foregroundColor(DS.Color.textTertiary)
            }
            Spacer(minLength: 0)
        }
        .padding(DS.Spacing.md)
        .accessibilityElement(children: .combine)
    }
}

/// «١ الأم» — أرقام عربية في العربية (العيّنة j10)
enum FamilyNumerals {
    static func text(_ n: Int) -> String {
        guard L10n.isArabic else { return "\(n)" }
        let digits = Array("٠١٢٣٤٥٦٧٨٩")
        return String(String(n).compactMap { $0.wholeNumberValue.map { digits[$0] } })
    }
}

// MARK: - «وصل طلبك» (٠٧)

struct FamilySentBox: View {
    let onEdit: () -> Void
    let onDone: () -> Void
    private typealias A = DaughterFamilyRules.Ar

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            HStack(spacing: DS.Spacing.sm) {
                SignupBoxTitle(icon: "checkmark", title: L10n.t(A.sentTitle, "Request received"), tint: DS.Color.successFill)
                DSStatusChip(text: L10n.t(A.underReview, "Under review"), tint: DS.Color.warning)
            }
            Text(L10n.t(A.sentSub, "Your family details reached the admins."))
                .dsFont(.footnote).foregroundColor(DS.Color.textTertiary)
            HStack(spacing: DS.Spacing.sm) {
                Capsule().fill(DS.Color.accentLight).frame(width: DS.Spacing.xs, height: DS.Spacing.lg)
                Text(L10n.t(A.whatNext, "What happens next?")).dsFont(.rowTitle).foregroundColor(DS.Color.textPrimary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                line(1, L10n.t(A.next1, "The admins decide on each name."))
                line(2, L10n.t(A.next2, "Your husband beside you in the women's tree; the children under their father."))
                lineView(3, Text(L10n.t(A.next3Lead, "You'll be notified, and the family shows in "))
                            + Text(L10n.t(A.next3Path, "«Profile → My family»")).fontWeight(.semibold).foregroundColor(DS.Color.accent)
                            + Text(verbatim: "."))
            }
            HStack(spacing: DS.Spacing.sm) {
                DSButton(L10n.t(A.editData, "Edit details"), icon: "pencil", role: .cancel, size: .large, action: onEdit)
                DSButton(L10n.t(A.goToApp, "Go to the app"), size: .large, action: onDone)
            }
            Text(L10n.t(A.editWhilePending, "«Edit details» is available while the request is under review."))
                .dsFont(.caption).foregroundColor(DS.Color.textTertiary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func line(_ n: Int, _ text: String) -> some View { lineView(n, Text(text)) }

    private func lineView(_ n: Int, _ text: Text) -> some View {
        HStack(alignment: .top, spacing: DS.Spacing.smd) {
            Text(verbatim: "\(n)")
                .dsFont(.caption).monospacedDigit()
                .foregroundColor(DS.Color.accent)
                .frame(width: DS.Icon.section, height: DS.Icon.section)
                .background(Circle().fill(DS.Color.cardBackgroundSoft))
                .accessibilityHidden(true)
            text.dsFont(.callout).foregroundColor(DS.Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
