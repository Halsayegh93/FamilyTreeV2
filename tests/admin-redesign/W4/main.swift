// فحص إطارات عقد شجرة النساء (الوحدة W4، ٢٠٢٦-١٢-٠١) — أي إطار لأي عضو · مقاس دائرة الزوج من خارج العائلة — بلا محاكي:
//   xcrun swiftc -swift-version 5 -default-isolation MainActor -D ADMIN_LOGIC_TEST -o /private/tmp/claude-501/w4-logic \
//     FamilyTreeV2/FamilyTreeV2/Views/Features/Tree/WomenTreeLogic.swift tests/admin-redesign/W4/main.swift \
//     && /private/tmp/claude-501/w4-logic
import Foundation
import CoreGraphics

var failures = 0
func check<T: Equatable>(_ got: T, _ want: T, _ label: String) {
    if got == want { print("PASS \(label)") } else { print("FAIL \(label): got \(got) want \(want)"); failures += 1 }
}

// MARK: - أي إطار لأي عضو
let daughter = UUID(), outsideHusband = UUID(), son = UUID(), girl = UUID()
let familyMan = UUID(), incomingWife = UUID(), marriedDaughter = UUID(), grandpa = UUID()
let outside: Set<UUID> = [outsideHusband]

func frame(_ id: UUID, female: Bool, father: UUID? = nil, mother: UUID? = nil,
           fatherInTree: Bool = false, husband: Bool = false, outside set: Set<UUID> = outside) -> WomenNodeFrame {
    WomenNodeFrame.resolve(id: id, isFemale: female, fatherId: father, motherId: mother,
                           fatherInTree: fatherInTree, hasHusband: husband, outside: set)
}

check(frame(outsideHusband, female: false), .outside, "زوج البنت في `outside` ← outside")
check(frame(son, female: false, father: outsideHusband, mother: daughter, fatherInTree: true), .daughterChild,
      "ابن بنت (أب من خارج، أم من العائلة) ← daughterChild")
check(frame(girl, female: true, father: outsideHusband, mother: daughter, fatherInTree: true), .daughterChild,
      "بنت بنت ← daughterChild")
check(frame(girl, female: true, father: outsideHusband, mother: daughter, fatherInTree: true, husband: true), .daughterChild,
      "بنت بنت متزوجة ← daughterChild (إطار واحد أينما ظهرت)")
check(frame(incomingWife, female: true, fatherInTree: false, husband: true), .outside,
      "زوجة بلا أب في الشجرة ولها زوج ← outside")
check(frame(marriedDaughter, female: true, father: grandpa, fatherInTree: true, husband: true), .family,
      "بنت من العائلة متزوجة من رجل من العائلة ← family")
check(frame(familyMan, female: false, father: grandpa, fatherInTree: true), .family, "رجل من العائلة ← family")
check(frame(daughter, female: true, father: grandpa, fatherInTree: true), .family, "بنت من العائلة بلا زوج ← family")
check(frame(incomingWife, female: true, fatherInTree: false, husband: true, outside: []), .outside,
      "`outside` فارغة + زوجة بلا أب ← outside")
check(frame(outsideHusband, female: false, outside: []), .family,
      "`outside` فارغة (العمود غير موجود): الزوج بلا علامة ← family بلا انهيار")
check(frame(familyMan, female: false, fatherInTree: false, husband: false), .family,
      "رجل بلا أب في الشجرة (الجذر) ← family")
// «له أب» = father_id مسجَّل، كما تمرّره الشجرة (`fatherInTree: fatherId != nil`) — الأب المخفي أو المعلّق أو الموقوف
// غائب عن قائمة الشجرة، والبنت تبقى من العائلة (مراجعة المنتقد ٢٠٢٦-١٢-٠١)
let hiddenFather = UUID()
let visibleIds: Set<UUID> = [daughter, familyMan, grandpa]   // الأب المخفي ليس فيها
check(visibleIds.contains(hiddenFather), false, "الأب غير ظاهر في قائمة الشجرة")
check(frame(marriedDaughter, female: true, father: hiddenFather, fatherInTree: hiddenFather as UUID? != nil, husband: true),
      .family, "بنت من العائلة متزوجة وأبوها مسجَّل لكنه غير ظاهر ← family (لا ذهبي)")

