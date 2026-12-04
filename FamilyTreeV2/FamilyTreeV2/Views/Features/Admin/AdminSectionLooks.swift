import Foundation
#if !ADMIN_LOGIC_TEST
import SwiftUI
#endif

// MARK: - «العائلة» و«المناسبات والإعلانات» بترتيب «الوارد» (اختيار المالك ٢٠٢٦-١٢-٠١ — «العائلة» الشكل «أ»، «المناسبات» «أ»)
//
// المواصفة والعيّنة: reports/app-review/admin-org/sections-2026-12-01/spec.md (family.png · occasions.png). القرار في مكان واحد،
// والأندرويد ينفّذ الأسماء والقيم نفسها:
//   ١) `AdminMemberStatusLook`: حال العضو ← الكلمة (بجنسها) · لون الكلمة · تعبئة المربّع الصغير على ركن الصورة (أو لا مربّع
//      لـ«بدون حساب») · رمزه · التفاصيل («مواليد 1958» للحي، «عام 2019» للمتوفى — من البيانات وحدها، والميلاد المخفي لا يُكتب
//      لمن لا يحق له) · جملة القارئ الصوتي «الاسم، الحال، التفاصيل».
//   ٢) `AdminOccasionTypeLook`: نوع المناسبة ← الكلمة · التعبئة · لون الكلمة · الرمز · هل يظهر حرف الشخص على ركن المربّع.
//      ومربّعات رأس «المناسبات» الثلاثة (`AdminOccasionHeaderTile`) وصفوف الباب (`AdminOccasionDoor`).
// الألوان أسماء توكنات (`AdminLookColor` = اسم `DS.Color` في الآيفون و`ds*` في الأندرويد)، والرموز أسماء (`AdminLookIcon`).
// منطق خالص (Foundation) يُفحص بلا محاكي:
//   xcrun swiftc -D ADMIN_LOGIC_TEST -o /tmp/sl1-logic \
//     FamilyTreeV2/FamilyTreeV2/Views/Features/Admin/AdminContracts.swift \
//     FamilyTreeV2/FamilyTreeV2/Views/Features/Admin/AdminReviewTiles.swift \
//     FamilyTreeV2/FamilyTreeV2/Views/Features/Admin/AdminOccasionsLogic.swift \
//     FamilyTreeV2/FamilyTreeV2/Views/Features/Admin/AdminSectionLooks.swift tests/admin-redesign/SL1/main.swift && /tmp/sl1-logic

/// توكن لون — الاسم نفسه في التطبيقين (`DS.Color.<name>` / `ds<Name>`)
nonisolated enum AdminLookColor: String, CaseIterable, Hashable {
    // التعبئات تحت الأبيض (ثابتة بالوضعين إلا الكحلي: #172536 / #2B5F90)
    case primaryFill, slateFill, inkMutedFill, goldFill, saduFill, palmFill
    // ألوان الكلمة (مقروءة على الأبيض والداكن)
    case primary, slate, textSecondary, textTertiary, sadu, palm, accent
}

/// رمز من رموز التطبيق — الاسم الواحد للتطبيقين (الآيفون: `sfSymbol`)
nonisolated enum AdminLookIcon: String, CaseIterable, Hashable {
    /// شخص ✓ — مسجّل
    case personCheck
    /// ورقة — متوفى · وفاة
    case leaf
    /// قفل — موقوف
    case lock
    /// تقويم — ذكرى
    case calendar
    /// قلب — فرح
    case heart
    /// مكبّر صوت — إعلان
    case megaphone
    /// ساعة — «مجدولة»
    case clock
    /// تقويم بتنبيه — «متوفون بلا تاريخ وفاة كامل»
    case calendarAlert
    /// جريدة — «المنشور»
    case newspaper
    /// جهاز بموجات — «تصل الإشعارات إلى N جهازاً»
    case devices
}

// MARK: - ١) حال العضو

