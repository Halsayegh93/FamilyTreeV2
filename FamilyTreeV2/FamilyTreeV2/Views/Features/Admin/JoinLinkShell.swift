import SwiftUI

// MARK: - مربّع «ربط بالشجرة» — الشكل المعتمد (المالك ٢٠٢٦-١١-٢٩، inbox-fix/link-box.png)
//
// مربّع بالمنتصف بارتفاع ثابت، رأس كحلي (مربّع ذهبي + «ربط بالشجرة» + «طلب انضمام · من العائلة») بزرّ ✕ ثابت، شريطا خطوتين
// ذهبيان «البيانات · الربط»، الوسط يتمرّر، والأسفل ثابت: سطر «ماذا سيحدث» + «رفض مع سبب» + الزرّ الرئيسي + رابطان.
// المرشّح: الاسم كما هو والكلمة المختلفة عن اسم المتقدّم بالأحمر (بلا «بن» ولا ✓/✗) وتحته «المتقدّم: …»، وحقائق قصيرة.
// خطوتا الرجل في طلب «من العائلة» فقط — الأنثى والخارج واستكمال التسجيل بالمربّع السابق.

/// مقارنة اسم المرشّح باسم المتقدّم كلمةً بكلمة (بلا اسم العائلة) — النسب في الشجرة محفوظ في الاسم نفسه
enum JoinNameCompare {
    struct Word: Equatable {
        let text: String
        let differs: Bool
    }

    struct Result: Equatable {
        let words: [Word]
        /// كلمة المتقدّم في أول موضع مختلف — «المتقدّم: عبدالله»
        let applicantAtFirstDiff: String?
        let firstDiffers: Bool
        /// الأب والجد (ما كتبه المتقدّم منهما) نفسهما
        let fatherAndGrandfatherSame: Bool
        /// كل ما يقابل أسماء المتقدّم متطابق (والمقارنة اسمان على الأقل)
        let lineageMatches: Bool
    }

    static func compare(candidate: String, candidateFamily: String?, applicant: FamilyMember) -> Result {
        let noise = NameMatcher.linkNoise(applicant.familyName)
            .union(candidateFamily.map { [NameMatcher.linkKey($0)] } ?? [])
        let typed = AdminJoinBoxRules.displayWords(applicant.fullName)
            .filter { !noise.contains(NameMatcher.linkKey($0)) }
        let typedKeys = typed.map(NameMatcher.linkKey)
        var words: [Word] = []
        var pos = 0
        var firstDiffWord: String? = nil
        var diffAt: [Int] = []
        for w in AdminJoinBoxRules.displayWords(candidate) {
            let key = NameMatcher.linkKey(w)
            guard !noise.contains(key) else { words.append(Word(text: w, differs: false)); continue }
            let differs = pos < typedKeys.count && !key.isEmpty && key != typedKeys[pos]
            if differs {
                diffAt.append(pos)
                if firstDiffWord == nil { firstDiffWord = typed[pos] }
            }
            words.append(Word(text: w, differs: differs))
            pos += 1
        }
        let compared = min(pos, typedKeys.count)
        let lineageDiff = diffAt.contains { $0 == 1 || $0 == 2 }
        return Result(words: words, applicantAtFirstDiff: firstDiffWord,
                      firstDiffers: diffAt.contains(0),
                      fatherAndGrandfatherSame: compared >= 2 && !lineageDiff,
                      lineageMatches: compared >= 2 && diffAt.isEmpty)
    }

    /// «خالد عبدالله سالم» — أول ثلاثة أسماء بلا العائلة
    /// أسماء المتقدّم كما كتبها بلا العائلة — «يعقوب، ناصر، تجريبي»
    static func typedWords(_ applicant: FamilyMember) -> [String] {
        let noise = NameMatcher.linkNoise(applicant.familyName)
        return AdminJoinBoxRules.displayWords(applicant.fullName).filter { !noise.contains(NameMatcher.linkKey($0)) }
    }

    static func threeNames(_ full: String, family: String?) -> String {
        let noise = NameMatcher.linkNoise(family)
        let w = AdminJoinBoxRules.displayWords(full).filter { !noise.contains(NameMatcher.linkKey($0)) }
        return w.prefix(3).joined(separator: " ")
    }
}

