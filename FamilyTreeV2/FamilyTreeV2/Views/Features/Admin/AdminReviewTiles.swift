import Foundation
#if !ADMIN_LOGIC_TEST
import SwiftUI
#endif

// MARK: - «يحتاج مراجعتك» مربّعات في أعلى «العائلة» (اختيار المالك «ب · ثلاثة في كل صف»، ٢٠٢٦-١١-٢٨)
//
// بدل بطاقة «يحتاج مراجعتك» وصفّ «المكرر والأخطاء» تحتها: شبكة مربّعات، ثلاثة في كل صف. كل مربّع = مربّع أيقونة ملوّن ·
// رقم كبير بلون المربّع (رمادي حين صفر أو قبل وصوله) · اسم قصير. الضغط يفتح الصفحة الموجودة نفسها (لا صفحة جديدة):
//   المكرر والأخطاء ← `AdminIssuesPage` · مشكلات الشجرة ← قائمتها · تواريخ وفاة ناقصة ← `DeathDatesCampaignPage` ·
//   مسجّلون بلا صورة ← `AdminPhotoNudgePage` · متزوجة بلا زوج مربوط ← `AdminIssuesPage` (قسمها هناك) ·
//   ثم بقية قوائم «يحتاج مراجعتك» الحقيقية (هل ما زالوا أحياء؟ · بيانات ناقصة · لم يفتحوا التطبيق · لم يدخلوا منذ 21 يوماً).
// دمج (طلب المالك ٢٠٢٦-١١-٢٩): «مشكلات الشجرة» و«المكرر والأخطاء» و«متزوجة بلا زوج مربوط» مربّع واحد «المكرر والأخطاء»
// (كلها تفتح `AdminIssuesPage` بأقسامها الثلاثة) — رقمه مجموعها، وسطره الصغير ما فيه («مكرر 3 · مشكلات 2 · بلا زوج 1»).
// الأعداد من المصادر نفسها (`AdminReviewHubCounts`، `AdminIssuesData`). الصفر لا يفتح شيئاً. فراغ آخر صفّ يُملأ بمربّع هادئ
// «✓ الباقي سليم». من أحجام إمكانية الوصول: صفوف بعرض الصفحة (الأيقونة · الاسم · الرقم)، ومع XXXL عمودان.
//
// المنطق الخالص (الترتيب، لون الرقم، المربّع الهادئ) يُفحص بلا محاكي:
//   xcrun swiftc -D ADMIN_LOGIC_TEST -o /tmp/rt1-logic \
//     FamilyTreeV2/FamilyTreeV2/Views/Features/Admin/AdminContracts.swift \
//     FamilyTreeV2/FamilyTreeV2/Views/Features/Admin/AdminReviewTiles.swift tests/admin-redesign/RT1/main.swift && /tmp/rt1-logic

/// مربّع في «يحتاج مراجعتك» — بالترتيب المعروض
nonisolated enum AdminReviewTileKind: String, CaseIterable, Hashable {
    case issues, lifeDeath, photos

    /// الاسم الكامل (القارئ الصوتي، ومربّعات صفوف أحجام إمكانية الوصول)
    var title: String {
        switch self {
        case .issues:    return L10n.t("المكرر والأخطاء", "Duplicates & errors")
        case .lifeDeath: return L10n.t("الأحياء والوفيات", "Living & deaths")
        case .photos:    return L10n.t("مسجّلون بلا صورة", "Registered, no photo")
        }
    }

    /// الكلمة تحت الرقم — سطر واحد لا يصغر (مربّعات «العائلة» بترتيب «الوارد» ٢٠٢٦-١٢-٠١): «مسجّلون بلا صورة» لا تتّسع
    /// فصارت «بلا صورة» وتحتها «من المسجّلين» (`note`)
    var word: String {
        switch self {
        case .photos: return L10n.t("بلا صورة", "No photo")
        case .issues, .lifeDeath: return title
        }
    }

    /// سطر رمادي ثابت تحت الكلمة — nil = بلا سطر ثابت
    var note: String? {
        switch self {
        case .photos: return L10n.t("من المسجّلين", "Registered")
        case .issues, .lifeDeath: return nil
        }
    }

    /// رمز SF في مربّع الأيقونة
    var icon: String {
        switch self {
        case .issues:    return "arrow.left.arrow.right"
        case .lifeDeath: return "heart.text.square.fill"
        case .photos:    return "person.crop.circle.badge.exclamationmark"
        }
    }
}

