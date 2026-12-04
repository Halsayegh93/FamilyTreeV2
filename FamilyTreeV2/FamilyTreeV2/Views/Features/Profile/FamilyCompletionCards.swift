import SwiftUI

// MARK: - بطاقتا «أكمل بيانات أسرتك» (العيّنات j16 · ٠٨ · ٠٨ب، قرارات المالك س٥ س٦ س١٤)
//
// الرئيسية: أعلى الصفحة تحت التحية حتى الإرسال — «لاحقاً» تخفيها حتى الفتح التالي، و«أكمل الآن» تفتح الاستكمال.
// الملف: مكان قسم «الأسرة» تحت «البيانات الشخصية» حتى القرار — المسودة بخطواتها، ثم «قيد المراجعة» + «تعديل البيانات»،
// أو «طلبت الإدارة مراجعة…» / «لم تُعتمد البيانات…» بالسبب. بعد القرار يعود قسم «الأسرة» العادي (`my_daughter_family` = null).

struct FamilyCompletionHomeCard: View {
    @ObservedObject private var store = DaughterFamilyStore.shared
    private typealias R = DaughterFamilyRules
    private typealias A = DaughterFamilyRules.Ar

    var body: some View {
        if store.showsHomeCard, let s = store.state, let card = R.card(s) {
            content(s, card)
                .transition(.opacity)
        }
    }

    private func content(_ s: R.State, _ card: R.Card) -> some View {
        let shape = RoundedRectangle(cornerRadius: DS.Radius.xl, style: .continuous)
        let p = R.progress(saved: s.step, steps: s.steps)
        return VStack(alignment: .leading, spacing: DS.Spacing.smd) {
            HStack(spacing: DS.Spacing.md) {
                FamilyCardIcon()
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(L10n.t(A.homeTitle, "Complete your family details")).dsFont(.headline).foregroundColor(DS.Color.textPrimary)
                    // سطر واحد نظيف: «توقّفتِ عند «الأبناء» · مسودة محفوظة» إن اتّسع، وإلا «توقّفتِ عند «الأبناء»» وحده —
                    // لا التفاف يترك «·» في آخر السطر
                    ViewThatFits(in: .horizontal) {
                        ForEach(sublines(s, card), id: \.self) { line in
                            Text(line).lineLimit(1)
                        }
                    }
                    .dsFont(.footnote).foregroundColor(DS.Color.textSecondary)
                }
                Spacer(minLength: DS.Spacing.xs)
                FamilyCountChip(text: R.countText(p))
            }
            FamilyStepsBar(steps: s.steps, current: p.at, labels: false, done: p.done)
            HStack(spacing: DS.Spacing.sm) {
                DSButton(L10n.t(A.laterShort, "Later"), role: .cancel, fullWidth: false) {
                    withAnimation(DSMotion.fade) { store.hideHomeCard() }
                }
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(2)
                Button { store.open() } label: {
                    HStack(spacing: DSBox.buttonSpacing) {
                        Text(L10n.t(A.completeNow, "Complete now"))
                        Image(systemName: L10n.isArabic ? "chevron.left" : "chevron.right").dsGlyph(DS.Glyph.md, weight: .semibold)
                    }
                }
                .buttonStyle(DSBoxButtonStyle())
                .layoutPriority(1)
            }
        }
        .padding(DS.Spacing.md)
        .background(shape.fill(DS.Color.cardBackgroundSoft.opacity(DS.Opacity.selectedStroke)))
        .overlay(shape.strokeBorder(DS.Color.accentLight, lineWidth: DS.Border.widthBold))
        .accessibilityElement(children: .contain)
    }

    /// السطر الفرعي من الأطول للأقصر (أول ما يتّسع في سطر واحد)
    private func sublines(_ s: R.State, _ card: R.Card) -> [String] {
        switch card {
        case .draft:
            return s.started ? [R.stoppedLine(s) + " · " + L10n.t(A.savedDraftShort, "Draft saved"), R.stoppedLine(s)]
                             : [R.stoppedLine(s)]
        case .pending: return [L10n.t(A.underReview, "Under review")]
        case .infoRequested(let steps, _): return [A.askedReview(steps), L10n.t(A.askedShort, "The admins asked for a review")]
        case .rejected: return [L10n.t(A.rejectedLine, "Not approved — review and send again"), L10n.t(A.rejectedShort, "Not approved")]
        }
    }
}

