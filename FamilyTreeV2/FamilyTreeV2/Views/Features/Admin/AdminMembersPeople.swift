import Foundation

// MARK: - «مَن» داخل «تصفية» العائلة (الوحدة F5، طلب المالك ٢٠٢٦-١١-٢٦)
//
// المالك: «المربعات العلوية في العائلة رجل و امراءة و خارج العائلة خلهم اسبط و خلهم داخل التصفية». فصار:
//  - مربّعات الرأس الثلاثة حُذفت، وصارت المجموعة الأولى في «تصفية» «مَن» — اختيار متعدّد: «رجال» (شجرة الرجال كما كانت
//    القائمة) · «نساء» (نساء العائلة من شجرة النساء — قاعدة مربّع «امرأة» و`AdminWomenPanel` نفسها) · «خارج العائلة»
//    (زوجات من عوائل ثانية، بنات البنات، أزواج البنات، أبناء البنات — الأحياء وحدهم، قاعدة المربّع القديم نفسها).
//  - الصفحة تُفتح على {رجال} شريحةً عادية تُزال (F3: الافتراضي شريحة). بلا اختيار = الثلاث، و«الكل» يمسح المجموعة.
//  - أكثر من فئة = أقسام بالترتيب «الرجال · N» · «النساء · N» · «خارج العائلة · N»؛ والرجال بالفروع كما كانوا بلا بحث.
//  - بقية المجموعات لكل فئة حيث تنطبق: «الحساب» (الرجال بحساب الدخول، النساء وخارج العائلة بالربط بحساب) · «الحالة»
//    (الكل؛ خارج العائلة أحياء فقط) · «الفرع» (الرجال بفرعهم، النساء بفرع الأب، خارج العائلة بفرع قريبهم من العائلة:
//    الزوج، أو أبو الأم/الزوجة — من لا يُعرف قريبه لا يدخل فرعاً). المجموعة التي لا تنطبق على المختار تختفي من الورقة
//    (وتُمسح اختياراتها — لا تبقى شريحة لا تُزال): «الحالة» مع {خارج العائلة} وحدها، و«القائمة» (روابط الرجال القديمة)
//    بلا «رجال».
//  - من لا يرى صفحة «نساء العائلة» (المراقب — للمالك والمدير وحدهما) لا يرى «مَن»: القائمة رجال كما كانت.
//  - T2: كل عدد (الورقة، الشرائح، «النتيجة الآن»، سطر النتيجة، السطر المطويّ) من النطاق نفسه الذي تُرسم منه الأقسام —
//    `count` و`sections` يقرآن الـ`Scope` نفسه بشرط `matches` نفسه.
//
// «كل شي بالعائلة يكون على هذا الطريقة» (طلب المالك ٢٠٢٦-١١-٣٠): كل خيار في «يحتاج مراجعة» و«القائمة» للرجال والنساء
// (وخارج العائلة حين يُختار) بالفكرة نفسها — كل صفّ يحمل قوائمه (`Person.reviews`/`lists`) والنطاق يصفّي بها:
//  - «بيانات ناقصة»: الرجل الحيّ بلا ميلاد أو جنس أو صورة وهو مسجّل (فهرس الرجال)؛ المرأة الحيّة بلا تاريخ ميلاد (الجنس
//    مكتوب دائماً في شجرة النساء، ولا صور للإناث)؛ ابن البنت بقاعدة الرجل؛ زوج البنت من خارج العائلة بلا ميلاد.
//  - «لم يفتحوا التطبيق»: الرجل برقم ولم يدخل أبداً؛ المرأة (ومن خارج العائلة) حسابها المربوط برقم ولم يدخل أبداً.
//  - «غائبون 21 يوماً»: الحساب على جهاز ولم يُفتح ٢١ يوماً — للرجل حسابه، وللمرأة حسابها المربوط، ولابن البنت آخر دخوله.
//  - «مخفيون»: قائمة وحدها من `hidden_members_report()` — «الرجال» كل ذكر مخفي و«النساء» كل أنثى مخفية (`hiddenMode`)،
//    لا تجتمع مع بقية «يحتاج مراجعة»، و«خارج العائلة» ليس قسماً فيها (كلٌّ بجنسه).
//  - «القائمة» القديمة: «انضافوا هذا الأسبوع» · «يستخدم التطبيق» · «لا تصله الإشعارات» · «حساب موقوف» · «تاريخ الوفاة
//    مكتمل» للجميع؛ «بلا رقم هاتف» للرجال وحدهم (شجرة النساء بلا أرقام).
//  - الهبوط من رقم للرجال وحدهم يبقى على {رجال} (T2)، والصفحة تفتح على {رجال، نساء}.
//  - «رجال» = قاعدة الشجرة (`AdminMenCount`، إصلاحات المنتقد ٢٠٢٦-١١-٣٠): لا معلّق ولا حساب امرأة ولا موقوف ولا مخفي ولا بلا
//    اسم ولا ابن بنت — فعدده = حلقة «اليوم» ورأس الشجرة. المخفي في «مخفيون»، والموقوف في «القائمة ← حساب موقوف» (`inTree`).
// منطق خالص (Foundation + طقم التصفية) يُفحص بلا محاكي — الأمر في رأس tests/admin-redesign/F5/main.swift.

