import SwiftUI
import Supabase

// MARK: - «الوارد» الدفعة ٢ (موافقة المالك ٢٠٢٦-١١-٣٠، batch2.png): الحذف · الحذف الممنوع · البلاغ · الموافقة الجماعية
//
// نفس قالب مربّع الربط: ✕ ٤٤ · رأس · محتوى يتمرّر · شريط سفلي ثابت. الألوان: الأحمر المعبّأ للحذف وحده (وبعده تأكيد ثانٍ)،
// الرفض أبيض بإطار أحمر، الأخضر للتنفيذ، الكحلي للتالي/الشجرة/التعديل.
// النداءات هي الموجودة: قبول طلب الحذف = `decide_admin_request` (يُخفي العضو من الشجرة)، الدمج = `AdminMergeBox`
// (merge_duplicate_members)، البلاغ = `decide_admin_request` لكل بلاغ معلّق على المحتوى نفسه.
// إصلاحات المنتقد (`reports/app-review/inbox-fix/batch2-critic-fixes.md`): الإخفاء والبلاغ لا يُنفَّذان إلا من هنا
// (`AdminRequest.decidedOnlyInBox`)، الخطأ داخل المربّع، «مشغول» قبل المهمة، صيغ العدد بالعربي.

// MARK: الطلبات التي لا تُقرَّر إلا من مربّعها

extension AdminRequest {
    /// بلاغ على تعليق: `content_report` بوسم «[تعليق]» (`NotificationViewModel.reportContent` من `NewsCommentsSheet`)
    var isCommentReport: Bool {
        guard requestType == RequestType.contentReport.rawValue else { return false }
        let d = (details ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return d.hasPrefix("[تعليق]") || d.lowercased().hasPrefix("[comment]")
    }

    /// اسم كاتب التعليق كما خزّنه البلاغ: «[تعليق] <اسم الكاتب> — السبب: …» (التسمية = `comment.author_name`)
    var commentReportAuthor: String? {
        guard isCommentReport else { return nil }
        let d = (details ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard let close = d.firstIndex(of: "]") else { return nil }
        var rest = String(d[d.index(after: close)...])
        for separator in ["— السبب:", "— Reason:"] {
            if let r = rest.range(of: separator) { rest = String(rest[..<r.lowerBound]) }
        }
        let name = rest.trimmingCharacters(in: .whitespacesAndNewlines)
        // الأندرويد يكتب «تعليق» حين لا اسم للكاتب — ليس اسماً
        guard !name.isEmpty, name != "تعليق", name.lowercased() != "comment" else { return nil }
        return name
    }

    /// طلب إخفاء عضو من شجرة العائلة (`tree_edit` بإجراء «حذف»، لا شجرة النساء)
    var isFamilyHideRequest: Bool {
        guard requestType == RequestType.treeEdit.rawValue, let p = treeEditPayload else { return false }
        return p.women == nil && p.resolvedAction == .delete
    }

    /// الإخفاء وبلاغ الخبر/التعليق لا يُنفَّذان أبداً بلا مربّعهما في «الوارد» (قرار الدفعة ٢ رقم ١): التحديد الجماعي،
    /// السحب، «قبول» الإشعار ومربّعه، بطاقة العضو، المربّع القديم والمسار كلها تفتح المربّع أو تحوّل إلى «الوارد» عليه
    var decidedOnlyInBox: Bool {
        isFamilyHideRequest || requestType == RequestType.newsReport.rawValue || isCommentReport
    }
}

// MARK: صيغ العدد والتاريخ

enum InboxArabic {
    /// «طلب واحد» · «طلبان» · «3 طلبات» · «11 طلباً» (والإنجليزية «N requests»)
    static func requests(_ n: Int) -> String {
        guard L10n.isArabic else { return n == 1 ? "1 request" : "\(n) requests" }
        switch n {
        case 1: return "طلب واحد"
        case 2: return "طلبان"
        case 3...10: return "\(n) طلبات"
        default: return "\(n) طلباً"
        }
    }

    /// الأبناء حسب جنسهم: ٠ «لا أبناء» · ١ «ابن واحد»/«بنت واحدة» · ٢ «ابنان»/«بنتان»/«ابن وبنت» ·
    /// ٣–١٠ «N أبناء»/«N بنات»/«N أبناء وبنات» · ١١+ «N ابناً»/«N بنتاً»/«N من الأبناء والبنات»
    static func children(sons: Int, daughters: Int) -> String {
        let n = sons + daughters
        guard L10n.isArabic else { return n == 0 ? "No children" : n == 1 ? "1 child" : "\(n) children" }
        switch n {
        case 0: return "لا أبناء"
        case 1: return sons == 1 ? "ابن واحد" : "بنت واحدة"
        case 2: return sons == 2 ? "ابنان" : (daughters == 2 ? "بنتان" : "ابن وبنت")
        case 3...10: return daughters == 0 ? "\(n) أبناء" : (sons == 0 ? "\(n) بنات" : "\(n) أبناء وبنات")
        default: return daughters == 0 ? "\(n) ابناً" : (sons == 0 ? "\(n) بنتاً" : "\(n) من الأبناء والبنات")
        }
    }

    /// ٠ «لا زوجات» · ١ «زوجة واحدة» · ٢ «زوجتان» · ٣–١٠ «N زوجات» · ١١+ «N زوجة»
    static func wives(_ n: Int) -> String {
        guard L10n.isArabic else { return n == 0 ? "No wives" : n == 1 ? "1 wife" : "\(n) wives" }
        switch n {
        case 0: return "لا زوجات"
        case 1: return "زوجة واحدة"
        case 2: return "زوجتان"
        case 3...10: return "\(n) زوجات"
        default: return "\(n) زوجة"
        }
    }

    /// السطر كامل: «ابنان · زوجة واحدة»، ولا شيء: «لا أبناء ولا زوجات»
    static func family(sons: Int, daughters: Int, wives n: Int) -> String {
        if sons + daughters == 0 && n == 0 { return L10n.t("لا أبناء ولا زوجات", "No children or wives") }
        return children(sons: sons, daughters: daughters) + " · " + wives(n)
    }

    /// الأبناء بالأسماء في بطاقة السجلّ: «له: راشد» · «له: راشد، فهد» · «له: راشد، فهد وآخر» · «له: راشد، فهد و3 آخرون»
    static func kidNames(_ names: [String], female: Bool) -> String {
        guard L10n.isArabic else {
            switch names.count {
            case 0: return "No children"
            case 1, 2: return "Has: " + names.joined(separator: ", ")
            default: return "Has: \(names[0]), \(names[1]) +\(names.count - 2)"
            }
        }
        let lead = female ? "لها: " : "له: "
        switch names.count {
        case 0: return "لا أبناء"
        case 1: return lead + names[0]
        case 2: return lead + names[0] + "، " + names[1]
        default:
            let rest = names.count - 2
            let tail = rest == 1 ? "وآخر" : (rest == 2 ? "وآخران" : "و\(rest) آخرون")
            return lead + names[0] + "، " + names[1] + " " + tail
        }
    }

    /// «ويُغلق البلاغ» · «ويُغلق البلاغان» · «وتُغلق البلاغات الثلاثة» · «وتُغلق البلاغات الأربعة» · «وتُغلق كل البلاغات (5)»
    static func reportsClose(_ n: Int) -> String {
        guard L10n.isArabic else { return n <= 1 ? "and the report closes" : "and all \(n) reports close" }
        switch n {
        case ...1: return "ويُغلق البلاغ"
        case 2: return "ويُغلق البلاغان"
        case 3: return "وتُغلق البلاغات الثلاثة"
        case 4: return "وتُغلق البلاغات الأربعة"
        default: return "وتُغلق كل البلاغات (\(n))"
        }
    }

    /// تاريخ رأس المربّع: «اليوم 9:40 ص» · «أمس 8:15 م» · «28/11/2026 · 9:40 ص»
    static func when(_ date: Date?) -> String? {
        guard let date, date != .distantPast else { return nil }
        let time = AdminInboxClock.text(date)
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return L10n.t("اليوم \(time)", "Today \(time)") }
        if calendar.isDateInYesterday(date) { return L10n.t("أمس \(time)", "Yesterday \(time)") }
        return dayFormatter.string(from: date) + " · " + time
    }

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "dd/MM/yyyy"
        return f
    }()
}

