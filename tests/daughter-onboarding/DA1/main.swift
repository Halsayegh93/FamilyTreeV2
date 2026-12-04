// فحص مربّع «بيانات الأسرة» في «الوارد» (Components/Shared/DaughterFamilyAdminRules.swift) — مواصفة daughter-onboarding §٦-٢ (DA1).
// بلا محاكي، يُشغَّل من جذر المستودع (يقرأ tests/daughter-onboarding/vectors.json):
//   xcrun swiftc -D ADMIN_LOGIC_TEST -o /private/tmp/claude-501/da1-logic \
//     FamilyTreeV2/FamilyTreeV2/Core/ArabicTextNormalizer.swift FamilyTreeV2/FamilyTreeV2/Core/NameSearch.swift \
//     FamilyTreeV2/FamilyTreeV2/Components/Shared/DSMotionRules.swift \
//     FamilyTreeV2/FamilyTreeV2/Components/Shared/NameUnits.swift \
//     FamilyTreeV2/FamilyTreeV2/Components/Shared/SignupOriginRules.swift \
//     FamilyTreeV2/FamilyTreeV2/Components/Shared/DaughterJoinRules.swift \
//     FamilyTreeV2/FamilyTreeV2/Components/Shared/DaughterFamilyRules.swift \
//     FamilyTreeV2/FamilyTreeV2/Components/Shared/DaughterFamilyAdminRules.swift tests/daughter-onboarding/DA1/main.swift \
//     && /private/tmp/claude-501/da1-logic
//
// ما يُفحص: التبعيات (رفض الزواج يرفض أبناءه، `depends_failed` = «يتبع قرار الزوج») · فشل الفحص المسبق لا يُقبل · الملخّص ·
// «تنفيذ القرارات» حتى يُقرَّر كل اسم (س٢) · حمولة `p_decisions` · الشرائح والعناوين (§٤) · قراءة ردّ `daughter_family_for_admin` ·
// رسائل الـhint (§٥-٣) · النصوص من العيّنة ٠٩ · مطابقة عقد السيرفر (20261202120000: `first_name`، `current_name`، `man_id`،
// `reported_deceased`، `member.birth_date`، `father.full_name`، `precheck_message`، `p_reason` دائماً) · وردّ حقيقي من السيرفر
// إن وُجد: قسم `admin_payload` في vectors.json، أو ملف خارجي (`DO_ADMIN_SAMPLE`، وإلا
// tests/daughter-onboarding/daughter_family_for_admin.sample.json).
import Foundation

var failures = 0
func check<T: Equatable>(_ got: T, _ want: T, _ label: String) {
    if got == want { print("PASS \(label)") } else { print("FAIL \(label): got \(got) want \(want)"); failures += 1 }
}

typealias AR = DaughterFamilyAdminRules
let root = FileManager.default.currentDirectoryPath
guard let data = FileManager.default.contents(atPath: root + "/tests/daughter-onboarding/vectors.json"),
      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
    print("FAIL vectors.json missing or unreadable (run from the repo root)")
    exit(1)
}

func item(_ key: String, precheck: String? = nil) -> AR.Item {
    let type: AR.ItemType = key == "mother" ? .mother : key == "m1" ? .husband : key.hasSuffix(".kids") ? .childrenExisting
        : key.contains(".c") ? .childNew : .otherMarriage
    return AR.Item(key: key, type: type, precheck: precheck)
}
func decisions(_ d: [String: Any]?) -> [String: AR.Decision] {
    var out: [String: AR.Decision] = [:]
    for (k, v) in d ?? [:] { if let s = v as? String, let x = AR.Decision(rawValue: s) { out[k] = x } }
    return out
}

