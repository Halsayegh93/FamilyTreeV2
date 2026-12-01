import Foundation
import Supabase

/// صفّ من جدول `women_members` كما يعود من Supabase.
private struct WomenRow: Decodable {
    let id: UUID
    let firstName: String?
    let fullName: String?
    let parentId: UUID?
    let motherId: UUID?
    let husbandId: UUID?
    let gender: String?
    let sortOrder: Int?
    let isDeceased: Bool?
    let birthDate: String?
    let deathDate: String?
    let isHiddenFromTree: Bool?
    let photoUrl: String?
    let avatarUrl: String?
    let linkedUserId: UUID?
    let isMarried: Bool?
    /// وقت إضافة السجل — «المضافة حديثاً» تُستبعد من مرشّحات الزوجة (`WifeCandidateRules`)
    let createdAt: String?
    /// ترتيب الزوجة بين زوجات زوجها (`wife_order`) — مستقلّ عن `sort_order` (ترتيبها بين أبناء أبيها).
    /// اختياري: قبل ترحيل السيرفر لا يوجد العمود فيُقرأ nil بلا خطأ (`select()` = كل الأعمدة)
    let wifeOrder: Int?
    /// «زوج من خارج العائلة» (`is_outside_family`، ٢٠٢٦-١١-٠٧) — اختياري: قبل ترحيل السيرفر لا يوجد فيُقرأ nil
    let isOutsideFamily: Bool?
    /// «ما يظهر في الشجرة» عند البنت (`20261109200000`) — اختيارية: قبل الترحيل nil
    let spouseShown: Bool?
    let childrenShown: Bool?
    let hiddenChildren: [UUID]?
    /// من أخفاها ومتى، وهل أخفاها أهلها (`20261112130000_women_hide_by_family`) — اختيارية: قبل الترحيل nil
    let hiddenBy: UUID?
    let hiddenAt: String?
    let hiddenByFamily: Bool?

    enum CodingKeys: String, CodingKey {
        case id
        case firstName = "first_name"
        case fullName = "full_name"
        case parentId = "parent_id"
        case motherId = "mother_id"
        case husbandId = "husband_id"
        case gender
        case sortOrder = "sort_order"
        case isDeceased = "is_deceased"
        case birthDate = "birth_date"
        case deathDate = "death_date"
        case isHiddenFromTree = "is_hidden_from_tree"
        case photoUrl = "photo_url"
        case avatarUrl = "avatar_url"
        case linkedUserId = "linked_user_id"
        case isMarried = "is_married"
        case createdAt = "created_at"
        case wifeOrder = "wife_order"
        case isOutsideFamily = "is_outside_family"
        case spouseShown = "spouse_shown"
        case childrenShown = "children_shown"
        case hiddenChildren = "hidden_children"
        case hiddenBy = "hidden_by"
        case hiddenAt = "hidden_at"
        case hiddenByFamily = "hidden_by_family"
    }
}

/// فشل كتابة برسالة جاهزة للمستخدم (نداء رجع بلا نتيجة، أو رسالة من الـ ViewModel) — يعرضها `failureMessage`
struct WomenWriteFailure: Error {
    let message: String
}

/// طبقة بيانات شجرة النساء — قراءة/إضافة/تعديل/حذف (الكتابة للإدارة عبر RLS).
enum WomenStore {
    /// كاش بالذاكرة — يخلي الانتقال لتبويب التفرّع فورياً (بلا إعادة جلب كل مرة).
    static var cache: [FamilyMember] = []
    /// ربط حساب التطبيق ↔ اسم في شجرة النساء (مرجع إداري + زر موقعي).
    static var womanByLinkedUser: [UUID: UUID] = [:]   // userId → womanId
    static var linkedUserByWoman: [UUID: UUID] = [:]   // womanId → userId
    /// ترتيب الزوجات (`wife_order`) من آخر جلب — womanId → ترتيبها بين زوجات زوجها
    static var wifeOrderByWoman: [UUID: Int] = [:]
    /// «أبناء البنات من خارج العائلة»: أزواج البنات من خارج العائلة (`is_outside_family`) — يُرسمون تحت زوجاتهم
    static var outsideFamilyIds: Set<UUID> = []
    /// المخفيّة: من أخفاها ومتى، وهل أخفاها أهلها (الإظهار منهم وحدهم) — تراها الإدارة فقط
    struct HiddenInfo: Equatable { let by: UUID?; let at: String?; let byFamily: Bool }
    static var hiddenInfo: [UUID: HiddenInfo] = [:]
    /// العمود موجود على السيرفر (الترحيل طُبّق) — قبله تختفي «زوج من خارج العائلة»
    static var outsideFamilySupported = false
    /// «ما يظهر في الشجرة» عند البنت (اختيارها هي، ٢٠٢٦-١١-٠٩): بنات زوجهن ظاهر جنبهن، وبنات عيالهن
    /// (من زوج من خارج العائلة) ظاهرون تحتهن، وعيال بعينهم أخفتهم أمهاتهم. الافتراضي (nil) = مخفي.
    static var spouseShownIds: Set<UUID> = []
    static var childrenShownIds: Set<UUID> = []
    static var hiddenChildIds: Set<UUID> = []
    /// الأعمدة موجودة على السيرفر (الترحيل طُبّق) — قبله يبقى السلوك القديم (مسعود وعياله ظاهرون)
    static var visibilitySupported = false

