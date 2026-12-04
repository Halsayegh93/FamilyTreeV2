import Foundation
#if !ADMIN_LOGIC_TEST
import SwiftUI
import Combine
import Supabase
#endif

// MARK: - «المخفيون» في «العائلة» (طلب المالك ٢٠٢٦-١١-٣٠ «حطلي بالادارة بالعائلة المخفيين علشان نعرف منو مخفي منو اخفاه»)
//
// خيار «مخفيون» في «تصفية» العائلة ← «يحتاج مراجعة» (المالك: «المخفيون قسم للرجال و قسم للنساء بالتصفية يكون»): قسم
// «الرجال» وقسم «النساء» في قائمة «العائلة» نفسها (`AdminMembersPage`، القواعد `AdminPeopleLogic.hiddenMode`) — من أُخفي
// من شجرة العائلة ومن شجرة النساء، ومن أخفاه ومتى، و«بطلب من» إن أُخفي بطلب معتمد، و«أخفاها أهلها». المصدر الواحد دالة
// السيرفر `hidden_members_report()` (المالك والمدير والمراقب — ترحيل 20261130190000): بلا ما يُخفى تلقائياً (حسابات
// النساء، أبناء البنات، المعلّقون، بيانات التجربة). «من أخفاه» يُختم من ذلك اليوم (`trg_profiles_hidden_stamp`)؛ ما قبله
// «غير معروف» إلا ما أُخفي بطلب معتمد. صفّ شجرة العائلة يفتح ورقة العضو (بيت «إظهار في الشجرة»)، وصفّ شجرة النساء مربّع
// المرأة (`WomanDetailSheet`) — ولو لم تكن في القائمة المحمّلة (تُجلب عقدتها بمعرّفها)، وبعد الإظهار من أيّهما تُجلب القائمة
// من جديد. كان مربّعاً رابعاً في «يحتاج مراجعتك» بصفحة — حُذفا.
// نصوص إصلاحات المنتقد (٢٠٢٦-١١-٣٠): من أخفاه غير معروف = «لا نعرف من أخفاه — قبل 30 نوفمبر» («أخفاها» للأنثى؛ بالسنة إن
// لم تكن السنة نفسها)، والتاريخ بالسنة إن لم يكن هذا العام (`AdminAppLogic.dayMonth`)، و«بطلب منه/منها» حين `requested_by` =
// معرّفه (لا بمقارنة الاسم).
//
// المنطق الخالص يُفحص بلا محاكي:
//   xcrun swiftc -D ADMIN_LOGIC_TEST -o /tmp/hm1-logic \
//     FamilyTreeV2/FamilyTreeV2/Views/Features/Admin/AdminContracts.swift \
//     FamilyTreeV2/FamilyTreeV2/Views/Features/Admin/AdminAppAreaLogic.swift \
//     FamilyTreeV2/FamilyTreeV2/Views/Features/Admin/AdminHiddenMembers.swift tests/admin-redesign/HM1/main.swift && /tmp/hm1-logic

/// صفّ من `hidden_members_report()`
nonisolated struct AdminHiddenMember: Decodable, Identifiable, Equatable, Hashable {
    let id: UUID
    /// "men" شجرة العائلة · "women" شجرة النساء
    let tree: String
    let fullName: String
    let gender: String?
    let isDeceased: Bool
    let hiddenAt: String?
    let hiddenBy: UUID?
    let hiddenByName: String?
    let hiddenByFamily: Bool
    /// صاحب الطلب المعتمد الذي أُخفي به (خلال ساعة من الإخفاء — السيرفر) — = `id` يعني «بطلب منه»
    let requestedBy: UUID?
    let requestedByName: String?
    let requestedAt: String?

    enum CodingKeys: String, CodingKey {
        case id, tree, gender
        case fullName = "full_name"
        case isDeceased = "is_deceased"
        case hiddenAt = "hidden_at"
        case hiddenBy = "hidden_by"
        case hiddenByName = "hidden_by_name"
        case hiddenByFamily = "hidden_by_family"
        case requestedBy = "requested_by"
        case requestedByName = "requested_by_name"
        case requestedAt = "requested_at"
    }

    var isMenTree: Bool { tree != "women" }
    var isFemale: Bool { (gender ?? "").lowercased() == "female" }
}

