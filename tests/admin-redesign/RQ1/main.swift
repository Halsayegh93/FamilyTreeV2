// فحص «طلب تعديل» الموحّد في الشجرتين (الوحدة RQ1، المالك ٢٠٢٦-١١-٣٠ «ابيك توحد و تم طبق المقترح» + «أ — ٣ في الصف»)
// المواصفة: requests-unify-spec.md (البنود ١–٨) — بلا محاكي ولا سيرفر:
//   xcrun swiftc -D ADMIN_LOGIC_TEST -o /private/tmp/claude-501/rq1-logic \
//     FamilyTreeV2/FamilyTreeV2/Views/Features/Admin/AdminContracts.swift \
//     FamilyTreeV2/FamilyTreeV2/Views/Features/Tree/MemberCardLogic.swift \
//     FamilyTreeV2/FamilyTreeV2/Components/Shared/TreeLifeSpanText.swift tests/admin-redesign/RQ1/main.swift \
//     && /private/tmp/claude-501/rq1-logic
//
// ما يُفحص: الترتيب الواحد (الأقارب ← البيانات ← الوفاة ← «طلب آخر» ← الإخفاء آخراً) · الأسماء («ابن أو بنت»، «تاريخ وفاة»،
// «إخفاء من الشجرة») · الألوان · شريط الإخفاء (كلامه بالجنس، معطّل لمن له أسرة مرتبطة بقاعدة السيرفر، «حذف من عائلتي») ·
// لا سطر تحت الخانة إلا «طلبك قيد المراجعة» · صفوف الشبكة (٣ في الصف، الناقص في الوسط، ٢ من أحجام إمكانية الوصول) ·
// حمولة «تاريخ وفاة» (`deceased` بالتاريخ) · سطر السنوات بلا «0000».
import Foundation

var failures = 0
func check<T: Equatable>(_ got: T, _ want: T, _ label: String) {
    if got == want { print("PASS \(label)") } else { print("FAIL \(label): got \(got) want \(want)"); failures += 1 }
}

L10n.isArabic = true
typealias L = MemberCardLogic

// MARK: البند ١ — الترتيب الواحد، والإخفاء آخراً

check(L.familyKinds(isFemale: false, isDeceased: false),
      ["add", "edit_name", "edit_birth", "add_photo", "deceased", "delete"], "رجل حيّ: ابن ← اسم ← ميلاد ← صورة ← وفاة ← إخفاء")
check(L.familyKinds(isFemale: false, isDeceased: true),
      ["add", "edit_name", "edit_birth", "add_photo", "add_death_date", "delete"], "رجل متوفى: الصورة قبل «تاريخ وفاة»")
check(L.familyKinds(isFemale: true, isDeceased: true), ["add", "edit_name", "edit_birth", "add_death_date", "delete"],
      "أنثى متوفاة في شجرة العائلة: بلا صورة")

// فاطمة (زوجة من خارج العائلة، متوفاة، لها زوج، بلا أم مسجّلة) — مثال العيّنة
let fatima = L.womenRequestIds(isFemale: true, hasHusband: true, hasMother: false, isFatherNode: false,
                               isDeceased: true, age: nil)
check(fatima, ["child", "addMother", "req.editName", "req.editBirth", "req.deathDate", "req.other", "req.delete"],
      "متوفاة: ابن أو بنت ← أم ← اسم ← ميلاد ← تاريخ وفاة ← طلب آخر ← إخفاء")
check(L.womenRequestIds(isFemale: true, hasHusband: false, hasMother: true, isFatherNode: false, isDeceased: false, age: 30),
      ["child", "husband", "req.editName", "req.editBirth", "req.deceased", "req.other", "req.delete"], "حيّة: «تسجيل وفاة» كما هو")
check(L.womenRequestIds(isFemale: false, hasHusband: false, hasMother: true, isFatherNode: false, isDeceased: false, age: 40,
                        hasPhoto: true),
      ["child", "wife", "req.editName", "req.editBirth", "req.addPhoto", "req.deceased", "req.other", "req.delete"],
      "زوج البنت من خارج العائلة: «إضافة صورة» مع البيانات قبل الوفاة")
for ids in [fatima, L.familyKinds(isFemale: false, isDeceased: false)] {
    check(ids.last.map(L.isHideTile), true, "الإخفاء آخر القائمة")
    let split = L.splitHide(ids)
    check(split.grid.contains(where: L.isHideTile), false, "الشبكة بلا الإخفاء (شريط وحده بعرض المربّع)")
    check(split.hide != nil, true, "شريط الإخفاء موجود")
}
// الألوان بالترتيب: أخضر ← كحلي ← رمادي ← بترولي ← أحمر — لا رجوع للون قبله
let tones = fatima.map(L.requestTone)
check(tones, [.add, .add, .edit, .edit, .record, .other, .delete], "ألوان فاطمة بالترتيب")
check(L.familyKinds(isFemale: false, isDeceased: true).map(L.requestTone), [.add, .edit, .edit, .edit, .record, .delete],
      "ألوان رجل متوفى بالترتيب")

