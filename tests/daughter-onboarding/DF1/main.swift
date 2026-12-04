// فحص «أكمل بيانات أسرتك» (Components/Shared/DaughterFamilyRules.swift) — مواصفة daughter-onboarding §٦-٢ (DF1).
// بلا محاكي، يُشغَّل من جذر المستودع (يقرأ tests/daughter-onboarding/vectors.json وملفات المصدر):
//   xcrun swiftc -D ADMIN_LOGIC_TEST -o /private/tmp/claude-501/df1-logic \
//     FamilyTreeV2/FamilyTreeV2/Core/ArabicTextNormalizer.swift FamilyTreeV2/FamilyTreeV2/Core/NameSearch.swift \
//     FamilyTreeV2/FamilyTreeV2/Components/Shared/DSMotionRules.swift \
//     FamilyTreeV2/FamilyTreeV2/Components/Shared/NameUnits.swift \
//     FamilyTreeV2/FamilyTreeV2/Components/Shared/SignupOriginRules.swift \
//     FamilyTreeV2/FamilyTreeV2/Components/Shared/DaughterJoinRules.swift \
//     FamilyTreeV2/FamilyTreeV2/Components/Shared/DaughterFamilyRules.swift tests/daughter-onboarding/DF1/main.swift \
//     && /private/tmp/claude-501/df1-logic
//
// ما يُفحص: الخطوات من السيرفر و«غير متزوجة» تُسقط «الأبناء» (إلا مع زوج مسجّل) والمسار القصير بلا عمر · «التالي» لكل خطوة
// (`draft_ready`) · الزوج/الأم المسجّلان · «هل هي …؟» · التقدّم و«توقّفتِ عند» · البطاقتان بعد الإرسال والرفض (س٥، س٦، س١٤) ·
// الترميز = JSON §١-٦ حرفياً (ومنه `marital: null` والمعرّفات الصغيرة) · قراءة ردّ السيرفر · صفوف المراجعة · النصوص من العيّنة.
import Foundation

var failures = 0
func check<T: Equatable>(_ got: T, _ want: T, _ label: String) {
    if got == want { print("PASS \(label)") } else { print("FAIL \(label): got \(got) want \(want)"); failures += 1 }
}

typealias R = DaughterFamilyRules
let root = FileManager.default.currentDirectoryPath
guard let data = FileManager.default.contents(atPath: root + "/tests/daughter-onboarding/vectors.json"),
      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
    print("FAIL vectors.json missing or unreadable (run from the repo root)")
    exit(1)
}

func decodeDraft(_ obj: Any?) -> R.Draft? {
    guard let obj, let d = try? JSONSerialization.data(withJSONObject: obj) else { return nil }
    return try? JSONDecoder().decode(R.Draft.self, from: d)
}
func steps(_ raw: [String]) -> [R.Step] { raw.compactMap(R.Step.init(rawValue:)) }

// ١) الخطوات (`draft`)
let draftVectors = json["draft"] as? [[String: Any]] ?? []
check(draftVectors.isEmpty, false, "draft vectors present")
for v in draftVectors {
    let name = v["name"] as? String ?? ""
    guard let d = decodeDraft(v["draft"]) else { check(false, true, "decode draft «\(name)»"); continue }
    let got = R.steps(server: steps(v["server_steps"] as? [String] ?? []), marital: d.marital,
                      registeredHusband: v["registered_husband"] as? Bool ?? false)
    check(got.map(\.rawValue), v["expect_steps"] as? [String] ?? [], "steps «\(name)»")
}
check(R.isShort([.mother, .review]), true, "short path = no marriage step (no age anywhere)")
check(R.isShort(R.fullSteps), false, "adult path")
check(R.next(after: .intro, in: R.fullSteps), .mother, "intro → mother")
check(R.next(after: .marriage, in: [.mother, .marriage, .review]), .review, "single: marriage → review")
check(R.previous(before: .mother, in: R.fullSteps), nil, "mother back → intro")
check(R.previous(before: .review, in: [.mother, .marriage, .review]), .marriage, "review back (single) → marriage")

