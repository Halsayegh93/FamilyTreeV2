// فحص منطق «العائلة» و«المناسبات والإعلانات» بترتيب «الوارد» (Views/Features/Admin/AdminSectionLooks.swift، اختيار المالك
// ٢٠٢٦-١٢-٠١ — «العائلة» «أ»، «المناسبات» «أ»؛ المواصفة reports/app-review/admin-org/sections-2026-12-01/spec.md) — بلا محاكي:
//   xcrun swiftc -D ADMIN_LOGIC_TEST -o /tmp/sl1-logic \
//     FamilyTreeV2/FamilyTreeV2/Views/Features/Admin/AdminContracts.swift \
//     FamilyTreeV2/FamilyTreeV2/Views/Features/Admin/AdminReviewTiles.swift \
//     FamilyTreeV2/FamilyTreeV2/Views/Features/Admin/AdminOccasionsLogic.swift \
//     FamilyTreeV2/FamilyTreeV2/Views/Features/Admin/AdminSectionLooks.swift tests/admin-redesign/SL1/main.swift && /tmp/sl1-logic
// الأندرويد ينفّذ الأسماء والقيم نفسها — هذا الملف هو الجدول المرجعي لهما.
import Foundation

var failures = 0
func check<T: Equatable>(_ got: T, _ want: T, _ label: String) {
    if got == want { print("PASS \(label)") } else { print("FAIL \(label): got \(got) want \(want)"); failures += 1 }
}

L10n.isArabic = true
typealias M = AdminMemberStatusLook
let year = 2026

// MARK: ١) حال العضو ← (الكلمة، لون الكلمة، تعبئة المربّع، الرمز)
let reg = M.make(.registered, birthDate: "1991-04-12", currentYear: year)
check(reg.word, "مسجّل", "registered word")
check(reg.ink, .primary, "registered word colour = primary (#172536 / #7FA8D6)")
check(reg.badge, .primaryFill, "registered square = primaryFill (#172536 / #2B5F90)")
check(reg.icon, .personCheck, "registered icon = person ✓")
check(reg.detail, "مواليد 1991", "living: birth year")
check(reg.line, "مسجّل · مواليد 1991", "line = word · detail")

let dead = M.make(.deceased, birthDate: "1940-01-01", deathDate: "2019-07-03", currentYear: year)
check(dead.word, "متوفى", "deceased word")
check(dead.ink, .slate, "deceased word colour = slate")
check(dead.badge, .slateFill, "deceased square = slateFill")
check(dead.icon, .leaf, "deceased icon = leaf")
check(dead.detail, "عام 2019", "deceased: death year (not birth year)")

let frozen = M.make(.frozen, birthDate: "2003", currentYear: year)
check(frozen.word, "موقوف", "frozen word")
check(frozen.ink, .textSecondary, "frozen word colour = textSecondary (#4A5560 / #C9CED5)")
check(frozen.badge, .inkMutedFill, "frozen square = inkMutedFill (#4A5560 fixed)")
check(frozen.icon, .lock, "frozen icon = lock")
check(frozen.detail, "مواليد 2003", "year-only birth date «2003»")

let tree = M.make(.treeOnly, birthDate: "1958-02-01", currentYear: year)
check(tree.word, "بدون حساب", "tree-only word")
check(tree.ink, .textTertiary, "tree-only word colour = textTertiary (grey)")
check(tree.badge, nil, "tree-only: no square (the quiet majority)")
check(tree.icon, nil, "tree-only: no icon")
check(tree.line, "بدون حساب · مواليد 1958", "tree-only line")

check(Set(M.Kind.allCases.map(\.rawValue)), ["registered", "deceased", "frozen", "treeOnly"],
      "four states — no «قيد المراجعة» (pending joins live in the inbox)")

// المؤنث
check(M.make(.registered, female: true).word, "مسجّلة", "female registered")
check(M.make(.deceased, female: true).word, "متوفاة", "female deceased")
check(M.make(.frozen, female: true).word, "موقوفة", "female frozen")
check(M.make(.treeOnly, female: true).word, "بدون حساب", "female tree-only (same word)")