enum AdminPeopleLogic {
    typealias Population = AdminMembersLanding.Population
    typealias Account = AdminMembersLanding.Account
    typealias Life = AdminMembersLanding.Life
    typealias Review = AdminMembersLanding.Review
    typealias Tally = AdminMembersLogic.Tally

    /// ما تُفتح عليه الصفحة: الرجال (القائمة كما كانت) — شريحة «رجال» تُزال
    // رجال + نساء = «الإجمالي» نفسه في لوحة الإدارة (المالك ٢٠٢٦-١١-٢٧ «الاجمالي يختلف في لوحة الادارة عن قسم العائلة»)
    static let pageDefault: Set<Population> = [.men, .women]

    // MARK: الحالة

    /// تصفية «العائلة» (F3 + F5): «مَن» · «الحساب» · «الحالة» اختيار متعدّد (فارغة = «الكل»؛ «مَن» الفارغة = الثلاث)،
    /// «الفرع» اختيار واحد (منتقٍ شجري)، و«القائمة» فلتر إضافي من رابط قديم (القيمة الخام لـ`AdminMemberSub`)
    struct Filters: Equatable {
        var people: Set<Population>
        var accounts: Set<Account>
        var lives: Set<Life>
        var branch: UUID?
        var sub: String?
        /// «يحتاج مراجعة»: «بيانات ناقصة» · «لم يفتحوا التطبيق» · «غائبون 21 يوماً» — اختيار متعدّد (أيّها) لكل فئة،
        /// أو «مخفيون» وحده؛ فارغة = بلا فلتر
        var reviews: Set<Review>
        /// «الترتيب» — يبقى مع «مسح الكل»
        var sort: AdminMembersLogic.Sort = .alphabetical

        init(people: Set<Population> = AdminPeopleLogic.pageDefault, accounts: Set<Account> = [], lives: Set<Life> = [],
             branch: UUID? = nil, sub: String? = nil, reviews: Set<Review> = []) {
            self.people = people
            self.accounts = accounts.subtracting([.all])
            self.lives = lives.subtracting([.all])
            self.branch = branch
            self.sub = sub
            self.reviews = reviews.intersection(AdminMembersLogic.filterReviews)
        }

        /// الروابط القديمة والهبوط: كل اختيار شريحة تُزال (`AdminMembersLogic.picks`)، و«مَن» الغائبة = {رجال}
        init(_ o: AdminMembersLogic.Opening) {
            self.init(people: o.people ?? AdminPeopleLogic.pageDefault, accounts: AdminMembersLogic.picks(o.account),
                      lives: AdminMembersLogic.picks(o.life), branch: o.branch, sub: o.sub, reviews: o.reviews)
        }
    }