    /// ترتيب زوجات الرجل الواحد: `wife_order` أولاً (ما رتّبته الإدارة)، ثم `sort_order` كما كان
    /// (القاموس يُمرَّر — المستدعون يقرؤون `wifeOrderByWoman` مرة ثم يرتّبون في سياق غير معزول)
    nonisolated static func wifeOrdered(_ a: FamilyMember, _ b: FamilyMember, orders: [UUID: Int]) -> Bool {
        let oa = orders[a.id] ?? Int.max, ob = orders[b.id] ?? Int.max
        return oa != ob ? oa < ob : a.sortOrder < b.sortOrder
    }

    /// عقدة حساب المرأة في شجرة النساء (`linked_user_id` = معرّف حسابها) — من آخر جلب؛ nil = غير مربوطة بعد
    static func node(forAccount userId: UUID) -> FamilyMember? {
        guard let womanId = womanByLinkedUser[userId] else { return nil }
        return cache.first { $0.id == womanId }
    }

    static func fetch() async throws -> [FamilyMember] {
        // سجلّات «الموقع فقط» لا وجود لها في التطبيق — تُستبعد على السيرفر
        // فلا تُنقل أصلاً، بدل تصفيتها بعد الوصول.
        let rows: [WomenRow] = try await SupabaseConfig.client
            .from("women_members")
            .select()
            .eq("is_web_only", value: false)
            .order("sort_order", ascending: true)
            .execute()
            .value
        var byUser: [UUID: UUID] = [:]
        var byWoman: [UUID: UUID] = [:]
        for r in rows where r.linkedUserId != nil {
            byUser[r.linkedUserId!] = r.id
            byWoman[r.id] = r.linkedUserId!
        }
        womanByLinkedUser = byUser
        linkedUserByWoman = byWoman
        var wifeOrders: [UUID: Int] = [:]
        for r in rows { if let o = r.wifeOrder { wifeOrders[r.id] = o } }
        wifeOrderByWoman = wifeOrders
        outsideFamilyIds = Set(rows.lazy.filter { $0.isOutsideFamily == true }.map(\.id))
        hiddenInfo = Dictionary(uniqueKeysWithValues: rows.lazy.filter { $0.isHiddenFromTree == true }.map {
            ($0.id, HiddenInfo(by: $0.hiddenBy, at: $0.hiddenAt, byFamily: $0.hiddenByFamily == true))
        })
        outsideFamilySupported = rows.contains { $0.isOutsideFamily != nil }
        spouseShownIds = Set(rows.lazy.filter { $0.spouseShown == true }.map(\.id))
        childrenShownIds = Set(rows.lazy.filter { $0.childrenShown == true }.map(\.id))
        hiddenChildIds = Set(rows.lazy.flatMap { $0.hiddenChildren ?? [] })
        visibilitySupported = rows.contains { $0.spouseShown != nil || $0.childrenShown != nil }
        let mapped = rows.map(member(from:))
        cache = mapped
        return mapped
    }