nonisolated struct AdminMemberStatusLook: Equatable {
    /// الحالات الظاهرة في قوائم «العائلة» — «طلب انضمام قيد المراجعة» لا يظهر فيها (بيته «الوارد»)
    enum Kind: String, CaseIterable, Hashable {
        case registered, deceased, frozen, treeOnly
    }

    let kind: Kind
    /// «مسجّل» · «متوفى» · «موقوف» · «بدون حساب» (والمؤنث «مسجّلة» · «متوفاة» · «موقوفة»)
    let word: String
    /// لون الكلمة (١٣ شبه عريض أول السطر الثاني)
    let ink: AdminLookColor
    /// تعبئة المربّع الصغير على ركن الصورة — nil = بلا مربّع («بدون حساب»: الأكثر، فتبقى القائمة هادئة)
    let badge: AdminLookColor?
    /// رمز المربّع الأبيض — nil مع nil
    let icon: AdminLookIcon?
    /// «مواليد 1958» · «عام 2019» · سطر المراجعة («آخر دخول قبل 3 أيام») — nil = الكلمة وحدها
    let detail: String?

    /// «مسجّل · مواليد 1991» أو «بدون حساب»
    var line: String { detail.map { "\(word) · \($0)" } ?? word }

    /// القارئ الصوتي: «الاسم، الحال، التفاصيل»
    func spoken(name: String) -> String {
        [name, word, detail].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: L10n.t("، ", ", "))
    }

    /// السنوات قبل هذه هجرية (كما `DeceasedMemorial.minGregorianYear`) — تُكتب «هـ» بعدها
    static let minGregorianYear = 1700

    /// - female: الكلمة بالمؤنث
    /// - birthDate / deathDate: كما في السجل («1958-03-02»، «2019-01-01» = السنة وحدها، «1440-01-01» هجري)
    /// - birthHidden: العضو أخفى ميلاده (`is_birth_date_hidden`) · viewerSeesHidden: المشاهد يرى المخفي (المالك والمدير)
    /// - note: سطر يغلب السنة (نتائج «لم يدخلوا 21 يوماً»/«لم يفتحوا التطبيق»: «آخر دخول …»، أو سطر الزوج للنساء)
    /// - currentYear: لا سنة بعد هذه (لا تُخترع سنة من تاريخ خاطئ)
    static func make(_ kind: Kind, female: Bool = false, birthDate: String? = nil, deathDate: String? = nil,
                     birthHidden: Bool = false, viewerSeesHidden: Bool = true, note: String? = nil,
                     currentYear: Int = Calendar(identifier: .gregorian).component(.year, from: Date())) -> AdminMemberStatusLook {
        let detail: String? = {
            if let note = note?.trimmingCharacters(in: .whitespacesAndNewlines), !note.isEmpty { return note }
            switch kind {
            case .deceased:
                return year(deathDate, currentYear: currentYear).map { L10n.t("عام \(yearText($0))", "died \(yearText($0))") }
            case .registered, .frozen, .treeOnly:
                guard !birthHidden || viewerSeesHidden else { return nil }
                return year(birthDate, currentYear: currentYear).map { L10n.t("مواليد \(yearText($0))", "born \(yearText($0))") }
            }
        }()
        switch kind {
        case .registered:
            return .init(kind: kind, word: female ? L10n.t("مسجّلة", "Registered") : L10n.t("مسجّل", "Registered"),
                         ink: .primary, badge: .primaryFill, icon: .personCheck, detail: detail)
        case .deceased:
            return .init(kind: kind, word: female ? L10n.t("متوفاة", "Deceased") : L10n.t("متوفى", "Deceased"),
                         ink: .slate, badge: .slateFill, icon: .leaf, detail: detail)
        case .frozen:
            return .init(kind: kind, word: female ? L10n.t("موقوفة", "Suspended") : L10n.t("موقوف", "Suspended"),
                         ink: .textSecondary, badge: .inkMutedFill, icon: .lock, detail: detail)
        case .treeOnly:
            return .init(kind: kind, word: L10n.t("بدون حساب", "No account"),
                         ink: .textTertiary, badge: nil, icon: nil, detail: detail)
        }
    }

    /// السنة من أول التاريخ «YYYY…» — nil إن غابت أو لم تكن رقماً موجباً أو كانت بعد هذه السنة
    static func year(_ raw: String?, currentYear: Int) -> Int? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), raw.count >= 4,
              let y = Int(raw.prefix(4)), y > 0, y <= currentYear else { return nil }
        return y
    }

    /// «2019» · «1440 هـ» (هجري)
    static func yearText(_ y: Int) -> String {
        y < minGregorianYear ? L10n.t("\(y) هـ", "\(y) AH") : "\(y)"
    }
}