    /// «مخفيون» (طلب المالك ٢٠٢٦-١١-٣٠): قائمة وحدها — صفوف `hidden_members_report()` بالجنس لا الأعضاء
    static func hiddenMode(_ reviews: Set<Review>) -> Bool { reviews.contains(.hidden) }
    static func hiddenMode(_ s: Filters) -> Bool { hiddenMode(s.reviews) }

    /// «القائمة» القديمة التي تنطبق على كل فئة بالفكرة نفسها — غيرها («بلا رقم هاتف»، وما يأتي من رابط) للرجال وحدهم
    static let sharedLists: Set<String> = ["newThisWeek", "usingApp", "noPush", "frozen", "deathComplete"]
    /// «القائمة ← حساب موقوف» — تقرأ من كل الأعضاء لا من أعضاء الشجرة وحدهم (الموقوف خارج «رجال»)
    static let frozenList = "frozen"
    /// «القائمة» التي تحتاج قوائم الحسابات (`AdminAccountsStore`)
    static let accountLists: Set<String> = ["usingApp", "noPush", "noPhone"]

    /// الفئات الظاهرة بترتيب الأقسام: بلا اختيار = الثلاث؛ ومن لا يرى صفحة النساء = الرجال وحدهم
    static func effective(_ people: Set<Population>, seesOthers: Bool) -> [Population] {
        guard seesOthers else { return [.men] }
        return Population.allCases.filter { people.isEmpty || people.contains($0) }
    }

    /// الفئات الظاهرة لحالة: «مخفيون» بالرجال والنساء وحدهما (كلٌّ بجنسه)، و«القائمة» الخاصة بالرجال على الرجال وحدهم
    static func effective(_ s: Filters, seesOthers: Bool) -> [Population] {
        var shown = effective(s.people, seesOthers: seesOthers)
        if hiddenMode(s) { shown.removeAll { $0 == .outside } }
        if let sub = s.sub, !hiddenMode(s), !sharedLists.contains(sub) { shown.removeAll { $0 != .men } }
        return shown
    }

    /// خيارات «الأعضاء»: «خارج العائلة» ليس قسماً في «مخفيون» (كل مخفي في قسم جنسه)
    static func peopleOptions(_ s: Filters) -> [Population] {
        hiddenMode(s) ? [.men, .women] : Population.allCases
    }

    /// أكثر من فئة = أقسام بعناوينها
    static func showsSections(_ people: Set<Population>, seesOthers: Bool) -> Bool {
        effective(people, seesOthers: seesOthers).count > 1
    }

    static func showsSections(_ s: Filters, seesOthers: Bool) -> Bool {
        effective(s, seesOthers: seesOthers).count > 1
    }

    /// «الحالة» لا تنطبق على {خارج العائلة} وحدها (أحياء فقط بقاعدة المالك)
    static func showsLife(_ people: Set<Population>, seesOthers: Bool) -> Bool {
        effective(people, seesOthers: seesOthers) != [.outside]
    }

    static func showsLife(_ s: Filters, seesOthers: Bool) -> Bool {
        effective(s, seesOthers: seesOthers) != [.outside]
    }

    /// «القائمة» (روابط قديمة) تنطبق ما دامت لفئة ظاهرة: المشتركة دائماً (إلا مع «مخفيون»)، وقائمة الرجال مع الرجال
    static func showsList(_ people: Set<Population>, seesOthers: Bool) -> Bool {
        effective(people, seesOthers: seesOthers).contains(.men)
    }

    static func showsList(_ s: Filters, seesOthers: Bool) -> Bool {
        guard let sub = s.sub else { return true }
        if hiddenMode(s) { return false }
        return sharedLists.contains(sub) || effective(s.people, seesOthers: seesOthers).contains(.men)
    }