// ٢) «التالي» (`draft_ready`)
let ready = json["draft_ready"] as? [[String: Any]] ?? []
check(ready.isEmpty, false, "draft_ready vectors present")
for v in ready {
    let step = R.Step(rawValue: v["step"] as? String ?? "") ?? .intro
    guard let d = decodeDraft(v["draft"]) else { check(false, true, "decode ready draft"); continue }
    let got = R.canNext(step, draft: d, registeredMother: false, registeredHusband: false, motherAsking: false, today: "2026-12-02")
    let desc = String(data: (try? JSONSerialization.data(withJSONObject: v["draft"] ?? [:])) ?? Data(), encoding: .utf8) ?? ""
    check(got, v["expect"] as? Bool ?? false, "canNext \(step.rawValue) \(desc)")
}
check(R.motherReady(nil, registered: true), true, "registered mother → Next enabled, no item")
check(R.motherReady(R.Mother(source: .fatherWife, womanId: "x"), registered: false, asking: true), false,
      "«هل هي …؟» open → Next waits")
check(R.marriageReady(R.Draft(), registeredHusband: true), true, "registered husband → no tiles needed")
check(R.canNext(.review, draft: R.Draft(), registeredMother: false, registeredHusband: false, motherAsking: false, today: "2026-12-02"),
      true, "review always sendable")

// ٣) «هل هي …؟»
let sabah = R.Person(id: UUID(), fullName: "صباح المدني", outside: true)
check(R.wifeMatch(typed: "صباح المدني", wives: [sabah])?.id, sabah.id, "typed = father's wife → ask")
check(R.wifeMatch(typed: "صباح المدنى", wives: [sabah])?.id, sabah.id, "ى = ي (server normalisation)")
check(R.wifeMatch(typed: "صباح", wives: [sabah]) == nil, true, "one word → no ask")
check(R.wifeMatch(typed: "منى الخالد", wives: [sabah]) == nil, true, "different name → no ask")
check(R.outsideNameState("منى الخالد"), .incomplete, "«منى الخالد» incomplete (2 parts)")
check(R.outsideNameState("حسن حسين الموسى"), .complete, "three parts complete")
check(R.outsideNameState("   "), .empty, "blank = empty")
check(R.outsideNameState(String(repeating: "ا ", count: 70)), .tooLong, "over 120 = too long")

// ٤) الترميز = §١-٦
var dr = R.Draft()
check(String(data: try! JSONEncoder().encode(dr), encoding: .utf8)!.contains("\"marital\":null"), true, "empty draft writes marital: null")
dr.mother = R.Mother(source: .fatherWife, womanId: "11111111-2222-4333-8444-555555555555")
dr.marital = .married
var m1 = R.Marriage(key: "m1", source: .family)
m1.manId = "6EA5F129-3B1C-4E8A-9D2F-0A1B2C3D4E60"
m1.childrenExisting = ["6EA5F129-3B1C-4E8A-9D2F-0A1B2C3D4E62"]
m1.childrenNew = [R.NewChild(key: "c1", firstName: "  يوسف ", gender: .male, birth: "2022-05-01"), R.NewChild(key: "c2")]
dr.marriages = [m1]
let clean = R.cleaned(dr)
let enc = try! JSONSerialization.jsonObject(with: try! JSONEncoder().encode(clean)) as! [String: Any]
let em = (enc["marriages"] as! [[String: Any]])[0]
check(Set(enc.keys), ["v", "mother", "marital", "marriages"], "draft keys = §1-6")
check(Set(em.keys), ["key", "source", "man_id", "deceased", "visible", "children_none", "children_existing", "children_new",
                     "children_visible"], "marriage keys = §1-6 (name omitted when nil)")