// MARK: - مقاس دائرة الزوج من خارج العائلة والخط الذهبي
let g = WomenSpouseGeometry(k: 1, circle: 105, nodeW: 124)
check(g.outsideHusbandSquare, 105, "دائرة الزوج من خارج العائلة ١٠٥ عند k=1")
let g12 = WomenSpouseGeometry(k: 1.2, circle: 126, nodeW: 148.8)
check(abs(g12.outsideHusbandSquare - 126) < 0.001, true, "دائرة الزوج من خارج العائلة ١٢٦ عند k=1.2")
check(g.wifeSquare, 92, "مربّع الزوجة يبقى ٩٢")
check(g.husbandSquare, 92, "دائرة زوج البنت من العائلة تبقى ٩٢")
check(g.husbandSquare(outside: true), g.outsideHusbandSquare, "husbandSquare(outside: true) = المقاس الجديد")
check(g.husbandSquare(outside: false), g.husbandSquare, "husbandSquare(outside: false) = ٩٢")
check(g.husbandLineTo(outside: true), g.husbandCellX - 52.5, "الخط حتى حافة الدائرة الكبيرة")
check(g.husbandLineTo(outside: false), g.lineTo(1), "الزوج من العائلة: الخط كما اليوم")
check(abs(g12.husbandLineTo(outside: true) - (g12.husbandCellX - 63)) < 0.001, true, "الخط × معامل «حجم النص»")

// MARK: - مقاسات الإطار (× k عند الرسم)
check(WomenSpouseGeometry.frameLine, 2, "سماكة الإطار المتّصل والمزدوج ٢")
check(WomenSpouseGeometry.frameInner, 2.5, "الحلقة الأولى على بعد ٢٫٥")
check(WomenSpouseGeometry.frameOuter, 9, "الحلقة الثانية (المزدوج) على بعد ٩")
check(WomenSpouseGeometry.frameOuter - WomenSpouseGeometry.frameLine > WomenSpouseGeometry.frameInner, true,
      "حلقتا الإطار المزدوج لا تتلامسان")
check(WomenSpouseGeometry.frameOuter - WomenSpouseGeometry.frameInner, 6.5,
      "شارات الزوايا على المزدوج تخرج ٦٫٥ إلى الحلقة الثانية")
check(WomenSpouseGeometry.frameDashLine, 4, "سماكة المتقطّع الذهبي ٤")
check(WomenSpouseGeometry.frameDash, [9, 6], "التقطيع ٩ / ٦")
check(WomenSpouseGeometry.frameDashInner, 4, "المتقطّع على بعد ٤")