    /// يحتاج قوائم الحسابات قبل أن يُعدّ («—» لا صفر): «في التطبيق» للرجال (حساب الدخول)، و«لم يفتحوا»/«غائبون» لكل
    /// فئة (استخدام الحساب)، و«القائمة» التي من الحسابات. «بيانات ناقصة» تُعدّ بما وصل كما كانت
    static func waitsForAccounts(_ s: Filters, _ p: Population) -> Bool {
        if p == .men && !s.accounts.isEmpty { return true }
        if hiddenMode(s) { return false }
        if s.reviews.contains(.notOpened) || s.reviews.contains(.inactive) { return true }
        if let sub = s.sub, accountLists.contains(sub) { return true }
        return false
    }

    /// بعد كل لمسة: اختيارات المجموعة المخفية تُمسح — لا شريحة تبقى بلا مجموعة تزيلها، ولا عدد يخالف القائمة.
    /// «مخفيون» وحده في مجموعته، بلا «خارج العائلة» ولا «القائمة»
    static func normalize(_ s: inout Filters, seesOthers: Bool) {
        if hiddenMode(s) {
            if s.reviews.count > 1 { s.reviews = [.hidden] }
            s.people.remove(.outside)
            s.sub = nil
        }
        if !showsLife(s, seesOthers: seesOthers) { s.lives = [] }
        if !showsList(s, seesOthers: seesOthers) { s.sub = nil }
    }

    /// لمسة خيار في «يحتاج مراجعة»: «مخفيون» قائمة وحدها — اختياره يمسح البقية، واختيار غيره يمسحه؛ والبقية أيّها
    static func toggle(_ r: Review, in s: inout Filters) {
        if s.reviews.contains(r) {
            s.reviews.remove(r)
        } else if r == .hidden {
            s.reviews = [.hidden]
        } else {
            s.reviews.remove(.hidden)
            s.reviews.insert(r)
        }
    }

    /// اسم خيار «يحتاج مراجعة» وشريحته
    static func title(_ r: Review) -> String {
        switch r {
        case .gaps:      return L10n.t("بيانات ناقصة", "Missing data")
        case .notOpened: return L10n.t("لم يفتحوا التطبيق", "Never opened the app")
        case .inactive:  return L10n.t("غائبون 21 يوماً", "Away 21+ days")
        case .hidden:    return L10n.t("مخفيون", "Hidden")
        case .living:    return L10n.t("هل ما زالوا أحياء؟", "Still alive?")
        case .death:     return L10n.t("تواريخ وفاة ناقصة", "Missing death dates")
        case .problems:  return L10n.t("مشكلات الشجرة", "Tree problems")
        }
    }

    static var reviewGroupTitle: String { L10n.t("يحتاج مراجعة", "Needs review") }

    /// ترتيب الرجال: بالفروع بلا تصفية غير «مَن» ولا بحث (كما كان)، أبجدياً، أو الأقرب للبحث. النساء وخارج العائلة
    /// أبجدياً (أو بالأقرب) دائماً. «مخفيون»: أبجدياً، أو «الأحدث» = الأحدث إخفاءً (بلا أقسام فروع)
    static func order(_ s: Filters, seesOthers: Bool, searching: Bool) -> AdminMembersLogic.Order {
        if searching { return .relevance }
        if hiddenMode(s) && s.sort == .branches { return .alphabetical }
        return s.sort.order   // أبجدياً افتراضاً؛ «بالفروع» و«الأحدث إضافة» من «الترتيب» (٢٠٢٦-١١-٢٩)
    }

    /// «مسح الكل»: افتراض الصفحة (رجال + نساء، بلا فلتر) — الترتيب يبقى
    static func clearAll(_ s: inout Filters) {
        let sort = s.sort
        s = Filters()
        s.sort = sort
    }

    // MARK: قوائم الصفّ — الفكرة نفسها لكل فئة

