// فحص سطر سنوات المتوفّى في الشجرتين (Components/Shared/TreeLifeSpanText.swift، الوحدة LS1، قرار المالك ٢٠٢٦-١١-٢٨
// «الميلاد يميناً والوفاة يساراً و«م» بعد كل سنة») — بلا محاكي، بـ CoreText نفسه الذي يرسم النص:
//   xcrun swiftc -o /private/tmp/claude-501/ls1-logic \
//     FamilyTreeV2/FamilyTreeV2/Components/Shared/TreeLifeSpanText.swift tests/admin-redesign/LS1/main.swift \
//     && /private/tmp/claude-501/ls1-logic
//
// ما يُفحص: النص المنطقي «1920م - 2000م» بعوازل RTL، والمجهولة لا تُكتب «0000» أبداً (توحيد ٢٠٢٦-١١-٣٠: «توفي 1940م»
// / «مواليد 1920م» / nil)، وعلى الشاشة: سنة الميلاد يمين سنة الوفاة، و«م» كل سنة على يسار رقمها.
import Foundation
import CoreText

var failures = 0
func check<T: Equatable>(_ got: T, _ want: T, _ label: String) {
    if got == want { print("PASS \(label)") } else { print("FAIL \(label): got \(got) want \(want)"); failures += 1 }
}
func checkTrue(_ ok: Bool, _ label: String) {
    if ok { print("PASS \(label)") } else { print("FAIL \(label)"); failures += 1 }
}

let s = TreeLifeSpanText.span(birthYear: "1920", deathYear: "2000")!
check(s, "\u{200F}\u{2067}1920م\u{2069} - \u{2067}2000م\u{2069}", "النص المنطقي: الميلاد أولاً")
// المجهولة لا تُكتب «0000» (كان «0000م - 1940م»)
check(TreeLifeSpanText.span(birthYear: nil, deathYear: "1940"), "\u{200F}توفي \u{2067}1940م\u{2069}", "الوفاة وحدها: «توفي 1940م»")
check(TreeLifeSpanText.span(birthYear: "", deathYear: "1940", female: true), "\u{200F}توفيت \u{2067}1940م\u{2069}",
      "الوفاة وحدها لأنثى: «توفيت 1940م»")
check(TreeLifeSpanText.span(birthYear: "0000", deathYear: "1940"), "\u{200F}توفي \u{2067}1940م\u{2069}", "«0000» المخزّنة = مجهولة")
check(TreeLifeSpanText.span(birthYear: "1920", deathYear: nil), "\u{200F}مواليد \u{2067}1920م\u{2069}", "الميلاد وحده: «مواليد 1920م»")
check(TreeLifeSpanText.span(birthYear: nil, deathYear: nil), nil, "لا سنة ← nil (المستدعي يكتب «متوفى»)")
check(TreeLifeSpanText.span(birthYear: "0000", deathYear: "0000"), nil, "«0000» مرتين ← nil")
for (b, d) in [(nil, "1940"), ("", "1940"), ("0000", "1940"), ("1920", nil), ("1920", "0000"), ("1920", "2000")] as [(String?, String?)] {
    checkTrue(!(TreeLifeSpanText.span(birthYear: b, deathYear: d) ?? "").contains("0000"), "لا «0000» أبداً (\(b ?? "nil"), \(d ?? "nil"))")
}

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

// «توفي 1940م» على الشاشة: الكلمة يمين السنة، و«م» يسار أرقامها
let t = TreeLifeSpanText.span(birthYear: nil, deathYear: "1940")!
let tAttr = NSAttributedString(string: t, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("Geeza Pro" as CFString, 20, nil)])
let tLine = CTLineCreateWithAttributedString(tAttr)
let tn = t as NSString
func tx(_ i: Int) -> CGFloat { CTLineGetOffsetForStringIndex(tLine, i, nil) }
let word = tn.range(of: "توفي").location, yr = tn.range(of: "1940").location, tm = tn.range(of: "م").location
checkTrue((tx(word) + tx(word + 1)) / 2 > (tx(yr) + tx(yr + 1)) / 2, "«توفي» يمين 1940")
let tDigitsMin = (yr..<yr + 4).map { min(tx($0), tx($0 + 1)) }.min()!
checkTrue(max(tx(tm), tx(tm + 1)) <= tDigitsMin + 0.5, "«م» يسار 1940 في «توفي 1940م»")

if failures == 0 { print("ALL PASS") } else { print("\(failures) FAILED"); exit(1) }
