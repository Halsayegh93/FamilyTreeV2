// فحص منطق الصلاحيات «أ حسب العضو» · «ب حسب القسم» (Views/Features/Admin/AdminPermissionsLogic.swift، قرار المالك
// ٢٠٢٦-١١-٣٠، الترحيل 20261130210000؛ وإصلاحات المنتقد ٢: ما لا يملكه الدور، «النظام» بخانتين، المحفوظ على الجهاز،
// المنتقي للفريق النشط، الاستثناء المساوي للدور) — بلا محاكي ولا سيرفر (لا كتابة على السيرفر من الفحص أبداً):
//   xcrun swiftc -D ADMIN_LOGIC_TEST -o /tmp/pm1-logic \
//     FamilyTreeV2/FamilyTreeV2/Views/Features/Admin/AdminContracts.swift \
//     FamilyTreeV2/FamilyTreeV2/Views/Features/Admin/AdminRolesEditor.swift \
//     FamilyTreeV2/FamilyTreeV2/Views/Features/Admin/AdminPermissionsLogic.swift tests/admin-redesign/PM1/main.swift && /tmp/pm1-logic
import Foundation

var failures = 0
func check<T: Equatable>(_ got: T, _ want: T, _ label: String) {
    if got == want { print("PASS \(label)") } else { print("FAIL \(label): got \(got) want \(want)"); failures += 1 }
}

L10n.isArabic = true
typealias P = AdminPermissionsLogic
typealias E = AdminRolesEditorLogic

// المدير الافتراضي بعد الترحيل (read → edit)
var admin = P.Levels()
admin.areas = ["inbox": true, "family": true, "occasions": true, "metrics": true, "team": true, "app": false]
admin.items = ["inbox.messages": true, "inbox.photos": true, "team.sms": false, "team.members": true, "app.settings": false,
               "today.census": true]
let none = P.Overrides()

// MARK: القيم الثنائية
check(P.isAllowed("edit"), true, "edit = allowed")
check(P.isAllowed("read"), true, "old read = allowed (server converted read → edit)")
check(P.isAllowed("none"), false, "none = not allowed")
check(P.isAllowed(nil), false, "absent = not allowed")
check(P.value(true), "edit", "allowed writes edit")
check(P.value(false), "none", "not allowed writes none")

// MARK: الدمج — الاستثناء يغلب الدور، القسم المطفأ يخفي بنوده، null يمسح
check(P.effective(.items, "inbox.messages", role: admin, overrides: none), true, "role value when no override")
var o = P.Overrides()
o.items["inbox.messages"] = false
check(P.effective(.items, "inbox.messages", role: admin, overrides: o), false, "override beats the role (OFF)")
o.items["team.sms"] = true
check(P.effective(.items, "team.sms", role: admin, overrides: o), true, "override opens a formerly owner-only item")
o.areas["inbox"] = false
check(P.effective(.items, "inbox.photos", role: admin, overrides: o), false, "area OFF hides its items (effective)")
check(P.cell(.items, "inbox.photos", role: admin, overrides: o), true, "…while the item's own cell stays ON")
check(P.effective(.items, "app.settings", role: admin, overrides: P.Overrides(areas: ["app": true], items: ["app.settings": true])),
      true, "app.settings with «app» ON")
check(P.effective(.items, "app.settings", role: admin, overrides: P.Overrides(items: ["app.settings": true])),
      false, "app.settings with «app» OFF stays hidden")
check(P.effective(.items, "today.census", role: admin, overrides: P.Overrides(areas: ["inbox": false])), true,
      "today.* items have no area")
check(P.effective(.items, "metrics.family", role: admin, overrides: none), false, "absent cell = not allowed")
check(P.area(ofItem: "team.sms"), "team", "team.sms belongs to «team»")
check(P.area(ofItem: "today.census"), nil, "today.* has no area")
check(P.area(ofItem: "inbox"), nil, "an area is not an item")
let cleared = P.applying(.items, "inbox.messages", value: nil, to: o)
check(cleared.items["inbox.messages"], nil, "null clears the override")
check(P.effective(.items, "inbox.messages", role: admin, overrides: cleared.areas.isEmpty ? cleared : P.Overrides(items: cleared.items)),
      true, "…back to the role's value")