// MARK: الرأس

struct InboxBoxHeader: View {
    enum Tone { case navy, danger }
    let title: String
    let subtitle: String
    let icon: String
    var tone: Tone = .navy
    /// ✕ معطّل وقرار يُرسل (لا إغلاق ومصيره غير معروف)
    var closeDisabled: Bool = false
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: DS.Spacing.md) {
            Image(systemName: icon)
                .dsGlyph(DS.Glyph.lg, weight: .semibold)
                .foregroundColor(tone == .danger ? DS.Color.textOnPrimary : DS.Color.bandFill)
                .frame(width: DS.Icon.rowLarge, height: DS.Icon.rowLarge)
                .background(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
                    .fill(tone == .danger ? DS.Color.textOnPrimary.opacity(DS.Opacity.tintStroke) : DS.Color.accentLight))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text(title)
                    .dsFont(.headline)
                    .foregroundColor(DS.Color.textOnPrimary)
                Text(verbatim: subtitle)
                    .dsFont(.caption)
                    .foregroundColor(tone == .danger ? DS.Color.textOnPrimary.opacity(DS.Opacity.onDangerSubtitle) : DS.Color.headerSubtitle)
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
            .disabled(closeDisabled)
            .accessibilityLabel(L10n.t("إغلاق", "Close"))
        }
        .padding(.horizontal, DS.Spacing.lg)
        .padding(.vertical, DS.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tone == .danger ? AnyShapeStyle(DS.Color.errorFill) : AnyShapeStyle(DS.Color.gradientBand))
    }
}

// MARK: الشريط السفلي

/// سطر صغير · [رجوع رمادي ممتلئ] [رفض أبيض بإطار أحمر] [الرئيسي] · روابط
struct InboxBoxFooter: View {
    enum Primary { case delete, approve, navy }
    let note: String?
    var rejectTitle: String? = L10n.t("رفض مع سبب", "Reject with reason")
    /// nil = بلا قرار رئيسي (العضو لم يعد في الشجرة: رفض · إغلاق فقط)
    let primaryTitle: String?
    let primary: Primary
    var primaryEnabled: Bool = true
    var busy: Bool = false
    var links: [(title: String, action: () -> Void)] = []
    var onReject: (() -> Void)? = nil
    /// زرّ رمادي ممتلئ («رجوع» في القائمة الجماعية، «إغلاق» حين لا قرار)
    var onBack: (() -> Void)? = nil
    var backTitle: String = L10n.t("رجوع", "Back")
    let onPrimary: () -> Void

