// فحص خطوة الأب في تسجيل البنت «من العائلة» (Components/Shared/DaughterJoinRules.swift) — مواصفة daughter-onboarding
// §٦-٢ (DJ1). بلا محاكي، يُشغَّل من جذر المستودع (يقرأ tests/daughter-onboarding/vectors.json وملفات المصدر):
//   xcrun swiftc -D ADMIN_LOGIC_TEST -o /private/tmp/claude-501/dj1-logic \
//     FamilyTreeV2/FamilyTreeV2/Core/ArabicTextNormalizer.swift FamilyTreeV2/FamilyTreeV2/Core/NameSearch.swift \
//     FamilyTreeV2/FamilyTreeV2/Components/Shared/DSMotionRules.swift \
//     FamilyTreeV2/FamilyTreeV2/Components/Shared/NameUnits.swift \
//     FamilyTreeV2/FamilyTreeV2/Components/Shared/SignupOriginRules.swift \
//     FamilyTreeV2/FamilyTreeV2/Components/Shared/DaughterJoinRules.swift tests/daughter-onboarding/DJ1/main.swift \
//     && /private/tmp/claude-501/dj1-logic
//
// ما يُفحص: كلمات البحث ٢–٤ بلا أسماء العوائل وحرفان فأكثر (`father_query`) · الانتقالات (auto/البحث، ومنها `not_allowed` ←
// «بيانات الأب» بلا سطر الحدّ و`rate_limited_global` = الحدّ) · حقول الطلب وقراءتها (`father_fields`/`father_parse`، ومنها
// `legacy` و`legacy_invalid`) · المعرّفات بحروف كبيرة وصغيرة · النقاط ٣ → ٤ عند «أنثى» والأخيرة = الانتظار · «بيانات الأب»
// بـ`NameUnits` · «الأب من خارج العائلة» · مربّع الإدارة (الأب المختار / غير موجود / لا أب) · النصوص حرفياً من العيّنة، رسمية بلا
// «الوالد/الوالدة» ولا «أبوك/أمك».
import Foundation

var failures = 0
func check<T: Equatable>(_ got: T, _ want: T, _ label: String) {
    if got == want { print("PASS \(label)") } else { print("FAIL \(label): got \(got) want \(want)"); failures += 1 }
}

typealias J = DaughterJoinRules
let root = FileManager.default.currentDirectoryPath
guard let data = FileManager.default.contents(atPath: root + "/tests/daughter-onboarding/vectors.json"),
      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
    print("FAIL vectors.json missing or unreadable (run from the repo root)")
    exit(1)
}
let families = json["families"] as? [String] ?? []

// ١) كلمات البحث (`father_query`)
let queries = json["father_query"] as? [[String: Any]] ?? []
check(queries.isEmpty, false, "father_query vectors present")
for q in queries {
    let mode = q["mode"] as? String ?? ""
    let text = q["text"] as? String ?? ""
    let got = mode == "auto" ? J.autoWords(name: text, families: families) : J.searchWords(text, families: families)
    if let want = q["expect"] as? [String] {
        check(got?.map(\.key) ?? ["short_query"], want, "\(mode) «\(text)» → \(want.joined(separator: " · "))")
    } else {
        check(got == nil, true, "\(mode) «\(text)» → short_query (no call)")
    }
}
check(J.canSearch("اياد عبدالحميد حسن", families: []), true, "three full words can be searched")
check(J.canSearch("اياد عبدالحميد", families: []), false, "two words: «يُكتب الاسم الكامل» line, no call")
check(J.prefill(name: "فاطمة اياد عبد الحميد حسن", families: []), "اياد عبد الحميد حسن", "prefill keeps the words as typed")
check(J.prefill(name: "مريم ا ب ت", families: []), "", "short name → empty search field")
let reg = J.registeredLine(name: "فاطمة اياد عبدالحميد حسن", families: [])
check(reg.first + "|" + reg.rest, "فاطمة|اياد عبدالحميد حسن", "«من اسمك المسجّل: فاطمة اياد عبدالحميد حسن» (2–4 bold)")
check(J.words("أحمد ٱلعلي ى ة").map(\.key), ["احمد", "العلي", "ي", "ه"], "normalisation أإآٱ←ا، ى←ي، ة←ه")
check(J.words("اياد-عبدالحميد").map(\.key), ["اياد", "عبدالحميد"], "non-letters split words like the server")
check(J.words("هِنْد").map(\.key), ["هند"], "diacritics dropped")

