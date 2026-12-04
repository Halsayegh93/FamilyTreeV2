import Foundation

// MARK: - تسجيل البنت «من العائلة»: خطوة الأب (مواصفة daughter-onboarding النسخة ٣، §٢-١ و§٥-٣ ب و§٥-٣ ي)
//
// بعد الاسم والميلاد واختيار «أنثى» يصير الزرّ «التالي» ← خطوة الأب (النقطة ٣ من ٤) ← الإرسال ← شاشة الانتظار (٤ من ٤):
//  • auto: السيرفر يطابق الكلمات ٢–٤ من اسمها كلمةً بكلمة (`signup_father_lookup('auto', اسمها)`):
//      واحد ← «هل هذا هو الأب؟» · اثنان أو ثلاثة ← «أيّهما الأب؟» بلا اختيار مسبق · لا شيء ← البحث (مملوءاً، «لا توجد نتائج»)
//      · كثير ← البحث («النتائج كثيرة…») · خطأ ← البحث («تعذّر البحث»، «إعادة المحاولة» تعيد auto)
//      · حدّ المحاولات ← «بيانات الأب» بسطر الحدّ · `not_allowed` ← «بيانات الأب» بلا السطر · أقل من ٣ كلمات صالحة ← البحث فارغاً بلا نداء.
//  • البحث بزرّ «بحث» فقط، ٣ كلمات (حرفان فأكثر، بلا اسم العائلة) وإلا سطر «يُكتب الاسم الكامل» بلا نداء.
//  • «بيانات الأب» (الأب غير موجود): الاسم كما كُتب (٣ أجزاء فأكثر بـ`NameUnits`) و«الأب متوفى»، أو «الأب من خارج العائلة» ← المصدر
//    «من خارج العائلة» (س٩: أول ٣ أجزاء من اسمها والميلاد والجنس، والعائلة فارغة).
//  • الحقول في طلب الانضمام قبل `|family_signup:1` وقبل `|matched_ids:` (§١-٥) — والنسخ القديمة بلا `father_pick` = `legacy`.
// كل نصّ وحدّ «بانتظار المالك» هنا (سطر واحد لكل قرار). الفحص بلا محاكي: `tests/daughter-onboarding/DJ1/main.swift`.

enum DaughterJoinRules {

    typealias Origin = SignupOriginRules.Origin
    typealias Step = DSMotionRules.SignupStep

    // MARK: الحدود (توصيات المواصفة — س٧ بانتظار المالك)

    /// كلمات البحث: الأب · الجد · جدّ الأب (مطابقة كلمة بكلمة على السيرفر)
    static let queryWords = 3
    /// أقل حروف لكل كلمة بحث
    static let minWordLetters = 2
    /// أقصى ما يُعرض من نتائج (السيرفر يرجع `too_many` عند الرابعة)
    static let maxResults = 3
    /// «الأب غير موجود»: ٣ أجزاء على الأقل و١٢٠ حرفاً على الأكثر (كحارس السيرفر)
    static let missingNameMinUnits = 3
    static let missingNameMaxLength = 120
    /// «الأب من خارج العائلة» (س٩): أول ثلاثة أجزاء من اسمها تنتقل إلى «الاسم الثلاثي»
    static let outsideCarryParts = 3

    // MARK: الكلمات — نسخة `private.lineage_name_words` (التطبيع ثم «عبد» + التالية كلمة)

    struct Word: Equatable {
        /// كما كُتبت (للعرض) — «عبد الحميد» بمسافتها
        let display: String
        /// المفتاح المطبّع (أإآٱ←ا، ة←ه، ى←ي، بلا تشكيل ولا تطويل، حروف صغيرة)
        let key: String
    }