// التفاصيل من البيانات وحدها — لا تُخترع
check(M.make(.registered, birthDate: nil, currentYear: year).detail, nil, "no birth date → word alone")
check(M.make(.registered, birthDate: nil, currentYear: year).line, "مسجّل", "word alone line")
check(M.make(.registered, birthDate: "", currentYear: year).detail, nil, "empty birth date → nothing")
check(M.make(.registered, birthDate: "abcd-01-01", currentYear: year).detail, nil, "garbage → nothing")
check(M.make(.registered, birthDate: "2031-01-01", currentYear: year).detail, nil, "future year → nothing")
check(M.make(.registered, birthDate: "0000-00-00", currentYear: year).detail, nil, "zero year → nothing")
check(M.make(.deceased, deathDate: nil, currentYear: year).detail, nil, "deceased without death date → word alone")
check(M.make(.deceased, birthDate: "1950-01-01", deathDate: nil, currentYear: year).detail, nil,
      "deceased without death year does NOT fall back to birth year")
check(M.make(.deceased, deathDate: "1440-01-01", currentYear: year).detail, "عام 1440 هـ", "hijri death year marked «هـ»")
check(M.make(.treeOnly, birthDate: "1380-01-01", currentYear: year).detail, "مواليد 1380 هـ", "hijri birth year marked «هـ»")

// إخفاء الميلاد يُحترم
check(M.make(.registered, birthDate: "1991-04-12", birthHidden: true, viewerSeesHidden: false, currentYear: year).detail, nil,
      "hidden birth date not written for a viewer without the right (monitor/supervisor)")
check(M.make(.registered, birthDate: "1991-04-12", birthHidden: true, viewerSeesHidden: true, currentYear: year).detail,
      "مواليد 1991", "owner/admin still see the hidden birth year")
check(M.make(.deceased, deathDate: "2019-01-01", birthHidden: true, viewerSeesHidden: false, currentYear: year).detail,
      "عام 2019", "hidden birth does not hide the death year")

// سطر المراجعة يغلب السنة (نتائج «لم يدخلوا 21 يوماً»، وسطر الزوج للنساء)
check(M.make(.registered, birthDate: "1991-04-12", note: "آخر دخول قبل 3 أيام", currentYear: year).line,
      "مسجّل · آخر دخول قبل 3 أيام", "review note replaces the year")
check(M.make(.registered, birthDate: "1991-04-12", note: "  ", currentYear: year).detail, "مواليد 1991",
      "blank note ignored")
check(M.make(.treeOnly, female: true, note: "الزوج: سالم ناصر", currentYear: year).line,
      "بدون حساب · الزوج: سالم ناصر", "women rows: husband line as detail")

// القارئ الصوتي: «الاسم، الحال، التفاصيل»
check(reg.spoken(name: "جاسم ناصر حمد"), "جاسم ناصر حمد، مسجّل، مواليد 1991", "spoken: name, state, detail")
check(M.make(.frozen).spoken(name: "سعود"), "سعود، موقوف", "spoken without detail")

// MARK: ٢) نوع المناسبة ← (الكلمة، التعبئة، لون الكلمة، الرمز، حرف الشخص)
typealias O = AdminOccasionTypeLook
let death = O.make(.death)
check([death.word, death.fill.rawValue, death.ink.rawValue, death.icon.rawValue], ["وفاة", "slateFill", "slate", "leaf"],
      "death: وفاة · slateFill · slate · leaf")
check(death.showsPerson, true, "death row shows the person's initial")
let memo = O.make(.memorial)
check([memo.word, memo.fill.rawValue, memo.ink.rawValue, memo.icon.rawValue], ["ذكرى", "saduFill", "sadu", "calendar"],
      "memorial: ذكرى · saduFill · sadu · calendar")
check(memo.showsPerson, true, "memorial row shows the person's initial")
let joy = O.make(.joy, joyWord: "زواج")
check([joy.word, joy.fill.rawValue, joy.ink.rawValue, joy.icon.rawValue], ["زواج", "palmFill", "palm", "heart"],
      "joy: the news type is the word (زواج) · palmFill · palm · heart")
check(O.make(.joy, joyWord: "مولود").word, "مولود", "joy word «مولود»")
check(O.make(.joy).word, "فرح", "joy without a type → «فرح»")
check(O.make(.joy, joyWord: " ").word, "فرح", "blank joy type → «فرح»")
check(joy.showsPerson, true, "joy row shows a person")
let news = O.make(.announcement)
check([news.word, news.fill.rawValue, news.ink.rawValue, news.icon.rawValue], ["إعلان", "goldFill", "accent", "megaphone"],
      "announcement: إعلان · goldFill · accent · megaphone")