    /// عقدة واحدة بمعرّفها — لمن يفتح مربّع امرأة ليست في القائمة المحمّلة («مخفيون» في «العائلة»). لا تمسّ الكاش. nil = لا
    /// عقدة بهذا المعرّف
    static func fetchNode(id: UUID) async throws -> FamilyMember? {
        let rows: [WomenRow] = try await SupabaseConfig.client
            .from("women_members")
            .select()
            .eq("id", value: id.uuidString)
            .limit(1)
            .execute()
            .value
        return rows.first.map(member(from:))
    }

    private static func member(from r: WomenRow) -> FamilyMember {
        FamilyMember(
            id: r.id,
            firstName: r.firstName ?? "",
            fullName: (r.fullName?.isEmpty == false ? r.fullName! : (r.firstName ?? "")),
            birthDate: r.birthDate,
            deathDate: r.deathDate,
            isDeceased: r.isDeceased,
            role: .member,
            fatherId: r.parentId,                 // parent → father لإعادة استخدام الشجرة
            motherId: r.motherId,
            husbandId: r.husbandId,
            photoURL: r.photoUrl,
            isHiddenFromTree: r.isHiddenFromTree ?? false,
            sortOrder: r.sortOrder ?? 0,
            status: .active,
            avatarUrl: r.avatarUrl,
            isMarried: r.isMarried ?? false,
            gender: (r.gender?.isEmpty == false ? r.gender! : "male"),
            createdAt: r.createdAt
        )
    }

    static func addChild(parentId: UUID, name: String, sortOrder: Int,
                         gender: String = "male", parentFullName: String = "",
                         birthDate: String? = nil, isDeceased: Bool = false,
                         deathDate: String? = nil, isMarried: Bool = false,
                         motherId: UUID? = nil, husbandId: UUID? = nil) async throws {
        // تسلسل الاسم: «الاسم + اسم الأب الكامل» (مثل الشجرة العامة).
        let chained = parentFullName.trimmingCharacters(in: .whitespaces).isEmpty
            ? name : "\(name) \(parentFullName)"
        var payload: [String: AnyEncodable] = [
            "first_name": AnyEncodable(name),
            "full_name": AnyEncodable(chained),
            "parent_id": AnyEncodable(parentId.uuidString),
            "sort_order": AnyEncodable(sortOrder),
            "gender": AnyEncodable(gender),
            "birth_date": AnyEncodable(birthDate),
            "is_deceased": AnyEncodable(isDeceased),
            "death_date": AnyEncodable(isDeceased ? deathDate : Optional<String>.none),
            "is_married": AnyEncodable(gender == "female" && isMarried)
        ]
        // ابن/ابنة امرأة متزوجة من العائلة: الأب زوجها والأم هي (كان الأب = المرأة فيتكرّر الفرع تحتها)
        if let motherId { payload["mother_id"] = AnyEncodable(motherId.uuidString) }
        // «أضفها تحت أبيها» (الإدارة): بنت جديدة لأبيها وزوجةٌ لهذا الرجل في إدراج واحد — لا بنت يتيمة إن فشل ربط ثانٍ
        if let husbandId, gender == "female" {
            payload["husband_id"] = AnyEncodable(husbandId.uuidString)
            payload["is_married"] = AnyEncodable(true)
        }
        try await SupabaseConfig.client.from("women_members").insert(payload).execute()
    }

    /// إضافة ابن/ابنة عبر السيرفر (`add_family_child`): الذكر يُكتب في الشجرة العامة (profiles) وينعكس
    /// لشجرة النساء بنفس المعرّف، والأنثى في شجرة النساء وحدها. كان «إضافة ابن» من شجرة النساء يكتب
    /// الذكر في women_members مباشرة فلا يظهر في شجرة العائلة أبداً (المزامنة باتجاه واحد).
    /// السيرفر: المالك/المدير/المراقب لأي أب، والعضو لعقدته هو فقط. يرجّع معرّف الفرد الجديد.
    @discardableResult
    static func addFamilyChild(parentId: UUID, name: String, gender: String,
                               birthDate: String?, sortOrder: Int,
                               parentFullName: String, isDeceased: Bool = false) async throws -> UUID {
        // مفاتيح فارغة تُرسل null صريحة — وإلا نقص توقيع الدالة على السيرفر.
        // «متوفّى/متوفّاة» من مربّع الأسماء (الدالة تقبلها أصلاً — بلا تاريخ وفاة)
        let params: [String: AnyEncodable] = [
            "p_parent_id": AnyEncodable(parentId.uuidString),
            "p_name": AnyEncodable(name),
            "p_gender": AnyEncodable(gender),
            "p_birth": AnyEncodable(birthDate),
            "p_deceased": AnyEncodable(isDeceased),
            "p_death": AnyEncodable(Optional<String>.none),
            "p_sort": AnyEncodable(sortOrder),
            "p_parent_full_name": AnyEncodable(parentFullName)
        ]
        let newId: UUID = try await SupabaseConfig.client
            .rpc("add_family_child", params: params).execute().value
        return newId
    }