    /// كلمات النص بتطبيع السيرفر: يُحذف التشكيل (U+064B…U+065F، U+0670) والتطويل، ثم الحروف الصغيرة و«أإآٱةى» ← «اااا هي»،
    /// والفصل عند كل ما ليس حرفاً عربياً أو لاتينياً صغيراً أو رقماً، و«عبد» تلتصق بالتالية
    static func words(_ text: String) -> [Word] {
        var tokens: [(display: String, key: String)] = []
        var display = String.UnicodeScalarView(), key = String.UnicodeScalarView()
        func flush() {
            if !key.isEmpty { tokens.append((String(display), String(key))) }
            display = .init(); key = .init()
        }
        for s in text.unicodeScalars {
            let v = s.value
            if (0x064B...0x065F).contains(v) || v == 0x0670 || v == 0x0640 { continue }
            let lower = (0x41...0x5A).contains(v) ? Unicode.Scalar(v + 0x20)! : s
            guard isWordScalar(lower.value) else { flush(); continue }
            display.append(s)
            key.append(translate(lower))
        }
        flush()
        var out: [Word] = []
        var i = 0
        while i < tokens.count {
            if tokens[i].key == "عبد", i + 1 < tokens.count {
                out.append(Word(display: tokens[i].display + " " + tokens[i + 1].display, key: tokens[i].key + tokens[i + 1].key))
                i += 2
            } else {
                out.append(Word(display: tokens[i].display, key: tokens[i].key))
                i += 1
            }
        }
        return out
    }

    private static func isWordScalar(_ v: UInt32) -> Bool {
        (0x0621...0x064A).contains(v) || (0x0660...0x0669).contains(v) || (0x0671...0x06FF).contains(v)
            || (0x61...0x7A).contains(v) || (0x30...0x39).contains(v)
    }

    private static func translate(_ s: Unicode.Scalar) -> Unicode.Scalar {
        switch s.value {
        case 0x0623, 0x0625, 0x0622, 0x0671: return "\u{0627}"
        case 0x0629: return "\u{0647}"
        case 0x0649: return "\u{064A}"
        default: return s
        }
    }

    /// مفاتيح أسماء العوائل (بلا مسافات) و«المحمدعلي» دائماً
    static func familyKeys(_ families: [String]) -> Set<String> {
        Set((families + [SignupOriginRules.familyName]).map { words($0).map(\.key).joined() }.filter { !$0.isEmpty })
    }

    /// كلمات الاسم بعد حذف أسماء العوائل
    static func nameWords(_ text: String, families: [String]) -> [Word] {
        let fam = familyKeys(families)
        return words(text).filter { !fam.contains($0.key) }
    }

    private static func usable(_ w: [Word]) -> Bool { w.allSatisfy { $0.key.count >= minWordLetters } }

    /// auto: الكلمات ٢–٤ من اسمها (ثلاث بالضبط بعد حذف العائلة، كل كلمة حرفان فأكثر) — nil = `short_query` بلا نداء
    static func autoWords(name: String, families: [String]) -> [Word]? {
        let w = nameWords(name, families: families)
        guard w.count >= queryWords + 1 else { return nil }
        let q = Array(w[1...queryWords])
        return usable(q) ? q : nil
    }

    /// البحث: أول ثلاث كلمات مما كُتب (بلا العائلة) — nil = سطر «يُكتب الاسم الكامل» بلا نداء
    static func searchWords(_ typed: String, families: [String]) -> [Word]? {
        let w = nameWords(typed, families: families)
        guard w.count >= queryWords else { return nil }
        let q = Array(w.prefix(queryWords))
        return usable(q) ? q : nil
    }

    static func canSearch(_ typed: String, families: [String]) -> Bool { searchWords(typed, families: families) != nil }

    /// ما يُملأ به البحث بعد auto: الكلمات ٢–٤ كما كُتبت — فارغ إن لم تكتمل
    static func prefill(name: String, families: [String]) -> String {
        autoWords(name: name, families: families)?.map(\.display).joined(separator: " ") ?? ""
    }

    /// «من اسمك المسجّل: فاطمة **اياد عبدالحميد حسن**»: الاسم الأول ثم الأجزاء ٢–٤ (عريضة)
    static func registeredLine(name: String, families: [String]) -> (first: String, rest: String) {
        let w = nameWords(name, families: families)
        let first = w.first?.display ?? SignupOriginRules.tidy(name)
        return (first, w.dropFirst().prefix(queryWords).map(\.display).joined(separator: " "))
    }

    // MARK: ردّ السيرفر (`signup_father_lookup`)

    nonisolated enum LookupStatus: String, Decodable, Equatable { case ok, shortQuery = "short_query", tooMany = "too_many" }

    nonisolated struct Candidate: Equatable, Identifiable, Decodable {
        let id: UUID
        let fullName: String
        enum CodingKeys: String, CodingKey { case id, fullName = "full_name" }
        init(id: UUID, fullName: String) { self.id = id; self.fullName = fullName }
    }

