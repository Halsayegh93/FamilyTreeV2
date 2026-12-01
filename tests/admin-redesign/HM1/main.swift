// «المخفيون» — منطق الصفّ (من أخفاه، بطلب من، الشجرتان) + إصلاحات المنتقد ٢٠٢٦-١١-٣٠ (البند ١٦: «لا نعرف من أخفاه — قبل
// 30 نوفمبر»، التاريخ بالسنة إن لم يكن هذا العام، «بطلب منه/منها» بـ`requested_by` لا بالاسم)
//   xcrun swiftc -D ADMIN_LOGIC_TEST -o /tmp/hm1-logic \
//     FamilyTreeV2/FamilyTreeV2/Views/Features/Admin/AdminContracts.swift \
//     FamilyTreeV2/FamilyTreeV2/Views/Features/Admin/AdminAppAreaLogic.swift \
//     FamilyTreeV2/FamilyTreeV2/Views/Features/Admin/AdminHiddenMembers.swift tests/admin-redesign/HM1/main.swift && /tmp/hm1-logic
import Foundation

L10n.isArabic = true

var failures = 0
func check<T: Equatable>(_ got: T, _ want: T, _ what: String) {
    if got != want { failures += 1; print("FAIL \(what): got \(got) want \(want)") } else { print("ok   \(what)") }
}
typealias L = AdminHiddenMembersLogic
func row(_ tree: String, _ name: String, gender: String? = "male", by: String? = nil, family: Bool = false,
         reqBy: UUID? = nil, req: String? = nil, id: UUID = UUID()) -> AdminHiddenMember {
    let json: [String: Any?] = ["id": id.uuidString, "tree": tree, "full_name": name, "gender": gender, "is_deceased": false,
                                "hidden_at": nil, "hidden_by": nil, "hidden_by_name": by, "hidden_by_family": family,
                                "requested_by": reqBy?.uuidString, "requested_by_name": req, "requested_at": nil]
    let data = try! JSONSerialization.data(withJSONObject: json.mapValues { $0 ?? NSNull() })
    return try! JSONDecoder().decode(AdminHiddenMember.self, from: data)
}

var cal = Calendar(identifier: .gregorian)
cal.timeZone = TimeZone(identifier: "Asia/Kuwait")!
let now2026 = cal.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 12))!
let now2027 = cal.date(from: DateComponents(year: 2027, month: 3, day: 2, hour: 12))!

// MARK: فكّ الصفّ — `requested_by` من السيرفر (الترحيل 20261130200000)
let selfId = UUID()
let man = row("men", "حسين خالد جعفر محمد حسين حسن", by: "حسن صلاح عبدالحميد حسن", reqBy: selfId,
              req: "حسين خالد جعفر محمد حسين حسن", id: selfId)
check(man.requestedBy, selfId, "requested_by decodes")
let raw = #"{"id":"\#(UUID().uuidString)","tree":"men","full_name":"س","gender":"male","is_deceased":false,"hidden_at":null,"hidden_by":null,"hidden_by_name":null,"hidden_by_family":false,"requested_by_name":null,"requested_at":null}"#
check((try? JSONDecoder().decode(AdminHiddenMember.self, from: Data(raw.utf8)))?.requestedBy == nil, true,
      "a row without requested_by still decodes (nil)")

// MARK: السطر الأول
check(L.byLine(man, date: "25 نوفمبر", now: now2026, calendar: cal), "أخفاه حسن صلاح عبدالحميد · 25 نوفمبر",
      "known hider + date (3-part name)")
check(L.shortName("حسين خالد جعفر محمد حسين حسن"), "حسين خالد جعفر محمد", "4-part name")
let unknown = row("women", "فاطمة حسن الخرس", gender: "female")
check(L.byLine(unknown, date: nil, now: now2026, calendar: cal), "لا نعرف من أخفاها — قبل 30 نوفمبر", "unknown hider, female")
let unknownMan = row("men", "طلال حسن")
check(L.byLine(unknownMan, date: nil, now: now2026, calendar: cal), "لا نعرف من أخفاه — قبل 30 نوفمبر", "unknown hider, male")
check(L.byLine(unknownMan, date: nil, now: now2027, calendar: cal), "لا نعرف من أخفاه — قبل 30 نوفمبر 2026",
      "unknown hider next year → with the year")
let fam = row("women", "سارة شهد", gender: "female", by: "عبدالله", family: true)
check(L.byLine(fam, date: "3 نوفمبر", now: now2026, calendar: cal), "أخفاها أهلها · 3 نوفمبر", "family-hidden wins over hider name")

// التاريخ بالسنة إن لم يكن هذا العام (`AdminAppLogic.dayMonth`)
let thisYear = cal.date(from: DateComponents(year: 2026, month: 11, day: 25))!
let lastYear = cal.date(from: DateComponents(year: 2025, month: 7, day: 21))!
check(AdminAppLogic.dayMonth(thisYear, now: now2026, calendar: cal), "25 نوفمبر", "this year: day + month")
check(AdminAppLogic.dayMonth(lastYear, now: now2026, calendar: cal), "21 يوليو 2025", "another year: with the year")
check(L.byLine(man, date: AdminAppLogic.dayMonth(lastYear, now: now2026, calendar: cal), now: now2026, calendar: cal),
      "أخفاه حسن صلاح عبدالحميد · 21 يوليو 2025", "by-line carries the year when not this year")

// MARK: «بطلب من» — بالمعرّف لا بالاسم
check(L.requestLine(man), "بطلب منه", "requested_by == id → at his request")
let herId = UUID()
let her = row("women", "مريم علي", gender: "female", reqBy: herId, req: "مريم علي", id: herId)
check(L.requestLine(her), "بطلب منها", "requested_by == id → at her request")
let namesake = row("men", "حسين خالد", reqBy: UUID(), req: "حسين خالد")
check(L.requestLine(namesake), "بطلب من حسين خالد", "same name, another person → «بطلب من …» (not «منه»)")
check(L.requestLine(unknown) == nil, true, "no request line")
let other = row("men", "طلال", reqBy: UUID(), req: "ناصر يوسف ناصر المحمدعلي")
check(L.requestLine(other), "بطلب من ناصر يوسف ناصر", "request by someone else")

// MARK: القسمان
let parts = L.split([man, unknown, fam, other])
check(parts.men.count, 2, "males (any tree)")
check(parts.women.count, 2, "females (any tree)")
let womenSon = row("women", "مريم شهد", gender: "female")
let maleInWomen = row("women", "عبدالوهاب شهد")
check(L.split([womenSon, maleInWomen]).men.map(\.fullName), ["عبدالوهاب شهد"], "male node in women tree → «الرجال»")
let same = UUID()
let a1 = row("men", "حسين خالد", id: same)
let a2 = row("women", "حسين خالد", by: "حسن صلاح", id: same)
let merged = L.split([a1, a2]).men
check(merged.count, 1, "same person in both trees → one row")
check(merged.first?.hiddenByName, "حسن صلاح", "keeps the row that knows who hid")
check(merged.first?.isMenTree, false, "…the women-tree row (opens the woman's box by id)")

print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
