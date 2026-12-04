// فحص عدّاد أجزاء الاسم `NameUnits` (Components/Shared/NameUnits.swift) مقابل `private.name_unit_count` — مواصفة
// daughter-onboarding §٦-٢ (NU1). بلا محاكي، يُشغَّل من جذر المستودع (يقرأ tests/daughter-onboarding/vectors.json):
//   xcrun swiftc -D ADMIN_LOGIC_TEST -o /private/tmp/claude-501/nu1-logic \
//     FamilyTreeV2/FamilyTreeV2/Components/Shared/NameUnits.swift tests/daughter-onboarding/NU1/main.swift \
//     && /private/tmp/claude-501/nu1-logic
//
// ما يُفحص: كل متجهات `name_units` (N0a…N0zo من supabase/tests/women_relative_requests.rollback_test.sql حرفياً) ·
// المحارف الخفية تُحذف · المصدر منفصل عن `PersonName.units` و`NameSearch.words`.
import Foundation

var failures = 0
func check<T: Equatable>(_ got: T, _ want: T, _ label: String) {
    if got == want { print("PASS \(label)") } else { print("FAIL \(label): got \(got) want \(want)"); failures += 1 }
}

let root = FileManager.default.currentDirectoryPath
guard let data = FileManager.default.contents(atPath: root + "/tests/daughter-onboarding/vectors.json"),
      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      let vectors = json["name_units"] as? [[String: Any]] else {
    print("FAIL vectors.json missing or unreadable (run from the repo root)")
    exit(1)
}

// ١) المتجهات المشتركة
check(vectors.count >= 40, true, "all N0 vectors present (\(vectors.count))")
for v in vectors {
    let tag = v["tag"] as? String ?? "?"
    let name = v["name"] as? String          // null = nil
    let want = v["expect"] as? Int ?? -1
    check(NameUnits.count(name), want, "\(tag) «\(name ?? "null")» = \(want)")
}

// ٢) محارف خفية وفراغات غير فاصلة (الدالة تحذفها/تفصل بها)
check(NameUnits.count("هند\u{200F} سالم\u{FEFF} العلي"), 3, "direction marks and BOM are dropped")
check(NameUnits.count("هند\u{2009}سالم\u{3000}العلي"), 3, "thin space and ideographic space separate words")
check(NameUnits.count("هِنْدٌ سَالِم"), 2, "diacritics removed, words kept")
check(NameUnits.count("عبد"), 1, "lone prefix = one part")
check(NameUnits.count("Fatima Ali Hassan"), 3, "Latin letters count")

// ٣) المصدر: عدّاد منفصل
let src = (try? String(contentsOfFile: root + "/FamilyTreeV2/FamilyTreeV2/Components/Shared/NameUnits.swift", encoding: .utf8)) ?? ""
check(src.contains("PersonName("), false, "does not call PersonName")
check(src.contains("NameSearch.words("), false, "does not call NameSearch.words")

print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