nonisolated enum AdminHiddenMembersLogic {
    /// أول أربعة أجزاء من الاسم («حسين خالد جعفر محمد») — الاسم كاملاً للقارئ الصوتي
    static func shortName(_ full: String, parts: Int = 4) -> String {
        let words = full.split(whereSeparator: \.isWhitespace)
        guard words.count > parts else { return full.trimmingCharacters(in: .whitespaces) }
        return words.prefix(parts).joined(separator: " ")
    }

    /// يوم بدء ختم «من أخفاه» (`trg_profiles_hidden_stamp`، الترحيل 20261130190000) — ما قبله لا يُعرف من أخفاه
    static let stampStart = DateComponents(year: 2026, month: 11, day: 30)

    /// «قبل 30 نوفمبر» (أرقام لاتينية كبقية التطبيق) — بالسنة («قبل 30 نوفمبر 2026») حين لا تكون السنة نفسها
    static func beforeStamp(now: Date = Date(), calendar: Calendar = .current) -> String {
        let sameYear = calendar.component(.year, from: now) == stampStart.year
        return sameYear ? L10n.t("قبل 30 نوفمبر", "before 30 November")
                        : L10n.t("قبل 30 نوفمبر 2026", "before 30 November 2026")
    }

    /// السطر الأول: «أخفاه فلان · 25 نوفمبر» · «أخفاها أهلها · …» · «لا نعرف من أخفاه — قبل 30 نوفمبر»
    /// - date: يوم الإخفاء كما يُعرض (`AdminAppLogic.dayMonth` — بالسنة إن لم يكن هذا العام)
    static func byLine(_ m: AdminHiddenMember, date: String?, now: Date = Date(), calendar: Calendar = .current) -> String {
        let verb = m.isFemale ? L10n.t("أخفاها", "Hidden by") : L10n.t("أخفاه", "Hidden by")
        if m.hiddenByFamily {
            let who = m.isFemale ? L10n.t("أخفاها أهلها", "Hidden by her family") : L10n.t("أخفاه أهله", "Hidden by his family")
            return [who, date].compactMap { $0 }.joined(separator: " · ")
        }
        if let name = m.hiddenByName?.trimmingCharacters(in: .whitespaces), !name.isEmpty {
            return ["\(verb) \(shortName(name, parts: 3))", date].compactMap { $0 }.joined(separator: " · ")
        }
        let who = m.isFemale ? L10n.t("لا نعرف من أخفاها", "We don't know who hid her")
                             : L10n.t("لا نعرف من أخفاه", "We don't know who hid him")
        return "\(who) — \(beforeStamp(now: now, calendar: calendar))"
    }

    /// السطر الثاني: «بطلب منه/منها» (`requested_by` = معرّفه — طلب عن نفسه) · «بطلب من فلان» · nil
    static func requestLine(_ m: AdminHiddenMember) -> String? {
        if let by = m.requestedBy, by == m.id {
            return m.isFemale ? L10n.t("بطلب منها", "At her request") : L10n.t("بطلب منه", "At his request")
        }
        guard let r = m.requestedByName?.trimmingCharacters(in: .whitespaces), !r.isEmpty else { return nil }
        return L10n.t("بطلب من \(shortName(r, parts: 3))", "Requested by \(shortName(r, parts: 3))")
    }

    /// القسمان بالجنس (طلب المالك ٢٠٢٦-١١-٣٠ «اي ذكر حاط مخفي و اي انثى حاطه مخفية»): «الرجال» كل ذكر مخفي — من شجرة
    /// العائلة أو ابن بنت مخفي في شجرة النساء — و«النساء» كل أنثى مخفية. الشخص الواحد في الشجرتين (ابن البنت بعقدتين
    /// بمعرّف واحد) صفّ واحد: يُفضَّل ما يُعرف فيه من أخفاه. بترتيب السيرفر (الأحدث إخفاءً أولاً، ثم بلا تاريخ بالاسم)
    static func split(_ rows: [AdminHiddenMember]) -> (men: [AdminHiddenMember], women: [AdminHiddenMember]) {
        var best: [UUID: AdminHiddenMember] = [:]
        var order: [UUID] = []
        for r in rows {
            if let old = best[r.id] {
                let known = { (m: AdminHiddenMember) in m.hiddenByName != nil || m.hiddenByFamily }
                if !known(old) && known(r) { best[r.id] = r }
            } else {
                best[r.id] = r
                order.append(r.id)
            }
        }
        let unique = order.compactMap { best[$0] }
        return (unique.filter { !$0.isFemale }, unique.filter(\.isFemale))
    }
}