// MARK: - ٢) نوع المناسبة

/// نوع صفّ في «المناسبات والإعلانات» — لون واحد لكل نوع
nonisolated enum AdminOccasionType: String, CaseIterable, Hashable {
    /// وفاة لم تُعلن · إعلان الوفاة · التعزية
    case death
    /// ذكرى وفاة قريبة
    case memorial
    /// أفراح العائلة: زواج · مولود · تهنئة
    case joy
    /// المجدول · «عند الفتح» · «المنشور»
    case announcement
}

nonisolated struct AdminOccasionTypeLook: Equatable {
    let type: AdminOccasionType
    /// كلمة النوع أول السطر الثاني («وفاة» · «ذكرى» · «زواج» · «إعلان»)
    let word: String
    /// تعبئة مربّع النوع ٤٠ (رمز أبيض ٢٠)
    let fill: AdminLookColor
    /// لون الكلمة
    let ink: AdminLookColor
    let icon: AdminLookIcon
    /// حرف الشخص (أو صورته) ٢٢ على ركن المربّع — حين يكون الصفّ عن شخص فقط (المجدول نصّ ولمن ووقت فقط)
    let showsPerson: Bool

    /// - joyWord: نوع الفرح من الخبر («زواج»، «مولود»، «تهنئة») — كلمة الصفّ بدل «فرح»
    static func make(_ type: AdminOccasionType, joyWord: String? = nil) -> AdminOccasionTypeLook {
        switch type {
        case .death:
            return .init(type: type, word: L10n.t("وفاة", "Death"), fill: .slateFill, ink: .slate, icon: .leaf,
                         showsPerson: true)
        case .memorial:
            return .init(type: type, word: L10n.t("ذكرى", "Memorial"), fill: .saduFill, ink: .sadu, icon: .calendar,
                         showsPerson: true)
        case .joy:
            let word = joyWord?.trimmingCharacters(in: .whitespacesAndNewlines)
            return .init(type: type, word: (word?.isEmpty == false ? word : nil) ?? L10n.t("فرح", "Joy"),
                         fill: .palmFill, ink: .palm, icon: .heart, showsPerson: true)
        case .announcement:
            return .init(type: type, word: L10n.t("إعلان", "Announcement"), fill: .goldFill, ink: .accent,
                         icon: .megaphone, showsPerson: false)
        }
    }
}

/// مربّعات رأس «المناسبات» (بدل سطر الأرقام) — بمكوّن مربّعات «الوارد»: الرقم ورمز صغير فوق، والكلمة تحته
nonisolated enum AdminOccasionHeaderTile: String, CaseIterable, Hashable {
    case unannounced, scheduled, memorialWeek

    /// «ذكرى الأسبوع» لا «ذكرى هذا الأسبوع» (لا تتّسع في ثلث الصفّ)
    var word: String {
        switch self {
        case .unannounced:  return L10n.t("وفاة لم تُعلن", "Unannounced")
        case .scheduled:    return L10n.t("مجدولة", "Scheduled")
        case .memorialWeek: return L10n.t("ذكرى الأسبوع", "This week")
        }
    }

    var fill: AdminLookColor {
        switch self {
        case .unannounced:  return .slateFill
        case .scheduled:    return .goldFill
        case .memorialWeek: return .saduFill
        }
    }

    var icon: AdminLookIcon {
        switch self {
        case .unannounced:  return .leaf
        case .scheduled:    return .clock
        case .memorialWeek: return .calendar
        }
    }

    /// القسم الذي ينزل إليه الضغط (كما كان رقمه)
    var section: AdminOccasionsSection {
        switch self {
        case .unannounced, .memorialWeek: return .grief
        case .scheduled:                  return .upcoming
        }
    }
}

