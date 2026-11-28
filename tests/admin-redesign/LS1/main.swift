// فحص سطر سنوات المتوفّى في الشجرتين (Components/Shared/TreeLifeSpanText.swift، الوحدة LS1، قرار المالك ٢٠٢٦-١١-٢٨
// «الميلاد يميناً والوفاة يساراً و«م» بعد كل سنة») — بلا محاكي، بـ CoreText نفسه الذي يرسم النص:
//   xcrun swiftc -o /private/tmp/claude-501/ls1-logic \
//     FamilyTreeV2/FamilyTreeV2/Components/Shared/TreeLifeSpanText.swift tests/admin-redesign/LS1/main.swift \
//     && /private/tmp/claude-501/ls1-logic
//
// ما يُفحص: النص المنطقي «1920م - 2000م» بعوازل RTL، والمجهولة «0000م»، وعلى الشاشة: سنة الميلاد يمين سنة الوفاة،
// و«م» كل سنة على يسار رقمها.
import Foundation
import CoreText

var failures = 0
func check<T: Equatable>(_ got: T, _ want: T, _ label: String) {
    if got == want { print("PASS \(label)") } else { print("FAIL \(label): got \(got) want \(want)"); failures += 1 }
}
func checkTrue(_ ok: Bool, _ label: String) {
    if ok { print("PASS \(label)") } else { print("FAIL \(label)"); failures += 1 }
}

let s = TreeLifeSpanText.span(birthYear: "1920", deathYear: "2000")
check(s, "\u{200F}\u{2067}1920م\u{2069} - \u{2067}2000م\u{2069}", "النص المنطقي: الميلاد أولاً")
check(TreeLifeSpanText.year(nil), "\u{2067}0000م\u{2069}", "المجهولة 0000م")
check(TreeLifeSpanText.year(""), "\u{2067}0000م\u{2069}", "الفارغة 0000م")

// الرسم الفعلي (الفقرة باتجاهها الطبيعي — أول حرف قوي RLM)
let attr = NSAttributedString(string: s, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("Geeza Pro" as CFString, 20, nil)])
let line = CTLineCreateWithAttributedString(attr)
let ns = s as NSString
func x(_ i: Int) -> CGFloat { CTLineGetOffsetForStringIndex(line, i, nil) }
// مراكز تقريبية: حدّ بداية الحرف ونهايته
func center(_ i: Int) -> CGFloat { (x(i) + x(i + 1)) / 2 }
let b1 = ns.range(of: "1920").location
let d1 = ns.range(of: "2000").location
let m1 = ns.range(of: "م").location
let m2 = ns.range(of: "م", options: .backwards).location
checkTrue(center(b1) > center(d1), "على الشاشة: الميلاد (1920) يمين الوفاة (2000)")
// «م» بعد 1920 على يسار أرقامه: حدود «م» أقل من أصغر حدّ لأرقام 1920
let digitsMin1 = (b1..<b1 + 4).map { min(x($0), x($0 + 1)) }.min()!
let digitsMin2 = (d1..<d1 + 4).map { min(x($0), x($0 + 1)) }.min()!
checkTrue(max(x(m1), x(m1 + 1)) <= digitsMin1 + 0.5, "«م» يسار 1920")
checkTrue(max(x(m2), x(m2 + 1)) <= digitsMin2 + 0.5, "«م» يسار 2000")

if failures == 0 { print("ALL PASS") } else { print("\(failures) FAILED"); exit(1) }