    /// إضافة زوجة لعقدة (تظهر كشارة على الزوج) — أنثى husband_id = العقدة.
    static func addWife(husbandId: UUID, name: String, birthDate: String? = nil,
                        isDeceased: Bool = false, deathDate: String? = nil,
                        isMarried: Bool = false) async throws {
        let payload: [String: AnyEncodable] = [
            "first_name": AnyEncodable(name),
            "full_name": AnyEncodable(name),
            "husband_id": AnyEncodable(husbandId.uuidString),
            "gender": AnyEncodable("female"),
            "sort_order": AnyEncodable(0),
            "birth_date": AnyEncodable(birthDate),
            "is_deceased": AnyEncodable(isDeceased),
            "death_date": AnyEncodable(isDeceased ? deathDate : Optional<String>.none),
            "is_married": AnyEncodable(isMarried)
        ]
        try await SupabaseConfig.client.from("women_members").insert(payload).execute()
    }

    /// إضافة أمّ لعقدة — تُنشئ أنثى (زوجةً للأب `husbandId` إن عُرف) ثم تربطها mother_id بالعقدة.
    /// بلا زوج كانت الأم تظهر جذراً مستقلاً في أعلى الشجرة (ليست بنتاً لأحد ولا زوجة لأحد).
    static func addMother(childId: UUID, name: String, husbandId: UUID? = nil,
                          birthDate: String? = nil,
                          isDeceased: Bool = false, deathDate: String? = nil,
                          isMarried: Bool = false) async throws {
        struct InsertedRow: Decodable { let id: UUID }
        var payload: [String: AnyEncodable] = [
            "first_name": AnyEncodable(name),
            "full_name": AnyEncodable(name),
            "gender": AnyEncodable("female"),
            "sort_order": AnyEncodable(0),
            "birth_date": AnyEncodable(birthDate),
            "is_deceased": AnyEncodable(isDeceased),
            "death_date": AnyEncodable(isDeceased ? deathDate : Optional<String>.none),
            "is_married": AnyEncodable(isMarried)
        ]
        if let husbandId {
            payload["husband_id"] = AnyEncodable(husbandId.uuidString)
            payload["is_married"] = AnyEncodable(true)
        }
        let rows: [InsertedRow] = try await SupabaseConfig.client.from("women_members")
            .insert(payload).select("id").execute().value
        // بلا معرّف راجع = لم تُنشأ — خطأ لا نجاح صامت
        guard let newId = rows.first?.id else {
            throw WomenWriteFailure(message: L10n.t("لم تُحفظ الأم. حاول مرة أخرى.", "The mother wasn't saved. Try again."))
        }
        do {
            try await SupabaseConfig.client.from("women_members")
                .update(["mother_id": AnyEncodable(newId.uuidString)])
                .eq("id", value: childId.uuidString).execute()
        } catch {
            // فشل الربط → لا نترك أمّاً يتيمة بلا ابن (أفضل جهد، والخطأ الأصلي يُعرض)
            try? await SupabaseConfig.client.from("women_members").delete().eq("id", value: newId.uuidString).execute()
            throw error
        }
    }

    /// `storedFirst`: الاسم الأول المحفوظ (يبقى كما هو ولو مركّباً)؛ `fatherFullName`: أبوها في الشجرة —
    /// اسم كُتب كلمة واحدة (أو الاسم الأول وحده) يُكمَّل «الاسم + اسم الأب الكامل» (طلب المالك ٢٠٢٦-١١-٢٨)
    static func update(id: UUID, fullName: String, storedFirst: String? = nil, fatherFullName: String? = nil,
                       isDeceased: Bool, deathDate: String?,
                       birthDate: String?, gender: String? = nil, isHidden: Bool) async throws {
        let (first, full) = PersonName.savedNames(fullName, storedFirst: storedFirst, fatherFullName: fatherFullName)
        var payload: [String: AnyEncodable] = [
            "full_name": AnyEncodable(full),
            "first_name": AnyEncodable(first),
            "is_deceased": AnyEncodable(isDeceased),
            "death_date": AnyEncodable(isDeceased ? deathDate : Optional<String>.none),
            "birth_date": AnyEncodable(birthDate),
            "is_hidden_from_tree": AnyEncodable(isHidden)
        ]
        if let gender { payload["gender"] = AnyEncodable(gender) }
        try await SupabaseConfig.client.from("women_members").update(payload).eq("id", value: id.uuidString).execute()
    }