    var body: some View {
        VStack(spacing: DS.Spacing.sm) {
            if let note {
                Text(note)
                    .dsFont(.caption)
                    .foregroundColor(DS.Color.textSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: DS.Spacing.sm) {
                if primaryTitle == nil {
                    // بلا قرار: الرفض أولاً (يمين بالعربي) والإغلاق الرمادي على اليسار بعرض الباقي
                    rejectButton(fills: false)
                    backButton(fills: true)
                } else {
                    backButton(fills: false)
                    rejectButton(fills: false)
                    primaryButton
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
        .padding(.top, DS.Spacing.md)
        .padding(.bottom, DS.Spacing.lg)
        .background(DS.Color.surface)
        .overlay(alignment: .top) {
            Rectangle().fill(DS.Color.cardBorder).frame(height: DS.Border.width)
        }
    }

    @ViewBuilder
    private func backButton(fills: Bool) -> some View {
        if let onBack {
            DSButton(backTitle, role: .cancel, fullWidth: fills, action: onBack)
                .disabled(busy)
                .fixedSize(horizontal: !fills, vertical: false)
        }
    }

    @ViewBuilder
    private func rejectButton(fills: Bool) -> some View {
        if let onReject, let rejectTitle {
            Button(action: onReject) {
                AdminBoxActionFace(title: rejectTitle, style: .reject, fills: fills)
            }
            .buttonStyle(DSPressStyle())
            .disabled(busy)
            .fixedSize(horizontal: !fills, vertical: false)
        }
    }

    @ViewBuilder
    private var primaryButton: some View {
        if let primaryTitle {
            if primaryEnabled {
                DSButton(primaryTitle, tint: tint, isLoading: busy, action: onPrimary)
                    .disabled(busy)
                    .layoutPriority(1)
                    .frame(maxWidth: .infinity)
            } else {
                // المعطّل الكريمي (كريمي + إطار + نصّ رمادي) — مربّعات الدفعة ٢ وحدها
                Text(primaryTitle)
                    .dsFont(.button)
                    .foregroundColor(DS.Color.textTertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(DSBox.buttonLabelMinScale)
                    .padding(.horizontal, DS.Spacing.lg)
                    .frame(maxWidth: .infinity, minHeight: DSBox.buttonHeight)
                    .background(DSBox.buttonShape.fill(DS.Color.cardBackgroundSoft))
                    .overlay(DSBox.buttonShape.strokeBorder(DS.Color.cardBorder, lineWidth: DS.Border.width))
                    .layoutPriority(1)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityHint(L10n.t("غير متاح", "Unavailable"))
            }
        }
    }

    private var tint: Color? {
        switch primary {
        case .delete: return DS.Color.errorFill
        case .approve: return DS.Color.success
        case .navy: return nil
        }
    }
}

// MARK: التأكيد الأحمر الصغير

struct InboxDeleteConfirm: View {
    var title: String = L10n.t("تأكيد الحذف", "Confirm deletion")
    var subtitle: String = L10n.t("لا يمكن التراجع عن الحذف", "Deletion can't be undone")
    let sentence: Text
    var confirmTitle: String = L10n.t("نعم، احذفه", "Yes, delete it")
    /// رمز المربّع الأحمر: سلة الحذف، أو عين مشطوبة للإخفاء
    var icon: String = "trash.fill"
    var busy: Bool = false
    let onBack: () -> Void
    let onConfirm: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            InboxBoxHeader(title: title, subtitle: subtitle, icon: icon, tone: .danger, closeDisabled: busy, onClose: onBack)
            sentence
                .dsFont(.body)
                .foregroundColor(DS.Color.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(DS.Spacing.lg)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: DS.Spacing.sm) {
                // «رجوع» رمادي ممتلئ (يمين بالعربي)، والتأكيد الأحمر بعرض الباقي
                DSButton(L10n.t("رجوع", "Back"), role: .cancel, fullWidth: false, action: onBack)
                    .disabled(busy)
                    .fixedSize(horizontal: true, vertical: false)
                DSButton(confirmTitle, tint: DS.Color.errorFill, isLoading: busy, action: onConfirm)
                    .disabled(busy)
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

/// صفّ «التسمية · القيمة» في المربّعات
struct InboxFactRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.md) {
            Text(label).dsFont(.footnote).foregroundColor(DS.Color.textTertiary)
            Spacer(minLength: DS.Spacing.sm)
            Text(verbatim: value.isEmpty ? "—" : value)
                .dsFont(.rowTitle).foregroundColor(DS.Color.textPrimary)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(minHeight: DS.Icon.tapTarget)
        .accessibilityElement(children: .combine)
    }
}

/// صندوق ملوّن بعنوان وأسطر (أحمر «ماذا سيحدث»، كهرماني «لا يُحذف…»)
struct InboxToneBox: View {
    let tint: Color
    let title: String?
    let lines: [Text]

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            if let title {
                Text(title).dsFont(.footnote).fontWeight(.semibold).foregroundColor(tint)
            }
            ForEach(Array(lines.enumerated()), id: \.offset) { _, t in
                t.dsFont(.footnote)
                    .foregroundColor(DS.Color.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(DS.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous).fill(tint.opacity(DS.Opacity.tintFillSoft)))
        .overlay(RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous)
            .strokeBorder(tint.opacity(DS.Opacity.tintStroke), lineWidth: DS.Border.width))
    }
}

/// ارتفاع المربّعات الثلاثة — ٥٦٠ نقطة أو أقل على الشاشات الصغيرة (نفس مربّع الربط)
enum InboxBoxSize {
    static var height: CGFloat { min(560, UIScreen.main.bounds.height * 0.78) }
}

/// «سبب الرفض» — نفس تنبيه الرفض في المربّعات (السبب اختياري ويصل لمقدّم الطلب)
private struct InboxRejectReasonAlert: ViewModifier {
    @Binding var isPresented: Bool
    @Binding var reason: String
    let onSend: (String?) -> Void

    func body(content: Content) -> some View {
        content.dsAlert(L10n.t("سبب الرفض", "Rejection Reason"), isPresented: $isPresented) {
            TextField(L10n.t("اكتب السبب (اختياري)", "Reason (optional)"), text: $reason)
                .dsAlertField()
            Button(L10n.t("إرسال الرفض", "Send Rejection"), role: .destructive) {
                let r = reason.trimmingCharacters(in: .whitespacesAndNewlines)
                onSend(r.isEmpty ? nil : r)
            }
            Button(L10n.t("إلغاء", "Cancel"), role: .cancel) {}
        } message: {
            Text(L10n.t("سيصل السبب كرسالة إلى مقدّم الطلب.", "The reason will be sent as a message to the requester."))
        }
    }
}

// MARK: - ١ و٢) طلب حذف عضو

/// ما يحتاجه مربّع الحذف من «الوارد»
struct AdminDeleteBoxSubject: Identifiable {
    let request: AdminRequest
    /// العضو المستهدف من الحمولة (`targetMemberId`) — nil أو غائب عن الشجرة = «العضو لم يعد في الشجرة»
    /// (لا رجوع لـ`member_id` أبداً: السيرفر يعيده لمقدّم الطلب بعد الحذف/الدمج، قرار ٣)
    let targetId: UUID?
    var id: String { "delete-\(request.id)" }
}

/// المدخل: يختار حال المربّع من الشجرة الحيّة — العضو موجود ← المربّع الكامل؛ الأعضاء لم يصلوا بعد ← انتظار؛
/// غائب ← «العضو لم يعد في الشجرة» برفض/إغلاق فقط
struct AdminDeleteRequestBox: View {
    let subject: AdminDeleteBoxSubject
    let requesterName: String
    /// «اليوم 9:40 ص» (`InboxArabic.when`)
    let requestWhen: String?
    let canDecide: Bool
    /// المراقب لا يُخفي من له حساب دخول (السيرفر يرفضه) — المالك والمدير فقط
    let canHideLoggedIn: Bool
    /// «رفض مع سبب» — nil = لا يملك الرفض (الزرّ مخفي)؛ يرجع nil = نجح، وإلا رسالة تبقى داخل المربّع
    var onReject: ((String?) async -> String?)? = nil
    /// الحذف (قبول الطلب) — nil = نجح، وإلا رسالة
    let onDelete: () async -> String?
    /// «دمج السجلّين بدل الإخفاء» — يبقى · يُحذف
    var onMerge: ((_ keep: FamilyMember, _ remove: FamilyMember) -> Void)? = nil
    /// «تعديل الاسم» لعضو له أسرة مرتبطة
    let onEditName: (FamilyMember) -> Void
    /// قرار يُرسل الآن — «الوارد» لا يُغلق المربّع بالضغط خارجه
    var onBusy: (Bool) -> Void = { _ in }
    let onClose: () -> Void

    @EnvironmentObject private var memberVM: MemberViewModel

    var body: some View {
        if let id = subject.targetId, let target = memberVM.member(byId: id) {
            AdminDeleteRequestBoxBody(request: subject.request, target: target, requesterName: requesterName,
                                      requestWhen: requestWhen, canDecide: canDecide, canHideLoggedIn: canHideLoggedIn,
                                      onReject: onReject, onDelete: onDelete, onMerge: onMerge, onEditName: onEditName,
                                      onBusy: onBusy, onClose: onClose)
        } else if subject.targetId != nil && memberVM.allMembers.isEmpty {
            VStack(spacing: 0) {
                AdminDeleteHeader(requestWhen: requestWhen, busy: false, onClose: onClose)
                DSPageLoader(L10n.t("يُحمَّل العضو…", "Loading the member…"), fillsSpace: true)
            }
            .frame(height: InboxBoxSize.height)
            .dsPanelContentHeight(extra: -DS.Spacing.lg)
            .background(DS.Color.surface)
        } else {
            AdminDeleteMissingTargetBox(request: subject.request, requesterName: requesterName, requestWhen: requestWhen,
                                        canDecide: canDecide, onReject: onReject, onBusy: onBusy, onClose: onClose)
        }
    }
}

/// الرأس الأحمر: «إخفاء عضو» ونوع الطلب كما كتبه العضو والتاريخ والوقت
private struct AdminDeleteHeader: View {
    let requestWhen: String?
    let busy: Bool
    let onClose: () -> Void

    var body: some View {
        // «حذف» في الشجرة إخفاء (قرار المالك ٢٠٢٦-١١-٣٠، السيرفر كما هو)
        InboxBoxHeader(title: L10n.t("إخفاء عضو", "Hide a member"),
                       subtitle: [L10n.t("طلب حذف · تعديل الشجرة", "Delete request · Tree edit"), requestWhen]
                           .compactMap { $0 }.joined(separator: " · "),
                       icon: "eye.slash.fill", tone: .danger, closeDisabled: busy, onClose: onClose)
    }
}

/// «مقدّم الطلب · السبب»
private func inboxRequestFacts(requesterName: String, reason: String) -> some View {
    VStack(spacing: 0) {
        InboxFactRow(label: L10n.t("مقدّم الطلب", "Requested by"), value: requesterName)
        Divider()
        InboxFactRow(label: L10n.t("السبب", "Reason"), value: reason.isEmpty ? L10n.t("بلا سبب مكتوب", "No reason written") : reason)
    }
}

private func treeEditReason(_ request: AdminRequest) -> String {
    let p = request.treeEditPayload
    return (p?.reason ?? p?.notes ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
}

/// العضو المستهدف حُذف أو دُمج — لا شيء يُخفى: رفض (لمن يملكه) أو إغلاق
private struct AdminDeleteMissingTargetBox: View {
    let request: AdminRequest
    let requesterName: String
    let requestWhen: String?
    let canDecide: Bool
    let onReject: ((String?) async -> String?)?
    let onBusy: (Bool) -> Void
    let onClose: () -> Void

    @State private var busy = false
    @State private var errorText: String? = nil
    @State private var askReason = false
    @State private var reason = ""

    var body: some View {
        VStack(spacing: 0) {
            AdminDeleteHeader(requestWhen: requestWhen, busy: busy, onClose: onClose)
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: DS.Spacing.md) {
                    InboxToneBox(tint: DS.Color.warning, title: nil, lines: [
                        Text(L10n.t("العضو لم يعد في الشجرة", "The member is no longer in the tree")).fontWeight(.semibold),
                        Text(L10n.t("ربما حُذف أو دُمج مع سجلّ آخر — لا شيء يُخفى. ارفض الطلب ليُبلَّغ مقدّمه، أو أغلق المربّع.",
                                    "He may have been deleted or merged — nothing to hide. Reject the request so the requester is told, or close."))
                    ])
                    inboxRequestFacts(requesterName: requesterName, reason: treeEditReason(request))
                    if let errorText {
                        DSNoteCard(errorText, icon: "exclamationmark.triangle.fill", tint: DS.Color.error)
                    }
                }
                .padding(DS.Spacing.lg)
            }
            InboxBoxFooter(note: nil, primaryTitle: nil, primary: .navy, busy: busy,
                           onReject: canDecide && onReject != nil ? { reason = ""; askReason = true } : nil,
                           onBack: onClose, backTitle: L10n.t("إغلاق", "Close"), onPrimary: {})
        }
        .frame(height: InboxBoxSize.height)
        .dsPanelContentHeight(extra: -DS.Spacing.lg)
        .background(DS.Color.surface)
        .interactiveDismissDisabled(busy)
        .environment(\.layoutDirection, LanguageManager.shared.layoutDirection)
        .modifier(InboxRejectReasonAlert(isPresented: $askReason, reason: $reason) { r in
            guard !busy, let onReject else { return }
            busy = true
            onBusy(true)
            errorText = nil
            Task {
                let failure = await onReject(r)
                busy = false
                onBusy(false)
                if let failure { errorText = failure }
            }
        })
    }
}

private struct AdminDeleteRequestBoxBody: View {
    let request: AdminRequest
    let target: FamilyMember
    let requesterName: String
    let requestWhen: String?
    let canDecide: Bool
    let canHideLoggedIn: Bool
    let onReject: ((String?) async -> String?)?
    let onDelete: () async -> String?
    let onMerge: ((_ keep: FamilyMember, _ remove: FamilyMember) -> Void)?
    let onEditName: (FamilyMember) -> Void
    let onBusy: (Bool) -> Void
    let onClose: () -> Void

    @EnvironmentObject private var memberVM: MemberViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// شجرة النساء تُحمَّل قبل أي حكم (لا «بلا أسرة» على قائمة فارغة) — زرّ الإخفاء معطّل حتى تصل
    @State private var women: [FamilyMember] = []
    @State private var womenReady = false
    @State private var womenFailed = false
    @State private var login: [UUID: Bool] = [:]
    @State private var placeFor: UUID? = nil
    @State private var showConfirm = false
    @State private var busy = false
    @State private var errorText: String? = nil
    @State private var askReason = false
    @State private var reason = ""

    private var reasonText: String { treeEditReason(request) }

    // MARK: الحقائق من البيانات

    private func lookup(_ id: UUID) -> FamilyMember? {
        memberVM.member(byId: id) ?? women.first { $0.id == id }
    }

    private func first(_ m: FamilyMember) -> String { m.nameUnits.first ?? m.firstName }

    /// من يمنع الحذف (نفس عدّ حارس السيرفر `trg_family_links_protect_delete`): من أبوه/أمه/زوجه هو — في الشجرتين
    private func linked(_ m: FamilyMember) -> [FamilyMember] {
        var seen = Set<UUID>()
        var out: [FamilyMember] = []
        for p in memberVM.allMembers + women where p.id != m.id && !seen.contains(p.id) {
            if p.fatherId == m.id || p.motherId == m.id || p.husbandId == m.id {
                seen.insert(p.id)
                out.append(p)
            }
        }
        return out
    }

    private func children(_ m: FamilyMember) -> [FamilyMember] {
        linked(m).filter { $0.fatherId == m.id || $0.motherId == m.id }
    }

    private func wives(_ m: FamilyMember) -> [FamilyMember] {
        linked(m).filter { $0.husbandId == m.id && $0.fatherId != m.id && $0.motherId != m.id }
    }

    /// المكرّر: أخ بالاسم الأول نفسه تحت الأب نفسه (الطلب لا يحمل معرّف السجلّ الآخر — يُستنتج من الشجرة)
    private var duplicate: FamilyMember? {
        guard let fid = target.fatherId else { return nil }
        let key = NameMatcher.linkKey(first(target))
        return memberVM.allMembers.first {
            $0.id != target.id && $0.fatherId == fid && !$0.isHiddenFromTree && $0.role != .pending
                && $0.status != .pending
                && NameMatcher.linkKey(first($0)) == key
        }
    }

    private var blocked: Bool { womenReady && !linked(target).isEmpty }

    /// «ابنان · زوجة واحدة» / «لا أبناء ولا زوجات»
    private func countsLine(_ m: FamilyMember) -> String {
        let kids = children(m)
        let daughters = kids.filter(\.isFemale).count
        return InboxArabic.family(sons: kids.count - daughters, daughters: daughters, wives: wives(m).count)
    }

    private func accountText(_ m: FamilyMember) -> String {
        switch login[m.id] {
        case .some(true): return L10n.t("له حساب", "Has an account")
        case .some(false): return L10n.t("بلا حساب", "No account")
        case .none: return "…"
        }
    }

    private func addedYear(_ m: FamilyMember) -> String? {
        guard let s = m.createdAt, s.count >= 4 else { return nil }
        return String(s.prefix(4))
    }

    private func recordFacts(_ m: FamilyMember) -> String {
        let kids = InboxArabic.kidNames(children(m).map { first($0) }.filter { !$0.isEmpty }, female: m.isFemale)
        let born = m.birthDate.flatMap { $0.count >= 4 ? String($0.prefix(4)) : nil }
            .map { L10n.t("مواليد \($0)", "Born \($0)") }
        return [kids, born, accountText(m), addedYear(m).map { L10n.t("أُضيف \($0)", "Added \($0)") }]
            .compactMap { $0 }.joined(separator: " · ")
    }

    private var fatherLine: String {
        guard let f = target.fatherId.flatMap(lookup) else { return L10n.t("صاحب الشأن", "Subject") }
        return L10n.t("صاحب الشأن · ابن \(f.chainThreeName)", "Subject · son of \(f.chainThreeName)")
    }

    /// المراقب والعضو له حساب دخول: القرار للمالك أو المدير (السيرفر يرفضه)
    private var hideNeedsManager: Bool { !canHideLoggedIn && login[target.id] == true }

    /// كل ما يلزم الحكم وصل: شجرة النساء، وحساب الدخول حين يقرّر المراقب
    private var factsReady: Bool { womenReady && (canHideLoggedIn || login[target.id] != nil) }

    // MARK: الجسم

    var body: some View {
        VStack(spacing: 0) {
            AdminDeleteHeader(requestWhen: requestWhen, busy: busy, onClose: onClose)
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: DS.Spacing.md) {
                    if let pid = placeFor, let m = lookup(pid) {
                        placeContent(m)
                    } else {
                        mainContent
                    }
                    if let errorText {
                        DSNoteCard(errorText, icon: "exclamationmark.triangle.fill", tint: DS.Color.error)
                    }
                }
                .padding(DS.Spacing.lg)
                .id(placeFor?.uuidString ?? "main")
                .transition(.opacity)
            }
            footer
        }
        .frame(height: InboxBoxSize.height)
        .dsPanelContentHeight(extra: -DS.Spacing.lg)
        .background(DS.Color.surface)
        .overlay { confirmOverlay }
        .animation(reduceMotion ? nil : DSMotion.fade, value: showConfirm)
        .animation(reduceMotion ? nil : DSMotion.fade, value: placeFor)
        .interactiveDismissDisabled(busy)
        .environment(\.layoutDirection, LanguageManager.shared.layoutDirection)
        .task { await load() }
        .modifier(InboxRejectReasonAlert(isPresented: $askReason, reason: $reason) { r in runReject(r) })
    }

    private func setBusy(_ value: Bool) {
        busy = value
        onBusy(value)
    }

    private func load() async {
        async let womenLoad: Void = loadWomen()
        var ids = [target.id]
        if let d = duplicate { ids.append(d.id) }
        for id in ids where login[id] == nil {
            if let has = await memberVM.profileHasLogin(id) { login[id] = has }
        }
        await womenLoad
    }

    private func loadWomen() async {
        womenFailed = false
        do {
            women = try await WomenStore.fetch()
            womenReady = true
        } catch {
            Log.error("[DeleteBox] women: \(ErrorHelper.description(error))")
            // نسخة سابقة محمَّلة فعلاً تكفي؛ الفارغة لا يُحكم عليها
            if !WomenStore.cache.isEmpty {
                women = WomenStore.cache
                womenReady = true
            } else {
                womenFailed = true
            }
        }
    }

    @ViewBuilder
    private var mainContent: some View {
        JoinLinkApplicantCard(name: target.fullName, line: fatherLine)
        inboxRequestFacts(requesterName: requesterName, reason: reasonText)
        if !womenReady {
            loadingFacts
        } else if blocked {
            blockedContent
        } else if let dup = duplicate {
            duplicateContent(dup)
        } else {
            InboxToneBox(tint: DS.Color.error, title: L10n.t("ماذا سيحدث", "What will happen"), lines: whatHappens)
            DSButton(L10n.t("مكانه في الشجرة", "His place in the tree"), icon: "tree.fill") { placeFor = target.id }
        }
    }

    @ViewBuilder
    private var loadingFacts: some View {
        if womenFailed {
            DSNoteCard(L10n.t("تعذّر تحميل شجرة النساء — لا يُحكم على الإخفاء قبلها.",
                              "Couldn't load the women's tree — hiding waits for it."),
                       icon: "exclamationmark.triangle.fill", tint: DS.Color.warning)
            DSButton(L10n.t("إعادة المحاولة", "Retry"), icon: "arrow.clockwise", role: .cancel) {
                Task { await loadWomen() }
            }
        } else {
            HStack(spacing: DS.Spacing.sm) {
                ProgressView()
                Text(L10n.t("يُتحقَّق من الأسرة المرتبطة به…", "Checking his linked family…"))
                    .dsFont(.footnote).foregroundColor(DS.Color.textTertiary)
            }
            .frame(maxWidth: .infinity, minHeight: DS.Icon.tapTarget)
        }
    }

    private var whatHappens: [Text] {
        var out: [Text] = [Text(L10n.t("يُخفى «", "")) + Text(verbatim: first(target)).fontWeight(.semibold)
                           + Text(L10n.t("» من الشجرة، ويمكن إظهاره لاحقاً.", " will be hidden from the tree; he can be shown again later."))]
        out.append(Text(verbatim: countsLine(target) + "."))
        switch login[target.id] {
        case .some(true): out.append(Text(L10n.t("له حساب دخول في التطبيق — يبقى حسابه، ولا يظهر في الشجرة.", "He has an app login — it stays, but he won't show in the tree.")))
        case .some(false): out.append(Text(L10n.t("ليس له حساب في التطبيق.", "He has no app account.")))
        case .none: break
        }
        out.append(Text(L10n.t("يُبلَّغ مقدّم الطلب بالقرار.", "The requester is notified.")))
        return out
    }

    @ViewBuilder
    private func duplicateContent(_ dup: FamilyMember) -> some View {
        HStack {
            Text(L10n.t("السجلّان المكرّران", "The duplicate records"))
            Spacer(minLength: DS.Spacing.sm)
            Text(L10n.t("قارِن قبل الإخفاء", "Compare before hiding"))
        }
        .dsFont(.caption).foregroundColor(DS.Color.textTertiary)
        recordCard(target, tag: L10n.t("سيُخفى", "Will be hidden"), tint: DS.Color.error)
        recordCard(dup, tag: L10n.t("سيبقى", "Will stay"), tint: DS.Color.success)
    }

    private func recordCard(_ m: FamilyMember, tag: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            (Text(verbatim: m.chainThreeName).fontWeight(.semibold).foregroundColor(DS.Color.textPrimary)
             + Text(" · ").foregroundColor(DS.Color.textTertiary)
             + Text(tag).foregroundColor(tint))
                .dsFont(.rowTitle)
                .fixedSize(horizontal: false, vertical: true)
            Text(verbatim: recordFacts(m))
                .dsFont(.caption).foregroundColor(DS.Color.textTertiary)
            DSButton(L10n.t("مكانه في الشجرة", "His place in the tree"), icon: "tree.fill", size: .compact) { placeFor = m.id }
        }
        .padding(DS.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous).fill(tint.opacity(DS.Opacity.tintFillFaint)))
        .overlay(RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous).strokeBorder(tint, lineWidth: DS.Border.widthBold))
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var blockedContent: some View {
        InboxToneBox(tint: DS.Color.warning, title: nil, lines: [
            Text(L10n.t("لا يُخفى من له أسرة مرتبطة. ", "A member with a linked family can't be hidden. ")).fontWeight(.semibold)
            + Text(reasonText.isEmpty ? L10n.t("صحّح الاسم بدل الإخفاء.", "Correct the name instead.")
                                      : L10n.t("السبب «\(reasonText)» — صحّح الاسم بدل الإخفاء.", "Reason «\(reasonText)» — correct the name instead."))
        ])
        HStack {
            Text(L10n.t("المرتبطون به", "Linked to him"))
            Spacer(minLength: DS.Spacing.sm)
            Text(verbatim: countsLine(target))
        }
        .dsFont(.caption).foregroundColor(DS.Color.textTertiary)
        VStack(spacing: DS.Spacing.xs) {
            ForEach(linked(target)) { p in
                HStack {
                    Text(verbatim: p.chainThreeName).dsFont(.rowTitle).foregroundColor(DS.Color.textPrimary).lineLimit(1)
                    Spacer(minLength: DS.Spacing.sm)
                    Text(relation(p)).dsFont(.caption).foregroundColor(DS.Color.textTertiary)
                }
                .padding(.horizontal, DS.Spacing.md)
                .frame(minHeight: DS.Icon.tapTarget)
                .background(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous).strokeBorder(DS.Color.cardBorder, lineWidth: DS.Border.width))
                .accessibilityElement(children: .combine)
            }
        }
        DSButton(L10n.t("مكانه في الشجرة", "His place in the tree"), icon: "tree.fill") { placeFor = target.id }
    }

    private func relation(_ p: FamilyMember) -> String {
        let inWomen = memberVM.member(byId: p.id) == nil
        if p.husbandId == target.id && p.fatherId != target.id { return L10n.t("زوجة", "Wife") }
        let pending = p.role == .pending || p.status == .pending
        let wait = pending ? L10n.t(" · بانتظار الموافقة", " · awaiting approval") : ""
        if p.isFemale { return (inWomen ? L10n.t("بنت · شجرة النساء", "Daughter · women's tree") : L10n.t("بنت", "Daughter")) + wait }
        return L10n.t("ابن", "Son") + wait
    }

    // MARK: مكانه في الشجرة

    @ViewBuilder
    private func placeContent(_ m: FamilyMember) -> some View {
        let labels = [L10n.t("الأب", "Father"), L10n.t("الجد", "Grandfather"), L10n.t("جدّ الأب", "Great-grandfather")]
        let chain: [FamilyMember] = {
            var out: [FamilyMember] = []
            var cur = m
            for _ in 0..<3 {
                guard let fid = cur.fatherId, let f = lookup(fid) else { break }
                out.append(f)
                cur = f
            }
            return out
        }()
        let ancestors = chain.enumerated().reversed().map { i, a in
            JoinMiniNode(id: a.id.uuidString, name: first(a), caption: labels[i], style: i == 2 ? .faded : .normal)
        }
        let removing = m.id == target.id
        let row: [JoinMiniNode] = {
            var r = [JoinMiniNode(id: m.id.uuidString, name: first(m),
                                  caption: removing ? L10n.t("سيُخفى", "Will be hidden") : L10n.t("سيبقى", "Will stay"),
                                  style: removing ? .differs : .target)]
            if let fid = m.fatherId {
                let brothers = memberVM.allMembers.filter { $0.fatherId == fid && $0.id != m.id && !$0.isFemale && $0.role != .pending && !$0.isHiddenFromTree }
                r += brothers.prefix(3).map { JoinMiniNode(id: $0.id.uuidString, name: first($0), caption: L10n.t("أخ", "Brother"), style: .normal) }
                if brothers.count > 3 {
                    r.append(JoinMiniNode(id: "more", name: "+\(brothers.count - 3)", caption: L10n.t("إخوة", "Brothers"), style: .normal))
                }
            }
            return r
        }()
        Text(verbatim: m.chainThreeName)
            .dsFont(.rowTitle).fontWeight(.semibold).foregroundColor(DS.Color.textPrimary)
        if womenReady {
            Text(verbatim: countsLine(m)).dsFont(.caption).foregroundColor(DS.Color.textTertiary)
        }
        JoinMiniTree(ancestors: ancestors, row: row,
                     legend: [(removing ? .differs : .target, removing ? L10n.t("سيُخفى", "Will be hidden") : L10n.t("سيبقى", "Will stay")),
                              (.normal, L10n.t("في الشجرة", "In the tree"))])
        if chain.isEmpty {
            DSNoteCard(L10n.t("لا أب مسجّلاً له في الشجرة.", "No father recorded in the tree."), icon: "info.circle.fill", tint: DS.Color.info)
        }
    }

    // MARK: الشريط السفلي

    @ViewBuilder
    private var footer: some View {
        if placeFor != nil {
            HStack {
                Button { placeFor = nil } label: {
                    AdminBoxActionFace(title: L10n.t("‹ رجوع للطلب", "‹ Back to the request"), style: .plain, fills: true)
                }
                .buttonStyle(DSPressStyle())
            }
            .padding(DS.Spacing.lg)
            .overlay(alignment: .top) { Rectangle().fill(DS.Color.cardBorder).frame(height: DS.Border.width) }
        } else if blocked {
            InboxBoxFooter(note: L10n.t("الإخفاء غير متاح — له أسرة مرتبطة", "Hiding unavailable — he has a linked family"),
                           primaryTitle: L10n.t("تعديل الاسم", "Edit the name"), primary: .navy,
                           primaryEnabled: canDecide, busy: busy, links: mergeLinks,
                           onReject: rejectAction, onPrimary: { onEditName(target) })
        } else {
            InboxBoxFooter(note: hideNote,
                           primaryTitle: duplicate == nil ? L10n.t("إخفاء العضو", "Hide the member") : L10n.t("إخفاء المكرّر", "Hide the duplicate"),
                           primary: .delete, primaryEnabled: canDecide && factsReady && !hideNeedsManager,
                           busy: busy, links: factsReady ? mergeLinks : [],
                           onReject: rejectAction, onPrimary: { errorText = nil; showConfirm = true })
        }
    }

    /// سطر فوق الأزرار: ما ينتظره الزرّ المعطّل، أو «يمكن إظهاره لاحقاً»
    private var hideNote: String {
        if womenFailed { return L10n.t("الإخفاء ينتظر تحميل شجرة النساء", "Hiding waits for the women's tree") }
        if !factsReady { return L10n.t("يُتحقَّق من الأسرة المرتبطة والحساب…", "Checking the linked family and account…") }
        if hideNeedsManager { return L10n.t("القرار للمالك أو المدير", "The owner or an admin decides") }
        return L10n.t("يمكن إظهاره لاحقاً من صفحة العضو", "He can be shown again from his member page")
    }

    private var rejectAction: (() -> Void)? {
        onReject == nil || !canDecide ? nil : { reason = ""; askReason = true }
    }

    private func runReject(_ reason: String?) {
        guard !busy, let onReject else { return }
        setBusy(true)
        errorText = nil
        Task {
            let failure = await onReject(reason)
            setBusy(false)
            if let failure { errorText = failure }
        }
    }

    /// «دمج السجلّين بدل الإخفاء» — فقط حيث يقبله الدمج الموجود: مكرّر، وليس للاثنين حساب، والوفاة والميلاد متوافقان
    private var mergeLinks: [(title: String, action: () -> Void)] {
        guard canDecide, let onMerge, let dup = duplicate, login[target.id] == false else { return [] }
        let facts = { (m: FamilyMember) in
            AdminMergeRules.Facts(deceased: m.isDeceased == true, birthYear: m.birthDate.flatMap { Int($0.prefix(4)) })
        }
        guard AdminMergeRules.refusalHint(facts(dup), facts(target)) == nil else { return [] }
        return [(L10n.t("دمج السجلّين بدل الإخفاء", "Merge the two records instead"), { onMerge(dup, target) })]
    }

    // MARK: التأكيد

    @ViewBuilder
    private var confirmOverlay: some View {
        if showConfirm {
            ZStack {
                DS.Color.textPrimary.opacity(DS.Opacity.tintStroke)
                    .onTapGesture { if !busy { showConfirm = false } }
                InboxDeleteConfirm(title: L10n.t("تأكيد الإخفاء", "Confirm hiding"),
                                   subtitle: L10n.t("يمكن إظهاره لاحقاً من صفحة العضو", "He can be shown again later"),
                                   sentence: Text(L10n.t("سيُخفى ", "")) + Text(verbatim: target.chainThreeName).fontWeight(.semibold)
                                       + Text(L10n.t(" من الشجرة، ويُبلَّغ مقدّم الطلب.", " will be hidden from the tree, and the requester notified.")),
                                   confirmTitle: L10n.t("نعم، أخفِه", "Yes, hide him"),
                                   icon: "eye.slash.fill",
                                   busy: busy,
                                   onBack: { if !busy { showConfirm = false } },
                                   onConfirm: {
                                       // «مشغول» قبل المهمة — الضغطة الثانية لا تبدأ إخفاءً ثانياً
                                       guard !busy else { return }
                                       setBusy(true)
                                       Task { await runDelete() }
                                   })
            }
            .transition(.opacity)
        }
    }

    private func runDelete() async {
        let failure = await onDelete()
        setBusy(false)
        showConfirm = false
        if let failure { errorText = failure }
    }
}