check(P.applying(.areas, "family", value: "none", to: none).areas["family"], false, "write none → override OFF")
let eff = P.effectiveLevels(role: admin, overrides: o)
check(eff.areas.count, 6, "effective has the six areas")
check(eff.items.count, 19, "effective has the 19 items")
check(eff.items["inbox.messages"], false, "effective levels follow the override + area")
check(P.itemAllowed(itemValue: true, areaValue: false), false, "fallback: item under OFF area hidden")
check(P.itemAllowed(itemValue: true, areaValue: nil), true, "fallback: item without area")

// MARK: الكتابة لعضو — مساوٍ للدور يكتب null
check(P.memberWrite(on: true, roleValue: true), nil, "ON = role ON → null (clear)")
check(P.memberWrite(on: false, roleValue: false), nil, "OFF = role OFF → null (clear)")
check(P.memberWrite(on: false, roleValue: true), "none", "OFF while role ON → none")
check(P.memberWrite(on: true, roleValue: false), "edit", "ON while role OFF → edit")
check(P.differs(.items, "team.sms", role: admin, overrides: o), true, "override ≠ role → «مختلف عن دوره»")
check(P.differs(.items, "inbox.photos", role: admin, overrides: P.Overrides(items: ["inbox.photos": true])), false,
      "an override equal to the role is not «different»")
check(P.differs(.items, "inbox.photos", role: admin, overrides: none), false, "no override → not different")
check(P.differsAnywhere(role: admin, overrides: o), true, "member differs somewhere")
check(P.differsAnywhere(role: admin, overrides: none), false, "no overrides → same as role")

// MARK: صفحة القسم — من له استثناء في هذا القسم فقط
let a = "AAAAAAAA-0000-0000-0000-000000000001", b = "bbbbbbbb-0000-0000-0000-000000000002",
    c = "cccccccc-0000-0000-0000-000000000003"
let byMember: [String: P.Overrides] = [
    a.lowercased(): P.Overrides(items: ["team.sms": true]),
    b: P.Overrides(areas: ["inbox": false]),
    c: P.Overrides(attentionFourth: "reports"),
]
let asAdmin: [String: (kind: E.Role?, levels: P.Levels)] = [a.lowercased(): (.admin, admin), b: (.admin, admin), c: (.admin, admin)]
check(P.membersWithOverrides(inSection: "team", members: [a, b, c], roles: asAdmin, overrides: byMember), [a],
      "team: only A (item override)")
check(P.membersWithOverrides(inSection: "inbox", members: [a, b, c], roles: asAdmin, overrides: byMember), [b],
      "inbox: only B (area override)")
check(P.membersWithOverrides(inSection: "family", members: [a, b, c], roles: asAdmin, overrides: byMember), [], "family: nobody")
check(P.membersWithOverrides(inSection: "app", members: [a, b, c], roles: asAdmin, overrides: byMember), [],
      "attention_fourth alone is no section override")
check(P.diffLine(section: "team", role: admin, overrides: byMember[a.lowercased()]!), "رسائل رمز الدخول: مسموح بدل ممنوع",
      "diff line names the item")
check(P.diffLine(section: "inbox", role: admin, overrides: byMember[b]!), "ممنوع بدل مسموح", "area diff = the words only")
check(P.diffLine(section: "inbox", role: admin, overrides: P.Overrides(items: ["inbox.photos": true])), "مثل دوره",
      "override equal to role → «مثل دوره»")

// MARK: JSON — الجدول وردّ السيرفر
let rows: [[String: Any]] = [
    ["member_id": a, "path": "items.team.sms", "value": "edit"],
    ["member_id": a, "path": "areas.app", "value": "edit"],
    ["member_id": b, "path": "attention_fourth", "value": "reports"],
    ["member_id": b, "path": "bogus", "value": "edit"],
]
let parsed = P.overridesByMember(rows: rows)
check(parsed[a.lowercased()]?.items["team.sms"], true, "items.team.sms → items[team.sms]")
check(parsed[a.lowercased()]?.areas["app"], true, "areas.app → areas[app]")
check(parsed[b]?.attentionFourth, "reports", "attention_fourth kept")
check(parsed[b]?.areas.isEmpty, true, "unknown path ignored")
let mine: [String: Any] = ["member_id": a, "role": "admin",
                           "overrides": ["items": ["team.sms": "edit"]],
                           "effective": ["areas": ["team": "edit", "app": "none"], "items": ["team.sms": "edit", "app.settings": "none"]]]