/// شريحة حقيقة على بطاقة المرشّح
struct JoinLinkChip: Identifiable, Equatable {
    enum Tone: Equatable { case green, amber, red, grey, solidGreen, solidAmber }
    let text: String
    let tone: Tone
    var id: String { text }
}

/// المرشّح كما يُرسم
struct JoinLinkCandidate: Identifiable, Equatable {
    let id: UUID
    let name: JoinNameCompare.Result
    let spokenName: String
    let chips: [JoinLinkChip]
    /// «له حساب دخول — لا يمكن الربط به» — باهت بلا دائرة اختيار
    let lockReason: String?
    /// «سيُربط حسابه بسجلّ خالد عبدالله سالم»
    let threeNames: String
    let birthYear: String?
}

// MARK: - الرأس

struct JoinLinkHeader: View {
    var title: String = L10n.t("ربط بالشجرة", "Link to the tree")
    let subtitle: String
    /// ٠ البيانات · ١ الربط
    let step: Int
    /// نصّ الخطوة الثانية حين تكون الحالية («٢ الربط — تحقّق من مكانه»…)
    var currentLabel: String? = nil
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            HStack(spacing: DS.Spacing.md) {
                Image(systemName: "link")
                    .dsGlyph(DS.Glyph.lg, weight: .semibold)
                    .foregroundStyle(DS.Color.gradientBand)
                    .frame(width: DS.Icon.rowLarge, height: DS.Icon.rowLarge)
                    .background(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous).fill(DS.Color.accentLight))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(title)
                        .dsFont(.headline)
                        .foregroundColor(DS.Color.textOnPrimary)
                    Text(verbatim: subtitle)
                        .dsFont(.caption)
                        .foregroundColor(DS.Color.headerSubtitle)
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
            VStack(spacing: DS.Spacing.xs) {
                HStack(spacing: DS.Spacing.xsm) {
                    bar(step == 0 ? .on : .done)
                    bar(step == 1 ? .on : .off)
                }
                HStack {
                    label(step == 0 ? L10n.t("١ البيانات — راجع الطلب", "1 Details — review") : L10n.t("✓ البيانات", "✓ Details"),
                          current: step == 0)
                    Spacer(minLength: DS.Spacing.sm)
                    label(step == 1 ? (currentLabel ?? L10n.t("٢ الربط — اختر سجلّه", "2 Link — pick his record")) : L10n.t("٢ الربط", "2 Link"),
                          current: step == 1)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(step == 0 ? L10n.t("الخطوة ١ من ٢: البيانات", "Step 1 of 2: details")
                                          : L10n.t("الخطوة ٢ من ٢: الربط", "Step 2 of 2: link"))
        }
        .padding(.horizontal, DS.Spacing.lg)
        .padding(.top, DS.Spacing.md)
        .padding(.bottom, DS.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.Color.gradientBand)
    }

    private enum BarState { case on, done, off }

    private func bar(_ s: BarState) -> some View {
        Capsule()
            .fill(s == .on ? DS.Color.accentLight
                  : s == .done ? DS.Color.accentLight.opacity(DS.Opacity.selectedStroke)
                  : DS.Color.textOnPrimary.opacity(DS.Opacity.tintFill))
            .frame(height: DS.Spacing.xs)
    }

    private func label(_ text: String, current: Bool) -> some View {
        Text(text)
            .dsFont(current ? .sectionTitle : .caption)
            .foregroundColor(current ? DS.Color.textOnPrimary : DS.Color.headerSubtitle.opacity(DS.Opacity.selectedStroke))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }
}

// MARK: - المتقدّم