// MARK: البندان ٢ و٥ و٦ — الأسماء

check(L.requestTitle("add"), "ابن", "شجرة العائلة: «ابن»")
check(L.requestTitle("delete"), "إخفاء من الشجرة", "البند ٢: شجرة العائلة «إخفاء من الشجرة» (كانت «حذف من الشجرة»)")
check(L.requestTitle("req.delete"), "إخفاء من الشجرة", "البند ٢: شجرة النساء «إخفاء من الشجرة» (كانت «طلب حذف»)")
check(L.requestTitle("req.deathDate"), "تاريخ وفاة", "البند ٦: «تاريخ وفاة» للمتوفّاة")
check(L.requestTitle("add_death_date"), L.requestTitle("req.deathDate"), "«تاريخ وفاة» الاسم نفسه في الشجرتين")
check(L.requestTitle("req.deceased"), "تسجيل وفاة", "الحيّة: «تسجيل وفاة»")
check(L.requestTitle("req.other"), "طلب آخر", "«طلب آخر»")
check(L.requestTitle("addMother"), "إضافة أم", "«إضافة أم»")
check(["edit_name", "edit_birth", "add_photo"].map(L.requestTitle), ["req.editName", "req.editBirth", "req.addPhoto"].map(L.requestTitle),
      "أسماء البيانات واحدة في الشجرتين")

// MARK: لا سطر توضيح تحت الخانة (المالك ٢٠٢٦-١١-٣٠ «لا تحط توضيح») — في العرض، لا في المنطق

// MARK: السطر الفرعي على الأقارب و«طلب آخر» فقط (المالك ٢٠٢٦-١٢-٠١ «طبق الملاحظات»)
check(L.tileSubtitle("child", name: "نوير"), "لـ«نوير»", "إضافة أبناء: لـ«نوير»")
check(L.tileSubtitle("addMother", name: "نوير"), "لـ«نوير»", "إضافة أم: لـ«نوير»")
check(L.tileSubtitle("add", name: "حسن"), "لـ«حسن»", "ابن: لـ«حسن»")
check(L.tileSubtitle("req.other", name: "نوير"), "عن «نوير»", "طلب آخر: عن «نوير»")
check(L.tileSubtitle("edit_name", name: "حسن"), nil, "تعديل اسم: بلا سطر")
check(L.tileSubtitle("req.deathDate", name: "نوير"), nil, "تاريخ وفاة: بلا سطر")
check(L.tileSubtitle("husband", name: "  "), nil, "بلا اسم → لا سطر")
check(L.tileSubtitle("delete", name: "حسن"), nil, "الإخفاء شريط بسطره هو")
check(L.requestTitle("child"), "إضافة أبناء", "«إضافة أبناء» — نمط «إضافة» الواحد")
check(L.requestTitle("add"), "ابن", "شجرة العائلة «ابن» (قرار المالك)")
check(L.requestTitle("husband"), "إضافة زوج", "«إضافة زوج»")

check(L.womenPendingKind("req.deathDate"), "deceased", "«تاريخ وفاة» المعلّق = طلب `deceased`")

// MARK: البند ٢ — شريط الإخفاء وقاعدة «له أسرة مرتبطة»

check(L.hideTile(isFemale: false, hasLinkedFamily: false, viaMyFamily: false),
      .init(title: "إخفاء من الشجرة", note: "يُخفى ويبقى في السجل", enabled: true), "ذكر بلا أسرة: «يُخفى ويبقى في السجل»")
check(L.hideTile(isFemale: true, hasLinkedFamily: false, viaMyFamily: false),
      .init(title: "إخفاء من الشجرة", note: "تُخفى وتبقى في السجل", enabled: true), "أنثى بلا أسرة: «تُخفى وتبقى في السجل»")
check(L.hideTile(isFemale: false, hasLinkedFamily: true, viaMyFamily: false),
      .init(title: "إخفاء من الشجرة", note: "له أسرة مرتبطة", enabled: false), "ذكر له أسرة: معطّل")
check(L.hideTile(isFemale: true, hasLinkedFamily: true, viaMyFamily: false),
      .init(title: "إخفاء من الشجرة", note: "لها أسرة مرتبطة", enabled: false), "أنثى لها أسرة: معطّل")
check(L.hideTile(isFemale: true, hasLinkedFamily: true, viaMyFamily: true),
      .init(title: "حذف من عائلتي", note: "تحذفها من «عائلتي»", enabled: true), "بنته/زوجته عبر «عائلتي»: «حذف من عائلتي» كما كان")