let m = P.member(fromJSON: mine)
check(m?.memberId, a.lowercased(), "member id lowercased")
check(m?.role, "admin", "role")
check(m?.effective.items["team.sms"], true, "effective from the server")
check(m?.overrides.items["team.sms"], true, "overrides from the server")
check(P.member(fromJSON: ["member_id": a]) == nil, true, "no effective → nil (keep the last good value)")

// MARK: البنود الأربعة مفتوحة
let four = ["team.sms", "team.devices", "team.registration", "app.settings"]
check(Set(E.formerlyOwnerOnly), Set(four), "the four formerly owner-only items")
for key in four {
    let row = E.catalogue.first { $0.key == key }!
    check(E.editable(row, canManage: true), true, "\(key): has a switch for the owner (no lock)")
    check(E.editable(row, canManage: false), false, "\(key): view only for the admin")
}
check(P.appSettingsItem(forColumn: "sms_low_threshold"), "team.sms", "balance alert column → team.sms")
for col in ["sms_urgent_threshold", "sms_low_repeat_hours", "sms_urgent_repeat_hours"] {
    check(P.appSettingsItem(forColumn: col), "team.sms", "\(col) → team.sms (the four balance alerts only)")
}
// تقوية السيرفر (المنتقد ٢): هذه للمالك وحده — لغيره «للمالك فقط»
for col in ["notifications_paused", "update_url", "ios_update_url", "android_update_url", "sms_wait_seconds",
            "sms_per_number_hour", "sms_all_hour", "login_attempts_retention_days", "id", "sms_sender", "owner_max_devices"] {
    check(P.appSettingsItem(forColumn: col), nil, "\(col) → owner only")
    check(P.isOwnerOnlyColumn(col, isOwner: false), true, "\(col): «للمالك فقط» for staff")
    check(P.isOwnerOnlyColumn(col, isOwner: true), false, "\(col): the owner edits it")
    check(P.canWriteAppSettings(columns: [col], isOwner: false, allows: { _ in true }), false, "\(col): staff never writes it")
}
check(P.appSettingsItem(forColumn: "allow_web_registrations"), "team.registration", "web registration column")
check(P.isOwnerOnlyColumn("maintenance_mode", isOwner: false), false, "maintenance stays app.settings")
check(P.canWriteAppSettings(columns: ["sms_low_threshold", "updated_at"], isOwner: false, allows: { $0 == "team.sms" }), true,
      "staff with team.sms writes the balance alerts")
check(P.canWriteAppSettings(columns: ["sms_wait_seconds"], isOwner: false, allows: { $0 == "team.sms" }), false,
      "…but not the sending limits")
check(P.appSettingsItem(forColumn: "allow_new_registrations"), "team.registration", "registration column")
check(P.appSettingsItem(forColumn: "max_devices_per_user"), "team.devices", "devices column")
check(P.appSettingsItem(forColumn: "maintenance_mode"), "app.settings", "other columns → app.settings")
check(P.appSettingsItem(forColumn: "owner_max_devices"), nil, "owner_* → owner only")
check(P.appSettingsItem(forColumn: "sms_sender"), nil, "sms_sender → owner only")
let allows: (String) -> Bool = { $0 == "app.settings" }
check(P.canWriteAppSettings(columns: ["maintenance_mode", "updated_at"], isOwner: false, allows: allows), true,
      "staff with app.settings writes an app column")
check(P.canWriteAppSettings(columns: ["maintenance_mode", "max_devices_per_user"], isOwner: false, allows: allows), false,
      "reset-to-defaults needs devices too")
