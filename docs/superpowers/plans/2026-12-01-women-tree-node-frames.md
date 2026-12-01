# إطارات عقد شجرة النساء حسب نوع العضو — خطة التنفيذ

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** في شجرة النساء يبقى الشكل واللون كما هما، ويتغيّر الإطار حسب نوع العضو، وتكبر دائرة زوج البنت من خارج العائلة بصورته.

**Architecture:** قاعدة خالصة واحدة «أي إطار لأي شخص» (`WomenNodeFrame`) ومقاسات الزوج الجديدة في `WomenSpouseGeometry` — في الآيفون
(`WomenTreeLogic.swift`) والأندرويد (`tree_rules.dart`) بنفس الأسماء والقيم؛ الرسم يقرؤها في عقدة الشجرة وخلية الزوج/الزوجة.

**Tech Stack:** SwiftUI (iOS 16+)، Flutter/Dart.

**Spec:** `docs/superpowers/specs/2026-12-01-women-tree-node-frames-design.md` — العيّنة المعتمدة
`~/Developer/reports/app-review/women-tree/node-shapes-2026-12-01/ج-كما-ستبنى.png` (المصدر `sample-j.html`).

## Global Constraints
- لا يتغيّر الشكل (الرجل دائرة، المرأة «ورقة» `TreeNodeShape`) ولا الألوان ولا شجرة العائلة ولا السيرفر.
- الذهبي = `DS.Color.accentLight` (#B89A5A) في الوضعين؛ في الأندرويد ثابت الذهبي الموجود نفسه.
- كل مقاس × معامل «حجم النص» `k` (لا أرقام ثابتة بلا `k`).
- **ممنوع:** `git commit` و`git push` و`git stash` و`git checkout -- <file>` — في المستودعين تعديلات سابقة غير محفوظة تنتظر قرار المالك.
  عدّل الدوال المذكورة فقط ولا تلمس غيرها.
- الأنواع والأسماء في المنصّتين متطابقة (أدناه).

## Review Focus
1. بنت من العائلة متزوجة من رجل من العائلة تظهر مرتين (تحت أبيها وجنب زوجها): إطارها العادي في المكانين، بلا ذهبي.
2. زوج البنت **من العائلة** (يظهر جنبها باختيارها `spouse_shown`): يبقى كما اليوم — ٩٢، بلا إطار ذهبي.
3. زوج من خارج العائلة **بلا صورة**: أول حرف أبيض على الكحلي كما اليوم، لكن بالمقاس الجديد ١٠٥ والإطار الذهبي.
4. «حجم النص» الكبير (k = 1.3): الإطار المزدوج والمتقطّع لا يتراكبان مع شارة العدد أو علامة الوفاة، والخط الذهبي يصل لحافة دائرة الزوج الكبيرة.
5. عمود `is_outside_family` غير موجود (`WomenStore.outsideFamilySupported == false` → المجموعة فارغة): لا انهيار؛ الزوجة بلا أب في الشجرة تبقى «من خارج العائلة».

---

### Task 0: لقطة «قبل» للملفات المستهدفة (حتى يُرجَع هذا التغيير وحده)

- [ ] انسخ الملفات الأربعة كما هي الآن (بتعديلاتها السابقة) إلى `~/Developer/reports/backups/women-node-frames-2026-12-01/before/` بنفس مساراتها:
  `FamilyTreeV2/FamilyTreeV2/Views/Features/Tree/{WomenTreeLogic,WomenClassicTreeView}.swift` و
  `FamilyTreeV2-Flutter/lib/features/{tree/tree_rules,women_tree/women_classic_tree_view}.dart`.

### Task 1: القاعدة والمقاسات — الآيفون

**Files:**
- Modify: `FamilyTreeV2/FamilyTreeV2/Views/Features/Tree/WomenTreeLogic.swift` (بعد `WomenNodeTag`، وداخل `WomenSpouseGeometry`)
- Create: `tests/admin-redesign/W4/main.swift` (نفس رأس W2 وأمر `swiftc` بملف `WomenTreeLogic.swift` وحده)

**Interfaces — Produces:**
```swift
nonisolated enum WomenNodeFrame: Equatable {
    case family        // إطار بلونه كما اليوم
    case outside       // إطار ذهبي متقطّع
    case daughterChild // إطار مزدوج بلونه
    static func resolve(id: UUID, isFemale: Bool, fatherId: UUID?, motherId: UUID?,
                        fatherInTree: Bool, hasHusband: Bool, outside: Set<UUID>) -> WomenNodeFrame
}
// WomenSpouseGeometry:
var outsideHusbandSquare: CGFloat { circle }                 // ١٠٥ × k
func husbandSquare(outside: Bool) -> CGFloat                 // outside ? outsideHusbandSquare : husbandSquare
func husbandLineTo(outside: Bool) -> CGFloat                 // husbandCellX - husbandSquare(outside:) / 2
// مقاسات الإطار (× k): الخط 2، التقطيع [5, 3.5]، الحلقة الأولى على بعد 2.5 والثانية 6.5 من حافة الشكل
static let frameLine: CGFloat = 2, frameDash: [CGFloat] = [5, 3.5], frameInner: CGFloat = 2.5, frameOuter: CGFloat = 6.5
```
القاعدة بالترتيب: `WomenNodeTag.resolve` = `.daughterSon/.daughterDaughter` ← `.daughterChild`؛ `.outsideFamily` ← `.outside`؛
أنثى `hasHusband && !fatherInTree` (الزوجة الوافدة، نفس قاعدة `WomenFocusTarget`) ← `.outside`؛ غير ذلك `.family`.
`husbandSquare` و`wifeSquare` تبقى ٩٢ × k.

- [ ] **Step 1: الفحص W4** — حالات بأسمائها: «زوج البنت في `outside` ← outside» · «ابن بنت (أب من خارج، أم من العائلة) ← daughterChild» ·
  «بنت بنت ← daughterChild» · «زوجة بلا أب في الشجرة ولها زوج ← outside» · «بنت من العائلة متزوجة من رجل من العائلة ← family» ·
  «رجل من العائلة ← family» · «`outside` فارغة + زوجة بلا أب ← outside» · `outsideHusbandSquare == 105` عند k=1 و`126` عند k=1.2 ·
  `wifeSquare == 92` · `husbandLineTo(outside: true) == husbandCellX - 52.5` · `husbandLineTo(outside: false) == lineTo(1)`.
- [ ] **Step 2:** شغّل الأمر في رأس W4 ← FAIL (الأنواع غير موجودة).
- [ ] **Step 3:** نفّذ الواجهات أعلاه.
- [ ] **Step 4:** W4 كلها PASS، وW1 وW2 وW3 ما زالت PASS (عدّل في W2 فحص «مربّع الزوجة بمقاس دائرة الزوج» فقط إن لزم — يبقى صحيحاً لأن `husbandSquare` لم يتغيّر).

### Task 2: الرسم — الآيفون

**Files:** Modify `FamilyTreeV2/FamilyTreeV2/Views/Features/Tree/WomenClassicTreeView.swift`:
`nodeView` (الإطار الخارجي ~ سطر 1219)، `spouseCell` (~1440)، موضع خلية الزوج (`.offset(x: M.husbandCellX, y: CIRCLE / 2 - M.husbandSquare / 2)` ~1342)، `spouseLine` لجهة الزوج.

**Interfaces — Consumes:** Task 1 كلها. `fatherInTree` = `byId[m.fatherId] != nil`؛ `outside` = `WomenStore.outsideFamilyIds`.

- [ ] **Step 1: عقدة الشجرة** — مكان الإطار الخارجي الحالي (`TreeNodeShape(...).strokeBorder(border, lineWidth: 2 * k).padding(-2.5 * k)`):
  `.family` كما هو حرفياً؛ `.outside` نفس الشكل بخطّ ذهبي متقطّع (`StrokeStyle(lineWidth: frameLine*k, dash: frameDash.map{$0*k})`)؛
  `.daughterChild` حلقتان بلون `border` على بعد `frameInner*k` و`frameOuter*k`. «أنت هنا» وحلقة البحث والشارات كما هي.
- [ ] **Step 2: خلية الزوج/الزوجة** — المقاس: الزوجة `wifeSquare`؛ الزوج `husbandSquare(outside: frame == .outside)`.
  الصورة للذكر: `WomenTreePhoto.url(isFemale: false, own: p.avatarUrl, linked: linkedAvatars[p.id])` (بلا صورة: الحرف كما اليوم).
  الإطار: `.outside` ← ذهبي متقطّع على بعد `frameInner*k` حول الشكل؛ غير ذلك بلا إطار خارجي كما اليوم.
  `nameGap` يبقى بصيغته (يُحسب من `side` الجديد فتتحاذى الكبسولة).
- [ ] **Step 3: الموضع والخط** — `y` لخلية الزوج من مقاسه الفعلي (`CIRCLE / 2 - side / 2`)، وخطّ جهة الزوج ينتهي عند `husbandLineTo(outside:)`.
- [ ] **Step 4: البناء** — (من `~/Developer/FamilyTreeV2`) `xcodebuild -project FamilyTreeV2.xcodeproj -scheme FamilyTreeV2 -destination 'generic/platform=iOS Simulator' build` ← `BUILD SUCCEEDED`.
- [ ] **Step 5: صور** على المحاكي لشجرة النساء (فاتح، داكن، «حجم النص» كبير) فيها: بنت لها زوج من خارج العائلة (بصورة وبلا صورة إن وُجد)،
  رجل له زوجة وافدة وزوجة من العائلة، وابن/بنت بنت — إلى `~/Developer/reports/app-review/women-tree/node-shapes-2026-12-01/ios/`.
  لا تضغط حفظ/إرسال/تعديل في التطبيق.

### Task 3: القاعدة والمقاسات — الأندرويد

**Files:** Modify `lib/features/tree/tree_rules.dart` (بعد `WomenNodeTag`، وداخل `WomenSpouseGeometry`)؛ Create `test/women_node_frames_test.dart`.

**Interfaces — Produces:** `enum WomenNodeFrame { family, outside, daughterChild }` ·
`WomenNodeFrame resolveWomenNodeFrame({required String id, required bool isFemale, String? fatherId, String? motherId, required bool fatherInTree, required bool hasHusband, required Set<String> outside})` ·
`double get outsideHusbandSquare => circle;` · `double husbandSquareFor({required bool outside})` · `double husbandLineTo({required bool outside})` ·
ثوابت الإطار `kWomenFrameLine = 2`، `kWomenFrameDash = [5, 3.5]`، `kWomenFrameInner = 2.5`، `kWomenFrameOuter = 6.5`. القاعدة نفسها حرفياً كما Task 1.

- [ ] **Step 1:** الفحص بنفس حالات W4 وقيمها. **Step 2:** `flutter test test/women_node_frames_test.dart` ← FAIL. **Step 3:** نفّذ.
- [ ] **Step 4:** الفحص PASS، و`flutter test test/women_tree_sync_2026_11_28_test.dart test/tree_rules_test.dart` PASS.

### Task 4: الرسم — الأندرويد

**Files:** Modify `lib/features/women_tree/women_classic_tree_view.dart`: `_WomanNode` (الإطار الخارجي)، `_SpouseCell`، موضع خلية الزوج وخطّها.

- [ ] **Step 1–3:** نفس Task 2 Steps 1–3 بالضبط (التقطيع برسّام `CustomPainter` على مسار الشكل نفسه — الدائرة و«الورقة» الموجودة في الملف).
- [ ] **Step 4:** `flutter analyze lib/features/women_tree lib/features/tree` بلا أخطاء جديدة، و`flutter test` كاملة PASS.
- [ ] **Step 5:** صور بفحص عرض (golden مؤقت **لا يُحفظ في المستودع**) لنفس الحالات، فاتح/داكن/نص ١٫٣ — إلى
  `~/Developer/reports/app-review/women-tree/node-shapes-2026-12-01/android/`. احذف ملف الفحص المؤقت بعدها.

### Task 5: المراجعة والعرض (المدير)

- [ ] المنتقد يقارن صور التطبيقين بالعيّنة المعتمدة ← إصلاح ما يقوله ← صورة تجمع الاثنين جنب بعض للمالك.
- [ ] التثبيت على جوّال المالك حين يتّصل، ثم انتظار «ثبّته». لا حفظ ولا رفع قبلها.
