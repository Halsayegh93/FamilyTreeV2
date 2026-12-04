// فحص منطق مربّعات «يحتاج مراجعتك» (Views/Features/Admin/AdminReviewTiles.swift، اختيار المالك «ب» ٢٠٢٦-١١-٢٨) — بلا محاكي:
//   xcrun swiftc -D ADMIN_LOGIC_TEST -o /tmp/rt1-logic \
//     FamilyTreeV2/FamilyTreeV2/Views/Features/Admin/AdminContracts.swift \
//     FamilyTreeV2/FamilyTreeV2/Views/Features/Admin/AdminReviewTiles.swift tests/admin-redesign/RT1/main.swift && /tmp/rt1-logic
import Foundation

var failures = 0
func check<T: Equatable>(_ got: T, _ want: T, _ label: String) {
    if got == want { print("PASS \(label)") } else { print("FAIL \(label): got \(got) want \(want)"); failures += 1 }
}

typealias L = AdminReviewTilesLogic

// MARK: الترتيب — مربّعات النموذج أولاً بترتيبه، ثم بقية القوائم الحقيقية
check(L.columns, 3, "three per row (option «ب»)")
check(L.kinds, [.issues, .lifeDeath, .photos],
      "three tiles in one row: «المكرر والأخطاء» · «الأحياء والوفيات» · «مسجّلون بلا صورة»")
check(AdminReviewTileKind.allCases.map(\.rawValue).contains("hidden"), false,
      "no «المخفيون» tile — «مخفيون» lives in «تصفية» (owner 2026-11-30)")
check(Set(L.kinds), Set(AdminReviewTileKind.allCases), "every tile kind shown")
check(AdminReviewTileKind.allCases.map(\.rawValue).contains("problems"), false, "no separate «مشكلات الشجرة» tile")
check(AdminReviewTileKind.allCases.map(\.rawValue).contains("married"), false, "no separate «متزوجة بلا زوج» tile")
for gone in ["gaps", "notOpened", "inactive"] {
    check(AdminReviewTileKind.allCases.map(\.rawValue).contains(gone), false, "«\(gone)» is a filter now, not a tile")
}

// MARK: لون الرقم — رمادي للصفر وقبل الوصول
check(L.tone(0), .grey, "zero → grey")
check(L.tone(nil), .grey, "not arrived → grey")
check(L.tone(-1), .grey, "negative guard → grey")
check(L.tone(1), .tinted, "one → tile colour")
check(L.tone(363), .tinted, "363 → tile colour")

// MARK: النص والضغط
check(L.text(nil), AdminStoreHealthText.placeholder, "not arrived → «—»")
check(L.text(0), "0", "zero")
check(L.text(2177), "2,177", "thousands separator")
check(L.opens(0), false, "zero opens nothing")
check(L.opens(nil), true, "not arrived still opens (the page counts itself)")
check(L.opens(17), true, "17 opens its page")

// MARK: «✓ الباقي سليم» يملأ فراغ آخر صفّ
check(L.showsFiller(tileCount: 9), false, "9 tiles = three full rows, no filler")
check(L.showsFiller(tileCount: 8), true, "8 tiles → filler fills the gap")
check(L.showsFiller(tileCount: 5), true, "5 tiles (mock-up) → filler")
check(L.showsFiller(tileCount: 8, allArrived: false), false, "a number still «—» → no «الباقي سليم» yet")
check(L.showsFiller(tileCount: 8, allArrived: true), true, "all numbers arrived → filler")
check(L.showsFiller(tileCount: 6), false, "6 tiles → none")
check(L.showsFiller(tileCount: 8, columns: 2), false, "two columns (XXXL), 8 tiles → none")
check(L.showsFiller(tileCount: 0), false, "no tiles → none")
check(L.showsFiller(tileCount: 3, columns: 1), false, "one column → never")

// MARK: «المكرر والأخطاء» المدموج (٢٠٢٦-١١-٢٩): المكرر + مشكلات الشجرة + متزوجة بلا زوج
L10n.isArabic = true
check(L.issuesCount(duplicates: 12, nameless: 5), 17, "duplicates + nameless numbers")
check(L.mergedIssues(duplicates: 17, problems: 4, married: 2), 23, "merged = sum of the three")
check(L.mergedIssues(duplicates: 17, problems: nil, married: nil), 17, "missing parts count as zero (monitor: no married)")
check(L.mergedIssues(duplicates: nil, problems: 4, married: 2), nil, "duplicates not built yet → «—»")
check(L.mergedIssues(duplicates: 0, problems: 0, married: 0), 0, "all zero → 0 (grey)")
check(L.tone(L.mergedIssues(duplicates: 0, problems: 0, married: 0)), .grey, "all zero → grey number")
check(L.issuesSummary(duplicates: 3, problems: 2, married: 1), "مكرر 3 · مشكلات 2 · بلا زوج 1", "line lists what's inside")
check(L.issuesSummary(duplicates: 0, problems: 5, married: nil), "مشكلات 5", "line: non-zero parts only")
check(L.issuesSummary(duplicates: 0, problems: 0, married: 0), nil, "line: nothing inside → no line")
check(L.showsFiller(tileCount: L.kinds.count), false, "3 tiles = one full row, no filler")
for gone in ["living", "death"] {
    check(AdminReviewTileKind.allCases.map(\.rawValue).contains(gone), false, "«\(gone)» merged into «الأحياء والوفيات»")
}
check(AdminReviewTileKind.lifeDeath.title, "الأحياء والوفيات", "merged tile title")
check(L.lifeDeathCount(living: 549, death: 363), 912, "merged = living check + missing dates")
check(L.lifeDeathCount(living: nil, death: 363), 363, "one side arrived → its number")
check(L.lifeDeathCount(living: nil, death: nil), nil, "nothing arrived → «—»")
check(L.tone(L.lifeDeathCount(living: 0, death: 0)), .grey, "both zero → grey")
check(L.lifeDeathSummary(living: 549, death: 363), "تحقّق 549 · تواريخ 363", "merged line")
check(L.lifeDeathSummary(living: 0, death: 12), "تواريخ 12", "merged line: non-zero only")
check(L.lifeDeathSummary(living: 0, death: 0), nil, "merged line: none")

print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