// ١) المتجهات (`admin`)
let vectors = json["admin"] as? [[String: Any]] ?? []
check(vectors.isEmpty, false, "admin vectors present")
for v in vectors {
    let name = v["name"] as? String ?? ""
    let pre = v["precheck"] as? [String: String] ?? [:]
    let items = (v["items"] as? [String] ?? []).map { item($0, precheck: pre[$0]) }
    var d = decisions(v["decisions"] as? [String: Any])
    for step in v["apply"] as? [[String]] ?? [] {
        d = AR.applying(AR.Decision(rawValue: step[1]), to: step[0], decisions: d, items: items)
    }
    let expect = v["expect"] as? [String: Any] ?? [:]
    if let want = expect["decisions"] as? [String: Any] { check(d, decisions(want), "«\(name)» decisions after apply") }
    if let s = expect["summary"] as? [Int] {
        let got = AR.summary(d, items: items)
        check([got.approve, got.reject, got.undecided], s, "«\(name)» summary")
    }
    if let ce = expect["can_execute"] as? Bool { check(AR.canExecute(d, items: items), ce, "«\(name)» canExecute") }
    if let ini = expect["initial"] as? [String: Any] { check(AR.initialDecisions(items), decisions(ini), "«\(name)» initial decisions") }
}

// ٢) التبعيات
check(AR.marriageKey("m1.kids"), "m1", "m1.kids follows m1")
check(AR.marriageKey("m2.c3"), "m2", "m2.c3 follows m2")
check(AR.marriageKey("m1"), nil, "a marriage follows nothing")
check(AR.marriageKey("mother"), nil, "mother follows nothing")
let base = ["mother", "m1", "m1.kids", "m1.c1"].map { item($0) }
check(AR.approveBlocked(base[2], decisions: ["m1": .reject]), true, "✓ disabled when the marriage is rejected")
check(AR.approveBlocked(base[2], decisions: ["m1": .approve]), false, "✓ enabled when the marriage is approved")
let afterUndo = AR.applying(nil, to: "m1", decisions: ["m1": .reject, "m1.kids": .reject], items: base)
check(afterUndo["m1"] == nil && afterUndo["m1.kids"] == .reject, true, "clearing the marriage keeps the children's decision")
check(AR.precheck(item("m1.kids", precheck: "depends_failed")), .dependsFailed, "depends_failed → «يتبع قرار الزوج»")
check(AR.precheck(item("m1", precheck: "women_has_husband")), .failed("لها زوج مسجّل في الشجرة."), "failed precheck reason")
check(AR.precheck(item("m1", precheck: "ok")), .ok, "ok")
check(AR.approveBlocked(item("m1", precheck: "women_has_husband"), decisions: [:]), true, "failed precheck → ✓ disabled")
check(AR.canExecute([:], items: []), false, "no items → nothing to carry out")
check(AR.executeNeedsAllDecided, true, "س٢ carry out only when every name is decided")
check(AR.payload(["mother": .approve, "m1": .reject], items: base), ["mother": "approve", "m1": "reject"], "p_decisions payload")
check(AR.summaryText(AR.Summary(approve: 3, reject: 1, undecided: 1)), "3 قبول · 1 رفض · 1 بلا قرار", "summary text (09)")

// ٢ب) بعد فشل التنفيذ: إعادة التحميل تُبقي قرارات المدير، وما فشل فحصه الآن مرفوض، وأبناؤه يتبعونه (مراجعة ٢٠٢٦-١٢-٠٢ —
// `PostgrestError.detail` لا يحمل مفتاح البند، فالسبب يظهر على الصفّ من الفحص المسبق بعد الإعادة)
let reloadItems = [item("mother"), item("m1", precheck: "protected_target"), item("m1.kids", precheck: "depends_failed"), item("m1.c1")]
let kept: [String: AR.Decision] = ["mother": .approve, "m1": .approve, "m1.kids": .approve, "m1.c1": .approve]
let afterReload = AR.reloaded(kept, items: reloadItems)
check(afterReload["mother"], .approve, "reload keeps the admin's other decisions")
check(afterReload["m1"], .reject, "reload: the item that now fails its precheck is rejected")
check(afterReload["m1.kids"], .reject, "reload: children follow the failed marriage")
check(afterReload["m1.c1"], .reject, "reload: a new child under the failed marriage is rejected too")
check(AR.reloaded(["mother": .approve], items: [item("mother"), item("m1")])["m1"], nil, "reload: an undecided item stays undecided")
check(AR.loadFailure(hint: "not_allowed", serverMessage: "غير متاح لحسابك.").text, "غير متاح لحسابك.", "open denied → server text")
check(AR.loadFailure(hint: "not_allowed", serverMessage: nil).canRetry, false, "open denied → no «try again»")
check(AR.loadFailure(hint: nil, serverMessage: nil).text, nil, "network failure → the generic «couldn't load» text")
check(AR.loadFailure(hint: nil, serverMessage: nil).canRetry, true, "network failure → «try again»")
check(AR.rejectReasonReady(""), false, "reject: the reason is required (س٦)")
check(AR.allRejected(["mother": .reject, "m1": .reject], items: [item("mother"), item("m1")]), true, "all names rejected → reject the whole request with a reason")
check(AR.allRejected(["mother": .reject, "m1": .approve], items: [item("mother"), item("m1")]), false, "one approved → carry out")
check(AR.reloadsAfterFailure(hint: "already_handled"), false, "already handled → no reload, keep the server message")
check(AR.reloadsAfterFailure(hint: "protected_target"), true, "item-level failure → reload to show it on the row")
check(AR.failedKeys([item("mother", precheck: "ok"), item("m1", precheck: "women_has_husband")]), ["m1"], "failed keys")
check(AR.rejectReasonReady("   \n "), false, "reject: spaces only are not a reason")
check(AR.rejectReasonReady("الاسم غير صحيح"), true, "reject: a written reason enables «send»")
check(AR.rejectReasonReady(String(repeating: "ا", count: AR.noteMax + 1)), false, "reject: over the note limit")