    /// استخدام الحساب المربوط بصفّ (المرأة وزوج البنت: حسابها المربوط؛ ابن البنت: حسابه) — كفئات «الاستخدام»
    enum AccountUse: Equatable {
        /// لا حساب مربوط، أو لا يُعرف
        case none
        /// حساب برقم لم يدخل أبداً (`never_logged`)
        case neverOpened
        /// على جهاز وفتح التطبيق خلال ٢١ يوماً
        case active
        /// على جهاز ولم يفتحه ٢١ يوماً أو أكثر
        case idle
        /// دخل بلا جهاز (لا تصله الإشعارات)
        case noDevice
    }

    /// «يحتاج مراجعة» لصفّ من خارج فهرس الرجال (المرأة، زوج البنت، ابن البنت) — الأحياء وحدهم كما للرجال
    static func reviews(deceased: Bool, missingData: Bool, account: AccountUse) -> Set<Review> {
        guard !deceased else { return [] }
        var out: Set<Review> = []
        if missingData { out.insert(.gaps) }
        if account == .neverOpened { out.insert(.notOpened) }
        if account == .idle { out.insert(.inactive) }
        return out
    }

    /// «القائمة» القديمة لصفّ من خارج فهرس الرجال — بقواعد قوائم الرجال نفسها (`AdminMembersIndex.build`)
    static func lists(deceased: Bool, addedThisWeek: Bool, account: AccountUse, frozen: Bool,
                      deathComplete: Bool) -> Set<String> {
        var out: Set<String> = []
        if deceased {
            if deathComplete { out.insert("deathComplete") }
            return out
        }
        if addedThisWeek { out.insert("newThisWeek") }
        if frozen { out.insert("frozen") }
        switch account {
        case .active:   out.insert("usingApp")
        case .noDevice: out.insert("noPush")
        default:        break
        }
        return out
    }

    // MARK: النصوص

    /// اسم الخيار في «مَن» وشريحته وسطر الوصف
    static func title(_ p: Population) -> String {
        switch p {
        case .men:     return L10n.t("رجال", "Men")
        case .women:   return L10n.t("نساء", "Women")
        case .outside: return L10n.t("خارج العائلة", "Outside the family")
        }
    }

    /// عنوان القسم: «الرجال · 2,729»
    static func sectionTitle(_ p: Population) -> String {
        switch p {
        case .men:     return L10n.t("الرجال", "Men")
        case .women:   return L10n.t("النساء", "Women")
        case .outside: return L10n.t("خارج العائلة", "Outside the family")
        }
    }

    static var groupTitle: String { L10n.t("الأعضاء", "Members") }

    static func title(_ a: Account) -> String {
        switch a {
        case .all:     return AdminFilterText.all
        case .with:    return L10n.t("لهم حساب", "Have an account")
        case .without: return L10n.t("بلا حساب", "No account")
        }
    }

    static func title(_ l: Life) -> String {
        switch l {
        case .all:      return AdminFilterText.all
        case .alive:    return L10n.t("أحياء", "Living")
        case .deceased: return L10n.t("متوفون", "Deceased")
        }
    }

    /// سطر الوصف الذهبي تحت «العائلة ⌄»: ما تعرضه القائمة — الفئات المختارة («رجال · نساء») ثم الفرع، أو «كل العائلة»
    static func caption(_ s: Filters, seesOthers: Bool, branch: String?) -> String {
        var parts: [String] = []
        let shown = effective(s, seesOthers: seesOthers)
        if seesOthers && shown.count < Population.allCases.count { parts += shown.map { title($0) } }
        let name = branch?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !name.isEmpty { parts.append(name) }
        return parts.isEmpty ? AdminMembersLogic.caption(branch: nil) : parts.joined(separator: " · ")
    }

