import SwiftUI

// MARK: - مربّع «ربط بالشجرة» — الشكل المعتمد (المالك ٢٠٢٦-١١-٢٩، inbox-fix/link-box.png)
//
// مربّع بالمنتصف بارتفاع ثابت، رأس كحلي (مربّع ذهبي + «ربط بالشجرة» + «طلب انضمام · من العائلة») بزرّ ✕ ثابت، شريطا خطوتين
// ذهبيان «البيانات · الربط»، الوسط يتمرّر، والأسفل ثابت: سطر «ماذا سيحدث» + «رفض مع سبب» + الزرّ الرئيسي + رابطان.
// المرشّح: الاسم كما هو والكلمة المختلفة عن اسم المتقدّم بالأحمر (بلا «بن» ولا ✓/✗) وتحته «المتقدّم: …»، وحقائق قصيرة.
// خطوتا الرجل في طلب «من العائلة» فقط — الأنثى والخارج واستكمال التسجيل بالمربّع السابق.

/// مقارنة المرشّح بالمتقدّم — نفس طريقة الأندرويد (`JoinMatchTiers.withLineage`): الاسم الأول من سجلّه، والأب والجد وجدّ
/// الأب من روابط الآباء في الشجرة (`father_id`) أمام الاسم الثاني والثالث والرابع الذي كتبه المتقدّم. المفاتيح
/// `NameMatcher.linkKey` (تطبيع الهمزة والتاء المربوطة و«ال» والمسافات، و«بن/ابن/بنت» تُسقط) كبحث السيرفر بالاسم.
/// «أكيد» = الاسم الأول والأب والجد كلّها معروفة ومتطابقة، والميلاد لا يفرق أكثر من سنتين حين يُعرف للطرفين.
enum JoinNameCompare {
    struct Word: Equatable {
        let text: String
        let differs: Bool
    }

    /// خطوة نسب: اسم الأب/الجد/جدّ الأب في الشجرة أمام ما كتبه المتقدّم
    struct Step: Equatable {
        let name: String
        let ok: Bool
        let expected: String
    }

    struct Result: Equatable {
        /// الاسم كما هو، والكلمة المقابلة لموضع مختلف بالأحمر
        let words: [Word]
        /// كلمة المتقدّم في أول موضع مختلف — «المتقدّم: عبدالله»
        let applicantAtFirstDiff: String?
        let firstSame: Bool
        let steps: [Step]
        /// سنة ميلاده ناقص سنة المتقدّم — nil إن جُهلت إحداهما
        let birthGap: Int?

        var firstDiffers: Bool { !firstSame }
        var birthDiffers: Bool { (birthGap.map(abs) ?? 0) > 2 }
        /// الأب والجد معروفان من الشجرة ومطابقان
        var fatherAndGrandfatherSame: Bool { steps.count >= 2 && steps[0].ok && steps[1].ok }
        /// «الأب والجد مطابقان»: الاسم الأول نفسه وكل ما قورن من النسب مطابق
        var lineageMatches: Bool { firstSame && !steps.isEmpty && steps.allSatisfy(\.ok) }
        /// تطابق أكيد — وحده يُختار مسبقاً
        var sure: Bool { firstSame && fatherAndGrandfatherSame && !birthDiffers }
    }

    /// أسماء المتقدّم المكتوبة (بلا الروابط والعائلة) — مثل `_applicantParts` في الأندرويد
    static func typedWords(_ applicant: FamilyMember) -> [String] {
        let noise = NameMatcher.linkNoise(applicant.familyName)
        let chain = NameMatcher.linkChain(applicant.nameUnits, noise: noise)
        let shown = applicant.nameUnits.filter { !NameMatcher.linkKey($0).isEmpty }
        return Array(shown.prefix(chain.count))
    }

    static func compare(_ candidate: FamilyMember, applicant: FamilyMember,
                        member lookup: (UUID) -> FamilyMember?) -> Result {
        compare(name: candidate.fullName, family: candidate.familyName, own: candidate.nameUnits.first ?? candidate.firstName,
                fatherId: candidate.fatherId, birth: candidate.birthDate, applicant: applicant, member: lookup)
    }

