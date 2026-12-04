import SwiftUI

// MARK: - قطع «أكمل بيانات أسرتك» (مواصفة daughter-onboarding النسخة ٣ §٢-٢، العيّنات ٠٣–٠٦ في screens.js)
//
// كلها داخل صدفة التسجيل (`SignupBoxShell`) وبألوانها: الحقول رمادية `fieldFill`، والمختار كريمي بإطار ذهبي، والكحلي للزرّ
// الرئيسي. المقاسات من DS (لمس ٤٤، الأزرار ٤٤/٤٨) و`DSBox.familyStatusHeight` الوحيد الجديد.

extension DSBox {
    /// «على قيد الحياة / متوفى» — مربّعان بعرض كامل (العيّنة ٠٤: ٥٤)
    static let familyStatusHeight: CGFloat = 54
}

// MARK: «أكمل لاحقاً» + «محفوظ كمسودة»

struct FamilyDraftTopRow: View {
    /// حُفظت المسودة مرة على الأقل
    let saved: Bool
    /// آخر حفظ فشل — سطر «لم تُحفظ المسودة» (مقترح) بدل «محفوظ كمسودة»
    let failed: Bool
    let onLater: () -> Void

    private typealias A = DaughterFamilyRules.Ar

    var body: some View {
        HStack(spacing: DS.Spacing.sm) {
            Button(action: onLater) {
                Label {
                    Text(L10n.t(A.later, "Finish later"))
                } icon: {
                    Image(systemName: "clock").dsGlyph(DS.Glyph.md).foregroundColor(DS.Color.textSecondary)
                }
                .dsFont(.rowTitle)
                .foregroundColor(DS.Color.textPrimary)
                .padding(.horizontal, DS.Spacing.md)
                .frame(minHeight: DS.Icon.tapTarget)
                .background(Capsule().fill(DS.Color.fieldFill))
                .contentShape(Capsule())
            }
            .buttonStyle(DSPressStyle())
            Spacer(minLength: DS.Spacing.sm)
            if failed {
                Label(L10n.t(A.saveFailed, "Draft not saved — check your connection"), systemImage: "exclamationmark.circle")
                    .dsFont(.caption)
                    .foregroundColor(DS.Color.warning)
                    .lineLimit(2)
                    .multilineTextAlignment(.trailing)
            } else if saved {
                Label {
                    Text(L10n.t(A.savedDraft, "Saved as draft"))
                } icon: {
                    Image(systemName: "checkmark.circle").dsGlyph(DS.Glyph.sm).foregroundColor(DS.Color.success)
                }
                .dsFont(.footnote)
                .foregroundColor(DS.Color.textTertiary)
            }
        }
    }
}

// MARK: شريط الخطوات بأسمائها (الحالية ذهبية، المنجزة كحلية بـ✓)

struct FamilyStepsBar: View {
    let steps: [DaughterFamilyRules.Step]
    let current: DaughterFamilyRules.Step
    /// بلا أسماء (بطاقة الملف والرئيسية)
    var labels: Bool = true
    /// المنجز عدداً (البطاقتان) — nil = ما قبل الحالية
    var done: Int? = nil

