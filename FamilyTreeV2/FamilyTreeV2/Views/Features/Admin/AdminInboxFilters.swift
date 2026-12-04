import Foundation
#if !ADMIN_LOGIC_TEST
import SwiftUI
#endif

// MARK: - «الوارد»: الفلاتر وقطع الجذر (إعادة تصميم الإدارة ٢٠٢٦-١١-٢٦، الوحدة U8 — spec C.2)
//
// لا مسار أقسام ولا صفوف شرائح بعد اليوم (spec E.7/E.8): «رسائل الأعضاء» و«بانتظار المراجعة» و«طلبات الخصوصية» و«المنجز»
// صفوف أبواب تفتح صفحاتها، والفلاتر الأربعة («الحالة» · «المجموعة» · «النوع» · «المصدر») في ورقة «الفلاتر» الواحدة (U5)،
// وسطر أرقام الرأس «5 بانتظار قرارك ‹ · 2 عاجل ‹ · 1 متأخر ‹» يضبط «الحالة» بلمسة. F3: اختيار متعدّد في كل مجموعة، وتطبيق
// فوري، وشريحة لكل اختيار.
// هنا:
//   ١) المنطق الخالص (Foundation) — حالة الفلاتر بقيم عقد الهبوط (`AdminInboxLanding`)، المطابقة والأعداد، مخازن القوائم
//      وحالها (فشل جزئي/كلي/قديم)، وقرار «الطلب المطلوب» (`focusId`)، ونصوص الأعداد بالعربية الصحيحة.
//   ٢) قطع الواجهة: رأس الجذر داخل القائمة، صفّ الطلب (صورة + نوعه على ركنها · الاسم والوقت · ما يطلبه · سطر الحالة)،
//      صفّ الباب، وشريط التحديد.
//
// فحص المنطق بلا محاكي:
//   xcrun swiftc -D ADMIN_LOGIC_TEST -o /tmp/u8-logic FamilyTreeV2/FamilyTreeV2/Views/Features/Admin/AdminContracts.swift \
//     FamilyTreeV2/FamilyTreeV2/Views/Features/Admin/AdminInboxFilters.swift tests/admin-redesign/U8/main.swift && /tmp/u8-logic

// MARK: - المنطق الخالص