/// صفوف الباب في «المناسبات» — مربّع بلون نوعها
nonisolated enum AdminOccasionDoor: String, CaseIterable, Hashable {
    /// «متوفون بلا تاريخ وفاة كامل N ‹» (عزاء وذكرى)
    case incompleteDates
    /// «المنشور N ‹»
    case published
    /// «تصل الإشعارات إلى N جهازاً ‹» (المالك)
    case reach

    var type: AdminOccasionType {
        switch self {
        case .incompleteDates:    return .death
        case .published, .reach:  return .announcement
        }
    }

    var icon: AdminLookIcon {
        switch self {
        case .incompleteDates: return .calendarAlert
        case .published:       return .newspaper
        case .reach:           return .devices
        }
    }

    var fill: AdminLookColor { AdminOccasionTypeLook.make(type).fill }
}

// MARK: - الرسم (الآيفون)

#if !ADMIN_LOGIC_TEST

extension DS.Color {
    /// مربّع «موقوف» على ركن صورة العضو: حبر النص الثانوي الفاتح ثابتاً بالوضعين (الأبيض فوقه ٧٫٥:١)
    static let inkMutedFill = SwiftUI.Color(hex: "#4A5560")
}

extension DS.Hub {
    /// المربّع الصغير بلون الحال على ركن صورة العضو (١٨×١٨، زاوية ٥، رمز أبيض ١٠، إطار ٢ بلون الأرضية) — يخرج عن الصورة جهة
    /// النص بنصف عرضه وينزل ٤ تحت حافتها (العيّنة family.png «أ»)
    static let memberBadge: CGFloat = 18
    static let memberBadgeRadius: CGFloat = 5
    static let memberBadgeRing: CGFloat = 2
    static let memberBadgeGlyph: CGFloat = DS.Glyph.xs
    static let memberBadgeOffsetX: CGFloat = (memberBadge + 2 * memberBadgeRing) / 2
    static let memberBadgeOffsetY: CGFloat = DS.Spacing.xs
    /// حرف العضو داخل دائرته (`DS.Icon.avatar` ٤٠ ثابتة): حجمه حجم «كبير» الافتراضي حدّاً أعلى (١٦ = ٠٫٤ من القطر) فيبقى داخلها
    /// بأي خط — كحرف الشخص على ركن مربّع النوع (`AdminTypeSquare`)، ومربّع الحال على الركن لا يقع فوق ذيله
    static let memberInitialMaxType: DynamicTypeSize = .large
}

extension View {
    /// صورة العضو أو حرفه في صفوف «العائلة»: الحرف لا يكبر بعد `DS.Hub.memberInitialMaxType` (الدائرة لا تكبر)
    func adminMemberInitialFixed() -> some View {
        dynamicTypeSize(...DS.Hub.memberInitialMaxType)
    }
}

extension AdminLookColor {
    var color: Color {
        switch self {
        case .primaryFill:   return DS.Color.primaryFill
        case .slateFill:     return DS.Color.slateFill
        case .inkMutedFill:  return DS.Color.inkMutedFill
        case .goldFill:      return DS.Color.goldFill
        case .saduFill:      return DS.Color.saduFill
        case .palmFill:      return DS.Color.palmFill
        case .primary:       return DS.Color.primary
        case .slate:         return DS.Color.slate
        case .textSecondary: return DS.Color.textSecondary
        case .textTertiary:  return DS.Color.textTertiary
        case .sadu:          return DS.Color.sadu
        case .palm:          return DS.Color.palm
        case .accent:        return DS.Color.accent
        }
    }
}