check(L.hideTile(isFemale: false, hasLinkedFamily: false, viaMyFamily: true).note, "تحذفه من «عائلتي»", "ابنه عبر «عائلتي»")

let me = UUID(), kid = UUID(), wife = UUID(), other = UUID(), mom = UUID()
typealias Link = MemberCardLogic.FamilyLink
check(L.hasLinkedFamily(me, in: [Link(id: me, father: nil, mother: mom, husband: nil)]), false,
      "روابطه هو (أمه) لا تمنع إخفاءه")
check(L.hasLinkedFamily(me, in: [Link(id: kid, father: me, mother: nil, husband: nil)]), true, "ابن/بنت أبوه هو (`parent_id`/`father_id`)")
check(L.hasLinkedFamily(me, in: [Link(id: kid, father: nil, mother: me, husband: nil)]), true, "ابن/بنت أمه هي (`mother_id`)")
check(L.hasLinkedFamily(me, in: [Link(id: wife, father: nil, mother: nil, husband: me)]), true, "زوجة زوجها هو (`husband_id`)")
check(L.hasLinkedFamily(me, in: [Link(id: other, father: UUID(), mother: UUID(), husband: UUID())]), false, "لا أحد مرتبط")
check(L.hasLinkedFamily(me, in: [Link(id: me, father: me, mother: nil, husband: nil)]), false, "السجلّ نفسه لا يُعدّ")
// فاطمة لها زوج (`husband_id` عندها هي) بلا أبناء: لا يمنع — كحارس السيرفر (`c.husband_id = node_id` على الآخرين فقط)
check(L.hasLinkedFamily(me, in: [Link(id: me, father: nil, mother: nil, husband: other)]), false,
      "زوجها في سجلّها هي لا يمنع (قاعدة السيرفر)")

// MARK: اختيار «أ» — ٣ في الصف، الناقص في الوسط، ٢ من أحجام إمكانية الوصول

check(L.tileRows(count: 6, columns: 3), [3, 3], "٦ خانات: صفّان كاملان (فاطمة)")
check(L.tileRows(count: 5, columns: 3), [3, 2], "٥ خانات: ٣ ثم ٢ في الوسط (رجل متوفى)")
check(L.tileRows(count: 7, columns: 3), [3, 3, 1], "٧ خانات: ٣ · ٣ · ١ في الوسط")
check(L.tileRows(count: 4, columns: 3), [3, 1], "٤ خانات: ٣ ثم ١ في الوسط")
check(L.tileRows(count: 5, columns: 2), [2, 2, 1], "أحجام إمكانية الوصول: اثنتان في الصف")
check(L.tileRows(count: 0, columns: 3), [], "لا خانات")

// MARK: البند ٦ — حمولة «تاريخ وفاة» (`deceased` بالتاريخ)

check(L.womenEditData("deathDate", name: nil, date: "1940-05-01"), .init(kind: "deceased", death: "1940-05-01"),
      "«تاريخ وفاة» يرسل `deceased` بالتاريخ")
check(L.womenEditData("deathDate", name: nil, date: nil), nil, "«تاريخ وفاة» بلا تاريخ لا يُرسل تلقائياً")
check(L.womenEditData("deceased", name: nil, date: nil), .init(kind: "deceased"), "«تسجيل وفاة» بلا تاريخ كما كان")
check(L.womenEditData("deceased", name: nil, date: "2026-11-01"), .init(kind: "deceased", death: "2026-11-01"), "«تسجيل وفاة» بتاريخ")
check(L.womenEditData("editName", name: "فاطمة", date: nil), .init(kind: "edit_name", name: "فاطمة"), "تعديل اسم")
check(L.womenEditData("editBirth", name: nil, date: "1900-01-01"), .init(kind: "edit_birth", birth: "1900-01-01"), "تعديل ميلاد")
check(L.womenEditData("delete", name: nil, date: nil), .init(kind: "delete"), "إخفاء = `delete` (السيرفر يخفي)")
check(L.womenEditData("other", name: nil, date: nil), nil, "«طلب آخر» يدوي")

// MARK: البند ٨ — سطر السنوات بلا «0000»

let rlm = "\u{200F}"
check(TreeLifeSpanText.span(birthYear: nil, deathYear: "1940"), rlm + "توفي \u{2067}1940م\u{2069}", "علي/ابراهيم: «توفي 1940م» (كان «0000م - 1940م»)")
check(TreeLifeSpanText.span(birthYear: "1920", deathYear: "1990"), rlm + "\u{2067}1920م\u{2069} - \u{2067}1990م\u{2069}", "السنتان كما كانتا")

print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
