import SwiftUI

/// خطوط أب واحد مع أبنائه (كل المجموعات والصفوف) — تُبنى مرة مع التخطيط لا كل إطار.
private struct WomenConnector {
    /// الأب — لتذويب خطوط الفرع المفتوح للتو في طبقتها
    var pid: UUID? = nil
    var path = Path()
    var dots: [CGPoint] = []   // نقاط تفرّع الأبناء عن الخط الأفقي
}

/// أبعاد عقدة شجرة النساء وفجوات الكانفس × معامل «حجم النص» (`DS.TreeScale`، طلب المالك ٢٠٢٦-١٠-٠٨):
/// العقدة والفجوات والخطوط تكبر معاً فلا تتراكب. تُحسب مرة مع كل تخطيط وتُخزَّن معه (`layout.m`).
/// الأرقام = مقاس «كبير» (الافتراضي) — نفس الشكل السابق تماماً عند المعامل ١.
private struct WomenTreeMetrics: Equatable {
    let k: CGFloat
    let circle: CGFloat       // حجم شكل العضو (squircle) — أكبر قليلاً ليقارب مربع الاسم
    let corner: CGFloat       // نعومة الحواف
    let ring: CGFloat         // إطار أخف
    let pillH: CGFloat
    let badgeH: CGFloat
    let lifeH: CGFloat        // سطر سنوات الميلاد–الوفاة للمتوفّى
    let nodeW: CGFloat        // أضيق → أقرب
    let hGap: CGFloat         // بين الإخوة جنب بعض (جنس واحد)
    let vGap: CGFloat         // بين الأب وأبنائه — مساحة أوسع عند التوسع (طلب المالك)
    let rowGap: CGFloat       // بين الأبناء المكدّسين عموديًا
    let wrapGap: CGFloat      // بين صفوف الإخوة الملتفّة — يتّسع لخط الصف فوقه
    let spineRoom: CGFloat    // مساحة العمود على جانبي المجموعة الملتفّة (يبقى التمركز)
    let spineOut: CGFloat     // بُعد العمود عن حافة أبعد ابن
    let lineCorner: CGFloat   // استدارة زوايا الخطوط
    let pad: CGFloat

    init(k: CGFloat) {
        self.k = k
        // نفس عقدة شجرة العائلة (`FamilyTreeMetrics`) — طلب المالك ٢٠٢٦-١٠-٢٥ «نبي حجم موحد نفس العائلة» و«الاسم صار
        // أكبر من الصورة»: الصورة ١٠٥، العقدة ١٢٤، كبسولة الاسم ٣٢، شريط السنوات ٢٠، ومسافات العائلة (كانت ٤٤ / ٦٢ / ٢٢ / ١٣)
        // ثم (طلب المالك ٢٠٢٦-١٠-٢٥ «تكبر حجم الاسم وشوي تصغر حجم الصورة علشان اقدر اطق على الاسم»): الصورة ٨٤،
        // كبسولة الاسم ٤٢ بخط Title 3 — مساحة لمس أكبر تفتح المربّع
        // ثم (طلب المالك ٢٠٢٦-١٠-٢٧ «شوف شكل العائلة وطبّق نفسها بالضبط»): نفس عقدة شجرة العائلة — دائرة ١٠٥
        // (الزاوية = نصف القطر) بدل المربّع ٨٤، وكبسولة الاسم والمسافات والزوم كما هي هناك
        circle = 105 * k; corner = 52.5 * k; ring = 2.5 * k
        pillH = 42 * k; badgeH = 17 * k; lifeH = 26 * k; nodeW = 124 * k
        hGap = 14 * k; vGap = 48 * k; rowGap = 6 * k; wrapGap = 34 * k
        spineRoom = 18 * k; spineOut = 12 * k; lineCorner = 10 * k; pad = 60 * k
    }

    /// الزوج جنب البنت والزوجات جنب الرجل — شكل واحد (طلب المالك ٢٠٢٦-١١-٢٨ «وحّد الشكل»، مقاس الزوج المعتمد
    /// ٢٠٢٦-١١-٢٤): نفس الدائرة/الورقة والكبسولة والمسافة والخط الذهبي. القرار في `WomenSpouseGeometry` (مفحوص: W2)
    var spouse: WomenSpouseGeometry { WomenSpouseGeometry(k: k, circle: circle, nodeW: nodeW) }
    var husbandSquare: CGFloat { spouse.husbandSquare }
    var husbandCellW: CGFloat { spouse.husbandCellW }
    var husbandCellX: CGFloat { spouse.husbandCellX }
    var husbandOverhang: CGFloat { spouse.husbandOverhang }
    var wifeSquare: CGFloat { spouse.wifeSquare }
    var wifeCellW: CGFloat { spouse.wifeCellW }
    var wifeSpacing: CGFloat { spouse.spacing }
    /// مركز صف من n زوجات عن مركز العقدة — بنفس مسافة الزوج
    func wivesCenterX(_ n: Int) -> CGFloat { spouse.centerX(n) }
    /// كم يطلع صف n زوجات عن حافة العقدة
    func wivesOverhang(_ n: Int) -> CGFloat { spouse.overhang(n) }
    var nodeH: CGFloat { circle + 9 * k + pillH + lifeH }   // أطول عقدة (متوفّى) — مثل شجرة العائلة
    /// ارتفاع صندوق العقدة — يطابق الارتفاع الفعلي بدقّة (لمحاذاة الأسماء بين الأعمدة).
    /// شريحة السهم أُزيلت — العدّاد صار شارة فوق الصورة، فلا ارتفاع إضافي للأبناء
    func boxHeight(deceased: Bool) -> CGFloat {
        var h = circle + 9 * k + pillH   // = circleFull ١١٢ + nameH ٤٤ في شجرة العائلة
        if deceased { h += lifeH }   // شريط السنوات متصل تحت الاسم
        return h
    }
}

/// شجرة النساء بالتصميم المحسّن (يطابق الويب):
///  - الأب/العضو في المركز، الزوجات دوائر وردية جنبه (تظهر فقط عند فتح أبنائه).
///  - كل الأبناء تحته، مع فصل الجنسين (الذكور مجموعة، الإناث مجموعة).
///  - دوائر بالكامل: الذكور أزرق (بصورة)، الإناث وردي (بلا صورة). شارة وفاة حمراء.
///  - تكبير باللمس + سحب + توسّع/طيّ.
struct WomenClassicTreeView: View {
    let members: [FamilyMember]
    var onSelect: ((FamilyMember) -> Void)? = nil
    /// تبويب الشجرة [0=عائلة، 1=نساء] — لعرض شريط الأدوات العلوي.
    var treeTab: Binding<Int>? = nil
    /// عقدة المرأة المرتبطة بالمستخدم الحالي — لزر «موقعي».
    var meWomanId: UUID? = nil
    /// حساب امرأة (دخول النساء): الشجرة تفتح متمركزة على عقدتها («موقعي» تلقائياً) — ومع «عرض في شجرة النساء»
    var autoLocate: Bool = false
    /// ↻ «تحديث الشجرة» — إعادة جلب شجرة النساء (من `WomenTreeView`)
    var onRefresh: (() async -> Void)? = nil
    /// صورة حساب الذكر المرتبط بعقدته (ابن البنت صاحب الحساب) حين لا صورة على عقدته — عقدة → رابط الصورة
    /// («العضو ابن البنت اذا حاط صورة خلها تظهر بالشجرة» ٢٠٢٦-١١-٢٤؛ الإناث بلا صور دائماً)
    var linkedAvatars: [UUID: String] = [:]
    /// معاينة «مكانه في الشجرة» قبل التنفيذ (طلب المالك ٢٠٢٦-١١-١٣): هذه الشجرة نفسها نسخةً معزولة (حالتها خاصة بها) —
    /// بلا شريط أدوات ولا أزرار عائمة، لمس العقد لا يفعل شيئاً، وتفتح على مسار الجذر ← الأب والشخص بعلامة التغيير،
    /// والباقي باهت. nil = الشجرة العادية كما هي
    var preview: TreePlaceTreeFocus? = nil

    // أبعاد العقدة والفجوات: `WomenTreeMetrics` × معامل «حجم النص» — يُقرأ مرة هنا ويُخزَّن مع التخطيط
    @Environment(\.dsTreeScale) private var envTreeScale
    /// نسخة المعامل في الحالة — تُقرأ بقيمتها الحالية حتى من إغلاقات قديمة؛ تُزامَن عند الظهور ومع كل تغيير
    @State private var treeScale: CGFloat = 1
    private let MAX_PER_ROW = 3             // صفوف أفقية عند وجود جنس واحد فقط