// ٢) الانتقالات بعد auto (§٢-١)
let a = J.Candidate(id: UUID(), fullName: "اياد عبدالحميد حسن موسى محمدعلي حسن المحمدعلي")
let b = J.Candidate(id: UUID(), fullName: "احمد جاسم محمد يوسف حسن محمدعلي حسن المحمدعلي")
let c = J.Candidate(id: UUID(), fullName: "احمد جاسم محمد احمد سلمان محمدعلي حسن المحمدعلي")
let d = J.Candidate(id: UUID(), fullName: "احمد جاسم محمد علي")
func ok(_ r: [J.Candidate]) -> J.Outcome { .response(.init(status: .ok, results: r)) }
check(J.afterAuto(.response(.init(status: .shortQuery, results: []))), .search(.idle), "auto short_query → search (empty, no attempt)")
check(J.prefillsAfterAuto(.response(.init(status: .shortQuery, results: []))), false, "short_query → field empty")
check(J.afterAuto(ok([a])), .confirmOne(a), "auto 1 → «هل هذا هو الأب؟»")
check(J.afterAuto(ok([b, c])), .pickMany([b, c]), "auto 2 → «أيّهما الأب؟» (no preselection)")
check(J.afterAuto(ok([b, c, d])), .pickMany([b, c, d]), "auto 3 → pick among three")
check(J.afterAuto(ok([a, b, c, d])), .search(.tooMany), "4 results never shown")
check(J.afterAuto(ok([])), .search(.empty), "auto 0 → search prefilled, «لا توجد نتائج»")
check(J.prefillsAfterAuto(ok([])), true, "auto 0 → search prefilled with words 2–4")
check(J.afterAuto(.response(.init(status: .tooMany, results: []))), .search(.tooMany), "too_many → search «النتائج كثيرة»")
check(J.afterAuto(.failed(.error)), .search(.error), "error → search «تعذّر البحث» (retry re-runs auto)")
check(J.afterAuto(.failed(.rateLimited)), .missing(limited: true), "rate_limited → «بيانات الأب» + limit line")
check(J.afterAuto(.failed(.notAllowed)), .missing(limited: false), "not_allowed → «بيانات الأب» WITHOUT limit line (§٩-٤)")
check(J.failure(hint: "rate_limited"), .rateLimited, "hint rate_limited")
check(J.failure(hint: "rate_limited_global"), .rateLimited, "hint rate_limited_global = same limit line")
check(J.failure(hint: "not_allowed"), .notAllowed, "hint not_allowed")
check(J.failure(hint: nil), .error, "network / function not deployed → error")
check(J.failure(hint: "bad_mode"), .error, "unknown hint → error")

// ٣) الانتقالات بعد البحث
check(J.afterSearch(ok([a])), .search(.results([a])), "search 1 → result with radio")
check(J.afterSearch(ok([])), .search(.empty), "search 0 → «لا توجد نتائج»")
check(J.afterSearch(.response(.init(status: .tooMany, results: []))), .search(.tooMany), "search too_many")
check(J.afterSearch(.response(.init(status: .shortQuery, results: []))), .search(.needsFull), "server short_query → «يُكتب الاسم الكامل»")
check(J.afterSearch(.failed(.error)), .search(.error), "search error → retry")
check(J.afterSearch(.failed(.rateLimited)), .missing(limited: true), "search rate_limited → «بيانات الأب»")
check(J.afterSearch(.failed(.notAllowed)), .missing(limited: false), "search not_allowed → «بيانات الأب» without the line")