// ٣) العرض (§٤ والعيّنة ٠٩)
let husband = AR.Item(key: "m1", type: .husband, source: "family", name: "سالم أحمد يوسف حسن المحمدعلي")
check(AR.title(husband), "الزوج", "husband title")
check(AR.chips(husband).map(\.text), ["من شجرة العائلة", "على قيد الحياة", "ظاهر"], "husband chips (09)")
check(AR.chips(husband).first?.tone, .green, "from the family tree = green")
let other = AR.Item(key: "m2", type: .otherMarriage, source: "outside", name: "حسن حسين الموسى", deceased: true)
check(AR.title(other), "زواج آخر", "other marriage title")
check(AR.chips(other).map(\.text), ["من خارج العائلة", "متوفى", "ظاهر"], "other marriage chips (09)")
let mother = AR.Item(key: "mother", type: .mother, source: "father_wife", name: "صباح المدني")
check(AR.chips(mother).map(\.text), ["زوجة الأب في الشجرة", "ربط"], "father's wife chips")
let motherFam = AR.Item(key: "mother", type: .mother, source: "family_new", name: "منيرة", motherFatherName: "أحمد زيد حسن علي المحمدعلي")
check(AR.chips(motherFam).map(\.text), ["من العائلة · بنت أحمد زيد حسن"], "mother from the family chip")
let motherOut = AR.Item(key: "mother", type: .mother, source: "outside", name: "منى سالم الخالد", deceased: true)
check(AR.chips(motherOut).map(\.text), ["من خارج العائلة", "متوفاة"], "mother outside chips")
let kids = AR.Item(key: "m1.kids", type: .childrenExisting, names: ["عبدالله", "نورة"], manName: "سالم أحمد يوسف حسن المحمدعلي")
check(AR.title(kids), "أبناؤهما من الشجرة", "existing children title")
check(AR.displayName(kids), "عبدالله · نورة", "existing children names")
check(AR.chips(kids).map(\.text), ["تحت سالم"], "under the first name")
let son = AR.Item(key: "m1.c1", type: .childNew, name: "يوسف", gender: "male", birth: "2022-05-01", manId: "x",
                  manName: "سالم أحمد يوسف حسن المحمدعلي")
check(AR.title(son), "ابن جديد", "new son title")
check(AR.displayName(son), "يوسف · ذكر · 1/5/2022", "new son line")
check(AR.chips(son).map(\.text), ["إضافة ابن تحت سالم"], "new son chip")
let girl = AR.Item(key: "m1.c2", type: .childNew, name: "سارة", gender: "female", deceased: true)
check(AR.title(girl), "بنت جديدة", "new daughter title")
check(AR.chips(girl).map(\.text), ["تحتها في شجرة النساء", "متوفاة"], "outside daughter chips")
let reported = AR.Item(key: "m1", type: .husband, source: "family", name: "x", deceased: true, reportedDeceased: true)
check(AR.chips(reported).last?.text, "الحالة تختلف عن الشجرة", "س٤ status differs chip (admins only)")
check(AR.namesCount(1), "اسم واحد", "1 name")
check(AR.namesCount(2), "اسمان", "2 names")
check(AR.namesCount(5), "5 أسماء", "5 names (09)")
check(AR.namesCount(11), "11 اسماً", "11 names")
check(AR.whoLine(AR.Member(fullName: "فاطمة", birthYear: 1998, age: 28, fatherShort: "اياد عبدالحميد")),
      "بنت اياد عبدالحميد · مواليد 1998 · 28 سنة", "who line (09)")