    /// `fatherId` nil = بلا روابط (اسم محفوظ لسجلّ لم يعد في الشجرة) — الاسم الأول وحده
    static func compare(name: String, family: String?, own: String, fatherId: UUID?, birth: String?,
                        applicant: FamilyMember, member lookup: (UUID) -> FamilyMember?) -> Result {
        let typed = typedWords(applicant)
        let key = NameMatcher.linkKey
        let firstSame = !typed.isEmpty && key(own) == key(typed[0])
        var steps: [Step] = []
        var next = fatherId
        for i in 0..<3 {
            guard i + 1 < typed.count, let fid = next, let f = lookup(fid) else { break }
            let n = (f.nameUnits.first ?? f.firstName).trimmingCharacters(in: .whitespaces)
            guard !n.isEmpty else { break }
            steps.append(Step(name: n, ok: key(n) == key(typed[i + 1]), expected: typed[i + 1]))
            next = f.fatherId
        }
        // الكلمة الحمراء: موضع الاسم الأول وموضع كل خطوة مختلفة، بين كلمات الاسم ذات المفتاح (بلا «بن» ولا العائلة)
        var diffPositions = Set<Int>()
        if !firstSame { diffPositions.insert(0) }
        for (i, st) in steps.enumerated() where !st.ok { diffPositions.insert(i + 1) }
        let noise = NameMatcher.linkNoise(applicant.familyName).union(family.map { [key($0)] } ?? [])
        var words: [Word] = []
        var pos = 0
        for w in AdminJoinBoxRules.displayWords(name) {
            let k = key(w)
            guard !k.isEmpty, !noise.contains(k) else { words.append(Word(text: w, differs: false)); continue }
            words.append(Word(text: w, differs: diffPositions.contains(pos)))
            pos += 1
        }
        let firstDiff: String? = !firstSame ? typed.first : steps.first(where: { !$0.ok })?.expected
        let gap: Int? = {
            guard let a = JoinMatchTiers.year(applicant.birthDate).flatMap({ Int($0) }),
                  let b = JoinMatchTiers.year(birth).flatMap({ Int($0) }) else { return nil }
            return b - a
        }()
        return Result(words: words, applicantAtFirstDiff: firstDiff, firstSame: firstSame, steps: steps, birthGap: gap)
    }

    /// عدد السنين بالجمع العربي الصحيح: «سنة» · «سنتين» · «3 سنوات» (٣–١٠) · «11 سنة» (١١ فأكثر)
    static func years(_ n: Int) -> String {
        switch n {
        case 1: return "سنة"
        case 2: return "سنتين"
        case 3...10: return "\(n) سنوات"
        default: return "\(n) سنة"
        }
    }

    /// «بسنة» · «بسنتين» · «بـ 9 سنوات» — بعد «أكبر/أصغر/بفرق»
    static func byYears(_ n: Int) -> String {
        n <= 2 ? "ب" + years(n) : "بـ " + years(n)
    }