// ٤) حقول الطلب (`father_fields`) — قبل `|family_signup:1`
for f in json["father_fields"] as? [[String: Any]] ?? [] {
    let pick = J.Pick(rawValue: f["pick"] as? String ?? "") ?? .legacy
    let choice: J.FatherChoice
    if pick == .missing {
        choice = J.missing(name: f["missing"] as? String ?? "", deceased: f["deceased"] as? Bool ?? false)
    } else {
        choice = J.chosen(.init(id: UUID(uuidString: f["father_id"] as? String ?? "")!, fullName: f["father_name"] as? String ?? ""),
                          pick: pick)
    }
    let want = f["text"] as? String ?? ""
    check(J.fatherFields(choice), want, "fields \(pick.rawValue): \(want.prefix(48))…")
    check(J.parseFatherFields(details: "طلب|" + want.dropFirst() + "|family_signup:1"), choice.pick == .missing ? choice
          : J.FatherChoice(pick: pick, fatherId: choice.fatherId, fatherName: choice.fatherName), "round trip \(pick.rawValue)")
}
check(J.fatherFields(J.FatherChoice(pick: .legacy, fatherId: UUID())), "", "app never writes legacy")
check(J.fatherFields(J.missing(name: "  ", deceased: true)), "", "empty missing name writes nothing")

// ٥) القراءة (`father_parse`) ومربّع الإدارة
for p in json["father_parse"] as? [[String: Any]] ?? [] {
    let details = p["details"] as? String ?? ""
    let got = J.parseFatherFields(details: details)
    guard let want = p["expect"] as? [String: Any] else {
        check(got == nil, true, "no father fields → nil: \(details.prefix(40))")
        check(J.adminFather(got), .none, "admin: no father → «اختيار الأب»")
        continue
    }
    let label = (want["pick"] as? String ?? "?")
    check(got?.pick.rawValue, want["pick"] as? String, "parse pick \(label)")
    check(got?.fatherId, (want["father_id"] as? String).flatMap(UUID.init(uuidString:)), "parse father_id \(label) (case-insensitive)")
    check(got?.fatherName, want["father_name"] as? String, "parse father_name \(label)")
    check(got?.missingName, want["missing"] as? String, "parse father_missing \(label)")
    check(got?.deceased ?? false, want["deceased"] as? Bool ?? false, "parse father_deceased \(label)")
    let admin = J.adminFather(got)
    let kind: String
    switch admin {
    case .none: kind = "none"
    case .chosen: kind = "chosen"
    case .missing: kind = "missing"
    }
    check(kind, want["admin"] as? String ?? "", "admin box for \(label)")
}
let invalid = J.parseFatherFields(details: "x|father_id:6ea5f129-3b1c-4e8a-9d2f-0a1b2c3d4e5f|father_pick:legacy_invalid")
check(J.effectiveFatherId(invalid), nil, "legacy_invalid: the old father id is ignored (starts «اختيار الأب»)")
check(J.adminFather(J.missing(name: "اياد عبدالحميد حسن", deceased: true)), .missing(name: "اياد عبدالحميد حسن", deceased: true),
      "missing father shows the typed name + «متوفى»")

// ٦) حروف كبيرة وصغيرة
for v in json["case_variants"] as? [[String: String]] ?? [] {
    check(UUID(uuidString: v["a"] ?? ""), UUID(uuidString: v["b"] ?? ""), "uppercase = lowercase id")
    let upper = J.FatherChoice(pick: .auto, fatherId: UUID(uuidString: v["a"] ?? ""), fatherName: "س")
    check(J.fatherFields(upper).contains(v["b"] ?? "-"), true, "fields always written lowercase")
}

// ٧) النقاط
for dv in json["dots"] as? [[String: Any]] ?? [] {
    let origin: J.Origin? = (dv["origin"] as? String).flatMap { $0 == "family" ? .family : $0 == "outside" ? .outside : nil }
    let gender = dv["gender"] as? String ?? ""
    let want = dv["expect"] as? [String] ?? []
    check(J.steps(origin: origin, gender: gender).map { "\($0)" }, want, "dots \(dv["origin"] ?? "nil")/\(gender): \(want.count)")
}
check(J.dotIndex(.father, origin: .family, gender: "female"), 2, "father = dot 3 of 4")
check(J.dotIndex(.waiting, origin: .family, gender: "female"), 3, "waiting = last of 4")
check(J.dotIndex(.waiting, origin: .family, gender: "male"), 2, "waiting = last of 3 (male unchanged)")
check(J.dotIndex(.form, origin: .family, gender: ""), 1, "form before choosing «أنثى» = dot 2 of 3")
check(J.waitingSteps(details: "x|father_id:6ea5f129-3b1c-4e8a-9d2f-0a1b2c3d4e5f|father_pick:search|family_signup:1").count, 4,
      "waiting: her request has father_pick → 4 dots")