    /// ذكر من الشجرة العامة معروض هنا بنفس المعرّف: الوفاة والتواريخ تُكتب في `profiles` أيضاً — المزامنة
    /// باتجاه واحد (profiles → women_members)، فالكتابة هنا وحدها لا تظهر في شجرة العائلة وتمحوها المزامنة لاحقاً
    /// - writesBirth: الميلاد يُكتب فقط حين غيّره المحرّر — ميلاد صاحب الملف المخفي فارغ في عقدة شجرة النساء
    ///   (20261128221000)، فكتابته كما هي كانت تمسح الميلاد الحقيقي من `profiles` (ملاحظة «المنتقد» ٢٠٢٦-١١-٢٩)
    static func updateMirroredProfileLife(id: UUID, isDeceased: Bool, deathDate: String?,
                                          birthDate: String?, writesBirth: Bool) async throws {
        var payload: [String: AnyEncodable] = [
            "is_deceased": AnyEncodable(isDeceased),
            "death_date": AnyEncodable(isDeceased ? deathDate : Optional<String>.none)
        ]
        if writesBirth { payload["birth_date"] = AnyEncodable(birthDate) }
        try await SupabaseConfig.client.from("profiles").update(payload, returning: .minimal).eq("id", value: id.uuidString).execute()
    }

    /// تعليم/إلغاء «متزوجة» — تُستبعد من مرشّحات الزوجة عند التعليم.
    static func setMarried(id: UUID, _ married: Bool) async throws {
        try await SupabaseConfig.client.from("women_members")
            .update(["is_married": AnyEncodable(married)])
            .eq("id", value: id.uuidString).execute()
    }

    /// «ظهور الزوج» و«ظهور الأبناء» للبنت التي زوجها من خارج العائلة — الإدارة (قرار المالك ٢٠٢٦-١١-٢٨): كتابة مباشرة
    /// بسياسة `women_members_update` (مالك، مدير، مراقب). nil = بلا تغيير. بعد النجاح تُحدَّث المجموعتان بالذاكرة
    static func setVisibilityAsAdmin(id: UUID, spouse: Bool? = nil, children: Bool? = nil) async throws {
        var payload: [String: AnyEncodable] = [:]
        if let spouse { payload["spouse_shown"] = AnyEncodable(spouse) }
        if let children { payload["children_shown"] = AnyEncodable(children) }
        guard !payload.isEmpty else { return }
        try await SupabaseConfig.client.from("women_members").update(payload)
            .eq("id", value: id.uuidString).execute()
        rememberVisibility(id: id, spouse: spouse, children: children)
    }

    /// تحديث مجموعتي الظهور بالذاكرة بعد حفظ ناجح (الإدارة، أو ابن البنت لأمّه)
    static func rememberVisibility(id: UUID, spouse: Bool?, children: Bool?) {
        if let spouse { if spouse { spouseShownIds.insert(id) } else { spouseShownIds.remove(id) } }
        if let children { if children { childrenShownIds.insert(id) } else { childrenShownIds.remove(id) } }
    }

    /// تعديل تاريخ الميلاد وحده — يُستخدم في تفاصيل العضو بشجرة النساء.
    static func setBirthDate(id: UUID, _ date: String?) async throws {
        try await SupabaseConfig.client.from("women_members")
            .update(["birth_date": AnyEncodable(date)])
            .eq("id", value: id.uuidString).execute()
    }

    static func setMotherId(childId: UUID, motherId: UUID?) async throws {
        try await SupabaseConfig.client.from("women_members")
            .update(["mother_id": AnyEncodable(motherId?.uuidString)])
            .eq("id", value: childId.uuidString).execute()
    }