nonisolated enum AdminInboxLogic {
    typealias Status = AdminInboxLanding.Status
    typealias Group = AdminInboxLanding.Group
    typealias Kind = AdminInboxLanding.Kind
    typealias Source = AdminInboxLanding.Source

    /// حالة تصفية «الوارد» — بقيم عقد الهبوط نفسها (`RequestTab`/`RequestSection`/`ApprovalListFilter`/`AdminRequestSourceKind`
    /// بالقيم الخام ذاتها). اختيار متعدّد في كل مجموعة (F3): فارغة = «الكل»، وأي عدد = ما يطابق أيّها (OR)، والمجموعات معاً
    /// (AND). «النوع» يضيّق مجموعته وحدها: نوع مختار من «الشجرة» لا يخفي «أعضاء» المختارة معها.
    struct Filters: Equatable {
        var statuses: Set<Status>
        var groups: Set<Group>
        /// أنواع داخل المجموعات المختارة — كل نوع يجرّ مجموعته معه
        var kinds: Set<Kind>
        var sources: Set<Source>

        /// اختيار واحد لكل مجموعة (الهبوط، رقم الرأس، `initialFilter`) — «الكل»/nil = لا اختيار
        init(status: Status = .all, group: Group? = nil, kind: Kind? = nil, source: Source? = nil) {
            self.init(statuses: status == .all ? [] : [status],
                      groups: group.map { [$0] } ?? [],
                      kinds: kind.map { [$0] } ?? [],
                      sources: source.map { [$0] } ?? [])
        }

        init(statuses: Set<Status>, groups: Set<Group> = [], kinds: Set<Kind> = [], sources: Set<Source> = []) {
            self.statuses = statuses.subtracting([.all])
            self.groups = groups.union(kinds.map(\.group))
            self.kinds = kinds
            self.sources = sources
        }

        /// من الهبوط (بعد قصّه على أنواع الدور) — كل حقل فيه اختيار واحد يظهر شريحةً تُزال
        init(landing: AdminInboxLanding) {
            self.init(status: landing.status ?? .all, group: landing.group, kind: landing.kind, source: landing.source)
        }

        var isEmpty: Bool { self == Filters() }

        /// عدد الاختيارات (شريحة لكل واحد)
        var pickCount: Int { statuses.count + groups.count + kinds.count + sources.count }
    }

    /// ما يحتاجه الفلتر من الطلب — يُحسب مرة لكل رسم
    struct Fact: Equatable {
        var kind: Kind
        var source: Source? = nil
        /// له لقطة في مسار الموافقات
        var inFlow: Bool = false
        /// ينتظر قرار المشاهد (المسار)
        var waiting: Bool = false
        var urgent: Bool = false
        /// متأخر أو متصعّد
        var late: Bool = false
    }

    /// «بانتظار قرارك»: المسار شغّال = ما ينتظرك فيه؛ مطفأ = كل طلب في مجالك (نفس رقم «اليوم»). «عاجل»/«متأخر» من المسار وحده
    static func matches(_ fact: Fact, status: Status, workflowOn: Bool) -> Bool {
        switch status {
        case .all:     return true
        case .waiting: return workflowOn ? fact.waiting : true
        case .urgent:  return fact.urgent
        case .late:    return fact.late
        }
    }

    /// المجموعات معاً (AND)، وداخل كل مجموعة أيّ المختار (OR). «النوع» يضيّق مجموعته وحدها
    static func matches(_ fact: Fact, _ filters: Filters, workflowOn: Bool) -> Bool {
        guard filters.statuses.isEmpty
                || filters.statuses.contains(where: { matches(fact, status: $0, workflowOn: workflowOn) }) else { return false }
        guard matchesKind(fact.kind, groups: filters.groups, kinds: filters.kinds) else { return false }
        guard filters.sources.isEmpty || fact.source.map(filters.sources.contains) == true else { return false }
        return true
    }

    /// «المجموعة» و«النوع»: الطلب في إحدى المجموعات المختارة، وإن اختير نوع من مجموعته فهو أحد المختار منها
    static func matchesKind(_ kind: Kind, groups: Set<Group>, kinds: Set<Kind>) -> Bool {
        let group = kind.group
        if !groups.isEmpty && !groups.contains(group) { return false }
        let narrowed = kinds.filter { $0.group == group }
        return narrowed.isEmpty || narrowed.contains(kind)
    }

    static func count(_ facts: [Fact], _ filters: Filters, workflowOn: Bool) -> Int {
        facts.reduce(0) { $0 + (matches($1, filters, workflowOn: workflowOn) ? 1 : 0) }
    }

    /// بعد كل اختيار: نوع لم تعد مجموعته مختارة يُزال (إزالة شريحة «الشجرة» تزيل أنواعها)
    static func normalize(_ filters: inout Filters) {
        filters.kinds = filters.kinds.filter { filters.groups.contains($0.group) }
    }

    /// عدد خيار واحد في الورقة = النتيجة لو اختير وحده في مجموعته مع بقية الاختيارات (F3: «الأعداد تتبع بقية المجموعات»).
    /// المجموعة: هي وحدها مع أنواعها المختارة؛ النوع: هو وحده بين أنواع مجموعته
    static func probe(_ filters: Filters, status: Status) -> Filters {
        var next = filters
        next.statuses = status == .all ? [] : [status]
        return next
    }

    static func probe(_ filters: Filters, group: Group) -> Filters {
        var next = filters
        next.groups = [group]
        next.kinds = filters.kinds.filter { $0.group == group }
        return next
    }

    /// النوع: هو وحده بين أنواع مجموعته، والمجموعات الأخرى وأنواعها باقية (F4 V2) — فالعدد = النتيجة بعد لمسه حين لا أخ له
    /// مختاراً. كان يضع `groups = [kind.group]` فيُسقط «أعضاء» المختارة معها والعدد أقل من النتيجة بعد اللمس
    static func probe(_ filters: Filters, kind: Kind) -> Filters {
        var next = filters
        next.groups.insert(kind.group)
        next.kinds = filters.kinds.filter { $0.group != kind.group }.union([kind])
        return next
    }

    /// طلبات النوع وحده (مع «الحالة» و«المصدر») — هل له صفّ في الورقة. `probe` يعدّ المجموعات الأخرى معه فلا يصلح لهذا
    static func only(_ filters: Filters, kind: Kind) -> Filters {
        var next = filters
        next.groups = [kind.group]
        next.kinds = [kind]
        return next
    }

    /// سبب «لا نتائج» (F4 V7): البحث أولاً كصفحة «تواريخ الوفاة» — حين لا يطابق البحث وحده شيئاً فـ«مسح البحث» هو الحل ولو
    /// كانت تصفية؛ وحين يجد البحث ما تخفيه التصفية فـ«تعديل التصفية»
    enum EmptyCause: Equatable { case search, filters }

    static func emptyCause(searching: Bool, searchedCount: Int, filtersActive: Bool) -> EmptyCause {
        guard searching else { return .filters }
        return searchedCount == 0 || !filtersActive ? .search : .filters
    }

    static func probe(_ filters: Filters, source: Source) -> Filters {
        var next = filters
        next.sources = [source]
        return next
    }

    /// أرقام سطر الرأس — من كل طلبات المجال بلا بحث ولا فلاتر، فلمسة الرقم تفتح قائمة بالعدد نفسه (T2)
    struct HeaderCounts: Equatable {
        var waiting = 0
        var urgent = 0
        var late = 0
    }

    static func headerCounts(_ facts: [Fact], workflowOn: Bool) -> HeaderCounts {
        HeaderCounts(waiting: count(facts, Filters(status: .waiting), workflowOn: workflowOn),
                     urgent: count(facts, Filters(status: .urgent), workflowOn: workflowOn),
                     late: count(facts, Filters(status: .late), workflowOn: workflowOn))
    }

    // MARK: المخازن (قوائم «الوارد») وحالها

    /// القوائم التي يجلبها «الوارد» — كل واحدة جلب مستقل (نموذج العرض يبتلع خطأه، فالفشل = انتهى الجلب والجهاز غير متصل،
    /// أو `-tmpFailStores inbox`)
    enum Store: String, CaseIterable, Hashable {
        case joins, names, phones, deceased, children, treeEdits, news, reports, photos, diwaniyas, projects, archive, policy

        var title: String {
            switch self {
            case .joins:     return L10n.t("طلبات الانضمام", "join requests")
            case .names:     return L10n.t("طلبات تغيير الاسم", "name changes")
            case .phones:    return L10n.t("طلبات تغيير الرقم", "phone changes")
            case .deceased:  return L10n.t("بلاغات الوفاة", "death reports")
            case .children:  return L10n.t("طلبات إضافة الأبناء", "child additions")
            case .treeEdits: return L10n.t("طلبات الشجرة", "tree requests")
            case .news:      return L10n.t("الأخبار", "news")
            case .reports:   return L10n.t("البلاغات", "reports")
            case .photos:    return L10n.t("الصور المقترحة", "suggested photos")
            case .diwaniyas: return L10n.t("الديوانيات", "diwaniyas")
            case .projects:  return L10n.t("المشاريع", "projects")
            case .archive:   return L10n.t("المكتبة", "library")
            case .policy:    return L10n.t("طلبات الخصوصية", "privacy requests")
            }
        }

        /// الأنواع التي تملأها هذه القائمة (الخصوصية بابها مستقل)
        var kinds: [Kind] {
            switch self {
            case .joins:     return [.joinRequests]
            case .names:     return [.nameChange]
            case .phones:    return [.phone]
            case .deceased:  return [.deceased]
            case .children:  return [.children]
            case .treeEdits: return [.treeAdd, .treeEditName, .treeEditPhone, .treeEditBirth, .treeDeceased,
                                     .treeAddDeathDate, .treeAddPhoto, .treeDelete, .treeOther]
            case .news:      return [.news]
            case .reports:   return [.reports]
            case .photos:    return [.photos]
            case .diwaniyas: return [.diwaniya]
            case .projects:  return [.projects]
            case .archive:   return [.archive]
            case .policy:    return []
            }
        }

        /// جانب المحتوى — `-tmpFailStores inbox` يُفشله وحده: المالك يرى سطر «تعذّر تحميل …» فوق طلبات الشجرة، والمشرف
        /// (المحتوى كله مجاله) بطاقة الخطأ، والمراقب سطر «الصور المقترحة»
        var isContent: Bool {
            switch self {
            case .news, .reports, .photos, .diwaniyas, .projects, .archive: return true
            default: return false
            }
        }

        /// تخصّ الدور: أحد أنواعها في مجاله (والخصوصية دائماً — بابها يظهر بعدده)
        func isRelevant(to kinds: Set<Kind>) -> Bool {
            self == .policy || self.kinds.contains(where: kinds.contains)
        }
    }

    /// ما يُرسم مكان القائمة من حال مخازنها
    enum Phase: Equatable {
        /// أول تحميل ولا شيء في اليد — هيكل الصفوف
        case loading
        case loaded
        /// بعضها فشل بلا بيانات والباقي وصل: الصفوف + سطر «تعذّر تحميل …» + «أعد المحاولة»
        case partial([Store])
        /// كلها فشلت بلا بيانات: بطاقة الخطأ (لا «لا طلبات» أبداً)
        case failed
        /// فشل تحديث بعد تحميل ناجح: الصفوف القديمة + «آخر تحديث 9:12» + «أعد المحاولة»
        case stale(since: Date, stores: [Store])
        /// قوائم تُعاد («أعد المحاولة») وغيرها في اليد: الصفوف باقية + سطر صغير «جارٍ تحميل …» — لا هيكل فوق بيانات (F2)
        case refreshing([Store])
    }

    static func isSettled(_ health: AdminStoreHealth) -> Bool {
        switch health {
        case .idle, .loading: return false
        default:              return true
        }
    }

    /// الحال الواحد من مخازن الدور (`relevant`). أثناء إعادة المحاولة تبقى الصفوف الموجودة (لا هيكل فوق بيانات)
    static func phase(_ health: [Store: AdminStoreHealth], relevant: [Store]) -> Phase {
        guard !relevant.isEmpty else { return .loaded }
        let states = relevant.map { health[$0] ?? .idle }
        let anyData = states.contains { $0.hasData }
        let settled = zip(relevant, states).filter { isSettled($0.1) }
        if settled.count < relevant.count && !anyData && !settled.contains(where: { $0.1 == .failed(lastGood: nil) }) {
            return .loading
        }
        let failedNow = settled.filter { $0.1 == .failed(lastGood: nil) }.map(\.0)
        if !failedNow.isEmpty {
            return failedNow.count == relevant.count ? .failed : .partial(failedNow)
        }
        let stale = settled.compactMap { pair -> (Store, Date)? in
            if case .failed(let d?) = pair.1 { return (pair.0, d) }
            return nil
        }
        if let oldest = stale.map(\.1).min() { return .stale(since: oldest, stores: stale.map(\.0)) }
        // هنا ما لم يصل بعد يُجلب وغيره في اليد (أول سطر أعلاه يأخذ «لا شيء في اليد») — الصفوف تبقى (F2)
        let running = zip(relevant, states).filter { !isSettled($0.1) }.map(\.0)
        return running.isEmpty ? .loaded : .refreshing(running)
    }

    /// حال قائمة بعد انتهاء جلبها. أُلغي الجلب (غادر «الوارد»: دفع صفحة، رجوع) = ما كانت عليه قبله — `idle` يبقى هيكلاً
    /// يُعاد جلبه في الظهور التالي، والفشل يبقى بـ«أعد المحاولة» — لا «وصلت» لجلب لم يكتمل (F2)
    static func ended(before: AdminStoreHealth?, running: AdminStoreHealth?, success: Bool, cancelled: Bool,
                      at date: Date = Date()) -> AdminStoreHealth {
        if cancelled { return before ?? .idle }
        return (running ?? .loading).ending(success: success, at: date)
    }

    /// الطلب المطلوب (`focusId` — إشعار، «اليوم»، «إشعارات الإدارة»): يُبحث في كل الطلبات المعلّقة بلا فلاتر المستخدم
    enum FocusOutcome: Equatable {
        /// وُجد: يُفتح مربّعه فوق «الوارد»
        case open
        /// طلب خصوصية/قرابة: تُدفع صفحتها عليه
        case policy
        /// ما زال شيء يُحمَّل
        case wait
        /// لم يوجد وكل القوائم وصلت: «هذا الطلب عولج من قبل» (هادئة)
        case handledBefore
        /// لم يوجد وقائمة فشلت (قد يكون فيها): «تعذّر التحميل» + «أعد المحاولة» — لا كلمة هادئة
        case failed
    }

    static func focusOutcome(inPending: Bool, inPolicy: Bool, health: [Store: AdminStoreHealth],
                             relevant: [Store]) -> FocusOutcome {
        if inPending { return .open }
        if inPolicy { return .policy }
        let states = relevant.map { health[$0] ?? .idle }
        if states.contains(where: { !isSettled($0) }) { return .wait }
        let allLoaded = states.allSatisfy { if case .loaded = $0 { return true } else { return false } }
        return allLoaded ? .handledBefore : .failed
    }
}

