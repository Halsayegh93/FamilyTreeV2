// فحص منطق محرّر «صلاحيات الأدوار» (Views/Features/Admin/AdminRolesEditor.swift، عيّنة تنظيم الإدارة ٢٠٢٦-١١-٣٠ الجزء ٨،
// وإصلاحات المنتقد + قرار المالك «مفتاح تشغيل بلا كلمات» + «حسب القسم · حسب العضو» والبنود الأربعة مفتوحة، وإصلاحات المنتقد ٢:
// «النظام» مفتاح واحد بخانتين، وما لا يملكه الدور معطّل، والسطر الرمادي الجديد) — بلا محاكي:
//   xcrun swiftc -D ADMIN_LOGIC_TEST -o /tmp/re1-logic \
//     FamilyTreeV2/FamilyTreeV2/Views/Features/Admin/AdminContracts.swift \
//     FamilyTreeV2/FamilyTreeV2/Views/Features/Admin/AdminRolesEditor.swift tests/admin-redesign/RE1/main.swift && /tmp/re1-logic
import Foundation

var failures = 0
func check<T: Equatable>(_ got: T, _ want: T, _ label: String) {
    if got == want { print("PASS \(label)") } else { print("FAIL \(label): got \(got) want \(want)"); failures += 1 }
}

L10n.isArabic = true
typealias L = AdminRolesEditorLogic

// MARK: الصفوف = مفاتيح موجودة فقط (لا مفتاح جديد على السيرفر)
let rows = L.rows
func row(_ key: String) -> L.Row { L.catalogue.first { $0.key == key }! }
check(rows.filter { $0.group == .areas }.allSatisfy { L.serverAreas.contains($0.key) }, true, "every area row is a server area key")
check(rows.filter { $0.group == .items }.allSatisfy { L.serverItems.contains($0.key) }, true, "every item row is a server item key")
check(Set(rows.map(\.id)).count, rows.count, "no row twice")
check(rows.map(\.title), ["الوارد", "الرسائل", "الصور المقترحة", "إعدادات الموافقات", "العائلة", "المناسبات", "القادم",
                          "الإعلانات", "بطاقات التهنئة", "المنشور", "الإحصاءات", "الفريق", "فريق الإدارة",
                          "الاستخدام", "رسائل رمز الدخول", "الأجهزة", "التسجيل والمنع", "النظام"],
      "rows in the sample's order and words («الفريق والنظام» = «الفريق» + «النظام»؛ «إعدادات التطبيق» داخل «النظام»)")
check(L.catalogue.map(\.key).last, "app.settings", "the catalogue still names app.settings (merged, no row)")
check(L.cells(of: row("app")).map(\.key), ["app", "app.settings"], "«النظام» writes areas.app + items.app.settings")
check(L.cells(of: row("team")).map(\.key), ["team"], "other headers write their own cell only")
check(L.cells(of: row("team.sms")).map(\.key), ["team.sms"], "an item writes its own cell only")
check(rows.filter(\.isHeader).map(\.key), ["inbox", "family", "occasions", "metrics", "team", "app"], "six area headers")
check(rows.filter { $0.group == .items }.allSatisfy { item in rows.contains { $0.isHeader && $0.key == L.area(of: item) } },
      true, "every item sits under its server area (prefix)")

// MARK: البنود الأربعة (كانت للمالك وحده) — صارت قابلة للاختيار، لا قفل في المحرّر (قرار المالك ٢٠٢٦-١١-٣٠)
let sms = row("team.sms")
let messages = row("inbox.messages")
for key in L.formerlyOwnerOnly {
    check(L.editable(row(key), canManage: true), true, "\(key): a switch for the owner")
}
check(L.editable(messages, canManage: true), true, "owner edits a normal row")
check(L.editable(messages, canManage: false), false, "admin: view only")
check(L.editable(messages, canManage: true, loaded: false), false, "saving disabled until the matrix loaded")
check(L.editable(messages, canManage: true, hiddenWithArea: true), false, "an item under an OFF area is disabled")

// MARK: المفاتيح بلا صفّ (تبقى كما هي)
check(L.unexposedKeys, ["today.attention", "today.census", "today.system_status", "today.megaphone",
                        "metrics.family", "metrics.approvals"], "keys the sample does not show")

