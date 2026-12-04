import Foundation

// MARK: - مربّع «بيانات الأسرة — استكمال التسجيل» في «الوارد» (مواصفة daughter-onboarding النسخة ٣، §١-٤ د، §٤، §٥-٣ ك، العيّنة ٠٩)
//
// طلب واحد (`lineage_request` بحمولة `kind = daughter_family`) وقرار لكل اسم: الأم · الزوج · (زواج آخر) · أبناؤهما من الشجرة ·
// كل ابن جديد. «تنفيذ القرارات» = `decide_daughter_family` في معاملة واحدة، ولا يتفعّل حتى يُقرَّر كل اسم (س٢). بند أبناء زواجٍ
// مرفوض يُرفض معه («يتبع قرار الزوج»)، وبند فشل فحصه المسبق (`daughter_family_for_admin`) لا يُقبل وسببه على صفّه.
// الفحص بلا محاكي: `tests/daughter-onboarding/DA1/main.swift`.

enum DaughterFamilyAdminRules {

    /// س٢: «تنفيذ القرارات» لا يتفعّل حتى يُقرَّر كل اسم (سطر واحد إن تغيّر قرار المالك)
    static let executeNeedsAllDecided = true
    /// ملاحظة «طلب معلومات» (كـ`ask_join_completion`)
    static let noteMax = 200
    /// حقول «طلب معلومات» لهذا الطلب (§١-٤ د)
    static let askFields = ["mother", "marriage", "children"]

    nonisolated enum Decision: String, Codable, Equatable { case approve, reject }

    nonisolated enum ItemType: String, Equatable {
        case mother, husband, otherMarriage = "other_marriage", childrenExisting = "children_existing", childNew = "child_new"
    }

    // MARK: ردّ `daughter_family_for_admin(p_request_id)` — ما يقرؤه المربّع (حقول غائبة = تُتجاهل)

    nonisolated struct Item: Decodable, Equatable, Identifiable {
        let key: String
        let type: ItemType
        /// father_wife · family_new · outside · registered · family (الأبناء بلا مصدر — `manId` يقرّر)
        var source: String? = nil
        /// اسم العرض: `first_name` أولاً (الابن الجديد والأم من العائلة)، وإلا `name`
        var name: String? = nil
        var names: [String] = []
        var gender: String? = nil
        var birth: String? = nil
        /// حالته كما اختارتها (`deceased`)، وإن غاب فقيمة `reported_deceased`
        var deceased: Bool = false
        var visible: Bool = true
        /// الرجل (الزوج) — غيابه في بنود الأبناء = زوج من خارج العائلة (تحتها في شجرة النساء)
        var manId: String? = nil
        /// الزوج (اسم العرض الحالي) — للأبناء وتحت من يُضافون
        var manName: String? = nil
        /// أبو الأم «من العائلة» — «بنت <أبيها>» (`current_name`، وإلا `father_name`)
        var motherFatherName: String? = nil
        /// الفحص المسبق: ok · depends_failed · own_request · <hint>
        var precheck: String? = nil
        /// نصّ السيرفر لسبب الفشل (يُقدَّم على نصّ التطبيق)
        var precheckMessage: String? = nil
        /// «الحالة تختلف عن الشجرة» (س٤): السيرفر يرسل `reported_deceased` فقط حين يخالف اختيارها الشجرة
        var reportedDeceased: Bool = false
        var id: String { key }

        enum CodingKeys: String, CodingKey {
            case key, type, source, name, names, firstName = "first_name", gender, birth, deceased, visible, manId = "man_id",
                 manName = "man_name", fatherName = "father_name", currentName = "current_name", precheck,
                 precheckMessage = "precheck_message", reportedDeceased = "reported_deceased"
        }

        init(key: String, type: ItemType, source: String? = nil, name: String? = nil, names: [String] = [],
             gender: String? = nil, birth: String? = nil, deceased: Bool = false, visible: Bool = true, manId: String? = nil,
             manName: String? = nil, motherFatherName: String? = nil, precheck: String? = nil,
             precheckMessage: String? = nil, reportedDeceased: Bool = false) {
            self.key = key; self.type = type; self.source = source; self.name = name; self.names = names
            self.gender = gender; self.birth = birth; self.deceased = deceased; self.visible = visible; self.manId = manId
            self.manName = manName; self.motherFatherName = motherFatherName; self.precheck = precheck
            self.precheckMessage = precheckMessage; self.reportedDeceased = reportedDeceased
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            func text(_ k: CodingKeys) -> String? {
                guard let v = (try? c.decodeIfPresent(String.self, forKey: k)) ?? nil else { return nil }
                let t = v.trimmingCharacters(in: .whitespacesAndNewlines)
                return t.isEmpty ? nil : t
            }
            key = try c.decode(String.self, forKey: .key)
            type = ItemType(rawValue: text(.type) ?? "") ?? .childNew
            source = text(.source)
            name = text(.firstName) ?? text(.name)
            names = (try? c.decodeIfPresent([String].self, forKey: .names)) ?? []
            gender = text(.gender)
            birth = text(.birth)
            let reported = (try? c.decodeIfPresent(Bool.self, forKey: .reportedDeceased)) ?? nil
            reportedDeceased = reported != nil
            deceased = ((try? c.decodeIfPresent(Bool.self, forKey: .deceased)) ?? nil) ?? reported ?? false
            visible = (try? c.decodeIfPresent(Bool.self, forKey: .visible)) ?? true
            manId = text(.manId)
            manName = text(.manName)
            motherFatherName = text(.currentName) ?? text(.fatherName)
            precheck = text(.precheck)
            precheckMessage = text(.precheckMessage)
        }
    }