// MARK: - الضغط على صورة العقدة، وزوج البنت بلا أبناء (قرار المالك ٢٠٢٦-١٢-٠١)
check(WomenNodeTap.resolve(hasKids: true, hasShownHusband: false), .toggle, "لها أبناء ← فتح/طيّ")
check(WomenNodeTap.resolve(hasKids: true, hasShownHusband: true), .toggle, "لها أبناء وزوج ← فتح/طيّ")
check(WomenNodeTap.resolve(hasKids: false, hasShownHusband: true), .toggle, "بلا أبناء ولها زوج جنبها ← فتح/طيّ (يُظهر زوجها)")
check(WomenNodeTap.resolve(hasKids: false, hasShownHusband: false), .details, "بلا أبناء ولا زوج ← التفاصيل كما كانت")
// بلا أبناء: الزوج مخفي وهي مطويّة، ويظهر متى فُتحت
check(WomenSpouseRule.showsHusband(hasHusband: true, collapsed: true), false, "بلا أبناء، مطويّة ← الزوج مخفي")
check(WomenSpouseRule.showsHusband(hasHusband: true, collapsed: false), true, "بلا أبناء، مفتوحة ← الزوج جنبها")
// القارئ الصوتي للعقدة بلا شارة عدد
check(WomenNodeSpeech.hint(children: 0, collapsed: true, hasHusband: true), "يُظهر زوجها", "بلا أبناء، مطويّة: يُظهر زوجها")
check(WomenNodeSpeech.hint(children: 0, collapsed: false, hasHusband: true), "يُخفي زوجها", "بلا أبناء، مفتوحة: يُخفي زوجها")
check(WomenNodeSpeech.hint(children: 0, collapsed: true), "تُفتح التفاصيل", "بلا أبناء ولا زوج: التفاصيل")
check(WomenNodeSpeech.hint(children: 2, collapsed: true, hasHusband: true), "تُفتح فيظهر الأبناء (2)", "لها أبناء وزوج: جملة الأبناء")

// MARK: - شارة الزاوية: الرقم والسهم، أو السهم وحده لإظهار الزوج (طلب المالك ٢٠٢٦-١٢-٠١)
check(WomenNodeBadge.resolve(kids: 2, hasShownHusband: false, collapsed: true),
      WomenNodeBadge(count: 2, expanded: false), "لها أبناء، مطويّة ← «2 ⌄» كما كانت")
check(WomenNodeBadge.resolve(kids: 2, hasShownHusband: false, collapsed: false),
      WomenNodeBadge(count: 2, expanded: true), "لها أبناء، مفتوحة ← «2 ⌃» كما كانت")
check(WomenNodeBadge.resolve(kids: 3, hasShownHusband: true, collapsed: true),
      WomenNodeBadge(count: 3, expanded: false), "لها أبناء وزوج ← الرقم كما هو")
check(WomenNodeBadge.resolve(kids: 0, hasShownHusband: true, collapsed: true),
      WomenNodeBadge(count: nil, expanded: false), "بلا أبناء ولها زوج، مطويّة ← السهم لأسفل وحده")
check(WomenNodeBadge.resolve(kids: 0, hasShownHusband: true, collapsed: false),
      WomenNodeBadge(count: nil, expanded: true), "بلا أبناء ولها زوج، مفتوحة ← السهم لأعلى وحده")
check(WomenNodeBadge.resolve(kids: 0, hasShownHusband: false, collapsed: true) == nil, true,
      "بلا أبناء ولا زوج ← لا شارة")

// MARK: - فتح بنت بلا أبناء لإظهار زوجها يُخفي أخواتها مثل أي فرع (ملاحظة المالك ٢٠٢٦-١٢-٠١)
check(WomenSiblingFocus.hidesSiblings(collapsed: false, hasKids: true, hasShownHusband: false), true,
      "مفتوحة ولها أبناء ← تُخفي إخوتها كما كانت")
check(WomenSiblingFocus.hidesSiblings(collapsed: false, hasKids: false, hasShownHusband: true), true,
      "بلا أبناء فُتحت لإظهار زوجها ← تُخفي أخواتها")
check(WomenSiblingFocus.hidesSiblings(collapsed: true, hasKids: false, hasShownHusband: true), false,
      "بلا أبناء ولها زوج لكنها مطويّة ← الإخوة ظاهرون")
check(WomenSiblingFocus.hidesSiblings(collapsed: false, hasKids: false, hasShownHusband: false), false,
      "بلا أبناء ولا زوج ← لا تُخفي أحداً")
check(WomenSiblingFocus.hidesSiblings(collapsed: true, hasKids: true, hasShownHusband: false), false,
      "لها أبناء لكنها مطويّة ← الإخوة ظاهرون")

print(failures == 0 ? "ALL PASS" : "FAILURES: \(failures)")