check(P.canWriteAppSettings(columns: ["owner_max_devices"], isOwner: false, allows: { _ in true }), false, "owner column never")
check(P.canWriteAppSettings(columns: ["owner_max_devices"], isOwner: true, allows: { _ in false }), true, "owner writes all")
check(P.canBanMember(viewerIsOwner: false, memberRole: "member"), true, "staff bans a member's number")
check(P.canBanMember(viewerIsOwner: false, memberRole: "admin"), false, "staff can't ban a team number")
check(P.canBanMember(viewerIsOwner: true, memberRole: "admin"), true, "owner can")
check(P.canSignOutDevices(viewerIsOwner: false, memberRole: "owner"), false, "staff can't touch the owner's devices")
check(P.canSignOutDevices(viewerIsOwner: false, memberRole: "admin"), false, "staff can't touch another staff's devices")
check(P.canSignOutDevices(viewerIsOwner: false, memberRole: "monitor"), false, "…nor a monitor's")
check(P.canSignOutDevices(viewerIsOwner: false, memberRole: "supervisor"), false, "…nor a supervisor's")
check(P.canSignOutDevices(viewerIsOwner: false, memberRole: "member"), true, "staff signs out a plain member")
check(P.canSignOutDevices(viewerIsOwner: false, memberRole: nil), true, "unknown (not on the team) = plain member")
check(P.canSignOutDevices(viewerIsOwner: true, memberRole: "admin"), true, "the owner signs out anyone")
check(P.seesUsageDetails(viewerRole: "owner"), true, "«المزيد عن الاستخدام»: owner")
check(P.seesUsageDetails(viewerRole: "admin"), true, "«المزيد عن الاستخدام»: admin")
check(P.seesUsageDetails(viewerRole: "monitor"), false, "«المزيد عن الاستخدام» hidden for a monitor")
check(P.seesUsageDetails(viewerRole: "supervisor"), false, "«المزيد عن الاستخدام» hidden for a supervisor")
check(P.canEditApprovalTemplates(viewerRole: "admin", pageEditable: true), true, "templates: admin with the page edits")
check(P.canEditApprovalTemplates(viewerRole: "monitor", pageEditable: true), false, "templates: monitor reads only")
check(P.canEditApprovalTemplates(viewerRole: "owner", pageEditable: false), false, "templates follow the page lock")
check(P.banFailureMessage(hint: "protected_phone"), "لا يمكن منع رقم المالك أو أحد فريق الإدارة",
      "protected number → its own message")
check(P.banFailureMessage(hint: nil), "تعذّر منع الرقم. قد يكون ممنوعاً بالفعل.", "other failures keep the old message")
check(P.systemNoticeKey(kind: "sms_balance_low")?.key, "team.sms", "sms notice → team.sms")
check(P.systemNoticeKey(kind: "app_error")?.key, "app", "app error → app area")

// MARK: locked_keys
let locked = P.lockedKeys(fromConfigRoot: ["locked_keys": ["admin_role_matrix", "review_account_ids"], "values": [:]])
check(locked, ["admin_role_matrix", "review_account_ids"], "locked_keys parsed")
check(P.isConfigKeyLocked("review_account_ids", lockedKeys: locked, isOwner: false), true, "locked for staff")
check(P.isConfigKeyLocked("review_account_ids", lockedKeys: locked, isOwner: true), false, "never locked for the owner")
check(P.isConfigKeyLocked("photo_reminder_days", lockedKeys: locked, isOwner: false), false, "other keys open")
check(P.lockedKeys(fromConfigRoot: [:]), [], "no locked_keys → none")

// MARK: النصوص (حرفياً)
check(E.Mode.allCases.map(\.title), ["حسب القسم", "حسب العضو"], "the two-option switch")
check(E.sections, ["inbox", "family", "occasions", "metrics", "team", "app"], "six section rows")
check(E.sections.map(E.sectionTitle), ["الوارد", "العائلة", "المناسبات", "الإحصاءات", "الفريق", "النظام"],
      "«الفريق والنظام» shows two rows")
check(P.memberPageTitle(P.twoNames("حسين عبدالمحسن محمد علي")), "صلاحيات حسين عبدالمحسن", "page (أ) title")
check(P.twoNames("تجربة — مدير المحاكي"), "تجربة مدير", "two names skip punctuation-only words")
check(P.memberPageSubtitle("مدير"), "مدير · ما تغيّره هنا له وحده", "page (أ) subtitle")
check(P.sectionPageSubtitle, "من يرى هذا القسم ومن يعدّل فيه", "page (ب) subtitle")
check(P.differsText, "مختلف عن دوره", "overridden mark")
check(P.resetButton, "إرجاع لصلاحيات الدور", "reset button")
check(P.byRoleLabel, "حسب الدور", "by role label")
check(P.exceptionsLabel, "استثناء لعضو معيّن", "exceptions label")
check(P.addException, "＋ إضافة استثناء لعضو", "add exception")
check(P.ownerOnlyFooter, "محرّر الصلاحيات وتغيير الأدوار للمالك وحده دائماً.", "footer")
check(P.notInYourScope, "هذه الصفحة ليست ضمن صلاحياتك", "forbidden message")
check(E.Role.allCases.map(\.definiteTitle), ["المدير", "المراقب", "المشرف"], "roles on page (ب)")
check(P.spoken("الرسائل", on: true, differs: true), "الرسائل: مسموح، مختلف عن دوره", "VoiceOver with override")
check(P.spoken("الرسائل", on: false, differs: false), "الرسائل: غير مسموح", "VoiceOver plain")
check(P.spoken("الرسائل", on: false, differs: false, note: "لا يملكها دور المراقب"), "الرسائل: غير مسموح، لا يملكها دور المراقب",
      "VoiceOver says why it's off")

