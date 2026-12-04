import Foundation

// MARK: - «أكمل بيانات أسرتك» — استكمال البنت بعد القبول (مواصفة daughter-onboarding النسخة ٣، §٢-١ و§١-٦ و§٥-٣ ج–ط)
//
// بعد قبول البنت «من العائلة» يفتح لها التطبيق كاملاً، وبطاقة «أكمل بيانات أسرتك» في الرئيسية ومكان «الأسرة» في الملف حتى ترسل.
// الخطوات من السيرفر (`my_daughter_family().steps`): الأم ← الزواج ← الأبناء ← المراجعة — ودون الحدّ «الأم ← المراجعة» بلا أي
// نصّ عن العمر. «غير متزوجة» تُسقط «الأبناء». المسودة على السيرفر (`save_daughter_family_draft`) وشكلها §١-٦ حرفياً، والإرسال
// `submit_daughter_family` ← «وصل طلبك». ما هو مسجّل في الشجرة (الأم، الزوج، الأبناء) يظهر مقفلاً ولا يُرسل.
// قرارات المالك المفتوحة: سطر واحد لكل قرار أدناه. الفحص بلا محاكي: `tests/daughter-onboarding/DF1/main.swift`.

enum DaughterFamilyRules {

    // MARK: قرارات المالك (التوصيات الافتراضية — كل قرار سطر واحد)

    /// س١ (المالك ٢٠٢٦-١٢-٠٢): «زواج آخر» لا يظهر للعضوة أبداً — للخصوصية؛ خيار خاص بالإدارة، تُبلَّغ بالتواصل أو الخاص
    /// ويُربط يدوياً على السيرفر. لا تفتحه بلا طلب المالك (ويلزم معه `other_marriages = true` من السيرفر)
    static let allowsOtherMarriage = false

    /// يظهر «إضافة زواج آخر»؟ قرار المالك والسيرفر معاً
    static func showsOtherMarriage(serverAllows: Bool) -> Bool { allowsOtherMarriage && serverAllows }
    /// س٣: ما هو مسجّل في الشجرة يظهر مقفلاً «مسجّل في الشجرة»، وتُرسل الإضافات فقط
    static let locksRegistered = true
    /// س٥: بعد «إرسال للإدارة» تختفي بطاقة الرئيسية، وبطاقة الملف «قيد المراجعة» + «تعديل البيانات» حتى القرار
    static let homeCardWhilePending = false
    /// س٨: صدفة الاستكمال بلا «تسجيل الخروج» — «رجوع» و«أكمل لاحقاً» فقط
    static let showsSignOut = false
    /// س١٤: «لاحقاً» في بطاقة الرئيسية تخفيها حتى الفتح التالي للتطبيق فقط
    static let laterHidesUntilRelaunch = true
    /// س١٥: الظهور الافتراضي للزوج والأبناء «ظاهر لأفراد العائلة»
    nonisolated static let defaultVisible = true

    // MARK: الحدود (كالسيرفر §١-٣ و§١-٦)

    static let outsideNameMinUnits = 3
    static let nameMaxLength = 120
    static let firstNameMaxLength = 60
    static let maxNewChildren = 20
    static let maxExistingChildren = 40
    /// كلمات الاسم المختصر في العناوين («اياد عبدالحميد حسن»)
    static let shortNameWords = 3

    // MARK: الخطوات

    nonisolated enum Step: String, Codable, CaseIterable, Equatable {
        case intro, mother, marriage, children, review
    }

    /// الخطوات الأربع كاملة (البالغة)
    nonisolated static let fullSteps: [Step] = [.mother, .marriage, .children, .review]

    /// خطوات المسار: من السيرفر (بلا «البداية»)، و«غير متزوجة» بلا زوج مسجّل تُسقط «الأبناء»
    nonisolated static func steps(server: [Step], marital: Marital?, registeredHusband: Bool) -> [Step] {
        var s = server.filter { $0 != .intro }
        if s.isEmpty { s = fullSteps }
        if !s.contains(.review) { s.append(.review) }
        if marital == .single && !registeredHusband { s.removeAll { $0 == .children } }
        return s
    }

    /// مسار قصير (الأم والمراجعة فقط) — يُعرف من الخطوات وحدها، بلا أي عمر
    nonisolated static func isShort(_ steps: [Step]) -> Bool { !steps.contains(.marriage) }

    static func next(after s: Step, in steps: [Step]) -> Step? {
        if s == .intro { return steps.first }
        guard let i = steps.firstIndex(of: s), i + 1 < steps.count else { return nil }
        return steps[i + 1]
    }

    /// السابقة — nil = الأولى (الرجوع إلى «البداية»)
    static func previous(before s: Step, in steps: [Step]) -> Step? {
        guard let i = steps.firstIndex(of: s), i > 0 else { return nil }
        return steps[i - 1]
    }

    /// الخطوة المحفوظة على المسار الحالي: إن سقطت («الأبناء» بعد «غير متزوجة») فالتي تليها في الترتيب
    static func resolve(_ saved: Step, in steps: [Step]) -> Step {
        if saved == .intro { return steps.first ?? .mother }
        if steps.contains(saved) { return saved }
        let order = Step.allCases
        let from = order.firstIndex(of: saved) ?? 0
        return order[from...].first { steps.contains($0) } ?? (steps.last ?? .review)
    }

    struct Progress: Equatable {
        /// الخطوات المنجزة قبل التي توقّفت عندها
        let done: Int
        let total: Int
        let at: Step
    }

    static func progress(saved: Step, steps: [Step]) -> Progress {
        let at = resolve(saved, in: steps)
        return Progress(done: steps.firstIndex(of: at) ?? 0, total: steps.count, at: at)
    }

    // MARK: المسودة (§١-٦ — يكتبها التطبيق، والسيرفر يطبّع المعرّفات ويفحص الشكل)

    nonisolated enum Marital: String, Codable, Equatable { case married, single }
    nonisolated enum MotherSource: String, Codable, Equatable {
        case fatherWife = "father_wife", familyNew = "family_new", outside, registered
    }
    nonisolated enum MarriageSource: String, Codable, Equatable { case family, outside, registered }
    nonisolated enum Gender: String, Codable, Equatable { case male, female }

    nonisolated struct Mother: Codable, Equatable {
        var source: MotherSource
        var womanId: String? = nil
        var fatherId: String? = nil
        var firstName: String? = nil
        var name: String? = nil
        var deceased: Bool? = nil

        enum CodingKeys: String, CodingKey {
            case source, womanId = "woman_id", fatherId = "father_id", firstName = "first_name", name, deceased
        }
    }