    nonisolated struct Member: Decodable, Equatable {
        var id: UUID? = nil
        var fullName: String = ""
        var birthYear: Int? = nil
        /// العمر للإدارة فقط
        var age: Int? = nil
        /// «اياد عبدالحميد» — من `father.full_name` في الردّ (أول كلمتين)
        var fatherShort: String? = nil
        enum CodingKeys: String, CodingKey {
            case id, fullName = "full_name", birthDate = "birth_date", birthYear = "birth_year", age, fatherShort = "father_short"
        }
        init(id: UUID? = nil, fullName: String, birthYear: Int? = nil, age: Int? = nil, fatherShort: String? = nil) {
            self.id = id; self.fullName = fullName; self.birthYear = birthYear; self.age = age; self.fatherShort = fatherShort
        }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try? c.decodeIfPresent(UUID.self, forKey: .id)
            fullName = (try? c.decodeIfPresent(String.self, forKey: .fullName)) ?? ""
            // السنة من `birth_date` («1998-03-12») — المخفي يصل null فلا سنة ولا عمر
            let date = (try? c.decodeIfPresent(String.self, forKey: .birthDate)) ?? nil
            birthYear = date.flatMap { $0.count >= 4 ? Int($0.prefix(4)) : nil }
                ?? ((try? c.decodeIfPresent(Int.self, forKey: .birthYear)) ?? nil)
            age = try? c.decodeIfPresent(Int.self, forKey: .age)
            fatherShort = try? c.decodeIfPresent(String.self, forKey: .fatherShort)
        }
    }

    nonisolated struct Payload: Decodable, Equatable {
        var member: Member
        var marital: String? = nil
        var edits: Int = 0
        var ask: DaughterFamilyRules.Ask? = nil
        var treeChanged: Bool = false
        var items: [Item] = []
        enum CodingKeys: String, CodingKey { case member, father, marital, edits, ask, treeChanged = "tree_changed", items }
        private struct Father: Decodable { let fullName: String?; enum CodingKeys: String, CodingKey { case fullName = "full_name" } }
        init(member: Member, marital: String? = nil, edits: Int = 0, ask: DaughterFamilyRules.Ask? = nil,
             treeChanged: Bool = false, items: [Item]) {
            self.member = member; self.marital = marital; self.edits = edits; self.ask = ask
            self.treeChanged = treeChanged; self.items = items
        }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            member = (try? c.decode(Member.self, forKey: .member)) ?? Member(fullName: "")
            if member.fatherShort == nil,
               let f = ((try? c.decodeIfPresent(Father.self, forKey: .father)) ?? nil)?.fullName {
                let w = f.split(whereSeparator: \.isWhitespace).prefix(2).joined(separator: " ")
                member.fatherShort = w.isEmpty ? nil : w
            }
            marital = try? c.decodeIfPresent(String.self, forKey: .marital)
            edits = (try? c.decodeIfPresent(Int.self, forKey: .edits)) ?? 0
            ask = try? c.decodeIfPresent(DaughterFamilyRules.Ask.self, forKey: .ask)
            treeChanged = (try? c.decodeIfPresent(Bool.self, forKey: .treeChanged)) ?? false
            items = (try? c.decodeIfPresent([Item].self, forKey: .items)) ?? []
        }
    }

    // MARK: معاملات النداءات (الحقول الاختيارية تُرسل null — لا تُحذف فتفشل مطابقة الدالة)

    /// `p_note` يُرسل دائماً (null إن فرغ) — الحقول الاختيارية لا تُحذف من النداء
    nonisolated struct DecideParams: Encodable {
        let p_request_id: String
        let p_decisions: [String: String]
        let p_edits: Int
        let p_note: String?
        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: Keys.self)
            try c.encode(p_request_id, forKey: .p_request_id)
            try c.encode(p_decisions, forKey: .p_decisions)
            try c.encode(p_edits, forKey: .p_edits)
            if let p_note { try c.encode(p_note, forKey: .p_note) } else { try c.encodeNil(forKey: .p_note) }
        }
        enum Keys: String, CodingKey { case p_request_id, p_decisions, p_edits, p_note }
    }
    /// `reject_daughter_family(p_request_id, p_reason)` لا نسخة لها بلا `p_reason`: السبب يُرسل دائماً (null إن فرغ)
    nonisolated struct RejectParams: Encodable {
        let p_request_id: String
        let p_reason: String?
        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: Keys.self)
            try c.encode(p_request_id, forKey: .p_request_id)
            if let p_reason { try c.encode(p_reason, forKey: .p_reason) } else { try c.encodeNil(forKey: .p_reason) }
        }
        enum Keys: String, CodingKey { case p_request_id, p_reason }
    }


    // MARK: التبعيات (الأبناء يتبعون زواجهم)

    /// مفتاح الزواج الذي يتبعه البند: «m1.kids» و«m1.c2» ← «m1»؛ غيرها nil
    static func marriageKey(_ key: String) -> String? {
        guard let dot = key.firstIndex(of: "."), key.hasPrefix("m") else { return nil }
        return String(key[..<dot])
    }

    enum Precheck: Equatable {
        case ok
        /// زواجه فشل فحصه — «يتبع قرار الزوج»
        case dependsFailed
        /// السبب (نصّ السيرفر أو رسالة الـhint)
        case failed(String)
    }

    /// السبب: نصّ السيرفر (`precheck_message`) إن وصل، وإلا نصّ الرمز، وآخر شيء «تعذّر التنفيذ»
    static func precheck(_ item: Item) -> Precheck {
        switch item.precheck ?? "ok" {
        case "ok", "": return .ok
        case "depends_failed": return .dependsFailed
        case let hint: return .failed(message(hint: hint, serverMessage: item.precheckMessage))
        }
    }

    /// ✓ غير متاح: فشل الفحص، أو زواجه مرفوض
    static func approveBlocked(_ item: Item, decisions: [String: Decision]) -> Bool {
        if precheck(item) != .ok { return true }
        if let m = marriageKey(item.key), decisions[m] == .reject { return true }
        return false
    }

    /// بعد قرار: رفض الزواج يرفض أبناءه معه، وفشل الفحص لا يُقبل
    static func applying(_ decision: Decision?, to key: String, decisions: [String: Decision], items: [Item]) -> [String: Decision] {
        var out = decisions
        out[key] = decision
        for it in items where approveBlocked(it, decisions: out) && out[it.key] == .approve {
            out[it.key] = .reject
        }
        if decision == .reject {
            for it in items where marriageKey(it.key) == key { out[it.key] = .reject }
        }
        return out
    }

    /// القرارات الأولى: البنود التي لا تُقبل مرفوضة سلفاً (فشل فحصها)
    static func initialDecisions(_ items: [Item]) -> [String: Decision] {
        var out: [String: Decision] = [:]
        for it in items where precheck(it) != .ok { out[it.key] = .reject }
        return out
    }

    /// بعد فشل التنفيذ وإعادة تحميل الطلب (الفحص المسبق من السيرفر): ما فشل فحصه الآن مرفوض، وقرارات المدير تبقى لبقية
    /// البنود، ثم القواعد (رفض الزواج يرفض أبناءه، ولا قبول لبند لا يُقبل) — `PostgrestError` لا يحمل `details` (مفتاح البند)
    static func reloaded(_ kept: [String: Decision], items: [Item]) -> [String: Decision] {
        var out = initialDecisions(items)
        for it in items where out[it.key] == nil {
            if let d = kept[it.key] { out[it.key] = d }
        }
        for it in items {
            if let m = marriageKey(it.key), out[m] == .reject { out[it.key] = .reject }
        }
        for it in items where approveBlocked(it, decisions: out) && out[it.key] == .approve {
            out[it.key] = .reject
        }
        return out
    }

    /// فتح المربّع وفشل التحميل: نصّ السيرفر (مثل «غير متاح لحسابك.») بدل «تعذّر تحميل الطلب» حين يرفض لسبب، و«إعادة
    /// المحاولة» فقط لما تنفع معه الإعادة (الانقطاع وما لا سبب له)
    static func loadFailure(hint: String?, serverMessage: String?) -> (text: String?, canRetry: Bool) {
        guard let h = hint, !h.isEmpty else { return (nil, true) }
        let retryless: Set<String> = ["not_allowed", "already_handled", "request_not_found", "bad_payload", "own_request"]
        return (message(hint: h, serverMessage: serverMessage), !retryless.contains(h))
    }

    struct Summary: Equatable {
        let approve: Int
        let reject: Int
        let undecided: Int
    }

    static func summary(_ decisions: [String: Decision], items: [Item]) -> Summary {
        let a = items.filter { decisions[$0.key] == .approve }.count
        let r = items.filter { decisions[$0.key] == .reject }.count
        return Summary(approve: a, reject: r, undecided: items.count - a - r)
    }

    /// «3 قبول · 1 رفض · 1 بلا قرار»
    static func summaryText(_ s: Summary) -> String {
        "\(s.approve) \(Ar.approveWord) · \(s.reject) \(Ar.rejectWord) · \(s.undecided) \(Ar.undecidedWord)"
    }

    /// «تنفيذ القرارات»: كل اسم مقرَّر (س٢)، ولا قبول لبند ممنوع، وبند واحد على الأقل
    /// مفاتيح البنود التي فشل فحصها المسبق
    static func failedKeys(_ items: [Item]) -> Set<String> {
        Set(items.filter { precheck($0) != .ok }.map(\.key))
    }

    /// بعد فشل «تنفيذ القرارات»: هل يُعاد تحميل الطلب ليظهر سبب البند على صفّه؟ لا لما لا يخصّ بنداً بعينه
    /// (تمّت معالجته، ليس لك، مسار الموافقات…) — رسالة السيرفر تبقى كما هي
    static func reloadsAfterFailure(hint: String?) -> Bool {
        !["already_handled", "request_not_found", "own_request", "not_allowed", "approval_needs_manager",
          "decisions_incomplete", "note_too_long", "use_family_bundle"].contains(hint ?? "")
    }

    /// كل الأسماء مرفوضة ← «رفض الطلب كاملاً» بسبب مكتوب بدل التنفيذ (المالك س٦)
    static func allRejected(_ decisions: [String: Decision], items: [Item]) -> Bool {
        !items.isEmpty && items.allSatisfy { decisions[$0.key] == .reject }
    }

    /// «رفض الطلب كاملاً»: السبب مطلوب (المالك ٢٠٢٦-١٢-٠٢ س٦ «نراجع البطاقات ونحط سبب الرفض») — يصلها مع البطاقة
    static func rejectReasonReady(_ reason: String) -> Bool {
        !reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && reason.count <= noteMax
    }

    static func canExecute(_ decisions: [String: Decision], items: [Item]) -> Bool {
        guard !items.isEmpty else { return false }
        if executeNeedsAllDecided && items.contains(where: { decisions[$0.key] == nil }) { return false }
        if items.contains(where: { decisions[$0.key] == .approve && approveBlocked($0, decisions: decisions) }) { return false }
        return items.contains { decisions[$0.key] != nil }
    }

    /// `p_decisions` = {مفتاح: approve|reject} لكل البنود
    static func payload(_ decisions: [String: Decision], items: [Item]) -> [String: String] {
        var out: [String: String] = [:]
        for it in items { if let d = decisions[it.key] { out[it.key] = d.rawValue } }
        return out
    }

    // MARK: العرض (§٤)

    struct Chip: Equatable {
        enum Tone: Equatable { case green, grey, info, amber }
        let text: String
        let tone: Tone
    }

    static func title(_ it: Item) -> String {
        switch it.type {
        case .mother: return Ar.mother
        case .husband: return Ar.husband
        case .otherMarriage: return Ar.otherMarriage
        case .childrenExisting: return Ar.existingChildren
        case .childNew: return it.gender == "female" ? Ar.newDaughter : Ar.newSon
        }
    }

    static func displayName(_ it: Item) -> String {
        switch it.type {
        case .childrenExisting:
            return it.names.joined(separator: " · ")
        case .childNew:
            let g = it.gender == "female" ? Ar.female : Ar.male
            // الميلاد كاملاً كما في خطوة الأبناء (المالك ٢٠٢٦-١٢-٠٢ «وين تاريخ الميلاد؟»)
            let y = DaughterFamilyRules.birthText(it.birth)
            return ([DaughterFamilyRules.tidy(it.name ?? ""), g] + (y.map { [$0] } ?? [])).joined(separator: " · ")
        default:
            return DaughterFamilyRules.tidy(it.name ?? "")
        }
    }

    /// «بنت <أبيها> · مواليد 1998 · 28 سنة»
    static func whoLine(_ m: Member) -> String {
        var parts: [String] = []
        if let f = m.fatherShort, !f.isEmpty { parts.append(Ar.daughterOf(f)) }
        if let y = m.birthYear { parts.append("\(Ar.born) \(y)") }
        if let a = m.age { parts.append("\(a) \(Ar.years)") }
        return parts.joined(separator: " · ")
    }

    static func chips(_ it: Item) -> [Chip] {
        let under = it.manName.map { DaughterFamilyRules.first($0) } ?? ""
        switch it.type {
        case .mother:
            switch it.source {
            case "father_wife":
                return [Chip(text: Ar.fatherWifeInTree, tone: .green), Chip(text: Ar.link, tone: .grey)]
            case "family_new":
                let f = it.motherFatherName.map { " · " + Ar.daughterOf(DaughterFamilyRules.short($0)) } ?? ""
                return [Chip(text: Ar.fromFamily + f, tone: .grey)]
            default:
                return [Chip(text: Ar.fromOutside, tone: .grey)] + (it.deceased ? [Chip(text: Ar.deceasedFemale, tone: .grey)] : [])
            }
        case .husband, .otherMarriage:
            let family = it.source == "family" || it.source == "registered"
            var out = [Chip(text: family ? Ar.fromFamilyTree : Ar.fromOutside, tone: family ? .green : .grey),
                       Chip(text: it.deceased ? Ar.deceasedMale : Ar.alive, tone: .grey),
                       Chip(text: it.visible ? Ar.shown : Ar.hidden, tone: .grey)]
            if it.reportedDeceased { out.append(Chip(text: Ar.statusDiffers, tone: .amber)) }
            return out
        case .childrenExisting:
            return [Chip(text: Ar.under(under), tone: .green)]
        case .childNew:
            // بلا رجل = زوج من خارج العائلة: تحتها في شجرة النساء
            let outside = it.manId == nil || it.source == "outside"
            var out = [Chip(text: outside ? Ar.underHerInWomen : Ar.addSonUnder(under), tone: .info)]
            if it.deceased { out.append(Chip(text: it.gender == "female" ? Ar.deceasedFemale : Ar.deceasedMale, tone: .grey)) }
            return out
        }
    }

    /// «5 أسماء» بالجمع العربي
    static func namesCount(_ n: Int) -> String {
        switch n {
        case 1: return Ar.oneName
        case 2: return Ar.twoNames
        case 3...10: return "\(n) \(Ar.namesPlural)"
        default: return "\(n) \(Ar.namesMany)"
        }
    }

    // MARK: رسائل السيرفر (§٥-٣ — hint ← نص)

    /// نصّ السيرفر العربي إن وصل، وإلا نصّ الرمز (كنصوص `private.daughter_family_fail`)، وآخر شيء «تعذّر التنفيذ»
    static func message(hint: String?, serverMessage: String?) -> String {
        if let server = DaughterFamilyRules.arabicText(serverMessage) { return server }
        switch hint ?? "" {
        case "request_changed": return Ar.requestChanged
        case "decisions_incomplete": return Ar.decisionsIncomplete
        case "women_has_husband": return Ar.hasHusband
        case "women_has_mother": return Ar.hasMother
        case "child_has_mother": return Ar.childHasMother
        case "child_duplicate": return Ar.childDuplicate
        case "depends_failed", "dependency": return Ar.followsHusband
        case "bad_payload": return Ar.badDraft
        case "already_handled", "request_not_found": return Ar.alreadyHandled
        case "not_allowed": return Ar.notAllowed
        case "note_too_long": return Ar.noteTooLong
        case "own_request": return Ar.ownRequest
        case "protected_target": return Ar.protectedTarget
        case "not_family_man": return Ar.notFamilyMan
        case "not_father_wife": return Ar.notFatherWife
        case "family_cycle": return Ar.familyCycle
        case "test_record": return Ar.testRecord
        case "other_marriages_off": return Ar.otherMarriagesOff
        case "use_family_bundle": return Ar.useFamilyBundle
        default: return Ar.failed
        }
    }

    // MARK: النصوص (§٥-٣ ك، §٤؛ «مقترح» معلَّم)

    enum Ar {
        static let title = "بيانات الأسرة"
        static func subtitle(_ when: String) -> String { "استكمال التسجيل · \(when)" }
        static let requestTitle = "بيانات الأسرة — استكمال التسجيل"
        static let inboxRow = "استكمال التسجيل · الأسرة"
        static func daughterOf(_ n: String) -> String { "بنت \(n)" }
        static let born = "مواليد"
        static let years = "سنة"
        static let decidePerName = "قرار لكل اسم"
        static let oneName = "اسم واحد"
        static let twoNames = "اسمان"
        static let namesPlural = "أسماء"
        static let namesMany = "اسماً"
        static let mother = "الأم"
        static let husband = "الزوج"
        static let otherMarriage = "زواج آخر"
        static let existingChildren = "أبناؤهما من الشجرة"
        static let newSon = "ابن جديد"
        static let newDaughter = "بنت جديدة"
        static let male = "ذكر"
        static let female = "أنثى"
        static let fatherWifeInTree = "زوجة الأب في الشجرة"
        static let link = "ربط"
        static let fromFamily = "من العائلة"
        static let fromFamilyTree = "من شجرة العائلة"
        static let fromOutside = "من خارج العائلة"
        static let deceasedFemale = "متوفاة"
        static let deceasedMale = "متوفى"
        static let alive = "على قيد الحياة"
        static let shown = "ظاهر"
        static let hidden = "مخفي"
        /// س٤ (مقترح)
        static let statusDiffers = "الحالة تختلف عن الشجرة"
        static func under(_ n: String) -> String { "تحت \(n)" }
        static func addSonUnder(_ n: String) -> String { "إضافة ابن تحت \(n)" }
        static let underHerInWomen = "تحتها في شجرة النساء"
        static let approveWord = "قبول"
        static let rejectWord = "رفض"
        static let undecidedWord = "بلا قرار"
        static let askInfo = "طلب معلومات"
        static let execute = "تنفيذ القرارات"
        static let allDetails = "كل التفاصيل"
        static let rejectAll = "رفض الطلب كاملاً"
        /// مقترح
        static let followsHusband = "يتبع قرار الزوج"
        /// مقترح
        static let treeChanged = "تغيّر في الشجرة"
        /// مقترح
        static let confirmTitle = "تنفيذ القرارات؟"
        /// مقترح
        static let confirmBody = "يُضاف ما قبلته إلى الشجرة."
        /// مقترح
        static let executed = "نُفّذت القرارات"
        static let approve = "قبول"
        static let reject = "رفض"
        // «طلب معلومات» و«رفض الطلب كاملاً»
        static let askTitle = "ما الذي تحتاج مراجعته؟"
        static let askNote = "ملاحظة للعضوة (اختياري)"
        static let askSend = "إرسال الطلب"
        static let rejectTitle = "سبب الرفض"
        static let reasonRequired = "السبب (مطلوب)"
        static let allRejectedNote = "كل الأسماء مرفوضة — اكتب السبب لرفض الطلب كاملاً."
        static let rejectSend = "إرسال الرفض"
        static let reasonHint = "يصل السبب للعضوة مع البيانات لتراجعها."
        static let cancel = "إلغاء"
        static let stepMother = "الأم"
        static let stepMarriage = "الزواج"
        static let stepChildren = "الأبناء"
        // أخطاء
        static let requestChanged = "عدّلت العضوة البيانات — أُعيد تحميل الطلب."
        static let decisionsIncomplete = "بقي اسم بلا قرار."
        static let hasHusband = "لها زوج مسجّل في الشجرة."
        static let hasMother = "لها أم مسجّلة في الشجرة."
        static let childHasMother = "أمّه مسجّلة في الشجرة."
        static let childDuplicate = "الاسم مسجّل تحت الأب نفسه."
        static let badDraft = "الطلب لا يطابق بيانات العضوة — لا يُنفَّذ."
        static let failed = "تعذّر التنفيذ. حاول مرة أخرى."
        static let alreadyHandled = "تمت معالجة هذا الطلب مسبقاً."
        static let notAllowed = "ليست لديك صلاحية لهذا الإجراء."
        static let noteTooLong = "الملاحظة طويلة — ٢٠٠ حرف على الأكثر."
        /// مقترح — قبل نشر دوال السيرفر
        static let loadFailed = "تعذّر تحميل الطلب. حاول مرة أخرى."
        // نصوص السيرفر نفسها (`private.daughter_family_fail`) — حين يصل الرمز بلا نصّ
        static let ownRequest = "لا تقرّر في طلب يخصّك"
        static let protectedTarget = "هذا الاسم يخصّ المالك أو أحد الإدارة أو صاحب حساب دخول — القرار فيه للمالك أو المدير"
        static let notFamilyMan = "يُرجى اختيار رجل من شجرة العائلة"
        static let notFatherWife = "ليست من زوجات الأب في الشجرة"
        static let familyCycle = "لا يصحّ هذا الاختيار — هو منها أو من آبائها أو أمهاتها (من جهة الأب أو الأم) أو إخوتها أو أعمامها أو أخوالها أو خالاتها."
        static let testRecord = "طلب تجريبي: يُنفَّذ على سجلات التجربة فقط"
        static let otherMarriagesOff = "إضافة «زواج آخر» غير متاحة حالياً."
        static let useFamilyBundle = "هذا طلب بيانات أسرة — يُعالج من مربّعه في «الوارد» (حدّث التطبيق)"

        static var all: [String] {
            [title, subtitle("اليوم"), requestTitle, inboxRow, daughterOf("فلان"), born, years, decidePerName, oneName, twoNames,
             namesPlural, namesMany, mother, husband, otherMarriage, existingChildren, newSon, newDaughter, male, female,
             fatherWifeInTree, link, fromFamily, fromFamilyTree, fromOutside, deceasedFemale, deceasedMale, alive, shown, hidden,
             statusDiffers, under("سالم"), addSonUnder("سالم"), underHerInWomen, approveWord, rejectWord, undecidedWord, askInfo,
             execute, allDetails, rejectAll, followsHusband, treeChanged, confirmTitle, confirmBody, executed, approve, reject,
             askTitle, askNote, askSend, rejectTitle, rejectSend, reasonHint, cancel, stepMother, stepMarriage, stepChildren,
             requestChanged, decisionsIncomplete, hasHusband, hasMother, childHasMother, childDuplicate, badDraft, failed,
             alreadyHandled, notAllowed, noteTooLong, loadFailed, ownRequest, protectedTarget, notFamilyMan, notFatherWife,
             familyCycle, testRecord, otherMarriagesOff, useFamilyBundle]
        }
    }
}