nonisolated enum AdminReviewTilesLogic {
    /// ثلاثة في كل صف (اختيار المالك «ب»)
    static let columns = 3

    /// المربّعات الظاهرة بترتيبها (ثلاثة في صفّ واحد — «الأحياء والوفيات» يضمّ «هل ما زالوا أحياء؟» و«تواريخ وفاة ناقصة»،
    /// ٢٠٢٦-١١-٢٩؛ كانت أربعة — «المكرر والأخطاء» يضمّ مشكلات الشجرة والمتزوجات بلا زوج؛ «بيانات ناقصة» و«لم
    /// يفتحوا التطبيق» و«غائبون 21 يوماً» صارت فلاتر «يحتاج مراجعة» في «تصفية» القائمة نفسها — ٢٠٢٦-١١-٢٩)
    static var kinds: [AdminReviewTileKind] { AdminReviewTileKind.allCases }

    /// لون الرقم: بلون المربّع حين فيه أحد، ورمادي حين صفر أو قبل وصول الرقم
    enum NumberTone: Equatable { case tinted, grey }

    static func tone(_ count: Int?) -> NumberTone {
        guard let count, count > 0 else { return .grey }
        return .tinted
    }

    /// «17» · «2,177» · «0» · «—» قبل وصوله
    static func text(_ count: Int?) -> String {
        guard let count else { return AdminStoreHealthText.placeholder }
        return AdminNumberText.grouped(max(0, count))
    }

    /// المربّع يفتح صفحته: فيه أحد، أو لم يصل رقمه بعد (الصفحة تعدّ بنفسها) — الصفر لا يفتح شيئاً
    static func opens(_ count: Int?) -> Bool {
        guard let count else { return true }
        return count > 0
    }

    /// مربّع «✓ الباقي سليم» يملأ فراغ آخر صفّ (واحد فقط، وحين يكون فراغ) — وبعد وصول كل الأرقام فقط (`allArrived`):
    /// لا «سليم» أثناء التحميل ولا ورقم ما زال «—»
    static func showsFiller(tileCount: Int, columns: Int = columns, allArrived: Bool = true) -> Bool {
        guard allArrived, columns > 1, tileCount > 0 else { return false }
        return tileCount % columns != 0
    }

    /// المكرر وحده: الأسماء المكررة والأرقام بدون أسماء (قسم «المكرر» في الصفحة)
    static func issuesCount(duplicates: Int, nameless: Int) -> Int { duplicates + nameless }

    /// رقم مربّع «المكرر والأخطاء» المدموج = المكرر + مشكلات الشجرة + متزوجة بلا زوج مربوط. nil حتى يصل المكرر
    /// (بيت الرقم)؛ الغائب من الآخرَين صفر (المراقب لا يرى المتزوجات)
    static func mergedIssues(duplicates: Int?, problems: Int?, married: Int?) -> Int? {
        guard let duplicates else { return nil }
        return max(0, duplicates) + max(0, problems ?? 0) + max(0, married ?? 0)
    }

    /// رقم «الأحياء والوفيات» = من لم يُراجَع + تواريخ ناقصة (nil حتى يصل أحدهما؛ الغائب صفر)
    static func lifeDeathCount(living: Int?, death: Int?) -> Int? {
        guard living != nil || death != nil else { return nil }
        return max(0, living ?? 0) + max(0, death ?? 0)
    }

    /// سطره: «تحقّق 549 · تواريخ 363» (غير الصفر فقط)
    static func lifeDeathSummary(living: Int?, death: Int?) -> String? {
        let parts = lifeDeathLines(living: living, death: death)
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// أجزاء سطره — كل رقم في سطر تحت الكلمة في المربّع: «تحقّق 549» ثم «تواريخ 363»
    static func lifeDeathLines(living: Int?, death: Int?) -> [String] {
        var parts: [String] = []
        if let l = living, l > 0 { parts.append(L10n.t("تحقّق", "Check") + " " + AdminNumberText.grouped(l)) }
        if let d = death, d > 0 { parts.append(L10n.t("تواريخ", "Dates") + " " + AdminNumberText.grouped(d)) }
        return parts
    }

    /// سطر المربّع: ما فيه بإيجاز — «مكرر 3 · مشكلات 2 · بلا زوج 1» (غير الصفر فقط؛ nil حين لا شيء)
    static func issuesSummary(duplicates: Int?, problems: Int?, married: Int?) -> String? {
        let parts = issuesLines(duplicates: duplicates, problems: problems, married: married)
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// أجزاء سطره — كل رقم في سطر: «مكرر 3» · «مشكلات 2» · «بلا زوج 1»
    static func issuesLines(duplicates: Int?, problems: Int?, married: Int?) -> [String] {
        var parts: [String] = []
        if let d = duplicates, d > 0 { parts.append(L10n.t("مكرر", "Duplicates") + " " + AdminNumberText.grouped(d)) }
        if let p = problems, p > 0 { parts.append(L10n.t("مشكلات", "Problems") + " " + AdminNumberText.grouped(p)) }
        if let m = married, m > 0 { parts.append(L10n.t("بلا زوج", "No husband") + " " + AdminNumberText.grouped(m)) }
        return parts
    }

    /// الأسطر الرمادية تحت كلمة المربّع (كل رقم في سطر): ما فيه، أو سطره الثابت («من المسجّلين») — الملخّص يُقسم على « · »
    static func tileLines(_ kind: AdminReviewTileKind, summary: String?) -> [String] {
        if let summary, !summary.isEmpty {
            return summary.components(separatedBy: " · ").filter { !$0.isEmpty }
        }
        return kind.note.map { [$0] } ?? []
    }
}

#if !ADMIN_LOGIC_TEST

extension AdminReviewTileKind {
    /// تعبئة مربّع الأيقونة (رمز أبيض) — عائلة الكحلي والذهبي حسب المعنى
    var fill: Color {
        switch self {
        case .issues:    return DS.Color.goldFill
        case .lifeDeath: return DS.Color.saduFill
        case .photos:    return DS.Color.seaFill
        }
    }

    /// لون الرقم (مقروء على الأبيض والأسود)
    var ink: Color {
        switch self {
        case .issues:    return DS.Color.accent
        case .lifeDeath: return DS.Color.sadu
        case .photos:    return DS.Color.sea
        }
    }

    /// قائمة «يحتاج مراجعتك» وراء المربّع (nil = «المكرر والأخطاء» — صفحة المكرر بأقسامها الثلاثة)
    var hubList: AdminReviewHubLogic.List? {
        switch self {
        case .photos:    return .photos
        case .issues, .lifeDeath: return nil
        }
    }

    /// الصفحة الموجودة التي يفتحها
    func page() -> AnyView {
        switch self {
        case .issues:           return AnyView(AdminIssuesPage())
        case .lifeDeath:        return AnyView(AdminLifeDeathPage())
        case .photos:           return AnyView(AdminPhotoNudgePage())
        default:
            guard let review = hubList?.review else { return AnyView(EmptyView()) }
            return AnyView(AdminReviewListPage(review: review, branchSet: nil))
        }
    }
}

/// شبكة «يحتاج مراجعتك»: عنوانها الصغير ثم المربّعات
struct AdminReviewTilesSection: View {
    /// عدد كل مربّع — nil = لم يصل بعد («—» رمادي)
    let counts: [AdminReviewTileKind: Int]
    let kinds: [AdminReviewTileKind]
    /// سطر «المكرر والأخطاء» الصغير («مكرر 3 · مشكلات 2 · بلا زوج 1») — nil بلا سطر
    var issuesLine: String? = nil
    /// سطر «الأحياء والوفيات» («تحقّق 549 · تواريخ 363»)
    var lifeDeathLine: String? = nil
    @Environment(\.dynamicTypeSize) private var typeSize
    /// الفتح «يتوسّع» من المربّع (طلب المالك ٢٠٢٦-١١-٢٨ — `adminZoomSource`/`adminZoomDestination`، iOS 18)
    @Namespace private var zoom

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Hub.sectionHeadingGap) {
            AdminSectionLabel(title: AdminAreaGroup.review.title)
            if typeSize.isAccessibilitySize {
                // صفوف بعرض الصفحة — لا قصّ للاسم الطويل
                VStack(spacing: DS.Spacing.sm) {
                    ForEach(kinds, id: \.self) { kind in tile(kind, row: true) }
                }
            } else {
                let columns = typeSize >= .xxxLarge ? 2 : AdminReviewTilesLogic.columns
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: DS.Spacing.sm, alignment: .top),
                                         count: columns),
                          spacing: DS.Spacing.sm) {
                    ForEach(kinds, id: \.self) { kind in tile(kind, row: false) }
                    if AdminReviewTilesLogic.showsFiller(tileCount: kinds.count, columns: columns,
                                                         allArrived: kinds.allSatisfy { counts[$0] != nil }) {
                        AdminReviewFillerTile()
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func tile(_ kind: AdminReviewTileKind, row: Bool) -> some View {
        let count = counts[kind]
        let line = kind == .issues ? issuesLine : (kind == .lifeDeath ? lifeDeathLine : nil)
        let face = AdminReviewTileFace(kind: kind, count: count, row: row, line: line)
        let spoken = "\(kind.title): \(count == nil ? AdminStoreHealthText.loading : AdminReviewTilesLogic.text(count))"
            + (line.map { L10n.t("، ", ", ") + $0 } ?? "")
        if AdminReviewTilesLogic.opens(count) {
            NavigationLink {
                AdminLazyPage { AnyView(kind.page().adminBackTitle(AdminArea.family.title).adminArea(.family)) }
                    .adminZoomDestination(kind, in: zoom)
            } label: { face.adminZoomSource(kind, in: zoom) }
            .buttonStyle(AdminTilePressStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: spoken))
            .accessibilityHint(L10n.t("يفتح القائمة", "Opens the list"))
            .accessibilityAddTraits(.isButton)
        } else {
            face
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: spoken))
        }
    }
}