// MARK: المنتقد ٢ — (١) السطر الرمادي وما لا يملكه الدور
check(P.clarityLine, "الإطفاء يخفي القسم من لوحة الإدارة فقط. ما يقدر عليه الدور في الشجرة يبقى كما هو — لإيقافه غيّر الدور.",
      "clarity line under the title (pages أ/ب + editor)")
check(E.scopeLine, P.clarityLine, "the editor uses the same line")
func row(_ key: String) -> E.Row { E.catalogue.first { $0.key == key }! }
let msg = row("inbox.messages"), photos = row("inbox.photos"), usage = row("team.usage"), sms = row("team.sms")
check(E.roleCanUse(msg, .admin), true, "messages: admin owns it")
check(E.roleCanUse(msg, .monitor), false, "messages: monitor never")
check(E.roleCanUse(msg, .supervisor), false, "messages: supervisor never")
check(E.roleCanUse(photos, .monitor), true, "photos: monitor owns it")
check(E.roleCanUse(photos, .supervisor), false, "photos: supervisor never")
check(E.roleCanUse(usage, .admin), true, "usage: admin owns it")
check(E.roleCanUse(usage, .monitor), false, "usage: monitor never")
check(E.roleCanUse(usage, .supervisor), false, "usage: supervisor never")
for key in ["occasions.upcoming", "occasions.announce", "occasions.published"] {
    check(E.roleCanUse(row(key), .admin), true, "\(key): admin")
    check(E.roleCanUse(row(key), .supervisor), false, "\(key): supervisor never (announcements = canSendNotifications)")
}
check(E.roleCanUse(row("occasions.cards"), .supervisor), true, "cards: supervisor owns it")
check(E.roleCanUse(row("inbox"), .supervisor), true, "a section header is always owned")
check(E.roleCanUse(msg, nil), true, "no role → not judged")
check(E.notOwnedLine(.monitor), "لا يملكها دور المراقب", "grey line (monitor)")
check(E.notOwnedLine(.supervisor), "لا يملكها دور المشرف", "grey line (supervisor)")
check(E.note(msg, role: .monitor), "لا يملكها دور المراقب", "row note: not owned")
check(E.note(msg, role: .admin), nil, "row note: owned → none")
check(E.note(sms, role: .admin), "تظهر في «التطبيق والنظام»", "team.sms: where staff finds it")
check(E.note(row("team.devices"), role: .monitor), "تظهر في «التطبيق والنظام»", "team.devices: where staff finds it")
check(E.note(row("team.registration"), role: .admin), nil, "registration lives in the team section — no line")
check(E.editable(msg, canManage: true, roleCanUse: E.roleCanUse(msg, .monitor)), false, "not owned → switch disabled")
check(E.editable(msg, canManage: true, roleCanUse: E.roleCanUse(msg, .admin)), true, "owned → switch works")
var monitorLv = P.Levels()
monitorLv.areas = ["inbox": true, "family": true, "occasions": true, "metrics": true, "team": false, "app": false]
monitorLv.items = ["inbox.messages": false, "inbox.photos": true]
let monitorMsg = P.Overrides(items: ["inbox.messages": true])
check(P.differsInSection("inbox", role: monitorLv, roleKind: .monitor, overrides: monitorMsg), false,
      "an override on a row the role can't use is not «different»")
check(P.differsInSection("inbox", role: monitorLv, roleKind: nil, overrides: monitorMsg), true, "…(without the role it would be)")
check(P.diffLine(section: "inbox", role: monitorLv, roleKind: .monitor, overrides: monitorMsg), "مثل دوره",
      "diff line skips rows the role can't use")