// MARK: - النصوص (المكان الواحد)

nonisolated enum AdminInboxText {
    /// اختيار المعدود بالعربية: ١ مفرد، ٢ مثنى، ٣–١٠ جمع، ١١–٩٩ تمييز منصوب، وغيرها مفرد
    static func arabic(_ n: Int, one: String, two: String, few: String, many: String) -> String {
        if n == 1 { return one }
        if n == 2 { return two }
        switch n % 100 {
        case 3...10:  return few
        case 11...99: return many
        default:      return one
        }
    }

    /// «12 طلباً» — المعدود بعد الرقم
    static func requestsNoun(_ n: Int) -> String {
        L10n.t(arabic(n, one: "طلب", two: "طلبان", few: "طلبات", many: "طلباً"), n == 1 ? "request" : "requests")
    }

    /// «3 طلبات» كاملة
    static func requests(_ n: Int) -> String {
        "\(n) \(requestsNoun(n))"
    }

    /// سطر «رسائل الأعضاء»: «7 جديدة · 2 بانتظار الرد» — nil حين لا جديد ولا منتظر (لا كلمة هادئة قبل التحقق)
    static func messagesLine(unread: Int, awaiting: Int) -> String? {
        var parts: [String] = []
        if unread > 0 { parts.append(L10n.t("\(unread) جديدة", "\(unread) new")) }
        if awaiting > 0 { parts.append(L10n.t("\(awaiting) بانتظار الرد", "\(awaiting) awaiting reply")) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// «طلبات الخصوصية»: «2 بانتظار الرد»
    static func policyLine(_ n: Int) -> String {
        L10n.t("\(n) بانتظار الرد", "\(n) awaiting a reply")
    }

    /// «بانتظار المراجعة»: «3 طلبات مقبولة تنتظر مراجعتك»
    static func postReviewLine(_ n: Int) -> String {
        guard L10n.isArabic else { return n == 1 ? "1 approved request awaits your review" : "\(n) approved requests await your review" }
        if n == 1 { return "طلب مقبول ينتظر مراجعتك" }
        if n == 2 { return "طلبان مقبولان ينتظران مراجعتك" }
        return "\(n) " + arabic(n, one: "طلب مقبول ينتظر مراجعتك", two: "", few: "طلبات مقبولة تنتظر مراجعتك",
                                many: "طلباً مقبولاً ينتظر مراجعتك")
    }

    /// سطر الفشل الجزئي: «تعذّر تحميل الصور المقترحة» · «تعذّر تحميل: الأخبار، البلاغات»
    static func failedLine(_ stores: [AdminInboxLogic.Store]) -> String {
        let names = stores.map(\.title)
        if names.count == 1 { return L10n.t("تعذّر تحميل \(names[0])", "Couldn't load \(names[0])") }
        return L10n.t("تعذّر تحميل: ", "Couldn't load: ") + names.joined(separator: L10n.t("، ", ", "))
    }

    /// سطر إعادة المحاولة فوق الصفوف الباقية: «جارٍ تحميل الصور المقترحة…» · «جارٍ تحميل: الأخبار، البلاغات…»
    static func refreshingLine(_ stores: [AdminInboxLogic.Store]) -> String {
        let names = stores.map(\.title)
        if names.count == 1 { return L10n.t("جارٍ تحميل \(names[0])…", "Loading \(names[0])…") }
        return L10n.t("جارٍ تحميل: ", "Loading: ") + names.joined(separator: L10n.t("، ", ", ")) + "…"
    }

    /// «الموافقة على كل طلبات إضافة ابن (6)»
    static func approveAllChildren(_ n: Int) -> String {
        L10n.t("الموافقة على كل طلبات إضافة ابن (\(n))", "Approve all child additions (\(n))")
    }

    /// سؤال الموافقة الجماعية (spec A.14: السؤال بالفعل)
    static func bulkApproveQuestion(_ n: Int) -> String {
        guard L10n.isArabic else { return n == 1 ? "Approve 1 request?" : "Approve \(n) requests?" }
        if n == 1 { return "قبول الطلب؟" }
        if n == 2 { return "قبول الطلبين؟" }
        return "قبول \(requests(n))؟"
    }

    static func bulkRejectQuestion(_ n: Int) -> String {
        guard L10n.isArabic else { return n == 1 ? "Reject 1 request?" : "Reject \(n) requests?" }
        if n == 1 { return "رفض الطلب؟" }
        if n == 2 { return "رفض الطلبين؟" }
        return "رفض \(requests(n))؟"
    }

    /// «3 محدّد»
    static func selected(_ n: Int) -> String {
        L10n.t("\(n) محدّد", "\(n) selected")
    }

    /// عنوان الرأس في وضع «تحديد»: «تحديد · 2»
    static func selectingTitle(_ n: Int) -> String {
        L10n.t("تحديد · \(n)", "Select · \(n)")
    }
}

#if !ADMIN_LOGIC_TEST

// MARK: - صفّ الطلب (spec C.2 البند ٦ · ألوان «أ» ٢٠٢٦-١١-٣٠ rows-a-spec)

/// المجموعات السبع — لون واحد لكل مجموعة (تعبئة مربّع النوع، ولون كلمة النوع)، ورمز واحد لكل مجموعة
/// (الإخفاء وحده عين مشطوبة داخل مجموعة البلاغ)
enum AdminInboxGroup {
    /// الانضمام والربط رجالاً ونساءً
    case join
    /// إضافة ابن، تغيير الاسم/العائلة، الميلاد، إضافة عضو
    case tree
    /// تسجيل وفاة، تاريخ الوفاة
    case death
    /// تغيير الرقم، تعديل الرقم
    case phone
    /// اقتراح صورة، إضافة صورة، المكتبة
    case photos
    /// خبر، مشروع، ديوانية، طلب آخر
    case content
    /// بلاغ خبر/تعليق، حذف/إخفاء عضو
    case report

    var fill: Color {
        switch self {
        case .join:    return DS.Color.primaryFill
        case .tree:    return DS.Color.palmFill
        case .death:   return DS.Color.slateFill
        case .phone:   return DS.Color.seaFill
        case .photos:  return DS.Color.saduFill
        case .content: return DS.Color.goldFill
        // البنفسجي الداكن للبلاغ والإخفاء (القرار ٦، ٢٠٢٦-١١-٣٠) — الأحمر لـ«عاجل» وحده
        case .report:  return DS.Color.inboxReportFill
        }
    }

    /// لون كلمة النوع (يتبدّل مع الداكن)
    var ink: Color {
        switch self {
        case .join:    return DS.Color.primary
        case .tree:    return DS.Color.palm
        case .death:   return DS.Color.slate
        case .phone:   return DS.Color.sea
        case .photos:  return DS.Color.sadu
        case .content: return DS.Color.accent
        case .report:  return DS.Color.inboxReportInk
        }
    }

    var icon: String {
        switch self {
        case .join:    return "person.badge.plus"
        case .tree:    return "point.3.filled.connected.trianglepath.dotted"
        case .death:   return "leaf.fill"
        case .phone:   return "iphone"
        case .photos:  return "photo.fill"
        case .content: return "newspaper.fill"
        case .report:  return "flag.fill"
        }
    }

    /// رمز الإخفاء/الحذف داخل مجموعة البلاغ
    static let hideIcon = "eye.slash.fill"

    /// مجموعة طلب من جدول الطلبات («المنجزة») حسب نوعه
    static func of(_ request: AdminRequest) -> AdminInboxGroup {
        switch request.requestType {
        case RequestType.joinRequest.rawValue, RequestType.linkRequest.rawValue, "lineage_request": return .join
        case RequestType.newsReport.rawValue, RequestType.contentReport.rawValue,
             RequestType.accountDelete.rawValue: return .report
        case RequestType.phoneChange.rawValue: return .phone
        case RequestType.nameChange.rawValue, RequestType.familyChange.rawValue, RequestType.childAdd.rawValue,
             RequestType.relativeAdd.rawValue, RequestType.relativeRemove.rawValue: return .tree
        case RequestType.deceasedReport.rawValue: return .death
        case RequestType.photoSuggestion.rawValue: return .photos
        case RequestType.treeEdit.rawValue:
            return of(request.treeEditPayload?.displayAction ?? .other)
        default: return .content
        }
    }

    /// مجموعة طلب تعديل الشجرة حسب إجرائه
    static func of(_ action: TreeEditAction) -> AdminInboxGroup {
        switch action {
        case .editPhone:               return .phone
        case .deceased, .addDeathDate: return .death
        case .addPhoto:                return .photos
        case .delete:                  return .report
        case .other:                   return .content
        case .add, .editName, .editBirth: return .tree
        }
    }
}

/// طلبات أقارب الشجرة: إضافة ابن/بنت، ربط زوجة، ربط أم — رمزها وكلمتها، ولون المربّع والكلمة حسب الجنس
/// (اختيار المالك ٢٠٢٦-١١-٣٠: ابن أزرق، بنت/زوجة/أم وردي). مصدر واحد يقرؤه «الوارد» و«المنجزة» حتى لا يختلفا.
struct AdminInboxKinLook {
    let icon: String
    let word: String
    let fill: Color
    let ink: Color

    static func of(_ r: AdminRequest, lookup: (UUID) -> FamilyMember?) -> AdminInboxKinLook? {
        if r.requestType == RequestType.childAdd.rawValue {
            // البنت «إضافة بنت» (المالك ٢٠٢٦-١١-٣٠ «اضافة ابن غير ابن») ورمز شخص + (لا مثلث نقاط الشجرة)
            let girl = r.newValue.flatMap(UUID.init(uuidString:)).flatMap(lookup)?.isFemale == true
            return girl
                ? .init(icon: "person.fill.badge.plus", word: L10n.t("إضافة بنت", "Add daughter"),
                        fill: DS.Color.inboxFemaleFill, ink: DS.Color.inboxFemaleInk)
                : .init(icon: "person.fill.badge.plus", word: L10n.t("إضافة ابن", "Add son"),
                        fill: DS.Color.inboxMaleFill, ink: DS.Color.inboxMaleInk)
        }
        // طلب شجرة النساء: ربط زوجة / أم
        guard r.requestType == RequestType.treeEdit.rawValue,
              let rel = r.treeEditPayload?.notes.flatMap(WomenTreeRequestLines.init)?.relation else { return nil }
        switch rel {
        case .wife:
            return .init(icon: "person.heart.fill", word: L10n.t("إضافة زوجة", "Add wife"),
                         fill: DS.Color.inboxFemaleFill, ink: DS.Color.inboxFemaleInk)
        case .mother:
            return .init(icon: "mother.baby.fill", word: L10n.t("إضافة أم", "Add mother"),
                         fill: DS.Color.inboxFemaleFill, ink: DS.Color.inboxFemaleInk)
        }
    }
}

/// ما يرسمه صفّ واحد في بطاقة يومه — يبنيه «الوارد» و«المنجز» من الطلب
struct AdminInboxRowModel {
    /// لون سطر الحالة: «بانتظار قرارك» بالذهبي النصّي، والمرحلة والباقي رمادي
    enum StateTone { case mine, neutral }

    struct Pill {
        let title: String
        let tone: AdminPillTone
        /// حبّة ممتلئة بنصّ أبيض («عاجل» أحمر، «متأخر» كهرماني) — وإلا حبّة فاتحة بلونها
        var solid: Bool = false
    }

    /// مقدّم الطلب (أو صاحب المحتوى)
    var name: String
    /// صورة المرسل أو أول حرف من اسمه (دائرة ٢٢ على ركن مربّع النوع)
    var avatarName: String
    var avatarURL: String?
    var avatarTint: Color = DS.Color.brand
    /// مربّع النوع ٤٠ — رمز أبيض على تعبئة مجموعته (`AdminInboxGroup`)
    var typeIcon: String
    var typeFill: Color
    /// كلمة النوع أول سطر الطلب («انضمام») بلون مجموعته — فارغة = سطر الطلب وحده رمادي
    var typeWord: String = ""
    var typeInk: Color = DS.Color.textSecondary
    /// «8:40 ص» (اليوم في عنوان المجموعة)
    var time: String
    /// التفاصيل القصيرة بعد كلمة النوع: «سالم» · «العائلة: العتيبي»
    var ask: String
    /// أسطر سطر النوع والتفاصيل — nil = سطران (٤ بالخط الكبير) كما في «الوارد»؛ ١ = سطر واحد يُقصّ بـ«…» (صفّ «فرح» في
    /// «المناسبات»: أول سطر الخبر — ٢٠٢٦-١٢-٠١)
    var askLines: Int? = nil
    /// تطابق رقم غير مؤكّد في الانضمام — حبّة «⚠ تحقّق من الرقم» الكهرمانية في سطر الحالة
    var checkPhone: Bool = false
    var pills: [Pill] = []
    /// طلب انضمام: أصله («من العائلة» / «من خارج العائلة») شريحة محايدة أول سطر الحالة — nil لغير الانضمام
    var joinOutside: Bool? = nil
    var stateWord: String? = nil
    var stateTone: StateTone = .neutral
    /// وصل خلال يوم ولم يُفتح على هذا الجهاز (`InboxSeenStore`) — نقطة ذهبية بجانب الوقت
    var isNew: Bool = false

    static var checkPhoneTitle: String { L10n.t("تحقّق من الرقم", "Check the number") }

    /// جملة القارئ الصوتي: الاسم، النوع، التفاصيل، الحالة، الوقت
    var spoken: String {
        let head: [String?] = [name, typeWord, ask, joinOutside.map { JoinOriginLook.title(outside: $0) },
                               checkPhone ? Self.checkPhoneTitle : nil]
        let tail: [String?] = [stateWord, time.isEmpty ? nil : time, isNew ? L10n.t("جديد", "New") : nil]
        return (head + pills.map(\.title) + tail)
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: L10n.t("، ", ", "))
    }
}

/// الصفّ «أ»: مربّع النوع ٤٠ وعلى ركنه دائرة حرف الشخص ← الاسم (١٥ متوسط) وفي طرفه نقطة «جديد» والوقت (١٣ رمادي)
/// ← كلمة النوع بلون مجموعته · التفاصيل (١٥ رمادي) ← سطر الحالة إن كان فيه شيء (الأصل · تحقّق من الرقم · عاجل/متأخر ·
/// كلمة المرحلة). جزء من بطاقة يومه (`dsGroupedRow`)
struct AdminInboxRow: View {
    let model: AdminInboxRowModel
    let position: DSGroupPosition
    var selecting: Bool = false
    var picked: Bool = false
    /// ما في طرف الصفّ بمنتصفه (سهم الباب «‹» أو زرّ البيت) — عيّنة تنظيم الإدارة ٢٠٢٦-١١-٣٠ (الإحصاءات، إشعارات
    /// الإدارة). nil = بلا شيء (صفّ «الوارد» كما كان)
    var trailing: AnyView? = nil
    /// سطر حرّ آخر النص (رقم الرد و«واتساب» في «الرسائل») — nil = بلا سطر
    var footer: AnyView? = nil
    /// بدل مربّع النوع (صورة إعلان «عند الفتح» في «المناسبات» — ٢٠٢٦-١٢-٠١) — nil = مربّع النوع
    var leading: AnyView? = nil
    /// داخل بطاقة ترسم إطارها وفواصلها بنفسها («المناسبات والإعلانات» ٢٠٢٦-١٢-٠١): بلا جزء بطاقة اليوم ولا حشوة أفقية
    var inCard: Bool = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if inCard {
            content
                .padding(.vertical, DSNoticeMetrics.paddingV)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        } else {
            content
                .padding(.horizontal, DSNoticeMetrics.paddingH)
                .padding(.vertical, DSNoticeMetrics.paddingV)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .dsGroupedRow(position, radius: DS.Hub.cardRadius,
                              dividerInset: DSNoticeMetrics.dividerInset(icon: DS.Hub.inboxTypeSquare, selecting: selecting),
                              highlight: selecting && picked ? AppSection.admin.ink.opacity(DS.Opacity.tintFill) : nil)
        }
    }

    private var content: some View {
        HStack(alignment: trailing == nil ? .top : .center, spacing: DSNoticeMetrics.gap) {
            if selecting {
                DSNoticeSelectCircle(picked: picked, tint: AppSection.admin.ink)
                    .frame(height: DS.Hub.inboxTypeSquare)
            }
            if let leading { leading } else { typeSquare }
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                // من أحجام إمكانية الوصول: الوقت تحت الاسم (لا يضغط الاسم)
                if typeSize.isAccessibilitySize {
                    nameText
                    timeLabel
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.sm) {
                        nameText
                        Spacer(minLength: DS.Spacing.xs)
                        timeLabel
                    }
                }
                if !model.ask.isEmpty || !model.typeWord.isEmpty {
                    askText
                        .lineLimit(model.askLines ?? (typeSize.isAccessibilitySize ? 4 : 2))
                        .truncationMode(.tail)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if hasStateLine {
                    stateLine.padding(.top, DS.Spacing.xxs)
                }
                if let footer {
                    footer.padding(.top, DS.Spacing.xxs)
                }
            }
            if let trailing, !selecting {
                trailing.fixedSize()
            }
        }
    }

    private var hasStateLine: Bool {
        !model.pills.isEmpty || model.stateWord != nil || model.joinOutside != nil || model.checkPhone
    }

    private var nameText: some View {
        Text(model.name)
            .dsFont(.rowTitle)
            .foregroundColor(DS.Color.textPrimary)
            .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// «انضمام · العائلة: العتيبي» — الكلمة ١٣ شبه عريض بلون المجموعة، الفاصل رمادي فاتح، التفاصيل ١٥ رمادي
    private var askText: Text {
        let detail = Text(model.ask)
            .font(DS.Font.role(.body))
            .foregroundColor(DS.Color.textSecondary)
        guard !model.typeWord.isEmpty else { return detail }
        let word = Text(model.typeWord)
            .font(DS.Font.role(.inboxTypeWord))
            .foregroundColor(model.typeInk)
        guard !model.ask.isEmpty else { return word }
        let dot = Text(verbatim: " · ")
            .font(DS.Font.role(.body))
            .foregroundColor(DS.Color.textTertiary)
        return word + dot + detail
    }

    @ViewBuilder
    private var timeLabel: some View {
        if model.isNew || !model.time.isEmpty {
            HStack(spacing: DS.Spacing.xs) {
                if model.isNew {
                    Circle()
                        .fill(DS.Color.inboxNewDot)
                        .frame(width: DSNoticeMetrics.unreadDot, height: DSNoticeMetrics.unreadDot)
                        .accessibilityHidden(true)
                }
                if !model.time.isEmpty {
                    Text(verbatim: model.time)
                        .dsFont(.subtitle)
                        .monospacedDigit()
                        .foregroundColor(DS.Color.textTertiary)
                        .lineLimit(1)
                }
            }
            .fixedSize()
        }
    }

    /// الأصل · «تحقّق من الرقم» · الحبّات · كلمة المرحلة — تلتفّ لسطر ثانٍ إن ضاق (لا قصّ)
    private var stateLine: some View {
        DSChipFlow(spacing: DS.Spacing.sm, lineSpacing: DS.Spacing.xs) {
            if let outside = model.joinOutside { AdminInboxOriginChip(outside: outside) }
            if model.checkPhone {
                AdminStatePill(title: AdminInboxRowModel.checkPhoneTitle, tone: .warn, icon: "exclamationmark.triangle.fill")
            }
            ForEach(Array(model.pills.enumerated()), id: \.offset) { _, pill in
                if pill.solid {
                    AdminSolidPill(title: pill.title, tone: pill.tone)
                } else {
                    AdminStatePill(title: pill.title, tone: pill.tone)
                }
            }
            if let word = model.stateWord {
                Text(word)
                    .dsFont(model.stateTone == .mine ? .chip : .subtitle)
                    .foregroundColor(model.stateTone == .mine ? DS.Color.accent : DS.Color.textTertiary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: DS.Hub.filterChipHeight - DS.Spacing.sm)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// مربّع النوع ٤٠ (زاوية ١٢، رمز أبيض ٢٠) وعلى ركنه السفلي جهة النص دائرة ٢٢ بحرف الشخص أو صورته
    private var typeSquare: some View {
        AdminTypeSquare(icon: model.typeIcon, fill: model.typeFill, personName: model.avatarName,
                        personURL: model.avatarURL, personTint: model.avatarTint)
    }
}

/// مربّع النوع ٤٠ (زاوية ١٢، رمز أبيض ٢٠) وعلى ركنه السفلي جهة النص دائرة ٢٢ بحرف الشخص أو صورته — صفّ «الوارد» المعتمد،
/// ومنذ عيّنة تنظيم الإدارة ٢٠٢٦-١١-٣٠ صفوف «الإحصاءات» و«إشعارات الإدارة» و«الرسائل» و«الفريق والصلاحيات».
/// بلا شخص (اسم فارغ وبلا صورة) = المربّع وحده
struct AdminTypeSquare: View {
    let icon: String
    let fill: Color
    var personName: String = ""
    var personURL: String? = nil
    var personTint: Color = DS.Color.brand

    var body: some View {
        Image(dsSymbol: icon)
            .dsGlyph(DS.Hub.inboxTypeGlyph, weight: .semibold)
            .foregroundColor(DS.Color.textOnPrimary)
            .frame(width: DS.Hub.inboxTypeSquare, height: DS.Hub.inboxTypeSquare)
            .background(RoundedRectangle(cornerRadius: DS.Hub.inboxTypeSquareRadius, style: .continuous).fill(fill))
            .overlay(alignment: .bottomTrailing) {
                // الإزاحة الأفقية تنقلب مع اتجاه الكتابة — موجبة = إلى الخارج جهة النص في الاتجاهين
                if hasPerson {
                    personBadge
                        .offset(x: DS.Hub.inboxPersonBadgeOffset, y: DS.Hub.inboxPersonBadgeOffset)
                }
            }
            .accessibilityHidden(true)
    }

    private var hasPerson: Bool {
        !(personURL ?? "").isEmpty || !personName.trimmingCharacters(in: .whitespaces).isEmpty
    }

    @ViewBuilder
    private var personBadge: some View {
        let size = DS.Hub.inboxPersonBadge
        Group {
            if let url = personURL, !url.isEmpty {
                DSMemberAvatar(name: personName, avatarUrl: url, size: size, roleColor: personTint)
            } else {
                Text(verbatim: String(personName.trimmingCharacters(in: .whitespaces).prefix(1)))
                    .dsFont(.inboxPersonInitial)
                    .foregroundColor(DS.Color.inboxPersonInk)
                    .frame(width: size, height: size)
                    .background(Circle().fill(DS.Color.inboxPersonFill))
            }
        }
        .overlay(Circle().strokeBorder(DS.Color.surface, lineWidth: DS.Hub.inboxPersonBadgeRing))
        .clipShape(Circle())
        // الدائرة ٢٢ ثابتة — الحرف لا يكبر معها فلا يُقصّ بالخط الكبير (البند ١٧)
        .dynamicTypeSize(...DynamicTypeSize.large)
    }
}

/// «من العائلة» / «من خارج العائلة» في صفّ الطلب — شريحة محايدة بإطار رمادي، نصّ رمادي غامق، بلا رمز ولا لون
struct AdminInboxOriginChip: View {
    let outside: Bool

    var body: some View {
        Text(JoinOriginLook.title(outside: outside))
            .dsFont(.chip)
            .foregroundColor(DS.Color.textSecondary)
            .lineLimit(1)
            .padding(.vertical, DS.Hub.statePillPaddingV)
            .padding(.horizontal, DS.Hub.statePillPaddingH)
            .overlay(Capsule().strokeBorder(DS.Color.inboxChipLine, lineWidth: DS.Border.width))
    }
}

/// حبّة ممتلئة بنصّ أبيض — «عاجل» (أحمر) و«متأخر» (كهرماني) في صفّ الطلب
struct AdminSolidPill: View {
    let title: String
    let tone: AdminPillTone

    private var fill: Color {
        switch tone {
        case .error:          return DS.Color.errorFill
        case .warn:           return DS.Color.warningFill
        case .ok:             return DS.Color.success
        case .off, .unknown:  return DS.Color.slateFill
        }
    }

    var body: some View {
        Text(title)
            .dsFont(.chip)
            .foregroundColor(DS.Color.textOnPrimary)
            .lineLimit(1)
            .padding(.vertical, DS.Hub.statePillPaddingV)
            .padding(.horizontal, DS.Hub.statePillPaddingH)
            .background(Capsule().fill(fill))
    }
}

// MARK: - صفّ الباب

/// صفّ يفتح صفحة (spec A.6): مربّع ٣٠ ممتلئ · العنوان ١٥ · سطر ١٣ رمادي · قيمة ١٥ شبه عريضة · سهم. ضغطته تظليل لا تصغير
struct AdminInboxDoorRow: View {
    let icon: String
    let tint: Color
    let title: String
    var subtitle: String? = nil
    var value: String? = nil
    var hint: String = L10n.t("يفتح الصفحة", "Opens the page")
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            AdminListRow(icon: icon, tint: tint, title: title, subtitle: subtitle) {
                if let value { AdminRowValue(text: value) }
            }
        }
        .buttonStyle(AdminRowPressStyle())
        .accessibilityHint(hint)
    }
}

// MARK: - سطر إعادة المحاولة (F2)

/// «جارٍ تحميل الصور المقترحة…» فوق الصفوف الباقية أثناء «أعد المحاولة» — ١٣ رمادي برمز ↻ ثابت، مكان بطاقة الفشل؛
/// لا هيكل يخفي ما في اليد ولا دوّارة عارية
struct AdminInboxRefreshLine: View {
    let text: String

    var body: some View {
        Label {
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "arrow.clockwise")
                .dsGlyph(DS.Glyph.sm)
        }
        .dsFont(.subtitle)
        .foregroundColor(DS.Color.textTertiary)
        .padding(.horizontal, DS.Spacing.xs)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(text)
    }
}

