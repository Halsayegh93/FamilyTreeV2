// فحص منطق مربّعات المجموعات (Views/Features/Admin/AdminGroupTiles.swift، طلب المالك ٢٠٢٦-١١-٢٨) — بلا محاكي:
//   xcrun swiftc -D ADMIN_LOGIC_TEST -o /tmp/gt1-logic \
//     FamilyTreeV2/FamilyTreeV2/Views/Features/Admin/AdminContracts.swift \
//     FamilyTreeV2/FamilyTreeV2/Views/Features/Admin/AdminGroupTiles.swift tests/admin-redesign/GT1/main.swift && /tmp/gt1-logic
import Foundation

var failures = 0
func check<T: Equatable>(_ got: T, _ want: T, _ label: String) {
    if got == want { print("PASS \(label)") } else { print("FAIL \(label): got \(got) want \(want)"); failures += 1 }
}

typealias L = AdminGroupTilesLogic

check(L.columns, 3, "three per row")

// MARK: «التطبيق والنظام» — الترتيب المعتمد
// عيّنة تنظيم الإدارة ٢٠٢٦-١١-٣٠ (الجزء ٧): «القوائم» في «الأقسام والقوائم»، و«قواعد الأعضاء» في «الفريق والصلاحيات»
check(L.appTiles(seesSms: true, seesDevices: true),
      [.visible, .operations, .whatsNew, .sms, .devices, .errors, .system], "owner: seven tiles in the approved order (org sample part 7)")
check(L.appTiles(seesSms: false, seesDevices: true).contains(.sms), false, "no team.sms → no sign-in messages tile")
check(L.appTiles(seesSms: true, seesDevices: false).contains(.devices), false, "no team.devices → no devices tile")
check(L.appTiles(seesSms: false, seesDevices: false).count, 5, "without both: five tiles")
// قرار المالك ٢٠٢٦-١١-٣٠: عضو فريق سُمح له برسائل الدخول أو الأجهزة بلا قسم «النظام» — مربّعاهما وحدهما
check(L.appTiles(seesSms: true, seesDevices: true, seesApp: false), [.sms, .devices], "staff without «app»: sms + devices only")
check(L.appTiles(seesSms: true, seesDevices: false, seesApp: false), [.sms], "staff with sms only")
check(L.appTiles(seesSms: false, seesDevices: false, seesApp: false), [], "nothing → no tiles")
check(AdminAppTile.visible.title, "الأقسام والقوائم", "decision 3 name")
check(AdminAppTile.operations.title, "حالة التطبيق", "decision 1 name")
check(AdminAppTile.allCases.filter(\.isGroupPage), [.visible, .rules, .lists, .operations, .system],
      "group pages (switches inside); sms/devices/errors open their existing page")

// MARK: «الفريق والصلاحيات»
check(L.teamTiles(seesTeam: true, isOwner: true, seesRegistration: true), [.team, .registration],
      "owner: «الفريق والصلاحيات» (team + member access + member rules) · sign-up")
check(AdminTeamTile.team.title, "الفريق والصلاحيات", "decision 2 name")
check(L.teamTiles(seesTeam: true, isOwner: false, seesRegistration: false), [.team], "admin (read): the merged page only")
check(L.teamTiles(seesTeam: false, isOwner: false, seesRegistration: false), [], "monitor: nothing (empty state)")

// MARK: القارئ الصوتي «الاسم، الحال»
check(L.spoken(title: "التشغيل", number: nil, status: "يعمل للجميع ✓"), "التشغيل، يعمل للجميع ✓", "title, status")
check(L.spoken(title: "الراحلون", number: "502", status: " "), "الراحلون، 502", "blank status dropped")
check(L.spoken(title: "القوائم", number: nil, status: nil), "القوائم", "title alone")

if failures == 0 { print("ALL PASS") } else { print("\(failures) FAILURES"); exit(1) }