check(em["man_id"] as? String, "6ea5f129-3b1c-4e8a-9d2f-0a1b2c3d4e60", "ids sent lowercase")
check(em["children_existing"] as? [String], ["6ea5f129-3b1c-4e8a-9d2f-0a1b2c3d4e62"], "existing ids lowercase")
let kids = em["children_new"] as! [[String: Any]]
check(kids.count, 1, "blank child row dropped on save")
check(kids[0]["first_name"] as? String, "يوسف", "child name tidied")
check(Set(kids[0].keys), ["key", "first_name", "gender", "birth", "deceased"], "child keys = §1-6")
check((enc["mother"] as! [String: Any])["source"] as? String, "father_wife", "mother source raw value")
check(decodeDraft(enc) == clean, true, "round trip")
check(em["visible"] as? Bool, true, "default «ظاهر لأفراد العائلة» (س١٥)")
var single = clean
single.marital = .single
check(R.cleaned(single).marriages.isEmpty, true, "single → marriages = [] (except registered)")
var none = clean
none.marriages[0].childrenNone = true
check(R.cleaned(none).marriages[0].childrenExisting.isEmpty && R.cleaned(none).marriages[0].childrenNew.isEmpty, true,
      "«لا يوجد أبناء» clears children")
check(R.nextChildKey(R.Marriage(key: "m1", source: .outside)), "c1", "first child key c1")
var gap = R.Marriage(key: "m1", source: .outside)
gap.childrenNew = [R.NewChild(key: "c1"), R.NewChild(key: "c3")]
check(R.nextChildKey(gap), "c2", "child key fills the gap, unique")
let switched = R.firstMarriage(clean, source: .outside)
check(switched.manId == nil && switched.childrenExisting.isEmpty && switched.source == .outside, true,
      "switching husband origin clears the tree picks")