    /// «تغيير الأب» (الإدارة، طلب المالك ٢٠٢٦-١١-١٣) — كتابة مباشرة بسياسة `women_members_update` (مالك، مدير، مراقب):
    /// البنت تحت الأب الجديد باسمها الكامل الجديد وآخر بناته، والأم تُمسح إن لم تكن من زوجات الأب الجديد (`clearsMother`).
    /// لها حساب (`linkedUserId`) ← اسم الحساب الكامل نفسه في `profiles` (الاسم الأول باقٍ)
    static func changeFather(womanId: UUID, newFatherId: UUID, fullName: String, sortOrder: Int,
                             clearsMother: Bool, linkedUserId: UUID?) async throws {
        var payload: [String: AnyEncodable] = [
            "parent_id": AnyEncodable(newFatherId.uuidString),
            "full_name": AnyEncodable(fullName),
            "sort_order": AnyEncodable(sortOrder)
        ]
        if clearsMother { payload["mother_id"] = AnyEncodable(Optional<String>.none) }
        try await SupabaseConfig.client.from("women_members")
            .update(payload)
            .eq("id", value: womanId.uuidString).execute()
        if let linkedUserId {
            try await SupabaseConfig.client.from("profiles")
                .update(["full_name": AnyEncodable(fullName)], returning: .minimal)
                .eq("id", value: linkedUserId.uuidString).execute()
        }
    }

    /// ربط أنثى موجودة في الشجرة كزوجة لعقدة (اختيار زوجة من العائلة).
    /// ربط/فكّ زوج — الربط يعلّم «متزوجة» تلقائياً (المرتبطة بزوج متزوجة فعلاً).
    static func setHusbandId(womanId: UUID, husbandId: UUID?) async throws {
        var payload: [String: AnyEncodable] = ["husband_id": AnyEncodable(husbandId?.uuidString)]
        if husbandId != nil { payload["is_married"] = AnyEncodable(true) }
        try await SupabaseConfig.client.from("women_members")
            .update(payload)
            .eq("id", value: womanId.uuidString).execute()
    }

    // ── إدارة العضو لعائلته الخاصة (الأم/الزوجة) عبر دوال السيرفر ──────────
    //
    // منذ ٢٠٢٦-١٠-٢٩ (`self_relative_requires_approval`): لغير الإدارة ترجع الدوال الثلاث (`add_self_wife`،
    // `add_self_mother`، `add_or_link_self_relative`) NULL = «أُرسل طلباً للإدارة» (`relative_add`) — لا عقدة بعد،
    // فلا نداء يحتاج المعرّف. nil هنا = بانتظار الموافقة.

    /// عنوان ونص «أُرسل للإدارة» بعد إضافة قريبة تنتظر الموافقة
    static let sentForApprovalTitle = L10n.t("تم إرسال الطلب", "Request sent")
    static let sentForApprovalMessage = L10n.t("أُرسل طلبك للإدارة، وستظهر بعد الموافقة.",
                                               "Your request was sent to the administration; she'll appear once approved.")

    /// رد دالة ترجع uuid أو NULL (أو لا شيء) — nil لأي رد بلا معرّف
    static func optionalId(_ data: Data) -> UUID? {
        let text = String(decoding: data, as: UTF8.self)
            .trimmingCharacters(in: CharacterSet(charactersIn: "\" \n\r\t"))
        return UUID(uuidString: text)
    }

    @discardableResult
    static func addSelfWife(name: String, hidden: Bool = false) async throws -> UUID? {
        optionalId(try await SupabaseConfig.client
            .rpc("add_self_wife", params: ["p_name": AnyEncodable(name),
                                           "p_hidden": AnyEncodable(hidden)]).execute().data)
    }