    /// المعدود بعد الرقم: «رجل» (كما كان) · «امرأة/امرأتان/نساء/امرأةً» · «فرد/فردان/أفراد/فرداً» حين تختلط الفئات أو
    /// تكون خارج العائلة (رجال ونساء)
    static func noun(_ s: Filters, seesOthers: Bool, _ n: Int) -> String {
        switch effective(s, seesOthers: seesOthers) {
        case [.men]:
            return L10n.t("رجل", "men")
        case [.women]:
            return L10n.t(AdminFilterText.noun(n, one: "امرأة", two: "امرأتان", few: "نساء", many: "امرأةً"),
                          n == 1 ? "woman" : "women")
        default:
            return L10n.t(AdminFilterText.noun(n, one: "فرد", two: "فردان", few: "أفراد", many: "فرداً"),
                          n == 1 ? "person" : "people")
        }
    }

    // MARK: القائمة والأعداد (مصدر واحد — T2)

    /// صفّ في القائمة كما يحتاجه الفلتر
    struct Person: Equatable {
        let population: Population
        let deceased: Bool
        /// الرجل: حساب دخول؛ المرأة وخارج العائلة: مربوط بحساب
        let hasAccount: Bool
        /// من يقرّر «الفرع»: الرجل نفسه، أبو المرأة، قريب الخارجي من العائلة — nil = لا يُعرف (لا يدخل فرعاً)
        let anchor: UUID?
        /// قوائم «يحتاج مراجعة» التي هو فيها — و`[.hidden]` وحدها = صفّ من قائمة «مخفيون» (لا عضو في القائمة العادية)
        let reviews: Set<Review>
        /// «القائمة» القديمة التي هو فيها (القيم الخام لـ`AdminMemberSub`)
        let lists: Set<String>
        /// من أعضاء الشجرة بقاعدتها (`AdminMenCount`: لا موقوف ولا مخفي…) — false = خارج «رجال» وأعدادها؛ الموقوف يُرى من
        /// «القائمة ← حساب موقوف» وحدها، والمخفي من «مخفيون»
        let inTree: Bool

        init(population: Population, deceased: Bool, hasAccount: Bool, anchor: UUID?, reviews: Set<Review> = [],
             lists: Set<String> = [], inTree: Bool = true) {
            self.population = population
            self.deceased = deceased
            self.hasAccount = hasAccount
            self.anchor = anchor
            self.reviews = reviews
            self.lists = lists
            self.inTree = inTree
        }
    }

    /// صفوف فئة بعد البحث والفرع و«القائمة» (قبل «الحساب» و«الحالة») وعدّها ٢×٢
    struct Part: Equatable {
        var rows: [Int] = []
        var tally = Tally()
    }

    typealias Scope = [Population: Part]

    /// النطاق من المرشّحين (بعد البحث، بترتيب العرض): «مخفيون» صفوفه وحدها وإلا الأعضاء وحدهم، ثم «يحتاج مراجعة» (أيّها)
    /// و«القائمة» على كل فئة، ويُقسم بالفئة، ويُصفّى بالفرع (`branch` = أعضاء الفرع المختار — nil = كل الفروع)، و«خارج
    /// العائلة» أحياء فقط دائماً
    static func scope(_ persons: [Person], candidates: [Int], branch: Set<UUID>?, reviews: Set<Review> = [],
                      sub: String? = nil) -> Scope {
        let hidden = hiddenMode(reviews)
        var out: Scope = [:]
        for i in candidates where persons.indices.contains(i) {
            let p = persons[i]
            guard p.reviews.contains(.hidden) == hidden else { continue }
            if !hidden {
                // «رجال» = قاعدة الشجرة (= حلقة «اليوم» ورأس الشجرة)، و«حساب موقوف» القديمة تقرأ من كل الأعضاء
                if !p.inTree && sub != frozenList { continue }
                if !reviews.isEmpty && p.reviews.isDisjoint(with: reviews) { continue }
                if let sub, !p.lists.contains(sub) { continue }
            }
            if p.population == .outside && p.deceased { continue }
            if let branch {
                guard let anchor = p.anchor, branch.contains(anchor) else { continue }
            }
            out[p.population, default: Part()].rows.append(i)
            out[p.population, default: Part()].tally.add(deceased: p.deceased, hasLogin: p.hasAccount)
        }
        return out
    }