    var body: some View {
        let cur = steps.firstIndex(of: current) ?? 0
        let doneCount = done ?? cur
        HStack(alignment: .top, spacing: DS.Spacing.xsm) {
            ForEach(Array(steps.enumerated()), id: \.offset) { i, s in
                let state: Int = i < doneCount ? -1 : (i == cur && done == nil ? 0 : 1)
                VStack(spacing: DS.Spacing.xsm) {
                    Capsule()
                        .fill(state < 0 ? DS.Color.primary : state == 0 ? DS.Color.accentLight : DS.Color.cardBorder)
                        .frame(height: DS.Spacing.xs)
                    if labels {
                        HStack(spacing: DS.Spacing.xxs) {
                            if state < 0 {
                                Image(systemName: "checkmark").dsGlyph(DS.Glyph.xs, weight: .semibold)
                            }
                            Text(DaughterFamilyRules.stepTitle(s))
                                .lineLimit(1)
                                .minimumScaleFactor(DSBox.buttonLabelMinScale)
                        }
                        .dsFont(state == 0 ? .sectionTitle : .caption)
                        .foregroundColor(state == 0 ? DS.Color.textPrimary : state < 0 ? DS.Color.textSecondary : DS.Color.textTertiary)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.t("الخطوة \(cur + 1) من \(steps.count): \(DaughterFamilyRules.stepTitle(current))",
                                   "Step \(cur + 1) of \(steps.count)"))
    }
}

// MARK: شريحتان «من العائلة / من خارج العائلة» (٤٤)

struct FamilyPillOption<ID: Hashable>: Identifiable {
    let id: ID
    let title: String
    let icon: String
}

struct FamilyPills<ID: Hashable>: View {
    let options: [FamilyPillOption<ID>]
    @Binding var selection: ID?

    var body: some View {
        HStack(spacing: DS.Spacing.sm) {
            ForEach(options) { o in
                let on = selection == o.id
                let shape = RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
                Button { selection = o.id } label: {
                    Label { Text(o.title).lineLimit(1).minimumScaleFactor(DSBox.buttonLabelMinScale) } icon: {
                        Image(systemName: o.icon).dsGlyph(DS.Glyph.md, weight: .semibold)
                    }
                    .dsFont(on ? .rowTitle : .body)
                    .foregroundColor(on ? DS.Color.textPrimary : DS.Color.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: DS.Icon.tapTarget)
                    .background(shape.fill(on ? DS.Color.cardBackgroundSoft : DS.Color.fieldFill))
                    .overlay(shape.strokeBorder(on ? DS.Color.accentLight : .clear, lineWidth: DS.Border.width * 2))
                    .contentShape(shape)
                    .animation(DSMotion.tap, value: on)
                }
                .buttonStyle(AdminTilePressStyle())
                .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
            }
        }
    }
}

/// «من العائلة / من خارج العائلة» — true = من العائلة
struct FamilyOriginPills: View {
    @Binding var fromFamily: Bool?
    private typealias A = DaughterFamilyRules.Ar

    var body: some View {
        FamilyPills(options: [
            FamilyPillOption(id: true, title: L10n.t(A.fromFamily, "From the family"), icon: "tree.fill"),
            FamilyPillOption(id: false, title: L10n.t(A.fromOutside, "From outside the family"), icon: "link"),
        ], selection: $fromFamily)
    }
}

// MARK: «على قيد الحياة / متوفى» — مربّعان بعرض كامل (٥٤)

struct FamilyStatusToggle: View {
    @Binding var deceased: Bool
    var female: Bool = false
    private typealias A = DaughterFamilyRules.Ar

    var body: some View {
        HStack(spacing: DS.Spacing.sm) {
            box(L10n.t(A.alive, "Alive"), on: !deceased) { deceased = false }
            box(female ? L10n.t(A.deceasedFemale, "Deceased") : L10n.t(A.deceasedMale, "Deceased"), on: deceased) { deceased = true }
        }
    }

    private func box(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous)
        return Button(action: action) {
            Text(title)
                .dsFont(on ? .rowTitle : .body)
                .foregroundColor(on ? DS.Color.textPrimary : DS.Color.textSecondary)
                .frame(maxWidth: .infinity, minHeight: DSBox.familyStatusHeight)
                .background(shape.fill(on ? DS.Color.cardBackgroundSoft : DS.Color.fieldFill))
                .overlay(shape.strokeBorder(on ? DS.Color.accentLight : .clear, lineWidth: DS.Border.width * 2))
                .contentShape(shape)
                .animation(DSMotion.tap, value: on)
        }
        .buttonStyle(AdminTilePressStyle())
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

// MARK: حقل منسدل مخصّص («إظهار الزوج»، «الظهور في شجرة النساء») — اللوحة فوق الحقل (العيّنة ٠٤ج)

struct FamilyDropdownOption: Identifiable, Equatable {
    let id: Bool
    let title: String
    let sub: String
    let icon: String
}

struct FamilyDropdownField: View {
    let label: String
    let options: [FamilyDropdownOption]
    @Binding var selection: Bool
    @Binding var isOpen: Bool
    @State private var fieldHeight: CGFloat = DSBox.fieldMinHeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var current: FamilyDropdownOption? { options.first { $0.id == selection } }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
        Button { withAnimation(reduceMotion ? DSMotion.fade : DSMotion.reveal) { isOpen.toggle() } } label: {
            HStack(spacing: DS.Spacing.sm) {
                Image(systemName: current?.icon ?? "eye")
                    .dsGlyph(DS.Glyph.md)
                    .foregroundColor(DS.Color.textSecondary)
                    .frame(width: DS.Icon.row, height: DS.Icon.row)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(label).dsFont(.footnote).foregroundColor(DS.Color.textSecondary)
                    Text(current?.title ?? "").dsFont(.body).foregroundColor(DS.Color.textPrimary)
                }
                Spacer(minLength: DS.Spacing.sm)
                Image(systemName: "chevron.down")
                    .dsGlyph(DS.Glyph.sm, weight: .semibold)
                    .foregroundColor(DS.Color.textTertiary)
                    .rotationEffect(.degrees(isOpen ? 180 : 0))
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, DSBox.fieldHorizontalPadding)
            .padding(.vertical, DS.Spacing.sm)
            .frame(minHeight: DSBox.fieldMinHeight)
            .background(shape.fill(DS.Color.fieldFill))
            .overlay(shape.strokeBorder(isOpen ? DS.Color.accentLight : .clear, lineWidth: DS.Border.width * 2))
            .contentShape(shape)
        }
        .buttonStyle(DSPressStyle())
        .accessibilityLabel(label + "، " + (current?.title ?? ""))
        .accessibilityHint(L10n.t("يفتح الخيارات", "Opens the options"))
        .background(GeometryReader { g in
            Color.clear
                .onAppear { fieldHeight = g.size.height }
                .onChange(of: g.size.height) { fieldHeight = $0 }
        })
        // اللوحة فوق الحقل (العيّنة ٠٤ج): أسفلها عند أعلى الحقل بفراغ صغير، وتغطّي ما فوقه
        .overlay(alignment: .bottom) {
            if isOpen {
                panel
                    .padding(.bottom, fieldHeight + DS.Spacing.xs)
                    .transition(.opacity)
            }
        }
        .zIndex(isOpen ? 1 : 0)
    }

    private var panel: some View {
        let shape = RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous)
        return VStack(spacing: 0) {
            ForEach(Array(options.enumerated()), id: \.element.id) { i, o in
                if i > 0 { Rectangle().fill(DS.Color.cardBorder).frame(height: DS.Border.width) }
                Button {
                    selection = o.id
                    withAnimation(reduceMotion ? DSMotion.fade : DSMotion.revealOut) { isOpen = false }
                } label: {
                    HStack(spacing: DS.Spacing.md) {
                        Image(systemName: o.icon).dsGlyph(DS.Glyph.lg).foregroundColor(DS.Color.textSecondary)
                            .frame(width: DS.Icon.row).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                            Text(o.title).dsFont(.rowTitle).foregroundColor(DS.Color.textPrimary)
                            Text(o.sub).dsFont(.footnote).foregroundColor(DS.Color.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: DS.Spacing.sm)
                        if o.id == selection {
                            Image(systemName: "checkmark").dsGlyph(DS.Glyph.md, weight: .semibold).foregroundColor(DS.Color.accent)
                                .accessibilityHidden(true)
                        }
                    }
                    .padding(.horizontal, DS.Spacing.lg)
                    .padding(.vertical, DS.Spacing.md)
                    .frame(maxWidth: .infinity, minHeight: DS.Icon.tapTarget)
                    .background(o.id == selection ? DS.Color.cardBackgroundSoft : DS.Color.surface)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(o.id == selection ? [.isButton, .isSelected] : .isButton)
            }
        }
        .background(shape.fill(DS.Color.surface))
        .clipShape(shape)
        .overlay(shape.strokeBorder(DS.Color.cardBorder, lineWidth: DS.Border.width))
        .dsCardShadow()
    }
}

/// خيارا الظهور (ظاهر لأفراد العائلة / مخفي)
enum FamilyVisibilityOptions {
    static var all: [FamilyDropdownOption] {
        typealias A = DaughterFamilyRules.Ar
        return [FamilyDropdownOption(id: true, title: L10n.t(A.visibleFamily, "Shown to family members"),
                                     sub: L10n.t(A.visibleFamilySub, "His name shows as your husband in the tree."), icon: "eye"),
                FamilyDropdownOption(id: false, title: L10n.t(A.hiddenOption, "Hidden"),
                                     sub: L10n.t(A.hiddenOptionSub, "Only you and the admins see it."), icon: "eye.slash")]
    }
}

// MARK: صفّ اختيار (زوجة الأب، «ليست في القائمة»، الرجل المختار)

/// الحرف الأول في قرص بلون خفيف — الأنثى وردي، والرجل رمادي (لا صور هنا)
struct FamilyLetterAvatar: View {
    let name: String
    var female: Bool = false
    var size: CGFloat = DS.Icon.avatar

    var body: some View {
        if female {
            Text(verbatim: String(name.trimmingCharacters(in: .whitespaces).prefix(1)))
                .dsFont(.headline)
                .foregroundColor(DS.Color.female)
                .frame(width: size, height: size)
                .background(Circle().fill(DS.Color.female.opacity(DS.Opacity.tintFill)))
                .accessibilityHidden(true)
        } else {
            SignupLetterAvatar(name: name, size: size)
        }
    }
}

struct FamilyChoiceRow: View {
    enum Lead { case letter(String, female: Bool), plus }
    let lead: Lead
    let title: String
    let sub: String?
    let selected: Bool
    /// إطار متقطّع قبل الاختيار («ليست في القائمة»)
    var dashed: Bool = false
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous)
        Button(action: action) {
            HStack(spacing: DS.Spacing.md) {
                switch lead {
                case .letter(let n, let female): FamilyLetterAvatar(name: n, female: female)
                case .plus:
                    Image(systemName: "plus").dsGlyph(DS.Glyph.lg)
                        .foregroundColor(DS.Color.textSecondary)
                        .frame(width: DS.Icon.avatar, height: DS.Icon.avatar)
                        .background(Circle().fill(DS.Color.fieldFill))
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(verbatim: title).dsFont(.body).foregroundColor(DS.Color.textPrimary)
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    if let sub {
                        Text(sub).dsFont(.footnote).foregroundColor(selected ? DS.Color.textSecondary : DS.Color.textTertiary)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .dsGlyph(DS.Glyph.xl, weight: .regular)
                    .foregroundColor(selected ? DS.Color.accentLight : DS.Color.textTertiary)
                    .background(Circle().fill(DS.Color.surface))
                    .accessibilityHidden(true)
            }
            .padding(DS.Spacing.md)
            .background(shape.fill(selected ? DS.Color.cardBackgroundSoft : DS.Color.surface))
            .overlay {
                if dashed && !selected {
                    shape.strokeBorder(DS.Color.textTertiary.opacity(DS.Opacity.selectedStroke),
                                       style: StrokeStyle(lineWidth: DS.Border.widthBold, dash: [DS.Spacing.xsm, DS.Spacing.xs]))
                } else {
                    shape.strokeBorder(selected ? DS.Color.accentLight : DS.Color.cardBorder,
                                       lineWidth: selected ? DS.Border.width * 2 : DS.Border.width)
                }
            }
            .animation(DSMotion.tap, value: selected)
            .contentShape(shape)
        }
        .buttonStyle(AdminTilePressStyle())
        .accessibilityLabel(sub.map { title + "، " + $0 } ?? title)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

/// المختار من الشجرة (الزوج، أبو الأم): الحرف + الاسم + «من شجرة العائلة» و«تغيير»؛ أو مقفل «مسجّل في الشجرة»
struct FamilyPickedRow: View {
    let name: String
    let sub: String
    var female: Bool = false
    /// nil = مقفل (مسجّل في الشجرة)
    let onChange: (() -> Void)?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous)
        HStack(spacing: DS.Spacing.md) {
            FamilyLetterAvatar(name: name, female: female)
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text(verbatim: name).dsFont(.body).foregroundColor(DS.Color.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(sub).dsFont(.footnote).foregroundColor(DS.Color.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let onChange {
                Button(action: onChange) {
                    Text(L10n.t(DaughterFamilyRules.Ar.change, "Change"))
                        .dsFont(.chip).foregroundColor(DS.Color.info)
                        .frame(minWidth: DS.Icon.tapTarget, minHeight: DS.Icon.tapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                Image(systemName: "lock.fill").dsGlyph(DS.Glyph.sm).foregroundColor(DS.Color.textTertiary)
                    .frame(minWidth: DS.Icon.tapTarget, minHeight: DS.Icon.tapTarget)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, DS.Spacing.sm)
        .padding(.leading, DS.Spacing.md)
        .padding(.trailing, DS.Spacing.xs)
        .background(shape.fill(onChange == nil ? DS.Color.fieldFill : DS.Color.cardBackgroundSoft))
        .overlay(shape.strokeBorder(onChange == nil ? .clear : DS.Color.accentLight, lineWidth: DS.Border.width * 2))
        .accessibilityElement(children: .combine)
    }
}

/// عنوان صغير فوق المجموعة («الأم»، «الزوج»، «حالته»)
struct FamilyMiniLabel: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .dsFont(.footnote)
            .foregroundColor(DS.Color.textSecondary)
            .padding(.horizontal, DS.Spacing.xs)
            .padding(.top, DS.Spacing.xs)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// «ناقص — نحتاج…» (كهرماني) / «الاسم الثلاثي كامل» (أخضر)
struct FamilyNameHint: View {
    let state: DaughterFamilyRules.NameState
    private typealias A = DaughterFamilyRules.Ar

    var body: some View {
        switch state {
        case .empty:
            EmptyView()
        case .complete:
            Label(L10n.t(A.nameComplete, "Three-part name complete"), systemImage: "checkmark.circle")
                .dsFont(.footnote).foregroundColor(DS.Color.success)
        case .incomplete, .tooLong:
            Label {
                Text(L10n.t(A.nameIncomplete, "Incomplete — we need: name, father's name, family")).fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "info.circle").dsGlyph(DS.Glyph.sm)
            }
            .dsFont(.footnote).foregroundColor(DS.Color.warning)
        }
    }
}

/// «هل هي <الاسم>، زوجة الأب في شجرة النساء؟» — «نعم، هي» / «لا، شخص آخر» (العيّنة ٠٣د)
struct FamilyMatchAsk: View {
    let name: String
    let onYes: () -> Void
    let onNo: () -> Void
    private typealias A = DaughterFamilyRules.Ar

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            (Text(L10n.t(A.isSheWife, "Is she ")) + Text(verbatim: name).fontWeight(.semibold)
             + Text(L10n.t(A.isSheWifeTail, ", your father's wife in the women's tree?")))
                .dsFont(.callout)
                .foregroundColor(DS.Color.info)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: DS.Spacing.sm) {
                DSButton(L10n.t(A.yesItsHer, "Yes, it's her"), action: onYes)
                Button(action: onNo) {
                    Text(L10n.t(A.noSomeoneElse, "No, someone else"))
                }
                .buttonStyle(DSBoxButtonStyle(role: .cancel))
            }
        }
        .padding(DS.Spacing.md)
        .background(RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous).fill(DS.Color.info.opacity(DS.Opacity.tintFillSoft)))
    }
}

/// «رجوع» بعرض نصّه + «التالي ‹» (أو «إرسال للإدارة») يأخذ الباقي — معطّل رمادي
struct FamilyNavButtons: View {
    var title: String = L10n.t(DaughterFamilyRules.Ar.next, "Next")
    var icon: String? = nil
    let enabled: Bool
    var busy: Bool = false
    let onBack: () -> Void
    let onNext: () -> Void

    var body: some View {
        HStack(spacing: DS.Spacing.sm) {
            DSButton(L10n.t(DaughterFamilyRules.Ar.back, "Back"), role: .cancel, size: .large, fullWidth: false, action: onBack)
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(2)
            Button(action: { if enabled && !busy { onNext() } }) {
                HStack(spacing: DSBox.buttonSpacing) {
                    if busy {
                        ProgressView().tint(DS.Color.textOnPrimary).scaleEffect(DS.Spinner.buttonScale)
                    } else if let icon {
                        Image(systemName: icon).dsGlyph(DS.Glyph.md, weight: .semibold)
                    }
                    Text(title)
                    if icon == nil && !busy {
                        Image(systemName: L10n.isArabic ? "chevron.left" : "chevron.right").dsGlyph(DS.Glyph.md, weight: .semibold)
                    }
                }
            }
            .buttonStyle(DSBoxButtonStyle(size: .large))
            .disabled(!enabled)
            .layoutPriority(1)
        }
    }
}

// MARK: البحث عن رجل في الشجرة (الزوج، أبو الأم) — بحث الأسماء الواحد (`NameSearch`)

struct FamilyManSearch: View {
    let placeholder: String
    @Binding var text: String
    let onPick: (FamilyMember) -> Void
    @EnvironmentObject private var memberVM: MemberViewModel

    /// رجال الشجرة بالأسماء بشروط `private.is_tree_man` الممكنة من نسخة الأعضاء: ذكر، ليس `pending`، غير مخفي، له اسم،
    /// له أب في الشجرة أو أبناء تحته، وليس متقدّماً معلّقاً له حساب دخول (`status = pending` + `looksRegistered`).
    /// «ابن بنت» (`daughter_son_lineage`) وسجلات التجربة لا تصل للتطبيق — السيرفر يرفضهما عند الإرسال (`not_family_man`)
    private var matches: [FamilyMember] {
        let q = DaughterFamilyRules.tidy(text)
        guard q.count >= DaughterJoinRules.minWordLetters else { return [] }
        let all = memberVM.allMembers
        let fathers = Set(all.compactMap(\.fatherId))
        return Array(all.lazy.filter {
            !$0.isFemale && $0.role != .pending && !$0.isHiddenFromTree && !$0.fullName.trimmingCharacters(in: .whitespaces).isEmpty
                && ($0.fatherId != nil || fathers.contains($0.id))
                && !($0.status == .pending && $0.looksRegistered)
                && NameSearch.matches(query: q, candidate: $0.fullName)
        }.prefix(DaughterJoinRules.maxResults + 2))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            DSSearchField(text: $text, placeholder: placeholder, style: .signup)
            ForEach(matches, id: \.id) { m in
                FamilyChoiceRow(lead: .letter(m.fullName, female: false), title: m.fullName,
                                sub: L10n.t(DaughterFamilyRules.Ar.fromFamilyTree, "From the family tree"), selected: false) {
                    onPick(m)
                }
            }
        }
    }
}

// MARK: الأبناء: قائمة ✓ وصفّ ابن جديد

/// صفّ ✓ (ابن من الشجرة / «لا يوجد أبناء منه») — المسجّل لها مقفل، و«أمّه مسجّلة» معطّل
struct FamilyCheckRow: View {
    let title: String
    var sub: String? = nil
    let checked: Bool
    var disabled: Bool = false
    var note: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: DS.Spacing.smd) {
                RoundedRectangle(cornerRadius: DS.Radius.sm, style: .continuous)
                    .fill(checked ? DS.Color.primaryFill : DS.Color.surface)
                    .overlay(RoundedRectangle(cornerRadius: DS.Radius.sm, style: .continuous)
                        .strokeBorder(checked ? .clear : DS.Color.textTertiary, lineWidth: DS.Border.widthBold))
                    .overlay { if checked { Image(systemName: "checkmark").dsGlyph(DS.Glyph.sm, weight: .bold).foregroundColor(DS.Color.textOnPrimary) } }
                    .frame(width: DS.Icon.section, height: DS.Icon.section)
                    .accessibilityHidden(true)
                Text(verbatim: title).dsFont(.body).foregroundColor(disabled ? DS.Color.textTertiary : DS.Color.textPrimary)
                if let sub { Text(verbatim: sub).dsFont(.footnote).foregroundColor(DS.Color.textSecondary).monospacedDigit() }
                Spacer(minLength: 0)
                if let note { Text(note).dsFont(.caption).foregroundColor(DS.Color.textTertiary) }
            }
            .padding(.horizontal, DS.Spacing.md)
            .frame(maxWidth: .infinity, minHeight: DS.Icon.tapTarget + DS.Spacing.xs)
            .background(checked && !disabled ? DS.Color.cardBackgroundSoft.opacity(DS.Opacity.selectedStroke) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .accessibilityLabel([title, sub, note].compactMap { $0 }.joined(separator: "، "))
        .accessibilityAddTraits(checked ? [.isButton, .isSelected] : .isButton)
    }
}