struct JoinLinkApplicantCard: View {
    let name: String
    let line: String
    /// رقم المتقدّم لزرَّي «اتصال» و«واتساب» — nil لا يُعرض (لا رقم، أو لا يحقّ للمشاهد رؤيته)
    var phone: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            header
            if let phone, !phone.isEmpty {
                HStack(spacing: DS.Spacing.sm) {
                    if let tel = KuwaitPhone.telURL(phone) {
                        contact(L10n.t("اتصال", "Call"), icon: "phone.fill", tint: DS.Color.sea) { UIApplication.shared.open(tel) }
                    }
                    if let wa = KuwaitPhone.whatsappURL(phone) {
                        contact(L10n.t("واتساب", "WhatsApp"), icon: "message.fill", tint: DS.Color.palm) { UIApplication.shared.open(wa) }
                    }
                }
                Text(L10n.t("غير متأكد؟ تواصل معه واسأله عن أبيه وجدّه قبل الربط.",
                            "Not sure? Contact him and ask about his father and grandfather before linking."))
                    .dsFont(.caption)
                    .foregroundColor(DS.Color.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(DS.Spacing.md)
        .background(RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous).fill(DS.Color.fieldFill))
    }

    private func contact(_ title: String, icon: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: DS.Spacing.xs) {
                Image(dsSymbol: icon)
                    .dsGlyph(DS.Glyph.sm, weight: .semibold)
                    .accessibilityHidden(true)
                Text(title).dsFont(.chip).lineLimit(1)
            }
            .foregroundColor(tint.dsReadableGlyph)
            .frame(maxWidth: .infinity, minHeight: DSBox.buttonHeightCompact)
            .background(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous).fill(tint.opacity(DS.Opacity.tintFill)))
            .padding(.vertical, DSButtonSize.compact.hitInset)
            .contentShape(Rectangle())
            .padding(.vertical, -DSButtonSize.compact.hitInset)
        }
        .buttonStyle(DSScaleButtonStyle())
    }

    private var header: some View {
        HStack(spacing: DS.Spacing.md) {
            DSMemberAvatar(name: name, avatarUrl: nil, size: DS.Icon.avatar, roleColor: DS.Color.brand)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text(verbatim: name)
                    .dsFont(.rowTitle).fontWeight(.semibold)
                    .foregroundColor(DS.Color.textPrimary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Text(verbatim: line)
                    .dsFont(.caption)
                    .foregroundColor(DS.Color.textTertiary)
                    .monospacedDigit()
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - بطاقة المرشّح

struct JoinLinkCandidateCard: View {
    let candidate: JoinLinkCandidate
    let selected: Bool
    let onTap: () -> Void
    /// «مكانه في الشجرة» — زرّ كحلي ممتلئ بعرض البطاقة
    var onPlace: (() -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous)
        let locked = candidate.lockReason != nil
        VStack(spacing: DS.Spacing.sm) {
        Button(action: { if !locked { onTap() } }) {
            HStack(alignment: .center, spacing: DS.Spacing.md) {
                if !locked { radio }
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    nameText
                    if let a = candidate.name.applicantAtFirstDiff {
                        Text(L10n.t("المتقدّم: \(a)", "Applicant: \(a)"))
                            .dsFont(.caption)
                            .foregroundColor(DS.Color.textTertiary)
                    }
                    if !candidate.chips.isEmpty {
                        DSChipFlow(spacing: DS.Spacing.xs) {
                            ForEach(candidate.chips) { chip($0) }
                        }
                        .padding(.top, DS.Spacing.xxs)
                    }
                    if let r = candidate.lockReason {
                        Text(r)
                            .dsFont(.caption)
                            .foregroundColor(DS.Color.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(locked ? [] : (selected ? [.isButton, .isSelected] : .isButton))
            if let onPlace {
                Button(action: onPlace) {
                    HStack(spacing: DS.Spacing.xs) {
                        Image(systemName: "tree.fill")
                            .dsGlyph(DS.Glyph.sm, weight: .semibold)
                            .accessibilityHidden(true)
                        Text(L10n.t("مكانه في الشجرة", "His place in the tree"))
                            .dsFont(.chip)
                    }
                    .foregroundColor(DS.Color.textOnPrimary)
                    .frame(maxWidth: .infinity, minHeight: DSBox.buttonHeightCompact)
                    .background(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous).fill(DS.Color.primaryFill))
                    .contentShape(Rectangle())
                }
                .buttonStyle(DSScaleButtonStyle())
            }
        }
            .padding(DS.Spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(selected ? DS.Color.success.opacity(DS.Opacity.tintFillFaint) : DS.Color.surface))
            .overlay(shape.strokeBorder(selected ? DS.Color.successFill : DS.Color.cardBorder,
                                        lineWidth: selected ? DS.Border.widthBold : DS.Border.width))
            .opacity(locked ? DS.Opacity.disabled : 1)
            .animation(reduceMotion ? DSMotion.fade : DSMotion.tap, value: selected)
    }

    private var radio: some View {
        Image(systemName: selected ? "largecircle.fill.circle" : "circle")
            .dsGlyph(DS.Glyph.xl, weight: .regular)
            .foregroundColor(selected ? DS.Color.successFill : DS.Color.cardBorderStrong)
            .accessibilityHidden(true)
    }

    /// الاسم كما هو، والكلمة المختلفة عن اسم المتقدّم بالأحمر
    private var nameText: some View {
        candidate.name.words.enumerated().reduce(Text(verbatim: "")) { acc, item in
            let (i, w) = item
            return acc + Text(verbatim: (i > 0 ? " " : "") + w.text)
                .foregroundColor(w.differs ? DS.Color.error : DS.Color.textPrimary)
        }
        .dsFont(.rowTitle).fontWeight(.semibold)
        .lineLimit(2)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func chip(_ c: JoinLinkChip) -> some View {
        let (fg, bg): (Color, Color) = {
            switch c.tone {
            case .green: return (DS.Color.success, DS.Color.success.opacity(DS.Opacity.tintFill))
            case .amber: return (DS.Color.warning, DS.Color.warning.opacity(DS.Opacity.tintFill))
            case .red: return (DS.Color.error, DS.Color.error.opacity(DS.Opacity.tintFill))
            case .grey: return (DS.Color.textSecondary, DS.Color.fieldFill)
            case .solidGreen: return (DS.Color.textOnPrimary, DS.Color.successFill)
            case .solidAmber: return (DS.Color.textOnPrimary, DS.Color.warningFill)
            }
        }()
        return Text(c.text)
            .dsFont(.caption)
            .monospacedDigit()
            .lineLimit(1)
            .foregroundColor(fg)
            .padding(.horizontal, DS.Spacing.sm)
            .padding(.vertical, DS.Spacing.xxs)
            .background(Capsule().fill(bg))
    }

    private var spoken: String {
        var parts = [candidate.spokenName]
        if let a = candidate.name.applicantAtFirstDiff { parts.append(L10n.t("المتقدّم: \(a)", "Applicant: \(a)")) }
        parts += candidate.chips.map(\.text)
        if let r = candidate.lockReason { parts.append(r) }
        return parts.joined(separator: "، ")
    }
}

// MARK: - «ابحث في الشجرة يدوياً»

struct JoinLinkManualRow: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: DS.Spacing.sm) {
                Image(systemName: "magnifyingglass")
                    .dsGlyph(DS.Glyph.md, weight: .semibold)
                    .accessibilityHidden(true)
                Text(L10n.t("ابحث في الشجرة يدوياً", "Search the tree manually"))
                    .dsFont(.chip)
                Spacer(minLength: 0)
            }
            .foregroundColor(DS.Color.info)
            .padding(.horizontal, DS.Spacing.md)
            .frame(maxWidth: .infinity, minHeight: DS.Icon.tapTarget)
            .overlay(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
                .strokeBorder(DS.Color.cardBorderStrong.opacity(DS.Opacity.selectedStroke),
                              style: StrokeStyle(lineWidth: DS.Border.widthBold, dash: [DS.Spacing.xsm, DS.Spacing.xs])))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - الأسفل الثابت

struct JoinLinkFooter: View {
    let summary: Text?
    let rejectEnabled: Bool
    let primaryTitle: String
    /// أخضر منفّذ؛ false = كحلي («التالي»)
    let primaryGreen: Bool
    let primaryEnabled: Bool
    let busy: Bool
    let links: [(title: String, action: () -> Void)]
    let onReject: (() -> Void)?
    let onPrimary: () -> Void

    var body: some View {
        VStack(spacing: DS.Spacing.sm) {
            summary?
                .dsFont(.caption)
                .foregroundColor(DS.Color.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: DS.Spacing.sm) {
                if let onReject {
                    Button(action: onReject) {
                        // أضيق من الزرّ الرئيسي (العيّنة)
                        AdminBoxActionFace(title: L10n.t("رفض مع سبب", "Reject with reason"), style: .reject, fills: false)
                    }
                    .buttonStyle(DSPressStyle())
                    .disabled(!rejectEnabled || busy)
                    .layoutPriority(0)
                }
                DSButton(primaryTitle, tint: primaryGreen && primaryEnabled ? DS.Color.success : nil, isLoading: busy, action: onPrimary)
                    .disabled(!primaryEnabled || busy)
                    .layoutPriority(1)
                    .frame(maxWidth: .infinity)
            }
            if !links.isEmpty {
                HStack(spacing: DS.Spacing.xl) {
                    ForEach(Array(links.enumerated()), id: \.offset) { _, l in
                        Button(action: l.action) {
                            Text(l.title)
                                .dsFont(.chip)
                                .foregroundColor(DS.Color.info)
                                .frame(minHeight: DS.Icon.tapTarget)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(busy)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, DS.Spacing.lg)
        .padding(.top, DS.Spacing.sm)
        .padding(.bottom, DS.Spacing.sm)
        .background(DS.Color.surface)
        .overlay(alignment: .top) { Rectangle().fill(DS.Color.cardBorder).frame(height: DS.Border.width) }
    }
}

// MARK: - تأكيد «عضو جديد» (العيّنة: الشاشة ٤)

struct JoinNewMemberConfirm: View {
    var title: String = L10n.t("إضافة عضو جديد؟", "Add a new member?")
    let subtitle: String
    let sentence: Text
    let under: String?
    /// تنبيه كهرماني يُكرَّر داخل التأكيد (تطابق غير أكيد)
    var warning: String? = nil
    /// مربّع الأيقونة: تحذير كهرماني، أو رابط ذهبي («تأكيد الربط» بلا تنبيه)
    var linkIcon: Bool = false
    var confirmTitle: String = L10n.t("نعم، أضفه عضواً جديداً", "Yes, add as new member")
    let onBack: () -> Void
    let onConfirm: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: DS.Spacing.md) {
                Group {
                    if linkIcon {
                        Image(systemName: "link")
                            .dsGlyph(DS.Glyph.lg, weight: .semibold)
                            .foregroundStyle(DS.Color.gradientBand)
                            .frame(width: DS.Icon.rowLarge, height: DS.Icon.rowLarge)
                            .background(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous).fill(DS.Color.accentLight))
                    } else {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .dsGlyph(DS.Glyph.lg, weight: .semibold)
                            .foregroundColor(DS.Color.textOnPrimary)
                            .frame(width: DS.Icon.rowLarge, height: DS.Icon.rowLarge)
                            .background(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous).fill(DS.Color.warningFill))
                    }
                }
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(title)
                        .dsFont(.headline)
                        .foregroundColor(DS.Color.textOnPrimary)
                    Text(subtitle)
                        .dsFont(.caption)
                        .foregroundColor(DS.Color.headerSubtitle)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
            }
            .padding(DS.Spacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DS.Color.gradientBand)
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                sentence
                    .dsFont(.body)
                    .foregroundColor(DS.Color.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                if let warning {
                    DSNoteCard(warning, icon: "exclamationmark.triangle.fill", tint: DS.Color.warning)
                }
                if let under {
                    Text(L10n.t("سيُضاف تحت: \(under)", "Will be added under: \(under)"))
                        .dsFont(.caption)
                        .foregroundColor(DS.Color.textTertiary)
                }
            }
            .padding(DS.Spacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: DS.Spacing.sm) {
                // «رجوع» على قدر كلمته، والأخضر يأخذ الباقي (العيّنة: الشاشة ٤)
                Button(action: onBack) {
                    AdminBoxActionFace(title: L10n.t("رجوع", "Back"), style: .plain, fills: false)
                }
                .buttonStyle(DSPressStyle())
                DSButton(confirmTitle, tint: DS.Color.success, action: onConfirm)
                    .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, DS.Spacing.lg)
            .padding(.bottom, DS.Spacing.lg)
        }
        .background(DS.Color.surface)
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.xl, style: .continuous))
        .dsCardShadow()
        .padding(.horizontal, DS.Spacing.lg)
    }
}


// MARK: - الشجرة المصغّرة («مكانه في الشجرة» · «أين سيُضاف») — بلا صور، ثلاثة أجيال فوقه وإخوته

struct JoinMiniNode: Identifiable, Equatable {
    enum Style: Equatable { case faded, normal, differs, target, newMember }
    let id: String
    let name: String
    let caption: String
    let style: Style
}

struct JoinMiniTree: View {
    /// من الأعلى للأسفل: جدّ الأب · الجد · الأب
    let ancestors: [JoinMiniNode]
    /// الصفّ الأخير: السجلّ (أو العضو الجديد) وإخوته
    let row: [JoinMiniNode]
    let legend: [(style: JoinMiniNode.Style, text: String)]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(ancestors) { n in
                node(n)
                connector
            }
            if row.count > 1 {
                Rectangle().fill(DS.Color.cardBorderStrong.opacity(DS.Opacity.selectedStroke))
                    .frame(height: DS.Border.width)
                    .padding(.horizontal, DS.Spacing.xxl)
            }
            DSChipFlow(spacing: DS.Spacing.sm) {
                ForEach(row) { node($0) }
            }
            .padding(.top, row.count > 1 ? DS.Spacing.sm : 0)
            if !legend.isEmpty {
                HStack(spacing: DS.Spacing.md) {
                    ForEach(Array(legend.enumerated()), id: \.offset) { _, l in
                        HStack(spacing: DS.Spacing.xs) {
                            RoundedRectangle(cornerRadius: DS.Spacing.xxs, style: .continuous)
                                .strokeBorder(stroke(l.style), style: strokeStyle(l.style))
                                .frame(width: DS.Glyph.sm, height: DS.Glyph.sm)
                            Text(l.text).dsFont(.caption).foregroundColor(DS.Color.textTertiary)
                        }
                    }
                }
                .padding(.top, DS.Spacing.md)
            }
        }
        .padding(DS.Spacing.md)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous).fill(DS.Color.fieldFill))
        .accessibilityElement(children: .contain)
    }

    private var connector: some View {
        Rectangle().fill(DS.Color.cardBorderStrong.opacity(DS.Opacity.selectedStroke))
            .frame(width: DS.Border.width, height: DS.Spacing.md)
    }

    private func stroke(_ s: JoinMiniNode.Style) -> Color {
        switch s {
        case .faded: return DS.Color.cardBorder
        case .normal: return DS.Color.cardBorder
        case .differs: return DS.Color.error
        case .target: return DS.Color.accentLight
        case .newMember: return DS.Color.success
        }
    }

    private func strokeStyle(_ s: JoinMiniNode.Style) -> StrokeStyle {
        switch s {
        case .newMember: return StrokeStyle(lineWidth: DS.Border.widthBold, dash: [DS.Spacing.xs, DS.Spacing.xxs])
        case .differs, .target: return StrokeStyle(lineWidth: DS.Border.widthBold)
        default: return StrokeStyle(lineWidth: DS.Border.width)
        }
    }

    private func node(_ n: JoinMiniNode) -> some View {
        let shape = RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
        return VStack(spacing: DS.Spacing.xxs) {
            Text(verbatim: n.name)
                .dsFont(.sectionTitle)
                .foregroundColor(n.style == .faded ? DS.Color.textTertiary
                                 : n.style == .newMember ? DS.Color.success : DS.Color.textPrimary)
                .lineLimit(1)
            Text(verbatim: n.caption)
                .dsFont(.caption)
                .foregroundColor(n.style == .differs ? DS.Color.error : DS.Color.textTertiary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, DS.Spacing.md)
        .padding(.vertical, DS.Spacing.xsm)
        .frame(minWidth: DS.Icon.memberHero * 0.6)
        .background(shape.fill(n.style == .target ? DS.Color.accentLight.opacity(DS.Opacity.tintFill)
                               : n.style == .newMember ? DS.Color.success.opacity(DS.Opacity.tintFillFaint) : DS.Color.surface))
        .overlay(shape.strokeBorder(stroke(n.style), style: strokeStyle(n.style)))
        .accessibilityElement(children: .combine)
    }
}