#if !ADMIN_LOGIC_TEST

/// مخزن القائمة — صفوف «مخفيون» وأعدادها في «العائلة» من مصدر واحد
@MainActor
final class AdminHiddenMembersStore: ObservableObject {
    static let shared = AdminHiddenMembersStore()
    @Published private(set) var rows: [AdminHiddenMember]?
    @Published private(set) var health: AdminStoreHealth = .idle
    private var inFlight = false

    func refresh(force: Bool = false) async {
        if inFlight { return }
        if !force, case .loaded(let at) = health, Date().timeIntervalSince(at) < 60 { return }
        inFlight = true
        defer { inFlight = false }
        if rows == nil { health = .loading }
        do {
            let fetched: [AdminHiddenMember] = try await SupabaseConfig.client
                .rpc("hidden_members_report").execute().value
            rows = fetched
            health = .loaded(at: Date())
        } catch {
            if Log.isCancellation(error) {
                if rows == nil { health = .idle }
                return
            }
            Log.error("hidden_members_report: \(error.localizedDescription)")
            if "\(error)".contains("not_allowed") || "\(error)".contains("42501") {
                health = .denied
            } else {
                health = .failed(lastGood: health.lastGood)
            }
        }
    }
}

/// صفّ «مخفيون» في قائمة «العائلة» بشكل صفوفها: الصورة · الاسم (أربعة أجزاء) · «أخفاه فلان · 25 نوفمبر» · «بطلب من فلان» ·
/// «متوفى» · السهم حين يفتح شيئاً
struct AdminHiddenMemberRow: View {
    let member: AdminHiddenMember
    let avatarUrl: String?
    let byLine: String
    let requestLine: String?
    let chevron: Bool

    private var tint: Color {
        if member.isDeceased { return DS.Color.deceased }
        return member.isFemale ? DS.Color.female : DS.Color.slate
    }

    var body: some View {
        let name = AdminHiddenMembersLogic.shortName(member.fullName)
        HStack(spacing: DS.Spacing.md) {
            Group {
                if member.isDeceased {
                    DSMemberAvatar(name: name, avatarUrl: avatarUrl, size: DS.Icon.avatar, roleColor: tint).grayscale(1)
                } else {
                    DSMemberAvatar(name: name, avatarUrl: avatarUrl, size: DS.Icon.avatar, roleColor: tint)
                }
            }
            // الدائرة ٤٠ ثابتة — حرفها لا يخرج منها بالخط الكبير (البند ١٧)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text(verbatim: name)
                    .dsFont(.hubRow)
                    .foregroundColor(DS.Color.textPrimary)
                    .dsNameLines()
                HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.xs) {
                    Image(systemName: "eye.slash")
                        .dsGlyph(DS.Glyph.xs, weight: .semibold)
                        .accessibilityHidden(true)
                    Text(verbatim: byLine)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .dsFont(.footnote)
                .foregroundColor(member.hiddenByName == nil && !member.hiddenByFamily
                                 ? DS.Color.textTertiary : DS.Color.textSecondary)
                if let requestLine {
                    Text(verbatim: requestLine)
                        .dsFont(.footnote)
                        .foregroundColor(DS.Color.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: DS.Spacing.xs)
            if member.isDeceased {
                Text(member.isFemale ? L10n.t("متوفاة", "Deceased") : L10n.t("متوفى", "Deceased"))
                    .dsFont(.chip)
                    .foregroundColor(DS.Color.textTertiary)
                    .fixedSize()
            }
            if chevron { DSChevron() }
        }
        .padding(.vertical, DS.Spacing.sm)
        .frame(maxWidth: .infinity, minHeight: DS.Icon.tapTarget, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [member.fullName, byLine, requestLine].compactMap { $0 }
            .joined(separator: L10n.t("، ", ", "))))
        .accessibilityAddTraits(chevron ? .isButton : [])
    }
}

#endif