    nonisolated struct LookupResponse: Decodable, Equatable {
        let status: LookupStatus
        let results: [Candidate]
        init(status: LookupStatus, results: [Candidate]) { self.status = status; self.results = results }
    }

    /// فشل النداء: الحدّ (`rate_limited` / `rate_limited_global`) · غير مسموح (`not_allowed`) · غيرها (شبكة، دالة غير موجودة…)
    enum Failure: Equatable { case rateLimited, notAllowed, error }

    static func failure(hint: String?) -> Failure {
        switch hint {
        case "rate_limited", "rate_limited_global": return .rateLimited
        case "not_allowed": return .notAllowed
        default: return .error
        }
    }

    enum Outcome: Equatable {
        case response(LookupResponse)
        case failed(Failure)
    }

    // MARK: الحالات (§٢-١)

    enum SearchState: Equatable {
        /// قبل الضغط على «بحث»
        case idle
        /// ما كُتب أقل من ثلاث كلمات صالحة — سطر «يُكتب الاسم الكامل» بلا نداء
        case needsFull
        case loading
        case results([Candidate])
        case empty
        case tooMany
        case error
    }

    enum Screen: Equatable {
        /// auto يعمل
        case loading
        /// «هل هذا هو الأب؟»
        case confirmOne(Candidate)
        /// «أيّهما الأب؟» — بلا اختيار مسبق
        case pickMany([Candidate])
        case search(SearchState)
        /// «بيانات الأب» — `limited` = سطر «وصلتِ إلى حدّ محاولات البحث…»
        case missing(limited: Bool)
    }

    /// بعد auto
    static func afterAuto(_ outcome: Outcome) -> Screen {
        switch outcome {
        case .response(let r):
            switch r.status {
            case .shortQuery: return .search(.idle)
            case .tooMany: return .search(.tooMany)
            case .ok:
                switch r.results.count {
                case 0: return .search(.empty)
                case 1: return .confirmOne(r.results[0])
                case 2...maxResults: return .pickMany(r.results)
                default: return .search(.tooMany)
                }
            }
        case .failed(.rateLimited): return .missing(limited: true)
        case .failed(.notAllowed): return .missing(limited: false)
        case .failed(.error): return .search(.error)
        }
    }

    /// البحث يُملأ بالكلمات ٢–٤ بعد auto؟ (لا بعد `short_query`)
    static func prefillsAfterAuto(_ outcome: Outcome) -> Bool {
        if case .response(let r) = outcome, r.status == .shortQuery { return false }
        return true
    }

    /// بعد بحث بزرّ «بحث»
    static func afterSearch(_ outcome: Outcome) -> Screen {
        switch outcome {
        case .response(let r):
            switch r.status {
            case .shortQuery: return .search(.needsFull)
            case .tooMany: return .search(.tooMany)
            case .ok:
                if r.results.isEmpty { return .search(.empty) }
                return r.results.count > maxResults ? .search(.tooMany) : .search(.results(r.results))
            }
        case .failed(.rateLimited): return .missing(limited: true)
        case .failed(.notAllowed): return .missing(limited: false)
        case .failed(.error): return .search(.error)
        }
    }

    // MARK: حقول الأب في طلب الانضمام (§١-٥)

    enum Pick: String, Equatable { case auto, search, missing, legacy, legacyInvalid = "legacy_invalid" }

    struct FatherChoice: Equatable {
        var pick: Pick
        var fatherId: UUID? = nil
        var fatherName: String? = nil
        var missingName: String? = nil
        var deceased: Bool = false
    }

    static func chosen(_ c: Candidate, pick: Pick) -> FatherChoice {
        FatherChoice(pick: pick, fatherId: c.id, fatherName: clean(c.fullName))
    }

    static func missing(name: String, deceased: Bool) -> FatherChoice {
        FatherChoice(pick: .missing, missingName: clean(name), deceased: deceased)
    }

    /// القيمة في نصّ مفصول بـ`|`: بلا `|` وبمسافات مفردة
    static func clean(_ s: String) -> String {
        SignupOriginRules.tidy(s.replacingOccurrences(of: "|", with: " "))
    }

