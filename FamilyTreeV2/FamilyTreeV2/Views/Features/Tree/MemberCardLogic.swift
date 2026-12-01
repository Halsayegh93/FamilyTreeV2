import Foundation

// MARK: - بطاقة العضو القديمة بشكل «AB» (اختيار المالك ٢٠٢٦-١١-٢٧ «بين ا و ب») — قواعد المحتوى العشرة
//
// منطق خالص بلا SwiftUI، تقرؤه `MemberDetailsView` (شجرة العائلة) و`WomanDetailSheet` (شجرة النساء) والشكل في
// `MemberCardAB.swift`. البنية كما هي (المربّع بالمنتصف، ترتيب الأقسام، الأزرار) — هذا الملف يقول ماذا يظهر فقط:
//  ١) خانات «طلب تعديل»: لا «تعديل رقم» على بطاقة غيرك، ولا «إضافة صورة» لأنثى.
//  ٢) لا سطر تحت الخانة إلا «طلبك قيد المراجعة» (المالك ٢٠٢٦-١١-٣٠ «لا تحط توضيح»).
//  ٣) الإخفاء بكلامه في الشجرتين (توحيد ٢٠٢٦-١١-٣٠): «إخفاء من الشجرة» و«يُخفى/تُخفى وتبقى في السجل»، ومن له أسرة مرتبطة
//     معطّلة «له/لها أسرة مرتبطة»؛ بنته/زوجته/ابنه عبر «عائلتي» «حذف من عائلتي».
//  ٤) بنت عمرها المسجّل أقل من 13: بلا «الزوج» و«أبناء» (بلا تاريخ ميلاد يبقيان).
//  ٥) طلبك من نفس النوع قيد المراجعة: الخانة «طلبك قيد المراجعة» وتفتحه بدل طلب جديد.
//  ٦) رسالة الإرسال بلا وعد «قريباً».
//  ٧) «طلبك عنه»: العضو والمشرف يرون طلباتهم هم فقط؛ القائمة كاملة لمن يقرّر طلبات الشجرة.
//  ٨) رقم المرأة: العضو لا يرى صفّاً ولا كلمة «مخفي»؛ الإدارة الأربعة وهي نفسها يرونه وتحته «مخفي عن الأعضاء».
//  ٩) العمر بعربي صحيح: «5 سنوات».
// الفحص: tests/admin-redesign/L1/main.swift (الأمر في رأسه).

