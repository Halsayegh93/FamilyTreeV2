import Foundation

// MARK: - صلاحيات فريق الإدارة «أ حسب العضو» · «ب حسب القسم» — المنطق الخالص (قرار المالك ٢٠٢٦-١١-٣٠)
//
// المواصفة الواحدة للتطبيقين (الآيفون ثم الأندرويد من هذا الملف). السيرفر (الترحيل 20261130210000) هو الحقيقة:
//  • القيم ثنائية: `edit` مسموح، `none` غير مسموح (كل `read` قديمة صارت `edit`).
//  • الدور: `app_config.admin_role_matrix` ويُكتب بخانة واحدة `set_admin_role_matrix_cell(p_role, p_path, p_value)`.
//  • العضو: جدول `admin_member_permissions` (المالك يقرأ الكل، والفريق صفوفه) ويُكتب بخانة واحدة
//    `set_admin_member_permission(p_member, p_path, p_value)` — المالك وحده؛ `p_value = null` يمسح الاستثناء (يرجع لدوره)،
//    والردّ صلاحيات العضو {member_id, role, overrides, effective}. تغيّر الدور يمسح استثناءاته.
//  • الفعلي `my_admin_permissions()`: المالك كل شيء؛ غير الفريق لا شيء؛ الفريق: استثناؤه، وإلا قيمة دوره، وإلا لا. البند يمرّ
//    فقط إن كان قسمه (البادئة قبل النقطة إن كانت قسماً) مسموحاً أيضاً؛ بنود `today.*` بلا قسم.
//
// يُفحص بلا محاكي (tests/admin-redesign/PM1):
//   xcrun swiftc -D ADMIN_LOGIC_TEST -o /tmp/pm1-logic \
//     FamilyTreeV2/FamilyTreeV2/Views/Features/Admin/AdminContracts.swift \
//     FamilyTreeV2/FamilyTreeV2/Views/Features/Admin/AdminRolesEditor.swift \
//     FamilyTreeV2/FamilyTreeV2/Views/Features/Admin/AdminPermissionsLogic.swift tests/admin-redesign/PM1/main.swift && /tmp/pm1-logic