extension AdminLookIcon {
    var sfSymbol: String {
        switch self {
        case .personCheck:   return "person.fill.checkmark"
        case .leaf:          return "leaf.fill"
        case .lock:          return "lock.fill"
        case .calendar:      return "calendar"
        case .heart:         return "heart.fill"
        case .megaphone:     return "megaphone.fill"
        case .clock:         return "clock.fill"
        case .calendarAlert: return "calendar.badge.exclamationmark"
        case .newspaper:     return "newspaper.fill"
        case .devices:       return "iphone.radiowaves.left.and.right"
        }
    }
}

extension AdminMemberStatus {
    /// حال القائمة — «طلب انضمام قيد المراجعة» لا يظهر فيها
    var lookKind: AdminMemberStatusLook.Kind? {
        switch self {
        case .registered:  return .registered
        case .treeOnly:    return .treeOnly
        case .frozen:      return .frozen
        case .deceased:    return .deceased
        case .pendingJoin: return nil
        }
    }
}

/// صورة العضو أو حرفه كبيراً كما هي، وعلى ركنها السفلي جهة النص مربّع صغير بلون حاله ورمزه أبيض («بدون حساب» بلا مربّع)
struct AdminMemberStatusBadge: ViewModifier {
    let look: AdminMemberStatusLook?
    /// لون الإطار = أرضية القائمة (الصفّ على الصفحة نفسها، لا في بطاقة)
    var ring: Color = DS.Hub.background

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottomTrailing) {
            if let look, let fill = look.badge, let icon = look.icon {
                Image(systemName: icon.sfSymbol)
                    .dsGlyph(DS.Hub.memberBadgeGlyph, weight: .bold)
                    .foregroundColor(DS.Color.textOnPrimary)
                    .frame(width: DS.Hub.memberBadge, height: DS.Hub.memberBadge)
                    .background(RoundedRectangle(cornerRadius: DS.Hub.memberBadgeRadius, style: .continuous).fill(fill.color))
                    .padding(DS.Hub.memberBadgeRing)
                    .background(RoundedRectangle(cornerRadius: DS.Hub.memberBadgeRadius + DS.Hub.memberBadgeRing,
                                                 style: .continuous).fill(ring))
                    // المربّع ثابت — رمزه لا يكبر مع الخط فلا يُقصّ
                    .dynamicTypeSize(...DynamicTypeSize.large)
                    // الإزاحة تنقلب مع اتجاه الكتابة — موجبة = إلى الخارج جهة النص (كدائرة الشخص في صفّ «الوارد»)
                    .offset(x: DS.Hub.memberBadgeOffsetX, y: DS.Hub.memberBadgeOffsetY)
                    .accessibilityHidden(true)
            }
        }
    }
}

extension View {
    func adminMemberStatusBadge(_ look: AdminMemberStatusLook?, ring: Color = DS.Hub.background) -> some View {
        modifier(AdminMemberStatusBadge(look: look, ring: ring))
    }
}

/// جملة القارئ الصوتي للصفّ حين تُعطى («الاسم، الحال، التفاصيل») — nil = ما يجمعه الصفّ من نصوصه
struct AdminMemberRowSpoken: ViewModifier {
    let text: String?

    func body(content: Content) -> some View {
        if let text { content.accessibilityLabel(Text(verbatim: text)) } else { content }
    }
}

/// السطر الثاني في صفّ العضو: كلمة الحال (١٣ شبه عريض بلونها) · التفاصيل الرمادية (نصّ واحد يُقصّ في آخره)
enum AdminMemberStatusLine {
    static func text(_ look: AdminMemberStatusLook) -> Text {
        let word = Text(verbatim: look.word)
            .font(DS.Font.role(.inboxTypeWord))
            .foregroundColor(look.ink.color)
        guard let detail = look.detail else { return word }
        return word
            + Text(verbatim: " · ").font(DS.Font.role(.subtitle)).foregroundColor(DS.Color.textTertiary)
            + Text(verbatim: detail).font(DS.Font.role(.subtitle)).foregroundColor(DS.Color.textTertiary)
    }
}

#endif