// ٥) ردّ السيرفر `my_daughter_family()`
let serverJSON = """
{"status":"open","steps":["mother","marriage","children","review"],"step":"children",
 "draft":{"v":1,"mother":{"source":"father_wife","woman_id":"11111111-2222-4333-8444-555555555555"},"marital":"married",
          "marriages":[{"key":"m1","source":"family","man_id":"6ea5f129-3b1c-4e8a-9d2f-0a1b2c3d4e60"}]},
 "updated_at":"2026-12-02T10:00:00+00:00","request_id":null,"reject_reason":null,"ask":null,"edits_left":5,
 "me":{"node_id":"6ea5f129-3b1c-4e8a-9d2f-0a1b2c3d4e70","first_name":"فاطمة","full_name":"فاطمة اياد عبدالحميد حسن"},
 "father":{"id":"6ea5f129-3b1c-4e8a-9d2f-0a1b2c3d4e71","full_name":"اياد عبدالحميد حسن موسى محمدعلي حسن المحمدعلي","short":"اياد عبدالحميد حسن"},
 "father_wives":[{"id":"11111111-2222-4333-8444-555555555555","full_name":"صباح المدني","is_outside_family":true}],
 "registered":{"mother":null,"husband":null,"other_marriages":[]},"other_marriages":false,"unknown_field":1}
"""
let st = try? JSONDecoder().decode(R.State.self, from: Data(serverJSON.utf8))
check(st != nil, true, "server state decodes (unknown fields ignored)")
if var s = st {
    check(s.steps, R.fullSteps, "server steps")
    check(s.draft.marriages.first?.manId, "6ea5f129-3b1c-4e8a-9d2f-0a1b2c3d4e60", "draft from server")
    check(s.fatherWives.first?.outside, true, "father wife outside flag")
    check(s.started, true, "saved step after intro = started")
    check(s.otherMarriages, false, "server other_marriages = false")
    check(R.showsOtherMarriage(serverAllows: s.otherMarriages), false, "«إضافة زواج آخر» hidden (server off)")
    check(R.showsOtherMarriage(serverAllows: true), false, "«إضافة زواج آخر» hidden while the owner postpones (س١)")
    let p = R.progress(saved: s.step, steps: s.steps)
    check(p, R.Progress(done: 2, total: 4, at: .children), "«2 من 4» stopped at children (j16/08)")
    check(R.countText(p), "2 من 4", "count text")
    check(R.stoppedLine(s), "توقّفتِ عند «الأبناء»", "«توقّفتِ عند «الأبناء»»")
    check(R.card(s), .draft(p), "open → draft card")
    check(R.showsHomeCard(s, hiddenThisLaunch: false, sees: true), true, "home card before sending")
    check(R.showsHomeCard(s, hiddenThisLaunch: true, sees: true), false, "«لاحقاً» hides until next launch (س١٤)")
    check(R.showsHomeCard(s, hiddenThisLaunch: false, sees: false), false, "«عائلتي» locked for her category → no card")
    check(R.showsProfileCard(s, sees: true), true, "profile card in place of «الأسرة»")
    // تبدّلت إلى «غير متزوجة» بعد الحفظ عند «الأبناء» ← المراجعة
    s.draft.marital = .single
    check(R.progress(saved: .children, steps: s.steps).at, .review, "children dropped → resumes at review")
    s.draft.marital = .married
    s.status = .submitted
    check(R.card(s), .pending, "after «إرسال للإدارة» → «قيد المراجعة» (س٥)")
    check(R.showsHomeCard(s, hiddenThisLaunch: false, sees: true), false, "home card disappears after sending (س٥)")
    check(R.showsProfileCard(s, sees: true), true, "profile card stays until the decision")
    s.status = .rejected
    s.rejectReason = "الاسم غير واضح"
    check(R.card(s), .rejected(reason: "الاسم غير واضح"), "full reject → card returns with the reason (س٦)")
    check(R.showsHomeCard(s, hiddenThisLaunch: false, sees: true), true, "rejected → home card returns")
    s.status = .infoRequested
    s.ask = R.Ask(fields: ["mother", "marriage"], note: nil)
    check(R.card(s), .infoRequested(steps: ["الأم", "الزواج"], note: nil), "info requested → step names")
    check(R.askEntry(s), .mother, "opens on the first asked step")
    s.ask = R.Ask(fields: [], note: nil)
    check(R.askEntry(s), .review, "no asked step → review")
    s.status = .done
    check(R.card(s), nil, "decided → normal «الأسرة» returns")
    check(R.showsProfileCard(s, sees: true), false, "done → no profile card")
}
check(R.card(nil), nil, "null from server → no card")
check(R.showsHomeCard(nil, hiddenThisLaunch: false, sees: true), false, "feature off (null) → no home card, no error")
check(R.showsProfileCard(nil, sees: true), false, "feature off (null) → normal «الأسرة»")
let noOther = try? JSONDecoder().decode(R.State.self, from: Data(#"{"status":"open","steps":["mother","review"]}"#.utf8))
check(noOther?.otherMarriages, false, "other_marriages absent → off")
check(noOther?.draft.isEmpty, true, "no draft → empty draft")
var young = R.State(status: .open, serverSteps: [.mother, .review], step: .intro, draft: R.Draft())
check(R.stoppedLine(young), "خطوتان فقط", "short path line «خطوتان فقط» (08b)")
young.step = .review
check(R.countText(R.progress(saved: young.step, steps: young.steps)), "1 من 2", "short path «1 من 2»")
let fresh = R.State(status: .open, serverSteps: R.fullSteps, step: .intro, draft: R.Draft())
check(R.stoppedLine(fresh), "أربع خطوات قصيرة", "before any progress «أربع خطوات قصيرة»")
check(R.progress(saved: .intro, steps: R.fullSteps).at, .mother, "intro resolves to mother")
let kidsJSON = #"[{"id":"6ea5f129-3b1c-4e8a-9d2f-0a1b2c3d4e62","gender":"female","first_name":"نورة","birth_year":null,"deceased":false,"mother":"other"}]"#
let tk = try? JSONDecoder().decode([R.TreeChild].self, from: Data(kidsJSON.utf8))
check(tk?.first?.birthYear == nil && tk?.first?.hasOtherMother == true, true, "hidden birth → no year; other mother → disabled")
check(R.sameId("6EA5F129-3B1C-4E8A-9D2F-0A1B2C3D4E62", UUID(uuidString: "6ea5f129-3b1c-4e8a-9d2f-0a1b2c3d4e62")), true,
      "upper/lower ids compare equal")

// ٦) المراجعة (٠٦)
let husbandId = UUID(uuidString: "6ea5f129-3b1c-4e8a-9d2f-0a1b2c3d4e60")!
let k1 = UUID(uuidString: "6ea5f129-3b1c-4e8a-9d2f-0a1b2c3d4e62")!
let k2 = UUID(uuidString: "6ea5f129-3b1c-4e8a-9d2f-0a1b2c3d4e63")!
var rs = st ?? fresh
rs.draft.marriages = [{ var m = R.Marriage(key: "m1", source: .family); m.manId = R.idText(husbandId)
    m.childrenExisting = [R.idText(k1), R.idText(k2)]
    m.childrenNew = [R.NewChild(key: "c1", firstName: "يوسف", gender: .male, birth: "2022-05-01")]; return m }()]
rs.draft.marital = .married
let rows = R.reviewRows(rs, husbandPicked: "سالم أحمد يوسف حسن المحمدعلي",
                        children: [R.TreeChild(id: k1, gender: .male, firstName: "عبدالله", birthYear: 2016),
                                   R.TreeChild(id: k2, gender: .female, firstName: "نورة", birthYear: 2019)],
                        motherFatherName: nil)
check(rows.map(\.label), ["الأب", "الأم", "الزوج", "الأبناء"], "review rows (06)")
check(rows[0].lines[0], R.ReviewLine(value: "اياد عبدالحميد حسن موسى…", sub: "من التسجيل", linked: true), "father linked ✓ · from signup")
check(rows[0].edit, nil, "father not editable")
check(rows[1].lines[0], R.ReviewLine(value: "صباح المدني", sub: "زوجة الأب في الشجرة"), "mother = father's wife")
check(rows[2].lines[0], R.ReviewLine(value: "سالم أحمد يوسف حسن المحمدعلي", sub: "من العائلة · على قيد الحياة · ظاهر"), "husband line")
check(rows[3].lines, [R.ReviewLine(value: "عبدالله · نورة", sub: "من الشجرة تحت سالم"),
                      R.ReviewLine(value: "يوسف · ذكر · 1/5/2022", sub: "جديد — «إضافة ابن» تحت سالم")], "children lines")
check(rows.map(\.edit), [nil, .mother, .marriage, .children], "«تعديل» goes back to each step")
var rsSingle = rs
rsSingle.draft.marital = .single
check(R.reviewRows(rsSingle, husbandPicked: nil, children: [], motherFatherName: nil).last?.lines.first?.value, "غير متزوجة",
      "single → «الزواج: غير متزوجة», no children row")
var rsYoung = rs
rsYoung.serverSteps = [.mother, .review]
check(R.reviewRows(rsYoung, husbandPicked: nil, children: [], motherFatherName: nil).map(\.label), ["الأب", "الأم"],
      "short path review: father + mother only")
var rsReg = rs
rsReg.registered = R.Registered(mother: R.Person(id: UUID(), fullName: "صباح المدني"),
                                husband: R.Person(id: husbandId, fullName: "سالم أحمد يوسف حسن المحمدعلي"))
let regRows = R.reviewRows(rsReg, husbandPicked: nil, children: [], motherFatherName: nil)
check(regRows[1].lines[0].sub, "مسجّلة في الشجرة", "registered mother locked")
check(regRows[1].edit, nil, "registered mother not editable")
check(regRows[2].edit, nil, "registered husband not editable")
var famMother = rs
famMother.draft.mother = R.Mother(source: .familyNew, fatherId: "x", firstName: "منيرة")
check(R.reviewRows(famMother, husbandPicked: nil, children: [], motherFatherName: "أحمد زيد حسن علي المحمدعلي")[1].lines[0],
      R.ReviewLine(value: "منيرة", sub: "من العائلة · بنت أحمد زيد حسن"), "mother from the family line")
check(R.cardRowSub(.marriage, state: rs, done: true, husbandPicked: "سالم أحمد يوسف حسن المحمدعلي", children: []),
      "سالم أحمد يوسف", "profile card row: husband short name")
check(R.cardRowSub(.children, state: rs, done: false, husbandPicked: nil, children: []), "لم تكتمل", "not done → «لم تكتمل»")
check(R.cardRowTitle(.review), "المراجعة والإرسال", "last card row title")

let regH = R.Person(id: husbandId, fullName: "سالم أحمد يوسف حسن المحمدعلي")
let withReg = R.withRegisteredHusband(R.Draft(), regH)
check(withReg.marital == .married && withReg.marriages.first?.source == .registered
      && R.sameId(withReg.marriages.first?.manId, husbandId), true, "registered husband → married + registered m1")
check(R.withRegisteredHusband(withReg, regH), withReg, "registered husband rule is stable")

// بعد إعادة فتح التطبيق: أبناؤه المختارون قبل وصول أسمائهم — عددهم لا «لا يوجد أبناء» (§٩)
var picks = R.Marriage(key: "m1", source: .family)
picks.manId = R.idText(husbandId)
picks.childrenExisting = [R.idText(k1), R.idText(k2)]
check(R.treePicks(picks, children: []), "2 من الشجرة", "names not loaded yet → count")
check(R.treePicks(picks, children: [R.TreeChild(id: k1, gender: .male, firstName: "عبدالله", birthYear: 2016),
                                    R.TreeChild(id: k2, gender: .female, firstName: "نورة", birthYear: 2019)]), "عبدالله · نورة",
      "names loaded → names")
var rsKids = rs
rsKids.draft.marriages[0].childrenNew = []
check(R.cardRowSub(.children, state: rsKids, done: true, husbandPicked: nil, children: []), "2 من الشجرة",
      "profile card after relaunch: count, not «لا يوجد أبناء»")
check(R.reviewRows(rsKids, husbandPicked: nil, children: [], motherFatherName: nil).last?.lines.first?.value, "2 من الشجرة",
      "review after relaunch: count, not «لا يوجد أبناء»")
// الزوج المسجّل من خارج العائلة (`registered.husband.family = false`) — §١٣
let regOutJSON = #"{"status":"open","steps":["mother","marriage","children","review"],"step":"children","draft":{"v":1},"registered":{"husband":{"id":"6ea5f129-3b1c-4e8a-9d2f-0a1b2c3d4e60","full_name":"حسن حسين الموسى","family":false,"deceased":false}}}"#
if var ro = try? JSONDecoder().decode(R.State.self, from: Data(regOutJSON.utf8)) {
    check(ro.registeredHusbandOutside, true, "registered husband family=false → outside")
    ro.draft = R.withRegisteredHusband(ro.draft, ro.registered.husband)
    ro.draft.marriages[0].childrenNew = [R.NewChild(key: "c1", firstName: "سارة", gender: .female)]
    check(R.reviewRows(ro, husbandPicked: nil, children: [], motherFatherName: nil).last?.lines.first?.sub, "جديد — تحتك في شجرة النساء",
          "registered outside husband: new children under her in the women's tree")
} else { check(false, true, "registered outside state decodes") }

// ٧) قرارات المالك (سطر لكل قرار)
check(R.allowsOtherMarriage, false, "س١ «إضافة زواج آخر» postponed")
check(R.showsSignOut, false, "س٨ no sign-out in the completion shell")
check(R.homeCardWhilePending, false, "س٥ home card hidden after sending")
check(R.laterHidesUntilRelaunch, true, "س١٤ «لاحقاً» until next launch")
check(R.defaultVisible, true, "س١٥ default visible")
check(R.locksRegistered, true, "س٣ registered items locked")

// ٨) رسائل السيرفر
check(R.message(hint: "resubmit_limit", serverMessage: nil), "تم بلوغ الحد الأقصى للمحاولات — يُرجى التواصل مع الإدارة.", "resubmit_limit")
check(R.message(hint: "daughter_family_edit_limit", serverMessage: nil),
      "تم بلوغ الحد الأقصى لتعديل الطلب — يُرجى انتظار مراجعة الإدارة.", "edit limit")
check(R.message(hint: "name_needs_three_parts", serverMessage: "نص السيرفر"), "نص السيرفر", "server text for name_needs_three_parts")
check(R.message(hint: "child_has_mother", serverMessage: nil), "أمّه مسجّلة في الشجرة.", "child_has_mother")
check(R.message(hint: nil, serverMessage: nil), "تعذّر الإرسال. يُرجى المحاولة مرة أخرى.", "network / not deployed")
check(R.message(hint: "family_cycle", serverMessage: "لا يصحّ هذا الاختيار — هو منها."), "لا يصحّ هذا الاختيار — هو منها.",
      "unknown hint → the server's formal Arabic text (§١٠)")
check(R.message(hint: "x", serverMessage: "Could not find the function public.submit_daughter_family"),
      "تعذّر الإرسال. يُرجى المحاولة مرة أخرى.", "English Postgres text never shown")
check(R.arabicText("  "), nil, "blank → nil")

// ٩) النصوص من العيّنة حرفياً، رسمية بلا «الوالد/الوالدة» ولا عمر
let samples = (try? String(contentsOfFile: NSHomeDirectory() + "/Developer/reports/app-review/daughter-onboarding/screens.js", encoding: .utf8)) ?? ""
if !samples.isEmpty {
    let A = R.Ar.self
    for t in [A.introTitle, A.introSub, A.introMotherSub, A.introMarriageSub, A.introChildrenSub, A.introReview, A.introReviewSub,
              A.draftNote, A.start, A.later, A.savedDraft, A.motherTitle, A.wifeOutside, A.notInList, A.typeMother, A.fromFamily,
              A.fromOutside, A.threeName, A.nameIncomplete, A.nameComplete, A.deceasedFemale, A.herFatherFromTree, A.fromFamilyTree,
              A.change, A.motherFirstName, A.adminSearchesDaughters, A.yesItsHer, A.noSomeoneElse, A.married, A.single, A.husband,
              A.hisStatus, A.alive, A.deceasedMale, A.showHusband, A.visibleFamily, A.visibleFamilySub, A.hiddenOption,
              A.hiddenOptionSub, A.addOtherMarriage, A.yourChildren, A.children, A.noChildrenFromHim, A.notInTreeKids, A.firstName,
              A.male, A.female, A.noDate, A.addChild, A.addSonHint("سالم"), A.skipNone, A.visibleInWomenTree, A.reviewTitle,
              A.fromSignup, A.fatherWifeInTree, A.fromTreeUnder("سالم"), A.edit, A.sendToAdmin, A.sentTitle, A.underReview,
              A.sentSub, A.whatNext, A.next1, A.next2, A.editData, A.goToApp, A.editWhilePending, A.homeTitle, A.completeNow,
              A.laterShort, A.completeYourData, A.twoStepsOnly, A.draftChip, A.notDone, A.reviewAndSend, A.draftInAccount,
              A.family, A.wivesOf.trimmingCharacters(in: .whitespaces)] {
        check(samples.contains(t), true, "text in the approved sample: \(t)")
    }
    check(samples.contains("يصلك إشعار، وتظهر الأسرة في"), true, "07 line 3 (sample splits the quote)")
}
let banned = ["أبوك", "أباك", "أبيك", "أمك", "والدي", "والدتي", "الوالد", "الوالدة"]
for t in R.Ar.all {
    for w in banned where t.contains(w) { check(t, "", "no «\(w)» in «\(t)»") }
}
check(R.Ar.all.allSatisfy { !$0.contains("عمر") && !$0.contains("سنة") && !$0.contains("16") && !$0.contains("١٦") }, true,
      "no age in member texts")

// تاريخ الميلاد كاملاً في صفّ الابن (المالك ٢٠٢٦-١٢-٠٢ «وين تاريخ الميلاد؟» الخيار ١)
check(R.birthText("2022-05-01"), "1/5/2022", "birth text: full date, day/month/year")
check(R.birthText("2015-12-31T00:00:00Z"), "31/12/2015", "birth text: time part ignored")
check(R.birthText("2015"), "2015", "birth text: year only stays the year")
check(R.birthText(nil), nil, "birth text: no date")
check(R.Ar.birthDate, "تاريخ الميلاد", "birth field title")

print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