/// وجه المربّع: مربّع الأيقونة · الرقم الكبير بلون المربّع (رمادي للصفر) · الاسم القصير — كل مربّعات الصف بطول واحد
private struct AdminReviewTileFace: View {
    let kind: AdminReviewTileKind
    let count: Int?
    /// من أحجام إمكانية الوصول: صفّ (الأيقونة · الاسم · الرقم)
    let row: Bool
    /// سطر صغير تحت الاسم (ما في «المكرر والأخطاء») — يصغر ثم يُقصّ إن ضاق
    var line: String? = nil

    var body: some View {
        let tinted = AdminReviewTilesLogic.tone(count) == .tinted
        let number = Text(verbatim: AdminReviewTilesLogic.text(count))
            .dsFont(.hubKPI)
            .monospacedDigit()
            .foregroundColor(tinted ? kind.ink : DS.Color.textTertiary)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        let title = Text(kind.title)
            .dsFont(.hubLabel)
            .foregroundColor(DS.Color.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
        // صفوف أحجام إمكانية الوصول: كل رقم في سطر (لا ينكسر «بلا زوج 7» في منتصفه)
        let sub = line.map { text in
            Text(verbatim: AdminReviewTilesLogic.tileLines(kind, summary: text).joined(separator: "\n"))
                .dsFont(.subtitle)
                .monospacedDigit()
                .foregroundColor(DS.Color.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        Group {
            if row {
                HStack(spacing: DS.Spacing.md) {
                    icon
                    VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                        title
                        if let sub { sub }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    number
                }
                .padding(DS.Hub.cardPadding)
            } else {
                // مكوّن مربّعات «الوارد» نفسه (`AdminCountTileFace`، ترتيب «العائلة» «أ» ٢٠٢٦-١٢-٠١) على الأبيض بإطار البطاقة:
                // الرقم ورمز صغير بلون المربّع (حبره المقروء بالوضعين) فوق، الكلمة تحته سطراً واحداً، ثم الأسطر الرمادية (كل رقم في سطر).
                // الصفر وقبل الوصول باهتان (والصفر لا يُضغط — `AdminReviewTilesLogic.opens`)
                AdminCountTileFace(number: AdminReviewTilesLogic.text(count), icon: kind.icon, label: kind.word,
                                   numberInk: tinted ? kind.ink : DS.Color.textTertiary,
                                   iconInk: tinted ? kind.ink : DS.Color.textTertiary,
                                   labelInk: tinted ? DS.Color.textPrimary : DS.Color.textSecondary,
                                   lines: AdminReviewTilesLogic.tileLines(kind, summary: line))
                .padding(.horizontal, DS.Spacing.sm)
                .padding(.vertical, DS.Spacing.md)
                .frame(maxWidth: .infinity, minHeight: DS.Hub.inboxTileHeight, maxHeight: .infinity, alignment: .top)
            }
        }
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: DS.Hub.cardRadius, style: .continuous).fill(DS.Color.cardBackground))
        .overlay(RoundedRectangle(cornerRadius: DS.Hub.cardRadius, style: .continuous)
            .strokeBorder(DS.Hub.cardStroke, lineWidth: DS.Card.strokeWidth))
        .contentShape(RoundedRectangle(cornerRadius: DS.Hub.cardRadius, style: .continuous))
    }

    private var icon: some View {
        Image(systemName: kind.icon)
            .dsGlyph(DS.Glyph.md, weight: .semibold)
            .foregroundColor(DS.Color.textOnPrimary)
            .frame(width: DS.Icon.row, height: DS.Icon.row)
            .background(RoundedRectangle(cornerRadius: DS.Hub.tileIconRadius, style: .continuous).fill(kind.fill))
            .accessibilityHidden(true)
    }
}

/// «✓ الباقي سليم» — مربّع هادئ يملأ فراغ آخر صفّ (بلا إطار ممتلئ ولا ضغطة)
private struct AdminReviewFillerTile: View {
    var body: some View {
        VStack(spacing: DS.Spacing.xs) {
            Image(systemName: "checkmark")
                .dsGlyph(DS.Glyph.sm, weight: .semibold)
            Text(L10n.t("الباقي سليم", "The rest is fine"))
                .dsFont(.hubLabel)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundColor(DS.Color.textTertiary)
        .padding(DS.Spacing.sm)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(RoundedRectangle(cornerRadius: DS.Hub.cardRadius, style: .continuous)
            .strokeBorder(DS.Color.textTertiary.opacity(DS.Opacity.cardStroke),
                          style: StrokeStyle(lineWidth: DS.Border.width, dash: [DS.Spacing.xs])))
        .accessibilityElement(children: .combine)
    }
}

#endif