nonisolated enum AdminPermissionsLogic {
    typealias Group = AdminRolesEditorLogic.Group
    typealias Row = AdminRolesEditorLogic.Row

    // MARK: القيم

    /// القيمة المخزّنة مسموحة؟ `edit` (و`read` القديمة) = مسموح، وكل ما سواه غير مسموح
    static func isAllowed(_ raw: String?) -> Bool { raw == "edit" || raw == "read" }

    /// ما يُكتب على السيرفر
    static func value(_ allowed: Bool) -> String { allowed ? "edit" : "none" }

    /// قيم صفّ: دور في الجدول، أو الفعلي لعضو — المفتاح ← مسموح
    struct Levels: Equatable {
        var areas: [String: Bool] = [:]
        var items: [String: Bool] = [:]

        func value(_ group: Group, _ key: String) -> Bool? {
            group == .areas ? areas[key] : items[key]
        }

        mutating func set(_ group: Group, _ key: String, _ value: Bool) {
            if group == .areas { areas[key] = value } else { items[key] = value }
        }
    }

    /// استثناءات عضو (`admin_member_permissions`): الخانة ← مسموح. الغائب = قيمة دوره
    struct Overrides: Equatable {
        var areas: [String: Bool] = [:]
        var items: [String: Bool] = [:]
        /// الرقم الرابع في «يحتاج انتباهك» (لا يغيّره المحرّر — يُحفظ كما هو)
        var attentionFourth: String?

        var isEmpty: Bool { areas.isEmpty && items.isEmpty && attentionFourth == nil }
        /// خانات الأقسام والبنود المستثناة (ما يمسحه «إرجاع لصلاحيات الدور»)
        var cells: [(group: Group, key: String)] {
            areas.keys.sorted().map { (Group.areas, $0) } + items.keys.sorted().map { (Group.items, $0) }
        }

        func value(_ group: Group, _ key: String) -> Bool? {
            group == .areas ? areas[key] : items[key]
        }

        mutating func set(_ group: Group, _ key: String, _ value: Bool?) {
            if group == .areas { areas[key] = value } else { items[key] = value }
        }
    }

    // MARK: الدمج — نفس قاعدة السيرفر (`private.staff_level`)

    /// قسم البند: البادئة قبل النقطة إن كانت قسماً («team.sms» ← «team»)؛ nil لبنود «اليوم» ولغير البنود
    static func area(ofItem key: String) -> String? {
        guard let dot = key.firstIndex(of: ".") else { return nil }
        let prefix = String(key[..<dot])
        return AdminRolesEditorLogic.serverAreas.contains(prefix) ? prefix : nil
    }

    /// قيمة الخانة نفسها: الاستثناء، وإلا قيمة الدور، وإلا غير مسموح
    static func cell(_ group: Group, _ key: String, role: Levels, overrides: Overrides) -> Bool {
        overrides.value(group, key) ?? role.value(group, key) ?? false
    }

    /// الفعلي: القسم = خانته؛ البند = خانته وخانة قسمه معاً
    static func effective(_ group: Group, _ key: String, role: Levels, overrides: Overrides) -> Bool {
        let own = cell(group, key, role: role, overrides: overrides)
        guard group == .items, own, let area = area(ofItem: key) else { return own }
        return cell(.areas, area, role: role, overrides: overrides)
    }

    /// كل الخانات الفعلية (أقسام السيرفر الستة وبنوده التسعة عشر)
    static func effectiveLevels(role: Levels, overrides: Overrides) -> Levels {
        var out = Levels()
        for a in AdminRolesEditorLogic.serverAreas { out.areas[a] = effective(.areas, a, role: role, overrides: overrides) }
        for i in AdminRolesEditorLogic.serverItems { out.items[i] = effective(.items, i, role: role, overrides: overrides) }
        return out
    }

    /// قراءة التطبيق قبل وصول `my_admin_permissions()` (جدول الأدوار وحده): البند يمرّ مع قسمه — كالسيرفر
    static func itemAllowed(itemValue: Bool, areaValue: Bool?) -> Bool { itemValue && (areaValue ?? true) }

    // MARK: الصفحة (أ) — الكتابة لعضو

    /// ما يُكتب حين يُقلب المفتاح: القيمة الجديدة تساوي قيمة الدور → nil (يُمسح الاستثناء)، وإلا `edit`/`none`
    static func memberWrite(on: Bool, roleValue: Bool) -> String? {
        on == roleValue ? nil : value(on)
    }

    /// الصفّ «مختلف عن دوره»: له استثناء وقيمته غير قيمة الدور
    static func differs(_ group: Group, _ key: String, role: Levels, overrides: Overrides) -> Bool {
        guard let own = overrides.value(group, key) else { return false }
        return own != (role.value(group, key) ?? false)
    }

    // MARK: الصفّ المعروض («النظام» = خانتان — إصلاحات المنتقد ٢)

    /// قيمة الصفّ للعضو: كل خاناته (الاستثناء وإلا الدور) — «النظام» مشغّل حين يكون القسم والبند معاً
    static func rowValue(_ row: Row, role: Levels, overrides: Overrides) -> Bool {
        AdminRolesEditorLogic.isOn(row) { cell($0.group, $0.key, role: role, overrides: overrides) }
    }

    /// الصفّ «مختلف عن دوره»: في إحدى خاناته استثناء، وقيمته المعروضة غير قيمة دوره
    static func rowDiffers(_ row: Row, role: Levels, overrides: Overrides) -> Bool {
        let cells = AdminRolesEditorLogic.cells(of: row)
        guard cells.contains(where: { overrides.value($0.group, $0.key) != nil }) else { return false }
        return rowValue(row, role: role, overrides: overrides) != rowValue(row, role: role, overrides: Overrides())
    }

    /// يختلف عن دوره في هذا القسم (صفوفه المعروضة التي يملك الدور عملها)
    static func differsInSection(_ area: String, role: Levels, roleKind: AdminRolesEditorLogic.Role? = nil,
                                 overrides: Overrides) -> Bool {
        AdminRolesEditorLogic.rows(inSection: area).contains { row in
            AdminRolesEditorLogic.roleCanUse(row, roleKind) && rowDiffers(row, role: role, overrides: overrides)
        }
    }

    /// يختلف العضو عن دوره في أي قسم (صفّ «حسب العضو»)
    static func differsAnywhere(role: Levels, roleKind: AdminRolesEditorLogic.Role? = nil, overrides: Overrides) -> Bool {
        AdminRolesEditorLogic.sections.contains { differsInSection($0, role: role, roleKind: roleKind, overrides: overrides) }
    }

    /// ما يُكتب حين يُقلب صفّ العضو: لكل خانة (بالترتيب الآمن) `edit`/`none`، أو null حين تساوي قيمة دوره — وتُترك الخانة
    /// التي هي على المطلوب أصلاً (لا كتابة بلا تغيير)
    static func memberWrites(_ row: Row, on: Bool, role: Levels, overrides: Overrides)
        -> [(group: Group, key: String, value: String?)] {
        AdminRolesEditorLogic.writeOrder(AdminRolesEditorLogic.cells(of: row), on: on).compactMap { c in
            let write = memberWrite(on: on, roleValue: role.value(c.group, c.key) ?? false)
            let now = overrides.value(c.group, c.key)
            guard now != write.map(isAllowed) else { return nil }
            return (c.group, c.key, write)
        }
    }

    /// ما يُكتب حين يُقلب صفّ الدور (`set_admin_role_matrix_cell`): الخانات التي ليست على المطلوب، بالترتيب الآمن
    static func roleWrites(_ row: Row, on: Bool, role: Levels) -> [Row] {
        AdminRolesEditorLogic.writeOrder(AdminRolesEditorLogic.cells(of: row), on: on).filter { c in
            (role.value(c.group, c.key) ?? false) != on
        }
    }

    /// الاستثناء بعد كتابة (تجربة الدور، أو قبل وصول الردّ): nil يمسح
    static func applying(_ group: Group, _ key: String, value raw: String?, to o: Overrides) -> Overrides {
        var next = o
        next.set(group, key, raw.map(isAllowed))
        return next
    }

    // MARK: الصفحة (ب) — الاستثناءات في قسم

    /// للعضو استثناء في هذا القسم (القسم نفسه أو أحد بنوده)
    static func hasOverride(inSection area: String, _ o: Overrides) -> Bool {
        o.areas[area] != nil || o.items.keys.contains { Self.area(ofItem: $0) == area }
    }

    /// أعضاء «استثناء لعضو معيّن»: من يختلف عن دوره في القسم، بترتيب القائمة المعطاة (معرّفات بحروف صغيرة). استثناء كل
    /// قيمه مثل دوره لا يُذكر (المنتقد ٢)
    /// - roles: المعرّف ← دوره وقيم دوره
    static func membersWithOverrides(inSection area: String, members: [String],
                                     roles: [String: (kind: AdminRolesEditorLogic.Role?, levels: Levels)],
                                     overrides: [String: Overrides]) -> [String] {
        members.filter { id in
            let key = id.lowercased()
            guard let o = overrides[key], hasOverride(inSection: area, o) else { return false }
            let role = roles[key] ?? roles[id] ?? (nil, Levels())
            return differsInSection(area, role: role.levels, roleKind: role.kind, overrides: o)
        }
    }

    /// «مسموح بدل ممنوع» · «ممنوع بدل مسموح»
    static func differenceWords(allowed: Bool) -> String {
        allowed ? L10n.t("مسموح بدل ممنوع", "Allowed instead of not allowed")
                : L10n.t("ممنوع بدل مسموح", "Not allowed instead of allowed")
    }

    /// سطر قصير لما يختلف في القسم: القسم نفسه بالكلمات وحدها («النظام» بخانتيه)، والبند «اسمه: الكلمات»، مفصولة بـ« · ».
    /// استثناء بقيمة دوره نفسها لا يُذكر، ولا صفّ لا يملكه الدور، وإن لم يبق شيء: «مثل دوره»
    static func diffLine(section area: String, role: Levels, roleKind: AdminRolesEditorLogic.Role? = nil,
                         overrides: Overrides) -> String {
        var parts: [String] = []
        for row in AdminRolesEditorLogic.rows(inSection: area)
        where AdminRolesEditorLogic.roleCanUse(row, roleKind) && rowDiffers(row, role: role, overrides: overrides) {
            let words = differenceWords(allowed: rowValue(row, role: role, overrides: overrides))
            parts.append(row.isHeader ? words : "\(row.title): \(words)")
        }
        return parts.isEmpty ? sameAsRole : parts.joined(separator: " · ")
    }

    // MARK: JSON

    /// {areas: {k: v}, items: {k: v}} → قيم
    static func levels(fromJSON json: Any?) -> Levels {
        let root = json as? [String: Any] ?? [:]
        var out = Levels()
        for (k, v) in root["areas"] as? [String: Any] ?? [:] { out.areas[k] = isAllowed(v as? String) }
        for (k, v) in root["items"] as? [String: Any] ?? [:] { out.items[k] = isAllowed(v as? String) }
        return out
    }

    /// `overrides` من ردّ السيرفر: {areas, items, attention_fourth}
    static func overrides(fromJSON json: Any?) -> Overrides {
        let root = json as? [String: Any] ?? [:]
        let lv = levels(fromJSON: root)
        return Overrides(areas: lv.areas, items: lv.items, attentionFourth: root["attention_fourth"] as? String)
    }

    /// صفوف الجدول (`member_id, path, value`) → استثناءات كل عضو (المفتاح معرّفه بحروف صغيرة).
    /// المسار «areas.inbox» · «items.team.sms» · «attention_fourth»
    static func overridesByMember(rows: [[String: Any]]) -> [String: Overrides] {
        var out: [String: Overrides] = [:]
        for row in rows {
            guard let member = (row["member_id"] as? String)?.lowercased(), let path = row["path"] as? String,
                  let value = row["value"] as? String else { continue }
            var o = out[member] ?? Overrides()
            if path == "attention_fourth" {
                o.attentionFourth = value
            } else if path.hasPrefix("areas.") {
                o.areas[String(path.dropFirst(6))] = isAllowed(value)
            } else if path.hasPrefix("items.") {
                o.items[String(path.dropFirst(6))] = isAllowed(value)
            } else {
                continue
            }
            out[member] = o
        }
        return out
    }

    /// صلاحياتي من `my_admin_permissions()` (أو ردّ `set_admin_member_permission`)
    struct Member: Equatable {
        /// المعرّف بحروف صغيرة
        let memberId: String
        /// الدور (أو حال الحساب إن لم يكن نشطاً) كما يقوله السيرفر
        let role: String
        let overrides: Overrides
        let effective: Levels
    }

    static func member(fromJSON json: Any?) -> Member? {
        guard let root = json as? [String: Any], let id = root["member_id"] as? String,
              let effective = root["effective"] as? [String: Any] else { return nil }
        return Member(memberId: id.lowercased(), role: root["role"] as? String ?? "",
                      overrides: overrides(fromJSON: root["overrides"]), effective: levels(fromJSON: effective))
    }

    // MARK: آخر صلاحياتي على الجهاز (المنتقد ٢: قبل ردّ السيرفر وبلا اتصال)

    /// آخر ردّ صالح لـ`my_admin_permissions()` لكل عضو (UserDefaults؛ الأندرويد shared_preferences) — يُستعمل قبل وصول
    /// الردّ وبلا اتصال، ولصاحبه بدوره الحالي فقط
    struct SavedPermissions {
        let defaults: UserDefaults

        static func key(_ memberId: String) -> String { "admin.myPermissions.v1." + memberId.lowercased() }

        /// المحفوظ لهذا العضو (nil = لا شيء، أو تالف، أو لعضو آخر)
        func load(_ memberId: String) -> Member? {
            guard let data = defaults.data(forKey: Self.key(memberId)),
                  let mine = AdminPermissionsLogic.member(fromJSON: try? JSONSerialization.jsonObject(with: data)),
                  mine.memberId == memberId.lowercased() else { return nil }
            return mine
        }

        /// يحفظ ردّ السيرفر إن كان صالحاً لهذا العضو — ويرجعه (nil = لم يُحفظ شيء، ويبقى القديم)
        @discardableResult
        func save(_ data: Data, for memberId: String) -> Member? {
            guard let mine = AdminPermissionsLogic.member(fromJSON: try? JSONSerialization.jsonObject(with: data)),
                  mine.memberId == memberId.lowercased() else { return nil }
            defaults.set(data, forKey: Self.key(memberId))
            return mine
        }
    }

    /// القيمة المستعملة لقرارات المستخدم الحالي: ردّ هذه الجلسة لصاحبه، وإلا المحفوظ على الجهاز — وبدوره الحالي فقط
    /// (تغيّر الدور = جدول الأدوار حتى يصل ردّ جديد)
    static func pick(current: Member?, saved: Member?, memberId: String, role: String) -> Member? {
        let id = memberId.lowercased()
        let mine = current.flatMap { $0.memberId == id ? $0 : nil } ?? saved.flatMap { $0.memberId == id ? $0 : nil }
        guard let mine, mine.role == role else { return nil }
        return mine
    }

    // MARK: البنود الأربعة على السيرفر (`private.app_settings_staff_guard` و`locked_keys`)

    /// أعمدة `app_settings` للمالك وحده (حارس السيرفر بعد تقويته — المنتقد ٢): إيقاف الإشعارات، روابط التحديث، حدود رسائل
    /// الدخول الأربعة، اسم المرسل، المعرّف، و`owner_*`
    static let ownerOnlyColumns: Set<String> = [
        "id", "sms_sender", "notifications_paused", "update_url", "ios_update_url", "android_update_url",
        "sms_wait_seconds", "sms_per_number_hour", "sms_all_hour", "login_attempts_retention_days",
    ]

    /// عمود `app_settings` ← خانته: `nil` = للمالك وحده (`ownerOnlyColumns` و`owner_*`)، و`""` = يمرّ دائماً (الختم).
    /// `team.sms` تنبيهات الرصيد الأربعة وحدها · `team.registration` السماح بالتسجيل · `team.devices` عدد الأجهزة ·
    /// والباقي `app.settings`
    static func appSettingsItem(forColumn column: String) -> String? {
        if ownerOnlyColumns.contains(column) || column.hasPrefix("owner_") { return nil }
        switch column {
        case "updated_at", "updated_by":
            return ""
        case "sms_low_threshold", "sms_urgent_threshold", "sms_low_repeat_hours", "sms_urgent_repeat_hours":
            return "team.sms"
        case "allow_new_registrations", "allow_web_registrations":
            return "team.registration"
        case "max_devices_per_user":
            return "team.devices"
        default:
            return "app.settings"
        }
    }

    /// عمود للمالك وحده يُعرض لغيره «للمالك فقط» (لا تعديل يرفضه السيرفر)
    static func isOwnerOnlyColumn(_ column: String, isOwner: Bool) -> Bool {
        !isOwner && appSettingsItem(forColumn: column) == nil
    }

    /// يكتب كل هذه الأعمدة؟ المالك نعم؛ غيره: كل عمود خانته مسموحة له، ولا عمود للمالك وحده
    static func canWriteAppSettings(columns: [String], isOwner: Bool, allows: (String) -> Bool) -> Bool {
        if isOwner { return true }
        return columns.allSatisfy { column in
            guard let item = appSettingsItem(forColumn: column) else { return false }
            return item.isEmpty || allows(item)
        }
    }

    /// `locked_keys` من `app_config()` — مفاتيح محمية لغير المالك
    static func lockedKeys(fromConfigRoot root: [String: Any]) -> Set<String> {
        Set((root["locked_keys"] as? [Any] ?? []).compactMap { $0 as? String })
    }

    /// الصفّ مقفول «للمالك فقط»؟ المالك لا يُقفل عنه شيء
    static func isConfigKeyLocked(_ key: String, lockedKeys: Set<String>, isOwner: Bool) -> Bool {
        !isOwner && lockedKeys.contains(key)
    }

    /// الأدوار التي يحميها السيرفر من غير المالك (حظر رقمها يجمّد صاحبه — `phone_is_privileged`)
    static let privilegedRoles: Set<String> = ["owner", "admin", "monitor", "supervisor"]

    /// «امنع الرقم من التسجيل» على عضو: المالك دائماً؛ غيره لا يحظر رقم المالك أو أحد الفريق
    static func canBanMember(viewerIsOwner: Bool, memberRole: String?) -> Bool {
        viewerIsOwner || !privilegedRoles.contains(memberRole ?? "")
    }

    /// «تسجيل خروج» أجهزة عضو وحذف تسجيلاتها: غير المالك لا يمسّ أجهزة المالك ولا أجهزة أحد الفريق — أجهزة الأعضاء
    /// وحدهم (المنتقد ٢؛ السيرفر `staff_allows_member` يحمي أجهزة الفريق)
    static func canSignOutDevices(viewerIsOwner: Bool, memberRole: String?) -> Bool {
        viewerIsOwner || !privilegedRoles.contains(memberRole ?? "")
    }

    /// «المزيد عن الاستخدام» (`app_usage_*`): المالك والمدير وحدهما
    static func seesUsageDetails(viewerRole: String?) -> Bool {
        viewerRole == "owner" || viewerRole == "admin"
    }

    /// «نماذج الردود» تُعدَّل للمالك والمدير وحدهما (`approval_templates`)، وبصلاحية الصفحة نفسها
    static func canEditApprovalTemplates(viewerRole: String?, pageEditable: Bool) -> Bool {
        pageEditable && (viewerRole == "owner" || viewerRole == "admin")
    }

    /// رسالة فشل «امنع الرقم»: رقم محمي (`hint = protected_phone`) أو غيره
    static func banFailureMessage(hint: String?) -> String {
        hint == "protected_phone"
            ? L10n.t("لا يمكن منع رقم المالك أو أحد فريق الإدارة", "The number of the owner or an admin team member can’t be blocked")
            : L10n.t("تعذّر منع الرقم. قد يكون ممنوعاً بالفعل.", "Couldn't block the number. It may already be blocked.")
    }

    // MARK: من يدخل قوائم الصلاحيات (حسب العضو · «إضافة استثناء» · عدد الدور) — المنتقد ٢

    /// حساب تجربة: معرّفه في `review_account_ids` (حساب مراجعة أبل)، أو اسمه يبدأ بـ«تجربة —» (حسابات التجربة على المحاكي)
    static func isTestAccount(name: String, id: String, reviewIds: Set<String>) -> Bool {
        if reviewIds.contains(id.lowercased()) { return true }
        let compact = name.filter { !$0.isWhitespace }
        return compact.hasPrefix("تجربة—") || compact.hasPrefix("تجربة-")
    }

    /// عضو فريق نشط يُعرض: مدير أو مراقب أو مشرف، حالته «مفعّل»، حيّ، وليس حساب تجربة
    static func isListedStaff(role: String, status: String?, isDeceased: Bool, name: String, id: String,
                              reviewIds: Set<String>) -> Bool {
        AdminRolesEditorLogic.Role(rawValue: role) != nil && status == "active" && !isDeceased
            && !isTestAccount(name: name, id: id, reviewIds: reviewIds)
    }

    /// إشعار نظام ← الخانة التي تفتحه: رسائل الدخول `team.sms`، و«خطأ في التطبيق» قسم `app` (Sentry)
    static func systemNoticeKey(kind: String) -> (group: Group, key: String)? {
        switch kind {
        case "sms_balance_low", "sms_suspicious": return (.items, "team.sms")
        case "app_error":                         return (.areas, "app")
        default:                                  return nil
        }
    }

    /// اسمان أولان («حسين عبدالمحسن») — عنوان الصفحة (أ) وصفوف العضو
    static func twoNames(_ full: String) -> String {
        // الكلمات بحروف فقط («تجربة — مدير» ← «تجربة مدير»)
        full.split(whereSeparator: \.isWhitespace).filter { $0.contains(where: \.isLetter) }.prefix(2).joined(separator: " ")
    }

    // MARK: النصوص (المواصفة — حرفياً)

    static func memberPageTitle(_ twoNames: String) -> String { L10n.t("صلاحيات \(twoNames)", "\(twoNames)’s permissions") }
    static func memberPageSubtitle(_ roleWord: String) -> String {
        L10n.t("\(roleWord) · ما تغيّره هنا له وحده", "\(roleWord) · what you change here is for him only")
    }
    static var sectionPageSubtitle: String { L10n.t("من يرى هذا القسم ومن يعدّل فيه", "Who sees this section and who edits in it") }
    static var sectionsLabel: String { L10n.t("الأقسام", "Sections") }
    static var differsText: String { L10n.t("مختلف عن دوره", "Differs from his role") }
    static var sameAsRole: String { L10n.t("مثل دوره", "Same as his role") }
    static var resetButton: String { L10n.t("إرجاع لصلاحيات الدور", "Back to the role’s permissions") }
    static var resetConfirmTitle: String { L10n.t("إرجاع لصلاحيات الدور؟", "Back to the role’s permissions?") }
    static func resetConfirmMessage(_ name: String, _ roleWord: String) -> String {
        L10n.t("تُمسح كل استثناءات \(name) ويعود لصلاحيات «\(roleWord)».",
               "All of \(name)’s exceptions are removed and he goes back to the «\(roleWord)» permissions.")
    }
    static var resetVerb: String { L10n.t("إرجاع", "Reset") }
    static var changeRole: String { L10n.t("تغيير الدور", "Change role") }
    static var byRoleLabel: String { L10n.t("حسب الدور", "By role") }
    static var exceptionsLabel: String { L10n.t("استثناء لعضو معيّن", "Exception for a member") }
    static var addException: String { L10n.t("＋ إضافة استثناء لعضو", "＋ Add an exception for a member") }
    static var ownerOnlyFooter: String {
        L10n.t("محرّر الصلاحيات وتغيير الأدوار للمالك وحده دائماً.", "The permissions editor and role changes are always the owner’s alone.")
    }
    static var notInYourScope: String { L10n.t("هذه الصفحة ليست ضمن صلاحياتك", "This page isn’t within your permissions") }
    /// السطر الرمادي تحت عنوان الصفحتين (أ) و(ب) — نفس سطر المحرّر
    static var clarityLine: String { AdminRolesEditorLogic.scopeLine }
    /// السطر الرمادي آخر الصفحة (أ): متى يصل التغيير لصاحبه
    static var memberFooterLine: String {
        L10n.t("يصله التغيير عند فتحه الإدارة أو سحب الصفحة للتحديث.",
               "The change reaches him when he opens the admin panel or pulls the page to refresh.")
    }

    /// القارئ الصوتي: «الرسائل: مسموح» (+ «، مختلف عن دوره») (+ «، لا يملكها دور المراقب» أو «، تظهر في …»)
    static func spoken(_ title: String, on: Bool, differs: Bool, note: String? = nil) -> String {
        var parts = ["\(title): \(on ? AdminRolesEditorLogic.allowedWord : AdminRolesEditorLogic.notAllowedWord)"]
        if differs { parts.append(differsText) }
        if let note { parts.append(note) }
        return parts.joined(separator: L10n.t("، ", ", "))
    }
}