// MARK: - ٣) بلاغ على تعليق أو خبر

struct AdminReportBoxSubject: Identifiable {
    let request: AdminRequest
    /// تعليق (content_report على news_comments) أو خبر (news_report)
    let isComment: Bool
    var id: String { "report-\(request.id)" }
}

struct AdminReportBox: View {
    let subject: AdminReportBoxSubject
    let reporterName: String
    /// «اليوم 7:55 ص» (`InboxArabic.when`)
    let requestWhen: String?
    /// البلاغات الأخرى المعلّقة على المحتوى نفسه
    let otherReports: Int
    let canDecide: Bool
    /// اسم ثلاثي من الشجرة بمعرّف الكاتب (nil = الاسم المخزّن)
    var threeName: (UUID) -> String? = { _ in nil }
    /// يغلق كل بلاغات المحتوى: true = حذف المحتوى، false = رفض البلاغ — nil = نجح، وإلا رسالة تبقى داخل المربّع
    let onDecide: (_ deleteContent: Bool) async -> String?
    let onOpenNews: (UUID) -> Void
    var onBusy: (Bool) -> Void = { _ in }
    let onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct NewsRow: Decodable {
        let id: UUID
        let content: String?
        let author_id: UUID?
        let author_name: String?
    }

    @State private var content: String? = nil
    @State private var author: String? = nil
    @State private var newsId: UUID? = nil
    @State private var newsExcerpt: String? = nil
    @State private var loaded = false
    @State private var gone = false
    @State private var showConfirm = false
    @State private var busy = false
    @State private var busyReject = false
    @State private var errorText: String? = nil