// MARK: - رأس الجذر داخل القائمة

/// رأس «الوارد» (spec A.3/C.2) بقطع رأس الأقسام نفسها: «‹ الإدارة» ← «الوارد ⌄» (قائمة الأقسام) + ⚙︎ و«تحديد» ← سطر المجال
/// ← «للاطلاع» بقفل ← سطر الأرقام. يُرسم في أول خلية من `List` (يتمرّر مع الصفوف)، فالرجوع يُمرَّر من خارج القائمة
/// (`dismiss` داخل خلية `List` لا يُخرج الصفحة — مثل `AdminPageBand`)
/// دائرة رأس «الوارد» ٣٨ (زجاج أبيض ١٠٪ بإطار ١٦٪) بلمس ٤٤ — «تحديد» و«الإعدادات» بشكل واحد
struct AdminInboxCircleButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(dsSymbol: symbol)
                .dsGlyph(DS.Glyph.lg, weight: .medium)
                .foregroundStyle(DS.Color.headerGlyph)
                .frame(width: DS.Hub.inboxCircle, height: DS.Hub.inboxCircle)
                .background(Circle().fill(DS.Hub.inboxCircleFill))
                .overlay(Circle().strokeBorder(DS.Hub.inboxCircleLine, lineWidth: DS.Border.width))
                .frame(width: DS.Icon.tapTarget, height: DS.Icon.tapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(DSScaleButtonStyle())
        .accessibilityLabel(label)
    }
}

