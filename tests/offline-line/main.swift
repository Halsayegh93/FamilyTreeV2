// فحص «بلا اتصال» (Core/OfflineRules.swift، قرار المالك ٢٠٢٦-١٢-٠١ «شيل شاشة انتظار الاتصال») — بلا محاكي:
//   xcrun swiftc -D ADMIN_LOGIC_TEST -o /tmp/offline-line \
//     FamilyTreeV2/FamilyTreeV2/Views/Features/Admin/AdminContracts.swift \
//     FamilyTreeV2/FamilyTreeV2/Core/OfflineRules.swift tests/offline-line/main.swift && /tmp/offline-line
import Foundation

var failures = 0
func check<T: Equatable>(_ got: T, _ want: T, _ label: String) {
    if got == want { print("PASS \(label)") } else { print("FAIL \(label): got \(got) want \(want)"); failures += 1 }
}

var cal = Calendar(identifier: .gregorian)
cal.timeZone = TimeZone(identifier: "Asia/Kuwait")!
let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 21, minute: 41))!
let today = cal.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 9, minute: 12))!
let yesterday = cal.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 9, minute: 12))!
let older = cal.date(from: DateComponents(year: 2026, month: 11, day: 24, hour: 9, minute: 12))!

// MARK: السطر الهادئ
check(OfflineRules.lineText(lastRefreshed: today, now: now, calendar: cal), "بدون اتصال · آخر تحديث 9:12", "today → time")
check(OfflineRules.lineText(lastRefreshed: yesterday, now: now, calendar: cal), "بدون اتصال · آخر تحديث أمس 9:12", "yesterday")
check(OfflineRules.lineText(lastRefreshed: older, now: now, calendar: cal), "بدون اتصال · آخر تحديث 24/11", "older → short date")
check(OfflineRules.lineText(lastRefreshed: nil, now: now, calendar: cal), "بدون اتصال", "no saved copy → word only")
check(OfflineRules.spokenText(lastRefreshed: today, now: now, calendar: cal), "بدون اتصال، آخر تحديث 9:12", "VoiceOver: comma, no dot")
check(OfflineRules.lineText(lastRefreshed: today, now: now, calendar: cal).contains("🔴"), false, "no colour emoji")
L10n.isArabic = false
check(OfflineRules.lineText(lastRefreshed: today, now: now, calendar: cal), "Offline · Updated 9:12", "english")
L10n.isArabic = true

// MARK: الغطاء والسطر
check(OfflineRules.coversApp(offline: true, screen: .content), false, "saved data on screen → never covered")
check(OfflineRules.coversApp(offline: true, screen: .launchCheck), false, "launch check → splash's own «تعذّر الاتصال», no cover")
check(OfflineRules.coversApp(offline: true, screen: .signIn), true, "sign-in (nothing saved) → cover")
check(OfflineRules.coversApp(offline: false, screen: .signIn), false, "online → no cover")
check(OfflineRules.showsLine(offline: true, screen: .content), true, "offline in the app → quiet line")
check(OfflineRules.showsLine(offline: false, screen: .content), false, "online → no line")
check(OfflineRules.showsLine(offline: true, screen: .signIn), false, "sign-in → cover, not line")

// MARK: المهلة (تبديل واي فاي ↔ بيانات)
check(OfflineRules.grace(everOnline: false), 0, "at launch: immediate (after the server probe)")
check(OfflineRules.grace(everOnline: true), 2, "mid-session: 2 s grace")

print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