nonisolated enum MemberCardLogic {

    // MARK: العمر (البند ٩)

    static func year(_ s: String?) -> Int? {
        guard let s, let r = s.range(of: "\\d{4}", options: .regularExpression) else { return nil }
        return Int(s[r])
    }

    /// الحيّ حتى هذه السنة، والمتوفى حتى سنة وفاته (بلا سنة وفاة = لا عمر) — نفس حبّة العمر القديمة
    static func age(birth: String?, death: String?, deceased: Bool, nowYear: Int) -> Int? {
        guard let by = year(birth) else { return nil }
        guard let end = deceased ? year(death) : nowYear, end >= by, end - by < 130 else { return nil }
        return end - by
    }

    /// «سنة واحدة» · «سنتان» · «5 سنوات» (3–10) · «11 سنة» — الأرقام لاتينية كبقية التطبيق
    static func yearsText(_ n: Int) -> String {
        guard L10n.isArabic else { return n == 1 ? "1 yr" : "\(n) yrs" }
        switch n {
        case 0: return "أقل من سنة"
        case 1: return "سنة واحدة"
        case 2: return "سنتان"
        case 3...10: return "\(n) سنوات"
        default: return "\(n) سنة"
        }
    }

    /// بنت عمرها المسجّل أقل من 13 (البند ٤) — بلا تاريخ ميلاد = لا
    static func isYoungGirl(isFemale: Bool, age: Int?) -> Bool {
        guard isFemale, let age else { return false }
        return age < 13
    }

    // MARK: السطر الصادق (البندان ٢ و٣)

    enum Honesty: Equatable {
        /// يُطبَّق وحده عند القبول
        case afterApproval
        /// تنفّذه الإدارة بيدها ثم تقبله
        case adminDoes
        /// الإخفاء في الشجرتين (شجرة النساء أيضاً منذ 20261130230000): يُخفى ويبقى في السجل
        case hidesKeepsRecord

        var text: String {
            switch self {
            case .afterApproval: return L10n.t("يُطبَّق عند الموافقة", "Applied once approved")
            case .adminDoes: return L10n.t("تنفّذه الإدارة بيدها", "The admins do it by hand")
            case .hidesKeepsRecord: return L10n.t("يُخفى ويبقى في السجل", "Hidden, kept in the record")
            }
        }

        /// الإخفاء بلون التحذير على الخانة
        var isWarning: Bool { self == .hidesKeepsRecord }
    }

    // MARK: خانات «طلب تعديل» في شجرة العائلة (البنود ١ و٢ و٣)

    /// إجراءات `tree_edit` نفسها (`TreeEditAction.rawValue`) بالترتيب الواحد للشجرتين (توحيد ٢٠٢٦-١١-٣٠):
    /// الأقارب (أخضر) ← البيانات (كحلي: اسم · ميلاد · صورة) ← الوفاة (رمادي) ← الإخفاء (أحمر) آخراً بعرض المربّع
    static func familyKinds(isFemale: Bool, isDeceased: Bool) -> [String] {
        var kinds = ["add", "edit_name", "edit_birth"]
        if !isFemale { kinds.append("add_photo") }
        kinds.append(isDeceased ? "add_death_date" : "deceased")
        kinds.append("delete")
        // لا «edit_phone» أبداً هنا: الخانات على بطاقة غيرك، ورقمك أنت من «حسابي ← تغيير الرقم»
        return kinds
    }

    /// كل طلبات شجرة العائلة تُطبَّق عند القبول (`decide_admin_request`)، والحذف إخفاء
    static func familyHonesty(_ kind: String) -> Honesty {
        kind == "delete" ? .hidesKeepsRecord : .afterApproval
    }

    // MARK: خانات «طلب تعديل» في شجرة النساء (البنود ٢ و٣ و٤)

    /// معرّفات خانات `WomanDetailSheet.requestActions` بالترتيب الواحد للشجرتين (توحيد ٢٠٢٦-١١-٣٠): الأقارب ← البيانات
    /// (اسم · ميلاد · صورة زوج البنت من خارج العائلة `hasPhoto`) ← الوفاة («تاريخ وفاة» للمتوفّاة، «تسجيل وفاة» للحيّة) ←
    /// «طلب آخر» ← الإخفاء آخراً. «ابن أو بنت» و«الزوج» لا يظهران لبنت أقل من 13
    static func womenRequestIds(isFemale: Bool, hasHusband: Bool, hasMother: Bool, isFatherNode: Bool,
                                isDeceased: Bool, age: Int?, hasPhoto: Bool = false) -> [String] {
        let young = isYoungGirl(isFemale: isFemale, age: age)
        var ids: [String] = []
        if !young { ids.append("child") }
        if !isFemale { ids.append("wife") } else if !hasHusband && !young { ids.append("husband") }
        if !hasMother { ids.append("addMother") }
        if isFatherNode { ids.append("sister") }
        ids += ["req.editName", "req.editBirth"]
        if hasPhoto { ids.append("req.addPhoto") }
        ids.append(isDeceased ? "req.deathDate" : "req.deceased")
        ids += ["req.other", "req.delete"]
        return ids
    }

    /// أين تُطبَّق صورة زوج البنت من خارج العائلة: ملف حسابه، أو عقدته في شجرة النساء حين لا حساب له
    struct PhotoTarget: Equatable {
        let id: UUID
        /// true = عقدة في `women_members` بلا ملف (`tree_edit add_photo` بـ member_id = مقدّم الطلب، 20261127260000)
        let womenNode: Bool
    }

    /// «إضافة صورة» لزوج البنت من خارج العائلة (بند ١٥، المالك ٢٠٢٦-١١-٢٧ «خله عن طريق زوجته أو ابنه المضاف مع طلب أو
    /// هو بنفسه» — بلا زرّ للإدارة): للذكر من خارج العائلة، لزوجته أو ابنه وحدهما. له حساب → الصورة على ملفه
    /// (`profiles.avatar_url`، وهو نفسه يضيفها من «حسابي»)؛ بلا حساب → على عقدته في شجرة النساء (موافقة المالك
    /// ٢٠٢٦-١١-٢٧، `women_members.avatar_url`). النساء بلا صور.
    static func outsideHusbandPhotoTarget(nodeId: UUID, nodeIsMale: Bool, nodeIsOutside: Bool, linkedProfile: UUID?,
                                          viewer: UUID?, viewerIsWife: Bool, viewerIsSon: Bool) -> PhotoTarget? {
        guard nodeIsMale, nodeIsOutside, let viewer, viewer != linkedProfile, viewer != nodeId,
              viewerIsWife || viewerIsSon else { return nil }
        if let linkedProfile { return PhotoTarget(id: linkedProfile, womenNode: false) }
        return PhotoTarget(id: nodeId, womenNode: true)
    }

    /// ما يُنفَّذ وحده عند القبول (`private.apply_women_request`) وما تنفّذه الإدارة بيدها:
    /// الابنة والأخت تلقائياً (ابن امرأة بلا زوج مسجّل يدوي)، الأم من زوجات الأب تلقائياً وأم جديدة يدوي،
    /// الزوج والزوجة و«طلب آخر» يدوي (البنود «لاحقاً» في المقترح)
    static func womenHonesty(_ id: String, isFemale: Bool, hasHusband: Bool, hasFatherWives: Bool) -> Honesty {
        switch id {
        case "child": return isFemale && !hasHusband ? .adminDoes : .afterApproval
        case "sister", "req.editName", "req.editBirth", "req.deceased", "req.deathDate", "req.addPhoto": return .afterApproval
        case "addMother": return hasFatherWives ? .afterApproval : .adminDoes
        case "req.delete": return .hidesKeepsRecord
        default: return .adminDoes
        }
    }

    /// السطر الذهبي تحت شبكة شجرة النساء — لبنت أقل من 13 فقط
    static func womenGridNote(isFemale: Bool, age: Int?) -> String? {
        guard isYoungGirl(isFemale: isFemale, age: age), let age else { return nil }
        return L10n.t("«إضافة أبناء» و«إضافة زوج» لا يظهران: عمرها المسجّل \(yearsText(age))، أقل من 13.",
                      "«Children» and «Husband» are hidden: her recorded age is \(yearsText(age)), under 13.")
    }

    // MARK: «طلب تعديل» الموحّد في الشجرتين (المالك ٢٠٢٦-١١-٣٠ «ابيك توحد و تم طبق المقترح»)

    /// اسم الخانة — شجرة العائلة بإجراء `tree_edit` وشجرة النساء بمعرّف خانتها
    static func requestTitle(_ id: String) -> String {
        switch id {
        case "add": return L10n.t("ابن", "Son")
        // «إضافة أبناء/زوج/زوجة/أم/أخت» — نمط واحد (المالك ٢٠٢٦-١١-٣٠ «خلهم اوضح» و٢٠٢٦-١٢-٠١ «طبق الملاحظات»)
        case "child": return L10n.t("إضافة أبناء", "Add children")
        case "wife": return L10n.t("إضافة زوجة", "Add a wife")
        case "husband": return L10n.t("إضافة زوج", "Add a husband")
        case "addMother": return L10n.t("إضافة أم", "Add a mother")
        case "sister": return L10n.t("إضافة أخت", "Add a sister")
        case "edit_name", "req.editName": return L10n.t("تعديل اسم", "Edit name")
        case "edit_phone": return L10n.t("تعديل رقم", "Edit phone")
        case "edit_birth", "req.editBirth": return L10n.t("تعديل ميلاد", "Edit birth")
        case "add_photo", "req.addPhoto": return L10n.t("إضافة صورة", "Add photo")
        case "deceased", "req.deceased": return L10n.t("تسجيل وفاة", "Record death")
        case "add_death_date", "req.deathDate": return L10n.t("تاريخ وفاة", "Death date")
        case "other", "req.other": return L10n.t("طلب آخر", "Other request")
        case "delete", "req.delete": return L10n.t("إخفاء من الشجرة", "Hide from tree")
        default: return id
        }
    }

    /// السطر التوضيحي الفرعي بالاسم الأول، على خانات الأقارب و«طلب آخر» فقط (المالك ٢٠٢٦-١٢-٠١ «طبق الملاحظات»):
    /// الأقارب «لـ«نوير»» (أم منو؟)، و«طلب آخر» «عن «نوير»»؛ خانات البيانات والوفاة بلا سطر (الاسم في رأس المربّع)؛
    /// بلا اسم → nil
    static func tileSubtitle(_ id: String, name: String) -> String? {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { return nil }
        switch id {
        case "add", "child", "wife", "husband", "addMother", "sister": return L10n.t("لـ«\(n)»", "for «\(n)»")
        case "other", "req.other": return L10n.t("عن «\(n)»", "about «\(n)»")
        default: return nil
        }
    }

    /// لون الخانة بمجموعتها: الأقارب أخضر، البيانات كحلي، الوفاة رمادي، «طلب آخر» بترولي، الإخفاء أحمر
    enum TileTone: Equatable { case add, edit, record, other, delete }

    static func requestTone(_ id: String) -> TileTone {
        switch id {
        case "edit_name", "edit_phone", "edit_birth", "add_photo",
             "req.editName", "req.editBirth", "req.addPhoto": return .edit
        case "deceased", "add_death_date", "req.deceased", "req.deathDate": return .record
        case "other", "req.other": return .other
        case "delete", "req.delete": return .delete
        default: return .add
        }
    }

    /// الإخفاء آخر المربّع (إجراء `delete` أو خانة `req.delete`) — يُرسم شريطاً بعرض المربّع لا خانة في الشبكة
    static func isHideTile(_ id: String) -> Bool { id == "delete" || id == "req.delete" }

    /// الخانات في الشبكة (ثلاث في الصف) والإخفاء وحده بعدها
    static func splitHide(_ ids: [String]) -> (grid: [String], hide: String?) {
        (ids.filter { !isHideTile($0) }, ids.first(where: isHideTile))
    }

    /// شريط الإخفاء: كلامه، ومعطّل لمن له أسرة مرتبطة (قاعدة السيرفر `family_links_protected`)، وبنته/زوجته/ابنه
    /// عبر «عائلتي» (`remove_self_*` حذف فعلي لما أضافه) «حذف من عائلتي» كما كان سلوكه
    struct HideTile: Equatable {
        let title: String
        let note: String
        let enabled: Bool
    }

    static func hideTile(isFemale: Bool, hasLinkedFamily: Bool, viaMyFamily: Bool) -> HideTile {
        if viaMyFamily {
            return HideTile(title: L10n.t("حذف من عائلتي", "Remove from my family"),
                            note: isFemale ? L10n.t("تحذفها من «عائلتي»", "Removes her from «My family»")
                                           : L10n.t("تحذفه من «عائلتي»", "Removes him from «My family»"),
                            enabled: true)
        }
        let title = requestTitle("delete")
        if hasLinkedFamily {
            return HideTile(title: title,
                            note: isFemale ? L10n.t("لها أسرة مرتبطة", "She has a linked family")
                                           : L10n.t("له أسرة مرتبطة", "He has a linked family"),
                            enabled: false)
        }
        return HideTile(title: title,
                        note: isFemale ? L10n.t("تُخفى وتبقى في السجل", "Hidden, kept in the record")
                                       : L10n.t("يُخفى ويبقى في السجل", "Hidden, kept in the record"),
                        enabled: true)
    }

    /// رابط سجلّ بآخر: أبوه (`father_id`/`parent_id`) وأمه وزوجه — من الشجرتين
    struct FamilyLink: Equatable {
        let id: UUID
        let father: UUID?
        let mother: UUID?
        let husband: UUID?
    }

    /// له أسرة مرتبطة = أي سجلّ آخر أبوه أو أمه أو زوجه هو — نفس حارسَي السيرفر
    /// (`20261130140000_hide_request_family_guard` و`20261130230000_women_delete_request_hides`)
    static func hasLinkedFamily<S: Sequence>(_ id: UUID, in links: S) -> Bool where S.Element == FamilyLink {
        links.contains { $0.id != id && ($0.father == id || $0.mother == id || $0.husband == id) }
    }

    /// صفوف الشبكة: ثلاث في الصف (اثنتان من أحجام إمكانية الوصول)، والصف الأخير الناقص في الوسط
    static func tileRows(count: Int, columns: Int) -> [Int] {
        guard count > 0, columns > 0 else { return [] }
        var rows = Array(repeating: columns, count: count / columns)
        if count % columns > 0 { rows.append(count % columns) }
        return rows
    }

    /// ما يُرسل في `women` لطلب تعديل من شجرة النساء (`private.apply_women_request`) — nil = يدوي («طلب آخر»)
    /// أو ناقص (اسم/تاريخ مطلوب). «تاريخ وفاة» للمتوفّاة = نوع `deceased` نفسه بالتاريخ (السيرفر يُبقي الوفاة ويكتب
    /// `death_date`، ولا إعلان جديد)، وتاريخه مطلوب
    struct WomenEditData: Equatable {
        let kind: String
        var name: String? = nil
        var birth: String? = nil
        var death: String? = nil
    }

    static func womenEditData(_ request: String, name: String?, date: String?) -> WomenEditData? {
        switch request {
        case "editName": return name.map { WomenEditData(kind: "edit_name", name: $0) }
        case "editBirth": return date.map { WomenEditData(kind: "edit_birth", birth: $0) }
        case "deceased": return WomenEditData(kind: "deceased", death: date)
        case "deathDate": return date.map { WomenEditData(kind: "deceased", death: $0) }
        case "delete": return WomenEditData(kind: "delete")
        default: return nil
        }
    }

    // MARK: الطلبات (البندان ٥ و٧)

    struct RequestRef: Equatable {
        let id: UUID
        let memberId: UUID?
        let requesterId: UUID?
        /// عقدة شجرة النساء في الطلب — nil لطلبات شجرة العائلة
        let womenNode: UUID?
        /// الإجراء (`tree_edit.action`) أو نوع شجرة النساء (`women.kind`)
        let kind: String
    }

    /// «طلبك عنه» في شجرة العائلة: طلباتك أنت عنه وحده (طلب شجرة النساء عن بنته يظهر في بطاقتها)
    static func mineInFamily(_ refs: [RequestRef], memberId: UUID, viewer: UUID?) -> [RequestRef] {
        guard let viewer else { return [] }
        return refs.filter {
            $0.requesterId == viewer && $0.memberId == memberId && ($0.womenNode == nil || $0.womenNode == memberId)
        }
    }

    /// «طلبك عنها» في شجرة النساء: طلباتك أنت المعلّقة على عقدتها
    static func mineInWomen(_ refs: [RequestRef], nodeId: UUID, viewer: UUID?) -> [RequestRef] {
        guard let viewer else { return [] }
        return refs.filter { $0.requesterId == viewer && $0.womenNode == nodeId }
    }

    /// نوع الطلب الذي تفتحه خانة شجرة النساء (`women.kind`) — nil = لا يُعرف (يدوي بلا بيانات)
    static func womenPendingKind(_ id: String) -> String? {
        switch id {
        case "child": return "child"
        case "sister": return "sister"
        case "addMother": return "set_mother"
        case "req.editName": return "edit_name"
        case "req.editBirth": return "edit_birth"
        case "req.deceased", "req.deathDate": return "deceased"
        case "req.delete": return "delete"
        default: return nil
        }
    }

    /// طلبك المعلّق من نوع الخانة — الخانة تفتحه بدل نموذج جديد (السيرفر يقبل التكرار)
    static func pending(kind: String?, in mine: [RequestRef]) -> RequestRef? {
        guard let kind else { return nil }
        return mine.first { $0.kind == kind }
    }

    static var pendingTileText: String { L10n.t("طلبك قيد المراجعة · افتحه", "Your request is under review · open") }

    enum RequestsSection: Equatable {
        /// القائمة كاملة (المالك والمدير والمراقب) — كل صفّ يفتح «الوارد»
        case all
        /// «طلبك عنه» — طلباتك أنت فقط مع «تابِعه»
        case mine
        case none
    }

    /// البند ٧: من يقرّر طلبات الشجرة يرى الكل؛ العضو والمشرف طلباتهم فقط
    static func requestsSection(canModerateTree: Bool, allCount: Int, mineCount: Int) -> RequestsSection {
        if canModerateTree { return allCount > 0 ? .all : .none }
        return mineCount > 0 ? .mine : .none
    }

    static func myRequestTitle(female: Bool) -> String {
        female ? L10n.t("طلبك عنها", "Your request about her") : L10n.t("طلبك عنه", "Your request about him")
    }

    static var followHint: String {
        L10n.t("تتابعه أو تسحبه من الإشعارات ← الطلبات المرسلة.",
               "Follow or withdraw it from Notifications → Sent requests.")
    }

    // MARK: رسالة الإرسال (البند ٦)

    static func sentMessage(manual: Bool = false) -> String {
        manual
            ? L10n.t("وصل طلبك للإدارة، وتنفّذه بيدها عند موافقتهم. تتابعه أو تسحبه من الإشعارات ← الطلبات المرسلة.",
                     "Your request reached the admins; they carry it out by hand once approved. Follow or withdraw it from Notifications → Sent requests.")
            : L10n.t("وصل طلبك للإدارة، ويُطبَّق عند موافقتهم. تتابعه أو تسحبه من الإشعارات ← الطلبات المرسلة.",
                     "Your request reached the admins and is applied once they approve. Follow or withdraw it from Notifications → Sent requests.")
    }

    // MARK: الرقم (البند ٨)

    enum PhoneRow: Equatable {
        /// لا صفّ أبداً
        case none
        /// الرقم ظاهر؛ `hiddenCaption` = قفل صغير و«مخفي عن الأعضاء» تحته
        case shown(hiddenCaption: Bool)
        /// كلمة «مخفي» (رجل أخفى رقمه، كما كان)
        case hiddenWord
    }

    /// `viewerIsStaff` = الإدارة الأربعة (`canModerate`: المالك والمدير والمراقب والمشرف)
    static func phoneRow(hasPhone: Bool, isFemale: Bool, isPhoneHidden: Bool, isDeceased: Bool,
                         viewerIsSelf: Bool, viewerIsStaff: Bool) -> PhoneRow {
        if isDeceased { return .none }
        let hidden = isFemale || isPhoneHidden
        let maySee = !hidden || viewerIsSelf || viewerIsStaff
        if hasPhone && maySee {
            return .shown(hiddenCaption: isFemale)
        }
        // المرأة: لا صفّ ولا «مخفي» للعضو؛ الرجل المخفي: «مخفي» كما كان
        return !isFemale && isPhoneHidden && !viewerIsSelf && !viewerIsStaff ? .hiddenWord : .none
    }
}