struct AdminInboxBand<Trailing: View>: View {
    let backTitle: String?
    let onBack: () -> Void
    var subtitle: String? = nil
    var readOnly: Bool = false
    var items: [AdminHeaderItem] = []
    /// مربّعات «الطلبات · المنجزة · الرسائل» تحت سطر الأرقام (`AdminInboxTileRow`)
    var tiles: AnyView? = nil
    /// سطر البحث و«تصفية» على الكحلي تحت المربّعات (`AdminMembersFilterBar` — شكل «العائلة»)
    var accessory: AnyView? = nil
    /// وضع «تحديد»: العنوان «تحديد · N» بدل قائمة الأقسام، والأرقام باهتة لا تُضغط
    var selectingTitle: String? = nil
    @ViewBuilder let trailing: () -> Trailing
    @Environment(\.dsLandscape) private var landscape

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            AdminHeaderLead(backTitle: backTitle, onBack: backTitle == nil ? nil : onBack, subtitle: subtitle) {
                // العنوان قائمة الأقسام (خلف `AnyView` — حارس المكدس)
                if let selectingTitle {
                    AnyView(Text(verbatim: selectingTitle)
                        .dsFont(.hubTitle)
                        .foregroundColor(DS.Color.headerTitle)
                        .accessibilityAddTraits(.isHeader))
                } else {
                    AnyView(AdminAreaTitleMenu(title: AdminArea.inbox.title))
                }
            } trailing: {
                trailing()
            }
            if readOnly {
                AdminBandChip(text: AdminPageHeader.readOnlyText, icon: "lock.fill")
            }
            if !items.isEmpty {
                AnyView(AdminHeaderLine(items: items))
                    .opacity(selectingTitle == nil ? 1 : DS.Hub.inboxSelectDim)
                    .allowsHitTesting(selectingTitle == nil)
            }
            if let tiles {
                tiles.padding(.top, DS.Hub.inboxTilesTop)
            }
            if let accessory {
                accessory.padding(.top, DS.Spacing.md)
            }
        }
        .dsLandscapeReadable(maxWidth: DS.Hub.landscapeWidth - 2 * DS.Spacing.lg)
        .padding(.horizontal, landscape ? DS.Spacing.xxl : DS.Spacing.lg)
        .padding(.top, DS.Hub.headerTop)
        .padding(.bottom, tiles != nil || accessory != nil ? DS.Hub.headerBottom
                          : (items.isEmpty ? DS.Hub.headerBottom : DS.Hub.headerBottomLine))
        .frame(maxWidth: .infinity, alignment: .leading)
        .adminBandBackground(landscape: landscape)
        .dsLightStatusBar()
    }
}