    /// إخفاء/إظهار زوجة العضو في الشجرة — مقيَّد بزوجاته هو (RPC ذاتي).
    static func setSelfWifeHidden(wifeId: UUID, _ hidden: Bool) async throws {
        try await SupabaseConfig.client
            .rpc("set_self_wife_hidden", params: ["p_wife_id": AnyEncodable(wifeId.uuidString),
                                                  "p_hidden": AnyEncodable(hidden)]).execute()
    }
    @discardableResult
    static func addSelfMother(name: String) async throws -> UUID? {
        optionalId(try await SupabaseConfig.client
            .rpc("add_self_mother", params: ["p_name": AnyEncodable(name)]).execute().data)
    }
    /// ربط أنثى موجودة زوجةً للعضو نفسه (RPC set_self_wife — مقيّدة على عقدته).
    static func setSelfWife(wifeId: UUID) async throws {
        try await SupabaseConfig.client
            .rpc("set_self_wife", params: ["p_wife_id": AnyEncodable(wifeId.uuidString)]).execute()
    }
    /// «إضافة أخت» — بنت جديدة تحت أبي العضو نفسه (RPC add_or_link_self_relative، طلب المالك ٢٠٢٦-١٠-٢٤:
    /// الأخت تُضاف من الشجرة فقط لا من الملف الشخصي). المفاتيح الأربعة كلها تُرسل (null صريحة). nil = بانتظار الموافقة
    @discardableResult
    static func addSelfSister(fatherId: UUID, name: String) async throws -> UUID? {
        try await addOrLinkSelfRelative(kind: "sister", fatherId: fatherId, womanId: nil, name: name)
    }
    /// «إضافة زوجة» من العائلة للعضو نفسه (نفس الدالة بنوع 'wife'، مقيّدة على عقدته): `womanId` = بنت موجودة لأبيها
    /// تُربط زوجةً له، وإلا `name` = بنت جديدة تحت أبيها ثم تُربط. السيرفر يرفض المتزوجة بغيره وغير بنات الأب.
    @discardableResult
    static func addOrLinkSelfWife(fatherId: UUID, womanId: UUID?, name: String?) async throws -> UUID? {
        try await addOrLinkSelfRelative(kind: "wife", fatherId: fatherId, womanId: womanId, name: name)
    }
    /// نفس الدالة بنوعها ('wife' أو 'mother' أو 'sister') — الأم: البنت تصير أمّه وزوجةً لأبيه. nil = بانتظار الموافقة
    @discardableResult
    static func addOrLinkSelfRelative(kind: String, fatherId: UUID, womanId: UUID?, name: String?) async throws -> UUID? {
        let params: [String: AnyEncodable] = [
            "p_kind": AnyEncodable(kind),
            "p_father_id": AnyEncodable(fatherId.uuidString),
            "p_woman_id": AnyEncodable(womanId?.uuidString),   // null صريح
            "p_name": AnyEncodable(name)                         // null صريح
        ]
        return optionalId(try await SupabaseConfig.client
            .rpc("add_or_link_self_relative", params: params).execute().data)
    }
    static func setSelfMother(motherId: UUID?) async throws {
        try await SupabaseConfig.client
            .rpc("set_self_mother", params: ["p_mother_id": AnyEncodable(motherId?.uuidString)]).execute()
    }

    /// نص خطأ الكتابة للمستخدم (م-٢ فحص ٢٠٢٦-١٠-٠٧): رسالة السيرفر العربية حين يرفض حارس روابط العائلة
    /// الحذف (`hint = family_links_protected`، كما في شجرة العائلة) — وإلا رسالة عامة
    static func failureMessage(_ error: Error) -> String {
        if let failure = error as? WomenWriteFailure { return failure.message }
        if let pg = error as? PostgrestError {
            switch pg.hint ?? "" {
            case "family_links_protected": return pg.message
            // أخطاء «إضافة أخت» (add_or_link_self_relative)
            case "no_own_father", "no_father":
                return L10n.t("الوالد غير مسجّل في الشجرة — اطلب ربطك من الإدارة.",
                              "Your father isn't in the tree — ask the administration to link you.")
            case "not_daughter":
                return L10n.t("تُضاف الأخت تحت الوالد فقط.", "A sister can only be added under your own father.")
            case "name_required":
                return L10n.t("اكتب الاسم.", "Enter the name.")
            case "not_allowed":
                return L10n.t("حسابك غير مفعّل بعد.", "Your account isn't active yet.")
            case "no_node":
                return L10n.t("لا توجد لك عقدة في الشجرة بعد.", "You don't have a node in the tree yet.")
            default: break
            }
        }
        // بلا اتصال · حدّ الطلبات (`rate_limited`) بنصّ السيرفر
        if let known = ErrorHelper.requestMessage(error) { return known }
        return L10n.t("لم يتم الحفظ. تحقّق من الاتصال وحاول مرة أخرى.",
                      "Not saved. Check your connection and try again.")
    }