// MARK: المنتقد ٢ — (٣) «النظام» و«إعدادات التطبيق» مفتاح واحد يكتب الخانتين
let sys = row("app")
check(E.rows.contains { $0.key == "app.settings" }, false, "no «إعدادات التطبيق» row")
check(E.rows(inSection: "app").map(\.title), ["النظام"], "the «النظام» section is one switch")
check(E.writeOrder(E.cells(of: sys), on: true).map(\.key), ["app.settings", "app"], "ON: item first, then the area")
check(E.writeOrder(E.cells(of: sys), on: false).map(\.key), ["app", "app.settings"], "OFF: area first, then the item")
check(P.roleWrites(sys, on: true, role: admin).map(\.id), ["items:app.settings", "areas:app"], "role ON writes both cells")
var adminSys = admin
adminSys.areas["app"] = true
adminSys.items["app.settings"] = true
check(P.roleWrites(sys, on: false, role: adminSys).map(\.id), ["areas:app", "items:app.settings"], "role OFF writes both cells")
var half = admin
half.areas["app"] = true
check(P.roleWrites(sys, on: true, role: half).map(\.id), ["items:app.settings"], "only the cell that isn't ON yet")
check(E.isOn(sys) { half.value($0.group, $0.key) ?? false }, false, "«النظام» shows ON only when both cells are ON")
check(E.isOn(sys) { adminSys.value($0.group, $0.key) ?? false }, true, "both ON → ON")
check(P.roleWrites(row("team.sms"), on: true, role: admin).map(\.id), ["items:team.sms"], "a plain row writes one cell")
let mw = P.memberWrites(sys, on: true, role: admin, overrides: none)
check(mw.map { "\($0.group.rawValue).\($0.key)=\($0.value ?? "null")" }, ["items.app.settings=edit", "areas.app=edit"],
      "member ON (role OFF) → edit on both, item first")
let sysOn = P.Overrides(areas: ["app": true], items: ["app.settings": true])
let mwOff = P.memberWrites(sys, on: false, role: admin, overrides: sysOn)
check(mwOff.map { "\($0.group.rawValue).\($0.key)=\($0.value ?? "null")" }, ["areas.app=null", "items.app.settings=null"],
      "member back OFF = the role's value → null on both (override cleared), area first")
check(P.memberWrites(sys, on: false, role: admin, overrides: none).count, 0, "no write when nothing changes")
check(P.memberWrites(sys, on: true, role: admin, overrides: P.Overrides(areas: ["app": true])).map(\.key), ["app.settings"],
      "only the missing cell is written")
check(P.rowValue(sys, role: admin, overrides: sysOn), true, "member «النظام» ON via both overrides")
check(P.rowValue(sys, role: admin, overrides: P.Overrides(areas: ["app": true])), false, "area alone isn't «النظام» ON")
check(P.rowDiffers(sys, role: admin, overrides: sysOn), true, "«النظام» ON for him differs from his role")
check(P.rowDiffers(sys, role: admin, overrides: P.Overrides(areas: ["app": true])), false,
      "a half override that doesn't change what shows is not «different»")
check(P.diffLine(section: "app", role: admin, overrides: sysOn), "مسموح بدل ممنوع", "«النظام» diff = the words only")
check(P.membersWithOverrides(inSection: "app", members: [a], roles: [a.lowercased(): (.admin, admin)],
                             overrides: [a.lowercased(): sysOn]), [a], "«النظام» exception listed")

// MARK: المنتقد ٢ — (٦) الاستثناء المساوي للدور لا يُذكر، ورأس الدور بعدده
let same = P.Overrides(items: ["inbox.photos": true])          // = دوره
let other = P.Overrides(items: ["inbox.photos": false])        // ≠ دوره
let d = "dddddddd-0000-0000-0000-000000000004"
check(P.membersWithOverrides(inSection: "inbox", members: [a, d], roles: [a.lowercased(): (.admin, admin), d: (.admin, admin)],
                             overrides: [a.lowercased(): same, d: other]), [d],
      "an exception whose values all equal the role is not listed")
check(P.membersWithOverrides(inSection: "inbox", members: [d], roles: [d: (.monitor, monitorLv)],
                             overrides: [d: P.Overrides(items: ["inbox.messages": true])]), [],
      "an override on a row the role can't use is not listed")