check(J.waitingSteps(details: "x|father_missing:اياد عبدالحميد حسن|father_pick:missing").count, 4, "missing father → 4 dots")
check(J.waitingSteps(details: "x|family_signup:1").count, 3, "male / old request → 3 dots")
check(J.waitingSteps(details: "x|father_id:6ea5f129-3b1c-4e8a-9d2f-0a1b2c3d4e5f|father_pick:legacy").count, 3, "legacy (old app) → 3 dots")

// ٨) «بيانات الأب» و«الأب من خارج العائلة»
check(J.missingNameValid("اياد عبدالحميد حسن موسى"), true, "four parts ok")
check(J.missingNameValid("اياد عبد الحميد حسن"), true, "«عبد الحميد» one part → still three")
check(J.missingNameValid("اياد عبدالحميد"), false, "two parts → «يُرجى كتابة اسم الأب كاملاً.»")
check(J.missingNameValid("اياد - عبدالحميد ."), false, "symbols are not parts (NameUnits)")
check(J.missingNameValid(String(repeating: "ا", count: 40) + " " + String(repeating: "ب", count: 40) + " " + String(repeating: "ت", count: 40)),
      false, "over 120 characters")
check(J.missingNameError(""), nil, "empty → no error line")
check(J.missingNameError("اياد"), "يُرجى كتابة اسم الأب كاملاً.", "short → error line")
check(J.outsideCarryName("فاطمة اياد عبدالحميد حسن", families: []), "فاطمة اياد عبدالحميد", "س٩: first three parts of her name")
check(J.outsideCarryName("فاطمة اياد عبد الحميد حسن المحمدعلي", families: []), "فاطمة اياد عبد الحميد", "«عبد الحميد» one part, family dropped")
check(J.isDaughterFamily(origin: .family, gender: "female"), true, "female + family = father step")
check(J.isDaughterFamily(origin: .family, gender: "male"), false, "male unchanged")
check(J.isDaughterFamily(origin: .outside, gender: "female"), false, "outside unchanged")

// ٩) مربّع الإدارة: الأب الذي اختارته
let fw = J.fatherWords(father: "اياد عبدالحميد حسن موسى محمدعلي", applicant: "فاطمة اياد عبدالحميد حسن", families: [])
check(fw.map(\.matches), [true, true, true, false, false], "father words 1–3 green against her words 2–4")
check(J.fatherAndGrandfatherMatch(father: "اياد عبدالحميد حسن", applicant: "فاطمة اياد عبد الحميد حسن", families: []), true,
      "«الأب والجد مطابقان»")
check(J.fatherAndGrandfatherMatch(father: "اياد سالم حسن", applicant: "فاطمة اياد عبدالحميد حسن", families: []), false,
      "grandfather differs")
check(J.daughtersCount(1, sameName: 1), "بنت واحدة", "«بنت واحدة»")
check(J.daughtersCount(2, sameName: 2), "اسمان متطابقان", "«اسمان متطابقان»")
check(J.resultsCaption(1), "نتيجة واحدة · تظهر حتى 3 أسماء فقط", "results caption 1")
check(J.resultsCaption(2), "نتيجتان · تظهر حتى 3 أسماء فقط", "results caption 2")
check(J.manyTail(2), " — اسمان مطابقان.", "two matches tail")
check(J.notAmong(2), "الأب ليس منهما", "«الأب ليس منهما»")

