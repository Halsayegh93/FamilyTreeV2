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
check(WomenSpouseGeometry.frameLine, 2, "سماكة الإطار ٢")
check(WomenSpouseGeometry.frameDash, [5, 3.5], "التقطيع ٥ / ٣٫٥")
check(WomenSpouseGeometry.frameInner, 2.5, "الحلقة الأولى على بعد ٢٫٥")
check(WomenSpouseGeometry.frameOuter, 6.5, "الحلقة الثانية على بعد ٦٫٥")
check(WomenSpouseGeometry.frameOuter - WomenSpouseGeometry.frameLine > WomenSpouseGeometry.frameInner, true,
      "حلقتا الإطار المزدوج لا تتلامسان")

print(failures == 0 ? "ALL PASS" : "FAILURES: \(failures)")