    static func delete(id: UUID) async throws {
        try await SupabaseConfig.client.from("women_members").delete().eq("id", value: id.uuidString).execute()
    }

    /// إعادة ترتيب الأبناء — يحدّث sort_order حسب الترتيب الجديد. (إدارة فقط).
    /// التحديثات تُرسَل معاً لا بالتسلسل — الطلب المتسلسل يجعل الترتيب بطيئاً
    /// بمقدار عدد الأبناء (طلب شبكة لكل صف).
    static func reorder(orderedIds: [UUID]) async throws {
        try await withThrowingTaskGroup(of: Void.self) { group in
            for (i, id) in orderedIds.enumerated() {
                group.addTask {
                    try await SupabaseConfig.client.from("women_members")
                        .update(["sort_order": AnyEncodable(i)])
                        .eq("id", value: id.uuidString).execute()
                }
            }
            try await group.waitForAll()
        }
    }

    /// ترتيب زوجات رجل (إدارة فقط) — يكتب `wife_order` حسب الترتيب الجديد، معاً لا بالتسلسل.
    /// يحتاج العمود من ترحيل `20261107000000_women_wife_order.sql`
    static func reorderWives(orderedIds: [UUID]) async throws {
        try await withThrowingTaskGroup(of: Void.self) { group in
            for (i, id) in orderedIds.enumerated() {
                group.addTask {
                    try await SupabaseConfig.client.from("women_members")
                        .update(["wife_order": AnyEncodable(i)])
                        .eq("id", value: id.uuidString).execute()
                }
            }
            try await group.waitForAll()
        }
        for (i, id) in orderedIds.enumerated() { wifeOrderByWoman[id] = i }
    }

    /// ربط/فكّ ربط اسم في شجرة النساء بحساب مستخدم (للإدارة فقط عبر RLS).
    static func linkAccount(womanId: UUID, userId: UUID?) async throws {
        try await SupabaseConfig.client.from("women_members")
            .update(["linked_user_id": AnyEncodable(userId?.uuidString)])
            .eq("id", value: womanId.uuidString).execute()
        if let old = linkedUserByWoman[womanId] { womanByLinkedUser[old] = nil }
        if let userId {
            linkedUserByWoman[womanId] = userId
            womanByLinkedUser[userId] = womanId
        } else {
            linkedUserByWoman[womanId] = nil
        }
    }

    /// دمج سجل مكرر [removeId] في السجل المُبقى [keepId].
    static func merge(keepId: UUID, removeId: UUID) async throws {
        let c = SupabaseConfig.client
        try await c.from("women_members")
            .update(["parent_id": AnyEncodable(keepId.uuidString)])
            .eq("parent_id", value: removeId.uuidString).execute()
        try await c.from("women_members")
            .update(["mother_id": AnyEncodable(keepId.uuidString)])
            .eq("mother_id", value: removeId.uuidString).execute()
        try await c.from("women_members")
            .update(["husband_id": AnyEncodable(keepId.uuidString)])
            .eq("husband_id", value: removeId.uuidString).execute()
        try await c.from("women_members").delete().eq("id", value: removeId.uuidString).execute()
    }
}

// MARK: - صلة القرابة في شجرة العائلة بالجهتين (K1، ٢٠٢٦-١١-٢٧)

extension KinshipCalculator {
    /// صلة القرابة لشجرة العائلة: جهة الأب كما كانت، وجهة الأم من آخر جلب لشجرة النساء (يُجلب مرة إن كان فارغاً؛
    /// فشل الجلب = جهة الأب وحدها). حساب المرأة يُحسب من عقدتها المربوطة.
    @MainActor
    static func familyTree(from me: FamilyMember, to member: FamilyMember,
                           lookup: [UUID: FamilyMember]) async -> KinshipResult {
        if WomenStore.cache.isEmpty { _ = try? await WomenStore.fetch() }
        return calculateInFamilyTree(from: me, to: member, lookup: lookup, women: WomenStore.cache,
                                     viewerNodeId: WomenStore.womanByLinkedUser[me.id])
    }

    /// الكلمة كما تُعرض خارج الشجرة: «ابن خالك — عن طريق الأم»
    static func displayText(_ result: KinshipResult) -> String {
        result.viaMother ? "\(result.relationship) — \(motherNote)" : result.relationship
    }
}