    /// «الحساب» و«الحالة» على صفّ — الشرط الواحد للقائمة والعدّ (`Tally.count(accounts:lives:)`)
    static func matches(_ p: Person, accounts: Set<Account>, lives: Set<Life>) -> Bool {
        AdminMembersLogic.matches(deceased: p.deceased, hasLogin: p.hasAccount, accounts: accounts, lives: lives)
    }

    struct Section: Equatable {
        let population: Population
        let rows: [Int]
    }

    /// الأقسام بترتيبها (فئة واحدة = قسم واحد بلا عنوان). فئة تنتظر قوائم الحسابات (`waitsForAccounts`) بلا صفوف — الصفحة
    /// تعرض «جارٍ تحميل الحسابات» مكانها
    static func sections(_ scope: Scope, persons: [Person], _ s: Filters, seesOthers: Bool,
                         accountsReady: Bool) -> [Section] {
        effective(s, seesOthers: seesOthers).map { p in
            if waitsForAccounts(s, p) && !accountsReady { return Section(population: p, rows: []) }
            let rows = (scope[p]?.rows ?? []).filter { matches(persons[$0], accounts: s.accounts, lives: s.lives) }
            return Section(population: p, rows: rows)
        }
    }

    /// عدد النتيجة لحالة (من نطاقها) — nil = فئة لم تُحمَّل بعد، أو تنتظر قوائم الحسابات («—» لا صفر)
    static func count(_ scope: Scope, _ s: Filters, seesOthers: Bool, ready: Set<Population>,
                      accountsReady: Bool) -> Int? {
        var total = 0
        for p in effective(s, seesOthers: seesOthers) {
            guard ready.contains(p) else { return nil }
            if waitsForAccounts(s, p) && !accountsReady { return nil }
            total += (scope[p]?.tally ?? Tally()).count(accounts: s.accounts, lives: s.lives)
        }
        return total
    }

    // MARK: ورقة «تصفية»