/// قسم «الأسرة» في الملف أثناء الاستكمال: العنوان ثم البطاقة (٠٨، ٠٨ب)
struct FamilyCompletionProfileSection: View {
    @ObservedObject private var store = DaughterFamilyStore.shared
    @EnvironmentObject private var memberVM: MemberViewModel
    private typealias R = DaughterFamilyRules
    private typealias A = DaughterFamilyRules.Ar

    var body: some View {
        if let s = store.state, let card = R.card(s) {
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                HStack(spacing: DS.Spacing.sm) {
                    Text(L10n.t(A.family, "My Family")).dsFont(.headline).foregroundColor(DS.Color.textPrimary)
                    Image(systemName: "person.3.fill").dsGlyph(DS.Glyph.md).foregroundColor(DS.Color.textSecondary)
                        .accessibilityHidden(true)
                    Spacer(minLength: 0)
                }
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, DS.Spacing.xs)
                FamilyCompletionProfileCard(state: s, card: card,
                                            husbandPicked: husbandPicked(s), children: store.children(of: manId(s)),
                                            onOpen: { store.open() })
            }
            // أبناؤه المختارون: أسماؤهم بعد إعادة فتح التطبيق (ليست في الذاكرة) — لا «لا يوجد أبناء» وهي اختارت
            .task(id: treeManId(s)) { if let id = treeManId(s) { _ = await store.husbandChildren(id) } }
        }
    }

    private func treeManId(_ s: R.State) -> UUID? {
        guard let m = s.draft.marriages.first, m.source != .outside, !m.childrenExisting.isEmpty else { return nil }
        return manId(s)
    }

    private func manId(_ s: R.State) -> UUID? { s.draft.marriages.first?.manId.flatMap(UUID.init(uuidString:)) }
    private func husbandPicked(_ s: R.State) -> String? {
        manId(s).flatMap { store.pickedNames[$0] ?? memberVM.member(byId: $0)?.fullName }
    }
}