// ٤) ردّ `daughter_family_for_admin` بشكل السيرفر (20261202120000:455-470 و20261202110000 `daughter_family_items`)
let payloadJSON = """
{"request_id":"6ea5f129-3b1c-4e8a-9d2f-0a1b2c3d4e7f","status":"pending",
 "member":{"id":"6ea5f129-3b1c-4e8a-9d2f-0a1b2c3d4e70","full_name":"فاطمة اياد عبدالحميد حسن","first_name":"فاطمة",
           "birth_date":"1998-03-12","age":28,"node_id":"6ea5f129-3b1c-4e8a-9d2f-0a1b2c3d4e71"},
 "father":{"id":"6ea5f129-3b1c-4e8a-9d2f-0a1b2c3d4e72","full_name":"اياد عبدالحميد حسن موسى محمدعلي حسن المحمدعلي"},
 "marital":"married","age_band":"adult","edits":2,"tree_changed":true,"summary":"بيانات الأسرة — استكمال التسجيل: فاطمة","party":null,
 "ask":null,
 "items":[{"key":"mother","type":"mother","source":"family_new","father_id":"6ea5f129-3b1c-4e8a-9d2f-0a1b2c3d4e73",
           "first_name":"منيرة","deceased":false,"name":"منيرة أحمد زيد حسن علي المحمدعلي","label":"الأم: منيرة …","precheck":"ok",
           "current_name":"أحمد زيد حسن علي المحمدعلي","current_children":null},
          {"key":"m1","type":"husband","source":"family","man_id":"6ea5f129-3b1c-4e8a-9d2f-0a1b2c3d4e74","name":"سالم أحمد يوسف حسن المحمدعلي",
           "visible":true,"children_visible":true,"reported_deceased":true,"precheck":"women_has_husband",
           "precheck_message":"لها زوج مسجّل في الشجرة (نصّ السيرفر)."},
          {"key":"m1.kids","type":"children_existing","marriage":"m1","man_id":"6ea5f129-3b1c-4e8a-9d2f-0a1b2c3d4e74",
           "man_name":"سالم أحمد يوسف حسن المحمدعلي","ids":["6ea5f129-3b1c-4e8a-9d2f-0a1b2c3d4e75"],"names":["عبدالله","نورة"],
           "precheck":"depends_failed"},
          {"key":"m1.c1","type":"child_new","marriage":"m1","man_id":"6ea5f129-3b1c-4e8a-9d2f-0a1b2c3d4e74",
           "man_name":"سالم أحمد يوسف حسن المحمدعلي","first_name":"يوسف","gender":"male","birth":"2022-05-01","deceased":false,
           "name":"يوسف سالم أحمد يوسف حسن المحمدعلي","label":"يوسف","precheck":"depends_failed"},
          {"key":"m2.c1","type":"child_new","marriage":"m2","man_id":null,"man_name":"حسن حسين الموسى","first_name":"سارة",
           "gender":"female","birth":null,"deceased":true,"name":"سارة حسن حسين الموسى","precheck":"own_request"}]}
"""
let p = try? JSONDecoder().decode(AR.Payload.self, from: Data(payloadJSON.utf8))
check(p != nil, true, "payload decodes")
check(p?.items.map(\.key), ["mother", "m1", "m1.kids", "m1.c1", "m2.c1"], "item keys in execution order")
check(p?.treeChanged, true, "«تغيّر في الشجرة» flag")
check(p?.edits, 2, "edits for p_edits")
if let p {
    // §٣ سطر العضوة من member.birth_date و father.full_name
    check(p.member.birthYear, 1998, "year from member.birth_date")
    check(p.member.fatherShort, "اياد عبدالحميد", "father short from father.full_name (two words)")
    check(AR.whoLine(p.member), "بنت اياد عبدالحميد · مواليد 1998 · 28 سنة", "who line from the server shape (09)")
    // §٦ الاسم الأول قبل الاسم الكامل، و«بنت <أبيها>» من current_name
    check(AR.displayName(p.items[0]), "منيرة", "mother family_new shows first_name")
    check(AR.chips(p.items[0]).map(\.text), ["من العائلة · بنت أحمد زيد حسن"], "«بنت <أبيها>» from current_name")
    check(AR.displayName(p.items[3]), "يوسف · ذكر · 1/5/2022", "child_new shows first_name, not «يوسف سالم…»")
    // §٢ الحالة من deceased (وإن غاب فاختيارها في reported_deceased)، ووجود reported_deceased = الشريحة
    check(AR.chips(p.items[1]).map(\.text), ["من شجرة العائلة", "متوفى", "ظاهر", "الحالة تختلف عن الشجرة"],
          "husband: status from her choice + «الحالة تختلف عن الشجرة»")
    // §٤ precheck_message قبل نصّ التطبيق
    check(AR.precheck(p.items[1]), .failed("لها زوج مسجّل في الشجرة (نصّ السيرفر)."), "precheck_message first")
    check(AR.precheck(p.items[4]), .failed("لا تقرّر في طلب يخصّك"), "own_request without message → code text")
    // §٥ بلا man_id = زوج من خارج العائلة
    check(AR.chips(p.items[4]).map(\.text), ["تحتها في شجرة النساء", "متوفاة"], "no man_id → under her in the women's tree")
    check(AR.chips(p.items[3]).map(\.text), ["إضافة ابن تحت سالم"], "with man_id → «إضافة ابن تحت سالم»")
    let ini = AR.initialDecisions(p.items)
    check(ini, ["m1": .reject, "m1.kids": .reject, "m1.c1": .reject, "m2.c1": .reject], "failed / depends_failed start rejected")
    check(AR.canExecute(AR.applying(.approve, to: "mother", decisions: ini, items: p.items), items: p.items), true,
          "all decided, nothing blocked approved → execute")
}
let noDeceased = try? JSONDecoder().decode(AR.Item.self, from: Data(#"{"key":"m1","type":"husband","source":"family","name":"x","deceased":false}"#.utf8))
check(noDeceased?.reportedDeceased == false && noDeceased?.deceased == false, true, "no reported_deceased → no chip, alive")
let reportedOnly = try? JSONDecoder().decode(AR.Item.self, from: Data(#"{"key":"m1","type":"husband","source":"family","name":"x","reported_deceased":false}"#.utf8))
check(reportedOnly?.reportedDeceased == true && reportedOnly?.deceased == false, true,
      "reported_deceased=false (tree says deceased) → chip, shown alive as she chose")
let hidden = try? JSONDecoder().decode(AR.Member.self, from: Data(#"{"full_name":"فاطمة","birth_date":null,"age":null}"#.utf8))
check(hidden?.birthYear == nil && hidden?.age == nil, true, "hidden birth → no year, no age")

// §١ «رفض الطلب كاملاً» و«تنفيذ القرارات»: الحقول الاختيارية تُرسل null (لا تُحذف فتفشل مطابقة الدالة)
let rej = String(data: try! JSONEncoder().encode(AR.RejectParams(p_request_id: "x", p_reason: nil)), encoding: .utf8)!
check(rej.contains("\"p_reason\":null"), true, "reject sends p_reason: null when empty")
let rej2 = String(data: try! JSONEncoder().encode(AR.RejectParams(p_request_id: "x", p_reason: "السبب")), encoding: .utf8)!
check(rej2.contains("\"p_reason\":\"السبب\""), true, "reject sends the reason")
let dec = String(data: try! JSONEncoder().encode(AR.DecideParams(p_request_id: "x", p_decisions: ["mother": "approve"], p_edits: 2,
                                                                p_note: nil)), encoding: .utf8)!
check(dec.contains("\"p_note\":null") && dec.contains("\"p_edits\":2"), true, "decide sends p_note: null and p_edits")

// ٧) ردّ حقيقي من السيرفر — المتجه `admin_payload` في vectors.json، أو ملف خارجي
func checkReal(_ obj: Any, expect: [String: Any]?, label: String) {
    guard let d = try? JSONSerialization.data(withJSONObject: obj),
          let real = try? JSONDecoder().decode(AR.Payload.self, from: d) else { check(false, true, "\(label): decodes"); return }
    check(real.items.isEmpty, false, "\(label): has items")
    check(Set(real.items.map(\.key)).count, real.items.count, "\(label): unique keys")
    for it in real.items {
        check(AR.title(it).isEmpty, false, "\(label) \(it.key): title")
        check(AR.displayName(it).isEmpty, false, "\(label) \(it.key): display name")
        check(AR.chips(it).isEmpty, false, "\(label) \(it.key): chips")
        if it.type == .childNew { check(AR.displayName(it).hasPrefix(it.name ?? "?"), true, "\(label) \(it.key): first name first") }
    }
    if let who = expect?["who"] as? String { check(AR.whoLine(real.member), who, "\(label): who line") }
    if let names = expect?["names"] as? [String] { check(real.items.map { AR.displayName($0) }, names, "\(label): names") }
    if let chips = expect?["chips"] as? [[String]] { check(real.items.map { AR.chips($0).map(\.text) }, chips, "\(label): chips") }
}
for (i, v) in (json["admin_payload"] as? [[String: Any]] ?? []).enumerated() {
    if let r = v["response"] { checkReal(r, expect: v["expect"] as? [String: Any], label: "admin_payload[\(i)]") }
}
let samplePath = ProcessInfo.processInfo.environment["DO_ADMIN_SAMPLE"] ?? (root + "/tests/daughter-onboarding/daughter_family_for_admin.sample.json")
if let d = FileManager.default.contents(atPath: samplePath), let obj = try? JSONSerialization.jsonObject(with: d) {
    checkReal(obj, expect: nil, label: "server sample")
} else {
    print("NOTE no real daughter_family_for_admin sample yet (\(samplePath))")
}

// ٥) الرسائل
check(AR.message(hint: "request_changed", serverMessage: nil), "عدّلت العضوة البيانات — أُعيد تحميل الطلب.", "request_changed")
check(AR.message(hint: "decisions_incomplete", serverMessage: nil), "بقي اسم بلا قرار.", "decisions_incomplete")
check(AR.message(hint: "child_duplicate", serverMessage: nil), "الاسم مسجّل تحت الأب نفسه.", "child_duplicate")
check(AR.message(hint: "protected_target", serverMessage: "نص السيرفر"), "نص السيرفر", "protected_target = server text")
check(AR.message(hint: "women_has_husband", serverMessage: "ERROR: something"), "لها زوج مسجّل في الشجرة.", "English server text ignored")
check(AR.message(hint: "family_cycle", serverMessage: nil).hasPrefix("لا يصحّ هذا الاختيار"), true, "family_cycle text")
check(AR.message(hint: "bad_payload", serverMessage: nil), "الطلب لا يطابق بيانات العضوة — لا يُنفَّذ.", "bad_payload/draft")
check(AR.message(hint: "x", serverMessage: nil), "تعذّر التنفيذ. حاول مرة أخرى.", "unknown hint")

// ٦) النصوص من العيّنة ٠٩
let samples = (try? String(contentsOfFile: NSHomeDirectory() + "/Developer/reports/app-review/daughter-onboarding/screens.js", encoding: .utf8)) ?? ""
if !samples.isEmpty {
    let A = AR.Ar.self
    for t in [A.title, A.inboxRow, A.decidePerName, A.mother, A.husband, A.otherMarriage, A.existingChildren, A.newSon,
              A.fatherWifeInTree, A.link, A.fromFamilyTree, A.fromOutside, A.alive, A.deceasedMale, A.shown, A.under("سالم"),
              A.addSonUnder("سالم"), A.askInfo, A.execute, A.allDetails, A.rejectAll, A.approveWord, A.rejectWord, A.undecidedWord] {
        check(samples.contains(t), true, "text in the approved sample: \(t)")
    }
}
for t in AR.Ar.all {
    for w in ["الوالد", "الوالدة", "أبوك", "أمك"] where t.contains(w) { check(t, "", "no «\(w)» in «\(t)»") }
}

print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
