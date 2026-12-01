import SwiftUI

// MARK: - «الطلبات» في شجرة النساء — الشكل «أ» (قرار المالك ٢٠٢٦-١١-١٧)
//
// قسم واحد بتسع خانات دائرية خفيفة: أبناء · الزوج · أم · أخت · تعديل اسم · تعديل ميلاد · تسجيل وفاة · طلب آخر · حذف.
// الألوان: الإضافة أخضر، تعديل البيانات كحلي، الوفاة رمادي، الحذف أحمر — ونقطة ذهبية على الطلبات الجديدة.
// ثلاث في السطر، والسطر الأخير الناقص في الوسط (لا خانة يتيمة على الطرف). بلا «إضافة صورة» (لا صور للإناث).

/// طلبات تعديل البيانات — تُنفَّذ عند القبول (`private.apply_women_request`) عدا «طلب آخر» اليدوي.
/// «تاريخ وفاة» للمتوفّاة = نوع `deceased` نفسه بالتاريخ (توحيد ٢٠٢٦-١١-٣٠)، و«إخفاء من الشجرة» = `delete` الذي صار
/// إخفاءً على السيرفر (20261130230000) — الأسماء من `MemberCardLogic.requestTitle` الواحدة للشجرتين
enum WomanEditRequest: String, Identifiable {
    case editName, editBirth, deceased, deathDate, other, delete
    var id: String { rawValue }

    var title: String { MemberCardLogic.requestTitle("req." + rawValue) }
    /// عنوان مربّع الطلب وسطره في «الوارد» (بالعربية دائماً — بيانات تقرؤها الإدارة)
    var sourceTitle: String {
        switch self {
        case .editName: return "طلب تعديل اسم"
        case .editBirth: return "طلب تعديل تاريخ الميلاد"
        case .deceased: return "طلب تسجيل وفاة"
        case .deathDate: return "طلب إضافة تاريخ وفاة"
        case .other: return "طلب آخر"
        case .delete: return "طلب إخفاء من الشجرة"
        }
    }
    var boxTitle: String {
        switch self {
        case .editName: return L10n.t("طلب تعديل اسم", "Request a name change")
        case .editBirth: return L10n.t("طلب تعديل تاريخ الميلاد", "Request a birth date change")
        case .deceased: return L10n.t("طلب تسجيل وفاة", "Request recording a death")
        case .deathDate: return L10n.t("طلب إضافة تاريخ وفاة", "Request adding a death date")
        case .other: return L10n.t("طلب آخر", "Other request")
        case .delete: return L10n.t("طلب إخفاء من الشجرة", "Request hiding from the tree")
        }
    }
    /// أيقونات طلبات شجرة العائلة نفسها (`TreeEditAction.iconName`) — تصميم واحد في الشجرتين
    var icon: String {
        switch self {
        case .editName: return TreeEditAction.editName.iconName
        case .editBirth: return TreeEditAction.editBirth.iconName
        case .deceased: return TreeEditAction.deceased.iconName
        case .deathDate: return TreeEditAction.addDeathDate.iconName
        case .other: return TreeEditAction.other.iconName
        case .delete: return "eye.slash"   // الإخفاء — رمز شجرة العائلة نفسه
        }
    }
}

/// لون الخانة الدائرية حسب نوعها
enum WomenRequestTint {
    case add, edit, death, delete
    var color: Color {
        switch self {
        case .add: return DSMemberKit.addTint
        case .edit: return DS.Color.actionNavy
        case .death: return DS.Color.textSecondary
        case .delete: return DS.Color.error
        }
    }
}

/// خانة دائرية خفيفة: دائرة بلون خفيف وأيقونة بلونها، والاسم تحتها — ونقطة ذهبية للجديد
struct WomenRequestCircle: View {
    let title: String
    let icon: String
    let tint: WomenRequestTint
    /// السطر الفرعي تحت الاسم — لمن الطلب
    var subtitle: String? = nil
    var isNew: Bool = false
    var hint: String? = nil
    let action: () -> Void

    // مقاسات نظام التصميم الموحّد: الدائرة بمقاس الزر العائم، والرمز `DS.Glyph.xxl`
    @ScaledMetric(relativeTo: .body) private var circle: CGFloat = DS.Icon.floatingButton