// MARK: - شريط التحديد

/// وضع «تحديد» (spec C.2): أسفل الشاشة، أبيض بخطّ رفيع فوقه — «3 محدّد» · «تحديد الكل»، ثم «قبول (3)» الكحلي و«رفض (3)»
/// الأحمر الخفيف (لمن يملكه). كلاهما يسأل قبل التنفيذ
struct AdminInboxSelectionBar: View {
    let count: Int
    let allPicked: Bool
    let canPickAll: Bool
    let canReject: Bool
    let busy: Bool
    let onToggleAll: () -> Void
    let onApprove: () -> Void
    let onReject: () -> Void
    /// ما تقبله «موافقة» فعلاً — طلبات الانضمام خارجها (خطة إصلاح «الوارد» ٢٠٢٦-١١-٢٩)؛ nil = `count`
    var approveCount: Int? = nil
    /// سطر تحت الأزرار: «طلبات الانضمام تُراجع واحداً واحداً»
    var note: String? = nil
    @Environment(\.dynamicTypeSize) private var typeSize

    /// العيّنة inbox-header (٢٠٢٦-١١-٢٨): «موافقة (N)» أخضر · «رفض (N)» إطار أحمر · «تحديد الكل» رمادي في صفّ واحد —
    /// العدد في عنوان الرأس «تحديد · N»
    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: DS.Spacing.sm))
            : AnyLayout(HStackLayout(spacing: DS.Spacing.sm))
        let approvable = approveCount ?? count
        VStack(spacing: DS.Spacing.xs) {
        layout {
            Button(action: onApprove) {
                AdminBoxActionFace(title: approvable > 0 ? L10n.t("موافقة (\(approvable))", "Approve (\(approvable))") : L10n.t("موافقة", "Approve"),
                                   style: .approve, busy: busy)
            }
            .buttonStyle(DSPressStyle())
            .disabled(approvable == 0 || busy)
            .opacity(approvable == 0 ? DSActionFill.disabledOpacity : 1)
            if canReject {
                Button(action: onReject) {
                    AdminBoxActionFace(title: count > 0 ? L10n.t("رفض (\(count))", "Reject (\(count))") : L10n.t("رفض", "Reject"),
                                       style: .reject)
                }
                .buttonStyle(DSPressStyle())
                .disabled(count == 0 || busy)
                .opacity(count == 0 ? DSActionFill.disabledOpacity : 1)
            }
            Button(action: onToggleAll) {
                AdminBoxActionFace(title: allPicked ? L10n.t("إلغاء الكل", "Deselect all") : L10n.t("تحديد الكل", "Select all"),
                                   style: .plain)
            }
            .buttonStyle(DSPressStyle())
            .disabled(!canPickAll)
        }
            if let note {
                Text(note)
                    .dsFont(.footnote)
                    .foregroundColor(DS.Color.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(AdminInboxText.selected(count))
        .dsPageMargin()
        .padding(.vertical, DS.Spacing.sm)
        .background(DS.Hub.background.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { AdminRowDivider() }
    }
}

// MARK: - وقت الصفّ

/// «8:40 ص» — وقت الصفّ في بطاقة يومه (التاريخ في عنوان اليوم)، أرقام لاتينية كبقية اللوحة. بلا تاريخ = فارغ
enum AdminInboxClock {
    static func text(_ date: Date) -> String {
        guard date != .distantPast else { return "" }
        return (L10n.isArabic ? ar : en).string(from: date)
    }

    private static let ar = formatter("ar@numbers=latn")
    private static let en = formatter("en_US")

    private static func formatter(_ locale: String) -> DateFormatter {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: locale)
        f.dateFormat = "h:mm a"
        return f
    }
}

// MARK: - تعبئات رمز النوع

enum AdminInboxTypeFill {
    /// تعبئة ثابتة تحت الرمز الأبيض (لا تفتح في الداكن) — من عائلة الكحلي والذهبي بمعنى النوع
    static func fill(for tint: Color) -> Color {
        if tint == DS.Color.palm { return DS.Color.palmFill }
        if tint == DS.Color.sea { return DS.Color.seaFill }
        if tint == DS.Color.sadu { return DS.Color.saduFill }
        if tint == DS.Color.slate || tint == DS.Color.deceased { return DS.Color.slateFill }
        if tint == DS.Color.accent { return DS.Color.goldFill }
        if tint == DS.Color.error { return DS.Color.errorFill }
        if tint == DS.Color.female { return DS.Color.femaleFill }
        // عيّنة تنظيم الإدارة ٢٠٢٦-١١-٣٠: البلاغ بنفسجي داكن، وألوان الحال بتعبئتها الثابتة
        if tint == DS.Color.inboxReportInk { return DS.Color.inboxReportFill }
        if tint == DS.Color.warning { return DS.Color.warningFill }
        if tint == DS.Color.success { return DS.Color.successFill }
        if tint == DS.Color.info { return DS.Color.inboxRequestsFill }
        return DS.Color.primaryFill
    }
}

#endif