    /// `|father_id:<uuid>|father_name:<…>|father_pick:auto` · `|father_missing:<…>|father_deceased:1|father_pick:missing`
    static func fatherFields(_ c: FatherChoice) -> String {
        switch c.pick {
        case .auto, .search:
            guard let id = c.fatherId else { return "" }
            let name = clean(c.fatherName ?? "")
            return "|father_id:\(id.uuidString.lowercased())" + (name.isEmpty ? "" : "|father_name:\(name)")
                + "|father_pick:\(c.pick.rawValue)"
        case .missing:
            let name = clean(c.missingName ?? "")
            guard !name.isEmpty else { return "" }
            return "|father_missing:\(name)" + (c.deceased ? "|father_deceased:1" : "") + "|father_pick:missing"
        case .legacy, .legacyInvalid:
            // يكتبها السيرفر وحده للطلبات القديمة
            return ""
        }
    }

    /// حقول «نص|مفتاح:قيمة|…» (كقارئ «الوارد» `joinDetailFields`)
    static func detailFields(_ details: String?) -> [String: String] {
        var out: [String: String] = [:]
        for part in (details ?? "").split(separator: "|") {
            guard let colon = part.firstIndex(of: ":") else { continue }
            let key = part[..<colon].trimmingCharacters(in: .whitespaces)
            let value = part[part.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            if !key.isEmpty { out[key] = value }
        }
        return out
    }

    /// قراءة حقول الأب — nil = لا أب في الطلب. بلا `father_pick` = نسخة قديمة (`legacy`)؛ المعرّف بحروف كبيرة أو صغيرة سواء
    static func parseFatherFields(details: String?) -> FatherChoice? {
        let f = detailFields(details)
        let id = f["father_id"].flatMap { UUID(uuidString: $0) }
        let name = f["father_name"].map { clean($0) }.flatMap { $0.isEmpty ? nil : $0 }
        let missing = f["father_missing"].map { clean($0) }.flatMap { $0.isEmpty ? nil : $0 }
        guard let raw = f["father_pick"] else {
            guard id != nil else { return nil }
            return FatherChoice(pick: .legacy, fatherId: id, fatherName: name)
        }
        let pick = Pick(rawValue: raw) ?? .legacy
        switch pick {
        case .missing:
            return FatherChoice(pick: .missing, missingName: missing, deceased: f["father_deceased"] == "1")
        case .legacyInvalid:
            // السيرفر حذف الاسم — المربّع يبدأ «اختيار الأب»
            return FatherChoice(pick: .legacyInvalid, fatherId: id)
        default:
            return FatherChoice(pick: pick, fatherId: id, fatherName: name)
        }
    }

    // MARK: «تعديل الطلب» (`set_my_join_father`) — أي رفض يظهر لها ولا يكمل كأنه نجح

    /// رسالة فشل تعديل حقول الأب: الأب غير صالح · الاسم ناقص · حدّ المحاولات · قيد المراجعة · الطلب غير موجود — وغيرها نصّ
    /// السيرفر العربي إن وصل، وإلا رسالة عامة
    static func editFailure(hint: String?, serverMessage: String?) -> String {
        switch hint ?? "" {
        case "bad_father": return text(Ar.badFather, "The chosen father isn't in the tree.")
        case "name_required", "name_too_long": return text(Ar.missingShort, "Write the father's full name.")
        case "rate_limited", "rate_limited_global":
            return text(Ar.rateLimited, "You've reached the search limit. Send your father's name to the admins, or try later.")
        case "request_in_review": return text(Ar.requestInReview, "The request is under review — it can't be edited now.")
        case "request_not_found": return text(Ar.requestNotFound, "Your join request wasn't found — refresh the status.")
        default:
            if let t = serverMessage?.trimmingCharacters(in: .whitespacesAndNewlines),
               t.unicodeScalars.contains(where: { (0x0621...0x064A).contains($0.value) }) {
                return t
            }
            return text(Ar.editFailed, "Couldn't edit the request. Please try again.")
        }
    }

    // MARK: ما يعرضه مربّع الإدارة (س١٧)

    enum AdminFather: Equatable {
        /// لا أب (طلب قديم بلا أب، أو `legacy_invalid`) — يبدأ «اختيار الأب»
        case none
        /// أب من الشجرة (`auto`/`search`/`legacy`)
        case chosen(id: UUID, name: String?)
        /// «الأب غير موجود في الشجرة — كتبت: «…»»
        case missing(name: String, deceased: Bool)
    }

    static func adminFather(_ c: FatherChoice?) -> AdminFather {
        guard let c else { return .none }
        switch c.pick {
        case .auto, .search, .legacy:
            guard let id = c.fatherId else { return .none }
            return .chosen(id: id, name: c.fatherName)
        case .missing:
            guard let n = c.missingName else { return .none }
            return .missing(name: n, deceased: c.deceased)
        case .legacyInvalid:
            return .none
        }
    }

    /// أب الطلب كما تقرؤه الشاشة القديمة (`fatherId`) — `legacy_invalid` لا أب
    static func effectiveFatherId(_ c: FatherChoice?) -> UUID? {
        if case .chosen(let id, _) = adminFather(c) { return id }
        return nil
    }

    // MARK: «بيانات الأب»

    static func missingNameValid(_ s: String) -> Bool {
        let t = clean(s)
        return NameUnits.count(t) >= missingNameMinUnits && t.count <= missingNameMaxLength
    }

    /// الخطأ تحت الحقل — nil فارغاً أو صحيحاً
    static func missingNameError(_ s: String) -> String? {
        let t = clean(s)
        guard !t.isEmpty, !missingNameValid(t) else { return nil }
        return text(Ar.missingShort, "Write the father's full name.")
    }

    /// «الأب من خارج العائلة» (س٩): أول ثلاثة أجزاء من اسمها (بلا العائلة) لـ«الاسم الثلاثي»
    static func outsideCarryName(_ name: String, families: [String]) -> String {
        nameWords(name, families: families).prefix(outsideCarryParts).map(\.display).joined(separator: " ")
    }

    // MARK: النقاط (§٢-١): ذكر/خارج ٣، وأنثى «من العائلة» ٤ — النقطة الأخيرة = الانتظار

    static func isDaughterFamily(origin: Origin?, gender: String) -> Bool {
        origin == .family && gender.lowercased() == "female"
    }

    static func steps(origin: Origin?, gender: String) -> [Step] {
        isDaughterFamily(origin: origin, gender: gender) ? [.choose, .form, .father, .waiting] : [.choose, .form, .waiting]
    }

    static func dotIndex(_ step: Step, origin: Origin?, gender: String) -> Int {
        let s = steps(origin: origin, gender: gender)
        return s.firstIndex(of: step) ?? (s.count - 1)
    }

    /// شاشة الانتظار: أربع نقاط إن كان في طلبها `father_pick` لم يكتبه السيرفر للقديمة
    static func waitingSteps(details: String?) -> [Step] {
        let pick = parseFatherFields(details: details)?.pick
        return pick == .auto || pick == .search || pick == .missing ? [.choose, .form, .father, .waiting] : [.choose, .form, .waiting]
    }

    // MARK: سطور العدد

    static func resultsCaption(_ n: Int) -> String {
        switch n {
        case 1: return text(Ar.resultsOne, "One result · up to 3 names shown")
        case 2: return text(Ar.resultsTwo, "Two results · up to 3 names shown")
        default: return text(Ar.resultsMany(n), "\(n) results · up to 3 names shown")
        }
    }

    static func manyTitle(_ n: Int) -> String {
        n == 2 ? text(Ar.whichOfTwo, "Which one is the father?") : text(Ar.whichOfMany, "Which one is the father?")
    }

    static func manyTail(_ n: Int) -> String {
        n == 2 ? text(Ar.twoMatch, " — two matching names.") : text(Ar.threeMatch, " — three matching names.")
    }

    static func notAmong(_ n: Int) -> String {
        n == 2 ? text(Ar.notAmongTwo, "The father isn't either of them") : text(Ar.notAmongMany, "The father isn't one of them")
    }

    /// مربّع الإدارة: «بنت واحدة» / «اسمان متطابقان» / «N بنات»
    static func daughtersCount(_ n: Int, sameName: Int) -> String {
        if sameName >= 2 { return text(Ar.twoSame, "Two identical names") }
        switch n {
        case 0: return text(Ar.noDaughters, "No daughters")
        case 1: return text(Ar.oneDaughter, "One daughter")
        case 2: return text(Ar.twoDaughters, "Two daughters")
        case 3...10: return text("\(n) بنات", "\(n) daughters")
        default: return text("\(n) بنتاً", "\(n) daughters")
        }
    }

    // MARK: الأب الذي اختارته: كلماته المطابقة لاسمها (الأب = كلمتها ٢، الجد = ٣، جدّ الأب = ٤)

    struct FatherWord: Equatable {
        let text: String
        let matches: Bool
    }

    /// اسم الأب كلمةً كلمة: الكلمة i خضراء إن ساوت كلمتها i+1 (بالتطبيع)
    static func fatherWords(father: String, applicant: String, families: [String]) -> [FatherWord] {
        let a = nameWords(applicant, families: families)
        return words(father).enumerated().map { i, w in
            FatherWord(text: w.display, matches: i + 1 < a.count && i < queryWords && a[i + 1].key == w.key)
        }
    }

    /// «الأب والجد مطابقان»: أول كلمتين من اسم الأب = كلمتاها الثانية والثالثة
    static func fatherAndGrandfatherMatch(father: String, applicant: String, families: [String]) -> Bool {
        let w = fatherWords(father: father, applicant: applicant, families: families)
        return w.count >= 2 && w[0].matches && w[1].matches
    }

    // MARK: النصوص (§٥-٣ ب، ي — «مقترح» معلَّم)

    enum Ar {
        // مربّع البيانات (٠٠)
        static let next = "التالي"
        static let afterNote = "بعدها: تأكيد الأب، ثم الإرسال."
        // الأب (٠١، ح١)
        static let confirmTitle = "هل هذا هو الأب؟"
        static let fromRegistered = "من اسمك المسجّل: "
        static let yesSend = "نعم، أرسل الطلب"
        static let searchMyself = "لا، أبحث بنفسي"
        static let notInTree = "الأب غير موجود في الشجرة"
        static let adminConfirms = "تؤكّد الإدارة الربط"
        static let whichOfTwo = "أيّهما الأب؟"
        /// مقترح (ثلاثة أسماء)
        static let whichOfMany = "أيّهم الأب؟"
        static let twoMatch = " — اسمان مطابقان."
        /// مقترح
        static let threeMatch = " — ثلاثة أسماء مطابقة."
        static let pickFirst = "اختاري الأب أولاً"
        static let notAmongTwo = "الأب ليس منهما"
        /// مقترح
        static let notAmongMany = "الأب ليس منهم"
        // البحث (٠١أ، ح٢–ح٤)
        static let searchTitle = "البحث عن الأب"
        static let searchSub = "يُرجى كتابة اسم الأب كاملاً، ثم اختياره."
        static let limitLine = "يُكتب الاسم الكامل · عدد محاولات البحث محدود"
        static let resultsOne = "نتيجة واحدة · تظهر حتى 3 أسماء فقط"
        /// مقترح
        static let resultsTwo = "نتيجتان · تظهر حتى 3 أسماء فقط"
        /// مقترح
        static func resultsMany(_ n: Int) -> String { "\(n) نتائج · تظهر حتى 3 أسماء فقط" }
        static let back = "رجوع"
        static let send = "أرسل الطلب"
        static let searching = "جارٍ البحث…"
        static let noResults = "لا توجد نتائج لهذا الاسم"
        static let noResultsBody = "تأكّدي من كتابة الاسم كاملاً، أو أرسلي اسم الأب للإدارة."
        static let searchFailed = "تعذّر البحث"
        static let searchFailedBody = "تحقّقي من الاتصال، ثم أعيدي المحاولة."
        static let retry = "إعادة المحاولة"
        /// مقترح
        static let tooMany = "النتائج كثيرة — اكتبي اسم الأب كاملاً."
        /// مقترح — `rate_limited` و`rate_limited_global` (نصّ السيرفر نفسه)
        static let rateLimited = "وصلتِ إلى حدّ محاولات البحث. أرسلي اسم الأب للإدارة، أو حاولي لاحقاً."
        // «بيانات الأب» (٠١ب)
        static let missingTitle = "بيانات الأب"
        static let missingSub = "الأب غير موجود في الشجرة؟ تضيفه الإدارة، ثم تربطك به."
        static let missingLabel = "اسم الأب الكامل"
        static let missingHint = "يُكتب كما هو، ولا يُضاف إليه شيء تلقائياً."
        static let fatherDeceased = "الأب متوفى"
        static let or = "أو"
        static let outsideFather = "الأب من خارج العائلة"
        static let outsideHint = "تنتقلين إلى «الأم من العائلة» (بنت بنت)."
        /// مقترح — خطأ «الأب غير موجود»
        static let missingShort = "يُرجى كتابة اسم الأب كاملاً."
        // أخطاء السيرفر
        static let badFather = "الأب المختار غير موجود في الشجرة."
        /// نصّ السيرفر (`set_my_join_father`، request_in_review)
        static let requestInReview = "الطلب قيد المراجعة لدى الإدارة — لا يُعدَّل الآن."
        /// مقترح (request_not_found)
        static let requestNotFound = "لم يُعثر على طلب الانضمام — يُرجى تحديث الحالة."
        /// مقترح (شبكة أو غيرها)
        static let editFailed = "تعذّر تعديل الطلب. يُرجى المحاولة مرة أخرى."

        // الإدارة — الانضمام (٠٢أ/ب، ح٥–ح٧)
        static let chosenFather = "الأب الذي اختارته من الشجرة"
        static let changeFather = "تغيير الأب"
        static let change = "تغيير"
        static let fatherGrandMatch = "الأب والجد مطابقان"
        static let fatherGrandDiffers = "الأب أو الجد مختلف"
        static func applicantFather(_ n: String) -> String { "المتقدّمة · الأب الذي اختارته: \(n)" }
        static func daughtersOf(_ n: String) -> String { "بنات \(n) في شجرة النساء" }
        static let oneDaughter = "بنت واحدة"
        static let twoDaughters = "بنتان"
        static let noDaughters = "بلا بنات"
        static let twoSame = "اسمان متطابقان"
        static let nameMatches = "الاسم مطابق"
        static let noAccount = "بلا حساب"
        static let hasLogin = "لها حساب دخول"
        static let hasLoginLocked = "لها حساب دخول — لا يمكن الربط بها"
        static let twinsWarning = "بنتان بنفس الاسم تحت نفس الأب — تأكّد من الزوج قبل الاختيار."
        static func wifeOf(_ n: String) -> String { "زوجة: \(n)" }
        static let noHusband = "بلا زوج مسجّل"
        static let manualSearch = "ابحث في شجرة النساء يدوياً"
        static let manualHeader = "بحث في شجرة النساء"
        static let noneYet = "لم تختر سجلاً بعد"
        static let noneAvailable = "لا سجلّ متاح للربط"
        static let pickRight = "اختر الشخص الصحيح"
        static let confirmLink = "تأكيد الربط"
        static let backToData = "‹ رجوع للبيانات"
        static let newDaughterInstead = "بنت جديدة بدل الربط"
        static let inboxWithFather = "مع الأب"
        /// مقترح (س١٧)
        static func missingFather(_ n: String) -> String { "الأب غير موجود في الشجرة — كتبت: «\(n)»" }
        static let missingDeceased = "متوفى"
        /// مقترح (س١٧)
        static let missingGuide = "أضِف الأب من «الشجرة» بأدوات الإدارة، ثم اختره من «تغيير الأب»."
        /// مقترح
        static let inboxFatherMissing = "الأب غير موجود"
        static let pickFatherTitle = "اختيار الأب"

        static var all: [String] {
            [next, afterNote, confirmTitle, fromRegistered, yesSend, searchMyself, notInTree, adminConfirms, whichOfTwo,
             whichOfMany, twoMatch, threeMatch, pickFirst, notAmongTwo, notAmongMany, searchTitle, searchSub, limitLine,
             resultsOne, resultsTwo, resultsMany(3), back, send, searching, noResults, noResultsBody, searchFailed,
             searchFailedBody, retry, tooMany, rateLimited, missingTitle, missingSub, missingLabel, missingHint,
             fatherDeceased, or, outsideFather, outsideHint, missingShort, badFather, requestInReview, requestNotFound, editFailed,
             chosenFather, changeFather, change, fatherGrandMatch, fatherGrandDiffers, applicantFather("فلان"),
             daughtersOf("فلان"), oneDaughter, twoDaughters, noDaughters, twoSame, nameMatches, noAccount, hasLogin,
             hasLoginLocked, twinsWarning, wifeOf("فلان"), noHusband, manualSearch, manualHeader, noneYet, noneAvailable,
             pickRight, confirmLink, backToData, newDaughterInstead, inboxWithFather, missingFather("فلان"),
             missingDeceased, missingGuide, inboxFatherMissing, pickFatherTitle]
        }
    }

    static func text(_ ar: String, _ en: String) -> String {
        #if ADMIN_LOGIC_TEST
        ar
        #else
        L10n.t(ar, en)
        #endif
    }
}