struct FamilyCompletionProfileCard: View {
    let state: DaughterFamilyRules.State
    let card: DaughterFamilyRules.Card
    let husbandPicked: String?
    let children: [DaughterFamilyRules.TreeChild]
    let onOpen: () -> Void
    private typealias R = DaughterFamilyRules
    private typealias A = DaughterFamilyRules.Ar

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DS.Radius.xl, style: .continuous)
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            switch card {
            case .draft(let p): draftContent(p)
            case .pending: pendingContent
            case .infoRequested(let steps, let note):
                notice(A.askedReview(steps), detail: note, icon: "exclamationmark.circle.fill", tint: DS.Color.warning)
            case .rejected(let reason):
                notice(A.rejectedLine, detail: reason.map { A.reasonPrefix + $0 }, icon: "arrow.uturn.backward.circle.fill",
                       tint: DS.Color.warning)
            }
        }
        .padding(DS.Spacing.md)
        .background(shape.fill(DS.Color.surface))
        .overlay(shape.strokeBorder(DS.Color.cardBorder, lineWidth: DS.Border.width))
        .dsSubtleShadow()
    }

    // MARK: المسودة (٠٨، ٠٨ب)

    @ViewBuilder
    private func draftContent(_ p: R.Progress) -> some View {
        header(L10n.t(A.completeYourData, "Complete your details"), sub: R.stoppedLine(state)) { FamilyCountChip(text: R.countText(p)) }
        FamilyStepsBar(steps: state.steps, current: p.at, labels: false, done: p.done)
        VStack(spacing: 0) {
            ForEach(Array(state.steps.enumerated()), id: \.offset) { i, step in
                Rectangle().fill(DS.Color.cardBorder.opacity(DS.Opacity.selectedStroke)).frame(height: DS.Border.width)
                stepRow(step, done: i < p.done)
            }
        }
        cta(A.continueFrom(R.stepTitle(p.at)), icon: nil)
        FamilyInfoLine(text: L10n.t(A.draftInAccount, "A draft saved in your account — nothing reaches the admins before you send."),
                       icon: "checkmark.circle", tint: DS.Color.textTertiary, iconTint: DS.Color.success)
    }

    private func stepRow(_ step: R.Step, done: Bool) -> some View {
        HStack(spacing: DS.Spacing.smd) {
            ZStack {
                if done {
                    Circle().fill(DS.Color.primaryFill)
                    Image(systemName: "checkmark").dsGlyph(DS.Glyph.sm, weight: .bold).foregroundColor(DS.Color.textOnPrimary)
                } else {
                    Circle().strokeBorder(DS.Color.textTertiary.opacity(DS.Opacity.selectedStroke),
                                          style: StrokeStyle(lineWidth: DS.Border.widthBold, dash: [DS.Spacing.xs, DS.Spacing.xxs]))
                }
            }
            .frame(width: DS.Icon.row, height: DS.Icon.row)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text(R.cardRowTitle(step)).dsFont(.rowTitle).foregroundColor(DS.Color.textPrimary)
                Text(verbatim: R.cardRowSub(step, state: state, done: done, husbandPicked: husbandPicked, children: children))
                    .dsFont(.footnote).foregroundColor(DS.Color.textTertiary).lineLimit(1)
            }
            Spacer(minLength: DS.Spacing.xs)
            if done { FamilyCountChip(text: L10n.t(A.draftChip, "Draft")) }
        }
        .frame(minHeight: DS.Icon.tapTarget + DS.Spacing.xs)
        .accessibilityElement(children: .combine)
    }

    // MARK: بعد الإرسال (س٥) والطلب/الرفض (س٦)

    @ViewBuilder
    private var pendingContent: some View {
        header(L10n.t(A.completeYourData, "Complete your details"), sub: L10n.t(A.sentSub, "Your family details reached the admins.")) {
            DSStatusChip(text: L10n.t(A.underReview, "Under review"), tint: DS.Color.warning)
        }
        Button(action: onOpen) {
            Label(L10n.t(A.editData, "Edit details"), systemImage: "pencil")
        }
        .buttonStyle(DSBoxButtonStyle(role: .cancel))
        Text(L10n.t(A.editWhilePending, "«Edit details» is available while the request is under review."))
            .dsFont(.caption).foregroundColor(DS.Color.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func notice(_ title: String, detail: String?, icon: String, tint: Color) -> some View {
        header(L10n.t(A.completeYourData, "Complete your details"), sub: R.stoppedLine(state)) { EmptyView() }
        DSNoteCard(detail ?? title, title: detail == nil ? nil : title, icon: icon, tint: tint)
        cta(A.editData, icon: "pencil")
    }

    private func header<T: View>(_ title: String, sub: String, @ViewBuilder trailing: () -> T) -> some View {
        HStack(spacing: DS.Spacing.md) {
            FamilyCardIcon()
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text(title).dsFont(.headline).foregroundColor(DS.Color.textPrimary)
                Text(sub).dsFont(.footnote).foregroundColor(DS.Color.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: DS.Spacing.xs)
            trailing()
        }
    }

    private func cta(_ title: String, icon: String?) -> some View {
        Button(action: onOpen) {
            HStack(spacing: DSBox.buttonSpacing) {
                if let icon { Image(systemName: icon).dsGlyph(DS.Glyph.md, weight: .semibold) }
                Text(title)
                if icon == nil {
                    Image(systemName: L10n.isArabic ? "chevron.left" : "chevron.right").dsGlyph(DS.Glyph.md, weight: .semibold)
                }
            }
        }
        .buttonStyle(DSBoxButtonStyle())
    }
}

/// مربّع ذهبي برمز الوثيقة (البطاقتان)
struct FamilyCardIcon: View {
    var body: some View {
        Image(systemName: "doc.text")
            .dsGlyph(DS.Glyph.lg, weight: .semibold)
            .foregroundStyle(DS.Color.gradientBand)
            .frame(width: DS.Icon.rowLarge + DS.Spacing.xs, height: DS.Icon.rowLarge + DS.Spacing.xs)
            .background(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous).fill(DS.Color.accentLight))
            .accessibilityHidden(true)
    }
}

/// «2 من 4» / «مسودة» — كبسولة رمادية
struct FamilyCountChip: View {
    let text: String

    var body: some View {
        Text(verbatim: text)
            .dsFont(.chip).monospacedDigit()
            .foregroundColor(DS.Color.textSecondary)
            .lineLimit(1)
            .padding(.horizontal, DS.Spacing.smd)
            .padding(.vertical, DS.Spacing.xs)
            .background(Capsule().fill(DS.Color.fieldFill))
    }
}