/// ابن أو بنت غير موجود في الشجرة: رقم · الاسم الأول · حذف — ثم ذكر/أنثى · التاريخ · متوفى (العيّنة ٠٥)
struct FamilyKidRow: View {
    let index: Int
    @Binding var child: DaughterFamilyRules.NewChild
    let onRemove: () -> Void
    @FocusState private var focused: Bool
    private typealias A = DaughterFamilyRules.Ar

    var body: some View {
        let inner = RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
        VStack(spacing: DS.Spacing.sm) {
            HStack(spacing: DS.Spacing.sm) {
                Text(verbatim: "\(index)")
                    .dsFont(.caption).monospacedDigit()
                    .foregroundColor(DS.Color.textOnPrimary)
                    .frame(width: DS.Icon.section, height: DS.Icon.section)
                    .background(Circle().fill(DS.Color.primaryFill))
                    .accessibilityHidden(true)
                TextField(L10n.t(A.firstName, "First name"), text: $child.firstName)
                    .dsFont(.body)
                    .focused($focused)
                    .padding(.horizontal, DS.Spacing.md)
                    .frame(minHeight: DS.Icon.tapTarget)
                    .background(inner.fill(DS.Color.surface))
                    .overlay(inner.strokeBorder(focused ? DS.Color.accentLight : DS.Color.cardBorder, lineWidth: DS.Border.width))
                    .onChange(of: child.firstName) { v in
                        if v.count > DaughterFamilyRules.firstNameMaxLength {
                            child.firstName = String(v.prefix(DaughterFamilyRules.firstNameMaxLength))
                        }
                    }
                Button(action: onRemove) {
                    Image(systemName: "minus.circle").dsGlyph(DS.Glyph.xl).foregroundColor(DS.Color.textTertiary)
                        .frame(width: DS.Icon.tapTarget, height: DS.Icon.tapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.t("حذف", "Remove"))
            }
            HStack(spacing: DS.Spacing.xsm) {
                genderSeg.fixedSize(horizontal: true, vertical: false)
                // خانة صغيرة بالتاريخ كاملاً بلا عنوان (المالك ٢٠٢٦-١٢-٠٢ «بدون خانة نص تاريخ الميلاد والخانة اصغر»)؛
                // تتقلّص قبل غيرها إن ضاق السطر
                dateButton.layoutPriority(1)
                Spacer(minLength: 0)
                Toggle(isOn: $child.deceased) {
                    Text(child.gender == .female ? L10n.t(A.deceasedFemale, "Deceased") : L10n.t(A.deceasedMale, "Deceased"))
                        .dsFont(.footnote).foregroundColor(DS.Color.textSecondary)
                }
                .toggleStyle(.switch)
                .tint(DS.Color.toggleOn)
                .fixedSize()
            }
        }
        .padding(DS.Spacing.sm)
        .background(RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous).fill(DS.Color.fieldFill.opacity(DS.Opacity.selectedStroke)))
        .overlay(RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous).strokeBorder(DS.Color.cardBorder.opacity(DS.Opacity.selectedStroke), lineWidth: DS.Border.width))
    }

    private var genderSeg: some View {
        let inner = RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
        return HStack(spacing: DS.Spacing.xxs) {
            seg(.male, L10n.t(A.male, "Male"), icon: "figure.stand")
            seg(.female, L10n.t(A.female, "Female"), icon: "figure.stand.dress")
        }
        .padding(DS.Spacing.xxs)
        // ارتفاع ثابت ٤٤: أجزاؤه تملأ ارتفاعه ولا تمدّ الصفّ
        .frame(height: DS.Icon.tapTarget)
        .background(inner.fill(DS.Color.surface))
        .overlay(inner.strokeBorder(DS.Color.cardBorder, lineWidth: DS.Border.width))
    }

    private func seg(_ g: DaughterFamilyRules.Gender, _ title: String, icon: String) -> some View {
        let on = child.gender == g
        let shape = RoundedRectangle(cornerRadius: DS.Radius.sm, style: .continuous)
        return Button { child.gender = g } label: {
            HStack(spacing: DS.Spacing.xxs) {
                Image(systemName: icon).dsGlyph(DS.Glyph.sm)
                Text(title)
            }
            .dsFont(on ? .chip : .footnote)
            .foregroundColor(on ? DS.Color.textPrimary : DS.Color.textSecondary)
            .padding(.horizontal, DS.Spacing.sm)
            .frame(maxHeight: .infinity)
            .background(shape.fill(on ? DS.Color.cardBackgroundSoft : .clear))
            .overlay(shape.strokeBorder(on ? DS.Color.accentLight : .clear, lineWidth: DS.Border.widthBold))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    private var dateButton: some View {
        let inner = RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
        let text = DaughterFamilyRules.birthText(child.birth)
        return Button {
            let initial = child.birth.flatMap { DateHelper.parse($0) }
            dsPresentDatePicker(title: L10n.t("تاريخ الميلاد", "Birth date"), initial: initial, allowClear: true) { picked in
                child.birth = picked.map { DateHelper.format($0) }
            }
        } label: {
            HStack(spacing: DS.Spacing.xs) {
                Image(systemName: "calendar").dsGlyph(DS.Glyph.md).foregroundColor(DS.Color.textTertiary)
                Text(verbatim: text ?? L10n.t(A.noDate, "No date"))
                    .dsFont(.footnote).monospacedDigit()
                    .foregroundColor(text == nil ? DS.Color.textTertiary : DS.Color.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(DSBox.buttonLabelMinScale)
            }
            .padding(.horizontal, DS.Spacing.sm)
            .frame(minHeight: DS.Icon.tapTarget)
            .background(inner.fill(DS.Color.surface))
            .overlay(inner.strokeBorder(DS.Color.cardBorder, lineWidth: DS.Border.width))
            .contentShape(inner)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.t(A.birthDate, "Birth date") + "، " + (text ?? L10n.t(A.noDate, "No date")))
    }
}

/// «إضافة ابن أو بنت» بإطار متقطّع
struct FamilyAddKidButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(L10n.t(DaughterFamilyRules.Ar.addChild, "Add a son or daughter"), systemImage: "plus")
                .dsFont(.rowTitle)
                .foregroundColor(DS.Color.textPrimary)
                .frame(maxWidth: .infinity, minHeight: DS.Icon.tapTarget)
                .overlay(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
                    .strokeBorder(DS.Color.textTertiary.opacity(DS.Opacity.selectedStroke),
                                  style: StrokeStyle(lineWidth: DS.Border.widthBold, dash: [DS.Spacing.xsm, DS.Spacing.xs])))
                .contentShape(Rectangle())
        }
        .buttonStyle(DSPressStyle())
    }
}

/// سطر معلومة رمادي برمز ⓘ
struct FamilyInfoLine: View {
    let text: String
    var icon: String = "info.circle"
    var tint: Color = DS.Color.textTertiary
    /// لون الرمز وحده («تُحفظ الإجابات كمسودة» بعلامة خضراء) — nil = لون النص
    var iconTint: Color? = nil

    var body: some View {
        Label {
            Text(text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: icon).dsGlyph(DS.Glyph.sm).foregroundColor(iconTint ?? tint)
        }
        .dsFont(.footnote)
        .foregroundColor(tint)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