    /// «خالد عبدالله سالم» — أول ثلاثة أسماء بلا العائلة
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
    /// خطوات بعدد آخر («✓ البيانات · ٢ الأب · ٣ التأكيد») — nil = البيانات والربط
    var stepLabels: [String]? = nil
    var stepIndex: Int = 0
    /// مربّع الأيقونة: رابط (الربط) أو شخص («بنت جديدة»)
    var icon: String = "link"
    /// نصّ الخطوة الأولى وهي الحالية — nil = «١ البيانات — راجع الطلب» (الأنثى «من العائلة»: «١ البيانات»، العيّنة ٠٢أ)
    var firstLabel: String? = nil
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            HStack(spacing: DS.Spacing.md) {
                Image(systemName: icon)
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
            if let labels = stepLabels {
                VStack(spacing: DS.Spacing.xs) {
                    HStack(spacing: DS.Spacing.xsm) {
                        ForEach(labels.indices, id: \.self) { i in
                            bar(i == stepIndex ? .on : i < stepIndex ? .done : .off)
                        }
                    }
                    HStack(spacing: DS.Spacing.xsm) {
                        ForEach(labels.indices, id: \.self) { i in
                            label(labels[i], current: i == stepIndex)
                                .frame(maxWidth: .infinity, alignment: i == 0 ? .leading : (i == labels.count - 1 ? .trailing : .center))
                        }
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L10n.t("الخطوة \(stepIndex + 1) من \(labels.count)", "Step \(stepIndex + 1) of \(labels.count)"))
            } else {
            VStack(spacing: DS.Spacing.xs) {
                HStack(spacing: DS.Spacing.xsm) {
                    bar(step == 0 ? .on : .done)
                    bar(step == 1 ? .on : .off)
                }
                HStack {
                    label(step == 0 ? (firstLabel ?? L10n.t("١ البيانات — راجع الطلب", "1 Details — review")) : L10n.t("✓ البيانات", "✓ Details"),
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
    var female: Bool = false
    /// رابط في طرف البطاقة («تغيير» — الأب الذي اختارته، العيّنة ٠٢ب)
    var trailing: (title: String, action: () -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            header
            if let phone, !phone.isEmpty {
                JoinContactButtons(phone: phone)
                Text(female ? L10n.t("غير متأكد؟ تواصل معها واسألها عن أبيها وجدّها قبل الربط.",
                                     "Not sure? Contact her and ask about her father and grandfather before linking.")
                            : L10n.t("غير متأكد؟ تواصل معه واسأله عن أبيه وجدّه قبل الربط.",
                                     "Not sure? Contact him and ask about his father and grandfather before linking."))
                    .dsFont(.caption)
                    .foregroundColor(DS.Color.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(DS.Spacing.md)
        .background(RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous).fill(DS.Color.fieldFill))
    }

    private var header: some View {
        HStack(spacing: DS.Spacing.md) {
            DSMemberAvatar(name: name, avatarUrl: nil, size: DS.Icon.avatar, roleColor: female ? DS.Color.female : DS.Color.brand)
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
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            // الاسم والسطر يأخذان العرض كله (لا يلتفّ الاسم بجانب «تغيير»)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let trailing {
                Button(action: trailing.action) {
                    Text(trailing.title)
                        .dsFont(.chip)
                        .foregroundColor(DS.Color.info)
                        .frame(minWidth: DS.Icon.tapTarget, minHeight: DS.Icon.tapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// «اتصال» · «واتساب» بالمساعدات نفسها (`KuwaitPhone.telURL`/`whatsappURL`) — زرّان متساويان
struct JoinContactButtons: View {
    let phone: String

    var body: some View {
        HStack(spacing: DS.Spacing.sm) {
            if let tel = KuwaitPhone.telURL(phone) {
                contact(L10n.t("اتصال", "Call"), icon: "phone.fill", tint: DS.Color.sea) { UIApplication.shared.open(tel) }
            }
            if let wa = KuwaitPhone.whatsappURL(phone) {
                contact(L10n.t("واتساب", "WhatsApp"), icon: "message.fill", tint: DS.Color.palm) { UIApplication.shared.open(wa) }
            }
        }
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
}

// MARK: - بطاقة المرشّح

struct JoinLinkCandidateCard: View {
    let candidate: JoinLinkCandidate
    let selected: Bool
    let onTap: () -> Void
    /// «مكانه في الشجرة» — زرّ كحلي ممتلئ بعرض البطاقة
    var onPlace: (() -> Void)? = nil
    var female: Bool = false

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
                        Text(female ? L10n.t("المتقدّمة: \(a)", "Applicant: \(a)") : L10n.t("المتقدّم: \(a)", "Applicant: \(a)"))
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
                        Text(female ? L10n.t("مكانها في الشجرة", "Her place in the tree") : L10n.t("مكانه في الشجرة", "His place in the tree"))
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

    private func chip(_ c: JoinLinkChip) -> some View { JoinLinkChipView(chip: c) }

    private var spoken: String {
        var parts = [candidate.spokenName]
        if let a = candidate.name.applicantAtFirstDiff { parts.append(L10n.t("المتقدّم: \(a)", "Applicant: \(a)")) }
        parts += candidate.chips.map(\.text)
        if let r = candidate.lockReason { parts.append(r) }
        return parts.joined(separator: "، ")
    }
}

/// شريحة حقيقة قصيرة بلونها — بطاقة المرشّح وكتلة «الأب الذي اختارته» (العيّنة ٠٢أ)
struct JoinLinkChipView: View {
    let chip: JoinLinkChip

    var body: some View {
        let c = chip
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
}

// MARK: - «ابحث في الشجرة يدوياً»

struct JoinLinkManualRow: View {
    var title: String = L10n.t("ابحث في الشجرة يدوياً", "Search the tree manually")
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: DS.Spacing.sm) {
                Image(systemName: "magnifyingglass")
                    .dsGlyph(DS.Glyph.md, weight: .semibold)
                    .accessibilityHidden(true)
                Text(title)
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
    /// رمز الزرّ الرئيسي («تأكيد الربط» برابط — العيّنة ٠٢ب)
    var primaryIcon: String? = nil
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
                    .fixedSize()
                }
                if primaryEnabled {
                    DSButton(primaryTitle, icon: primaryIcon, tint: primaryGreen ? DS.Color.success : nil, isLoading: busy, action: onPrimary)
                        .disabled(busy)
                        .layoutPriority(1)
                        .frame(maxWidth: .infinity)
                } else {
                    // معطّل = رمادي محايد صريح، لا أخضر باهت (المنتقد ٢٠٢٦-١١-٢٩)
                    Text(primaryTitle)
                        .dsFont(.button)
                        .foregroundColor(DS.Color.textOnPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(DSBox.buttonLabelMinScale)
                        .padding(.horizontal, DS.Spacing.lg)
                        .frame(maxWidth: .infinity, minHeight: DSBox.buttonHeight)
                        .background(DSBox.buttonShape.fill(DS.Color.textTertiary.opacity(DS.Opacity.disabled)))
                        .layoutPriority(1)
                        .accessibilityAddTraits(.isButton)
                        .accessibilityHint(L10n.t("غير متاح", "Unavailable"))
                }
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
    /// سطر صغير رمادي تحت الجملة (تذكير)
    var footnote: String? = nil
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
                if let footnote {
                    Text(footnote)
                        .dsFont(.caption)
                        .foregroundColor(DS.Color.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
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
            // الصفّ في الوسط حين يتّسع، وإلا يلتفّ
            ViewThatFits(in: .horizontal) {
                HStack(spacing: DS.Spacing.sm) { ForEach(row) { node($0) } }
                DSChipFlow(spacing: DS.Spacing.sm) { ForEach(row) { node($0) } }
            }
            .frame(maxWidth: .infinity)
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


// MARK: - أسفل بزرّين بلا «رفض» («بنت جديدة»: رجوع/ربط بها + التالي/إضافة)

struct JoinStepFooter: View {
    let summary: Text?
    let leadingTitle: String
    /// إطار كحلي («ربط بها») بدل الرمادي («رجوع»)
    var leadingOutline: Bool = false
    let onLeading: () -> Void
    let primaryTitle: String
    let primaryGreen: Bool
    let primaryEnabled: Bool
    let busy: Bool
    var links: [(title: String, action: () -> Void)] = []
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
                Button(action: onLeading) {
                    if leadingOutline {
                        Text(leadingTitle)
                            .dsFont(.button)
                            .foregroundColor(DS.Color.primary)
                            .padding(.horizontal, DS.Spacing.lg)
                            .frame(minHeight: DSBox.buttonHeight)
                            .overlay(DSBox.buttonShape.strokeBorder(DS.Color.primary, lineWidth: DS.Border.widthBold))
                            .contentShape(DSBox.buttonShape)
                    } else {
                        AdminBoxActionFace(title: leadingTitle, style: .plain, fills: false)
                    }
                }
                .buttonStyle(DSPressStyle())
                .disabled(busy)
                .fixedSize()
                if primaryEnabled {
                    DSButton(primaryTitle, tint: primaryGreen ? DS.Color.success : nil, isLoading: busy, action: onPrimary)
                        .disabled(busy)
                        .frame(maxWidth: .infinity)
                } else {
                    Text(primaryTitle)
                        .dsFont(.button)
                        .foregroundColor(DS.Color.textOnPrimary)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, minHeight: DSBox.buttonHeight)
                        .background(DSBox.buttonShape.fill(DS.Color.textTertiary.opacity(DS.Opacity.disabled)))
                }
            }
            if !links.isEmpty {
                HStack(spacing: DS.Spacing.xl) {
                    ForEach(Array(links.enumerated()), id: \.offset) { _, l in
                        Button(action: l.action) {
                            Text(l.title).dsFont(.chip).foregroundColor(DS.Color.info)
                                .frame(minHeight: DS.Icon.tapTarget).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, DS.Spacing.lg)
        .padding(.vertical, DS.Spacing.sm)
        .background(DS.Color.surface)
        .overlay(alignment: .top) { Rectangle().fill(DS.Color.cardBorder).frame(height: DS.Border.width) }
    }
}

// MARK: - «تمت الإضافة» (new-daughter.png الشاشة ٤)

struct JoinAddedResult: View {
    let subtitle: String
    let sentence: Text
    let onOpenTree: () -> Void
    let onNext: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: DS.Spacing.md) {
                Image(systemName: "checkmark")
                    .dsGlyph(DS.Glyph.lg, weight: .bold)
                    .foregroundColor(DS.Color.successFill)
                    .frame(width: DS.Icon.rowLarge, height: DS.Icon.rowLarge)
                    .background(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous).fill(DS.Color.textOnPrimary))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(L10n.t("تمت الإضافة", "Added")).dsFont(.headline).foregroundColor(DS.Color.textOnPrimary)
                    Text(subtitle).dsFont(.caption).foregroundColor(DS.Color.textOnPrimary.opacity(DS.Opacity.selectedStroke + DS.Opacity.tintStroke))
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
            }
            .padding(DS.Spacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DS.Color.successFill)
            sentence
                .dsFont(.body)
                .foregroundColor(DS.Color.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(DS.Spacing.lg)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: DS.Spacing.sm) {
                Button(action: onOpenTree) {
                    AdminBoxActionFace(title: L10n.t("فتح في شجرة النساء", "Open in the women's tree"), style: .plain)
                }
                .buttonStyle(DSPressStyle())
                Button(action: onNext) {
                    AdminBoxActionFace(title: L10n.t("الطلب التالي", "Next request"), style: .primary)
                }
                .buttonStyle(DSPressStyle())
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