    /// مجموعات «العائلة»: يحتاج مراجعة ← الأعضاء ← الحالة ← في التطبيق ← الفرع ← الترتيب (و«القائمة» من رابط). عدد كل خيار
    /// = النتيجة لو اختير وحده في مجموعته مع بقية الاختيارات (`result` للحالة المجرّبة). المجموعة التي لا تنطبق لا تُرسم.
    /// - current: الحالة المرسومة (معدود سطر النتيجة) — كل حالة أخرى معدودها من `stateNoun`
    /// - result: عدد النتيجة لأي حالة (يشمل البحث — نفس ما يُرى)
    /// - showsHidden: «مخفيون» بين الخيارات (دالته على السيرفر تقبل المتصل)
    /// - branchPicker: منتقي الفرع داخل الورقة (`BranchPickerSheet`)
    static func filterSet(current: Filters = Filters(), seesOthers: Bool, showsHidden: Bool = true,
                          result: @escaping (Filters) -> Int?,
                          branchTitle: @escaping (UUID) -> String, subTitle: @escaping (String) -> String,
                          branchPicker: @escaping (_ current: UUID?, _ pick: @escaping (UUID?) -> Void)
                              -> AdminFilterDestination) -> AdminFilterSet<Filters> {
        // الخيار وحده في مجموعته مع بقية الاختيارات كما هي (بلا إصلاح): «خارج العائلة» مع «المتوفون» = 0 — ما يضيفه فعلاً.
        // «مخفيون» يغيّر «الأعضاء» معه (بلا «خارج العائلة»)، فعدده بعد الإصلاح = ما يُرى حين يُختار
        func probe(_ s: Filters, _ change: (inout Filters) -> Void) -> Int? {
            var next = s
            change(&next)
            if hiddenMode(next) { normalize(&next, seesOthers: seesOthers) }
            return result(next)
        }
        let reviewOptions = AdminMembersLogic.filterReviews.filter { showsHidden || $0 != .hidden }
        var set = AdminFilterSet<Filters>(
            noun: { n in noun(current, seesOthers: seesOthers, n) },
            normalize: { normalize(&$0, seesOthers: seesOthers) },
            resultCount: result,
            groups: { s in
                // ورقة «القائمة» (موافقة المالك ٢٠٢٦-١١-٢٩): يحتاج مراجعة ← الأعضاء ← الحالة ← في التطبيق ← الفرع ←
                // الترتيب (و«القائمة» من رابط قديم آخرها). «يحتاج مراجعة» لكل فئة (٢٠٢٦-١١-٣٠)
                var groups: [AdminFilterGroup<Filters>] = []
                let review = AdminFilterGroup<Filters>.choices("review", title: reviewGroupTitle, values: \.reviews,
                                                               options: reviewOptions.map { r in
                    AdminFilterOption(r, title(r), count: probe(s) { $0.reviews = [r] })
                })
                groups.append(exclusive(review, reviewOptions).toned(.review))
                if seesOthers {
                    groups.append(.choices("people", title: groupTitle, values: \.people, options: peopleOptions(s).map { p in
                        AdminFilterOption(p, title(p), count: probe(s) { $0.people = [p] })
                    }))
                }
                if showsLife(s, seesOthers: seesOthers) {
                    groups.append(.choices("life", title: L10n.t("الحالة", "Status"), values: \.lives,
                                           options: [Life.alive, .deceased].map { l in
                        AdminFilterOption(l, title(l), count: probe(s) { $0.lives = [l] })
                    }))
                }
                groups.append(.choices("account", title: L10n.t("في التطبيق", "In the app"), values: \.accounts,
                                       options: [Account.with, .without].map { a in
                    AdminFilterOption(a, title(a), count: probe(s) { $0.accounts = [a] })
                }))
                groups.append(.picker("branch", title: L10n.t("الفرع", "Branch"), value: \.branch, all: nil,
                                      allTitle: L10n.t("كل الفروع", "All branches"), valueTitle: s.branch.map(branchTitle),
                                      chooseTitle: L10n.t("اختر فرعاً", "Pick a branch"),
                                      count: s.branch == nil ? nil : result(s), ownsHeader: true,
                                      destination: branchPicker))
                groups.append(.order("order", title: L10n.t("الترتيب", "Order"), value: \.sort, standard: .alphabetical,
                                     options: AdminMembersLogic.Sort.allCases.map { AdminFilterOption($0, $0.title) }))
                if let sub = s.sub, showsList(s, seesOthers: seesOthers) {
                    groups.append(.single("list", title: L10n.t("القائمة", "List"), value: \.sub, neutral: nil, options: [
                        AdminFilterOption<String?>(nil, AdminFilterText.all, count: probe(s) { $0.sub = nil }),
                        AdminFilterOption<String?>(sub, subTitle(sub), count: result(s)),
                    ]))
                }
                return groups
            })
        set.stateNoun = { s, n in noun(s, seesOthers: seesOthers, n) }
        set.listStyle = true
        set.clearAll = { clearAll(&$0) }
        return set
    }

    /// صفوف «يحتاج مراجعة» بلمسة `toggle` («مخفيون» وحده) بدل الإضافة والإزالة العادية — الشرائح و«الكل» كما هي
    private static func exclusive(_ g: AdminFilterGroup<Filters>, _ options: [Review]) -> AdminFilterGroup<Filters> {
        let rows = g.rows.map { row in
            AdminFilterGroup<Filters>.Row(id: row.id, title: row.title, count: row.count, isSelected: row.isSelected,
                                          select: { s in
                                              guard options.indices.contains(row.id) else { return }
                                              toggle(options[row.id], in: &s)
                                          })
        }
        return AdminFilterGroup<Filters>(id: g.id, title: g.title, role: g.role, selection: g.selection,
                                         showsCounts: g.showsCounts, allTitle: g.allTitle, rows: rows,
                                         pickerRow: g.pickerRow, isActive: g.isActive, clear: g.clear, chips: g.chips,
                                         tone: g.tone)
    }
}