check(E.Role.admin.headerTitle(count: 3), "المدير — كل المدراء (3)", "admin header with count")
check(E.Role.monitor.headerTitle(count: 2), "المراقب — كل المراقبين (2)", "monitor header with count")
check(E.Role.supervisor.headerTitle(count: 0), "المشرف — كل المشرفين (0)", "supervisor header with count")

// MARK: المنتقد ٢ — (٥) المنتقي و«حسب العضو»: الفريق النشط بلا حسابات التجربة
let review: Set<String> = ["eeeeeeee-0000-0000-0000-000000000005"]
func listed(_ role: String, _ status: String?, dead: Bool = false, name: String = "حسين عبدالمحسن",
            id: String = "ffffffff-0000-0000-0000-000000000006") -> Bool {
    P.isListedStaff(role: role, status: status, isDeceased: dead, name: name, id: id, reviewIds: review)
}
check(listed("admin", "active"), true, "active admin listed")
check(listed("monitor", "active"), true, "active monitor listed")
check(listed("supervisor", "active"), true, "active supervisor listed")
check(listed("admin", "frozen"), false, "frozen staff not listed")
check(listed("admin", "pending"), false, "pending staff not listed")
check(listed("admin", nil), false, "no status = not active")
check(listed("admin", "active", dead: true), false, "deceased not listed")
check(listed("owner", "active"), false, "owners never in the lists")
check(listed("member", "active"), false, "members never in the lists")
check(listed("admin", "active", name: "تجربة — مدير المحاكي"), false, "the test admin «تجربة —» not listed")
check(listed("admin", "active", name: "  تجربة—مراقب"), false, "…with any spacing")
check(listed("admin", "active", name: "تجربة عبدالله"), true, "a real name starting with «تجربة» but no dash is listed")
check(listed("admin", "active", id: "EEEEEEEE-0000-0000-0000-000000000005"), false, "review account (any case) not listed")

// MARK: المنتقد ٢ — (٢) المحفوظ على الجهاز: قبل الردّ وبلا اتصال
check(P.memberFooterLine, "يصله التغيير عند فتحه الإدارة أو سحب الصفحة للتحديث.", "page (أ) footer line")
let suite = "pm1-saved-permissions-test"
let defaults = UserDefaults(suiteName: suite)!
defaults.removePersistentDomain(forName: suite)
let cache = P.SavedPermissions(defaults: defaults)
check(cache.load(a) == nil, true, "nothing saved yet → nil (the role matrix is used)")
let reply = try! JSONSerialization.data(withJSONObject: mine)
check(cache.save(reply, for: a)?.effective.items["team.sms"], true, "a good reply is saved")
check(cache.load(a)?.effective.items["team.sms"], true, "…and read back (next launch, before the server answers)")
check(cache.load(a.lowercased())?.memberId, a.lowercased(), "lookup is case-insensitive")
let broken = try! JSONSerialization.data(withJSONObject: ["member_id": a])
check(cache.save(broken, for: a) == nil, true, "a reply without effective is not saved")
check(cache.load(a)?.effective.items["team.sms"], true, "…the last good value stays (failure keeps it)")
check(cache.save(reply, for: b) == nil, true, "a reply for another member is never saved under this id")
check(cache.load(b) == nil, true, "…so B has nothing")
check(P.SavedPermissions.key(a), "admin.myPermissions.v1." + a.lowercased(), "one key per member id")
let saved = cache.load(a)
check(P.pick(current: nil, saved: saved, memberId: a, role: "admin")?.effective.items["team.sms"], true,
      "offline / before the reply: the saved value is used")
var newer = mine
newer["effective"] = ["areas": ["team": "edit"], "items": ["team.sms": "none"]]
let fresh = P.member(fromJSON: newer)
check(P.pick(current: fresh, saved: saved, memberId: a, role: "admin")?.effective.items["team.sms"], false,
      "this session's reply beats the saved one")
check(P.pick(current: nil, saved: saved, memberId: a, role: "monitor") == nil, true,
      "role changed → nothing (role matrix until a new reply)")
check(P.pick(current: nil, saved: saved, memberId: b, role: "admin") == nil, true, "another account → nothing")
check(P.pick(current: fresh, saved: nil, memberId: b, role: "admin") == nil, true, "a reply for someone else is ignored")
defaults.removePersistentDomain(forName: suite)

if failures == 0 { print("ALL PASS") } else { print("\(failures) FAILURES"); exit(1) }