    var body: some View {
        Button(action: action) {
            VStack(spacing: DS.Spacing.xs) {
                ZStack {
                    Circle().fill(tint.color.opacity(DS.Opacity.tintFill))
                    Circle().strokeBorder(tint.color.opacity(DS.Opacity.fieldStroke), lineWidth: DS.Border.width)
                    Image(systemName: icon)
                        .dsGlyph(DS.Glyph.xxl, weight: .semibold)
                        .foregroundStyle(tint.color)
                }
                .frame(width: circle, height: circle)
                .overlay(alignment: .topTrailing) {
                    if isNew {
                        Circle().fill(DS.Color.goldDot)
                            .frame(width: DS.Icon.onlineDot, height: DS.Icon.onlineDot)
                            .overlay(Circle().strokeBorder(DS.Color.background, lineWidth: DS.Border.widthBold))
                            .offset(x: -DS.Spacing.xxs, y: DS.Spacing.xxs)
                            .accessibilityHidden(true)
                    }
                }
                Text(title)
                    .dsFont(.chip)
                    .foregroundStyle(tint == .delete ? DS.Color.error : DS.Color.textPrimary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if let subtitle {
                    Text(subtitle)
                        .dsFont(.micro)
                        .foregroundStyle(DS.Color.textTertiary)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, DS.Spacing.xs)
            .contentShape(Rectangle())
        }
        .buttonStyle(DSScaleButtonStyle())
        .accessibilityLabel(title)
        .accessibilityHint(hint ?? "")
    }
}

/// شبكة الخانات: ثلاث في السطر، والسطر الأخير الناقص في الوسط
struct WomenRequestCircleGrid: Layout {
    var columns: Int = 3
    var spacing: CGFloat = DS.Spacing.sm

    private func cellWidth(_ width: CGFloat) -> CGFloat {
        max(0, (width - spacing * CGFloat(columns - 1)) / CGFloat(columns))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        let w = cellWidth(width)
        var height: CGFloat = 0
        for start in stride(from: 0, to: subviews.count, by: columns) {
            let row = subviews[start..<min(start + columns, subviews.count)]
            let h = row.map { $0.sizeThatFits(ProposedViewSize(width: w, height: nil)).height }.max() ?? 0
            height += h + (start == 0 ? 0 : spacing)
        }
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let w = cellWidth(bounds.width)
        var y = bounds.minY
        for start in stride(from: 0, to: subviews.count, by: columns) {
            let row = Array(subviews[start..<min(start + columns, subviews.count)])
            let h = row.map { $0.sizeThatFits(ProposedViewSize(width: w, height: nil)).height }.max() ?? 0
            let rowWidth = CGFloat(row.count) * w + CGFloat(row.count - 1) * spacing
            // RTL/LTR: الشبكة في الوسط فالسطر الناقص متوسّط في الاتجاهين
            var x = bounds.minX + (bounds.width - rowWidth) / 2
            for view in row {
                view.place(at: CGPoint(x: x, y: y), anchor: .topLeading,
                           proposal: ProposedViewSize(width: w, height: h))
                x += w + spacing
            }
            y += h + spacing
        }
    }
}

/// القيمة المنظّمة لطلب التعديل (للتنفيذ التلقائي): الاسم الجديد، أو التاريخ YYYY-MM-DD
struct WomanEditValue {
    var name: String? = nil
    var date: String? = nil
}

/// مربّع طلب تعديل واحد — الحقل حسب النوع، ثم ملاحظة اختيارية؛ يُرسل أسطر الطلب للإدارة
struct WomanEditRequestBox: View {
    let kind: WomanEditRequest
    let womanName: String
    let currentFirstName: String
    /// «تاريخ وفاة»: التاريخ المسجّل (YYYY-MM-DD) يبدأ به المنتقي بدل اليوم — nil = اليوم
    var currentDeathDate: String? = nil
    let isBusy: Bool
    let onSend: (_ lines: [String], _ value: WomanEditValue) -> Void
    let onCancel: () -> Void

    @State private var text = ""
    @State private var date = Date()
    @State private var hasDate = false
    @State private var notes = ""

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var trimmedNotes: String { notes.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var canSend: Bool {
        switch kind {
        case .editName, .other: return !trimmed.isEmpty
        case .editBirth: return hasDate
        case .deathDate: return true   // التاريخ مطلوب ومختار دائماً (بلا مفتاح)
        case .deceased, .delete: return true
        }
    }

    private var tint: Color {
        switch kind {
        case .deceased, .deathDate: return DS.Color.textSecondary
        case .delete: return DS.Color.error
        default: return DS.Color.actionNavy
        }
    }

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    var body: some View {
        DSComposer(
            title: kind.boxTitle,
            subtitle: womanName,
            icon: kind.icon,
            tint: tint,
            actionTitle: L10n.t("إرسال الطلب", "Send request"),
            actionIcon: "paperplane.fill",
            canSubmit: canSend,
            isBusy: isBusy,
            note: L10n.t("يُرسل للإدارة للمراجعة", "Sent to the administration for review"),
            hasUnsavedChanges: !trimmed.isEmpty || !trimmedNotes.isEmpty || (hasDate && kind != .deathDate),
            onSubmit: { if canSend { onSend(lines, value) } },
            onCancel: onCancel
        ) {
            DSComposerSection(title: kind.title, icon: kind.icon, tint: tint, index: 0) {
                switch kind {
                case .editName:
                    DSComposerField(icon: "person.fill", label: L10n.t("الاسم الصحيح", "Correct name"),
                                    placeholder: currentFirstName.isEmpty
                                        ? L10n.t("الاسم كما يجب أن يظهر", "The name as it should appear")
                                        : L10n.t("الاسم الحالي: ", "Current: ") + currentFirstName,
                                    text: $text)
                case .editBirth:
                    dateRow(L10n.t("تاريخ الميلاد الصحيح", "Correct birth date"))
                case .deceased:
                    dateRow(L10n.t("تاريخ الوفاة (إن عُرف)", "Date of death (if known)"))
                case .deathDate:
                    // المتوفّاة: التاريخ هو الطلب — يُختار مباشرة بلا مفتاح، ويبدأ بالمسجّل إن وُجد
                    DatePicker(L10n.t("تاريخ الوفاة", "Date of death"), selection: $date, in: ...Date(),
                               displayedComponents: .date)
                        .datePickerStyle(.compact)
                        .environment(\.calendar, Calendar(identifier: .gregorian))
                        .dsFont(.rowTitle)
                        .foregroundStyle(DS.Color.textPrimary)
                        .onAppear {
                            if let d = currentDeathDate.map({ String($0.prefix(10)) }).flatMap(Self.dayFormatter.date(from:)) {
                                date = d
                            }
                        }
                case .other:
                    DSComposerField(icon: "text.bubble.fill", label: L10n.t("الطلب", "Request"),
                                    placeholder: L10n.t("اكتب ما تريد تعديله", "Describe the change"),
                                    text: $text, multiline: true)
                case .delete:
                    Text(L10n.t("تُخفى من الشجرة وتبقى في السجل بعد موافقة الإدارة.",
                                "Hidden from the tree and kept in the record once the admins approve."))
                        .dsFont(.footnote)
                        .foregroundStyle(DS.Color.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if kind != .other {
                    DSComposerField(icon: "note.text",
                                    label: kind == .delete ? L10n.t("السبب", "Reason") : L10n.t("ملاحظات", "Notes"),
                                    placeholder: L10n.t("اختياري", "Optional"),
                                    text: $notes, multiline: true)
                }
            }
        }
    }

    @ViewBuilder
    private func dateRow(_ label: String) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Toggle(isOn: $hasDate.animation()) {
                Text(label).dsFont(.rowTitle).foregroundStyle(DS.Color.textPrimary)
            }
            .tint(DS.Color.actionNavy)
            if hasDate {
                DatePicker(L10n.t("التاريخ", "Date"), selection: $date, in: ...Date(), displayedComponents: .date)
                    .datePickerStyle(.compact)
                    .environment(\.calendar, Calendar(identifier: .gregorian))
            }
        }
    }

    /// القيمة المنظّمة: الاسم لتعديل الاسم، والتاريخ لتعديل الميلاد والوفاة
    private var value: WomanEditValue {
        let day = hasDate ? Self.dayFormatter.string(from: date) : nil
        switch kind {
        case .editName: return WomanEditValue(name: trimmed.isEmpty ? nil : trimmed)
        case .editBirth, .deceased: return WomanEditValue(date: day)
        case .deathDate: return WomanEditValue(date: Self.dayFormatter.string(from: date))
        case .other, .delete: return WomanEditValue()
        }
    }

    /// أسطر الطلب كما تقرؤها الإدارة في «الوارد»
    private var lines: [String] {
        var out: [String] = []
        let day = hasDate ? Self.dayFormatter.string(from: date) : nil
        switch kind {
        case .editName:
            if !currentFirstName.isEmpty { out.append("الاسم الحالي: " + currentFirstName) }
            out.append("الاسم الصحيح: " + trimmed)
        case .editBirth:
            if let day { out.append("تاريخ الميلاد الصحيح: " + day) }
        case .deceased:
            out.append("تاريخ الوفاة: " + (day ?? "غير معروف"))
        case .deathDate:
            out.append("تاريخ الوفاة: " + Self.dayFormatter.string(from: date))
        case .other:
            out.append("الطلب: " + trimmed)
        case .delete:
            out.append("المطلوب: إخفاء السجل من شجرة النساء (يبقى في السجل)")
        }
        if !trimmedNotes.isEmpty {
            out.append((kind == .delete ? "السبب: " : "ملاحظات: ") + trimmedNotes)
        }
        return out
    }
}