    nonisolated struct NewChild: Codable, Equatable, Identifiable {
        var key: String
        var firstName: String = ""
        var gender: Gender? = nil
        /// «2022-05-01» — nil = «بدون تاريخ»
        var birth: String? = nil
        var deceased: Bool = false
        var id: String { key }

        enum CodingKeys: String, CodingKey { case key, firstName = "first_name", gender, birth, deceased }

        init(key: String, firstName: String = "", gender: Gender? = nil, birth: String? = nil, deceased: Bool = false) {
            self.key = key; self.firstName = firstName; self.gender = gender; self.birth = birth; self.deceased = deceased
        }

        /// الحقول الغائبة بقيمها الافتراضية (صفّ لم يكتمل)
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            key = try c.decode(String.self, forKey: .key)
            firstName = (try? c.decodeIfPresent(String.self, forKey: .firstName)) ?? ""
            gender = try? c.decodeIfPresent(Gender.self, forKey: .gender)
            birth = try? c.decodeIfPresent(String.self, forKey: .birth)
            deceased = (try? c.decodeIfPresent(Bool.self, forKey: .deceased)) ?? false
        }
    }

    nonisolated struct Marriage: Codable, Equatable {
        var key: String
        var source: MarriageSource
        var manId: String? = nil
        var name: String? = nil
        var deceased: Bool = false
        var visible: Bool = DaughterFamilyRules.defaultVisible
        var childrenNone: Bool = false
        var childrenExisting: [String] = []
        var childrenNew: [NewChild] = []
        var childrenVisible: Bool = DaughterFamilyRules.defaultVisible

        enum CodingKeys: String, CodingKey {
            case key, source, manId = "man_id", name, deceased, visible, childrenNone = "children_none",
                 childrenExisting = "children_existing", childrenNew = "children_new", childrenVisible = "children_visible"
        }

        init(key: String, source: MarriageSource) { self.key = key; self.source = source }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            key = try c.decodeIfPresent(String.self, forKey: .key) ?? "m1"
            source = (try? c.decode(MarriageSource.self, forKey: .source)) ?? .outside
            manId = try c.decodeIfPresent(String.self, forKey: .manId)
            name = try c.decodeIfPresent(String.self, forKey: .name)
            deceased = try c.decodeIfPresent(Bool.self, forKey: .deceased) ?? false
            visible = try c.decodeIfPresent(Bool.self, forKey: .visible) ?? DaughterFamilyRules.defaultVisible
            childrenNone = try c.decodeIfPresent(Bool.self, forKey: .childrenNone) ?? false
            childrenExisting = try c.decodeIfPresent([String].self, forKey: .childrenExisting) ?? []
            childrenNew = try c.decodeIfPresent([NewChild].self, forKey: .childrenNew) ?? []
            childrenVisible = try c.decodeIfPresent(Bool.self, forKey: .childrenVisible) ?? DaughterFamilyRules.defaultVisible
        }
    }

    nonisolated struct Draft: Codable, Equatable {
        var v: Int = 1
        var mother: Mother? = nil
        var marital: Marital? = nil
        var marriages: [Marriage] = []

        enum CodingKeys: String, CodingKey { case v, mother, marital, marriages }

        init() {}

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            v = try c.decodeIfPresent(Int.self, forKey: .v) ?? 1
            mother = try? c.decodeIfPresent(Mother.self, forKey: .mother)
            marital = try? c.decodeIfPresent(Marital.self, forKey: .marital)
            marriages = (try? c.decodeIfPresent([Marriage].self, forKey: .marriages)) ?? []
        }

        /// `marital` يُكتب دائماً (null قبل الاختيار) كما في §١-٦
        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(v, forKey: .v)
            try c.encodeIfPresent(mother, forKey: .mother)
            if let marital { try c.encode(marital, forKey: .marital) } else { try c.encodeNil(forKey: .marital) }
            try c.encode(marriages, forKey: .marriages)
        }

        var isEmpty: Bool { mother == nil && marital == nil && marriages.isEmpty }
    }

    // MARK: ردّ السيرفر `my_daughter_family()` (§١-٤ ج)

    nonisolated enum Status: String, Codable, Equatable {
        case open, submitted, infoRequested = "info_requested", rejected, done
    }

    nonisolated struct Person: Decodable, Equatable, Identifiable {
        let id: UUID
        let fullName: String
        var firstName: String? = nil
        /// زوجة الأب من خارج العائلة (`outside`)
        var outside: Bool? = nil
        var deceased: Bool? = nil
        /// الزوج المسجّل من رجال الشجرة (`family`) — false = زوج من خارج العائلة (أبناؤه تحتها في شجرة النساء)
        var family: Bool? = nil

        enum CodingKeys: String, CodingKey {
            case id, fullName = "full_name", firstName = "first_name", outside = "is_outside_family", outsideAlt = "outside",
                 deceased = "is_deceased", deceasedAlt = "deceased", name, family
        }

        init(id: UUID, fullName: String, firstName: String? = nil, outside: Bool? = nil, deceased: Bool? = nil, family: Bool? = nil) {
            self.id = id; self.fullName = fullName; self.firstName = firstName; self.outside = outside; self.deceased = deceased
            self.family = family
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try c.decode(UUID.self, forKey: .id)
            fullName = try c.decodeIfPresent(String.self, forKey: .fullName) ?? c.decodeIfPresent(String.self, forKey: .name) ?? ""
            firstName = try c.decodeIfPresent(String.self, forKey: .firstName)
            outside = try c.decodeIfPresent(Bool.self, forKey: .outside) ?? c.decodeIfPresent(Bool.self, forKey: .outsideAlt)
            deceased = try c.decodeIfPresent(Bool.self, forKey: .deceased) ?? c.decodeIfPresent(Bool.self, forKey: .deceasedAlt)
            family = try? c.decodeIfPresent(Bool.self, forKey: .family)
        }
    }

    nonisolated struct Father: Decodable, Equatable {
        let id: UUID?
        let fullName: String
        let short: String?
        enum CodingKeys: String, CodingKey { case id, fullName = "full_name", short }
        init(id: UUID?, fullName: String, short: String?) { self.id = id; self.fullName = fullName; self.short = short }
    }

    nonisolated struct Me: Decodable, Equatable {
        let nodeId: UUID?
        let firstName: String?
        let fullName: String?
        enum CodingKeys: String, CodingKey { case nodeId = "node_id", firstName = "first_name", fullName = "full_name" }
        init(nodeId: UUID?, firstName: String?, fullName: String?) { self.nodeId = nodeId; self.firstName = firstName; self.fullName = fullName }
    }

    nonisolated struct Registered: Decodable, Equatable {
        var mother: Person? = nil
        var husband: Person? = nil
        var otherMarriages: [Person] = []
        enum CodingKeys: String, CodingKey { case mother, husband, otherMarriages = "other_marriages" }
        init(mother: Person? = nil, husband: Person? = nil, otherMarriages: [Person] = []) {
            self.mother = mother; self.husband = husband; self.otherMarriages = otherMarriages
        }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            mother = try? c.decodeIfPresent(Person.self, forKey: .mother)
            husband = try? c.decodeIfPresent(Person.self, forKey: .husband)
            otherMarriages = (try? c.decodeIfPresent([Person].self, forKey: .otherMarriages)) ?? []
        }
    }

    nonisolated struct Ask: Decodable, Equatable {
        let fields: [String]
        let note: String?
        init(fields: [String], note: String?) { self.fields = fields; self.note = note }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            fields = (try? c.decodeIfPresent([String].self, forKey: .fields)) ?? []
            note = try? c.decodeIfPresent(String.self, forKey: .note)
        }
        enum CodingKeys: String, CodingKey { case fields, note }
    }

    nonisolated struct State: Decodable, Equatable {
        var status: Status
        /// من السيرفر — `["mother","review"]` دون الحدّ، وإلا الأربع
        var serverSteps: [Step]
        var step: Step
        var draft: Draft
        var updatedAt: String?
        var requestId: UUID?
        var rejectReason: String?
        var ask: Ask?
        var editsLeft: Int?
        var me: Me?
        var father: Father?
        var fatherWives: [Person]
        var registered: Registered
        /// «زواج آخر» مفعّل على السيرفر (`other_marriages`، مطفأ الآن) — غائب = لا
        var otherMarriages: Bool = false

        enum CodingKeys: String, CodingKey {
            case status, steps, step, draft, updatedAt = "updated_at", requestId = "request_id", rejectReason = "reject_reason",
                 ask, editsLeft = "edits_left", me, father, fatherWives = "father_wives", registered, otherMarriages = "other_marriages"
        }

        init(status: Status, serverSteps: [Step], step: Step, draft: Draft, updatedAt: String? = nil, requestId: UUID? = nil,
             rejectReason: String? = nil, ask: Ask? = nil, editsLeft: Int? = nil, me: Me? = nil, father: Father? = nil,
             fatherWives: [Person] = [], registered: Registered = Registered()) {
            self.status = status; self.serverSteps = serverSteps; self.step = step; self.draft = draft
            self.updatedAt = updatedAt; self.requestId = requestId; self.rejectReason = rejectReason; self.ask = ask
            self.editsLeft = editsLeft; self.me = me; self.father = father; self.fatherWives = fatherWives
            self.registered = registered
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            status = (try? c.decode(Status.self, forKey: .status)) ?? .open
            let raw = (try? c.decodeIfPresent([String].self, forKey: .steps)) ?? []
            serverSteps = raw.compactMap(Step.init(rawValue:))
            step = (try? c.decodeIfPresent(Step.self, forKey: .step)) ?? .intro
            draft = (try? c.decodeIfPresent(Draft.self, forKey: .draft)) ?? Draft()
            updatedAt = try? c.decodeIfPresent(String.self, forKey: .updatedAt)
            requestId = try? c.decodeIfPresent(UUID.self, forKey: .requestId)
            rejectReason = try? c.decodeIfPresent(String.self, forKey: .rejectReason)
            ask = try? c.decodeIfPresent(Ask.self, forKey: .ask)
            editsLeft = try? c.decodeIfPresent(Int.self, forKey: .editsLeft)
            me = try? c.decodeIfPresent(Me.self, forKey: .me)
            father = try? c.decodeIfPresent(Father.self, forKey: .father)
            fatherWives = (try? c.decodeIfPresent([Person].self, forKey: .fatherWives)) ?? []
            registered = (try? c.decodeIfPresent(Registered.self, forKey: .registered)) ?? Registered()
            otherMarriages = (try? c.decodeIfPresent(Bool.self, forKey: .otherMarriages)) ?? false
        }

        var hasRegisteredHusband: Bool { registered.husband != nil }
        /// الزوج المسجّل من خارج العائلة (`registered.husband.family = false`)
        var registeredHusbandOutside: Bool { registered.husband?.family == false }
        var hasRegisteredMother: Bool { registered.mother != nil }
        /// خطوات المسار الحالي (بعد «غير متزوجة»)
        var steps: [Step] {
            DaughterFamilyRules.steps(server: serverSteps, marital: draft.marital, registeredHusband: hasRegisteredHusband)
        }
        var isShort: Bool { DaughterFamilyRules.isShort(steps) }
        /// بدأت فعلاً (خطوة محفوظة بعد البداية، أو مسودة فيها شيء)
        var started: Bool { step != .intro || !draft.isEmpty }
    }

    /// ابن/بنت تحت الرجل من `daughter_family_husband_children` — السنة فقط إن كان الميلاد ظاهراً
    nonisolated struct TreeChild: Decodable, Equatable, Identifiable {
        let id: UUID
        let gender: Gender
        let firstName: String
        let birthYear: Int?
        let deceased: Bool
        /// none · me (مسجّل لها) · other (أمّه مسجّلة غيرها)
        let mother: String

        enum CodingKeys: String, CodingKey { case id, gender, firstName = "first_name", birthYear = "birth_year", deceased, mother }

        init(id: UUID, gender: Gender, firstName: String, birthYear: Int?, deceased: Bool = false, mother: String = "none") {
            self.id = id; self.gender = gender; self.firstName = firstName; self.birthYear = birthYear
            self.deceased = deceased; self.mother = mother
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try c.decode(UUID.self, forKey: .id)
            gender = (try? c.decode(Gender.self, forKey: .gender)) ?? .male
            firstName = try c.decodeIfPresent(String.self, forKey: .firstName) ?? ""
            birthYear = try? c.decodeIfPresent(Int.self, forKey: .birthYear)
            deceased = (try? c.decodeIfPresent(Bool.self, forKey: .deceased)) ?? false
            mother = (try? c.decodeIfPresent(String.self, forKey: .mother)) ?? "none"
        }

        /// مسجّل ابناً لها — مقفل «مسجّل في الشجرة»
        var isMine: Bool { mother == "me" }
        /// أمّه مسجّلة غيرها — معطّل «أمّه مسجّلة»
        var hasOtherMother: Bool { mother == "other" }
    }

    // MARK: المعرّفات (السيرفر يطبّع، والتطبيق يرسل صغيرة دائماً)

    static func idText(_ id: UUID) -> String { id.uuidString.lowercased() }

    static func sameId(_ a: String?, _ b: UUID?) -> Bool {
        guard let a, let b, let ua = UUID(uuidString: a) else { return false }
        return ua == b
    }

    // MARK: الأسماء

    static func tidy(_ s: String) -> String { s.split(whereSeparator: \.isWhitespace).joined(separator: " ") }

    /// أول `n` كلمات («سالم أحمد يوسف») — بلا «المحمدعلي» في الآخر
    static func short(_ full: String, words n: Int = shortNameWords) -> String {
        let w = tidy(full).split(separator: " ").map(String.init).filter { $0 != SignupOriginRules.familyName }
        return w.prefix(n).joined(separator: " ")
    }

    static func first(_ full: String) -> String { short(full, words: 1) }

    /// «اياد عبدالحميد حسن موسى…» — أربع كلمات ثم «…» إن طال
    static func clipped(_ full: String, words n: Int = 4) -> String {
        let w = tidy(full).split(separator: " ")
        return w.count > n ? w.prefix(n).joined(separator: " ") + "…" : w.joined(separator: " ")
    }

    enum NameState: Equatable { case empty, incomplete, complete, tooLong }

    /// «الاسم الثلاثي» (الأم/الزوج من خارج العائلة): ٣ أجزاء بـ`NameUnits` كالسيرفر (`assert_outside_name_parts`)
    static func outsideNameState(_ s: String) -> NameState {
        let t = tidy(s)
        if t.isEmpty { return .empty }
        if t.count > nameMaxLength { return .tooLong }
        return NameUnits.count(t) >= outsideNameMinUnits ? .complete : .incomplete
    }

    static func firstNameValid(_ s: String) -> Bool {
        let t = tidy(s)
        return !t.isEmpty && t.count <= firstNameMaxLength
    }

    /// «هل هي <الاسم>، زوجة الأب في شجرة النساء؟»: ما كُتب (كلمتان فأكثر) بداية اسم إحدى زوجات الأب، بالتطبيع نفسه
    static func wifeMatch(typed: String, wives: [Person]) -> Person? {
        let t = DaughterJoinRules.words(typed).map(\.key)
        guard t.count >= 2 else { return nil }
        return wives.first { w in
            let k = DaughterJoinRules.words(w.fullName).map(\.key)
            return k.count >= t.count && Array(k.prefix(t.count)) == t
        }
    }

    // MARK: «التالي» لكل خطوة

    /// الأم: اختيار من زوجات الأب، أو «ليست في القائمة» بمصدرها وحقولها، أو مسجّلة — وسؤال المطابقة مفتوح ← لا
    static func motherReady(_ m: Mother?, registered: Bool, asking: Bool = false) -> Bool {
        if registered { return true }
        guard let m, !asking else { return false }
        switch m.source {
        case .registered: return true
        case .fatherWife: return m.womanId != nil
        case .familyNew: return m.fatherId != nil && firstNameValid(m.firstName ?? "")
        case .outside: return outsideNameState(m.name ?? "") == .complete
        }
    }

    /// الزواج: «متزوجة/غير متزوجة» أولاً، ثم الزوج (من الشجرة أو الاسم الثلاثي) — الزوج المسجّل يكفي
    static func marriageReady(_ d: Draft, registeredHusband: Bool) -> Bool {
        if registeredHusband { return true }
        guard let marital = d.marital else { return false }
        if marital == .single { return true }
        guard let m = d.marriages.first else { return false }
        switch m.source {
        case .family, .registered: return m.manId != nil
        case .outside: return outsideNameState(m.name ?? "") == .complete
        }
    }

    /// صفّ ابن جديد: الفارغ يُهمل، وغير الفارغ يحتاج الجنس والاسم الأول (≤ ٦٠) والتاريخ ليس بعد اليوم
    static func childValid(_ c: NewChild, today: String) -> Bool {
        guard firstNameValid(c.firstName), c.gender != nil else { return false }
        if let b = c.birth { return b.count == 10 && b <= today }
        return true
    }

    static func isBlank(_ c: NewChild) -> Bool { tidy(c.firstName).isEmpty }

    static func childrenReady(_ d: Draft, today: String) -> Bool {
        d.marriages.allSatisfy { m in
            let rows = m.childrenNew.filter { !isBlank($0) }
            return rows.count <= maxNewChildren && m.childrenExisting.count <= maxExistingChildren
                && rows.allSatisfy { childValid($0, today: today) }
        }
    }

    static func canNext(_ step: Step, draft: Draft, registeredMother: Bool, registeredHusband: Bool,
                        motherAsking: Bool, today: String) -> Bool {
        switch step {
        case .intro, .review: return true
        case .mother: return motherReady(draft.mother, registered: registeredMother, asking: motherAsking)
        case .marriage: return marriageReady(draft, registeredHusband: registeredHusband)
        case .children: return childrenReady(draft, today: today)
        }
    }

    /// قبل الحفظ: الأسماء مرتّبة، والصفوف الفارغة محذوفة، والمعرّفات صغيرة، و«غير متزوجة» بلا زواج (إلا المسجّل)
    static func cleaned(_ d: Draft) -> Draft {
        var out = d
        if var m = out.mother {
            m.name = m.name.map { tidy($0) }
            m.firstName = m.firstName.map { tidy($0) }
            m.womanId = m.womanId?.lowercased()
            m.fatherId = m.fatherId?.lowercased()
            out.mother = m
        }
        if out.marital == .single { out.marriages.removeAll { $0.source != .registered } }
        out.marriages = out.marriages.map { m in
            var m = m
            m.name = m.name.map { tidy($0) }
            m.manId = m.manId?.lowercased()
            m.childrenNew = m.childrenNew.filter { !isBlank($0) }.map { c in var c = c; c.firstName = tidy(c.firstName); return c }
            m.childrenExisting = m.childrenExisting.map { $0.lowercased() }
            if m.childrenNone { m.childrenExisting = []; m.childrenNew = [] }
            return m
        }
        return out
    }

    /// الزوج المسجّل في الشجرة: «متزوجة» تلقائياً وزواجه الأول `registered` (لا بند له — أبناؤه تُختار تحته)
    static func withRegisteredHusband(_ d: Draft, _ husband: Person?) -> Draft {
        guard let h = husband else { return d }
        var out = d
        out.marital = .married
        if out.marriages.first?.source != .registered || !sameId(out.marriages.first?.manId, h.id) {
            var m = Marriage(key: "m1", source: .registered)
            m.manId = idText(h.id)
            m.name = h.fullName
            if let old = out.marriages.first, sameId(old.manId, h.id) {
                m.childrenExisting = old.childrenExisting
                m.childrenNew = old.childrenNew
                m.childrenNone = old.childrenNone
            }
            out.marriages = [m]
        }
        return out
    }

    /// مفتاح ابن جديد فريد في زواجه (c1…c99)
    static func nextChildKey(_ m: Marriage) -> String {
        let used = Set(m.childrenNew.map(\.key))
        var i = 1
        while used.contains("c\(i)") { i += 1 }
        return "c\(i)"
    }

    /// الزواج الأول (m1) — يُنشأ عند «متزوجة» أو تبديل المصدر، ويبقى ما كُتب في المصدر نفسه
    static func firstMarriage(_ d: Draft, source: MarriageSource) -> Marriage {
        if var m = d.marriages.first {
            if m.source != source {
                m.source = source
                m.manId = nil
                m.name = nil
                m.childrenExisting = []
            }
            return m
        }
        return Marriage(key: "m1", source: source)
    }

    // MARK: المراجعة (٠٦)

    struct ReviewLine: Equatable {
        let value: String
        let sub: String
        /// «مربوط ✓» أخضر قبل السطر الفرعي
        var linked: Bool = false
    }

    struct ReviewRow: Equatable {
        let label: String
        let lines: [ReviewLine]
        /// «تعديل» يرجع لهذه الخطوة (nil = الأب، بلا تعديل)
        let edit: Step?
    }

    static func gText(_ g: Gender?) -> String { g == .female ? Ar.female : Ar.male }

    static func year(_ birth: String?) -> String? {
        guard let b = birth, b.count >= 4 else { return nil }
        return String(b.prefix(4))
    }

    /// تاريخ الميلاد كاملاً «1/5/2022» (يوم/شهر/سنة — المالك ٢٠٢٦-١٢-٠٢ «وين تاريخ الميلاد؟» الخيار ١)؛ تاريخ ناقص = السنة
    static func birthText(_ birth: String?) -> String? {
        guard let b = birth else { return nil }
        let p = b.prefix(10).split(separator: "-").map(String.init)
        guard p.count == 3, p[0].count == 4, let m = Int(p[1]), let d = Int(p[2]) else { return year(birth) }
        return "\(d)/\(m)/\(p[0])"
    }

    /// الزوج كما يُعرض: من الشجرة (اسم المحفوظ/المسجّل) أو المكتوب
    static func husbandName(_ m: Marriage, registered: Person?, picked: String?) -> String {
        if m.source == .registered { return registered?.fullName ?? picked ?? "" }
        if m.source == .family { return picked ?? m.name ?? "" }
        return m.name ?? ""
    }

    /// «من العائلة · على قيد الحياة · ظاهر»
    static func husbandSub(_ m: Marriage) -> String {
        if m.source == .registered { return Ar.registeredHusband }
        return [m.source == .outside ? Ar.subOutside : Ar.subFamily,
                m.deceased ? Ar.deceasedMale : Ar.alive,
                m.visible ? Ar.shown : Ar.hidden].joined(separator: " · ")
    }

    static func motherLine(_ m: Mother?, registered: Person?, wives: [Person], familyFatherName: String?) -> ReviewLine? {
        if let registered { return ReviewLine(value: registered.fullName, sub: Ar.registeredMother) }
        guard let m else { return nil }
        switch m.source {
        case .registered: return nil
        case .fatherWife:
            let w = wives.first { sameId(m.womanId, $0.id) }
            return ReviewLine(value: w?.fullName ?? m.name ?? "", sub: Ar.fatherWifeInTree)
        case .familyNew:
            let f = familyFatherName.map { Ar.daughterOf(short($0)) }
            return ReviewLine(value: tidy(m.firstName ?? ""), sub: ([Ar.subFamily] + (f.map { [$0] } ?? [])).joined(separator: " · "))
        case .outside:
            return ReviewLine(value: tidy(m.name ?? ""),
                              sub: ([Ar.subOutside] + (m.deceased == true ? [Ar.deceasedFemale] : [])).joined(separator: " · "))
        }
    }

    /// صفوف المراجعة: الأب · الأم · الزوج (أو «غير متزوجة») · الأبناء
    static func reviewRows(_ s: State, husbandPicked: String?, children: [TreeChild], motherFatherName: String?) -> [ReviewRow] {
        let d = s.draft
        var rows: [ReviewRow] = []
        if let f = s.father {
            rows.append(ReviewRow(label: Ar.father, lines: [ReviewLine(value: clipped(f.fullName), sub: Ar.fromSignup, linked: true)],
                                  edit: nil))
        }
        if let line = motherLine(d.mother, registered: s.registered.mother, wives: s.fatherWives, familyFatherName: motherFatherName) {
            rows.append(ReviewRow(label: Ar.mother, lines: [line], edit: s.hasRegisteredMother ? nil : .mother))
        }
        let steps = s.steps
        guard steps.contains(.marriage) else { return rows }
        if !s.hasRegisteredHusband && d.marital == .single {
            rows.append(ReviewRow(label: Ar.marriage, lines: [ReviewLine(value: Ar.single, sub: "")], edit: .marriage))
            return rows
        }
        let m: Marriage? = d.marriages.first
            ?? (s.registered.husband.map { h in var r = Marriage(key: "m1", source: .registered); r.manId = idText(h.id); return r })
        guard let m else { return rows }
        let name = husbandName(m, registered: s.registered.husband, picked: husbandPicked)
        rows.append(ReviewRow(label: Ar.husband, lines: [ReviewLine(value: name, sub: husbandSub(m))],
                              edit: s.hasRegisteredHusband ? nil : .marriage))
        guard steps.contains(.children) else { return rows }
        let under = first(name)
        let outside = m.source == .outside || (m.source == .registered && s.registeredHusbandOutside)
        var lines: [ReviewLine] = []
        if let tree = treePicks(m, children: children) {
            lines.append(ReviewLine(value: tree, sub: outside ? Ar.fromTreeUnderMe : Ar.fromTreeUnder(under)))
        }
        for c in m.childrenNew where !isBlank(c) {
            let value = ([tidy(c.firstName), gText(c.gender)] + (birthText(c.birth).map { [$0] } ?? [])).joined(separator: " · ")
            lines.append(ReviewLine(value: value, sub: outside ? Ar.newUnderMe : Ar.newUnder(under)))
        }
        if lines.isEmpty { lines.append(ReviewLine(value: Ar.noChildren, sub: "")) }
        rows.append(ReviewRow(label: Ar.children, lines: lines, edit: .children))
        return rows
    }

    /// أبناؤه المختارون من الشجرة: أسماؤهم إن وصلت (`daughter_family_husband_children`)، وإلا عددهم — لا «لا يوجد أبناء» وهي اختارت
    static func treePicks(_ m: Marriage, children: [TreeChild]) -> String? {
        guard !m.childrenNone, !m.childrenExisting.isEmpty else { return nil }
        let known = children.filter { c in m.childrenExisting.contains { sameId($0, c.id) } }.map(\.firstName)
        if known.count == m.childrenExisting.count { return known.joined(separator: " · ") }
        return Ar.fromTreeCount(m.childrenExisting.count)
    }

    // MARK: البطاقتان (j16، ٠٨، ٠٨ب) وما بعد الإرسال (س٥، س٦)

    enum Card: Equatable {
        /// مسودة: التقدّم وأين توقّفت
        case draft(Progress)
        /// أُرسلت — «قيد المراجعة» + «تعديل البيانات»
        case pending
        /// طلبت الإدارة مراجعة خطوات
        case infoRequested(steps: [String], note: String?)
        /// لم تُعتمد — السبب والمسودة
        case rejected(reason: String?)
    }

    /// nil = لا بطاقة (لا صفّ، أو قُرّر — يعود قسم «الأسرة» العادي)
    static func card(_ s: State?) -> Card? {
        guard let s else { return nil }
        switch s.status {
        case .done: return nil
        case .submitted: return .pending
        case .infoRequested: return .infoRequested(steps: s.ask?.fields.compactMap { askStepTitle($0) } ?? [], note: s.ask?.note)
        case .rejected: return .rejected(reason: s.rejectReason)
        case .open: return .draft(progress(saved: s.step, steps: s.steps))
        }
    }

    /// بطاقة الرئيسية: قبل الإرسال (والرفض وطلب المراجعة) وما لم تُخفَ بـ«لاحقاً» حتى الفتح التالي، وما دامت «عائلتي» ظاهرة لفئتها
    static func showsHomeCard(_ s: State?, hiddenThisLaunch: Bool, sees: Bool) -> Bool {
        guard sees, !hiddenThisLaunch, let c = card(s) else { return false }
        if case .pending = c { return homeCardWhilePending }
        return true
    }

    /// بطاقة الملف مكان «الأسرة»: حتى القرار
    static func showsProfileCard(_ s: State?, sees: Bool) -> Bool { sees && card(s) != nil }

    /// «طلب معلومات» على الخطوات (`mother` · `marriage` · `children`)
    static func askStepTitle(_ field: String) -> String? {
        switch field {
        case "mother": return Ar.stepMother
        case "marriage": return Ar.stepMarriage
        case "children": return Ar.stepChildren
        default: return nil
        }
    }

    /// أول خطوة طلبت الإدارة مراجعتها (يفتح الاستكمال عليها)، وإلا المراجعة
    static func askEntry(_ s: State) -> Step {
        let asked = (s.ask?.fields ?? []).compactMap(Step.init(rawValue:)).filter { s.steps.contains($0) }
        return asked.first ?? .review
    }

    static func stepTitle(_ s: Step) -> String {
        switch s {
        case .intro: return Ar.stepMother
        case .mother: return Ar.stepMother
        case .marriage: return Ar.stepMarriage
        case .children: return Ar.stepChildren
        case .review: return Ar.stepReview
        }
    }

    /// عنوان الصفّ في بطاقة الملف — «المراجعة والإرسال» للأخيرة
    static func cardRowTitle(_ s: Step) -> String { s == .review ? Ar.reviewAndSend : stepTitle(s) }

    /// «توقّفتِ عند «الأبناء»» · دون الحدّ «خطوتان فقط» · قبل أي تقدّم «أربع خطوات قصيرة»
    static func stoppedLine(_ s: State) -> String {
        if s.isShort { return Ar.twoStepsOnly }
        guard s.started else { return Ar.fourShortSteps }
        return Ar.stoppedAt(stepTitle(progress(saved: s.step, steps: s.steps).at))
    }

    /// «<n> من <m>»
    static func countText(_ p: Progress) -> String { "\(p.done) \(Ar.of) \(p.total)" }

    /// سطر الخطوة في بطاقة الملف: الاسم المختصر إن اكتملت، وإلا «لم تكتمل»
    static func cardRowSub(_ step: Step, state s: State, done: Bool, husbandPicked: String?, children: [TreeChild]) -> String {
        guard done else { return Ar.notDone }
        let d = s.draft
        switch step {
        case .intro, .review: return Ar.notDone
        case .mother:
            if let r = s.registered.mother { return short(r.fullName) }
            guard let m = d.mother else { return Ar.notDone }
            switch m.source {
            case .fatherWife: return s.fatherWives.first { sameId(m.womanId, $0.id) }.map { short($0.fullName) } ?? Ar.notDone
            case .familyNew: return tidy(m.firstName ?? "")
            case .outside: return short(m.name ?? "")
            case .registered: return Ar.notDone
            }
        case .marriage:
            if let h = s.registered.husband { return short(h.fullName) }
            if d.marital == .single { return Ar.single }
            guard let m = d.marriages.first else { return Ar.notDone }
            return short(husbandName(m, registered: nil, picked: husbandPicked))
        case .children:
            guard let m = d.marriages.first else { return Ar.noChildren }
            if m.childrenNone { return Ar.noChildren }
            let names = (treePicks(m, children: children).map { [$0] } ?? [])
                + m.childrenNew.filter { !isBlank($0) }.map { tidy($0.firstName) }
            return names.isEmpty ? Ar.noChildren : names.joined(separator: " · ")
        }
    }

    // MARK: رسائل السيرفر (hint ← نص)

    /// نصّ السيرفر العربي الرسمي إن وصل (كل رموز `private.daughter_family_fail` بنصّ)، وإلا نصّ الرمز، وآخر شيء «تعذّر الإرسال»
    static func message(hint: String?, serverMessage: String?) -> String {
        if let server = arabicText(serverMessage) { return server }
        switch hint ?? "" {
        case "name_needs_three_parts": return Ar.nameNeedsThree
        case "daughter_family_edit_limit": return Ar.editLimit
        case "resubmit_limit": return Ar.resubmitLimit
        case "child_has_mother": return Ar.childHasMother
        case "not_father_wife": return Ar.notFatherWife
        case "not_family_man": return Ar.notFamilyMan
        case "already_pending": return Ar.alreadyPending
        case "name_required", "name_too_long": return Ar.nameRequired
        case "bad_birth": return Ar.badBirth
        case "not_allowed", "not_needed": return Ar.notAllowed
        default: return Ar.sendFailed
        }
    }

    /// نصّ يُعرض كما هو: فيه حرف عربي (رسائل `raise exception` العربية) — لا نصوص Postgres الإنجليزية ولا الرموز
    static func arabicText(_ s: String?) -> String? {
        guard let t = s?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty,
              t.unicodeScalars.contains(where: { (0x0621...0x064A).contains($0.value) }) else { return nil }
        return t
    }

    // MARK: النصوص (§٥-٣ ج–ط حرفياً من العيّنة؛ «مقترح» معلَّم)

    enum Ar {
        // الرأس
        static let shellSubtitle = "استكمال التسجيل"
        // البداية (j10)
        static let introTitle = "تم قبول طلبك"
        static let introSub = "بقيت بيانات الأسرة لتظهر في الشجرة — أربع خطوات قصيرة."
        /// مقترح (المسار القصير — بلا ذكر للعمر)
        static let introSubShort = "بقيت بيانات الأسرة لتظهر في الشجرة — خطوتان قصيرتان."
        static let fatherLinkedPrefix = "الأب: "
        static let linkedSuffix = " — مربوط"
        static let introMother = "الأم"
        static let introMotherSub = "من زوجات الأب في الشجرة"
        static let introMarriage = "الزواج"
        static let introMarriageSub = "متزوجة أو غير متزوجة"
        static let introChildren = "الأبناء"
        static let introChildrenSub = "من الشجرة، أو إضافة جديد"
        static let introReview = "المراجعة والإرسال"
        static let introReviewSub = "لا يصل شيء للإدارة قبلها"
        static let draftNote = "تُحفظ الإجابات كمسودة، ويمكن الإكمال لاحقاً."
        static let start = "ابدأ"
        static let later = "أكمل لاحقاً"
        // مشترك
        static let savedDraft = "محفوظ كمسودة"
        /// مقترح
        static let saveFailed = "لم تُحفظ المسودة — تحقّقي من الاتصال"
        static let stepMother = "الأم"
        static let stepMarriage = "الزواج"
        static let stepChildren = "الأبناء"
        static let stepReview = "المراجعة"
        static let back = "رجوع"
        static let next = "التالي"
        // الأم (٠٣أ–د)
        static let motherTitle = "من هي الأم؟"
        static let wivesOf = "زوجات الأب في شجرة النساء: "
        static let wifeOutside = "زوجة الأب · من خارج العائلة"
        static let wifeFamily = "زوجة الأب · من العائلة"
        static let notInList = "ليست في القائمة"
        static let typeMother = "كتابة اسم الأم"
        static let mother = "الأم"
        static let fromFamily = "من العائلة"
        static let fromOutside = "من خارج العائلة"
        static let threeName = "الاسم الثلاثي"
        static let nameIncomplete = "ناقص — نحتاج: الاسم، اسم الأب، العائلة"
        static let nameComplete = "الاسم الثلاثي كامل"
        static let deceasedFemale = "متوفاة"
        static let herFatherFromTree = "أبوها من شجرة العائلة"
        static let fromFamilyTree = "من شجرة العائلة"
        static let change = "تغيير"
        static let motherFirstName = "اسم الأم الأول"
        static let adminSearchesDaughters = "تبحث الإدارة عنها بين بنات أبيها."
        static let isSheWife = "هل هي "
        static let isSheWifeTail = "، زوجة الأب في شجرة النساء؟"
        static let yesItsHer = "نعم، هي"
        static let noSomeoneElse = "لا، شخص آخر"
        /// مقترح
        static let searchHerFather = "ابحثي عن أبيها في الشجرة"
        /// مقترح (الإضافة ٢)
        static let registeredMother = "مسجّلة في الشجرة"
        // الزواج (٠٤)
        static let married = "متزوجة"
        static let single = "غير متزوجة"
        static let husband = "الزوج"
        static let hisStatus = "حالته"
        static let alive = "على قيد الحياة"
        static let deceasedMale = "متوفى"
        static let showHusband = "إظهار الزوج"
        static let visibleFamily = "ظاهر لأفراد العائلة"
        static let visibleFamilySub = "يظهر اسمه زوجاً لكِ في الشجرة."
        static let hiddenOption = "مخفي"
        static let hiddenOptionSub = "لا يظهر إلا لكِ وللإدارة."
        static let addOtherMarriage = "إضافة زواج آخر"
        static let otherMarriage = "زواج آخر"
        /// مقترح
        static let searchHusband = "ابحثي عن اسم الزوج في الشجرة"
        /// مقترح
        static let delete = "حذف"
        /// مقترح (الإضافة ٢)
        static let registeredHusband = "مسجّل في الشجرة"
        // الأبناء (٠٥)
        static let yourChildren = "الأبناء"   // المالك ٢٠٢٦-١٢-٠٢ (كان «أبناؤكما»)
        static let children = "الأبناء"
        static let underPrefix = "تحت "
        static let underTail = " في الشجرة"   // المالك ٢٠٢٦-١٢-٠٢ «شيل حددي ابناءك منه»
        static let noChildrenFromHim = "لا يوجد"   // المالك ٢٠٢٦-١٢-٠٢ (كان «لا يوجد أبناء منه»)
        /// فشل تحميل أبناء الزوج من الشجرة — لا صمت (مراجعة المنتقد ٢٠٢٦-١٢-٠٢، كالأندرويد): سطر و«إعادة المحاولة»
        static let kidsLoadFailed = "تعذّر تحميل أبنائه — تحقّقي من الاتصال"
        static let retry = "إعادة المحاولة"
        static let notInTreeKids = "ابن أو بنت غير موجود في الشجرة"
        static let firstName = "الاسم الأول"
        static let male = "ذكر"
        static let female = "أنثى"
        static let noDate = "بدون تاريخ"
        /// عنوان اختيار الميلاد وقارئ الشاشة (الخانة نفسها بلا عنوان — المالك ٢٠٢٦-١٢-٠٢)
        static let birthDate = "تاريخ الميلاد"
        static let addChild = "إضافة ابن أو بنت"
        static func addSonHint(_ first: String) -> String { "«إضافة ابن» تحت \(first): الابن في شجرة العائلة، والبنت في شجرة النساء." }
        static let skipNone = "تخطّي — لا يوجد أبناء"
        static func fromOutsideHusband(_ name: String) -> String { "من \(name) — يُضافون تحتك في شجرة النساء." }
        static let visibleInWomenTree = "الظهور في شجرة النساء"
        /// مقترح
        static let hasMother = "أمّه مسجّلة"
        // المراجعة والإرسال (٠٦، ٠٧)
        static let reviewTitle = "مراجعة البيانات"
        static let father = "الأب"
        static let linked = "مربوط ✓"
        static let fromSignup = "من التسجيل"
        static let fatherWifeInTree = "زوجة الأب في الشجرة"
        static let subFamily = "من العائلة"
        static let subOutside = "من خارج العائلة"
        static let shown = "ظاهر"
        static let hidden = "مخفي"
        static let marriage = "الزواج"
        static func fromTreeUnder(_ first: String) -> String { "من الشجرة تحت \(first)" }
        static func newUnder(_ first: String) -> String { "جديد — «إضافة ابن» تحت \(first)" }
        /// مقترح (زوج من خارج العائلة)
        static let newUnderMe = "جديد — تحتك في شجرة النساء"
        /// مقترح (زوج مسجّل من خارج العائلة)
        static let fromTreeUnderMe = "من الشجرة — تحتك في شجرة النساء"
        /// مقترح — قبل وصول أسمائهم
        static func fromTreeCount(_ n: Int) -> String { "\(n) من الشجرة" }
        /// مقترح — الإرسال بلا بنود (كله مسجّل في الشجرة)
        static let familyComplete = "اكتملت بيانات الأسرة"
        /// مقترح
        static let noChildren = "لا يوجد أبناء"
        /// مقترح
        static func daughterOf(_ n: String) -> String { "بنت \(n)" }
        static let edit = "تعديل"
        static let sendToAdmin = "إرسال للإدارة"
        static let sentTitle = "وصل طلبك"
        static let underReview = "قيد المراجعة"
        static let sentSub = "وصلت بيانات الأسرة إلى الإدارة."
        static let whatNext = "ما الذي يحدث بعد ذلك؟"
        static let next1 = "تقرّر الإدارة في كل اسم وحده."
        static let next2 = "الزوج بجانبك في شجرة النساء، والأبناء تحت أبيهم: الأبناء في شجرة العائلة، والبنات في شجرة النساء."
        static let next3 = "يصلك إشعار، وتظهر الأسرة في «الملف الشخصي ← عائلتي»."
        /// السطر الثالث مقسوماً: المسار بالذهبي العريض (العيّنة ٠٧)
        static let next3Lead = "يصلك إشعار، وتظهر الأسرة في "
        static let next3Path = "«الملف الشخصي ← عائلتي»"
        static let editData = "تعديل البيانات"
        static let goToApp = "الانتقال إلى التطبيق"
        static let editWhilePending = "«تعديل البيانات» متاح ما دام الطلب قيد المراجعة."
        // البطاقتان (j16، ٠٨، ٠٨ب)
        static let homeTitle = "أكمل بيانات أسرتك"
        static func stoppedAt(_ step: String) -> String { "توقّفتِ عند «\(step)»" }
        static let savedDraftShort = "مسودة محفوظة"
        static let of = "من"
        static let laterShort = "لاحقاً"
        static let completeNow = "أكمل الآن"
        static let family = "الأسرة"
        static let completeYourData = "أكمل بياناتك"
        static let twoStepsOnly = "خطوتان فقط"
        /// مقترح (قبل أي تقدّم)
        static let fourShortSteps = "أربع خطوات قصيرة"
        static let draftChip = "مسودة"
        static let notDone = "لم تكتمل"
        static let reviewAndSend = "المراجعة والإرسال"
        static func continueFrom(_ step: String) -> String { "أكمل من «\(step)»" }
        static let draftInAccount = "مسودة محفوظة في حسابك — لا تصل للإدارة قبل الإرسال."
        static func askedReview(_ steps: [String]) -> String { "طلبت الإدارة مراجعة: " + steps.joined(separator: "، ") }
        static let rejectedLine = "لم تُعتمد البيانات — يُرجى مراجعتها وإرسالها من جديد"
        /// مقترح — سطر الرئيسية الضيّق
        static let rejectedShort = "لم تُعتمد البيانات"
        /// مقترح — سطر الرئيسية الضيّق
        static let askedShort = "طلبت الإدارة مراجعة البيانات"
        /// مقترح
        static let reasonPrefix = "السبب: "
        // أخطاء (الحدود ونصوص السيرفر)
        static let nameNeedsThree = "اكتب الاسم الثلاثي — الاسم واسم الأب والعائلة."
        static let editLimit = "تم بلوغ الحد الأقصى لتعديل الطلب — يُرجى انتظار مراجعة الإدارة."
        static let resubmitLimit = "تم بلوغ الحد الأقصى للمحاولات — يُرجى التواصل مع الإدارة."
        static let childHasMother = "أمّه مسجّلة في الشجرة."
        /// مقترح
        static let notFatherWife = "الأم المختارة ليست من زوجات الأب في الشجرة."
        /// مقترح
        static let notFamilyMan = "الاسم المختار ليس من رجال شجرة العائلة."
        /// مقترح
        static let alreadyPending = "لديك طلب قيد المراجعة."
        /// مقترح
        static let nameRequired = "يُرجى كتابة الاسم كاملاً."
        /// مقترح
        static let badBirth = "تاريخ الميلاد غير صحيح."
        /// مقترح
        static let notAllowed = "هذه الخدمة غير متاحة لحسابك."
        static let sendFailed = "تعذّر الإرسال. يُرجى المحاولة مرة أخرى."

        static var all: [String] {
            [shellSubtitle, introTitle, introSub, introSubShort, fatherLinkedPrefix, linkedSuffix, introMother, introMotherSub,
             introMarriage, introMarriageSub, introChildren, introChildrenSub, introReview, introReviewSub, draftNote, start, later,
             savedDraft, saveFailed, stepMother, stepMarriage, stepChildren, stepReview, back, next, motherTitle, wivesOf,
             wifeOutside, wifeFamily, notInList, typeMother, mother, fromFamily, fromOutside, threeName, nameIncomplete,
             nameComplete, deceasedFemale, herFatherFromTree, fromFamilyTree, change, motherFirstName, adminSearchesDaughters,
             isSheWife, isSheWifeTail, yesItsHer, noSomeoneElse, searchHerFather, registeredMother, married, single, husband,
             hisStatus, alive, deceasedMale, showHusband, visibleFamily, visibleFamilySub, hiddenOption, hiddenOptionSub,
             addOtherMarriage, otherMarriage, searchHusband, delete, registeredHusband, yourChildren, children, underPrefix,
             underTail, noChildrenFromHim, notInTreeKids, firstName, male, female, noDate, addChild, addSonHint("سالم"), skipNone,
             fromOutsideHusband("فلان"), visibleInWomenTree, hasMother, reviewTitle, father, linked, fromSignup, fatherWifeInTree,
             subFamily, subOutside, shown, hidden, marriage, fromTreeUnder("سالم"), newUnder("سالم"), newUnderMe, noChildren,
             daughterOf("فلان"), fromTreeUnderMe, fromTreeCount(2), familyComplete, edit, sendToAdmin, sentTitle, underReview, sentSub, whatNext, next1, next2, next3, next3Lead, next3Path, editData,
             goToApp, editWhilePending, homeTitle, stoppedAt("الأبناء"), savedDraftShort, of, laterShort, completeNow, family,
             completeYourData, twoStepsOnly, fourShortSteps, draftChip, notDone, reviewAndSend, continueFrom("الأبناء"),
             draftInAccount, askedReview(["الأم"]), rejectedLine, rejectedShort, askedShort, reasonPrefix, nameNeedsThree, editLimit, resubmitLimit,
             childHasMother, notFatherWife, notFamilyMan, alreadyPending, nameRequired, badBirth, notAllowed, sendFailed]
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