// ١٠) النصوص — حرفياً من screens.js
check(J.Ar.confirmTitle, "هل هذا هو الأب؟", "01 title")
check(J.Ar.yesSend, "نعم، أرسل الطلب", "01 yes")
check(J.Ar.searchMyself, "لا، أبحث بنفسي", "01 search myself")
check(J.Ar.notInTree, "الأب غير موجود في الشجرة", "01 link")
check(J.Ar.adminConfirms, "تؤكّد الإدارة الربط", "shield line")
check(J.Ar.searchTitle, "البحث عن الأب", "01a title")
check(J.Ar.searchSub, "يُرجى كتابة اسم الأب كاملاً، ثم اختياره.", "01a sub")
check(J.Ar.limitLine, "يُكتب الاسم الكامل · عدد محاولات البحث محدود", "limit line")
check(J.Ar.missingTitle, "بيانات الأب", "01b title")
check(J.Ar.missingSub, "الأب غير موجود في الشجرة؟ تضيفه الإدارة، ثم تربطك به.", "01b sub")
check(J.Ar.missingHint, "يُكتب كما هو، ولا يُضاف إليه شيء تلقائياً.", "01b hint")
check(J.Ar.outsideHint, "تنتقلين إلى «الأم من العائلة» (بنت بنت).", "01b outside hint")
check(J.Ar.afterNote, "بعدها: تأكيد الأب، ثم الإرسال.", "00 note")
check(J.Ar.noResultsBody, "تأكّدي من كتابة الاسم كاملاً، أو أرسلي اسم الأب للإدارة.", "s2 body")
check(J.Ar.searchFailedBody, "تحقّقي من الاتصال، ثم أعيدي المحاولة.", "s4 body")
let samples = (try? String(contentsOfFile: NSHomeDirectory() + "/Developer/reports/app-review/daughter-onboarding/screens.js", encoding: .utf8)) ?? ""
if !samples.isEmpty {
    for t in [J.Ar.confirmTitle, J.Ar.yesSend, J.Ar.searchMyself, J.Ar.notInTree, J.Ar.adminConfirms, J.Ar.whichOfTwo, J.Ar.pickFirst,
              J.Ar.notAmongTwo, J.Ar.searchTitle, J.Ar.searchSub, J.Ar.limitLine, J.Ar.resultsOne.replacingOccurrences(of: "3", with: "<span class=\"num\">3</span>"),
              J.Ar.searching, J.Ar.noResults, J.Ar.noResultsBody, J.Ar.searchFailed, J.Ar.searchFailedBody, J.Ar.retry,
              J.Ar.missingTitle, J.Ar.missingSub, J.Ar.missingHint, J.Ar.fatherDeceased, J.Ar.outsideFather, J.Ar.outsideHint,
              J.Ar.afterNote, J.Ar.chosenFather, J.Ar.changeFather, J.Ar.fatherGrandMatch, J.Ar.nameMatches, J.Ar.noAccount,
              J.Ar.hasLoginLocked, J.Ar.twinsWarning, J.Ar.noHusband, J.Ar.manualSearch, J.Ar.manualHeader, J.Ar.noneYet,
              J.Ar.noneAvailable, J.Ar.pickRight, J.Ar.confirmLink, J.Ar.newDaughterInstead, J.Ar.oneDaughter, J.Ar.twoSame] {
        check(samples.contains(t), true, "text in the approved sample: \(t)")
    }
}
// «تعديل الطلب» (`set_my_join_father`): أي رفض يظهر لها ولا يكمل كأنه نجح
check(J.editFailure(hint: "request_in_review", serverMessage: nil), "الطلب قيد المراجعة لدى الإدارة — لا يُعدَّل الآن.", "edit: in review")
check(J.editFailure(hint: "rate_limited", serverMessage: nil), J.Ar.rateLimited, "edit: search limit")
check(J.editFailure(hint: "rate_limited_global", serverMessage: nil), J.Ar.rateLimited, "edit: global limit")
check(J.editFailure(hint: "request_not_found", serverMessage: "الطلب غير موجود"), J.Ar.requestNotFound, "edit: request not found")
check(J.editFailure(hint: "bad_father", serverMessage: nil), J.Ar.badFather, "edit: bad father")
check(J.editFailure(hint: "not_female", serverMessage: "not_female"), J.Ar.editFailed, "edit: English code text never shown")
check(J.editFailure(hint: nil, serverMessage: nil), J.Ar.editFailed, "edit: network → general message (still stops)")
let banned = ["أبوك", "أباك", "أبيك", "أمك", "والدي", "والدتي", "الوالد", "الوالدة"]
for t in J.Ar.all {
    for w in banned where t.contains(w) { check(t, "", "no «\(w)» in «\(t)»") }
}
check(J.Ar.all.allSatisfy { !$0.contains("عمر") && !$0.contains("سنة") }, true, "no age in member texts")

print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