// MARK: الكتابة — خانة واحدة (`set_admin_role_matrix_cell`)، لا الجدول كاملاً
check(L.cellPath(messages), ["items", "inbox.messages"], "item path = {items, key}")
check(L.cellPath(row("inbox")), ["areas", "inbox"], "area path = {areas, key}")
check(L.cellPath(row("metrics")), ["areas", "metrics"], "area path (metrics)")
check(L.written(on: true), .edit, "switch ON writes «edit»")
check(L.written(on: false), .none, "switch OFF writes «none»")
check(L.written(on: true).rawValue, "edit", "server value edit")
check(L.written(on: false).rawValue, "none", "server value none")
check(L.isOn(.edit), true, "edit = ON")
check(L.isOn(.read), true, "stored «read» shows ON (server converts read→edit)")
check(L.isOn(.none), false, "none = OFF")
let reply: [String: Any] = ["key": "admin_role_matrix", "is_default": false,
                            "value": ["admin": ["areas": ["inbox": "edit"], "items": ["inbox.messages": "none"]]]]
let matrix = L.matrix(fromResponse: reply)
check(((matrix?["admin"] as? [String: Any])?["items"] as? [String: Any])?["inbox.messages"] as? String, "none",
      "the cache takes the full matrix from the RPC reply")
check(L.matrix(fromResponse: ["key": "admin_role_matrix"]) == nil, true, "a reply without value → no cache write")

// MARK: الجلب عند الفتح
check(L.Load.loading.canSave, false, "loading: no saving")
check(L.Load.failed.canSave, false, "failed: no saving")
check(L.Load.loaded.canSave, true, "loaded: saving on")

// MARK: البند وقسمه — رمادي «مخفية مع القسم» تحت قسم مطفأ
check(L.area(of: messages), "inbox", "inbox.messages belongs to «الوارد»")
check(L.area(of: row("occasions.cards")), "occasions", "occasions.cards belongs to «المناسبات»")
check(L.area(of: row("team.usage")), "team", "team.usage belongs to «الفريق»")
check(L.area(of: row("app.settings")), "app", "app.settings belongs to «النظام»")
check(L.area(of: row("inbox")), nil, "a header has no parent")
check(L.hiddenWithArea(messages, areaOn: false), true, "item under an OFF area → greyed")
check(L.hiddenWithArea(messages, areaOn: true), false, "item under an ON area → normal")
check(L.hiddenWithArea(row("inbox"), areaOn: false), false, "the header itself is never greyed")
check(L.hiddenWithArea(sms, areaOn: false), true, "the former owner-only rows grey with their area too")
check(L.hiddenWithArea(row("app.settings"), areaOn: nil), false, "no area value → not greyed")
check(L.showsHiddenLine(row("inbox"), on: false), true, "«مخفية مع القسم» under an OFF area with items")
check(L.showsHiddenLine(row("inbox"), on: true), false, "no line when the area is ON")
check(L.showsHiddenLine(row("family"), on: false), false, "no line for an area without items")
check(L.showsHiddenLine(row("team"), on: false), true, "team has items → line")
check(L.showsHiddenLine(row("app"), on: false), false, "«النظام» is one switch now — no items, no line")
check(L.rows(inSection: "team").map(\.key), ["team", "team.members", "team.usage", "team.sms", "team.devices", "team.registration"],
      "section rows: header then its items")
check(L.showsHiddenLine(messages, on: false), false, "never under an item")

// MARK: الكلمات
check(L.scopeLine, "الإطفاء يخفي القسم من لوحة الإدارة فقط. ما يقدر عليه الدور في الشجرة يبقى كما هو — لإيقافه غيّر الدور.",
      "the grey clarity line (critic 2)")
check(L.hiddenWithAreaText, "مخفية مع القسم", "hidden-with-area word")
check(L.guidesDoor, "ماذا يقدر كل دور", "role guides door")
check(L.spoken(messages, on: true), "الرسائل: مسموح", "VoiceOver ON")
check(L.spoken(messages, on: false), "الرسائل: غير مسموح", "VoiceOver OFF")
check(L.Level.allCases.map(\.rawValue), ["edit", "read", "none"], "levels = server values")
check(L.Role.allCases.map(\.title), ["مدير", "مراقب", "مشرف"], "role words")
check(L.Role.allCases.map(\.rawValue), ["admin", "monitor", "supervisor"], "role keys (owners never in the matrix)")

if failures == 0 { print("ALL PASS") } else { print("\(failures) FAILURES"); exit(1) }