    private let rose = DS.Color.female

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.colorScheme) private var artScheme

    @State private var collapsed: Set<UUID> = []
    @State private var initedRoot: UUID? = nil
    @State private var fittedRoot: UUID? = nil
    @State private var userInteracted = false
    /// «موقعي»: العقدة المميّزة («أنت هنا» + إطار) لمدة `TreeConst.highlightDuration` — نفس شجرة العائلة
    @State private var meHighlight: UUID? = nil
    @State private var meHighlightTask: Task<Void, Never>? = nil
    /// «موقعك» ولا عقدة للمستخدم في شجرة النساء — رسالة بدل الرجوع الصامت للبداية
    @State private var showNotInWomenTree = false

    @State private var scale: CGFloat = TreeGroupFit.defaultScale
    @State private var baseScale: CGFloat = TreeGroupFit.defaultScale
    @State private var offset: CGSize = .zero
    @State private var baseOffset: CGSize = .zero
    @State private var viewport: CGSize = .zero
    @State private var pendingExpandScroll: UUID? = nil   // عقدة توسّعت لتوّها → ننزل لأبنائها
    @State private var pendingCollapseScroll: UUID? = nil // عقدة طُويت → ننزل لأبيها ليظهر الإخوة
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// أسفل بطاقة الأدوات وأعلى الكانفس (إحداثيات الشاشة) — المساحة الظاهرة لملاءمة المجموعة
    @State private var chromeMaxY: CGFloat = 0
    /// آخر ملاءمة تلقائية (المجموعة والكاميرا الناتجة) — إن تغيّر ارتفاع بطاقة الأدوات بعدها (ظهور مسار الأسماء)
    /// والمستخدم لم يحرّك شيئاً، تُعاد الملاءمة فلا يختفي الأب تحت البطاقة
    @State private var autoFit: (id: UUID, mode: TreeAutoCamera, scale: CGFloat, offset: CGSize)?
    @State private var canvasFrame: CGRect = .zero
    /// إطار عمود الأزرار العائمة (+ / − / ↻) على الشاشة — الملاءمة تبتعد عنه
    @State private var toolsFrame: CGRect = .zero
    @State private var isRefreshing = false
    /// بعد ملاءمة مجموعة: حدود السحب مرتخية حتى لا تُزاح المجموعة عن مكانها (تُلغى عند «البداية»/«موقعك»)
    @State private var looseClamp = false

    // كاش يُعاد حسابه فقط عند تغيّر الطيّ/البيانات — لا يُحسب أثناء السحب (سلاسة).
    @State private var layout = Layout()
    @State private var cChildrenOf: [UUID: [FamilyMember]] = [:]
    @State private var cWives: [UUID: [FamilyMember]] = [:]
    /// البنت ← زوجها من خارج العائلة (مربّع صغير جنبها — طلب المالك ٢٠٢٦-١١-٠٨)
    @State private var cOutsideHusband: [UUID: FamilyMember] = [:]
    /// آخر عقدة توسّعت — أبناؤها يدخلون بتدرّج
    @State private var lastExpandedId: UUID? = nil
    /// خطوط الفرع المفتوح للتو تذوب في طبقة صغيرة وحدها (0 → 1) — بقية الخطوط كما هي
    @State private var lineFadeId: UUID? = nil
    @State private var lineFade: Double = 1
    /// المعاينة: المسار والأب وإخوة الشخص (غير باهتين)
    @State private var previewLit: Set<UUID> = []

    // ─── بيانات الشجرة ───
    private var byId: [UUID: FamilyMember] {
        Dictionary(members.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    }
    private func isWife(_ m: FamilyMember) -> Bool {
        m.husbandId != nil && m.isFemale
    }
    private var wivesByHusband: [UUID: [FamilyMember]] {
        var map: [UUID: [FamilyMember]] = [:]
        for m in members where isWife(m) {
            map[m.husbandId!, default: []].append(m)
        }
        let orders = WomenStore.wifeOrderByWoman   // ترتيب الإدارة (`wife_order`) أولاً
        for k in map.keys { map[k]?.sort { WomenStore.wifeOrdered($0, $1, orders: orders) } }
        return map
    }
    private var childrenOf: [UUID: [FamilyMember]] {
        var map: [UUID: [FamilyMember]] = [:]
        let ids = Set(members.map(\.id))
        // البنت المتزوّجة تظهر تحت أبيها **و** ككبسولة زوجة جنب زوجها معاً —
        // سابقاً كانت تُستثنى من الأبناء كلياً فتختفي من فرع أبيها (طلب المالك).
        // أما الزوجة الوافدة (بلا أب في الشجرة) فتبقى ككبسولة زوجة فقط.
        // «أبناء البنات من خارج العائلة» (٢٠٢٦-١١-٠٧): الزوج من خارج العائلة (بلا أب في الشجرة) يُرسم تحت زوجته
        // البنت وعياله تحته — كان سيصير جذراً مستقلاً
        // ثم (طلب المالك ٢٠٢٦-١١-٠٨ «نبي اصغر مسعود»): الزوج ما يصير عقدة — مربّع صغير جنب زوجته مثل مربّع الزوجة،
        // وعياله تحتها هي مباشرة
        let outsideWife = outsideWifeOf
        for m in members {
            if let fid = m.fatherId, let wid = outsideWife[fid], ids.contains(wid) {
                map[wid, default: []].append(m)
            } else if let fid = m.fatherId, ids.contains(fid) {
                map[fid, default: []].append(m)
            } else if let wid = outsideWife[m.id], ids.contains(wid) {
                continue   // الزوج نفسه: مربّع جنبها لا عقدة
            } else if !isWife(m) {
                map[Self.rootKey, default: []].append(m)
            }
        }
        for k in map.keys {
            map[k]?.sort {
                ($0.sortOrder) != ($1.sortOrder) ? $0.sortOrder < $1.sortOrder
                : ($0.firstName).localizedCompare($1.firstName) == .orderedAscending
            }
        }
        return map
    }
    /// كبسولة العقدة: «من خارج العائلة» للزوج نفسه فقط، و«ابن بنت / بنت بنت» لكل أبناء البنات (أمّه من العائلة وأبوه
    /// من خارجها، بلا شرط الحساب — مراجعة ٢٠٢٦-١١-٢٧ #1). القرار في `WomenNodeTag` (مفحوص: tests/admin-redesign/W1)
    private func outsideTag(_ m: FamilyMember) -> (text: String, fill: Color)? {
        switch WomenNodeTag.resolve(id: m.id, isFemale: m.isFemale, fatherId: m.fatherId, motherId: m.motherId,
                                    outside: WomenStore.outsideFamilyIds) {
        case .outsideFamily?:
            return (DaughterSons.text("outside_tag", "من خارج العائلة", "Outside the family"), DS.Color.slateFill)
        case .daughterSon?:
            return (DaughterSons.text("son_tag", "ابن بنت", "Daughter's son"), DS.Color.femaleFill)
        case .daughterDaughter?:
            return (DaughterSons.text("daughter_tag", "بنت بنت", "Daughter's daughter"), DS.Color.femaleFill)
        case nil:
            return nil
        }
    }

    /// زوج من خارج العائلة ← زوجته (البنت التي يُرسم تحتها) — من `WomenStore.outsideFamilyIds`
    private var outsideWifeOf: [UUID: UUID] {
        let outside = WomenStore.outsideFamilyIds
        guard !outside.isEmpty else { return [:] }
        var map: [UUID: UUID] = [:]
        for m in members where m.isFemale {
            if let h = m.husbandId, outside.contains(h), map[h] == nil { map[h] = m.id }
        }
        return map
    }
    /// البنت ← زوجها المرسوم جنبها: من خارج العائلة، أو من العائلة متى ما اختارت إظهاره (`spouse_shown`،
    /// ٢٠٢٦-١١-٠٩) — نفس مربّع الزوج. مصدر واحد للكاش (`cOutsideHusband`) ولطيّ هؤلاء البنات أول الفتح وفي «موقعك»
    private var shownHusbandOf: [UUID: FamilyMember] {
        let ids = Dictionary(members.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var husbands: [UUID: FamilyMember] = outsideWifeOf.reduce(into: [:]) { out, e in if let h = ids[e.key] { out[e.value] = h } }
        let shownSpouse = WomenStore.spouseShownIds
        if !shownSpouse.isEmpty {
            for m in members where m.isFemale && shownSpouse.contains(m.id) && husbands[m.id] == nil {
                if let hid = m.husbandId, let h = ids[hid] { husbands[m.id] = h }
            }
        }
        return husbands
    }

    /// أب العقدة في الرسم: أبوها، أو زوجته البنت للزوج من خارج العائلة
    private func treeParentId(_ id: UUID) -> UUID? {
        let wifeOf = outsideWifeOf
        if let f = byId[id]?.fatherId { return wifeOf[f] ?? f }   // ابن الزوج من خارج العائلة ← أمّه
        return wifeOf[id]
    }

    /// بصمة ما يغيّر الرسم أو التخطيط — `onChange` يعيد بناء الكاش متى تغيّرت
    private var membersSignature: Int {
        var h = Hasher()
        for m in members {
            h.combine(m.id)
            h.combine(m.fatherId)
            h.combine(m.motherId)
            h.combine(m.husbandId)
            h.combine(WomenStore.wifeOrderByWoman[m.id])   // «ترتيب الزوجات» يعيد ترتيبهن في الشجرة
            h.combine(m.isDeceased)
            h.combine(m.deathDate)
            h.combine(m.birthDate)
            h.combine(m.fullName)
            h.combine(m.firstName)
            h.combine(m.sortOrder)
            h.combine(m.isHiddenFromTree)
            h.combine(m.gender)
            h.combine(m.isMarried)
            h.combine(WomenStore.outsideFamilyIds.contains(m.id))
            h.combine(WomenStore.linkedUserByWoman[m.id] != nil)
            h.combine(linkedAvatars[m.id])   // صورة حساب ابن البنت تصل بعد تحميل الأعضاء
        }
        return h.finalize()
    }
    private static let rootKey = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!

    private var roots: [FamilyMember] { childrenOf[Self.rootKey] ?? [] }
    private var activeRoot: UUID? { roots.first?.id }

    // ─── التخطيط (measure/place مع فصل الجنسين) ───
    private struct Layout {
        var positions: [UUID: CGPoint] = [:]
        var depth: [UUID: Int] = [:]
        /// أبناء كل أب: مجموعات (الذكور/الإناث) → صفوف → معرّفات — لرسم الخطوط
        var childGroups: [UUID: [[[UUID]]]] = [:]
        var connectors: [WomenConnector] = []
        var heights: [UUID: CGFloat] = [:]   // ارتفاع صندوق كل عقدة (متغيّر)
        /// البنات الظاهر جنبهن مربّع الزوج من خارج العائلة
        var husbandCells: Set<UUID> = []
        var size: CGSize = .zero
        /// مقاسات العقدة التي بُني بها التخطيط — العقد والخطوط والكاميرا تقرأها من هنا فتتطابق دائماً
        var m = WomenTreeMetrics(k: 1)
    }

    /// الأبناء الظاهرون تحت عقدة. عند فتح أحد الأبناء (وله أبناء، أو بنت بلا أبناء فُتحت لإظهار زوجها) نُخفي
    /// إخوته وأخواته للتركيز على المتفرّع فقط — مثل التفرّع في شجرة العائلة (`WomenSiblingFocus`).
    /// - husbands: الأزواج الذين يُرسمون جنب البنات (`shownHusbandOf` المخزّنة)
    private func visibleChildren(_ id: UUID, _ cOf: [UUID: [FamilyMember]],
                                 _ husbands: [UUID: FamilyMember]) -> [FamilyMember] {
        if collapsed.contains(id) { return [] }
        let all = cOf[id] ?? []
        let expanded = all.filter {
            WomenSiblingFocus.hidesSiblings(collapsed: collapsed.contains($0.id),
                                            hasKids: !(cOf[$0.id]?.isEmpty ?? true),
                                            hasShownHusband: husbands[$0.id] != nil)
        }
        return expanded.isEmpty ? all : expanded
    }

    private func computeLayout() -> Layout {
        // المقاسات بمعامل «حجم النص» — مرة لكل تخطيط
        let M = WomenTreeMetrics(k: treeScale), k = M.k
        // جدول المعرّفات مرة لكل تخطيط — `byId` محسوبة تبني جدولاً لكل السجلات (~٣٠٠٠) مع كل نداء، وكانت تُنادى لكل عقدة
        let deceasedIds = Set(members.lazy.filter { $0.isDeceased == true }.map(\.id))
        var L = Layout()
        L.m = M
        guard let root = activeRoot else { return L }
        let NODE_W = M.nodeW, H_GAP = M.hGap, V_GAP = M.vGap, ROW_GAP = M.rowGap, WRAP_GAP = M.wrapGap
        let SPINE_ROOM = M.spineRoom, PAD = M.pad
        /// بين كتلة الذكور وكتلة الإناث — خفيفة عمودياً، وأوسع في الوضع الأفقي
        /// ليتميّز الجنسان مع اتساع الشاشة (طلب المالك)
        let GENDER_GAP: CGFloat = (viewport.width > viewport.height ? 30 : 12) * k
        let cOf = childrenOf
        let husbandOf = cOutsideHusband
        /// مربّع الزوج يظهر جنب البنت متى فُتحت، لها عيال أو لا (٢٠٢٦-١٢-٠١) — مثل مربّعات الزوجات
        func showsHusband(_ id: UUID) -> Bool {
            WomenSpouseRule.showsHusband(hasHusband: husbandOf[id] != nil, collapsed: collapsed.contains(id))
        }
        /// عرض العقدة مع مربّع الزوج (يمتدّ على جنبها — نوسّع بالتساوي فيبقى التمركز)
        let HUSBAND_W = NODE_W + 2 * M.husbandOverhang
        var sizeCache: [UUID: CGSize] = [:]
        var seen = Set<UUID>()

        // ── منطق التوزيعة ──
        // أفقي (لفّ): ٣ كحدّ أقصى في الصف الواحد للذكور (مثلاً ٤ → ٣+١ · ٥ → ٣+٢).
        // الوضع الأفقي: عدد الإخوة في الصف يُحسب تلقائياً من عرض الشاشة
        // (كل عقدة NODE_W + الفجوة) فيتوسّعون جنب بعض بدل التكديس — طلب المالك
        // أفقياً: صف واحد حتى ١٠، وإذا كثروا فسطران متساويان (طلب المالك)
        let landscapeWide = viewport.width > viewport.height
        func splitRow(_ n: Int) -> Int {
            guard landscapeWide else { return min(MAX_PER_ROW, max(1, n)) }
            return n <= 10 ? max(1, n) : Int(ceil(Double(n) / 2.0))
        }
        let maxPerRow: Int = landscapeWide ? 99 : MAX_PER_ROW
        func perRowH(_ n: Int) -> Int { splitRow(n) }
        // عمودي (أعمدة جنسية): عمود واحد حتى ٤ · خمسة → عمودان والأخير تحتهم (٢+٢+١
        // — طلب المالك) · أكثر → ~٤ لكل عمود فرعي.
        /// عمودان لكل مجموعة جنس — والفرد الأخير يتوسّط عمودَيه لأن
        /// placeBlock يوسّط كل صف على مركز المجموعة.
        func perRowV(_ n: Int) -> Int { min(2, max(1, n)) }
        let stackGap: CGFloat = 10 * k   // فجوة بين صفّ الذكور وصفّ الإناث (وضع مكدّس)
        // ذكر+أنثى بصف واحد: نفس مسافة الإخوة عمودياً، وأوسع أفقياً (طلب المالك)
        let pairGap: CGFloat = viewport.width > viewport.height ? 22 * k : H_GAP
        // الترتيب: جنس واحد → أفقي (٣/صف) · ذكر+أنثى فقط → جنب بعض · أقلية واحدة → مكدّس · كلاهما ≥٢ → عمودان.
        enum Arrange { case single, stacked, sideBySide, pair }
        func arrange(_ mCount: Int, _ fCount: Int) -> Arrange {
            if mCount == 0 || fCount == 0 { return .single }
            // وجود الجنسين ⇒ مجموعتان متجاورتان دائماً: الذكور بجهة والإناث
            // بجهة، كل مجموعة على عمودين (طلب المالك). لا تكديس ولا صف مختلط.
            return .sideBySide
        }

        // فجوة الصفوف: أي كتلة إخوة تلتف لأكثر من سطر (ذكوراً أو إناثاً)
        // تأخذ مسافة أوسع بين سطورها (طلب المالك)
        func rowGapFor(_ list: [FamilyMember], _ per: Int) -> CGFloat {
            list.count > per ? WRAP_GAP : ROW_GAP
        }
        func blockDims(_ boxes: [CGSize], _ per: Int, _ gap: CGFloat) -> CGSize {
            var w: CGFloat = 0, h: CGFloat = 0
            var i = 0
            while i < boxes.count {
                let row = Array(boxes[i..<min(i + per, boxes.count)])
                let rowW = row.reduce(0) { $0 + $1.width } + H_GAP * CGFloat(row.count - 1)
                let rowH = row.map(\.height).max() ?? 0
                w = max(w, rowW); h += (i > 0 ? gap : 0) + rowH
                i += per
            }
            // مجموعة ملتفّة: مساحة العمود على الجانبين (بالتساوي فيبقى التمركز)
            if boxes.count > per { w += SPINE_ROOM * 2 }
            return CGSize(width: w, height: h)
        }
        // ارتفاع صندوق العقدة نفسها (بلا الأبناء) — متغيّر.
        func boxH(_ id: UUID) -> CGFloat {
            M.boxHeight(deceased: deceasedIds.contains(id))
        }
        func measureBlock(_ list: [FamilyMember], _ per: Int) -> CGSize {
            list.isEmpty ? .zero : blockDims(list.map { measure($0.id) }, per, rowGapFor(list, per))
        }
        func cachedBlock(_ list: [FamilyMember], _ per: Int) -> CGSize {
            list.isEmpty ? .zero : blockDims(list.map { sizeCache[$0.id] ?? CGSize(width: NODE_W, height: boxH($0.id)) }, per, rowGapFor(list, per))
        }
        func measure(_ id: UUID) -> CGSize {
            let bh = boxH(id)
            L.heights[id] = bh
            if seen.contains(id) { return CGSize(width: NODE_W, height: bh) }
            seen.insert(id)
            let kids = visibleChildren(id, cOf, husbandOf)
            // الزوجات جنب العقدة (تظهر متى فُتحت ولها أبناء): الأولى يمين والباقي يسار — نوسّع بالتساوي فيبقى التمركز
            let wivesN = (!collapsed.contains(id) && !(cOf[id]?.isEmpty ?? true)) ? min(3, cWives[id]?.count ?? 0) : 0
            let wivesW = wivesN > 0
                ? NODE_W + 2 * max(M.wivesOverhang(1), M.wivesOverhang(wivesN - 1)) : NODE_W
            let ownW = max(showsHusband(id) ? HUSBAND_W : NODE_W, wivesW)
            if kids.isEmpty { let b = CGSize(width: ownW, height: bh); sizeCache[id] = b; return b }
            let males = kids.filter { !$0.isFemale }
            let females = kids.filter { $0.isFemale }
            let childBlock: CGSize
            switch arrange(males.count, females.count) {
            case .single:
                let list = males.isEmpty ? females : males
                childBlock = measureBlock(list, perRowH(list.count))
            case .stacked:
                let mB = measureBlock(males, perRowH(males.count))
                let fB = measureBlock(females, perRowH(females.count))
                childBlock = CGSize(width: max(mB.width, fB.width), height: mB.height + stackGap + fB.height)
            case .sideBySide:
                let mB = measureBlock(males, perRowV(males.count))
                let fB = measureBlock(females, perRowV(females.count))
                childBlock = CGSize(width: mB.width + GENDER_GAP + fB.width, height: max(mB.height, fB.height))
            case .pair:
                let mB = measureBlock(males, max(1, males.count))
                let fB = measureBlock(females, max(1, females.count))
                childBlock = CGSize(width: mB.width + pairGap + fB.width, height: max(mB.height, fB.height))
            }
            let b = CGSize(width: max(ownW, childBlock.width), height: bh + V_GAP + childBlock.height)
            sizeCache[id] = b
            return b
        }

        var placed = Set<UUID>()
        @discardableResult
        func placeBlock(_ pid: UUID, _ list: [FamilyMember], _ cx: CGFloat, _ top: CGFloat, _ d: Int, _ per: Int) -> [[UUID]] {
            var rows: [[UUID]] = []
            var rowTop = top
            let gap = rowGapFor(list, per)
            var i = 0
            while i < list.count {
                let rowKids = Array(list[i..<min(i + per, list.count)])
                let rowBoxes = rowKids.map { sizeCache[$0.id] ?? CGSize(width: NODE_W, height: boxH($0.id)) }
                let rowW = rowBoxes.reduce(0) { $0 + $1.width } + H_GAP * CGFloat(rowBoxes.count - 1)
                let rowH = rowBoxes.map(\.height).max() ?? 0
                var x = cx - rowW / 2
                for (j, k) in rowKids.enumerated() {
                    place(k.id, x + rowBoxes[j].width / 2, rowTop, d)
                    x += rowBoxes[j].width + H_GAP
                }
                rows.append(rowKids.map(\.id))
                rowTop += rowH + gap
                i += per
            }
            return rows
        }
        func place(_ id: UUID, _ cx: CGFloat, _ top: CGFloat, _ d: Int) {
            if placed.contains(id) { return }
            placed.insert(id)
            L.positions[id] = CGPoint(x: cx - NODE_W / 2, y: top)
            L.depth[id] = d
            L.heights[id] = boxH(id)
            if showsHusband(id) { L.husbandCells.insert(id) }
            let kids = visibleChildren(id, cOf, husbandOf)
            if kids.isEmpty { return }
            let rowTop = top + boxH(id) + V_GAP
            let males = kids.filter { !$0.isFemale }
            let females = kids.filter { $0.isFemale }
            var groups: [[[UUID]]] = []
            switch arrange(males.count, females.count) {
            case .single:
                let list = males.isEmpty ? females : males
                groups.append(placeBlock(id, list, cx, rowTop, d + 1, perRowH(list.count)))
            case .stacked:
                // الأكبر أفقيًا فوق، والأقلية أفقيًا تحته — متمركزين.
                let mB = cachedBlock(males, perRowH(males.count))
                groups.append(placeBlock(id, males, cx, rowTop, d + 1, perRowH(males.count)))
                groups.append(placeBlock(id, females, cx, rowTop + mB.height + stackGap, d + 1, perRowH(females.count)))
            case .sideBySide:
                let pm = perRowV(males.count), pf = perRowV(females.count)
                let mW = cachedBlock(males, pm).width, fW = cachedBlock(females, pf).width
                let totalW = mW + GENDER_GAP + fW
                var bx = cx - totalW / 2
                groups.append(placeBlock(id, males, bx + mW / 2, rowTop, d + 1, pm)); bx += mW + GENDER_GAP
                groups.append(placeBlock(id, females, bx + fW / 2, rowTop, d + 1, pf))
            case .pair:
                let pm = max(1, males.count), pf = max(1, females.count)
                let mW = cachedBlock(males, pm).width, fW = cachedBlock(females, pf).width
                let totalW = mW + pairGap + fW
                var bx = cx - totalW / 2
                groups.append(placeBlock(id, males, bx + mW / 2, rowTop, d + 1, pm)); bx += mW + pairGap
                groups.append(placeBlock(id, females, bx + fW / 2, rowTop, d + 1, pf))
            }
            L.childGroups[id] = groups.filter { !$0.isEmpty }
        }

        let rootBox = measure(root)
        place(root, PAD + rootBox.width / 2, PAD, 0)
        let width = rootBox.width + PAD * 2
        let height = rootBox.height + PAD * 2
        // الـ canvas مثبّت LTR (لسحب صحيح)، فنقلب الإحداثيات رياضيًا:
        // الذكور يمين · الإناث يسار — مطابق للمعتمد سابقًا.
        for (id, p) in L.positions { L.positions[id] = CGPoint(x: width - p.x - NODE_W, y: p.y) }
        L.size = CGSize(width: width, height: height)
        L.connectors = buildConnectors(L)
        return L
    }

    /// خطوط كل أب مع أبنائه بعد المرآة (الذكور يمين · الإناث يسار) — اختيار المالك ٢٠٢٦-١٠-٠٤:
    ///  • صف واحد بثلاثة أبناء أو أقل: أقواس من أسفل الأب إلى كل ابن/بنت.
    ///  • غير ذلك: خط أفقي في منتصف الفجوة يمرّ على الصف الأول، وكل مجموعة ملتفّة صفوفها
    ///    لها عمود على جهتها الخارجية (مجموعة واحدة: جهة الأكبر) يصل خطوط صفوفها بالخط الأول.
    private func buildConnectors(_ L: Layout) -> [WomenConnector] {
        typealias Kid = (id: UUID, x: CGFloat, top: CGFloat)
        // نفس مقاسات التخطيط (× معامل «حجم النص»)
        let M = L.m, k = M.k
        let NODE_W = M.nodeW, SPINE_OUT = M.spineOut, WRAP_GAP = M.wrapGap
        let r = M.lineCorner
        var out: [WomenConnector] = []
        for (pid, groupIds) in L.childGroups {
            guard let pp = L.positions[pid] else { continue }
            // خط الأبناء من أسفل العقدة — والبنت التي لها زوج من خارج العائلة مثل غيرها (شكل «ب»، ٢٠٢٦-١١-٢٤)
            let fx = pp.x + NODE_W / 2
            let fy = pp.y + (L.heights[pid] ?? M.nodeH) - 2 * k
            let groups: [[[Kid]]] = groupIds.map { g in
                g.map { row in
                    row.compactMap { id in L.positions[id].map { (id: id, x: $0.x + NODE_W / 2, top: $0.y + 3 * k) } }
                        .sorted { $0.x < $1.x }
                }.filter { !$0.isEmpty }
            }.filter { !$0.isEmpty }
            guard !groups.isEmpty else { continue }
            var c = WomenConnector()
            c.pid = pid
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
            func drop(_ k: Kid, _ y: CGFloat) {
                c.path.move(to: p(k.x, y)); c.path.addLine(to: p(k.x, k.top)); c.dots.append(p(k.x, y))
            }
            func land(_ k: Kid, _ y: CGFloat) {
                c.path.addArc(tangent1End: p(k.x, y), tangent2End: p(k.x, k.top), radius: r)
                c.path.addLine(to: p(k.x, k.top))
            }
            let firstRow = groups.flatMap { $0[0] }.sorted { $0.x < $1.x }
            let total = groups.reduce(0) { $0 + $1.reduce(0) { $0 + $1.count } }
            // عائلة صغيرة: أقواس (نقاط تحكم بعيدة ٨٠٪)
            if !groups.contains(where: { $0.count > 1 }), total <= 3 {
                for k in firstRow {
                    let dy = k.top - fy
                    c.path.move(to: p(fx, fy))
                    c.path.addCurve(to: p(k.x, k.top), control1: p(fx, fy + dy * 0.8), control2: p(k.x, k.top - dy * 0.8))
                }
                out.append(c); continue
            }
            let bus0 = (fy + (firstRow.map(\.top).min() ?? fy) - 3 * k) / 2
            /// عمود مجموعة ملتفّة: جهته، موضعه، وخط كل صف من صفوفها
            struct Spine { let right: Bool; let x: CGFloat; let rows: [[Kid]]; let bus: [CGFloat] }
            var spines: [Spine] = []
            for g in groups where g.count > 1 {
                let xs = g.flatMap { $0.map(\.x) }
                let center = ((xs.min() ?? fx) + (xs.max() ?? fx)) / 2
                let right = groups.count == 1 || center >= fx
                let x = right ? (xs.max() ?? fx) + NODE_W / 2 + SPINE_OUT : (xs.min() ?? fx) - NODE_W / 2 - SPINE_OUT
                let bus = g.enumerated().map { i, row in i == 0 ? bus0 : (row.map(\.top).min() ?? fy) - 3 * k - WRAP_GAP / 2 }
                spines.append(Spine(right: right, x: x, rows: g, bus: bus))
            }
            let leftSpine = spines.first { !$0.right }, rightSpine = spines.first { $0.right }
            /// الابن الأبعد عن العمود في صفّ: إليه ينتهي خط الصف بانعطافة
            func far(_ row: [Kid], _ s: Spine) -> Kid { s.right ? row.first! : row.last! }
            let rightEndX = rightSpine?.x ?? firstRow.last!.x

            // نزول الأب إلى الخط الأول
            c.path.move(to: p(fx, fy)); c.path.addLine(to: p(fx, bus0))
            // الطرف الأيسر: ابن ينعطف إليه الخط، أو عمود المجموعة اليسرى من آخر صفوفها
            if let s = leftSpine {
                let lastRow = s.rows[s.rows.count - 1], lb = s.bus[s.bus.count - 1], fk = far(lastRow, s)
                c.path.move(to: p(fk.x, fk.top))
                c.path.addArc(tangent1End: p(fk.x, lb), tangent2End: p(s.x, lb), radius: r)
                c.path.addArc(tangent1End: p(s.x, lb), tangent2End: p(s.x, bus0), radius: r)
                c.path.addArc(tangent1End: p(s.x, bus0), tangent2End: p(rightEndX, bus0), radius: r)
            } else {
                let k = firstRow.first!
                c.path.move(to: p(k.x, k.top))
                c.path.addArc(tangent1End: p(k.x, bus0), tangent2End: p(rightEndX, bus0), radius: r)
            }
            // الطرف الأيمن: ابن ينعطف الخط إليه، أو عمود المجموعة اليمنى حتى آخر صفوفها
            if let s = rightSpine {
                let lastRow = s.rows[s.rows.count - 1], lb = s.bus[s.bus.count - 1], fk = far(lastRow, s)
                c.path.addArc(tangent1End: p(s.x, bus0), tangent2End: p(s.x, lb), radius: r)
                c.path.addArc(tangent1End: p(s.x, lb), tangent2End: p(fk.x, lb), radius: r)
                land(fk, lb)
            } else {
                land(firstRow.last!, bus0)
            }
            // الصف الأول: نزول لكل ابن لم ينعطف إليه الخط
            let leftEndId = leftSpine == nil ? firstRow.first!.id : nil
            let rightEndId = rightSpine == nil ? firstRow.last!.id : nil
            for k in firstRow where k.id != leftEndId && k.id != rightEndId { drop(k, bus0) }
            // صفوف كل مجموعة ملتفّة بعد الأول: الأوسط يتفرّع من العمود، وكل صف ينعطف لأبعد ابن
            for s in spines {
                let lastIdx = s.rows.count - 1
                for i in 1...lastIdx {
                    let fk = far(s.rows[i], s)
                    if i < lastIdx {
                        c.path.move(to: p(s.x, s.bus[i]))
                        land(fk, s.bus[i])
                    }
                    for k in s.rows[i] where k.id != fk.id { drop(k, s.bus[i]) }
                }
            }
            out.append(c)
        }
        return out
    }

    var body: some View {
        ZStack(alignment: .top) {
            // ── منطقة الشجرة (تمر تحت البار العائم — مثل شجرة العائلة) ──
            GeometryReader { geo in
                // حاوية بحجم الشاشة + الكانفس كـ overlay — يمنع انزياح الشجرة
                // عندما يكون الكانفس أعرض من الشاشة (الحاوية لا تتمدد لحجمه).
                // الرسم يكمل تحت الشريط السفلي العائم (لا شريط أبيض خلفه — طلب المالك ٢٠٢٦-١٠-٠٩)
                DS.Color.background
                    .frame(width: geo.size.width, height: geo.size.height + geo.safeAreaInsets.bottom)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { canvasFrame = $0 }
                    .overlay(alignment: .topLeading) {
                        ZStack(alignment: .topLeading) {
                            // خطوط الأب وأبنائه — كل الصفوف موصولة (اختيار المالك ٢٠٢٦-١٠-٠٤، مثل
                            // شجرة العائلة: أقواس للعائلة الصغيرة، و«العمود» للمجموعات الملتفّة)
                            // طبقات الخط ونقطة التفرّع بأسلوب «مجسّمات»
                            let k = layout.m.k
                            let lineLayers = TreeArtLines.layers(width: 1.5, dark: artScheme == .dark, scale: k)
                            let lineDark = artScheme == .dark
                            let fadeId = lineFadeId
                            Canvas { ctx, _ in
                                for c in layout.connectors where fadeId == nil || c.pid != fadeId {
                                    TreeArtLines.stroke(&ctx, c.path, lineLayers)
                                    for d in c.dots {
                                        TreeArtLines.dot(&ctx, at: d, r: 2 * k, dark: lineDark)
                                    }
                                }
                            }
                            .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                            // خطوط الفرع المفتوح للتو: تذوب بسرعة قبل وصول الأبناء (طبقة أب واحد فقط)
                            if let fadeId, let g = layout.connectors.first(where: { $0.pid == fadeId }) {
                                Canvas { ctx, _ in
                                    TreeArtLines.stroke(&ctx, g.path, lineLayers)
                                    for d in g.dots { TreeArtLines.dot(&ctx, at: d, r: 2 * k, dark: lineDark) }
                                }
                                .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
                                .opacity(lineFade)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                            }
                            if let preview { previewMark(preview, .back) }
                            // العُقد
                            ForEach(members.filter { layout.positions[$0.id] != nil }, id: \.id) { m in
                                nodeView(m, at: layout.positions[m.id]!)
                                    .opacity(previewOpacity(m.id))
                            }
                            if let preview { previewMark(preview, .front) }
                        }
                        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
                        .scaleEffect(scale, anchor: .topLeading)
                        .offset(offset)
                        // المعاينة: لمس العقد لا يفعل شيئاً (السحب والقرص على الكانفس)
                        .allowsHitTesting(preview == nil)
                    }
                // الـ canvas مثبّت LTR — يمنع انعكاس اتجاه السحب في بيئة RTL.
                .environment(\.layoutDirection, .leftToRight)
                .contentShape(Rectangle())
                .clipped()                                   // الحركة لا تتجاوز حدود الصندوق
                .frame(height: geo.size.height, alignment: .top)
                .gesture(dragGesture)
                // المعاينة وحدها: نقر مزدوج للتكبير (الشجرة العادية بلا تغيير)
                .simultaneousGesture(SpatialTapGesture(count: 2).onEnded { previewDoubleTap(at: $0.location) },
                                     including: preview == nil ? .subviews : .all)
                .modifier(PinchZoomModifier(scale: $scale, baseScale: $baseScale,
                                            offset: $offset, baseOffset: $baseOffset,
                                            userInteracted: $userInteracted, clamp: clampOffset,
                                            k: layout.m.k))
                // «حجم النص» تغيّر والتطبيق مفتوح: أعد التخطيط بالمقاسات الجديدة
                .onChange(of: envTreeScale) { newScale in
                    treeScale = newScale
                    let L = rebuild()
                    if let preview { previewCamera(preview, in: L); return }
                    if !userInteracted { fit(in: geo.size, layout: L) } else if let r = activeRoot { scrollNodeToTop(r, in: L) }
                }
                .onAppear {
                    viewport = geo.size
                    treeScale = envTreeScale
                    if let preview {
                        previewLocate(preview)
                        return
                    }
                    initIfNeeded()
                    let L = rebuild()
                    fit(in: geo.size, layout: L)
                    // حساب المرأة، أو «موقعك» من شجرة العائلة (ابن/بنت البنت — أي حساب): تفتح على عقدته بـ «أنت هنا»
                    let ids = byId
                    switch WomenOpenAction.resolve(autoLocate: autoLocate, requested: WomenLocateRequest.take(),
                                                   meId: meWomanId, hasNode: { ids[$0] != nil }) {
                    case .locate(let mid):
                        locate(mid)
                    case .notInTree:
                        showNotInWomenTree = true
                    case .fit:
                        // أول فتح: ملاءمة الجذر وأبنائه مثل شجرة العائلة — بعد قياس بطاقة الأدوات وعمود الأزرار،
                        // فلا يقع الصف الأخير تحت الشريط السفلي ولا عقدة تحت الأزرار (طلب المالك ٢٠٢٦-١١-١٠)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                            guard !userInteracted else { return }
                            fit(in: viewport, layout: layout)
                        }
                    }
                }
                // «عرض في شجرة النساء» من «حسابي» والشجرة مفتوحة أصلاً — تمركز على عقدتها
                .onReceive(NotificationCenter.default.publisher(for: .openWomenTree)) { _ in
                    // أو طلب «موقعك» الصريح والشجرة حيّة أصلاً — يُمسح هنا فلا يتكرر عند فتح لاحق
                    let requested = WomenLocateRequest.take()
                    guard autoLocate || requested else { return }
                    // طلب صريح ولا عقدة ظاهرة له — رسالة لا قفزة بلا هدف (طلب المالك ٢٠٢٦-١١-٣٠ «اذا شخص ماله عقدة
                    // بالشجرة حط رسالة»)
                    guard let mid = meWomanId, byId[mid] != nil else {
                        showNotInWomenTree = true
                        return
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { locate(mid) }
                }
                .onChange(of: geo.size) { newSize in
                    // تدوير الشاشة: أعد ضبط موضع الشجرة للاتجاه الجديد (طلب المالك)
                    let orientationFlipped = (viewport.width > viewport.height) != (newSize.width > newSize.height)
                    viewport = newSize
                    if orientationFlipped {
                        // تدوير: أعد البناء ثم مركّز العقدة الحالية بالمنتصف تلقائياً (المعاينة: مجموعتها بالمنتصف)
                        withAnimation(reduceMotion ? nil : DSMotion.camera) {
                            let L = rebuild()
                            if let preview { previewCamera(preview, in: L) } else { fit(in: newSize, layout: L) }
                        }
                    }
                }
                .onChange(of: members.count) { _ in
                    initedRoot = nil
                    initIfNeeded()
                    let L = rebuild()
                    if !userInteracted { fit(in: geo.size, layout: L) }
                }
                // تغيّر بلا تغيّر العدد (وفاة، ربط زوج/أم، اسم، ترتيب، إخفاء): الكاش (الأبناء، الزوجات، ارتفاع
                // العقدة بسطر الوفاة) كان لا يُعاد إلا مع تغيّر العدد — فالمتوفّاة تبقى «حيّة» في الشجرة (طلب المالك
                // ٢٠٢٦-١٠-٢٤ «أسجّل متوفّية ما يتغيّر على طول»)
                .onChange(of: membersSignature) { _ in
                    rebuild()
                }
                // المعاينة: شريط «هذا مكانه بعد التنفيذ» قيس بعد أول ملاءمة — تُعاد ما لم يحرّك المستخدم شيئاً
                .onChange(of: preview?.chromeTop ?? 0) { _ in
                    // لم يحرّك المستخدم شيئاً بعد الملاءمة الأولى ← تُعاد بالارتفاع الجديد
                    guard let preview, let f = autoFit, f.scale == scale, f.offset == offset else { return }
                    previewCamera(preview, in: layout)
                }
                .onChange(of: collapsed) { _ in
                    // كل تغيّر التخطيط داخل الـ transaction — العقد والخطوط تتحرك بسلاسة («تقليل الحركة»: مباشرة)
                    withAnimation(reduceMotion ? nil : DS.Anim.snappy) {
                        let L = rebuild()
                        // بعد ضغطة الفتح/الطيّ فقط: ملاءمة المجموعة كاملة (طلب المالك ٢٠٢٦-١١-١٠) —
                        // الفتح = العقدة وكل أبنائها وبناتها، والطيّ = أبوها وإخوتها
                        if let exp = pendingExpandScroll, L.positions[exp] != nil {
                            pendingExpandScroll = nil
                            fitGroup(exp, in: L)
                        } else if let col = pendingCollapseScroll {
                            pendingCollapseScroll = nil
                            if L.positions[col] != nil { fitGroup(col, in: L) }
                        } else if !userInteracted {
                            fit(in: geo.size, layout: L)
                        }
                    }
                }
            }

            // ── شريط الأدوات يطفو فوق الشجرة (شفافيته تبان لما تمر العقد تحته) ──
            // الوضع الأفقي: البار يصير جانبياً عمودياً (طلب المالك). المعاينة: بلا أدوات
            if preview == nil {
                if verticalSizeClass == .compact {
                    landscapeSideToolbar
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        .padding(.leading, DS.Spacing.sm)
                        .zIndex(101)
                } else {
                    toolbarRow
                        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { let grew = $0 > chromeMaxY; chromeMaxY = $0; refitAfterChromeChange(grew: grew) }
                        .zIndex(101)
                }

                // «تكبير» / «تصغير» / ↻ — نفس عمود شجرة العائلة (الشكل والمكان والتسميات)
                VStack {
                    Spacer()
                    TreeFloatingTools(isRefreshing: isRefreshing,
                                      onZoomIn: { zoomStep(1.25) },
                                      onZoomOut: { zoomStep(1 / 1.25) },
                                      onRefresh: {
                                          isRefreshing = true
                                          Task {
                                              await onRefresh?()
                                              goHome()
                                              withAnimation { isRefreshing = false }
                                          }
                                      },
                                      onFrame: { toolsFrame = $0 })
                }
                .zIndex(100)
            }
        }
        // «موقعك» ولا عقدة بمعرّف المستخدم أو حسابه المربوط (مراجعة ٢٠٢٦-١١-٢٧ #4)
        .dsAlert(L10n.t("اسمك غير موجود في شجرة النساء", "You're not in the women's tree"),
                 isPresented: $showNotInWomenTree) {
            Button(L10n.t("حسناً", "OK"), role: .cancel) {}
        } message: {
            Text(L10n.t("تُربط الحسابات بمكانها في شجرة النساء من الإدارة، وبعد الربط ينقلك زرّ «موقعك» إلى اسمك مباشرة.",
                        "Admins link accounts to their place in the women's tree. After that, «Me» takes you straight to your name."))
        }
    }

    // MARK: - معاينة «مكانه في الشجرة»

    /// مسار الجذر ← الأب مفتوح وباقي الفروع مطويّة كما تطويها الشجرة (الشخص غير مفتوح فيظهر إخوته)، ثم الانتقال
    /// للشخص بقاعدة «موقعي» نفسها (`focusMember`)
    private func previewLocate(_ f: TreePlaceTreeFocus) {
        var path: [UUID] = []
        var cur: UUID? = f.fatherId
        var seen = Set<UUID>()
        while let c = cur, !seen.contains(c) {
            seen.insert(c)
            path.append(c)
            cur = treeParentId(c)
        }
        // البنات اللواتي يُرسم أزواجهن جنبهن مطويّات (٢٠٢٦-١٢-٠١) — إلا إن كان الشخص هو الزوج: تُفتح زوجته فيظهر
        let husbands = shownHusbandOf
        let wifeOfPerson = husbands.first { $0.value.id == f.personId }?.key
        collapsed = Set(members.compactMap { $0.fatherId }).union(outsideWifeOf.values).union(husbands.keys)
            .subtracting(path).subtracting([wifeOfPerson].compactMap { $0 })
        let L = rebuild()
        let kids = f.fatherId.flatMap { cChildrenOf[$0] } ?? []
        previewLit = Set(path).union(kids.map(\.id)).union([f.personId])
        previewCamera(f, in: L)
    }

    /// كاميرا المعاينة بقواعد الشجرة نفسها (`TreeGroupFit.camera`): الأب والشخص معاً بالتكبير الافتراضي
    /// (تصغير خفيف إن لم يتّسعا) — التمركز على الشخص وحده كان يخفي الأب تحت الشريط
    private func previewCamera(_ f: TreePlaceTreeFocus, in L: Layout) {
        guard viewport.width > 0, viewport.height > 0 else { return }
        let M = L.m
        func box(_ id: UUID) -> CGRect? {
            L.positions[id].map { CGRect(x: $0.x, y: $0.y, width: M.nodeW, height: L.heights[id] ?? M.nodeH) }
        }
        // مجموعة المكان: الجد إن ظهر، الأب بعرض زوجاته/زوجه جنبه، وأبناؤه وبناته (الشخص والشبح بينهم)
        var nodes: [CGRect] = [box(f.personId)].compactMap { $0 }
        if let fid = f.fatherId, let fp = L.positions[fid] {
            let wivesN = min(3, cWives[fid]?.count ?? 0)
            let side = max(L.husbandCells.contains(fid) ? M.husbandOverhang : 0, M.wivesOverhang(wivesN), 0)
            nodes.append(CGRect(x: fp.x - side, y: fp.y, width: M.nodeW + side * 2, height: L.heights[fid] ?? M.nodeH))
            if let g = treeParentId(fid), let gb = box(g) { nodes.append(gb) }
            nodes += (L.childGroups[fid] ?? []).flatMap { $0.flatMap { $0 } }.compactMap(box)
        }
        if nodes.isEmpty, let r = activeRoot, let rb = box(r) { nodes = [rb] }
        let rect = nodes.reduce(CGRect.null) { $0.union($1) }.insetBy(dx: 0, dy: -M.k * DS.Spacing.lg)
        guard !rect.isNull, rect.width > 0 else { return }
        // بالمنتصف أفقياً وعمودياً (طلب المالك ٢٠٢٦-١١-١٣) — `TreePlaceCamera.center`
        let cam = TreePlaceCamera.center(rect: rect, viewport: viewport, k: M.k)
        scale = cam.scale; baseScale = cam.scale
        userInteracted = true
        looseClamp = true
        offset = TreeGroupFit.looseClamp(cam.offset,
                                         content: CGSize(width: L.size.width * cam.scale, height: L.size.height * cam.scale),
                                         viewport: viewport)
        baseOffset = offset
        autoFit = (f.personId, .group, scale, offset)
    }

    /// المعاينة: خارج المسار باهت ٣٥٪، والشخص في الطلب المرفوض باهت — الشجرة العادية كما هي
    private func previewOpacity(_ id: UUID) -> Double {
        guard let preview else { return 1 }
        if !previewLit.contains(id) { return 0.35 }
        return id == preview.personId && preview.mark.fadesPerson ? 0.45 : 1
    }

    /// علامة الشخص (إطار التغيير وشريحته) — نفس علامة شجرة العائلة في المعاينة
    @ViewBuilder
    private func previewMark(_ f: TreePlaceTreeFocus, _ layer: TreePlaceNodeMark.Layer) -> some View {
        if let p = layout.positions[f.personId] {
            let M = layout.m
            let h = layout.heights[f.personId] ?? M.nodeH
            TreePlaceNodeMark(style: f.mark, layer: layer, k: M.k, size: CGSize(width: M.nodeW, height: h))
                .position(x: p.x + M.nodeW / 2, y: p.y + h / 2)
        }
    }

    /// نقر مزدوج في المعاينة: تكبير نحو نقطة اللمس، أو رجوع للتكبير الافتراضي
    private func previewDoubleTap(at location: CGPoint) {
        guard preview != nil else { return }
        let k = layout.m.k
        let base = TreeGroupFit.defaultScale / k
        let zoomedIn = scale > base + 0.05
        let ns: CGFloat = zoomedIn ? base : min(1.8 / k, max(base * 2, 0.95))
        let r = scale > 0 ? ns / scale : 1
        userInteracted = true
        let apply = {
            offset = clampOffset(CGSize(width: location.x - (location.x - offset.width) * r,
                                        height: location.y - (location.y - offset.height) * r))
            scale = ns; baseScale = ns; baseOffset = offset
        }
        if reduceMotion { apply() } else { withAnimation(.easeInOut(duration: 0.3)) { apply() } }
    }

    /// تكبير/تصغير بخطوة ×1.25 حول منتصف الشاشة — بحدود القرص نفسها، وبلا حركة مع «تقليل الحركة»
    private func zoomStep(_ factor: CGFloat) {
        let k = layout.m.k
        let ns = min(1.8 / k, max(TreeGroupFit.minScale / k, scale * factor))
        guard scale > 0, abs(ns - scale) > 0.001 else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        userInteracted = true
        let c = CGPoint(x: viewport.width / 2, y: viewport.height / 2)
        let r = ns / scale
        let target = CGSize(width: c.x - (c.x - offset.width) * r, height: c.y - (c.y - offset.height) * r)
        let apply = {
            scale = ns; baseScale = ns
            offset = clampOffset(target); baseOffset = offset
        }
        if reduceMotion { apply() } else { withAnimation(.easeInOut(duration: 0.25)) { apply() } }
    }

    /// إعادة بناء الكاش (البيانات + التخطيط) — تُستدعى فقط عند تغيّر الطيّ/البيانات.
    @discardableResult
    private func rebuild() -> Layout {
        cChildrenOf = childrenOf
        cWives = wivesByHusband
        cOutsideHusband = shownHusbandOf
        let L = computeLayout()
        layout = L
        return L
    }

    // ─── شريط الأدوات العلوي — نفس بطاقة شجرة العائلة المدمّجة (`treeToolbarCard`) ───
    private var toolbarRow: some View {
        HStack(spacing: DS.Spacing.sm) {
            // البداية — رجوع للجذر + إعادة الملاءمة (بحركة واضحة)
            homeButton(.toolbar)

            Spacer(minLength: 0)

            // التبويب [شجرة العائلة / النساء] — بعرض نصّه في الوسط
            if let treeTab {
                FamilyTreeTabBar(selection: treeTab)
            }

            Spacer(minLength: 0)

            // موقعي — يوسّع مسار العضو ويتمركز عليه (وإلا على الجذر)
            locateButton(.toolbar)
        }
        .padding(.horizontal, DS.Spacing.sm)
        .padding(.vertical, DSBox.treeToolbarPadV)
        // زجاج + لمسة الطين + إطار شعري + ظلّ خفيف — نفس بار شجرة العائلة
        .treeToolbarCard()
        .padding(.horizontal, DS.Spacing.sm)
        .padding(.top, DS.Spacing.sm)
    }

    /// بار جانبي عمودي للوضع الأفقي — نفس أدوات البار العلوي (طلب المالك)
    private var landscapeSideToolbar: some View {
        VStack(spacing: DS.Spacing.xs) {
            homeButton(.mini)

            if let treeTab {
                FamilyTreeSideTabs(selection: treeTab)
            }

            locateButton(.mini)
        }
        .padding(DS.Spacing.xs)
        .treeToolbarCard()
    }

    /// «البداية» — زرّ العُدّة الدائري (نفس زرّ شجرة العائلة: ٣٤ في الشريط العلوي، ٢٧ في الجانبي، برمز بحبر الشجرة)
    private func homeButton(_ size: DSNavButtonSize) -> some View {
        DSHeaderButton(symbol: "house.fill", label: L10n.t("البداية", "Start"), context: .surface,
                       size: size, tint: AppSection.tree.ink) {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            goHome()
        }
    }

    /// «موقعي» — زرّ العُدّة الدائري
    private func locateButton(_ size: DSNavButtonSize) -> some View {
        DSHeaderButton(symbol: "location.fill", label: L10n.t("موقعك", "Me"), context: .surface,
                       size: size, tint: AppSection.tree.ink) {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            if let mid = meWomanId, byId[mid] != nil {
                locate(mid)
            } else {
                // لا تخمين ولا رجوع صامت للبداية — رسالة واضحة (مراجعة ٢٠٢٦-١١-٢٧ #4)
                showNotInWomenTree = true
            }
        }
    }

    /// الانتقال لعضو («موقعك» وفتح الشجرة على عضوة) — نفس قاعدة شجرة العائلة: التكبير الافتراضي، العضو بمنتصف
    /// الشاشة أفقياً وفوق المنتصف قليلاً (`TreeGroupFit.memberAnchorY`) فيظهر أبوه فوقه وأبناؤه تحته
    /// - exactCenter: «موقعك» — العقدة نفسها بمنتصف الشاشة أفقياً وعمودياً أينما كانت (طلب المالك ٢٠٢٦-١١-٣٠)
    private func focusMember(_ id: UUID, in L: Layout, exactCenter: Bool = false) {
        guard let p = L.positions[id], viewport.width > 0, viewport.height > 0 else { return }
        let s = TreeGroupFit.defaultScale / L.m.k
        let node = CGRect(x: p.x, y: p.y, width: L.m.nodeW, height: L.heights[id] ?? L.m.nodeH)
        scale = s; baseScale = s
        userInteracted = true
        looseClamp = true
        let area = cameraArea(viewport)
        // «موقعك»: صفوف الإخوة كلها (أبناء أمّها/أبيها الظاهرون، بالمجموعتين) بمنتصف الشاشة
        let siblings: CGRect? = treeParentId(id).flatMap { L.childGroups[$0] }.map { groups in
            groups.flatMap { $0 }.flatMap { $0 }.reduce(CGRect.null) { r, cid in
                guard let q = L.positions[cid] else { return r }
                return r.union(CGRect(x: q.x, y: q.y, width: L.m.nodeW, height: L.heights[cid] ?? L.m.nodeH))
            }
        }
        let target = exactCenter
            ? TreeFocusCamera.familyCentered(member: node, family: (siblings?.isNull ?? true) ? nil : siblings,
                                             avail: area.avail, bandMidX: area.band.midX, scale: s)
            : TreeGroupFit.memberOffset(node: node, area: area, scale: s)
        offset = TreeGroupFit.looseClamp(target, content: CGSize(width: L.size.width * s, height: L.size.height * s),
                                         viewport: viewport)
        baseOffset = offset
        autoFit = (id, exactCenter ? .me : .member, scale, offset)
    }

    /// حركة الكاميرا بسلاسة — ومباشرة مع «تقليل الحركة»
    private func moveCamera(_ body: @escaping () -> Void) {
        if reduceMotion { body() } else { withAnimation(DSMotion.camera) { body() } }
    }

    /// المساحة الظاهرة: تحت بطاقة الأدوات العائمة (≈٧٩ قبل أن تُقاس)، فوق الشريط السفلي، والجانب = عمود الأزرار
    /// (والبار الجانبي أفقياً) — `TreeGroupFit.area`
    private func cameraArea(_ viewport: CGSize) -> TreeGroupFit.Area {
        let landscape = viewport.width > viewport.height
        // المعاينة: بلا شريط أدوات — أعلاها شريط «هذا مكانه بعد التنفيذ» وحده
        let chromeTop: CGFloat = preview.map(\.chromeTop) ?? (landscape ? 0
            : (chromeMaxY > canvasFrame.minY ? chromeMaxY - canvasFrame.minY : 79))
        return TreeGroupFit.area(viewport: viewport, canvas: canvasFrame, chromeTop: chromeTop, tools: toolsFrame,
                                 sideBar: landscape ? DS.Icon.tapTarget + DS.Spacing.lg + TreeGroupFit.margin : 0)
    }

    /// يلائم «مجموعة» (الأب + أبناؤه وبناته الظاهرون) داخل المساحة الظاهرة تحت بطاقة الأدوات بهامش مريح —
    /// نفس قاعدة شجرة العائلة: تكبير حتى ٠٫٩ للأبناء القليلين، وتصغير حتى أدنى حدّ القرص للكثيرين.
    private func fitGroup(_ pid: UUID, in L: Layout, size: CGSize? = nil, home: Bool = false) {
        let viewport = size ?? self.viewport
        guard viewport.width > 0, viewport.height > 0, let pp = L.positions[pid] else { return }
        let M = L.m
        // الأب بعرض الزوجات/الزوج جنبه
        let wivesN = min(3, cWives[pid]?.count ?? 0)
        let side = max(L.husbandCells.contains(pid) ? M.husbandOverhang : 0, M.wivesOverhang(wivesN), 0)
        var nodes = [CGRect(x: pp.x - side, y: pp.y, width: M.nodeW + side * 2, height: L.heights[pid] ?? M.nodeH)]
        for id in (L.childGroups[pid] ?? []).flatMap({ $0.flatMap { $0 } }) {
            guard let p = L.positions[id] else { continue }
            nodes.append(CGRect(x: p.x, y: p.y, width: M.nodeW, height: L.heights[id] ?? M.nodeH))
        }
        let rect = nodes.reduce(CGRect.null) { $0.union($1) }
        // السقف = التكبير الافتراضي دائماً: تتّسع → الافتراضي (تحريك فقط)، لا تتّسع → تصغير خفيف (`gentleFloor`)
        let r = TreeGroupFit.autoRange(k: M.k)
        let cam = TreeGroupFit.camera(rect: rect, nodes: nodes, area: cameraArea(viewport), lo: r.lo, hi: r.hi, home: home)
        scale = cam.scale; baseScale = cam.scale
        if !home { userInteracted = true }
        // بلا الحدود العادية: كانت تُزيح المجموعة القريبة من طرف الكانفس خارج المساحة الظاهرة
        looseClamp = true
        offset = TreeGroupFit.looseClamp(cam.offset,
                                         content: CGSize(width: L.size.width * cam.scale, height: L.size.height * cam.scale),
                                         viewport: viewport)
        baseOffset = offset
        autoFit = (pid, home ? .home : .group, scale, offset)
    }

    /// تغيّر ارتفاع بطاقة الأدوات بعد آخر حركة تلقائية والمستخدم لم يحرّك شيئاً: أعد الحركة نفسها —
    /// كبرت (ظهر مسار الأسماء) فلا يختفي شيء تحتها، أو صغرت في «البداية» (اختفى المسار) فتبقى مطابقة لأول فتح.
    /// تصغيرها في غير «البداية» (فتح البحث) لا يحرّك الشجرة
    private func refitAfterChromeChange(grew: Bool) {
        guard let f = autoFit, grew || f.mode == .home,
              f.scale == scale, f.offset == offset, layout.positions[f.id] != nil else { return }
        moveCamera {
            switch f.mode {
            case .member: focusMember(f.id, in: layout)
            case .me:     focusMember(f.id, in: layout, exactCenter: true)
            case .group, .home: fitGroup(f.id, in: layout, home: f.mode == .home)
            }
        }
    }

    /// ينزل ليجعل العقدة (الأب) قرب أعلى الشاشة فتظهر أبناؤه تحته.
    private func scrollNodeToTop(_ id: UUID, in L: Layout) {
        guard let p = L.positions[id], viewport.width > 0 else { return }
        userInteracted = true
        let s = baseScale
        // أفقي: بلا بار علوي — هامش أصغر يعطي مساحة أكبر للأبناء
        let topMargin: CGFloat = viewport.width > viewport.height ? 16 : 70
        let cx = (p.x + L.m.nodeW / 2) * s
        withAnimation(reduceMotion ? nil : DSMotion.camera) {
            offset = clampOffset(CGSize(width: viewport.width / 2 - cx,
                                        height: topMargin - p.y * s))
            baseOffset = offset
        }
    }

    /// «موقعي»: يوسّع مسار الأجداد حتى العضو، ويعرض **النسب كامل من الجذر لين اسمك** معًا.
    private func locate(_ id: UUID) {
        let ids = byId
        guard let node = ids[id] else { if let r = activeRoot { moveCamera { focusMember(r, in: layout) } }; return }
        // الزوجة الوافدة (بلا أب في الشجرة) تُرسم كبسولة جنب زوجها — فالمسار والتمركز على الزوج، وفرعه يُفتح فتظهر؛
        // والزوج من خارج العائلة مربّع جنب زوجته — التمركز عليها (`WomenFocusTarget`، مفحوص: W2)
        let target = WomenFocusTarget.resolve(id: id, fatherInTree: node.fatherId.flatMap { ids[$0] } != nil,
                                              husbandId: node.husbandId,
                                              husbandInTree: node.husbandId.flatMap { ids[$0] } != nil,
                                              outsideWifeOf: outsideWifeOf)
        // مسار الأجداد (عبر الأب) من العضو للأعلى
        var path: [UUID] = []
        var cur: UUID? = target
        var seen = Set<UUID>()
        while let c = cur, !seen.contains(c) {
            seen.insert(c)
            path.append(c)
            cur = treeParentId(c)
        }
        // نفس «موقعي» في شجرة العائلة (طلب المالك ٢٠٢٦-١٠-٢٥): خط الأجداد وحده مفتوح وباقي الفروع مطويّة،
        // الزوم كما هو، والعقدة مميّزة بـ «أنت هنا» وإطار ٥ ثوانٍ. البنات اللواتي يُرسم أزواجهن جنبهن مطويّات أيضاً
        // (٢٠٢٦-١٢-٠١)؛ الهدف في المسار فيُفتح — «موقعك» للزوج من خارج العائلة هدفه زوجته فيظهر جنبها
        collapsed = Set(members.compactMap { $0.fatherId }).union(outsideWifeOf.values)
            .union(shownHusbandOf.keys).subtracting(path)
        let L = rebuild()
        // «موقعك»: العقدة نفسها بمنتصف الشاشة تماماً (طلب المالك ٢٠٢٦-١١-٣٠)
        moveCamera { focusMember(target, in: L, exactCenter: true) }
        meHighlight = target
        meHighlightTask?.cancel()
        meHighlightTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 5_000_000_000)   // = TreeConst.highlightDuration في شجرة العائلة
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.3)) { meHighlight = nil }
        }
    }

    // ─── العقدة ───
    /// إطار الشخص حسب نوعه (اختيار المالك «ج» ٢٠٢٦-١٢-٠١) — القرار في `WomenNodeFrame` (مفحوص: tests/admin-redesign/W4).
    /// «له أب» = `father_id` مسجَّل، لا ظهور الأب في القائمة: الأب المخفي أو المعلّق لا يجعل بنت العائلة «من خارجها»
    private func nodeFrame(_ p: FamilyMember) -> WomenNodeFrame {
        WomenNodeFrame.resolve(id: p.id, isFemale: p.isFemale, fatherId: p.fatherId, motherId: p.motherId,
                               fatherInTree: p.fatherId != nil, hasHusband: p.husbandId != nil,
                               outside: WomenStore.outsideFamilyIds)
    }

    @ViewBuilder
    private func nodeView(_ m: FamilyMember, at p: CGPoint) -> some View {
        // مقاسات التخطيط نفسها × معامل «حجم النص» — كل ما في العقدة × k (١ = الشكل الافتراضي)
        let M = layout.m, k = M.k
        let CIRCLE = M.circle, RING = M.ring, NODE_W = M.nodeW
        let PILL_H = M.pillH, LIFE_H = M.lifeH, NODE_H = M.nodeH
        let deceased = m.isDeceased == true
        let female = m.isFemale
        // شكل خاص للنساء (طلب المالك ٢٠٢٦-١٠-٢٧، اختار «ورقة»): زاويتان متقابلتان مدوّرتان بالكامل،
        // والرجال دائرة مثل شجرة العائلة. CORNER لزخرفة الطين فقط (تُقصّ على الشكل)
        let CORNER = female ? 28 * k : M.corner
        let leafSharp: CGFloat = 6 * k
        // الإناث وردي ثابت؛ المتوفّاة وردي أغمق (طلب المالك). الذكر المتوفّى يبقى رمادياً.
        let accent: Color = female
            ? (deceased ? DS.Color.femaleDeceased : rose)
            : (deceased ? DS.Color.textTertiary : DS.Color.male)   // الذكر: كحلي ثابت (معنى)
        // حافة الأنثى المتوفّاة بلون متناسق مع الوردي الغامق (نبيذي) لتتميّز عن الحيّة — طلب المالك
        let border: Color = (female && deceased) ? DS.Color.femaleDeceasedBorder : accent
        // الإطار حسب نوع العضو («ج» ٢٠٢٦-١٢-٠١) — الحلقة الأولى مكان إطار اليوم، والثانية للمزدوج × k
        let frame = nodeFrame(m)
        let frameLine = WomenSpouseGeometry.frameLine * k
        let frameInner = WomenSpouseGeometry.frameInner * k, frameOuter = WomenSpouseGeometry.frameOuter * k
        let dashLine = WomenSpouseGeometry.frameDashLine * k, dashInner = WomenSpouseGeometry.frameDashInner * k
        // المزدوج: شارات الزوايا (الوفاة، العدد، الإخفاء) تخرج إلى الحلقة الثانية بدل أن تقطع الحلقتين
        let badgeShift = frame == .daughterChild ? frameOuter - frameInner : 0
        let kids = cChildrenOf[m.id] ?? []
        let isCollapsed = collapsed.contains(m.id)
        let showWives = !isCollapsed && !kids.isEmpty
        let wives = showWives ? (cWives[m.id] ?? []) : []

        // كل البنات «ورقة» — ومنهن من لها زوج من خارج العائلة (شكل «ب»، ٢٠٢٦-١١-٢٤)
        let leafNode = female
        let shape = TreeNodeShape(leaf: leafNode, sharp: leafSharp)
        // صورة الذكر: صورة عقدته، وإلا صورة حسابه المرتبط (ابن البنت) — الإناث بلا صور دائماً
        let maleAvatar: String? = female ? nil
            : ((m.avatarUrl?.isEmpty == false ? m.avatarUrl : nil) ?? linkedAvatars[m.id])
        let noPhotoMale = !female && maleAvatar.flatMap { URL(string: $0) } == nil

        // ٧ بين الصورة والاسم = مكان حلقة شجرة العائلة (circleFull ١١٢ − الدائرة ١٠٥) — الاسم بنفس موضعه هناك
        VStack(spacing: 7 * k) {
            ZStack {
                // الزوجات جنب العضو — دائماً جنب بعض (طلب المالك)؛
                // الاسم الطويل ينزل على سطرين تحت مربعه بدل تكديس المربعات
                // الأولى على يمين العضو والثانية (والثالثة بعدها) على يساره (طلب المالك ٢٠٢٦-١١-٠٧) —
                // الشجرة مرسومة LTR، فاليسار = الأقرب للعضو آخر الصف
                // شكل العضو (squircle) — إطار أخف. المتوفّى: صورة غير ملوّنة.
                // قاعدة معتمة تحت اللون الشفاف — تمنع ظهور خط القوس خلف خلفية العضو
                shape
                    .fill(DS.Color.background)
                    // مربع الابنة بنفس غمقة مربع الزوجة (طلب المالك) — رمادي أنعم قليلاً
                    .overlay(shape.fill(deceased && !female
                        ? DS.Color.textTertiary.opacity(DS.Opacity.disabled)
                        : accent)
                        // الذكر بلا صورة — أرضية فاتحة بلونه والرسم فوقها
                        .opacity(noPhotoMale ? DS.Opacity.tintFillStrong : 1))
                    .frame(width: CIRCLE, height: CIRCLE)
                    // «موقعي»: إطار «أنت هنا» ونصّها فوق الصورة — نفس شجرة العائلة
                    .overlay {
                        if meHighlight == m.id {
                            TreeNodeShape(leaf: leafNode, sharp: leafSharp + 5 * k)
                                .stroke(DS.Color.currentLocation, lineWidth: 4 * k)
                                .frame(width: CIRCLE + 10 * k, height: CIRCLE + 10 * k)
                                .shadow(color: DS.Color.currentLocation.opacity(0.5), radius: 12 * k)
                                .transition(.opacity)
                        }
                    }
                    .overlay(alignment: .top) {
                        if meHighlight == m.id {
                            Text(L10n.t("أنت هنا", "You"))
                                .dsTreeFont(.treeYouHere, k)
                                .foregroundColor(DS.Color.onTint)
                                .padding(.horizontal, DS.Spacing.sm * k)
                                .padding(.vertical, DS.Spacing.xs * k)
                                .background(DS.Color.currentLocation)
                                .clipShape(Capsule())
                                .offset(y: -18 * k)
                                .transition(.opacity)
                        }
                    }
                    .overlay(
                        Group {
                            if !female, let url = maleAvatar, let u = URL(string: url) {
                                CachedAsyncImage(url: u) { img in img.resizable().scaledToFill() } placeholder: {
                                    Image(systemName: "person.fill")
                                        .dsTreeGlyph(DS.Glyph.xl, k, weight: .semibold)
                                        .foregroundColor(DS.Color.textOnPrimary)
                                }
                                .frame(width: CIRCLE, height: CIRCLE).clipShape(shape)
                                .saturation(deceased ? 0 : 1)          // متوفّى → غير ملوّنة
                            } else if female {
                                // الإناث: كلمة «ابنة» بدل الحرف الأول
                                Text(L10n.t("ابنة", "Daughter"))
                                    .dsTreeFont(.headline, k)
                                    .minimumScaleFactor(0.7)
                                    .lineLimit(1)
                                    .foregroundColor(DS.Color.textOnPrimary)
                            } else {
                                // الذكر بلا صورة: مجسّم «مجسّمات» بلون الذكر/المتوفّى نفسه
                                TreeAvatarArt(tint: accent, size: CIRCLE - 6 * k)
                                    .equatable()
                            }
                        }
                    )
                    // حواف متّحدة المركز (طلب المالك): الأبيض داخل الحافة تماماً، والملوّن خارجها
                    // بنصف قطر أكبر بمقدار المسافة نفسها — فتتطابق الزوايا ولا تتعرّج
                    // (حلقة بيضاء رسم — نفس لون النص فوق التعبئة)
                    .overlay(shape.strokeBorder(DS.Color.textOnPrimary, lineWidth: RING))
                    .overlay(Color.clear
                        .modifier(DSClaySkin(active: female, radius: CORNER, onFill: true, section: .tree))
                        .clipShape(shape))
                    // الإطار الخارجي حسب نوع العضو (اختيار المالك «ج» ٢٠٢٦-١٢-٠١، `WomenNodeFrame`): من العائلة إطار
                    // اليوم بلونه، ومن خارج العائلة الشكل نفسه بخطّ ذهبي متقطّع، وأبناء البنات حلقتان بلونه.
                    // الشارات فوقه كما هي
                    .overlay {
                        switch frame {
                        case .family:
                            TreeNodeShape(leaf: leafNode, sharp: leafSharp + frameInner)
                                .strokeBorder(border, lineWidth: frameLine)
                                .padding(-frameInner)
                        case .outside:
                            TreeNodeShape(leaf: leafNode, sharp: leafSharp + dashInner)
                                .strokeBorder(DS.Color.accentLight,
                                              style: StrokeStyle(lineWidth: dashLine,
                                                                 dash: WomenSpouseGeometry.frameDash.map { $0 * k }))
                                .padding(-dashInner)
                        case .daughterChild:
                            ZStack {
                                TreeNodeShape(leaf: leafNode, sharp: leafSharp + frameInner)
                                    .strokeBorder(border, lineWidth: frameLine)
                                    .padding(-frameInner)
                                TreeNodeShape(leaf: leafNode, sharp: leafSharp + frameOuter)
                                    .strokeBorder(border, lineWidth: frameLine)
                                    .padding(-frameOuter)
                            }
                        }
                    }
                    // شارة الوفاة: قلب مكسور رمادي (غير ملوّن)
                    .overlay(alignment: .bottomTrailing) {
                        if deceased {
                            Circle().fill(DS.Color.background)
                                .frame(width: DS.Icon.avatarBadge * k, height: DS.Icon.avatarBadge * k)
                                .overlay(
                                    Image(systemName: "leaf.fill")
                                        .dsTreeGlyph(DS.Glyph.microCompact, k)
                                        .foregroundColor(DS.Color.textSecondary)
                                )
                                .offset(x: 4 * k + badgeShift, y: 4 * k + badgeShift)
                        }
                    }
                    // شارة الإخفاء: عين مشطوبة — لا يراها إلا الإداري، لأن
                    // المخفيّ لا يصل العضو العادي أصلًا. تميّز «مخفية عن الشجرة»
                    // من الظاهرة بلا فتح التفاصيل.
                    .overlay(alignment: .topTrailing) {
                        if m.isHiddenFromTree {
                            Circle().fill(DS.Color.background)
                                .frame(width: DS.Icon.avatarBadge * k, height: DS.Icon.avatarBadge * k)
                                .overlay(
                                    Image(systemName: "eye.slash.fill")
                                        .dsTreeGlyph(DS.Glyph.microCompact, k)
                                        .foregroundColor(DS.Color.slate)
                                )
                                .offset(x: 4 * k + badgeShift, y: -4 * k - badgeShift)
                        }
                    }
                    // «من خارج العائلة» / «ابن بنت» (أبناء البنات، ٢٠٢٦-١١-٠٧) — كبسولة صغيرة على حافة الصورة السفلى
                    .overlay(alignment: .bottom) {
                        if let tag = outsideTag(m) {
                            Text(tag.text)
                                .dsTreeFont(.badge, k)
                                .foregroundColor(DS.Color.textOnPrimary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                                .padding(.horizontal, DS.Spacing.xsm * k)
                                .padding(.vertical, DS.Spacing.xxs * k)
                                .background(Capsule().fill(tag.fill))
                                .overlay(Capsule().stroke(DS.Color.textOnPrimary, lineWidth: 1 * k))
                                .offset(y: 6 * k)
                        }
                    }
                    // المخفيّ باهت — إشارة ثانية تُقرأ من بعيد دون تمييز الشارة
                    .opacity(m.isHiddenFromTree ? DS.Opacity.disabled : 1)
                    // شارة عدد الأبناء + سهم — فوق يسار الصورة (طلب المالك)؛ والبنت بلا أبناء ولها زوج يُرسم جنبها:
                    // السهم وحده بلا رقم لإظهار زوجها (طلب المالك ٢٠٢٦-١٢-٠١، `WomenNodeBadge`، مفحوص: W4).
                    // الضغط عليها = الضغط على الصورة، والقارئ الصوتي يقرأ تلميح العقدة («يُظهر زوجها»/«يُخفي زوجها»)
                    .overlay(alignment: .topLeading) {
                        if let badge = WomenNodeBadge.resolve(kids: kids.count, hasShownHusband: cOutsideHusband[m.id] != nil,
                                                              collapsed: isCollapsed) {
                            HStack(spacing: DS.Spacing.xxs * k) {
                                if let count = badge.count {
                                    Text("\(count)")
                                        .dsTreeFont(.nodeCount, k)   // نفس شارة شجرة العائلة
                                }
                                Image(systemName: "chevron.down")
                                    .dsTreeGlyph(DS.Glyph.xs, k, weight: .heavy)
                                    .rotationEffect(.degrees(badge.expanded ? 180 : 0))
                            }
                            .foregroundColor(DS.Color.textOnPrimary)
                            .padding(.horizontal, DS.Spacing.sm * k)
                            .frame(minWidth: 34 * k, minHeight: 32 * k)
                            // غامق قسم الشجرة (كان كحلياً ثابتاً) — أغمق من لون العضو بلا صورة (طلب المالك)
                            .background(Capsule().fill(AppSection.tree.deep))
                            .overlay(Capsule().stroke(DS.Color.textOnPrimary, lineWidth: 1.2 * k))
                            .offset(x: -7 * k - badgeShift, y: -7 * k - badgeShift)
                        }
                    }
            }
            .frame(width: CIRCLE, height: CIRCLE)
            // الصورة: توسيع/طي الأبناء — وبلا أبناء تفتح التفاصيل (طلب المالك). الضغطة المكتملة تقفز العقدة نفسها
            // (حالتها داخل العقدة — `DSTreeNodeTap`)، لكل العقد بأبناء وبلا أبناء
            .modifier(DSTreeNodeTap { tapNode(m, hasKids: !kids.isEmpty) })
            // القارئ الصوتي: جملة واحدة للعقدة — الاسم، الصلة، «متوفاة»، وما يحدث بالضغط (مراجعة ٢٠٢٦-١١-٢٧ #12).
            // قبل مربّعات الزوجات والزوج فتبقى عناصر مستقلة؛ وكبسولة الاسم تحتها مخفية عنه (إجراء «التفاصيل» هنا)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(WomenNodeSpeech.label(name: PersonName.displayFirst(firstName: m.firstName, fullName: m.fullName),
                                                      isFemale: female, deceased: deceased,
                                                      relation: outsideTag(m)?.text))
            .accessibilityHint(WomenNodeSpeech.hint(children: kids.count, collapsed: isCollapsed,
                                                    hasHusband: cOutsideHusband[m.id] != nil))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { tapNode(m, hasKids: !kids.isEmpty) }
            .accessibilityAction(named: Text(L10n.t("التفاصيل", "Details"))) { onSelect?(m) }
            // الزوجات جنب العضو — الأولى يمين والثانية والثالثة يسار (طلب المالك ٢٠٢٦-١١-٠٧)، بشكل الزوج
            // (طلب المالك ٢٠٢٦-١١-٠٩)، ومربّعاتهن على مستوى وسط شكله. فوق الشكل لا داخله — لا يكبّر العقدة
            .overlay(alignment: .top) {
                if !wives.isEmpty {
                    let shown = Array(wives.prefix(3))
                    let right = Array(shown.prefix(1))
                    let left = Array(shown.dropFirst().reversed())
                    ZStack(alignment: .top) {
                        // خطّ ذهبي واحد في كل جهة: من حافة شكله إلى أبعد زوجة فيها — نفس خط زوج البنت
                        // (طلب المالك ٢٠٢٦-١١-٢٨ «وحّد الشكل»، `WomenSpouseGeometry.lineTo`)
                        spouseLine(count: right.count, leading: false)
                            .offset(y: M.wifeSquare / 2 - M.k)
                        if !left.isEmpty {
                            spouseLine(count: left.count, leading: true)
                                .offset(y: M.wifeSquare / 2 - M.k)
                        }
                        HStack(alignment: .top, spacing: M.wifeSpacing) {
                            ForEach(right) { wifeCell($0) }
                        }
                        .offset(x: M.wivesCenterX(right.count))
                        if !left.isEmpty {
                            HStack(alignment: .top, spacing: M.wifeSpacing) {
                                ForEach(left) { wifeCell($0) }
                            }
                            .offset(x: -M.wivesCenterX(left.count))
                        }
                    }
                    .offset(y: CIRCLE / 2 - M.wifeSquare / 2)
                }
            }
            // «ب» (اختيار المالك ٢٠٢٦-١١-٢٤): زوجها من خارج العائلة دائرة صغيرة يمينها مكان الزوجة الأولى، على مستوى
            // وسط شكلها، وخط ذهبي قصير من حافتها إلى دائرته. فوق الشكل لا داخله — لا يكبّر العقدة
            .overlay(alignment: .top) {
                if layout.husbandCells.contains(m.id), let h = cOutsideHusband[m.id] {
                    // من خارج العائلة: دائرته بحجم عقدتها (١٠٥ × k)، ومن العائلة ٩٢ كما اليوم — الموضع والخط من مقاسه الفعلي
                    let hOutside = nodeFrame(h) == .outside
                    ZStack(alignment: .top) {
                        spouseLine(count: 1, leading: false, husbandOutside: hOutside)
                            .offset(y: CIRCLE / 2 - M.k)
                            .opacity(h.isHiddenFromTree ? DS.Opacity.disabled : 1)
                        husbandCell(h)
                            .offset(x: M.husbandCellX, y: CIRCLE / 2 - M.spouse.husbandSquare(outside: hOutside) / 2)
                    }
                }
            }

            // الاسم كبسولة واحدة للحي والمتوفّى، وللمتوفّى مربّع ثانٍ منفصل تحته للسنوات بخط أكبر — نفس شجرة العائلة
            // (طلب المالك ٢٠٢٦-١٠-٢٧)
            VStack(spacing: 0) {
                // الاسم الأول وحده — الكامل «اسمها + اسم أبيها» محفوظ (قرار المالك ٢٠٢٦-١١-٢٨)
                Text(PersonName.displayFirst(firstName: m.firstName, fullName: m.fullName))
                    .dsTreeFont(.title3Tree, k)
                    .foregroundColor(DS.Color.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(TreeNodeText.minScale)   // حدّ شجرة العائلة (مراجعة ٢٠٢٦-١١-٢٧ #6؛ كان ٠٫٥)
                    .padding(.horizontal, 10 * k)   // هامش الاسم نفسه في الشجرتين
                    .frame(width: NODE_W - 8 * k)   // نفس فراغ شجرة العائلة بين المربّعات
                    .frame(height: PILL_H)
                    .background(DS.Color.surface)
                if deceased {
                    Text(lifeSpanNeat(m) ?? L10n.t(m.isFemale ? "متوفية" : "متوفى", "Deceased"))
                        .dsTreeFont(.treeYears, k)
                        .foregroundColor(DS.Color.textOnPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .environment(\.layoutDirection, .leftToRight)
                        .padding(.horizontal, 12 * k)
                        .frame(width: NODE_W - 8 * k, height: LIFE_H)
                        .background(DS.Color.deceasedStrip)   // عنّابي بدرجة خفيفة (طلب المالك)
                }
            }
            // بطاقة واحدة متصلة بأطراف كالكبسولة — نفس شجرة العائلة (طلب المالك ٢٠٢٦-١٠-٢٧)
            .clipShape(RoundedRectangle(cornerRadius: PILL_H / 2, style: .continuous))
            .modifier(DSClaySkin(radius: PILL_H / 2, compact: true, section: .tree))
            .overlay(RoundedRectangle(cornerRadius: PILL_H / 2, style: .continuous)
                .stroke(female && deceased ? border.opacity(DS.Opacity.selectedStroke) : accent.opacity(DS.Opacity.tintStroke),
                        lineWidth: DS.Border.width * k))
            .onTapGesture { if TreeTapGuard.allowsTap { onSelect?(m) } }   // الاسم يفتح تفاصيل العضو (طلب المالك)
            .accessibilityHidden(true)   // مقروء مع العقدة، و«التفاصيل» إجراء عليها
        }
        .frame(width: NODE_W, height: layout.heights[m.id] ?? NODE_H, alignment: .top)  // ارتفاع ثابت → الأسماء بنفس المستوى
        .position(x: p.x + NODE_W / 2, y: p.y + (layout.heights[m.id] ?? NODE_H) / 2)
        // دخول متدرّج: أبناء العقدة المتوسّعة ينزلون واحدًا بعد الآخر
        // «تقليل الحركة»: ظهور واختفاء بلا تكبير ولا انزلاق ولا تدرّج
        .transition(reduceMotion ? AnyTransition.identity : .asymmetric(
            insertion: AnyTransition.scale(scale: 0.55, anchor: .top)
                .combined(with: .offset(y: -10))
                .combined(with: .opacity)
                .animation(DSMotion.treeNodeIn.delay(staggerDelay(m))),
            removal: AnyTransition.opacity.animation(DSMotion.treeNodeOut)
        ))
    }

    /// الخطّ الذهبي بين العضو وزوجه/زوجاته في جهة: من حافة شكله إلى أبعد خلية — `WomenSpouseGeometry`.
    /// - husbandOutside: لجهة زوج البنت — الخط حتى حافة دائرته بمقاسها الفعلي (الكبيرة لمن هو من خارج العائلة)
    private func spouseLine(count: Int, leading: Bool, husbandOutside: Bool? = nil) -> some View {
        let g = layout.m.spouse
        let from = g.lineFrom, to = husbandOutside.map { g.husbandLineTo(outside: $0) } ?? g.lineTo(count)
        let mid = (from + to) / 2
        return Rectangle()
            .fill(DS.Color.accentLight)
            .frame(width: max(0, to - from), height: 2 * layout.m.k)
            .offset(x: leading ? -mid : mid)
            .accessibilityHidden(true)
    }

    /// خلية زوجة واحدة — نفس خلية زوج البنت تماماً (طلب المالك ٢٠٢٦-١١-٢٨ «وحّد الشكل»): شكل بمقاسه بلون النساء
    /// وكلمة «زوجة» (بلا صور للنساء)، وكبسولة اسم بخط اسم العضو (الاسم الثلاثي، سطران إن طال)، و«متوفية» شريطاً تحته
    private func wifeCell(_ w: FamilyMember) -> some View {
        spouseCell(w, name: tripleName(w), female: true)
    }

    /// الاسم الثلاثي (طلب المالك ٢٠٢٦-١١-٠٩): الاسم، واسم الأب، والعائلة — «مسعود عاشور بوشهري»
    private func tripleName(_ p: FamilyMember) -> String {
        let full = p.fullName.trimmingCharacters(in: .whitespacesAndNewlines)
        let first = p.firstName.trimmingCharacters(in: .whitespacesAndNewlines)
        // الاسم الكامل بوحداته (عبد الله… وحدة واحدة) — الأطول من الحقلين
        let parts = PersonName.units(full.count >= first.count ? full : first)
        guard parts.count > 3 else { return parts.joined(separator: " ") }
        // العائلة: آخر وحدة، ومعها لقب قبلها «الشيخ موسى» / «السيد …» (وحدة تبدأ بـ«ال» قبل اسم بلا «ال»)
        var family = [parts[parts.count - 1]]
        let before = parts[parts.count - 2]
        if before.hasPrefix("ال"), !family[0].hasPrefix("ال"), parts.count > 4 { family.insert(before, at: 0) }
        return ([parts[0], parts[1]] + family).joined(separator: " ")
    }

    /// لون حلقة الزوج: كحلي الرجال، والمتوفى رمادي
    private func husbandRingColor(_ h: FamilyMember) -> Color {
        h.isDeceased == true ? DS.Color.textTertiary : DS.Color.male
    }

    /// خلية الزوج جنب البنت — شكل «ب» (اختيار المالك ٢٠٢٦-١١-٢٤): دائرة بحدّ كحلي (رمادي للمتوفى)، فيها صورته
    /// إن وُجدت وإلا أول حرف من اسمه، وتحتها كبسولة اسمه الأول والعائلة. الضغط يفتح تفاصيله
    private func husbandCell(_ h: FamilyMember) -> some View {
        spouseCell(h, name: wifeShortName(h), female: false)
    }

    /// خلية الزوج/الزوجة الواحدة (٢٠٢٦-١١-٢٨): نفس المقاس والكبسولة والمسافة للاثنين — الفرق اللون والشكل.
    /// كل واحد بلونه (طلب المالك ٢٠٢٦-١١-٢٨ «كل واحد منهم لون اذا الزوج بدون صورة»): الزوجة «ورقة» بلون الإناث
    /// وكلمة «زوجة»، والزوج دائرة بصورته، وبلا صورة دائرة مليئة بلون الذكور وأول حرف أبيض (المتوفى رمادي)
    /// الإطار حسب نوعه («ج» ٢٠٢٦-١٢-٠١، `WomenNodeFrame`): من خارج العائلة (الزوجة الوافدة، وزوج البنت من خارجها)
    /// ذهبي متقطّع حول الشكل، وغيره بلا إطار خارجي كما اليوم. زوج البنت من خارج العائلة دائرته بحجم عقدتها (١٠٥ × k)
    /// وفيها صورته أو صورة حسابه المربوط (`WomenTreePhoto`)، والحلقة البيضاء فوقها؛ الزوجات ٩٢ كما هن
    private func spouseCell(_ p: FamilyMember, name: String, female: Bool) -> some View {
        let k = layout.m.k
        let outsideFrame = nodeFrame(p) == .outside
        let side = female ? layout.m.wifeSquare : layout.m.spouse.husbandSquare(outside: outsideFrame)
        let deceased = p.isDeceased == true
        let tint: Color = female ? (deceased ? DS.Color.femaleDeceased : rose) : husbandRingColor(p)
        let shape = TreeNodeShape(leaf: female, sharp: 5 * k)
        let photo = WomenTreePhoto.url(isFemale: female, own: p.avatarUrl, linked: linkedAvatars[p.id])
            .flatMap { URL(string: $0) }
        // زوج البنت من خارج العائلة بلا صورة = شكل بقية رجال العائلة بلا صورة (قرار المالك ٢٠٢٦-١٢-٠١ «نفس بقية اعضاء
        // العائلة الذكور الا اذا في طلب اضافة صورة»): أرضية فاتحة بلونه ومجسّم الشخص كعقدة الذكر في `nodeView`،
        // بالمقاس الكبير والحلقة البيضاء والذهبي المتقطّع. الزوج من العائلة (٩٢) يبقى بالحرف كما هو
        let outsideArt = !female && outsideFrame && photo == nil
        // اللون المليء: الزوجة دائماً، والزوج بلا صورة (لون الذكور، والمتوفى رمادي)
        let solid = female || photo == nil
        let fill: Color = female ? tint : (deceased ? DS.Color.textTertiary : DS.Color.maleFill)
        // كبسولة اسمه على مستوى كبسولة اسم العضو (أعلاها = الدائرة + ٧) — الخلية تبدأ من أعلى شكله (وسطه على وسط شكل العضو)
        let nameGap = layout.m.circle / 2 + 7 * k - side / 2
        let deceasedWord = female ? L10n.t("متوفية", "Deceased") : L10n.t("متوفى", "Deceased")
        return VStack(spacing: max(DS.Spacing.xs * k, nameGap)) {
            shape
                .fill(DS.Color.background)
                .overlay {
                    if outsideArt {
                        // أرضية عقدة الذكر بلا صورة نفسها (`nodeView`): لونه بشفافية خفيفة، والمتوفى رمادي باهت
                        shape.fill(deceased ? DS.Color.textTertiary.opacity(DS.Opacity.disabled) : tint)
                            .opacity(DS.Opacity.tintFillStrong)
                    } else {
                        shape.fill(solid ? fill : tint.opacity(DS.Opacity.tintFill))
                    }
                }
                .overlay {
                    if let u = photo {
                        CachedAsyncImage(url: u) { img in img.resizable().scaledToFill() } placeholder: { Color.clear }
                            .clipShape(shape)
                            .saturation(deceased ? 0 : 1)
                    } else if outsideArt {
                        TreeAvatarArt(tint: tint, size: side - 6 * k)
                            .equatable()
                    } else if female {
                        Text(L10n.t("زوجة", "Wife"))
                            .dsTreeFont(.headline, k)
                            .minimumScaleFactor(0.7)
                            .lineLimit(1)
                            .foregroundColor(DS.Color.textOnPrimary)
                    } else {
                        Text(name.isEmpty ? L10n.t("زوج", "H") : String(name.prefix(1)))
                            .dsTreeFont(.title3Tree, k)
                            .foregroundColor(DS.Color.textOnPrimary)
                    }
                }
                .frame(width: side, height: side)
                .overlay(shape.strokeBorder(solid || outsideFrame ? DS.Color.textOnPrimary : tint, lineWidth: 2 * k))
                // من خارج العائلة: إطار ذهبي متقطّع حول الشكل بنفس بعد إطار العقدة — شارة الإخفاء فوقه
                .overlay {
                    if outsideFrame {
                        let inner = WomenSpouseGeometry.frameDashInner * k
                        TreeNodeShape(leaf: female, sharp: 5 * k + inner)
                            .strokeBorder(DS.Color.accentLight,
                                          style: StrokeStyle(lineWidth: WomenSpouseGeometry.frameDashLine * k,
                                                             dash: WomenSpouseGeometry.frameDash.map { $0 * k }))
                            .padding(-inner)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if p.isHiddenFromTree {
                        Circle().fill(DS.Color.background)
                            .frame(width: 18 * k, height: 18 * k)
                            .overlay(
                                Image(systemName: "eye.slash.fill")
                                    .dsTreeGlyph(DS.Glyph.microCompact, k)
                                    .foregroundColor(DS.Color.slate)
                            )
                            .offset(x: 3 * k, y: -3 * k)
                    }
                }
                .opacity(p.isHiddenFromTree ? DS.Opacity.disabled : 1)
            // اسمه بكبسولة اسم العضو نفسها: نفس الخط والإطار، و«متوفى/متوفية» شريطاً متصلاً تحته
            VStack(spacing: 0) {
                Text(name)
                    .dsTreeFont(.title3Tree, k)
                    .foregroundColor(DS.Color.textPrimary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(TreeNodeText.minScale)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 10 * k)
                    .padding(.vertical, 4 * k)
                    .frame(width: layout.m.husbandCellW - 4 * k)
                    .frame(minHeight: layout.m.pillH)
                    .background(DS.Color.surface)
                if deceased {
                    Text(deceasedWord)
                        .dsTreeFont(.treeYears, k)
                        .foregroundColor(DS.Color.textOnPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .frame(width: layout.m.husbandCellW - 4 * k, height: layout.m.lifeH)
                        .background(DS.Color.deceasedStrip)
                }
            }
            // الكبسولة تطول بسطرَي الاسم: الخلية فوق شكل العقدة (طبقة لا تكبّرها) فيصلها اقتراح ارتفاع صغير، وكان
            // `frame(minHeight:)` يقصّ السطر الثاني على ارتفاع الكبسولة («علي المحمدعلي»، مراجعة المنتقد ٢٠٢٦-١٢-٠١)
            .fixedSize(horizontal: false, vertical: true)
            .clipShape(RoundedRectangle(cornerRadius: layout.m.pillH / 2, style: .continuous))
            .modifier(DSClaySkin(radius: layout.m.pillH / 2, compact: true, section: .tree))
            .overlay(RoundedRectangle(cornerRadius: layout.m.pillH / 2, style: .continuous)
                .stroke((female ? tint : DS.Color.male).opacity(DS.Opacity.tintStroke), lineWidth: DS.Border.width * k))
            .opacity(p.isHiddenFromTree ? DS.Opacity.disabled : 1)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            guard TreeTapGuard.allowsTap else { return }
            onSelect?(p)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(deceased ? "\(p.fullName)، " + deceasedWord : p.fullName)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(L10n.t("يفتح التفاصيل", "Open details"))
    }

    /// اسم الزوجة (والزوج من خارج العائلة) المختصر: الاسم الأول والأخير فقط (طلب المالك).
    /// نفضّل الاسم الكامل متى ما كان فيه أكثر من كلمة — بعض السجلات تخزّن
    /// كلمة وحدة فقط في حقل الاسم الأول والباقي في الاسم الكامل.
    /// الأول والأخير وحدات (PersonName): «فاطمة الزهراء … المحمدعلي» ← «فاطمة الزهراء المحمدعلي».
    private func wifeShortName(_ w: FamilyMember) -> String {
        let full = w.fullName.trimmingCharacters(in: .whitespacesAndNewlines)
        let first = w.firstName.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = full.split(separator: " ").count >= 2
            ? w.nameUnitsWithFamily
            : PersonName.units(first.isEmpty ? full : first)
        guard let f = parts.first else { return "" }
        guard parts.count > 1, let l = parts.last else { return f }
        return "\(f) \(l)"
    }

    /// تأخير الدخول لكل ابن حسب ترتيبه بين إخوته (حد أقصى 0.35 ث).
    private func staggerDelay(_ m: FamilyMember) -> Double {
        guard let pid = lastExpandedId, m.fatherId == pid,
              let sibs = cChildrenOf[pid],
              let idx = sibs.firstIndex(where: { $0.id == m.id }) else { return 0 }
        // أول ٨ بفاصل قصير، والباقي معاً مع الثامن (`DSMotion.treeNodeCap`)
        return DSMotion.treeNodeDelay(idx, base: 0)
    }

    /// سنوات المتوفّى «ميلاد - وفاة» مع لاحقة «م» — يطابق شجرة العائلة. المجهولة لا تُكتب «0000» (كان «0000م - 1940م»):
    /// «توفي 1940م» / «مواليد 1920م» (توحيد ٢٠٢٦-١١-٣٠، `TreeLifeSpanText`)
    private func lifeSpanNeat(_ m: FamilyMember) -> String? {
        guard m.isDeceased == true else { return nil }
        // الميلاد يميناً والوفاة يساراً و«م» بعد كل سنة «1920م - 2000م» (قرار المالك ٢٠٢٦-١١-٢٨)؛ كلاهما مفقود → «متوفى»
        return TreeLifeSpanText.span(birthYear: year(m.birthDate), deathYear: year(m.deathDate), female: m.isFemale)
    }
    private func year(_ s: String?) -> String? {
        guard let s, let r = s.range(of: "\\d{4}", options: .regularExpression) else { return nil }
        return String(s[r])
    }

    /// ضغط الصورة: توسيع/طي الأبناء والزوج — وبلا أبناء ولا زوج يُرسم جنبها تفتح التفاصيل (طلب المالك؛ القرار في
    /// `WomenNodeTap`، مفحوص: W4). الاسم يفتح التفاصيل دائماً. نفسه للقارئ الصوتي
    private func tapNode(_ m: FamilyMember, hasKids: Bool) {
        switch WomenNodeTap.resolve(hasKids: hasKids, hasShownHusband: cOutsideHusband[m.id] != nil) {
        case .details:
            onSelect?(m)
            return
        case .toggle:
            break
        }
        // بلا أبناء: الضغط يُظهر زوجها جنبها أو يُخفيه فقط (قرار المالك ٢٠٢٦-١٢-٠١) — لا نزول لأبناء ولا ذوبان خطوط
        guard hasKids else {
            if reduceMotion { toggle(m.id) } else { withAnimation(DS.Anim.snappy) { toggle(m.id) } }
            return
        }
        if collapsed.contains(m.id) {
            pendingExpandScroll = m.id    // توسّع → انزل للأبناء
            lastExpandedId = m.id         // أبناؤه يدخلون بتدرّج
            if !reduceMotion {
                // خطوطه تذوب في طبقتها ثم يبقى مرسوماً كغيره
                let id = m.id
                lineFadeId = id; lineFade = 0
                DispatchQueue.main.async { withAnimation(DSMotion.treeLineFade) { lineFade = 1 } }
                // بعد الذوبان بقليل تعود خطوطه للطبقة الواحدة
                DispatchQueue.main.asyncAfter(deadline: .now() + DSMotion.treeLineFadeClear) {
                    if lineFadeId == id { lineFadeId = nil }
                }
            }
        } else {
            lastExpandedId = nil
            pendingCollapseScroll = treeParentId(m.id) ?? m.id   // طي → اطلع لأب العقدة
        }
        // «تقليل الحركة»: الفتح والطيّ مباشرة (مراجعة ٢٠٢٦-١١-٢٧ #8)
        if reduceMotion { toggle(m.id) } else { withAnimation(DS.Anim.snappy) { toggle(m.id) } }
    }

    private func toggle(_ id: UUID) {
        if collapsed.contains(id) { collapsed.remove(id) } else { collapsed.insert(id) }
    }

    private func initIfNeeded() {
        guard let root = activeRoot, initedRoot != root else { return }
        var next = Set<UUID>()
        let cOf = childrenOf
        // البنت التي يُرسم زوجها جنبها مطويّة أيضاً ولو بلا أبناء — زوجها مخفي حتى تُفتح (قرار المالك ٢٠٢٦-١٢-٠١)
        // (الكاش `cOutsideHusband` لم يُبنَ بعد في أول ظهور — من المصدر نفسه)
        let withHusband = Set(shownHusbandOf.keys)
        func walk(_ id: UUID, _ d: Int) {
            let kids = cOf[id] ?? []
            if !kids.isEmpty && d >= 0 { if d >= 0 { } }
            // اطوِ كل ما بعد الجيل الأول (الجذر وأبناؤه ظاهرون)
            if (!kids.isEmpty || withHusband.contains(id)) && d >= 1 { next.insert(id) }
            for k in kids { walk(k.id, d + 1) }
        }
        walk(root, 0)
        collapsed = next
        initedRoot = root
    }

    private func fit(in size: CGSize, layout L: Layout) {
        guard L.size.width > 0, size.width > 0 else { return }
        // حالة «البداية» = شجرة العائلة: الجذر وأبناؤه بالتكبير الافتراضي الواحد (طلب المالك ٢٠٢٦-١١-١١)
        if let r = activeRoot, L.positions[r] != nil {
            fitGroup(r, in: L, size: size, home: true)
            return
        }
        looseClamp = false
        let landscape = size.width > size.height
        let s = TreeGroupFit.defaultScale / L.m.k
        scale = s; baseScale = s
        // عمودي: 72 = ارتفاع البار العائم — الجذر يبدأ تحته لا خلفه
        // الجذر بنفس موضعه في شجرة العائلة (`centeredOffset`): مركزه على ٣٧٪ من الارتفاع (٣٠٪ أفقياً) — كان أعلاه ثابتاً على ٧٢
        var rootCY = L.m.pad + L.m.nodeH / 2
        if let r = activeRoot, let p = L.positions[r] { rootCY = p.y + (L.heights[r] ?? L.m.nodeH) / 2 }
        // مساحة شجرة النساء تبدأ تحت شريط أدواتها (≈٧٩)، وشجرة العائلة شريطها عائم فوق مساحتها — نحسب الموضع
        // نفسه على الشاشة: ٠٫٣٧ من (الارتفاع + الشريط) ناقص الشريط
        let toolbarRoom: CGFloat = landscape ? 0 : 79
        let anchor: CGFloat = landscape ? 0.30 : 0.37
        offset = CGSize(width: (size.width - L.size.width * s) / 2,
                        height: (size.height + toolbarRoom) * anchor - toolbarRoom - rootCY * s)
        baseOffset = offset
    }

    /// زر البداية: يرجع لحالة الجذر ويعيد الملاءمة بحركة واضحة.
    private func goHome() {
        userInteracted = false
        initedRoot = nil
        initIfNeeded()
        let L = rebuild()
        withAnimation(reduceMotion ? nil : DSMotion.camera) {
            fit(in: viewport, layout: L)
        }
    }

    private var dragGesture: some Gesture {
        DragGesture()
            .onChanged { v in
                userInteracted = true
                TreeTapGuard.moved()
                // حدود يمين/يسار (وأعلى/أسفل) أثناء السحب — لا تخرج الشجرة عن الشاشة.
                offset = clampOffset(CGSize(width: baseOffset.width + v.translation.width,
                                            height: baseOffset.height + v.translation.height))
            }
            .onEnded { v in
                TreeTapGuard.moved()
                // زخم مثل ScrollView: أكمل الحركة حسب السرعة المتوقّعة ثم استقر داخل الحدود.
                let projected = CGSize(
                    width: baseOffset.width + v.predictedEndTranslation.width,
                    height: baseOffset.height + v.predictedEndTranslation.height
                )
                let target = clampOffset(projected)
                withAnimation(.easeOut(duration: 0.4)) { offset = target }
                baseOffset = target
            }
    }

    /// يُبقي الشجرة داخل حدود معقولة، مع السماح بالتحريك يمين/يسار حتى لو كانت أضيق من الشاشة.
    private func clampOffset(_ o: CGSize) -> CGSize {
        guard viewport.width > 0, viewport.height > 0 else { return o }
        let overscroll: CGFloat = 90
        let contentW = layout.size.width * scale
        let contentH = layout.size.height * scale
        if looseClamp {
            return TreeGroupFit.looseClamp(o, content: CGSize(width: contentW, height: contentH), viewport: viewport)
        }

        func clampAxis(_ value: CGFloat, content: CGFloat, view: CGFloat, topHi: CGFloat) -> CGFloat {
            if content <= view {
                // أضيق/أقصر من الشاشة: يتحرّك ضمن الفراغ + هامش (مو مقفول بالنص).
                let slack = view - content
                return min(max(value, -overscroll), slack + overscroll)
            }
            let lo = view - content - overscroll                 // الحافة السفلية مدفوعة للنهاية
            return min(max(value, lo), topHi)
        }
        return CGSize(
            width: clampAxis(o.width, content: contentW, view: viewport.width, topHi: overscroll),
            // عموديًا: يسمح بسحب أعلى الشجرة (الجذر) حتى نص الشاشة — ليظهر كامل الاسم+الصورة.
            height: clampAxis(o.height, content: contentH, view: viewport.height, topHi: viewport.height * 0.5)
        )
    }

}

/// قرصة التكبير مع تثبيت نقطة القرصة تحت الأصابع (iOS 17+)، وإلا تكبير عادي.
private struct PinchZoomModifier: ViewModifier {
    @Binding var scale: CGFloat
    @Binding var baseScale: CGFloat
    @Binding var offset: CGSize
    @Binding var baseOffset: CGSize
    @Binding var userInteracted: Bool
    let clamp: (CGSize) -> CGSize
    /// معامل «حجم النص»: حدود القرص على الشاشة كما كانت (الزوم بوحدات العقدة ÷ المعامل)
    var k: CGFloat = 1

    func body(content: Content) -> some View {
        let lo = TreeGroupFit.minScale / k, hi = 1.8 / k
        if #available(iOS 17.0, *) {
            content.simultaneousGesture(
                MagnifyGesture()
                    .onChanged { v in
                        userInteracted = true
                        TreeTapGuard.pinch(true)
                        let ns = min(hi, max(lo, baseScale * v.magnification))
                        // نقطة القرصة داخل الـ canvas — نُثبّتها تحت الأصابع أثناء التكبير.
                        let f = v.startLocation
                        let r = scale > 0 ? ns / scale : 1
                        offset = CGSize(width: f.x - (f.x - offset.width) * r,
                                        height: f.y - (f.y - offset.height) * r)
                        scale = ns
                    }
                    .onEnded { _ in
                        TreeTapGuard.pinch(false)
                        baseScale = scale
                        let t = clamp(offset)
                        withAnimation(.easeOut(duration: 0.25)) { offset = t }
                        baseOffset = t
                    }
            )
        } else {
            content.simultaneousGesture(
                MagnificationGesture()
                    .onChanged { v in userInteracted = true; TreeTapGuard.pinch(true); scale = min(hi, max(lo, baseScale * v)) }
                    .onEnded { _ in
                        TreeTapGuard.pinch(false)
                        baseScale = scale
                        let t = clamp(offset)
                        withAnimation(.easeOut(duration: 0.25)) { offset = t }
                        baseOffset = t
                    }
            )
        }
    }
}

/// شكل نصف-كبسولة (أعلى مستقيم، أسفل مقوّس) لشارة العدّاد.
private struct SemiCapsule: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let r = rect.height
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        p.addArc(center: CGPoint(x: rect.maxX - r, y: rect.maxY - r), radius: r, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        p.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        p.addArc(center: CGPoint(x: rect.minX + r, y: rect.maxY - r), radius: r, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        p.closeSubpath()
        return p
    }
}

/// شكل عقدة شجرة النساء: الرجل دائرة، والمرأة «ورقة» (اختيار المالك ٢٠٢٦-١٠-٢٧) — أعلى الطرف وأسفل البداية
/// مدوّرتان بنصف الضلع، والزاويتان الأخريان شبه حادّتين (`sharp`)
struct TreeNodeShape: InsettableShape {
    var leaf: Bool
    var sharp: CGFloat = 0
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: inset, dy: inset)
        guard leaf else { return Path(ellipseIn: r) }
        let big = min(r.width, r.height) / 2
        let s = min(max(sharp - inset, 0), big)
        var p = Path()
        p.move(to: CGPoint(x: r.minX + s, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - big, y: r.minY))
        p.addArc(center: CGPoint(x: r.maxX - big, y: r.minY + big), radius: big,
                 startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - s))
        p.addArc(center: CGPoint(x: r.maxX - s, y: r.maxY - s), radius: s,
                 startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        p.addLine(to: CGPoint(x: r.minX + big, y: r.maxY))
        p.addArc(center: CGPoint(x: r.minX + big, y: r.maxY - big), radius: big,
                 startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + s))
        p.addArc(center: CGPoint(x: r.minX + s, y: r.minY + s), radius: s,
                 startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        p.closeSubpath()
        return p
    }

    func inset(by amount: CGFloat) -> TreeNodeShape {
        var c = self
        c.inset += amount
        return c
    }
}