    private var request: AdminRequest { subject.request }
    private var isComment: Bool { subject.isComment }
    private var contentId: UUID? { request.newValue.flatMap { UUID(uuidString: $0) } }
    private var anyBusy: Bool { busy || busyReject }

    /// «[تعليق] الكاتب — السبب: …» أو نصّ البلاغ نفسه (بلاغ الخبر)
    private var reason: String {
        let d = (request.details ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if let r = d.range(of: "— السبب:") ?? d.range(of: "— Reason:") {
            let text = String(d[r.upperBound...]).trimmingCharacters(in: .whitespaces)
            return text.isEmpty ? L10n.t("بلا سبب مكتوب", "No reason written") : text
        }
        if d.hasPrefix("[") { return L10n.t("بلا سبب مكتوب", "No reason written") }
        return d.isEmpty ? L10n.t("بلا سبب مكتوب", "No reason written") : d
    }

    private var kindWord: String { isComment ? L10n.t("التعليق", "the comment") : L10n.t("الخبر", "the post") }

    var body: some View {
        VStack(spacing: 0) {
            InboxBoxHeader(title: isComment ? L10n.t("بلاغ على تعليق", "Report on a comment") : L10n.t("بلاغ على خبر", "Report on a post"),
                           subtitle: [L10n.t("بلاغ", "Report"), requestWhen].compactMap { $0 }.joined(separator: " · "),
                           icon: "exclamationmark.triangle.fill", closeDisabled: anyBusy, onClose: onClose)
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: DS.Spacing.md) {
                    quote
                    VStack(spacing: 0) {
                        InboxFactRow(label: L10n.t("المبلِّغ", "Reporter"), value: reporterName)
                        Divider()
                        InboxFactRow(label: L10n.t("السبب", "Reason"), value: reason)
                        Divider()
                        InboxFactRow(label: L10n.t("بلاغات أخرى", "Other reports"),
                                     value: otherReportsLine)
                    }
                    InboxToneBox(tint: DS.Color.error, title: nil, lines: outcomes)
                    if let errorText {
                        DSNoteCard(errorText, icon: "exclamationmark.triangle.fill", tint: DS.Color.error)
                    }
                }
                .padding(DS.Spacing.lg)
            }
            InboxBoxFooter(note: nil, rejectTitle: L10n.t("رفض البلاغ", "Dismiss report"),
                           primaryTitle: isComment ? L10n.t("حذف التعليق", "Delete the comment") : L10n.t("حذف الخبر", "Delete the post"),
                           primary: .delete, primaryEnabled: canDecide && !busyReject, busy: anyBusy,
                           links: newsId.map { id in [(L10n.t("فتح الخبر ›", "Open the post ›"), { onOpenNews(id) })] } ?? [],
                           onReject: canDecide ? { start(delete: false) } : nil,
                           onPrimary: { errorText = nil; showConfirm = true })
        }
        .frame(height: InboxBoxSize.height)
        .dsPanelContentHeight(extra: -DS.Spacing.lg)
        .background(DS.Color.surface)
        .overlay { confirmOverlay }
        .animation(reduceMotion ? nil : DSMotion.fade, value: showConfirm)
        .interactiveDismissDisabled(anyBusy)
        .environment(\.layoutDirection, LanguageManager.shared.layoutDirection)
        .task { await load() }
    }

    /// مثل الأندرويد `reportOthersLine`: «لا بلاغات أخرى» · «بلاغ آخر…» · «بلاغان آخران…» · «N بلاغات أخرى…»
    private var otherReportsLine: String {
        let kind = isComment ? "التعليق" : "الخبر"
        switch otherReports {
        case 0: return L10n.t("لا بلاغات أخرى", "None")
        case 1: return L10n.t("بلاغ آخر على نفس \(kind)", "1 more on the same content")
        case 2: return L10n.t("بلاغان آخران على نفس \(kind)", "2 more on the same content")
        case 3...10: return L10n.t("\(otherReports) بلاغات أخرى على نفس \(kind)", "\(otherReports) more on the same content")
        default: return L10n.t("\(otherReports) بلاغاً آخر على نفس \(kind)", "\(otherReports) more on the same content")
        }
    }

    private var outcomes: [Text] {
        let closes = InboxArabic.reportsClose(otherReports + 1)
        return [
            Text(L10n.t("«حذف \(isComment ? "التعليق" : "الخبر")»: ", "Delete: ")).fontWeight(.semibold).foregroundColor(DS.Color.error)
                + Text(L10n.t("يُحذف \(isComment ? "التعليق" : "الخبر") \(closes) (بتأكيد ثانٍ).", "the content is deleted \(closes) (second confirm).")),
            Text(L10n.t("«رفض البلاغ»: ", "Dismiss: ")).fontWeight(.semibold)
                + Text(L10n.t("يبقى \(isComment ? "التعليق" : "الخبر") \(closes).", "the content stays \(closes)."))
        ]
    }

    @ViewBuilder
    private var quote: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            if !loaded {
                ProgressView().frame(maxWidth: .infinity)
            } else if gone {
                Text(L10n.t("\(isComment ? "التعليق" : "الخبر") غير موجود — ربما حُذف من قبل.",
                            "The content isn't there — it may have been deleted already."))
                    .dsFont(.body).foregroundColor(DS.Color.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(verbatim: "«" + (content ?? "") + "»")
                    .dsFont(.body)
                    .foregroundColor(DS.Color.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                Text(verbatim: byline)
                    .dsFont(.caption)
                    .foregroundColor(DS.Color.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(DS.Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous).fill(DS.Color.fieldFill))
        // الشريط الأحمر في بداية السطر (اليمين بالعربي)
        .overlay(alignment: .leading) {
            Rectangle().fill(DS.Color.error).frame(width: DS.Border.widthBold * 2)
        }
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var byline: String {
        let who = L10n.t("كتبه: \(author ?? "—")", "By \(author ?? "—")")
        guard isComment, let ex = newsExcerpt else { return who }
        return who + L10n.t(" · على خبر «\(ex)»", " · on «\(ex)»")
    }

    private static func excerpt(_ s: String?) -> String? {
        let line = (s ?? "").split(whereSeparator: \.isNewline).first.map(String.init)?
            .trimmingCharacters(in: .whitespaces) ?? ""
        guard !line.isEmpty else { return nil }
        return line.count > 30 ? String(line.prefix(30)) + "…" : line
    }

    private func authorName(id: UUID?, stored: String?) -> String? {
        id.flatMap(threeName) ?? stored
    }

    private func load() async {
        defer { loaded = true }
        guard let cid = contentId else { gone = true; return }
        let db = SupabaseConfig.client
        do {
            if isComment {
                let rows: [NewsCommentRecord] = try await db.from("news_comments").select()
                    .eq("id", value: cid.uuidString).limit(1).execute().value
                guard let c = rows.first else { gone = true; return }
                content = c.content
                author = authorName(id: c.author_id, stored: c.author_name)
                newsId = c.news_id
                let news: [NewsRow] = try await db.from("news").select("id,content,author_id,author_name")
                    .eq("id", value: c.news_id.uuidString).limit(1).execute().value
                newsExcerpt = Self.excerpt(news.first?.content)
            } else {
                let news: [NewsRow] = try await db.from("news").select("id,content,author_id,author_name")
                    .eq("id", value: cid.uuidString).limit(1).execute().value
                guard let n = news.first else { gone = true; return }
                content = n.content
                author = authorName(id: n.author_id, stored: n.author_name)
                newsId = n.id
            }
        } catch {
            Log.error("[ReportBox] load content: \(ErrorHelper.description(error))")
            errorText = L10n.t("تعذّر تحميل المحتوى.", "Couldn't load the content.")
        }
    }

    @ViewBuilder
    private var confirmOverlay: some View {
        if showConfirm {
            ZStack {
                DS.Color.textPrimary.opacity(DS.Opacity.tintStroke)
                    .onTapGesture { if !anyBusy { showConfirm = false } }
                InboxDeleteConfirm(sentence: Text(L10n.t("سيُحذف \(kindWord) نهائياً، \(InboxArabic.reportsClose(otherReports + 1))، ويُبلَّغ المبلِّغ.",
                                                         "\(kindWord.capitalized) will be deleted, \(InboxArabic.reportsClose(otherReports + 1)), and the reporter told.")),
                                   confirmTitle: L10n.t("نعم، احذفه", "Yes, delete it"),
                                   busy: busy,
                                   onBack: { if !anyBusy { showConfirm = false } },
                                   onConfirm: { start(delete: true) })
            }
            .transition(.opacity)
        }
    }

    /// «مشغول» قبل المهمة — الضغطة الثانية لا تبدأ قراراً ثانياً
    private func start(delete: Bool) {
        guard !anyBusy else { return }
        if delete { busy = true } else { busyReject = true }
        onBusy(true)
        errorText = nil
        Task { await decide(delete: delete) }
    }

    private func decide(delete: Bool) async {
        let failure = await onDecide(delete)
        busy = false
        busyReject = false
        onBusy(false)
        showConfirm = false
        if let failure { errorText = failure }
    }
}

// MARK: - ٤) الموافقة الجماعية على طلبات «إضافة ابن»

struct AdminBulkChildRow: Identifiable, Equatable {
    let id: UUID              // الطلب
    let name: String
    let father: String
    /// «ذكر»/«أنثى» — nil حين لم يُحمَّل الابن (لا يُكتب)
    let gender: String?
    /// سبب الاستبعاد (مكرّر محتمل / اسم ناقص) — nil = يُوافق عليه
    let flag: String?
}

struct AdminBulkChildBox: View {
    let rows: [AdminBulkChildRow]
    /// الموافقة على المختارين
    let onApprove: ([UUID]) async -> Void
    var onBusy: (Bool) -> Void = { _ in }
    let onClose: () -> Void

    @State private var selected: Set<UUID>
    @State private var reachedEnd = false
    @State private var busy = false

    init(rows: [AdminBulkChildRow], onApprove: @escaping ([UUID]) async -> Void,
         onBusy: @escaping (Bool) -> Void = { _ in }, onClose: @escaping () -> Void) {
        self.rows = rows
        self.onApprove = onApprove
        self.onBusy = onBusy
        self.onClose = onClose
        _selected = State(initialValue: Set(rows.filter { $0.flag == nil }.map(\.id)))
    }

    /// ما يُوافق عليه فعلاً: المحدّد وبلا تنبيه الآن (التنبيه قد يتغيّر بعد الفتح)
    private var approvable: [UUID] {
        rows.filter { $0.flag == nil && selected.contains($0.id) }.map(\.id)
    }

    var body: some View {
        VStack(spacing: 0) {
            InboxBoxHeader(title: L10n.t("الموافقة على طلبات إضافة ابن", "Approve son additions"),
                           subtitle: L10n.t("\(InboxArabic.requests(rows.count)) · راجع القائمة قبل الموافقة", "\(rows.count) requests · review before approving"),
                           icon: "person.badge.plus", closeDisabled: busy, onClose: onClose)
            HStack {
                Text(L10n.t("سيُضاف كل ابن تحت أبيه", "Each son is added under his father"))
                Spacer(minLength: DS.Spacing.sm)
                Text(L10n.t("\(approvable.count) محدّد من \(rows.count)", "\(approvable.count) of \(rows.count) selected"))
            }
            .dsFont(.caption).foregroundColor(DS.Color.textTertiary)
            .padding(.horizontal, DS.Spacing.lg)
            .padding(.top, DS.Spacing.md)
            .padding(.bottom, DS.Spacing.sm)
            Rectangle().fill(DS.Color.cardBorder).frame(height: DS.Border.width)
                .accessibilityHidden(true)
            ScrollView(showsIndicators: true) {
                LazyVStack(spacing: DS.Spacing.sm) {
                    ForEach(rows) { row in rowView(row) }
                    Color.clear.frame(height: 1)
                        .onAppear { reachedEnd = true }
                }
                .padding(DS.Spacing.lg)
            }
            InboxBoxFooter(note: reachedEnd ? L10n.t("المكرّر المحتمل والناقص خارج الموافقة", "Possible duplicates and incomplete names are excluded")
                                            : L10n.t("الزرّ يتفعّل بعد الوصول لآخر القائمة · المكرّر والناقص خارجها",
                                                     "The button unlocks at the end of the list · duplicates and incomplete names are excluded"),
                           rejectTitle: nil,
                           primaryTitle: L10n.t("الموافقة على \(approvable.count)", "Approve \(approvable.count)"),
                           primary: .approve, primaryEnabled: reachedEnd && !approvable.isEmpty, busy: busy,
                           onBack: onClose,
                           onPrimary: approve)
        }
        .frame(height: InboxBoxSize.height)
        .dsPanelContentHeight(extra: -DS.Spacing.lg)
        .background(DS.Color.surface)
        .interactiveDismissDisabled(busy)
        .environment(\.layoutDirection, LanguageManager.shared.layoutDirection)
    }

    /// «مشغول» قبل المهمة — الضغطة الثانية لا تبدأ موافقة ثانية
    private func approve() {
        guard !busy else { return }
        let ids = approvable
        guard !ids.isEmpty else { return }
        busy = true
        onBusy(true)
        Task {
            await onApprove(ids)
            busy = false
            onBusy(false)
        }
    }

    private func rowView(_ row: AdminBulkChildRow) -> some View {
        let on = selected.contains(row.id) && row.flag == nil
        let flagged = row.flag != nil
        let line = ([L10n.t("تحت \(row.father)", "Under \(row.father)")] + [row.gender].compactMap { $0 }).joined(separator: " · ")
            + (row.flag.map { " — " + $0 } ?? "")
        return Button {
            guard !flagged, !busy else { return }
            if selected.contains(row.id) { selected.remove(row.id) } else { selected.insert(row.id) }
        } label: {
            HStack(spacing: DS.Spacing.md) {
                // مربّع الاختيار في بداية السطر (اليمين بالعربي)
                Image(systemName: on ? "checkmark.square.fill" : "square")
                    .dsGlyph(DS.Glyph.lg)
                    .foregroundColor(on ? DS.Color.success : (flagged ? DS.Color.warning : DS.Color.textTertiary))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(verbatim: row.name.isEmpty ? L10n.t("بلا اسم", "No name") : row.name)
                        .dsFont(.rowTitle).fontWeight(.semibold).foregroundColor(DS.Color.textPrimary)
                    Text(verbatim: line)
                        .dsFont(.caption)
                        .foregroundColor(flagged ? DS.Color.warning : DS.Color.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: DS.Spacing.sm)
            }
            .padding(DS.Spacing.md)
            .background(RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous)
                .fill(flagged ? DS.Color.warning.opacity(DS.Opacity.tintFillSoft) : DS.Color.cardBackground))
            .overlay(RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous)
                .strokeBorder(flagged ? DS.Color.warning : DS.Color.cardBorder, lineWidth: flagged ? DS.Border.widthBold : DS.Border.width))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityHint(flagged ? L10n.t("مستبعد من الموافقة", "Excluded from approval") : "")
    }
}