check(news.showsPerson, false, "scheduled/announcement rows have NO person initial")

// مربّعات الرأس
typealias H = AdminOccasionHeaderTile
check(H.allCases.map(\.word), ["وفاة لم تُعلن", "مجدولة", "ذكرى الأسبوع"], "header tiles in order, «ذكرى الأسبوع» short word")
check(H.allCases.map(\.fill.rawValue), ["slateFill", "goldFill", "saduFill"], "header tile fills")
check(H.allCases.map(\.icon.rawValue), ["leaf", "clock", "calendar"], "header tile icons")
check(H.allCases.map(\.section), [.grief, .upcoming, .grief], "tap scrolls to the same section as the old number")

// سطر «ذكرى»: «ذكرى · سنة على الوفاة» (العيّنة والأندرويد) — العدد بالعربي، والتاريخ في الطرف لا هنا
typealias OL = AdminOccasionsLogic
check(OL.memorialYearsText(1), "سنة على الوفاة", "memorial 1 → «سنة على الوفاة»")
check(OL.memorialYearsText(2), "سنتان على الوفاة", "memorial 2 → «سنتان على الوفاة»")
check(OL.memorialYearsText(3), "3 سنوات على الوفاة", "memorial 3 → «3 سنوات على الوفاة»")
check(OL.memorialYearsText(10), "10 سنوات على الوفاة", "memorial 10 → «10 سنوات على الوفاة»")
check(OL.memorialYearsText(11), "11 سنة على الوفاة", "memorial 11 → «11 سنة على الوفاة»")
check(OL.memorialYearsText(25), "25 سنة على الوفاة", "memorial 25 → «25 سنة على الوفاة»")
check([memo.word, OL.memorialYearsText(1)].joined(separator: " · "), "ذكرى · سنة على الوفاة",
      "memorial row second line «ذكرى · سنة على الوفاة»")

// صفوف الباب
check(AdminOccasionDoor.incompleteDates.type, .death, "«متوفون بلا تاريخ وفاة كامل» = death colour")
check(AdminOccasionDoor.incompleteDates.fill, .slateFill, "dates door fill")
check(AdminOccasionDoor.published.type, .announcement, "«المنشور» = announcement colour")
check(AdminOccasionDoor.published.fill, .goldFill, "published door fill")
check(AdminOccasionDoor.reach.fill, .goldFill, "reach door fill (announcement)")

// MARK: ٣) مربّعات «يحتاج مراجعتك» في «العائلة»
typealias R = AdminReviewTilesLogic
check(AdminReviewTileKind.photos.word, "بلا صورة", "photos tile word «بلا صورة» (107 > 95 for the long one)")
check(AdminReviewTileKind.photos.note, "من المسجّلين", "photos tile grey line «من المسجّلين»")
check(AdminReviewTileKind.photos.title, "مسجّلون بلا صورة", "VoiceOver still reads «مسجّلون بلا صورة»")
check(AdminReviewTileKind.issues.word, "المكرر والأخطاء", "issues word unchanged")
check(AdminReviewTileKind.lifeDeath.word, "الأحياء والوفيات", "life/death word unchanged")
check(R.issuesLines(duplicates: 14, problems: 1, married: 7), ["مكرر 14", "مشكلات 1", "بلا زوج 7"],
      "issues: each number on its own line")
check(R.lifeDeathLines(living: 548, death: 366), ["تحقّق 548", "تواريخ 366"], "life/death: each number on its own line")
check(R.tileLines(.issues, summary: R.issuesSummary(duplicates: 14, problems: 1, married: 7)),
      ["مكرر 14", "مشكلات 1", "بلا زوج 7"], "tile lines split the summary")
check(R.tileLines(.photos, summary: nil), ["من المسجّلين"], "photos tile: its fixed line")
check(R.tileLines(.issues, summary: nil), [], "nothing inside → no lines")
check(R.opens(0), false, "zero tile is not tappable")
check(R.tone(0), .grey, "zero tile is faded")

print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
