import Foundation
import Supabase
import SwiftUI
import PhotosUI
import Combine

// MARK: - MemberViewModel
// Manages all member-related data: fetch, add, update, avatar/cover/gallery uploads.
// Extracted from AuthViewModel to reduce its size and follow single-responsibility.

@MainActor
class MemberViewModel: ObservableObject {
    private let cacheSession = CacheManager.shared.session

    
    // MARK: - Supabase Client
    let supabase = SupabaseConfig.client
    
    // MARK: - Published Properties
    
    @Published var allMembers: [FamilyMember] = [] {
        didSet {
            _memberByIdDirty = true
            // سلسلة الشجرة لتقسيم الأسماء المركّبة (PersonName القاعدة ٢) — تسجيل بلا كلفة، البناء عند القراءة
            PersonNameTree.update(allMembers)
            // آباء «من العائلة» في مربّع الزوجة/الأم = رجال شجرة العائلة فقط (طلب المالك ٢٠٢٦-١١-١٢)
            WifeCandidateRules.familyMemberIds = Set(allMembers.lazy.map(\.id))
        }
    }

    /// O(1) member lookup by ID — use instead of allMembers.first(where:).
    /// الـ dict يُعاد بناؤه فقط عند أول قراءة بعد التعديل (lazy rebuild) —
    /// يمنع التهنيق عند تعديلات متتالية في حلقة (مثلاً sortOrder loop).
    private var _memberByIdCache: [UUID: FamilyMember] = [:]
    private var _memberByIdDirty: Bool = false

    var _memberById: [UUID: FamilyMember] {
        if _memberByIdDirty {
            _memberByIdCache = Dictionary(uniqueKeysWithValues: allMembers.map { ($0.id, $0) })
            _memberByIdDirty = false
        }
        return _memberByIdCache
    }

    func member(byId id: UUID) -> FamilyMember? { _memberById[id] }
    
    @Published var currentMemberChildren: [FamilyMember] = []
    /// عائلة العضو من شجرة النساء (الأم + الزوجة + الأبناء) — عرض فقط.
    @Published var currentMemberWomenFamily: [WomenFamilyEntry] = []
    /// عقدة العضو في شجرة النساء حين يكون مكانه هناك لا في شجرة العائلة (ابن البنت، M1): أبوه `parentId` وأمّه
    /// `motherId` منها — `profiles.mother_id` لا يحمل أمّاً من شجرة النساء. nil = نسخته العادية أو لا عقدة
    @Published var currentMemberWomenPlace: WomanMember?
    @Published var activePath: [UUID] = []
    @Published var isLoading: Bool = false
    @Published var errorMessage: String?
    /// سبب فشل آخر `deleteMember` من السيرفر (hint، وإلا code) — لمن يحتاج رسالة خاصة (مربّع حذف المكرر)
    private(set) var lastDeleteFailure: String?
    /// آخر «إضافة ابن» من العضو دخلت الشجرة مباشرة (لا طلب) — قرار المالك ٢٠٢٦-١٠-٢٧
    var lastChildAddWasDirect = false

    /// يصير true إذا فشل تحميل الأعضاء ولا توجد بيانات محلية (للشاشات تعرض حالة خطأ + إعادة محاولة)
    @Published var membersLoadFailed: Bool = false

    /// يزداد عند كل تحديث للأعضاء (حذف، تعديل، إضافة) لإعادة بناء الشجرة
    @Published var membersVersion: Int = 0

    // Fetch throttle
    private let throttler = FetchThrottler()

    /// Debounce لحفظ الكاش — يجمّع التعديلات المتتالية في حفظ واحد
    /// يحل مشكلة 14+ حفظ متلاحق للأعضاء (1.4MB كل مرة) خلال جلسة قصيرة
    private var cacheMembersSaveTask: Task<Void, Never>?

    private func scheduleMembersCacheSave() {
        cacheMembersSaveTask?.cancel()
        cacheMembersSaveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000) // 2 ثانية
            guard !Task.isCancelled, let self else { return }
            // النسخة تحمل دور المشاهد الذي جُلبت به؛ دور غير معروف أو قائمة بدور سابق = لا حفظ (`MembersCopyGuard`)
            guard let role = self.copyGuard.saveRole else { return }
            CacheManager.shared.save(self.allMembers, for: .members, in: self.cacheSession, viewerRole: role)
        }
    }

    // MARK: - النسخة المحفوظة ودور المشاهد (٢٠٢٦-١٢-٠١)

    /// دور القائمة الظاهرة مقابل دور المشاهد من الخادم، ومهل إعادة الجلب بعد عرض النسخة المحفوظة
    private var copyGuard = MembersCopyGuard()
    private var membersRetryTask: Task<Void, Never>?
    private var viewerRoleWatch: AnyCancellable?

    /// عرف الخادم دور المشاهد: نسخة ظاهرة بدور آخر تسقط من الذاكرة والقرص ثم تُجلب القائمة من جديد
    @discardableResult
    private func viewerRoleConfirmed(_ role: String) -> MembersCopyGuard.RoleChange {
        let change = copyGuard.roleConfirmed(role)
        switch change {
        case .none:
            return change
        case .dropSavedCopy:
            Log.info("[Members] النسخة المحفوظة بدور آخر — تسقط وتُجلب القائمة من جديد")
            cacheMembersSaveTask?.cancel()
            membersRetryTask?.cancel()
            CacheManager.shared.remove(.members, in: cacheSession)
            allMembers = []
            membersVersion += 1
        case .refetch:
            Log.info("[Members] تغيّر دور المشاهد — تُحذف النسخة المحفوظة وتُجلب القائمة بالدور الجديد")
            cacheMembersSaveTask?.cancel()
            CacheManager.shared.remove(.members, in: cacheSession)
        }
        Task { [weak self] in await self?.fetchAllMembers(force: true) }
        return change
    }

    /// فشل الجلب والنسخة المحفوظة ظاهرة: إعادة تلقائية ٥ث، ١٥ث، ٦٠ث، ثم كل ٥ دقائق — حتى تصل قائمة الخادم أو تتغيّر الجلسة
    private func scheduleMembersRetry() {
        guard copyGuard.retriesAfterFailure else { return }
        membersRetryTask?.cancel()
        let delay = copyGuard.nextRetryDelay()
        Log.info("[Members] النسخة المحفوظة ظاهرة والجلب لم ينجح — إعادة بعد \(Int(delay)) ث")
        let session = cacheSession
        membersRetryTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard !Task.isCancelled, CacheManager.shared.isCurrent(session), let self,
                  self.copyGuard.retriesAfterFailure else { return }
            await self.fetchAllMembers(force: true)
        }
    }
    
    // MARK: - Dependencies
    
    weak var authVM: AuthViewModel?
    weak var notificationVM: NotificationViewModel?
    
    func configure(authVM: AuthViewModel, notificationVM: NotificationViewModel) {
        self.authVM = authVM
        self.notificationVM = notificationVM
        // دور المشاهد من فحص الملف (الخادم) — لهذا الملف فقط
        viewerRoleWatch = authVM.$serverViewerRole
            .compactMap { $0 }
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self, weak authVM] confirmed in
                guard let self, confirmed.profileId == authVM?.currentUser?.id else { return }
                self.viewerRoleConfirmed(confirmed.role)
            }
    }
    
    // MARK: - Private Helpers

    private var currentUser: FamilyMember? { authVM?.currentUser }
    private var canModerate: Bool { authVM?.canModerate ?? false }

    /// يُرجع حقول التتبع الإداري (updated_by + updated_at) إذا كان المدير يعدل بيانات عضو آخر
    private func adminAuditFields(for memberId: UUID) -> [String: AnyEncodable] {
        guard canModerate, let adminId = currentUser?.id, adminId != memberId else { return [:] }
        return [
            "updated_by": AnyEncodable(adminId.uuidString),
            "updated_at": AnyEncodable(DateParsing.isoString(Date()))
        ]
    }

    /// Broadcasts an admin-edit notification with structured `details` payload.
    /// - Skips when the editor is editing their own profile (not an admin action).
    /// - Filters out fields where `before == after` (no real change).
    /// - Returns silently if no real changes remain.
    private func notifyAdminsOfMemberEdit(
        memberId: UUID,
        kind: String,
        title: String,
        body: String,
        changes: [AppNotification.NotificationDetails.ChangeEntry]
    ) async {
        guard memberId != currentUser?.id else { return }
        let real = changes.filter { ($0.before ?? "") != ($0.after ?? "") }
        guard !real.isEmpty else { return }
        // نستخدم push + in-app: المدراء يحصلون على إشعار خارجي + داخلي بالتعديل
        await notificationVM?.notifyAdminsWithChangesAndPush(
            title: title,
            body: body,
            kind: kind,
            changes: real,
            subjectMemberId: memberId
        )
    }

    /// Builds a short "<title> for «<member>»" body string for admin-edit notifications.
    private func adminEditBody(verb: String, memberId: UUID) -> String {
        let name = _memberById[memberId]?.firstName ?? L10n.t("عضو", "member")
        return L10n.t("\(verb) للعضو «\(name)»", "\(verb) for «\(name)»")
    }
    
    // lowercase لمطابقة auth.uid()::text في سياسات RLS (التسجيل يستخدمها أصلاً)
    func getSafeMemberName(for memberId: UUID) -> String {
        return memberId.uuidString.lowercased()
    }

    // MARK: - Phone Duplicate Check

    /// يتحقق إذا الرقم مستخدم من عضو ثاني (يتجاهل العضو الحالي)
    func isPhoneDuplicate(_ phone: String, excludingMemberId: UUID? = nil) -> (isDuplicate: Bool, existingMember: FamilyMember?) {
        guard !phone.isEmpty else { return (false, nil) }
        let inputDigits = phone.filter(\.isNumber)
        let inputSuffix = String(inputDigits.suffix(8))
        guard inputSuffix.count >= 8 else { return (false, nil) }

        let match = allMembers.first { member in
            guard member.id != excludingMemberId else { return false }
            guard let memberPhone = member.phoneNumber, !memberPhone.isEmpty else { return false }
            let memberDigits = memberPhone.filter(\.isNumber)
            let memberSuffix = String(memberDigits.suffix(8))
            return memberSuffix == inputSuffix
        }
        return (match != nil, match)
    }

    /// يرجع كل مجموعات الأرقام المكررة: [[عضو1, عضو2], [عضو3, عضو4]]
    var duplicatePhoneGroups: [[FamilyMember]] {
        var phoneMap: [String: [FamilyMember]] = [:]
        for member in allMembers {
            guard let phone = member.phoneNumber, !phone.isEmpty else { continue }
            let digits = phone.filter(\.isNumber)
            let suffix = String(digits.suffix(8))
            guard suffix.count >= 8 else { continue }
            phoneMap[suffix, default: []].append(member)
        }
        return phoneMap.values.filter { $0.count > 1 }.sorted { $0[0].fullName < $1[0].fullName }
    }

    /// يمسح رقم الهاتف من عضو معين (profiles + auth.users)
    func clearPhoneNumber(for memberId: UUID) async -> Bool {
        await clearMemberPhone(memberId: memberId)
    }
    
    private func storagePath(fromPublicURL urlString: String, bucket: String) -> String? {
        guard let url = URL(string: urlString) else { return nil }
        let marker = "/storage/v1/object/public/\(bucket)/"
        guard let range = url.path.range(of: marker) else { return nil }
        return String(url.path[range.upperBound...])
    }
    
    // MARK: - Local State Updates

    /// تحديث بيانات عضو محلياً (deceased, birthDate, deathDate) بدون حفظ في السيرفر
    func updateMemberLocally(memberId: UUID, isDeceased: Bool, birthDate: String?, deathDate: String?) {
        guard let idx = allMembers.firstIndex(where: { $0.id == memberId }) else { return }
        allMembers[idx].isDeceased = isDeceased
        allMembers[idx].birthDate = birthDate
        allMembers[idx].deathDate = deathDate
        membersVersion += 1
    }

    // MARK: - Single Member Update

    /// تحديث أو إضافة عضو واحد محلياً بدون إعادة تحميل الكل
    func upsertMemberLocally(_ member: FamilyMember) {
        if let idx = allMembers.firstIndex(where: { $0.id == member.id }) {
            allMembers[idx] = member
        } else {
            allMembers.append(member)
        }
        membersVersion += 1
        scheduleMembersCacheSave()

        // تحديث currentUser إذا هو نفسه
        if member.id == currentUser?.id {
            authVM?.currentUser = member
        }
    }

    /// جلب عضو واحد من السيرفر وتحديثه محلياً
    func fetchSingleMember(id: UUID) async {
        guard NetworkMonitor.shared.isConnected else { return }
        do {
            let response = try await supabase
                .from("members_masked") // الهاتف المخفي يُفرَّغ من السيرفر
                .select()
                .eq("id", value: id.uuidString)
                .single()
                .execute()

            let member = try JSONDecoder().decode(FamilyMember.self, from: response.data)
            upsertMemberLocally(member)
        } catch {
            Log.fetchError("[Members] خطأ جلب عضو واحد (\(id.uuidString.prefix(8)))", error)
        }
    }

    // MARK: - Live Changes

    /// تحديث حيّ (طلب المالك ٢٠٢٦-١١-١٢ «سرّع السيرفر»): يجلب من تغيّروا فقط من `members_masked` (لا القائمة كلها)،
    /// ويدمج ما تغيّر فعلاً (`FamilyMember ==` لا يشمل «آخر نشاط» — فتنقّل الأعضاء بين الشاشات لا يحرّك شيئاً)
    func applyLiveMemberChanges(updated: Set<UUID>, deleted: Set<UUID>) async {
        // القائمة لم تُحمَّل بعد، أو دفعة كبيرة جداً (تعديل جماعي) — جلب القائمة كلها أبسط
        guard !allMembers.isEmpty, updated.count <= 200 else {
            await fetchAllMembers(force: false)
            return
        }
        var list = allMembers
        var changed = false
        if !deleted.isEmpty {
            let before = list.count
            list.removeAll { deleted.contains($0.id) }
            changed = list.count != before
        }
        let ids = updated.subtracting(deleted)
        if !ids.isEmpty, NetworkMonitor.shared.isConnected {
            do {
                let response = try await supabase
                    .from("members_masked")   // الإخفاء من السيرفر كما في جلب القائمة
                    .select()
                    .in("id", values: ids.map(\.uuidString))
                    .execute()
                let rows = try JSONDecoder().decode([FamilyMember].self, from: response.data)
                guard CacheManager.shared.isCurrent(cacheSession), !Task.isCancelled else { return }
                // القائمة قد تتغيّر أثناء الجلب (جلب كامل مثلاً) — الدمج على آخر نسخة
                list = allMembers.filter { !deleted.contains($0.id) }
                changed = list.count != allMembers.count
                var position = Dictionary(list.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })
                for member in rows {
                    if let i = position[member.id] {
                        if list[i] != member { list[i] = member; changed = true }
                    } else {
                        list.append(member)
                        position[member.id] = list.count - 1
                        changed = true
                    }
                }
                if let userId = currentUser?.id, let me = rows.first(where: { $0.id == userId }), me != currentUser {
                    authVM?.currentUser = me
                }
                // صفّ المشاهد من الخادم يحمل دوره الحالي — تغيّر = النسخة المحفوظة بالدور السابق تُحذف وتُجلب القائمة
                if let userId = currentUser?.id, let me = rows.first(where: { $0.id == userId }),
                   viewerRoleConfirmed(me.role.rawValue) == .dropSavedCopy {
                    return   // النسخة سقطت من الذاكرة — لا دمج فوقها، والجلب الكامل جارٍ
                }
            } catch {
                if ErrorHelper.isCancellation(error) { return }
                Log.fetchError("[Members] خطأ جلب الأعضاء المتغيّرين (\(ids.count))", error)
                // الحذف يُطبَّق ولو فشل الجلب؛ المتغيّرون يصلون مع الجلب الكامل التالي
                list = allMembers.filter { !deleted.contains($0.id) }
                changed = list.count != allMembers.count
            }
        }
        Log.info("[Members] تحديث حيّ: \(ids.count) متغيّر · \(deleted.count) محذوف · تغيّر في القائمة: \(changed)")
        guard changed else { return }
        allMembers = list
        membersVersion += 1
        scheduleMembersCacheSave()
    }

    // MARK: - Fetch Members

    /// فكّ ردّ الأعضاء على خيط خلفي
    nonisolated private static func decodeMembers(_ data: Data) async throws -> [FamilyMember] {
        try await Task.detached(priority: .userInitiated) {
            try JSONDecoder().decode([FamilyMember].self, from: data)
        }.value
    }

    func fetchAllMembers(force: Bool = false) async {
        // تحميل من الكاش أولاً إذا لا توجد بيانات (في background لتجنب تجميد الواجهة) — بدور المشاهد الذي حُفظت به:
        // نسخة بلا دور أو بدور غير الدور الذي أكّده الخادم تُحذف ولا تُعرض (`MembersCopyGuard`)
        if allMembers.isEmpty,
           let saved = await CacheManager.shared.loadTaggedAsync([FamilyMember].self, for: .members, in: cacheSession),
           allMembers.isEmpty {
            switch copyGuard.savedCopyLoaded(role: saved.info?.viewerRole) {
            case .show:
                self.allMembers = saved.value
                self.membersVersion += 1
                Log.info("[Members] تم تحميل \(saved.value.count) عضو من الكاش")
            case .discard:
                Log.info("[Members] نسخة محفوظة بلا دور أو بدور آخر — حُذفت ولم تُعرض")
                CacheManager.shared.remove(.members, in: cacheSession)
            }
        }

        // تجنب إعادة التحميل خلال 15 ثانية إلا إذا force
        guard throttler.canFetch(key: "members", interval: 15, force: force) || allMembers.isEmpty else { return }

        // لا نحمل من السيرفر إذا مو متصلين بالنت
        guard NetworkMonitor.shared.isConnected else {
            if allMembers.isEmpty { membersLoadFailed = true }
            scheduleMembersRetry()
            return
        }

        self.activePath = [] // تصفير المسار عند كل تحميل

        do {
            // members_masked لا profiles: العرض يُفرغ الهاتف المخفيّ والبريد على
            // السيرفر (نفس ما يقرأه الأندرويد)، فالإخفاء حقيقي لا تجميلي،
            // والإدارة ترى الكل عبر is_team داخل العرض نفسه.
            let response = try await supabase
                .from("members_masked")
                .select()
                .limit(10000)
                .execute()

            // فكّ ~٣ ميغابايت خارج الخيط الرئيسي (فحص التعليق عند الفتح ٢٠٢٦-١١-٢٨)
            let members = try await Self.decodeMembers(response.data)

            guard CacheManager.shared.isCurrent(cacheSession), !Task.isCancelled else { return }
            self.allMembers = members
            self.membersLoadFailed = false
            self.throttler.didFetch(key: "members")
            self.membersVersion += 1
            // دور المشاهد في الرد نفسه (صفّه) = الدور الذي أخفى به الخادم ما أخفى — تُحفظ النسخة به
            let viewerId = currentUser?.id
            copyGuard.serverListArrived(viewerRole: members.first(where: { $0.id == viewerId })?.role.rawValue)
            membersRetryTask?.cancel()
            membersRetryTask = nil

            // حفظ في الكاش (debounced — يلغي أي حفظ قيد الانتظار)
            scheduleMembersCacheSave()

            // تحديث currentUser إذا تغيرت بياناته (مثلاً: تغيير الاسم من الإدارة)
            if let userId = currentUser?.id,
               let updatedUser = members.first(where: { $0.id == userId }),
               updatedUser != currentUser {
                authVM?.currentUser = updatedUser
                Log.info("[Members] تم تحديث بيانات المستخدم الحالي من الشجرة")
            }
        } catch is CancellationError {
            // طبيعي عند خروج العضو من الشاشة أو الإصدار في الخلفية — ليس crash
            return
        } catch {
            // فلتر URLError "cancelled" من URLSession
            if (error as NSError).code == NSURLErrorCancelled { return }
            if allMembers.isEmpty { membersLoadFailed = true }
            Log.error("خطأ برمجياً في الشجرة: \(error)")
            CrashReporter.log(error, context: "fetchAllMembers")
            // النسخة المحفوظة ظاهرة: تبقى، ويُعاد الجلب بمهلة متزايدة
            scheduleMembersRetry()
        }
    }

    func fetchChildren(for fatherId: UUID) async {
        do {
            // فلاتر السيرفر تطابق المعيار القانوني (FamilyMember.isCountable)
            let response: [FamilyMember] = try await supabase.from("members_masked") // الهاتف المخفي يُفرَّغ من السيرفر
                .select()
                .eq("father_id", value: fatherId)
                .eq("is_hidden_from_tree", value: false)
                .neq("status", value: "frozen")
                .neq("role", value: "pending")
                .order("sort_order", ascending: true)
                .execute()
                .value

            // فلتر إضافي بالعميل لاستبعاد الأسماء الفارغة (يدخل ضمن isCountable)
            self.currentMemberChildren = response.filter(\.isCountable).sortedForDisplay()
        } catch {
            Log.fetchError("خطأ في جلب الأبناء", error)
        }
        // بالإضافة: عائلة العضو من شجرة النساء (نفس العائلة الظاهرة على الويب)
        await fetchWomenFamily(for: fatherId)
    }

    /// جلب عائلة العضو من شجرة النساء (women_members): الأم + الزوجة + الأبناء.
    /// عقدة الذكر تحمل نفس معرّف profiles، فالأبناء parent_id==id، الزوجة husband_id==id،
    /// والأم = العضو الذي معرّفه == mother_id لعقدة المستخدم. عرض فقط في الآيفون.
    func fetchWomenFamily(for userId: UUID) async {
        let uid = userId.uuidString
        do {
            // العقدة والأقارب يُجلبان معاً — كانا متسلسلين فيتضاعف الانتظار
            // عقدته: بنفس معرّف ملفه، أو — لابن البنت — عقدة جديدة مربوطة بحسابه (`linked_user_id`)؛
            // كانت تُطلب بالمعرّف وحده فلا تظهر أمّه المعتمدة ويُسأل عنها مرة ثانية (٢٠٢٦-١١-٢٥)
            async let selfTask: [WomanMember] = supabase.from("women_members")
                .select().or("id.eq.\(uid),linked_user_id.eq.\(uid)").limit(2).execute().value
            // بلا استبعاد المخفيّين: الإخفاء يخصّ الشجرة العامة فقط — «عائلتي»
            // هي سجلّ صاحبها، والزوجة المخفية لازم تبقى ظاهرة له ليعدّلها.
            async let relatedTask: [WomanMember] = supabase.from("women_members")
                .select()
                .or("parent_id.eq.\(uid),husband_id.eq.\(uid)")
                .eq("is_web_only", value: false)   // «الموقع فقط» لا تظهر هنا
                .order("sort_order", ascending: true)
                .execute().value

            var selfRows = try await selfTask
            var related = try await relatedTask
            // بلا أي عقدة (ابن بنت لم تُربط عقدته بحسابه): عقدته من صفّه في `daughter_son_lineage` (يقرأ صفّه هو،
            // والإدارة الكل) — نداء إضافي لهذه الحالة وحدها، لا لكل رجل
            if selfRows.isEmpty,
               let lineageNode = await Self.lineageWomenNodeId(for: userId),
               let rows: [WomanMember] = try? await supabase.from("women_members")
                   .select().eq("id", value: lineageNode.uuidString).limit(1).execute().value {
                selfRows += rows
            }
            // مكانه في شجرة النساء (ابن البنت): عقدة غير نسخته بمعرّفه — أمّه وأبوه منها
            let place = selfRows.first { $0.id != userId }
            let node = selfRows.first { $0.id == userId } ?? selfRows.first
            var nodeIds: Set<UUID> = [userId]
            if let node, node.id != userId {
                nodeIds.insert(node.id)
                let more: [WomanMember] = try await supabase.from("women_members")
                    .select()
                    .or("parent_id.eq.\(node.id.uuidString),husband_id.eq.\(node.id.uuidString)")
                    .eq("is_web_only", value: false)
                    .order("sort_order", ascending: true)
                    .execute().value
                let known = Set(related.map(\.id))
                related += more.filter { !known.contains($0.id) }
            }
            let motherId = node?.motherId ?? place?.motherId

            func named(_ m: WomanMember) -> Bool {
                !m.firstName.trimmingCharacters(in: .whitespaces).isEmpty
            }

            var entries: [WomenFamilyEntry] = []

            // 3) الأم أولاً
            if let motherId {
                let momRows: [WomanMember] = try await supabase.from("women_members")
                    .select().eq("id", value: motherId.uuidString).limit(1).execute().value
                if let mom = momRows.first, named(mom) {
                    entries.append(WomenFamilyEntry(member: mom, role: .mother))
                }
            }
            // 4) الزوجة/الزوجات
            for w in related where w.husbandId.map(nodeIds.contains) == true && named(w) {
                entries.append(WomenFamilyEntry(member: w, role: .wife))
            }
            // 5) الأبناء
            for c in related where c.parentId.map(nodeIds.contains) == true && named(c) {
                entries.append(WomenFamilyEntry(member: c, role: .child))
            }
            self.currentMemberWomenFamily = entries
            if userId == currentUser?.id {
                // عقدة ابن/بنت البنت بمعرّف ملفه (منذ B1): نسختها بمعرّفه لها أب وملفه بلا أب
                let spot = place ?? node
                let placed = MotherPickRules.isPlacedInWomenTree(accountId: userId, nodeId: spot?.id,
                                                                 nodeParentId: spot?.parentId,
                                                                 profileFatherId: currentUser?.fatherId)
                self.currentMemberWomenPlace = placed ? spot : nil
            }
        } catch {
            // تعثّر الجلب (شبكة، إلغاء أثناء السحب للتحديث) لا يمسح ما يظهر — كان يُفرّغ «عائلتي»
            // فتختفي الأم والزوجة والبنات (بلاغ المالك ٢٠٢٦-١٠-٣١)
            Log.warning("[Women] تعذّر جلب عائلة شجرة النساء: \(error.localizedDescription)")
        }
    }

    /// عقدة ابن البنت من صفّه في `daughter_son_lineage` — nil = ليس ابن بنت أو تعذّرت القراءة
    private static func lineageWomenNodeId(for profileId: UUID) async -> UUID? {
        struct Row: Decodable { let women_node_id: UUID? }
        let rows: [Row]? = try? await SupabaseConfig.client.from("daughter_son_lineage")
            .select("women_node_id").eq("profile_id", value: profileId.uuidString).limit(1).execute().value
        return rows?.first?.women_node_id ?? nil
    }

    /// إضافة ابن/ابنة للعائلة عبر RPC add_family_child مع توجيه حسب الجنس:
    /// أنثى → شجرة النساء فقط، ذكر → الشجرة العامة (وينعكس تلقائياً للنساء).
    @discardableResult
    func addFamilyChild(parentId: UUID, name: String, gender: String,
                        birthDate: Date?, isDeceased: Bool, deathDate: Date?,
                        parentFullName: String) async -> UUID? {
        guard NetworkMonitor.shared.requireOnline() else { return nil }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        do {
            let newId = try await rpcAddFamilyChild(parentId: parentId, name: trimmed, gender: gender,
                                                    birth: birthDate.map { DateHelper.format($0) },
                                                    isDeceased: isDeceased,
                                                    death: (isDeceased ? deathDate : nil).map { DateHelper.format($0) },
                                                    parentFullName: parentFullName)
            Log.info("[Family] إضافة \(gender == "female" ? "ابنة" : "ابن"): \(trimmed)")
            await fetchChildren(for: parentId)   // يُنعش الشجرة العامة + شجرة النساء
            return newId
        } catch {
            self.errorMessage = L10n.t("تعذّر إضافة الفرد.", "Failed to add member.")
            Log.error("[Family] خطأ إضافة ابن: \(error.localizedDescription)")
            return nil
        }
    }

    /// add_family_child — الأنثى لشجرة النساء، والذكر للشجرة العامة (مفعّل للإدارة، ولابن العضو نفسه).
    private func rpcAddFamilyChild(parentId: UUID, name: String, gender: String, birth: String?,
                                   isDeceased: Bool, death: String?, parentFullName: String) async throws -> UUID {
        struct Params: Encodable {
            let p_parent_id: String
            let p_name: String
            let p_gender: String
            let p_birth: String?
            let p_deceased: Bool
            let p_death: String?
            let p_sort: Int
            let p_parent_full_name: String

            enum CodingKeys: String, CodingKey {
                case p_parent_id, p_name, p_gender, p_birth
                case p_deceased, p_death, p_sort, p_parent_full_name
            }
            // null صريحة للمفاتيح الفارغة — وإلا نقص توقيع الدالة على السيرفر
            func encode(to encoder: Encoder) throws {
                var c = encoder.container(keyedBy: CodingKeys.self)
                try c.encode(p_parent_id, forKey: .p_parent_id)
                try c.encode(p_name, forKey: .p_name)
                try c.encode(p_gender, forKey: .p_gender)
                try c.encode(p_birth, forKey: .p_birth)
                try c.encode(p_deceased, forKey: .p_deceased)
                try c.encode(p_death, forKey: .p_death)
                try c.encode(p_sort, forKey: .p_sort)
                try c.encode(p_parent_full_name, forKey: .p_parent_full_name)
            }
        }
        let params = Params(p_parent_id: parentId.uuidString, p_name: name, p_gender: gender, p_birth: birth,
                            p_deceased: isDeceased, p_death: death, p_sort: 0, p_parent_full_name: parentFullName)
        return try await supabase.rpc("add_family_child", params: params).execute().value
    }

    // MARK: - عائلة المستخدم نفسه (شجرة النساء عبر RPCs السيرفر)

    /// آخر إضافة قريبة ذاتية (زوجة/أم) أُرسلت للإدارة بدل الكتابة — السيرفر رجّع NULL (٢٠٢٦-١٠-٢٩)
    private(set) var lastSelfRelativeAwaitingApproval = false

    /// إضافة زوجة للمستخدم نفسه (RPC add_self_wife). true مع `lastSelfRelativeAwaitingApproval` = أُرسلت للإدارة.
    @discardableResult
    func addSelfWife(name: String, hidden: Bool = false) async -> Bool {
        lastSelfRelativeAwaitingApproval = false
        guard NetworkMonitor.shared.requireOnline(), let uid = currentUser?.id else { return false }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        do {
            let id = try await WomenStore.addSelfWife(name: trimmed, hidden: hidden)
            lastSelfRelativeAwaitingApproval = id == nil
            await fetchWomenFamily(for: uid); return true
        } catch {
            self.errorMessage = ErrorHelper.requestMessage(error) ?? L10n.t("تعذّر إضافة الزوجة.", "Failed to add wife.")
            Log.error("[Women] addSelfWife: \(error.localizedDescription)"); return false
        }
    }

    /// إخفاء/إظهار زوجة العضو في الشجرة — الإخفاء يمنع ظهورها لأي أحد.
    /// إخفاء زوجته أو ابنته من شجرة النساء أو إظهارها (طلب المالك ٢٠٢٦-١١-١٢، «تعديل الملف الشخصي») —
    /// `set_self_woman_hidden`: السيرفر يتحقق أنها زوجته أو ابنته، ويختم من أخفاها، ويُشعر الإدارة
    func setSelfWomanHidden(womanId: UUID, hidden: Bool) async -> Bool {
        guard NetworkMonitor.shared.requireOnline(), let uid = currentUser?.id else { return false }
        struct P: Encodable { let p_woman_id: String; let p_hidden: Bool }
        do {
            _ = try await supabase.rpc("set_self_woman_hidden",
                                       params: P(p_woman_id: womanId.uuidString, p_hidden: hidden)).execute()
            await fetchWomenFamily(for: uid)
            return true
        } catch {
            let raw = "\(error)"
            self.errorMessage = raw.contains("has_account") || raw.contains("hidden_by_herself")
                ? L10n.t("لزوجتك حساب، وهي تقرر ظهورها من حسابها.", "Your wife has her own account and decides her visibility.")
                : L10n.t("تعذّر تغيير الظهور، حاول مرة أخرى.", "Couldn't change visibility. Try again.")
            Log.error("[Women] setSelfWomanHidden: \(error.localizedDescription)")
            return false
        }
    }

    func setSelfWifeHidden(wifeId: UUID, hidden: Bool) async -> Bool {
        guard NetworkMonitor.shared.requireOnline(), let uid = currentUser?.id else { return false }
        struct P: Encodable { let p_wife_id: String; let p_hidden: Bool }
        do {
            _ = try await supabase.rpc("set_self_wife_hidden",
                                       params: P(p_wife_id: wifeId.uuidString, p_hidden: hidden)).execute()
            await fetchWomenFamily(for: uid); return true
        } catch {
            self.errorMessage = L10n.t("تعذّر تغيير الإخفاء.", "Failed to change visibility.")
            Log.error("[Women] setSelfWifeHidden: \(error.localizedDescription)"); return false
        }
    }

    /// ربط أنثى موجودة (غير مرتبطة بزوج) كزوجة للمستخدم نفسه (RPC set_self_wife).
    /// يعمل لأي دور — الدالة SECURITY DEFINER مقيّدة على عقدة المستخدم.
    @discardableResult
    func setSelfWife(wifeId: UUID) async -> Bool {
        guard NetworkMonitor.shared.requireOnline(), let uid = currentUser?.id else { return false }
        struct P: Encodable { let p_wife_id: String }
        do {
            _ = try await supabase.rpc("set_self_wife", params: P(p_wife_id: wifeId.uuidString)).execute()
            await fetchWomenFamily(for: uid); return true
        } catch {
            self.errorMessage = L10n.t("تعذّر ربط الزوجة.", "Failed to link wife.")
            Log.error("[Women] setSelfWife: \(error.localizedDescription)"); return false
        }
    }

    /// حذف/فكّ زوجة المستخدم نفسه (RPC remove_self_wife) — يعمل لأي دور.
    /// يفكّ الارتباط، ويحذف الصف فقط إذا كانت زوجة بالاسم بلا روابط أخرى.
    /// غير الإدارة (٢٠٢٦-١١-١٣): لا حذف — طلب «طلب حذف من الشجرة» للمالك والمدير (`requested`)
    @discardableResult
    func removeSelfWife(wifeId: UUID) async -> SelfChildRemoval {
        guard NetworkMonitor.shared.requireOnline(), let uid = currentUser?.id else { return .failed }
        struct P: Encodable { let p_wife_id: String }
        do {
            let data = try await supabase.rpc("remove_self_wife", params: P(p_wife_id: wifeId.uuidString)).execute().data
            if Self.removalRequested(data) { return .requested }
            await fetchWomenFamily(for: uid); return .deleted
        } catch {
            self.errorMessage = AuthViewModel.serverMessage(error, fallback: L10n.t("تعذّر حذف الزوجة.", "Failed to remove wife."))
            Log.error("[Women] removeSelfWife: \(error.localizedDescription)"); return .failed
        }
    }

    /// ردّ `remove_self_*` (jsonb منذ ٢٠٢٦-١١-١٣): `{requested: true}` = أُرسل طلباً للإدارة ولم يُحذف شيء
    nonisolated private struct SelfRemoveResponse: Decodable { let requested: Bool? }

    nonisolated private static func removalRequested(_ data: Data) -> Bool {
        (try? JSONDecoder().decode(SelfRemoveResponse.self, from: data))?.requested == true
    }

    /// تحديث عائلة العضو — تسري على أبنائه وأحفاده لأن العائلة صفة نسب
    /// تُورَّث، لا اختياراً فردياً لكل ابن على حدة.
    /// - Returns: عدد الأفراد الذين تغيّرت عائلتهم (العضو + ذريّته).
    @discardableResult
    func updateFamilyName(memberId: UUID, familyName: String) async -> Bool {
        guard NetworkMonitor.shared.requireOnline() else { return false }
        let trimmed = familyName.trimmingCharacters(in: .whitespacesAndNewlines)
        struct P: Encodable { let p_member_id: String; let p_family: String }
        do {
            let affected: Int = try await supabase
                .rpc("set_family_name_cascade",
                     params: P(p_member_id: memberId.uuidString, p_family: trimmed))
                .execute().value
            await fetchAllMembers(force: true)
            Log.info("[Family] عائلة «\(trimmed)» سرت على \(affected) فرد")
            return true
        } catch {
            let detail = error.localizedDescription
            self.errorMessage = L10n.t("تعذّر حفظ العائلة. \(detail)",
                                       "Failed to save family. \(detail)")
            Log.error("[Family] updateFamilyName: \(detail)")
            return false
        }
    }

    // MARK: - بنات «عائلتي» (self-service للأب نفسه — RPCs مقيّدة على النفس)

    /// تعديل بيانات ابنة للمستخدم نفسه (RPC update_self_woman_child).
    @discardableResult
    func updateSelfWomanChild(id: UUID, firstName: String, fullName: String? = nil, birthDate: Date?,
                              isDeceased: Bool, deathDate: Date?) async -> Bool {
        guard NetworkMonitor.shared.requireOnline(), let uid = currentUser?.id else { return false }
        // ترميز صريح: Swift يحذف المفاتيح الاختيارية الفارغة (encodeIfPresent)،
        // فيصل الطلب بأربعة معاملات وتفشل PostgREST في إيجاد الدالة.
        // هنا نكتب null صراحةً فيبقى التوقيع كاملاً.
        struct P: Encodable {
            let p_child_id: String; let p_first_name: String; let p_full_name: String
            let p_birth: String?; let p_deceased: Bool; let p_death: String?

            enum CodingKeys: String, CodingKey {
                case p_child_id, p_first_name, p_full_name, p_birth, p_deceased, p_death
            }
            func encode(to encoder: Encoder) throws {
                var c = encoder.container(keyedBy: CodingKeys.self)
                try c.encode(p_child_id, forKey: .p_child_id)
                try c.encode(p_first_name, forKey: .p_first_name)
                try c.encode(p_full_name, forKey: .p_full_name)
                try c.encode(p_birth, forKey: .p_birth)
                try c.encode(p_deceased, forKey: .p_deceased)
                try c.encode(p_death, forKey: .p_death)
            }
        }
        let params = P(
            p_child_id: id.uuidString,
            p_first_name: firstName,
            // الاسم الكامل «اسمها + اسم أبيها» — كان يُرسل الاسم الأول وحده فيقصّ اسم البنت (أفنان، ٢٠٢٦-١١-٢٨)
            p_full_name: (fullName?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? firstName,
            p_birth: birthDate.map { DateHelper.format($0) },
            p_deceased: isDeceased,
            p_death: (isDeceased ? deathDate : nil).map { DateHelper.format($0) }
        )
        do {
            _ = try await supabase.rpc("update_self_woman_child", params: params).execute()
            await fetchWomenFamily(for: uid); return true
        } catch {
            // نعرض سبب الخادم الحقيقي — النص العام كان يخفي علّة الفشل
            let detail = error.localizedDescription
            self.errorMessage = "\(error)".contains("has_account")
                ? Self.childHasAccountMessage(female: true)
                : L10n.t("تعذّر تعديل الابنة. \(detail)", "Failed to update daughter. \(detail)")
            Log.error("[Women] updateSelfWomanChild: \(detail)"); return false
        }
    }

    /// حذف ابنة للمستخدم نفسه (RPC remove_self_woman_child) — لغير الإدارة طلب (`requested`)
    @discardableResult
    func removeSelfWomanChild(id: UUID) async -> SelfChildRemoval {
        guard NetworkMonitor.shared.requireOnline(), let uid = currentUser?.id else { return .failed }
        struct P: Encodable { let p_child_id: String }
        do {
            let data = try await supabase.rpc("remove_self_woman_child", params: P(p_child_id: id.uuidString)).execute().data
            if Self.removalRequested(data) { return .requested }
            await fetchWomenFamily(for: uid); return .deleted
        } catch {
            self.errorMessage = AuthViewModel.serverMessage(error, fallback: L10n.t("تعذّر حذف الابنة.", "Failed to remove daughter."))
            Log.error("[Women] removeSelfWomanChild: \(error.localizedDescription)"); return .failed
        }
    }

    /// نتيجة حذف ابن المستخدم نفسه — `serverMissing` = الدالة لم تُرفع للسيرفر بعد
    /// (المالك والمدير يرجعان لمسار الحذف المباشر القديم، والعضو يرى «تحتاج تحديث السيرفر»)
    /// `requested` = غير الإدارة: أُرسل «طلب حذف من الشجرة» ولم يُحذف شيء (٢٠٢٦-١١-١٣)
    enum SelfChildRemoval { case deleted, requested, failed, serverMissing }

    /// حذف ابن أضافه المستخدم بالخطأ (RPC remove_self_child — طلب المالك ٢٠٢٦-١٠-١٦ «حط زر حذف للكل»).
    /// لكل عضو مفعّل، لأبنائه هو فقط، بلا حساب دخول، والمتوفى للمالك والمدير. السيرفر يحذف معه طلب
    /// «إضافة ابن» المعلّق ونسخته في شجرة النساء، ويُشعر المالك والمدراء.
    @discardableResult
    func removeSelfChild(id: UUID) async -> SelfChildRemoval {
        guard NetworkMonitor.shared.requireOnline(), let uid = currentUser?.id else { return .failed }
        struct P: Encodable { let p_child_id: String }
        errorMessage = nil
        do {
            let data = try await supabase.rpc("remove_self_child", params: P(p_child_id: id.uuidString)).execute().data
            // غير الإدارة: طلب للمالك والمدير — الابن يبقى حتى الموافقة
            if Self.removalRequested(data) {
                Log.info("[Family] أُرسل طلب حذف ابن من «عائلتي»: \(id)")
                return .requested
            }
            // إزالة الابن محلياً من الشجرة العامة (مثل deleteMember)
            allMembers.removeAll { $0.id == id }
            membersVersion += 1
            scheduleMembersCacheSave()
            Log.info("[Family] حذف ابن من «عائلتي»: \(id)")
            // fetchChildren يُنعش الأبناء ثم عائلة شجرة النساء (fetchWomenFamily) معاً
            await fetchChildren(for: uid)
            return .deleted
        } catch {
            let pg = error as? PostgrestError
            let raw = ErrorHelper.description(error)
            Log.error("[Family] removeSelfChild: \(raw)")
            if pg?.code == "PGRST202" || raw.localizedCaseInsensitiveContains("could not find the function") {
                errorMessage = L10n.t("هذه الميزة تحتاج تحديث السيرفر", "This feature needs a server update")
                return .serverMissing
            }
            // بلا اتصال · حدّ الطلبات (طلب الحذف لغير الإدارة) بنصّ السيرفر، وإلا رسالة الـ hint
            errorMessage = ErrorHelper.requestMessage(error)
                ?? Self.removeSelfChildMessage(hint: pg?.hint, serverMessage: pg?.message,
                                               canDeleteMembers: authVM?.canDeleteMembers == true)
            return .failed
        }
    }

    /// رسائل رفض add_family_child لابن العضو حسب `hint` (`20261105110000_self_child_checks`)
    private static func selfChildAddMessage(hint: String?) -> String {
        switch hint {
        case "child_duplicate":
            return L10n.t("هذا الاسم مسجّل لديك", "This name is already registered under you")
        case "child_birth_future":
            return L10n.t("تاريخ الميلاد في المستقبل", "The birth date is in the future")
        default:
            return L10n.t("تعذّرت إضافة الابن. حاول مرة أخرى.", "Couldn't add the son. Try again.")
        }
    }

    /// الابن/الابنة لها حساب في التطبيق — لا يعدّلها الأب من «عائلتي» (طلب المالك ٢٠٢٦-١١-١٧ «نطوّر صيغة الجملة»)
    static func childHasAccountMessage(female: Bool) -> String {
        female
            ? L10n.t("لابنتك حساب خاص في التطبيق، لذلك تُعدَّل بياناتها من حسابها هي، أو بإرسال «طلب تعديل» إلى الإدارة من صفحتها في الشجرة.",
                     "Your daughter has her own account, so her details are edited from her account, or by sending an edit request to the administration from her page in the tree.")
            : L10n.t("لابنك حساب خاص في التطبيق، لذلك تُعدَّل بياناته من حسابه هو، أو بإرسال «طلب تعديل» إلى الإدارة من صفحته في الشجرة.",
                     "Your son has his own account, so his details are edited from his account, or by sending an edit request to the administration from his page in the tree.")
    }

    /// رسائل رفض remove_self_child بالعربي حسب `hint` — حماية الروابط برسالة السيرفر نفسها (تسمّي الابن والعدد)
    private static func removeSelfChildMessage(hint: String?, serverMessage: String?, canDeleteMembers: Bool) -> String {
        switch hint {
        case "has_account" where canDeleteMembers:
            // المالك والمدير: عضو بحساب دخول يُحذف من صفحته في لوحة الإدارة لا من «عائلتي»
            return L10n.t("لهذا الابن حساب دخول — احذفه من صفحته في لوحة الإدارة",
                          "This son has a login account — delete him from his page in the admin panel")
        case "has_account":
            return L10n.t("لهذا الابن حساب دخول — يحذفه المالك أو المدير",
                          "This son has a login account — the owner or an admin can delete him")
        case "deceased_protected":
            return L10n.t("سجل متوفى — يحذفه المالك أو المدير",
                          "A deceased record — the owner or an admin can delete it")
        case "family_links_protected":
            return serverMessage ?? L10n.t("لا يمكن حذفه — مرتبط به أبناء أو بنات. انقلهم أو افصلهم أولاً.",
                                           "Can't delete — children are linked to him. Move or unlink them first.")
        case "not_your_child":
            return L10n.t("هذا الابن ليس من أبنائك — لا يمكن حذفه من هنا",
                          "This isn't your son — he can't be deleted from here")
        case "not_allowed":
            return L10n.t("حسابك غير مفعّل — لا يمكنك حذف الأبناء الآن",
                          "Your account isn't active — you can't delete children now")
        default:
            return L10n.t("تعذّر حذف الابن. حاول مرة أخرى.", "Couldn't delete the son. Try again.")
        }
    }

    /// ترتيب بنات المستخدم نفسه (RPC reorder_self_women_children).
    func reorderSelfWomenChildren(_ orderedIds: [UUID]) async {
        guard NetworkMonitor.shared.requireOnline(), let uid = currentUser?.id else { return }
        struct P: Encodable { let p_ids: [String] }
        do {
            _ = try await supabase.rpc("reorder_self_women_children", params: P(p_ids: orderedIds.map { $0.uuidString })).execute()
            await fetchWomenFamily(for: uid)
        } catch {
            Log.error("[Women] reorderSelfWomenChildren: \(error.localizedDescription)")
        }
    }

    /// إضافة أمّ جديدة (زوجة للأب) للمستخدم نفسه (RPC add_self_mother).
    @discardableResult
    func addSelfMother(name: String) async -> Bool {
        lastSelfRelativeAwaitingApproval = false
        guard NetworkMonitor.shared.requireOnline(), let uid = currentUser?.id else { return false }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        do {
            let id = try await WomenStore.addSelfMother(name: trimmed)
            lastSelfRelativeAwaitingApproval = id == nil
            await fetchWomenFamily(for: uid); return true
        } catch {
            self.errorMessage = ErrorHelper.requestMessage(error) ?? L10n.t("تعذّر إضافة الأم.", "Failed to add mother.")
            Log.error("[Women] addSelfMother: \(error.localizedDescription)"); return false
        }
    }

    /// اختيار أمّ موجودة من زوجات الأب (RPC set_self_mother؛ nil لإزالة الاختيار).
    @discardableResult
    /// أم ابني/ابنتي (أو أختي) من زوجات أبيه — `set_self_relative_mother` (nil = بلا أم محدّدة)
    func setChildMother(childId: UUID, motherId: UUID?) async -> Bool {
        guard NetworkMonitor.shared.requireOnline(), let uid = currentUser?.id else { return false }
        do {
            _ = try await supabase.rpc("set_self_relative_mother",
                                       params: ["p_child_id": AnyEncodable(childId.uuidString),
                                                "p_mother_id": AnyEncodable(motherId?.uuidString)]).execute()
            await fetchWomenFamily(for: uid)
            await fetchChildren(for: uid)
            return true
        } catch {
            let hint = (error as? PostgrestError)?.hint
            self.errorMessage = hint == "has_account"
                ? L10n.t("له حساب دخول — تحدّد أمه الإدارة.", "Has a login account — an admin sets the mother.")
                : L10n.t("تعذّر تحديد الأم.", "Couldn't set the mother.")
            Log.error("[Women] setChildMother: \(error.localizedDescription)")
            return false
        }
    }

    func setSelfMother(motherId: UUID?) async -> Bool {
        guard NetworkMonitor.shared.requireOnline(), let uid = currentUser?.id else { return false }
        do {
            // نمرّر null صريحًا عند الإزالة — struct المولّد يحذف الحقل عند nil (encodeIfPresent)
            // فيصل الـ RPC بلا وسيط ويفشل، فلا تنحذف الأم. AnyEncodable يُرسل null صريح.
            _ = try await supabase.rpc("set_self_mother",
                                       params: ["p_mother_id": AnyEncodable(motherId?.uuidString)]).execute()
            await fetchWomenFamily(for: uid); return true
        } catch {
            self.errorMessage = L10n.t("تعذّر تعيين الأم.", "Failed to set mother.")
            Log.error("[Women] setSelfMother: \(error.localizedDescription)"); return false
        }
    }

    /// جلب زوجات الأب (للاختيار كأم) — women_members حيث husband_id == عقدة الأب.
    func fetchFatherWives() async -> [WomanMember] {
        guard let uid = currentUser?.id else { return [] }
        do {
            // عقدته بمعرّفه أو مربوطة بحسابه (ابن البنت) — نفس `fetchWomenFamily`
            let selfRows: [WomanMember] = try await supabase.from("women_members")
                .select().or("id.eq.\(uid.uuidString),linked_user_id.eq.\(uid.uuidString)").limit(2).execute().value
            guard let fatherNodeId = (selfRows.first { $0.id == uid } ?? selfRows.first)?.parentId else { return [] }
            let wives: [WomanMember] = try await supabase.from("women_members")
                .select().eq("husband_id", value: fatherNodeId.uuidString)
                .eq("is_web_only", value: false).execute().value
            return wives.filter { !$0.firstName.trimmingCharacters(in: .whitespaces).isEmpty }
        } catch {
            Log.warning("[Women] fetchFatherWives: \(error.localizedDescription)"); return []
        }
    }

    /// تعديل فرد من شجرة النساء (اسم/تاريخ ميلاد/متوفى). للإدارة (owner/admin/monitor)
    /// حسب RLS. يُحدّث الصف ثم يُنعش عائلة المستخدم الحالي.
    @discardableResult
    func updateWomanMember(id: UUID, firstName: String, birthDate: Date?, isDeceased: Bool,
                           deathDate: Date? = nil, gender: String? = nil,
                           fullName: String? = nil) async -> Bool {
        guard NetworkMonitor.shared.requireOnline() else { return false }
        let trimmed = firstName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        // ملاحظة: لا نكتب full_name — فهو يحمل النسب الكامل (الاسم + سلسلة الآباء)
        // وكتابته بالاسم الأول فقط تدمّره. نكتفي بـ first_name (وهو المعروض في التطبيق).
        var payload: [String: AnyEncodable] = [
            "first_name":  AnyEncodable(trimmed),
            "is_deceased": AnyEncodable(isDeceased),
            "birth_date":  AnyEncodable(birthDate.map { DateHelper.format($0) }),  // nil يمسح
            "death_date":  AnyEncodable(isDeceased ? deathDate.map { DateHelper.format($0) } : Optional<String>.none)
        ]
        if let gender { payload["gender"] = AnyEncodable(gender) }
        // النسب الكامل يُكتب فقط إن مرّره المتصل كاملاً (الاسم الأول مستبدَل والسلسلة كما هي)
        if let fullName, !fullName.trimmingCharacters(in: .whitespaces).isEmpty {
            payload["full_name"] = AnyEncodable(fullName.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        do {
            try await supabase.from("women_members")
                .update(payload).eq("id", value: id.uuidString).execute()
            Log.info("[Women] تعديل فرد: \(trimmed)")
            if let uid = currentUser?.id { await fetchWomenFamily(for: uid) }
            return true
        } catch {
            self.errorMessage = L10n.t("تعذّر حفظ التعديل.", "Failed to save changes.")
            Log.error("[Women] خطأ تعديل فرد: \(error.localizedDescription)")
            return false
        }
    }

    /// إعادة ترتيب أبناء شجرة النساء (تحديث sort_order). ترتيب تفاؤلي محلي ثم كتابة.
    func reorderWomenChildren(_ orderedChildren: [WomanMember]) async {
        guard NetworkMonitor.shared.requireOnline() else { return }
        // ترتيب محلي فوري: نعيد بناء القائمة بنفس أدوار الأم/الزوجة ثم الأبناء الجدد
        let others = currentMemberWomenFamily.filter { $0.role != .child }
        let reorderedChildEntries = orderedChildren.map { WomenFamilyEntry(member: $0, role: .child) }
        currentMemberWomenFamily = others + reorderedChildEntries

        do {
            try await WomenStore.reorder(orderedIds: orderedChildren.map { $0.id })
        } catch {
            Log.error("[Women] خطأ ترتيب: \(error.localizedDescription)")
        }
    }

    /// رفع/تحديث صورة فرد من شجرة النساء (bucket avatars). للإدارة حسب RLS.
    @discardableResult
    func updateWomanAvatar(id: UUID, image: UIImage) async -> Bool {
        guard NetworkMonitor.shared.requireOnline() else { return false }
        let processed = await Task.detached(priority: .userInitiated) {
            ImageProcessor.process(image, for: .avatar)
        }.value
        guard let data = processed else { return false }
        let fileName = "women_\(id.uuidString).jpg"
        do {
            try await supabase.storage.from("avatars").upload(
                fileName, data: data,
                options: FileOptions(contentType: "image/jpeg", upsert: true))
            let publicUrl = try supabase.storage.from("avatars").getPublicURL(path: fileName)
            let busted = publicUrl.absoluteString + "?v=\(Int(Date().timeIntervalSince1970))"
            try await supabase.from("women_members")
                .update(["avatar_url": busted]).eq("id", value: id.uuidString).execute()
            Log.info("[Women] رفع صورة فرد")
            if let uid = currentUser?.id { await fetchWomenFamily(for: uid) }
            return true
        } catch {
            self.errorMessage = L10n.t("تعذّر رفع الصورة.", "Failed to upload photo.")
            Log.error("[Women] خطأ رفع صورة: \(error.localizedDescription)")
            return false
        }
    }

    /// حذف فرد من شجرة النساء. للإدارة (owner/admin/monitor) حسب RLS.
    @discardableResult
    func deleteWomanMember(id: UUID) async -> Bool {
        guard NetworkMonitor.shared.requireOnline() else { return false }
        // إزالة محلية تفاؤلية
        let original = currentMemberWomenFamily
        currentMemberWomenFamily.removeAll { $0.member.id == id }
        do {
            try await supabase.from("women_members")
                .delete().eq("id", value: id.uuidString).execute()
            Log.info("[Women] حذف فرد")
            return true
        } catch {
            currentMemberWomenFamily = original
            self.errorMessage = L10n.t("تعذّر الحذف.", "Failed to delete.")
            Log.error("[Women] خطأ حذف فرد: \(error.localizedDescription)")
            return false
        }
    }

    /// حفظ فوري لحالة الزواج فقط (عند الضغط على زر متزوج/أعزب) — لا يعتمد على زر
    /// الحفظ العام. يكتب is_married فقط (ليس ضمن مراقبة trigger النساء، فآمن).
    @discardableResult
    func setMaritalStatus(memberId: UUID, isMarried: Bool) async -> Bool {
        guard NetworkMonitor.shared.requireOnline() else { return false }
        do {
            try await supabase
                .from("profiles")
                .update(["is_married": isMarried], returning: .minimal)
                .eq("id", value: memberId.uuidString)
                .execute()
            Log.info("[Profile] حفظ حالة الزواج: \(isMarried)")
            // حدّث نسخة العضو محلياً + المستخدم الحالي ليتفاعل العرض فوراً
            await fetchSingleMember(id: memberId)
            if memberId == currentUser?.id {
                await authVM?.checkUserProfile()
            }
            return true
        } catch {
            self.errorMessage = L10n.t("تعذّر حفظ الحالة الاجتماعية.", "Failed to save marital status.")
            Log.error("[Profile] خطأ حفظ حالة الزواج: \(error.localizedDescription)")
            return false
        }
    }
    
    /// ترتيب الأبناء — كتابة واحدة عبر RPC. كان تحديثاً متسلسلاً لكل ابن،
    /// أي طلب شبكة لكل صف مع كل ضغطة سهم، فيبدو الترتيب بطيئاً.
    func reorderChildren(_ children: [FamilyMember]) async {
        // تحديث محلي فوري
        currentMemberChildren = children
        guard NetworkMonitor.shared.requireOnline() else { return }
        struct P: Encodable { let p_ids: [String] }
        do {
            _ = try await supabase.rpc("reorder_self_children",
                                       params: P(p_ids: children.map { $0.id.uuidString })).execute()
        } catch {
            Log.error("خطأ تحديث ترتيب الأبناء: \(error.localizedDescription)")
        }
    }
    
    // MARK: - إدارة الأعضاء (Member Management)
    
    // MARK: - تسجيل عضو جديد من الإدارة (بدون حساب مصادقة)
    func adminAddMember(
        fullName: String,
        firstName: String,
        birthDate: String?,
        gender: String?,
        phoneNumber: String?,
        avatarImage: UIImage? = nil
    ) async -> Bool {
        guard NetworkMonitor.shared.requireOnline() else { return false }
        guard canModerate else {
            Log.warning("[AUTH] Unauthorized adminAddMember attempt")
            return false
        }
        // التحقق من تكرار الرقم
        if let phone = phoneNumber, !phone.isEmpty {
            let check = isPhoneDuplicate(phone)
            if check.isDuplicate {
                Log.warning("رقم الهاتف مستخدم من عضو آخر: \(check.existingMember?.fullName ?? "")")
                self.errorMessage = L10n.t(
                    "رقم الهاتف مستخدم من عضو آخر: \(check.existingMember?.fullName ?? "")",
                    "Phone number already used by: \(check.existingMember?.fullName ?? "")"
                )
                return false
            }
        }
        self.isLoading = true
        let newId = UUID()

        let memberData: [String: AnyEncodable] = [
            "id": AnyEncodable(newId.uuidString),
            "full_name": AnyEncodable(fullName),
            "first_name": AnyEncodable(firstName),
            "birth_date": AnyEncodable(birthDate ?? Optional<String>.none),
            "phone_number": AnyEncodable(phoneNumber ?? ""),
            "role": AnyEncodable("member"),
            "status": AnyEncodable("active"),
            "is_deceased": AnyEncodable(false),
            "is_married": AnyEncodable(false),
            "is_hidden_from_tree": AnyEncodable(false),
            "sort_order": AnyEncodable(0),
            "father_id": AnyEncodable(Optional<String>.none)
        ]
        _ = memberData // silence unused warning

        do {
            try await supabase.from("profiles").insert(memberData).execute()
            await fetchSingleMember(id: newId)

            // رفع الصورة الشخصية إن وُجدت (نفس مسار فورم التسجيل)
            if let avatarImage {
                await uploadAvatar(image: avatarImage, for: newId)
            }

            let adminName = currentUser?.firstName ?? "مدير"
            await notificationVM?.notifyAdminsWithPush(
                title: L10n.stored("إضافة عضو جديد", "New Member Added"),
                body: L10n.stored(
                    "\(adminName) أضاف «\(fullName)» للشجرة العائلية",
                    "\(adminName) added «\(fullName)» to the family tree"
                ),
                kind: "member_add",
                subjectMemberId: newId
            )

            self.isLoading = false
            return true
        } catch {
            Log.error("فشل إضافة عضو من الإدارة: \(error.localizedDescription)")
            self.isLoading = false
            return false
        }
    }

    // إضافة ابن جديد مع ترتيب تلقائي
    func addChild(
        firstNameOnly: String,
        phoneNumber: String,
        birthDate: String?,
        fatherId: UUID,
        isDeceased: Bool,
        deathDate: String?,
        gender: String?,
        silent: Bool = false,
        requestSource: RequestSource? = nil
    ) async -> UUID? {
        guard NetworkMonitor.shared.requireOnline() else { return nil }
        self.isLoading = true
        self.errorMessage = nil

        // 1. دالة داخلية تضمن تحويل أي رقم عربي إلى إنجليزي يدوياً لقطع الشك باليقين ✅
        func cleanNumber(_ input: String) -> String {
            let arabicNumbers = ["٠":"0","١":"1","٢":"2","٣":"3","٤":"4","٥":"5","٦":"6","٧":"7","٨":"8","٩":"9"]
            var temp = input
            for (arabic, english) in arabicNumbers {
                temp = temp.replacingOccurrences(of: arabic, with: english)
            }
            return temp
        }
        
        // 2. تنظيف التواريخ قبل استخدامها
        let cleanedBirthDate = birthDate.flatMap { $0.isEmpty ? nil : cleanNumber($0) }
        let cleanedDeathDate = deathDate.flatMap { $0.isEmpty ? nil : cleanNumber($0) }
        
        // 3. البحث عن بيانات الأب لبناء الاسم الكامل
        let father: FamilyMember?
        if let localFather = _memberById[fatherId] {
            father = localFather
        } else {
            let remoteFathers: [FamilyMember]? = try? await supabase
                .from("members_masked") // الهاتف المخفي يُفرَّغ من السيرفر
                .select()
                .eq("id", value: fatherId.uuidString)
                .limit(1)
                .execute()
                .value
            father = remoteFathers?.first
        }
        
        guard let father else {
            Log.error("لم يتم العثور على بيانات الأب في القائمة أو السيرفر")
            self.isLoading = false
            return nil
        }
        
        let finalFullName = "\(firstNameOnly) \(father.fullName)".trimmingCharacters(in: .whitespaces)
        let newId = UUID()

        // العضو يضيف ابنه بنفسه (قرار المالك ٢٠٢٦-١٠-٢٧): بلا رقم → مفعّل فوراً عبر add_family_child
        // ويصل إشعار للمالك والمدير. الرقم = حساب دخول → يبقى طلباً، وكذلك عند حدّ اليوم (daily_limit).
        lastChildAddWasDirect = false
        let typedPhone = KuwaitPhone.normalizeForStorageFromInput(phoneNumber) ?? ""
        if !canModerate, typedPhone.isEmpty, (gender ?? "male") == "male", fatherId == currentUser?.id {
            do {
                let directId = try await rpcAddFamilyChild(parentId: fatherId, name: firstNameOnly, gender: "male",
                                                           birth: cleanedBirthDate, isDeceased: isDeceased,
                                                           death: isDeceased ? cleanedDeathDate : nil,
                                                           parentFullName: father.fullName)
                lastChildAddWasDirect = true
                Log.info("[Family] ابن مباشر: \(firstNameOnly)")
                await fetchSingleMember(id: directId)
                await fetchChildren(for: fatherId)
                self.isLoading = false
                return directId
            } catch where "\(error)".contains("daily_limit") {
                Log.info("[Family] حدّ اليوم — الابن يُرسل طلباً")
            } catch {
                Log.error("[Family] ابن مباشر: \(error)")
                self.errorMessage = ErrorHelper.requestMessage(error)
                    ?? Self.selfChildAddMessage(hint: (error as? PostgrestError)?.hint)
                self.isLoading = false
                return nil
            }
        }

        // ج-١: السيرفر (prevent_role_self_promotion) يرفض إدراج غير الإدارة بحالة «مفعّل» —
        // فكان العضو لا يقدر يضيف ابناً أبداً. العضو يُدرج ابنه «معلّقاً» (دور member) ثم يُرسل
        // طلب child_add فوراً (نفس الجلسة، خلال الساعة كما يشترط حارس الطلبات)، والقبول يفعّله.
        // الإدارة كما كانت: إدراج مباشر مفعّل.
        let addedByStaff = canModerate

        // 4. بناء المصفوفة بالقيم النظيفة (cleanedBirthDate) ✅
        let storedPhone = KuwaitPhone.normalizeForStorageFromInput(phoneNumber) ?? ""
        var newChild: [String: AnyEncodable] = [
            "id": AnyEncodable(newId.uuidString),
            "full_name": AnyEncodable(finalFullName),
            "first_name": AnyEncodable(firstNameOnly),
            "father_id": AnyEncodable(fatherId.uuidString),
            "birth_date": AnyEncodable(cleanedBirthDate ?? Optional<String>.none),
            "role": AnyEncodable("member"),
            "phone_number": AnyEncodable(storedPhone),
            "is_deceased": AnyEncodable(isDeceased),
            "is_married": AnyEncodable(false),
            "sort_order": AnyEncodable(allMembers.filter { $0.fatherId == fatherId }.count),
            "status": AnyEncodable(addedByStaff ? "active" : "pending")
        ]
        
        // إلحاق الجنس إذا كان محدداً
        if let gender, !gender.isEmpty {
            newChild["gender"] = AnyEncodable(gender)
        }
        
        // إلحاق تاريخ الوفاة إذا كان الشخص متوفى
        if isDeceased, let dDate = cleanedDeathDate {
            newChild["death_date"] = AnyEncodable(dDate)
        }

        // تتبع المدير الذي أضاف العضو (إذا كان المدير يضيف)
        if canModerate, let adminId = currentUser?.id {
            newChild["updated_by"] = AnyEncodable(adminId.uuidString)
            newChild["updated_at"] = AnyEncodable(DateParsing.isoString(Date()))
        }

        do {
            try await supabase.from("profiles").insert(newChild).execute()
            
            // إضافة فورية للقائمة المحلية لتحديث الواجهة بدون انتظار
            let optimisticChild = FamilyMember(
                id: newId,
                firstName: firstNameOnly,
                fullName: finalFullName,
                phoneNumber: storedPhone,
                birthDate: cleanedBirthDate,
                deathDate: isDeceased ? cleanedDeathDate : nil,
                isDeceased: isDeceased,
                role: .member,
                fatherId: fatherId,
                photoURL: nil,
                isPhoneHidden: false,
                isHiddenFromTree: false,
                sortOrder: allMembers.filter { $0.fatherId == fatherId }.count,
                bio: nil,
                status: addedByStaff ? .active : .pending,
                avatarUrl: nil,
                isMarried: false,
                gender: gender,
                createdAt: nil
            )
            self.allMembers.append(optimisticChild)
            
            // تسجيل طلب إداري + إشعار إذا الإضافة من حسابي (وليس من تعديل المدير) — ودائماً لابن
            // أضافه عضو: بلا الطلب يبقى «معلّقاً» بلا من يعتمده (ج-١)
            if !silent || !addedByStaff {
                let requester = currentUser?.id ?? fatherId
                let details = "تمت إضافة ابن جديد: \(firstNameOnly) (\(isDeceased ? "متوفى" : "حي"))."
                let childRequestId = UUID()
                let requestData: [String: AnyEncodable] = [
                    "id": AnyEncodable(childRequestId.uuidString),
                    "member_id": AnyEncodable(fatherId.uuidString),
                    "requester_id": AnyEncodable(requester.uuidString),
                    "request_type": AnyEncodable(RequestType.childAdd.rawValue),
                    "new_value": AnyEncodable(newId.uuidString),
                    "status": AnyEncodable(ApprovalStatus.pending.rawValue),
                    "details": AnyEncodable(details)
                ]
                var requestSent = false
                do {
                    let path = requestSource ?? RequestSource(.profile, .profileFamily,
                                                              RequestSourceStep("plus", "إضافة الأبناء"))
                    try await AdminRequestSource.send(path) { path in
                        try await supabase
                            .from("admin_requests")
                            .insert(AdminRequestSource.payload(requestData, path))
                            .execute()
                    }
                    requestSent = true
                } catch {
                    Log.warning("لم يتم إدراج طلب child_add في admin_requests: \(error.localizedDescription)")
                    // انقطاع بعد الحفظ؟ الطلب بمعرّفه نفسه قد يكون وصل — لا نعيد الإدراج (الحارس يرفض المكرّر)
                    struct RequestIdRow: Decodable { let id: UUID }
                    let rows: [RequestIdRow] = (try? await supabase
                        .adminRequestsSelect("id", push: .init(ids: [childRequestId]))
                        .eq("id", value: childRequestId.uuidString)
                        .limit(1)
                        .execute()
                        .value) ?? []
                    requestSent = !rows.isEmpty
                }
                if !requestSent && !addedByStaff {
                    // الابن محفوظ «معلّقاً» (يظهر للإدارة في «تفعيل الحسابات») — نقول الحقيقة للعضو، وسبب الرفض المعروف
                    // (حدّ الطلبات بنصّ السيرفر، بلا اتصال) إن وُجد
                    let reason = AdminRequestSource.failureText.map { " " + $0 } ?? ""
                    self.errorMessage = L10n.t(
                        "حُفظ الابن، لكن تعذّر إرسال طلبه للإدارة.\(reason) تواصل مع الإدارة لاعتماده.",
                        "Your son was saved, but the request couldn't reach the administration.\(reason) Please contact them to approve it."
                    )
                }
                if requestSent {
                    await notificationVM?.notifyAdminsWithPush(
                        title: L10n.stored("طلب إضافة ابن", "Child Add Request"),
                        body: L10n.stored(
                            "\(father.shortFullName) أضاف ابنه \(firstNameOnly)",
                            "\(father.shortFullName) added his son \(firstNameOnly)"
                        ),
                        kind: RequestType.childAdd.rawValue,
                        requestId: childRequestId,
                        requestType: RequestType.childAdd.rawValue,
                        subjectMemberId: fatherId
                    )
                }
            }
            
            // تحديث البيانات فوراً — عضو واحد فقط
            await fetchSingleMember(id: newId)
            await fetchChildren(for: fatherId)
            
            Log.info("تمت إضافة الابن بنجاح")
            self.isLoading = false
            return newId
        } catch {
            Log.error("خطأ إضافة الابن: \(error)")
            Log.error("تفاصيل: name=\(firstNameOnly), fatherId=\(fatherId), birthDate=\(cleanedBirthDate ?? "nil")")
        }
        self.isLoading = false
        return nil
    }
    
    // MARK: - Avatar Upload/Delete
    
    // رفع صورة العضو — يرجع false مع errorMessage عند الفشل (لا فشل صامت)
    @discardableResult
    func uploadAvatar(image: UIImage, for memberId: UUID) async -> Bool {
        guard NetworkMonitor.shared.requireOnline() else { return false }
        self.isLoading = true

        // 1. ضغط الصورة وتحويلها لبيانات (في خلفية لتجنب تجميد UI)
        let processed = await Task.detached(priority: .userInitiated) {
            ImageProcessor.process(image, for: .avatar)
        }.value
        guard let imageData = processed else {
            self.isLoading = false
            self.errorMessage = L10n.t("تعذر معالجة الصورة", "Could not process the image")
            return false
        }

        // التقط رابط الصورة القديم قبل التعديل
        let oldAvatarUrl = _memberById[memberId]?.avatarUrl

        let safeName = getSafeMemberName(for: memberId)
        let fileName = "\(safeName).jpg"

        do {
            // 2. الرفع إلى السيرفر
            try await supabase.storage
                .from("avatars")
                .upload(
                    fileName,
                    data: imageData,
                    options: FileOptions(contentType: "image/jpeg", upsert: true)
                )

            // 3. الحصول على الرابط العام مع cache-busting
            let publicUrl = try supabase.storage
                .from("avatars")
                .getPublicURL(path: fileName)

            let timestamp = Int(Date().timeIntervalSince1970)
            let urlString = "\(publicUrl.absoluteString)?v=\(timestamp)"

            // 4. تحديث رابط الصورة في جدول profiles + تتبع المدير
            var avatarUpdate: [String: AnyEncodable] = [
                "avatar_url": AnyEncodable(urlString)
            ]
            avatarUpdate.merge(adminAuditFields(for: memberId)) { _, new in new }

            try await supabase
                .from("profiles")
                .update(avatarUpdate, returning: .minimal)
                .eq("id", value: memberId.uuidString)
                .execute()

            // 5. تحديث البيانات محلياً فوراً
            await fetchSingleMember(id: memberId)
            if memberId == currentUser?.id {
                await authVM?.checkUserProfile()
            }

            Log.info("تم رفع الصورة بنجاح: \(urlString)")

            // إشعار العضو بتغيير صورته (إذا المدير غيّرها وليس العضو نفسه)
            if memberId != currentUser?.id {
                await notificationVM?.sendPushToMembers(
                    title: L10n.stored("تم تحديث صورتك", "Your Photo Was Updated"),
                    body: L10n.stored(
                        "قام المشرف بتحديث صورتك الشخصية",
                        "An admin updated your profile photo"
                    ),
                    kind: "profile_update",
                    targetMemberIds: [memberId]
                )
                if let creator = currentUser?.id {
                    let payload: [String: AnyEncodable] = [
                        "target_member_id": AnyEncodable(memberId.uuidString),
                        "title": AnyEncodable(L10n.t("تحديث الصورة", "Photo Updated")),
                        "body": AnyEncodable(L10n.t("تم تحديث صورتك الشخصية", "Your profile photo was updated")),
                        "kind": AnyEncodable("profile_update"),
                        "created_by": AnyEncodable(creator.uuidString)
                    ]
                    _ = try? await supabase.from("notifications").insert(payload).execute()
                }

                // إشعار بقية المدراء في تاب المستجدات بتفاصيل التغيير
                await notifyAdminsOfMemberEdit(
                    memberId: memberId,
                    kind: NotificationKind.adminEditAvatar.rawValue,
                    title: L10n.stored("تحديث صورة", "Photo Update"),
                    body: adminEditBody(verb: L10n.t("تم تحديث الصورة الشخصية", "Profile photo updated"), memberId: memberId),
                    changes: [
                        .init(field: "avatar_url", before: oldAvatarUrl, after: urlString)
                    ]
                )
            } else {
                // العضو غيّر صورته بنفسه → إشعار للمدراء في تاب "المستجدات"
                // (نتجاوز guard الـ notifyAdminsOfMemberEdit بالاستدعاء المباشر لأن العضو هنا = العامل)
                let memberName = _memberById[memberId]?.firstName ?? L10n.stored("عضو", "member")
                await notificationVM?.notifyAdminsWithChangesAndPush(
                    title: L10n.stored("تحديث صورة", "Photo Update"),
                    body: L10n.stored(
                        "حدّث «\(memberName)» صورته الشخصية",
                        "«\(memberName)» updated their profile photo"
                    ),
                    kind: NotificationKind.adminEditAvatar.rawValue,
                    changes: [
                        .init(field: "avatar_url", before: oldAvatarUrl, after: urlString)
                    ],
                    subjectMemberId: memberId
                )
            }

        } catch {
            Log.error("خطأ في الرفع أو الرابط: \(error.localizedDescription)")
            self.errorMessage = L10n.t("تعذر رفع الصورة. حاول مرة أخرى.", "Photo upload failed. Try again.")
            self.isLoading = false
            return false
        }
        self.isLoading = false
        return true
    }

    func deleteAvatar(for memberId: UUID) async {
        guard NetworkMonitor.shared.requireOnline() else { return }
        guard memberId == currentUser?.id || canModerate else {
            Log.warning("[AUTH] Unauthorized deleteAvatar attempt for \(memberId)")
            return
        }
        self.isLoading = true
        do {
            // حذف الملف من التخزين إذا كان موجوداً
            let cachedAvatarURL =
                _memberById[memberId]?.avatarUrl ??
                (currentUser?.id == memberId ? currentUser?.avatarUrl : nil)
            
            let safeName = getSafeMemberName(for: memberId)
            var candidatePaths: [String] = ["\(memberId.uuidString).jpg", "\(safeName).jpg"]
            if let cachedAvatarURL,
               let parsedPath = storagePath(fromPublicURL: cachedAvatarURL, bucket: "avatars"),
               !parsedPath.isEmpty,
               !candidatePaths.contains(parsedPath) {
                candidatePaths.append(parsedPath)
            }
            
            _ = try? await supabase.storage
                .from("avatars")
                .remove(paths: candidatePaths)
            
            // 1. إرسال قيمة فارغة (Optional.none) لتمثيل الـ NULL في قاعدة البيانات ✅
            var updateData: [String: AnyEncodable] = [
                "avatar_url": AnyEncodable(Optional<String>.none)
            ]
            updateData.merge(adminAuditFields(for: memberId)) { _, new in new }
            
            try await supabase
                .from("profiles")
                .update(updateData, returning: .minimal)
                .eq("id", value: memberId.uuidString)
                .execute()
            
            // 2. تحديث البيانات محلياً
            await fetchSingleMember(id: memberId)
            if memberId == currentUser?.id {
                await authVM?.checkUserProfile()
            }

            Log.info("تم حذف رابط الصورة بنجاح")
            
        } catch {
            Log.error("خطأ في حذف الصورة: \(error.localizedDescription)")
            self.errorMessage = L10n.t("تعذر حذف الصورة. حاول مرة أخرى.", "Photo removal failed. Try again.")
        }
        self.isLoading = false
    }
    
    // MARK: - صورة الغلاف (Cover) منفصلة عن الصورة الشخصية (Avatar)
    
    func uploadCover(image: UIImage, for memberId: UUID) async {
        self.isLoading = true

        let processed = await Task.detached(priority: .userInitiated) {
            ImageProcessor.process(image, for: .cover)
        }.value
        guard let imageData = processed else {
            self.isLoading = false
            return
        }

        let safeName = getSafeMemberName(for: memberId)
        let fileName = "cover_\(safeName).jpg"
        
        do {
            try await supabase.storage
                .from("avatars")
                .upload(
                    fileName,
                    data: imageData,
                    options: FileOptions(contentType: "image/jpeg", upsert: true)
                )
            
            let publicUrl = try supabase.storage
                .from("avatars")
                .getPublicURL(path: fileName)
            
            let coverTimestamp = Int(Date().timeIntervalSince1970)
            let urlString = "\(publicUrl.absoluteString)?v=\(coverTimestamp)"
            
            try await supabase
                .from("profiles")
                .update(["cover_url": AnyEncodable(urlString)], returning: .minimal)
                .eq("id", value: memberId.uuidString)
                .execute()

            await fetchSingleMember(id: memberId)
            if memberId == currentUser?.id {
                await authVM?.checkUserProfile()
            }
            
            Log.info("تم رفع صورة الغلاف بنجاح: \(urlString)")
            
        } catch {
            Log.error("خطأ في رفع صورة الغلاف: \(error.localizedDescription)")
        }
        self.isLoading = false
    }
    
    func deleteCover(for memberId: UUID) async {
        guard memberId == currentUser?.id || canModerate else {
            Log.warning("[AUTH] Unauthorized deleteCover attempt for \(memberId)")
            return
        }
        self.isLoading = true
        do {
            let cachedCoverURL =
                _memberById[memberId]?.coverUrl ??
                (currentUser?.id == memberId ? currentUser?.coverUrl : nil)
            
            let safeName = getSafeMemberName(for: memberId)
            var candidatePaths: [String] = ["cover_\(safeName).jpg"]
            if let cachedCoverURL,
               let parsedPath = storagePath(fromPublicURL: cachedCoverURL, bucket: "avatars"),
               !parsedPath.isEmpty,
               !candidatePaths.contains(parsedPath) {
                candidatePaths.append(parsedPath)
            }
            
            _ = try? await supabase.storage
                .from("avatars")
                .remove(paths: candidatePaths)
            
            let updateData: [String: AnyEncodable] = [
                "cover_url": AnyEncodable(Optional<String>.none)
            ]

            try await supabase
                .from("profiles")
                .update(updateData, returning: .minimal)
                .eq("id", value: memberId.uuidString)
                .execute()

            await fetchSingleMember(id: memberId)
            if memberId == currentUser?.id {
                await authVM?.checkUserProfile()
            }
            
            Log.info("تم حذف صورة الغلاف بنجاح")
            
        } catch {
            Log.error("خطأ في حذف صورة الغلاف: \(error.localizedDescription)")
        }
        self.isLoading = false
    }
    
    
    // MARK: - Update Member Data
    
    @discardableResult
    func updateMemberData(
        memberId: UUID,
        fullName: String,
        firstName explicitFirstName: String? = nil,
        phoneNumber: String,
        birthDate: Date?,
        isMarried: Bool,
        isDeceased: Bool,
        deathDate: Date?,
        isPhoneHidden: Bool
    ) async -> Bool {
        guard NetworkMonitor.shared.requireOnline() else { return false }
        // التحقق من تكرار الرقم
        if !phoneNumber.isEmpty {
            let check = isPhoneDuplicate(phoneNumber, excludingMemberId: memberId)
            if check.isDuplicate {
                Log.warning("رقم الهاتف مستخدم من عضو آخر: \(check.existingMember?.fullName ?? "")")
                self.errorMessage = L10n.t(
                    "رقم الهاتف مستخدم من عضو آخر: \(check.existingMember?.fullName ?? "")",
                    "Phone number already used by: \(check.existingMember?.fullName ?? "")"
                )
                return false
            }
        }
        self.isLoading = true

        // الاسم الأول (القاعدة ١): الحقل الصريح ← ما قبل اسم الأب الكامل ← أول وحدة (مو أول كلمة)
        let firstName = resolvedFirstName(memberId: memberId, fullName: fullName, explicit: explicitFirstName)
        let normalizedPhone = KuwaitPhone.normalizeForStorageFromInput(phoneNumber) ?? ""

        // التقط الحالة قبل التحديث للمقارنة
        let oldMember = _memberById[memberId]

        // 2. نكتب الحقول المتغيّرة فقط — حاسم: كتابة حقول لم تتغيّر (خصوصاً
        //    birth_date/first_name/full_name) تُفعّل trigger مزامنة النساء على
        //    السيرفر الذي قد يفصل الزوجة/الأبناء/الأم. تبديل «متزوج» وحده يكتب
        //    is_married فقط (ليس ضمن مراقبة الـtrigger) → لا فقدان بيانات.
        var updateData: [String: AnyEncodable] = [:]

        if oldMember == nil || oldMember?.fullName != fullName
            || (explicitFirstName != nil && oldMember?.firstName != firstName) {
            updateData["full_name"]  = AnyEncodable(fullName)
            updateData["first_name"] = AnyEncodable(firstName)
        }
        if !normalizedPhone.isEmpty, (oldMember?.phoneNumber ?? "") != normalizedPhone {
            updateData["phone_number"] = AnyEncodable(normalizedPhone)
        }
        // birth_date يُكتب فقط إذا زُوّد فعلاً وتغيّر — لا نفبرك "اليوم" لمن لا تاريخ له
        if let birthDate {
            let newBirth = DateHelper.format(birthDate)
            if (oldMember?.birthDate ?? "") != newBirth {
                updateData["birth_date"] = AnyEncodable(newBirth)
            }
        }
        if (oldMember?.isMarried ?? false) != isMarried {
            updateData["is_married"] = AnyEncodable(isMarried)
        }
        if (oldMember?.isDeceased ?? false) != isDeceased {
            updateData["is_deceased"] = AnyEncodable(isDeceased)
        }
        if isDeceased, let dDate = deathDate {
            let newDeath = DateHelper.format(dDate)
            if (oldMember?.deathDate ?? "") != newDeath {
                updateData["death_date"] = AnyEncodable(newDeath)
            }
        }
        if (oldMember?.isPhoneHidden ?? false) != isPhoneHidden {
            updateData["is_phone_hidden"] = AnyEncodable(isPhoneHidden)
        }

        // لا شيء تغيّر فعلاً → لا نكتب (نتجنّب تفعيل triggers السيرفر بلا داعٍ)
        guard !updateData.isEmpty else {
            self.isLoading = false
            return true
        }

        // تتبع المدير إذا كان يعدل بيانات عضو آخر
        updateData.merge(adminAuditFields(for: memberId)) { _, new in new }

        do {
            // 3. تنفيذ التحديث في Supabase
            try await supabase
                .from("profiles")
                .update(updateData, returning: .minimal)
                .eq("id", value: memberId.uuidString)
                .execute()

            // 4. تحديث أسماء الذرية تلقائياً (إذا تغير الاسم)
            if oldMember?.fullName != fullName || oldMember?.firstName != firstName {
                await propagateNameToDescendants(of: memberId)
                // تحديث كل الأعضاء لأن الذرية تغيرت
                await fetchAllMembers(force: true)
            } else {
                await fetchSingleMember(id: memberId)
            }

            // إذا كان المستخدم يحدّث ملفه الشخصي "هو"
            if memberId == currentUser?.id {
                await authVM?.checkUserProfile()
            }

            // إشعار المدراء بتفاصيل التغيير (إذا المدير عدّل عضو آخر)
            var changes: [AppNotification.NotificationDetails.ChangeEntry] = []
            if let old = oldMember {
                let newBirth: String? = birthDate.map { DateHelper.format($0) }
                let newDeath: String? = (isDeceased && deathDate != nil) ? DateHelper.format(deathDate!) : nil
                let oldDeceased = old.isDeceased ?? false
                let oldMarried = old.isMarried ?? false
                let oldPhoneHidden = old.isPhoneHidden ?? false

                if old.fullName != fullName {
                    changes.append(.init(field: "full_name", before: old.fullName, after: fullName))
                }
                if !normalizedPhone.isEmpty, (old.phoneNumber ?? "") != normalizedPhone {
                    changes.append(.init(field: "phone_number", before: old.phoneNumber, after: normalizedPhone))
                }
                if let newBirth, (old.birthDate ?? "") != newBirth {
                    changes.append(.init(field: "birth_date", before: old.birthDate, after: newBirth))
                }
                if oldMarried != isMarried {
                    changes.append(.init(
                        field: "is_married",
                        before: oldMarried ? L10n.t("متزوج", "Married") : L10n.t("غير متزوج", "Single"),
                        after: isMarried ? L10n.t("متزوج", "Married") : L10n.t("غير متزوج", "Single")
                    ))
                }
                if oldDeceased != isDeceased {
                    changes.append(.init(
                        field: "is_deceased",
                        before: oldDeceased ? L10n.t("متوفى", "Deceased") : L10n.t("على قيد الحياة", "Alive"),
                        after: isDeceased ? L10n.t("متوفى", "Deceased") : L10n.t("على قيد الحياة", "Alive")
                    ))
                }
                if isDeceased, (old.deathDate ?? "") != (newDeath ?? "") {
                    changes.append(.init(field: "death_date", before: old.deathDate, after: newDeath))
                }
                if oldPhoneHidden != isPhoneHidden {
                    changes.append(.init(
                        field: "is_phone_hidden",
                        before: oldPhoneHidden ? L10n.t("مخفي", "Hidden") : L10n.t("ظاهر", "Visible"),
                        after: isPhoneHidden ? L10n.t("مخفي", "Hidden") : L10n.t("ظاهر", "Visible")
                    ))
                }
            }
            await notifyAdminsOfMemberEdit(
                memberId: memberId,
                kind: NotificationKind.adminEdit.rawValue,
                title: L10n.stored("تعديل بيانات عضو", "Member Edit"),
                body: adminEditBody(verb: L10n.t("تم تعديل البيانات", "Profile data updated"), memberId: memberId),
                changes: changes
            )

            Log.info("تم تحديث بيانات: \(fullName) بنجاح")
            self.isLoading = false
            return true

        } catch {
            Log.error("خطأ في التحديث: \(error.localizedDescription)")
            self.isLoading = false
            return false
        }
    }

    /// تحديث السيرة الذاتية (bio_json)
    func updateMemberBio(memberId: UUID, bio: [FamilyMember.BioStation]) async {
        guard NetworkMonitor.shared.requireOnline() else { return }
        do {
            try await supabase
                .from("profiles")
                .update(["bio_json": AnyEncodable(bio)], returning: .minimal)
                .eq("id", value: memberId.uuidString)
                .execute()

            await fetchSingleMember(id: memberId)
            if memberId == currentUser?.id {
                await authVM?.checkUserProfile()
            }
            Log.info("تم تحديث السيرة الذاتية بنجاح")
        } catch {
            // النبذة تمر بفلتر الكلمات (٢٠٢٦-١٠-٢٩) — الشاشات لا تعرض خطأ هذا الحفظ
            ObjectionableText.presentIfObjectionable(error)
            Log.error("خطأ في تحديث السيرة: \(error.localizedDescription)")
        }
    }

    /// تحديث إخفاء رقم الهاتف فقط
    @discardableResult
    func updatePhoneHidden(_ isHidden: Bool) async -> Bool {
        guard let userId = currentUser?.id else { return false }
        do {
            try await supabase
                .from("profiles")
                .update(["is_phone_hidden": AnyEncodable(isHidden)], returning: .minimal)
                .eq("id", value: userId.uuidString)
                .execute()
            await fetchSingleMember(id: userId)
            if let updated = _memberById[userId] {
                authVM?.currentUser = updated
            }
            return true
        } catch {
            Log.error("خطأ تحديث إخفاء الرقم: \(error.localizedDescription)")
            return false
        }
    }

    /// تحديث إخفاء تاريخ الميلاد
    @discardableResult
    func updateBirthDateHidden(_ isHidden: Bool) async -> Bool {
        guard let userId = currentUser?.id else { return false }
        do {
            try await supabase
                .from("profiles")
                .update(["is_birth_date_hidden": AnyEncodable(isHidden)], returning: .minimal)
                .eq("id", value: userId.uuidString)
                .execute()
            await fetchSingleMember(id: userId)
            if let updated = _memberById[userId] {
                authVM?.currentUser = updated
            }
            return true
        } catch {
            Log.error("خطأ تحديث إخفاء تاريخ الميلاد: \(error.localizedDescription)")
            return false
        }
    }

    /// إخفاء صورتي عن الأعضاء (`profiles.is_photo_hidden`) — سياسة الخصوصية ٢٠٢٦-١٠-٢٨
    func updatePhotoHidden(_ isHidden: Bool) async -> Bool {
        guard let userId = currentUser?.id else { return false }
        do {
            try await supabase
                .from("profiles")
                .update(["is_photo_hidden": AnyEncodable(isHidden)], returning: .minimal)
                .eq("id", value: userId.uuidString)
                .execute()
            await fetchSingleMember(id: userId)
            if var updated = _memberById[userId] {
                updated.isPhotoHidden = isHidden
                authVM?.currentUser = updated
            }
            return true
        } catch {
            Log.error("خطأ تحديث إخفاء الصورة: \(error.localizedDescription)")
            return false
        }
    }

    /// «إظهار آخر ظهوري ونشاطي» — `set_activity_visibility(p_visible)` (للنفس فقط، ٢٠٢٦-١٠-٢٩)
    func updateActivityVisible(_ visible: Bool) async -> Bool {
        guard let userId = currentUser?.id else { return false }
        do {
            _ = try await supabase.rpc("set_activity_visibility",
                                       params: ["p_visible": AnyEncodable(visible)]).execute()
            if !visible { MemberActivityTracker.clear() }
            if var updated = authVM?.currentUser, updated.id == userId {
                updated.activityVisible = visible
                authVM?.currentUser = updated
            }
            if visible { MemberActivityTracker.report("profile", force: true) }
            return true
        } catch {
            Log.error("خطأ تحديث ظهور النشاط: \(error.localizedDescription)")
            return false
        }
    }

    func updateBadgeEnabled(_ isEnabled: Bool) async {
        guard let userId = currentUser?.id else { return }
        do {
            try await supabase
                .from("profiles")
                .update(["badge_enabled": AnyEncodable(isEnabled)], returning: .minimal)
                .eq("id", value: userId.uuidString)
                .execute()
            await fetchSingleMember(id: userId)
            if let updated = _memberById[userId] {
                authVM?.currentUser = updated
            }
        } catch {
            Log.error("خطأ تحديث إعداد شارة الإشعارات: \(error.localizedDescription)")
        }
    }

    // MARK: - تفضيلات الإشعارات (profiles.notification_prefs — يقرأها مُطلِق الدفع)
    /// المفاتيح: likes, comments, news, profile, requests, admin_activity — false = مطفأ
    func fetchNotificationPrefs() async -> [String: Bool] {
        guard let userId = currentUser?.id else { return [:] }
        struct Row: Decodable { let notification_prefs: [String: Bool]? }
        do {
            let rows: [Row] = try await supabase
                .from("profiles")
                .select("notification_prefs")
                .eq("id", value: userId.uuidString)
                .limit(1)
                .execute()
                .value
            return rows.first?.notification_prefs ?? [:]
        } catch {
            Log.fetchError("تعذر جلب تفضيلات الإشعارات", error)
            return [:]
        }
    }

    @discardableResult
    func updateNotificationPrefs(_ prefs: [String: Bool]) async -> Bool {
        guard let userId = currentUser?.id else { return false }
        do {
            try await supabase
                .from("profiles")
                .update(["notification_prefs": AnyEncodable(prefs)], returning: .minimal)
                .eq("id", value: userId.uuidString)
                .execute()
            return true
        } catch {
            Log.error("خطأ حفظ تفضيلات الإشعارات: \(error.localizedDescription)")
            return false
        }
    }

    // تحديث ترتيب الأبناء بالسحب والإفلات
    func moveChild(from source: IndexSet, to destination: Int) {
        currentMemberChildren.move(fromOffsets: source, toOffset: destination)
        Task {
            for (index, child) in currentMemberChildren.enumerated() {
                _ = try? await supabase
                    .from("profiles")
                    .update(["sort_order": AnyEncodable(index)], returning: .minimal)
                    .eq("id", value: child.id.uuidString)
                    .execute()
                
                if let idx = allMembers.firstIndex(where: { $0.id == child.id }) {
                    allMembers[idx].sortOrder = index
                }
            }
            objectWillChange.send()
        }
    }
    
    // MARK: - Update Member Name

    /// الاسم الأول للحفظ (PersonName القاعدة ١) — «زين العابدين» ما يصير «زين»
    func resolvedFirstName(memberId: UUID, fullName: String, explicit: String?) -> String {
        let fatherFullName = _memberById[memberId]?.fatherId.flatMap { _memberById[$0]?.fullName }
        return PersonName.firstName(fullName: fullName, explicit: explicit, fatherFullName: fatherFullName)
    }
    
    /// - Parameter silent: لو true، تتخطّى إشعار الـadmin-edit لكل المدراء.
    ///   تُستخدم من saveAction (admin sheet) عشان نرسل إشعار موحَّد بكل التغييرات
    ///   بدل إشعار لكل حقل.
    func updateMemberName(memberId: UUID, fullName: String, firstName explicitFirstName: String? = nil,
                          silent: Bool = false) async {
        guard NetworkMonitor.shared.requireOnline() else { return }
        self.isLoading = true
        // الاسم الأول (القاعدة ١): الحقل الصريح ← ما قبل اسم الأب الكامل ← أول وحدة (مو أول كلمة)
        let firstName = resolvedFirstName(memberId: memberId, fullName: fullName, explicit: explicitFirstName)

        // التقط الاسم القديم قبل التعديل
        let oldFullName = _memberById[memberId]?.fullName

        var nameUpdate: [String: AnyEncodable] = [
            "full_name": AnyEncodable(fullName),
            "first_name": AnyEncodable(firstName)
        ]
        nameUpdate.merge(adminAuditFields(for: memberId)) { _, new in new }

        do {
            try await supabase
                .from("profiles")
                .update(nameUpdate, returning: .minimal)
                .eq("id", value: memberId.uuidString)
                .execute()

            // تحديث أسماء كل الذرية تلقائياً
            await propagateNameToDescendants(of: memberId)

            await fetchAllMembers(force: true)

            // إشعار العضو بتغيير اسمه (إذا المدير غيّره وليس العضو نفسه)
            if memberId != currentUser?.id {
                await notificationVM?.sendPushToMembers(
                    title: L10n.stored("تم تحديث اسمك", "Your Name Was Updated"),
                    body: L10n.stored(
                        "تم تحديث اسمك إلى: \(fullName)",
                        "Your name was updated to: \(fullName)"
                    ),
                    kind: "profile_update",
                    targetMemberIds: [memberId]
                )
                if let creator = currentUser?.id {
                    let payload: [String: AnyEncodable] = [
                        "target_member_id": AnyEncodable(memberId.uuidString),
                        "title": AnyEncodable(L10n.t("تحديث الاسم", "Name Updated")),
                        "body": AnyEncodable(L10n.t("تم تحديث اسمك إلى: \(fullName)", "Your name was updated to: \(fullName)")),
                        "kind": AnyEncodable("profile_update"),
                        "created_by": AnyEncodable(creator.uuidString)
                    ]
                    _ = try? await supabase.from("notifications").insert(payload).execute()
                }

                // إشعار المدراء بتفاصيل التغيير (يُتخطّى لو silent=true)
                if !silent {
                    await notifyAdminsOfMemberEdit(
                        memberId: memberId,
                        kind: NotificationKind.adminEditName.rawValue,
                        title: L10n.stored("تعديل الاسم", "Name Edit"),
                        body: adminEditBody(verb: L10n.t("تم تعديل الاسم", "Name was updated"), memberId: memberId),
                        changes: [
                            .init(field: "full_name", before: oldFullName, after: fullName)
                        ]
                    )
                }
            }

            Log.info("تم تحديث اسم العضو بنجاح")
        } catch {
            Log.error("فشل تحديث اسم العضو: \(error.localizedDescription)")
        }

        self.isLoading = false
    }

    // MARK: - تحديث أسماء الذرية تلقائياً عند تغيير اسم الأب/الجد
    //
    // المنطق المعتمد (يطابق Supabase trigger trg_cascade_full_name_to_children):
    //
    //   child.full_name = child.first_name + " " + parent.full_name
    //
    // ✅ يلتقط أي تغيير في full_name للأب — حتى لو الجزء الأوسط بس
    //    (مثلاً: "حسن صلاح ال محمد" → "حسن صلاح آل محمد").
    // ❌ المنطق القديم كان يبني من سلسلة firstName للآباء — فيتجاهل
    //    تغييرات في أي جزء غير الاسم الأول.

    /// تحديث **محلّي فوري** لأسماء الذرّية في الكاش — استجابة فورية في الـUI.
    /// يجب استدعاؤه **بعد** تحديث الأب محلياً (full_name + first_name).
    /// السيرفر (trigger) يتولّى نفس العملية للحفظ النهائي.
    @MainActor
    func propagateNameToDescendantsLocally(of memberId: UUID) {
        guard let edited = _memberById[memberId] else {
            Log.warning("[Cascade-Local] الأب غير موجود في الكاش — memberId=\(memberId)")
            return
        }
        Log.info("[Cascade-Local] 🌳 بدء انتشار اسم: \(edited.firstName) → fullName=«\(edited.fullName)»")

        // BFS من الأب نحو الأسفل — كل مستوى يستخدم fullName المحدّث للأب
        var queue: [UUID] = [memberId]
        var updatedCount = 0
        var visited: Set<UUID> = [memberId]
        var levelByMember: [UUID: Int] = [memberId: 0]

        while let parentId = queue.first {
            queue.removeFirst()
            guard let parentNow = _memberById[parentId] else { continue }
            let parentFullName = parentNow.fullName
            let parentLevel = levelByMember[parentId] ?? 0

            // أبناء مباشرين لهذا الأب — نقرأ من allMembers (مُحدَّث بعد upsertMemberLocally)
            let directChildren = allMembers.filter { $0.fatherId == parentId }
            if !directChildren.isEmpty {
                Log.info("[Cascade-Local] L\(parentLevel + 1): \(parentNow.firstName) عنده \(directChildren.count) ذرّية مباشرة")
            }

            for child in directChildren {
                guard !visited.contains(child.id) else { continue }
                visited.insert(child.id)
                queue.append(child.id)
                levelByMember[child.id] = parentLevel + 1

                let firstName = child.firstName.trimmingCharacters(in: .whitespacesAndNewlines)
                let newFullName = (firstName.isEmpty
                    ? parentFullName
                    : "\(firstName) \(parentFullName)")
                    .trimmingCharacters(in: .whitespacesAndNewlines)

                guard newFullName != child.fullName else {
                    Log.info("[Cascade-Local]   • \(child.firstName) (L\(parentLevel + 1)) متطابق مسبقاً")
                    continue
                }
                var updated = child
                updated.fullName = newFullName
                upsertMemberLocally(updated)
                updatedCount += 1
                Log.info("[Cascade-Local]   ✓ \(child.firstName) (L\(parentLevel + 1)): «\(child.fullName)» → «\(newFullName)»")
            }
        }

        let maxLevel = levelByMember.values.max() ?? 0
        Log.info("[Cascade-Local] 🌳 انتهى — محدّث \(updatedCount) من \(visited.count - 1) ذرّية، \(maxLevel) أجيال")
    }

    /// (طبقة احتياط) — السيرفر trigger يتولّى الـcascade على البيانات.
    /// نكتفي هنا بـfetch بسيط للتحقق من تطابق الكاش مع السيرفر.
    private func propagateNameToDescendants(of memberId: UUID) async {
        // الـtrigger السيرفري حدّث الذرّية فعلاً. fetchAllMembers (المُستدعى
        // بعد هذه الدالة) يجلب التحديثات. لا داعي لـHTTP per descendant.
        Log.info("[Cascade] السيرفر trigger يتولّى cascade — في انتظار fetchAllMembers")
    }
    
    // MARK: - Delete Member (Admin only)

    /// حذف عضو نهائياً من قاعدة البيانات (للمالك فقط)
    func deleteMember(memberId: UUID) async -> Bool {
        guard NetworkMonitor.shared.requireOnline() else { return false }
        guard authVM?.canDeleteMembers == true else {
            Log.error("حذف العضو مرفوض: الصلاحية للمالك فقط")
            return false
        }
        guard memberId != currentUser?.id else {
            Log.error("لا يمكن حذف حسابك الشخصي")
            return false
        }

        isLoading = true
        errorMessage = nil
        lastDeleteFailure = nil
        do {
            // حذف السجل أولاً: قاعدة البيانات تحذف معه إشعاراته وأجهزته وصوره (CASCADE)،
            // وترفض حذف من له أبناء أو بنات أو زوجة مرتبطون (حماية روابط العائلة) فلا يُمسّ
            // شيء. كان يحذف المرتبطات قبله، فيضيع جزء منها إذا رُفض الحذف.
            try await supabase.from("profiles")
                .delete(returning: .minimal)
                .eq("id", value: memberId.uuidString)
                .execute()

            // إزالة العضو محلياً
            allMembers.removeAll { $0.id == memberId }
            membersVersion += 1
            scheduleMembersCacheSave()
            Log.info("تم حذف العضو بنجاح: \(memberId)")
            isLoading = false
            return true
        } catch {
            Log.error("فشل حذف العضو: \(error.localizedDescription)")
            if let pg = error as? PostgrestError { lastDeleteFailure = pg.hint ?? pg.code }
            if let pgError = error as? PostgrestError, pgError.hint == "family_links_protected" {
                errorMessage = pgError.message
            } else {
                errorMessage = L10n.t("تعذّر حذف العضو. حاول مرة أخرى.", "Couldn't delete the member. Try again.")
            }
            isLoading = false
            return false
        }
    }

    // MARK: - Update Member Role

    // هذه الدالة لتحديث رتبة العضو (مدير، مشرف، عضو) — المالك فقط
    func updateMemberRole(memberId: UUID, newRole: FamilyMember.UserRole) async {
        guard authVM?.canManageRoles == true else {
            Log.error("تم رفض تحديث الرتبة: الصلاحية للمالك فقط")
            return
        }
        
        // تجاهل إذا الرتبة نفسها لم تتغير
        let currentRole = _memberById[memberId]?.role
        guard currentRole != newRole else {
            Log.info("الرتبة لم تتغير، تم التجاهل")
            return
        }
        
        self.isLoading = true
        
        do {
            // 1. تحديث حقل role في قاعدة البيانات + تتبع المدير
            var roleUpdate: [String: AnyEncodable] = [
                "role": AnyEncodable(newRole.rawValue)
            ]
            roleUpdate.merge(adminAuditFields(for: memberId)) { _, new in new }

            try await supabase
                .from("profiles")
                .update(roleUpdate, returning: .minimal)
                .eq("id", value: memberId.uuidString)
                .execute()

            // 2. تحديث البيانات محلياً
            await fetchSingleMember(id: memberId)

            // الاسم الرباعي في الإشعار — أوضح من الاسم الأول، أقصر من الكامل
            let memberName = _memberById[memberId]?.fourPartName ?? L10n.stored("عضو", "member")
            let roleName: String = {
                switch newRole {
                case .admin, .owner: return L10n.t("مدير", "Admin")
                case .monitor: return L10n.t("مراقب", "Monitor")
                case .supervisor: return L10n.t("مشرف", "Supervisor")
                default: return L10n.t("عضو", "Member")
                }
            }()

            // 3. لا إشعار للإدارة بتغيير الرتبة (طلب المالك ٢٠٢٦-١٠-٢٥ «ما يظهر بالإشعارات بس للعضو الى تغير
            // صلاحيته») — كان يصل للمدراء push وداخلياً مع قبل/بعد

            // 4. إشعار العضو نفسه بتغيير رتبته — وحده
            if authVM?.notificationsFeatureAvailable == true {
                let personalPayload: [String: AnyEncodable] = [
                    "target_member_id": AnyEncodable(memberId.uuidString),
                    "title": AnyEncodable(L10n.t("تغيير الصلاحية", "Role Change")),
                    "body": AnyEncodable(L10n.t(
                        "صلاحيتك الآن: «\(roleName)»",
                        "Your role is now: «\(roleName)»"
                    )),
                    "kind": AnyEncodable("role_change"),
                    "created_by": AnyEncodable(currentUser?.id.uuidString)
                ]
                do {
                    try await supabase.from("notifications").insert(personalPayload).execute()
                    await notificationVM?.sendPushToMembers(
                        title: L10n.stored("تغيير الصلاحية", "Role Change"),
                        body: L10n.stored(
                            "صلاحيتك الآن: «\(roleName)»",
                            "Your role is now: «\(roleName)»"
                        ),
                        kind: "role_change",
                        targetMemberIds: [memberId]
                    )
                } catch {
                    Log.warning("تعذر إرسال إشعار تغيير الرتبة للعضو: \(error.localizedDescription)")
                }
            }
            
            // 5. إيميل للعضو (إذا عنده إيميل) + للإدارة (سجل)
            let memberEmail = _memberById[memberId]?.email
            var emailPayload: [String: AnyEncodable] = [
                "type": AnyEncodable("role_changed"),
                "member_id": AnyEncodable(memberId.uuidString),
                "member_name": AnyEncodable(memberName),
                "old_role": AnyEncodable(currentRole?.rawValue ?? "member"),
                "new_role": AnyEncodable(newRole.rawValue)
            ]
            if let email = memberEmail, !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                emailPayload["member_email"] = AnyEncodable(email)
            }
            await authVM?.sendEventEmail(payload: emailPayload)

            Log.info("تم تحديث رتبة العضو بنجاح إلى: \(newRole.rawValue)")

        } catch {
            Log.error("فشل تحديث الرتبة: \(error.localizedDescription)")
        }

        self.isLoading = false
    }

    // MARK: - Set Member Status (freeze / activate)

    /// تجميد حساب عضو أو إعادة تفعيله — يمنع/يسمح بالدخول للتطبيق
    @discardableResult
    /// إيقاف الحساب ورفعه من السيرفر (`set_member_suspension`): الحالة + `frozen_reason` + إشعار العضو
    /// (الشروط ٢٠٢٦-١٠-٢٨) — للمالك والمدير
    func setMemberSuspension(memberId: UUID, suspend: Bool, reason: String?) async -> Bool {
        guard authVM?.canFreezeMembers == true else {
            Log.error("[MEMBER] رُفض الإيقاف: لا توجد صلاحية")
            return false
        }
        nonisolated struct Params: Encodable { let p_member: String; let p_suspend: Bool; let p_reason: String? }
        let trimmed = reason?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        do {
            _ = try await supabase
                .rpc("set_member_suspension",
                     params: Params(p_member: memberId.uuidString, p_suspend: suspend,
                                    p_reason: trimmed.isEmpty ? nil : trimmed))
                .execute()
            if let index = allMembers.firstIndex(where: { $0.id == memberId }) {
                allMembers[index].status = suspend ? .frozen : .active
            }
            return true
        } catch {
            Log.error("[MEMBER] فشل الإيقاف: \(error.localizedDescription)")
            errorMessage = AuthViewModel.serverMessage(error, fallback: L10n.t(
                "تعذّر تغيير حالة الحساب. حاول مرة أخرى.", "Couldn't change the account status. Please try again."))
            return false
        }
    }

    func setMemberStatus(memberId: UUID, status: FamilyMember.MemberStatus) async -> Bool {
        guard authVM?.canEditMembers == true else {
            Log.error("[MEMBER] تم رفض تغيير الحالة: لا توجد صلاحية")
            return false
        }
        let oldStatus = _memberById[memberId]?.status
        let memberName = _memberById[memberId]?.fourPartName ?? L10n.stored("عضو", "member")
        let memberEmail = _memberById[memberId]?.email

        do {
            try await supabase
                .from("profiles")
                .update(["status": AnyEncodable(status.rawValue)], returning: .minimal)
                .eq("id", value: memberId.uuidString)
                .execute()

            if let index = allMembers.firstIndex(where: { $0.id == memberId }) {
                allMembers[index].status = status
            }
            Log.info("[MEMBER] تم تغيير حالة \(memberId) إلى \(status.rawValue)")

            // إيميل للعضو (إذا عنده إيميل) + للإدارة
            if oldStatus != status {
                var emailPayload: [String: AnyEncodable] = [
                    "type": AnyEncodable("status_changed"),
                    "member_id": AnyEncodable(memberId.uuidString),
                    "member_name": AnyEncodable(memberName),
                    "old_status": AnyEncodable(oldStatus?.rawValue ?? "active"),
                    "new_status": AnyEncodable(status.rawValue)
                ]
                if let email = memberEmail, !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    emailPayload["member_email"] = AnyEncodable(email)
                }
                await authVM?.sendEventEmail(payload: emailPayload)
            }
            return true
        } catch {
            Log.error("[MEMBER] فشل تغيير الحالة: \(error.localizedDescription)")
            return false
        }
    }

    /// حالة العضو من السيرفر مباشرة — قد تتغيّر من السيرفر نفسه (حظر رقمه يجمّده: trg_freeze_member_on_ban)
    func fetchMemberStatus(memberId: UUID) async -> FamilyMember.MemberStatus? {
        struct Row: Decodable { let status: FamilyMember.MemberStatus? }
        guard let row: Row = try? await supabase
            .from("profiles")
            .select("status")
            .eq("id", value: memberId.uuidString)
            .single()
            .execute()
            .value else { return nil }
        if let status = row.status, let index = allMembers.firstIndex(where: { $0.id == memberId }) {
            allMembers[index].status = status
        }
        return row.status
    }

    // MARK: - Update Children Order
    
    // دالة لتحديث ترتيب الأبناء بناءً على القائمة الجديدة
    /// false = فشل حفظ ترتيب واحد على الأقل (السبب في `errorMessage`) — كرت العضو يعرضه بدل اهتزاز النجاح (نقد V3 ح٣)
    @discardableResult
    func updateChildrenOrder(for fatherId: UUID, newOrder: [FamilyMember]) async -> Bool {
        self.isLoading = true
        var failed: Error?
        
        // 1) تحديث الترتيب في الذاكرة مباشرة لظهور أسرع
        for (index, child) in newOrder.enumerated() {
            if let allIdx = self.allMembers.firstIndex(where: { $0.id == child.id }) {
                self.allMembers[allIdx].sortOrder = index
            }
        }
        if fatherId == self.currentUser?.id {
            self.currentMemberChildren = newOrder.enumerated().map { idx, child in
                var mutable = child
                mutable.sortOrder = idx
                return mutable
            }
        }
        self.objectWillChange.send()
        
        // 2) تحديث sort_order فعلياً في Supabase
        for (index, child) in newOrder.enumerated() {
            do {
                try await supabase
                    .from("profiles")
                    .update(["sort_order": AnyEncodable(index)], returning: .minimal)
                    .eq("id", value: child.id.uuidString)
                    .execute()
            } catch {
                Log.error("فشل تحديث ترتيب \(child.firstName) إلى \(index): \(error)")
                failed = failed ?? error
            }
        }
        if let failed {
            errorMessage = AuthViewModel.serverMessage(failed, fallback: L10n.t("تعذّر حفظ ترتيب الأبناء كاملاً. حاول مرة أخرى.",
                                                                                 "Couldn't save the whole order. Try again."))
        }
        
        // 3) مزامنة نهائية مع الشجرة بعد الحفظ (الفشل يرجع الترتيب كما هو على السيرفر)
        await fetchAllMembers(force: failed != nil)
        if fatherId == self.currentUser?.id {
            await fetchChildren(for: fatherId)
        }
        self.isLoading = false
        return failed == nil
    }
    
    // MARK: - Update Member Phone
    
    @discardableResult
    func updateMemberPhone(memberId: UUID, newPhone: String) async -> Bool {
        await updateMemberPhone(memberId: memberId, country: KuwaitPhone.defaultCountry, localPhone: newPhone)
    }

    /// يرجع نجاح حفظ الرقم — كانت الأخطاء (الحظر، رقم لعضو آخر، الشبكة) تُسجَّل فقط فتقول الشاشة «تغيّر الرقم»
    @discardableResult
    func updateMemberPhone(memberId: UUID, country: KuwaitPhone.Country, localPhone: String, silent: Bool = false) async -> Bool {
        guard NetworkMonitor.shared.requireOnline() else { return false }
        self.isLoading = true
        guard let normalizedPhone = KuwaitPhone.normalizedForStorage(country: country, rawLocalDigits: localPhone) else {
            Log.error("رقم الهاتف غير صالح للدولة المختارة.")
            self.isLoading = false
            return false
        }
        // التقط الرقم القديم قبل التحديث
        let oldPhone = _memberById[memberId]?.phoneNumber

        do {
            // 1) تحديث الهاتف + تتبع المدير
            var phoneUpdate: [String: AnyEncodable] = [
                "phone_number": AnyEncodable(normalizedPhone)
            ]
            phoneUpdate.merge(adminAuditFields(for: memberId)) { _, new in new }

            try await supabase
                .from("profiles")
                .update(phoneUpdate, returning: .minimal)
                .eq("id", value: memberId.uuidString)
                .execute()
            
            // 2) تفعيل العضو بعد إضافة الرقم — من «معلّق» فقط (فحص الثغرات ب-٣): كان تعديل
            //    الرقم يفك تجميد العضو (والمراقب يفكه هكذا). المجمّد والمفعّل لا تتغيّر حالتهما.
            let profileResponse: [FamilyMember] = try await supabase
                .from("members_masked") // الهاتف المخفي يُفرَّغ من السيرفر
                .select()
                .eq("id", value: memberId.uuidString)
                .limit(1)
                .execute()
                .value

            if let profile = profileResponse.first, profile.status == .pending || profile.status == nil {
                var activationPayload: [String: AnyEncodable] = [
                    "status": AnyEncodable("active")
                ]
                
                if profile.role == .pending {
                    activationPayload["role"] = AnyEncodable("member")
                }

                try await supabase
                    .from("profiles")
                    .update(activationPayload, returning: .minimal)
                    .eq("id", value: memberId.uuidString)
                    .or("status.is.null,status.eq.pending") // لو جُمّد في هذه اللحظة لا يُفك
                    .execute()

                // 3) اعتماد أي طلب انضمام معلق لنفس العضو
                _ = try? await supabase
                    .from("admin_requests")
                    .update(["status": AnyEncodable(ApprovalStatus.approved.rawValue)])
                    .eq("member_id", value: memberId.uuidString)
                    .eq("request_type", value: RequestType.joinRequest.rawValue)
                    .eq("status", value: ApprovalStatus.pending.rawValue)
                    .execute()
            }

            await fetchSingleMember(id: memberId)

            // إشعار المدراء بتغيير رقم الهاتف مع التفاصيل (يُتخطّى لو silent=true)
            if !silent {
                await notifyAdminsOfMemberEdit(
                    memberId: memberId,
                    kind: NotificationKind.adminEditPhone.rawValue,
                    title: L10n.stored("تعديل رقم الهاتف", "Phone Update"),
                    body: adminEditBody(verb: L10n.t("تم تعديل رقم الهاتف", "Phone number updated"), memberId: memberId),
                    changes: [
                        .init(field: "phone_number", before: oldPhone, after: normalizedPhone)
                    ]
                )
            }

            Log.info("تم تحديث الهاتف وتفعيل العضو للدخول المباشر")
        } catch {
            Log.error("خطأ تحديث الهاتف: \(error.localizedDescription)")
            self.isLoading = false
            return false
        }
        self.isLoading = false
        return true
    }

    // MARK: - Clear Member Phone

    @discardableResult
    func clearMemberPhone(memberId: UUID) async -> Bool {
        guard authVM?.isAdmin == true else { return false }
        isLoading = true
        defer { isLoading = false }
        do {
            nonisolated struct UnlinkResponse: Decodable { let ok: Bool }
            let response: UnlinkResponse = try await supabase.functions.invoke(
                "admin-unlink-phone", options: .init(body: ["memberId": memberId.uuidString.lowercased()])
            )
            guard response.ok else { throw NSError(domain: "PhoneUnlink", code: 1) }
            await fetchSingleMember(id: memberId)
            return true
        } catch {
            errorMessage = L10n.t("لم يكتمل فصل الهاتف. حاول مرة أخرى.", "Phone unlink is incomplete. Please retry.")
            return false
        }
    }

    // MARK: - Update Member Gender

    // MARK: - Update Member Email

    /// تحديث إيميل العضو — يستخدمه المستخدم نفسه من EditProfileView
    /// nil يعني حذف الإيميل
    func updateMemberEmail(memberId: UUID, email: String?) async {
        guard NetworkMonitor.shared.requireOnline() else { return }
        self.isLoading = true

        var emailUpdate: [String: AnyEncodable] = [
            "email": AnyEncodable(email)
        ]
        emailUpdate.merge(adminAuditFields(for: memberId)) { _, new in new }

        do {
            try await supabase
                .from("profiles")
                .update(emailUpdate, returning: .minimal)
                .eq("id", value: memberId.uuidString)
                .execute()

            await fetchSingleMember(id: memberId)
            Log.info("تم تحديث الإيميل")
        } catch {
            Log.error("خطأ تحديث الإيميل: \(error.localizedDescription)")
        }
        self.isLoading = false
    }

    /// يعلّم تاريخ وفاة العضو بأنه غير معروف — فيخرج من تقارير البيانات الناقصة
    /// يعلّم أن العضو لا توجد له صورة — فيخرج من تقارير البيانات الناقصة
    func setAvatarUnavailable(memberId: UUID) async {
        guard NetworkMonitor.shared.requireOnline() else { return }
        do {
            try await supabase
                .from("profiles")
                .update(["avatar_unavailable": AnyEncodable(true)], returning: .minimal)
                .eq("id", value: memberId.uuidString)
                .execute()
            if let idx = allMembers.firstIndex(where: { $0.id == memberId }) {
                allMembers[idx].avatarUnavailable = true
            }
            Log.info("عُلّم أن لا صورة للعضو \(memberId)")
        } catch {
            Log.error("فشل تعليم لا صورة: \(error)")
            self.errorMessage = L10n.t("تعذّر الحفظ", "Could not save")
        }
    }

    func setDeathDateUnknown(memberId: UUID) async {
        guard NetworkMonitor.shared.requireOnline() else { return }
        do {
            try await supabase
                .from("profiles")
                .update(["death_date_unknown": AnyEncodable(true)], returning: .minimal)
                .eq("id", value: memberId.uuidString)
                .execute()
            if let idx = allMembers.firstIndex(where: { $0.id == memberId }) {
                allMembers[idx].deathDateUnknown = true
            }
            Log.info("عُلّم تاريخ الوفاة غير معروف للعضو \(memberId)")
        } catch {
            Log.error("فشل تعليم تاريخ الوفاة غير معروف: \(error)")
            self.errorMessage = L10n.t("تعذّر الحفظ", "Could not save")
        }
    }

    /// يرجّع نجاح الحفظ — الفشل يضع `errorMessage` (رسالة السيرفر العربية، مثل رفض «شجرة العائلة للرجال فقط»
    /// hint `family_tree_men_only` حين يصير من له أب أنثى) ليعرضها المربّع، لا تسجيلاً فقط (K1)
    @discardableResult
    func updateMemberGender(memberId: UUID, gender: String, silent: Bool = false) async -> Bool {
        guard NetworkMonitor.shared.requireOnline() else {
            errorMessage = L10n.t("لا يوجد اتصال بالإنترنت.", "No internet connection.")
            return false
        }
        self.isLoading = true
        defer { self.isLoading = false }
        let oldGender = _memberById[memberId]?.gender

        var genderUpdate: [String: AnyEncodable] = [
            "gender": AnyEncodable(gender)
        ]
        genderUpdate.merge(adminAuditFields(for: memberId)) { _, new in new }

        do {
            try await supabase
                .from("profiles")
                .update(genderUpdate, returning: .minimal)
                .eq("id", value: memberId.uuidString)
                .execute()

            await fetchSingleMember(id: memberId)

            if !silent {
                await notifyAdminsOfMemberEdit(
                    memberId: memberId,
                    kind: NotificationKind.adminEdit.rawValue,
                    title: L10n.stored("تعديل الجنس", "Gender Update"),
                    body: adminEditBody(verb: L10n.t("تم تعديل الجنس", "Gender updated"), memberId: memberId),
                    changes: [
                        .init(field: "gender", before: oldGender, after: gender)
                    ]
                )
            }

            Log.info("تم تحديث الجنس")
            return true
        } catch {
            let pg = error as? PostgrestError
            Log.error("خطأ تحديث الجنس: \(error.localizedDescription) hint=\(pg?.hint ?? "-")")
            errorMessage = FamilyTreeMenOnly.genderFailureMessage(
                serverMessage: AuthViewModel.serverMessage(error, fallback: ""))
            return false
        }
    }

    // MARK: - Update Member Birth Date (simple string)

    func updateMemberBirthDate(memberId: UUID, birthDate: String) async {
        self.isLoading = true
        // التقط القيمة القديمة قبل التحديث
        let oldBirth = _memberById[memberId]?.birthDate

        var birthUpdate: [String: AnyEncodable] = [
            "birth_date": AnyEncodable(birthDate)
        ]
        birthUpdate.merge(adminAuditFields(for: memberId)) { _, new in new }

        do {
            try await supabase
                .from("profiles")
                .update(birthUpdate, returning: .minimal)
                .eq("id", value: memberId.uuidString)
                .execute()

            await fetchSingleMember(id: memberId)

            await notifyAdminsOfMemberEdit(
                memberId: memberId,
                kind: NotificationKind.adminEditDates.rawValue,
                title: L10n.stored("تعديل تاريخ الميلاد", "Birth Date Update"),
                body: adminEditBody(verb: L10n.t("تم تعديل تاريخ الميلاد", "Birth date updated"), memberId: memberId),
                changes: [
                    .init(field: "birth_date", before: oldBirth, after: birthDate)
                ]
            )

            Log.info("تم تحديث تاريخ الميلاد")
        } catch {
            Log.error("خطأ تحديث تاريخ الميلاد: \(error.localizedDescription)")
        }
        self.isLoading = false
    }

    // MARK: - له حساب دخول؟ (نقد V3 م-ج٢)

    /// `profile_has_login` على السيرفر (مسموح للمسجّلين — `20261024120000_descendant_edit_guard`): يقرأ `auth.users` نفسه،
    /// فلا يعدّ الحساب المحذوف (منصة التسجيل تبقى بعد الحذف) ولا يفوته من لا رقم له أو المتوفى أو ابن البنت.
    /// nil = تعذّر السؤال (لا اتصال أو خطأ) — المربّع يقول «تعذّر التحقق» ولا يسمح بالنقل
    func profileHasLogin(_ id: UUID) async -> Bool? {
        do {
            let has: Bool = try await supabase
                .rpc("profile_has_login", params: ["p_id": id.uuidString])
                .execute()
                .value
            return has
        } catch {
            Log.warning("[Members] تعذّر فحص حساب الدخول: \(error.localizedDescription)")
            return nil
        }
    }

    // MARK: - Update Member Father
    
    /// false = لم يُحفظ (السبب في `errorMessage`، ورسالة السيرفر العربية إن وُجدت — حارس روابط العائلة…). كان الخطأ يُبتلع
    /// فيظهر رفض السيرفر في كرت العضو نجاحاً (نقد V3 ح٣)
    /// بلا اتصال: `requireOnline()` يعرض تنبيهه العام وحده — لا `errorMessage` (كانت الرسالة تظهر مرتين، نقد V3 ت-ج٦)
    @discardableResult
    func updateMemberFather(memberId: UUID, fatherId: UUID?, silent: Bool = false) async -> Bool {
        guard NetworkMonitor.shared.requireOnline() else { return false }
        self.isLoading = true
        // التقط الأب القديم قبل التحديث (نستخدم اسمه لا UUID للعرض)
        let oldFatherName = _memberById[memberId]?.fatherId.flatMap { _memberById[$0]?.firstName }
        let newFatherName = fatherId.flatMap { _memberById[$0]?.firstName }

        // أعد بناء full_name للعضو نفسه — تغيير الأب يغيّر السلسلة:
        //   member.full_name = member.first_name + ' ' + new_father.full_name
        // (لو null/جذر شجرة → full_name = first_name فقط)
        let memberFirstName = _memberById[memberId]?.firstName ?? ""
        let newFatherFullName: String? = fatherId.flatMap { _memberById[$0]?.fullName }
        let rebuiltFullName: String = {
            let f = memberFirstName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let parentName = newFatherFullName else { return f }
            return f.isEmpty ? parentName : "\(f) \(parentName)"
        }()

        do {
            // نرسل الـ UUID كـ String، وإذا كان nil نرسل NULL للسيرفر
            // + نرسل full_name الجديد لتُفعّل trigger الـcascade على الذرّية
            var updateData: [String: AnyEncodable] = [
                "father_id": AnyEncodable(fatherId?.uuidString),
                "full_name": AnyEncodable(rebuiltFullName)
            ]
            updateData.merge(adminAuditFields(for: memberId)) { _, new in new }

            try await supabase
                .from("profiles")
                .update(updateData, returning: .minimal)
                .eq("id", value: memberId.uuidString)
                .execute()

            // الـtrigger السيرفري cascadeّت الذرّية. نجلب البيانات الكاملة المحدّثة.
            await fetchAllMembers(force: true)

            if !silent {
                await notifyAdminsOfMemberEdit(
                    memberId: memberId,
                    kind: NotificationKind.adminEditFather.rawValue,
                    title: L10n.stored("تعديل ولي الأمر", "Father Update"),
                    body: adminEditBody(verb: L10n.t("تم تعديل ولي الأمر", "Father reference updated"), memberId: memberId),
                    changes: [
                        .init(field: "father_id", before: oldFatherName, after: newFatherName)
                    ]
                )
            }

            Log.info("تم تحديث ربط الأب + إعادة بناء full_name → cascade للذرّية")
        } catch {
            Log.error("خطأ في ربط الأب: \(error.localizedDescription)")
            errorMessage = AuthViewModel.serverMessage(error, fallback: L10n.t("تعذّر حفظ ربط الأب. حاول مرة أخرى.",
                                                                                "Couldn't save the father link. Try again."))
            self.isLoading = false
            return false
        }
        self.isLoading = false
        return true
    }
    
    // MARK: - Update Member Health And Birth
    
    /// true = حُفظ على السيرفر (يُستخدم لعرض «إعلان وفاة» بعد تسجيل الوفاة)
    @discardableResult
    func updateMemberHealthAndBirth(
        memberId: UUID,
        birthDate: Date?,    // أصبح اختيارياً ليدعم "Not Available"
        isDeceased: Bool,
        deathDate: Date?     // أصبح اختيارياً ليدعم "Not Available"
    ) async -> Bool {
        guard NetworkMonitor.shared.requireOnline() else { return false }
        self.isLoading = true
        var saved = false

        // 1. تنسيق التواريخ
        let birthDateString = birthDate.map { DateHelper.format($0) }
        let deathDateString = isDeceased ? deathDate.map { DateHelper.format($0) } : nil
        
        // 2. تجهيز البيانات للإرسال
        // نستخدم Optional<String>.none لإرسال NULL لقاعدة البيانات عند عدم توفر التاريخ
        var updateData: [String: AnyEncodable] = [
            "birth_date": AnyEncodable(birthDateString ?? Optional<String>.none),
            "is_deceased": AnyEncodable(isDeceased)
        ]
        
        // إضافة تاريخ الوفاة بناءً على حالة الوفاة وتوفر التاريخ
        if isDeceased {
            updateData["death_date"] = AnyEncodable(deathDateString ?? Optional<String>.none)
        } else {
            updateData["death_date"] = AnyEncodable(Optional<String>.none)
        }

        // تتبع المدير إذا كان يعدل بيانات عضو آخر
        updateData.merge(adminAuditFields(for: memberId)) { _, new in new }

        do {
            // 3. التحديث في قاعدة بيانات Supabase
            try await supabase
                .from("profiles")
                .update(updateData, returning: .minimal)
                .eq("id", value: memberId.uuidString)
                .execute()
            
            // 4. تحديث القائمة المحلية فوراً
            await fetchSingleMember(id: memberId)
            Log.info("تم تحديث البيانات بنجاح (مع دعم التواريخ المفقودة)")
            saved = true
            
        } catch {
            Log.error("خطأ في تحديث البيانات: \(error.localizedDescription)")
        }
        
        self.isLoading = false
        return saved
    }
    
    // MARK: - Update Child Data
    
    /// - phoneNumber: `nil` = الرقم لم يتغيّر فلا يُرسل أبداً (فحص الثغرات ب-٢): رقم الابن
    ///   المخفي يصل للأب فارغاً من `members_masked`، فكان كل حفظ من «حسابي» يمسحه وينقفل
    ///   الدخول على الابن. نص فارغ = حذف مقصود لرقم كان ظاهراً.
    @discardableResult
    func updateChildData(
        member: FamilyMember,
        firstName: String,
        phoneNumber: String?,
        birthDate: String?,
        isDeceased: Bool,
        deathDate: String?,
        gender: String?
    ) async -> Bool {
        // تغيير الاسم الأول يستبدل بادئته في الاسم الكامل (PersonName القاعدة ١) — كان الاسم الكامل
        // يبقى القديم، وترايقر السيرفر يبني أسماء الذرّية من first_name فقط
        let renamedFullName = PersonName.replacingFirstName(
            in: member.fullName, old: member.firstName, new: firstName,
            fatherFullName: member.fatherId.flatMap { _memberById[$0]?.fullName })
        return await updateChildRow(id: member.id, fatherId: member.fatherId, fullName: renamedFullName,
                             firstName: firstName, phoneNumber: phoneNumber, birthDate: birthDate,
                             isDeceased: isDeceased, deathDate: deathDate, gender: gender)
    }

    /// نفس `updateChildData` بمعرّف الصف صراحةً — بعد نقل الابن بين الشجرتين
    /// (`moveChildGender`) يصير له معرّف جديد في `profiles`.
    @discardableResult
    func updateChildRow(
        id rowId: UUID,
        fatherId: UUID?,
        fullName: String,
        firstName: String,
        phoneNumber: String?,
        birthDate: String?,
        isDeceased: Bool,
        deathDate: String?,
        gender: String?
    ) async -> Bool {
        self.isLoading = true

        let safeFirstName = firstName.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalFullName = fullName.trimmingCharacters(in: .whitespacesAndNewlines)

        var payload: [String: AnyEncodable] = [
            "first_name": AnyEncodable(safeFirstName),
            "full_name": AnyEncodable(finalFullName),
            "birth_date": AnyEncodable(birthDate ?? Optional<String>.none),
            "is_deceased": AnyEncodable(isDeceased)
        ]
        if let phoneNumber {
            payload["phone_number"] = AnyEncodable(KuwaitPhone.normalizeForStorageFromInput(phoneNumber))
        }

        if isDeceased {
            payload["death_date"] = AnyEncodable(deathDate ?? Optional<String>.none)
        } else {
            payload["death_date"] = AnyEncodable(Optional<String>.none)
        }

        // تتبع المدير إذا كان يعدل بيانات عضو آخر
        payload.merge(adminAuditFields(for: rowId)) { _, new in new }

        do {
            try await supabase
                .from("profiles")
                .update(payload, returning: .minimal)
                .eq("id", value: rowId.uuidString)
                .execute()
        } catch {
            Log.error("خطأ تعديل بيانات الابن: \(error.localizedDescription)")
            // له حساب دخول (`descendant_has_account`) — الرسالة الموحّدة، وغيره الرسالة العامة في المربّع
            self.errorMessage = "\(error)".contains("descendant_has_account")
                ? Self.childHasAccountMessage(female: false) : nil
            self.isLoading = false
            return false
        }

        // تحديث الجنس بشكل منفصل (العمود قد لا يكون في schema cache)
        if let gender, !gender.isEmpty {
            var genderPayload: [String: AnyEncodable] = ["gender": AnyEncodable(gender)]
            genderPayload.merge(adminAuditFields(for: rowId)) { _, new in new }

            do {
                try await supabase
                    .from("profiles")
                    .update(genderPayload, returning: .minimal)
                    .eq("id", value: rowId.uuidString)
                    .execute()
            } catch {
                Log.warning("عمود gender غير متوفر: \(error.localizedDescription)")
            }
        }

        await fetchSingleMember(id: rowId)
        if let fatherId {
            await fetchChildren(for: fatherId)
        }

        self.isLoading = false
        return true
    }

    // MARK: - Move Child Gender (نقل بين الشجرتين)

    /// تغيير جنس ابن/ابنة = نقله بين الشجرة العامة وشجرة النساء عبر RPC السيرفر
    /// `move_child_gender(p_child_id uuid, p_to_gender text) → uuid` (مثل أندرويد):
    /// أنثى → صف جديد في `women_members` ويُحذف من `profiles` · ذكر → صف جديد في `profiles`
    /// (ينعكس لشجرة النساء تلقائياً)، والروابط يحفظها السيرفر. السيرفر يشترط `is_moderator()`
    /// والتطبيق يقصره على من يعدّل الشجرة (`canEditMembers`).
    /// يرجّع المعرّف بعد النقل (أو نفسه إن لم يتغيّر الجدول)، أو nil مع `errorMessage` —
    /// رسالة حماية روابط العائلة كما هي إن رفض السيرفر حذف من له أبناء/زوجة.
    func moveChildGender(childId: UUID, toGender: String) async -> UUID? {
        guard NetworkMonitor.shared.requireOnline() else { return nil }
        guard authVM?.canEditMembers == true else {
            errorMessage = L10n.t("تغيير الجنس للإدارة فقط.", "Only the administration can change gender.")
            return nil
        }
        struct Params: Encodable { let p_child_id: String; let p_to_gender: String }
        do {
            let newId: UUID = try await supabase
                .rpc("move_child_gender", params: Params(p_child_id: childId.uuidString, p_to_gender: toGender))
                .execute()
                .value
            Log.info("[Family] نقل ابن بين الشجرتين → \(toGender)")
            // انتقل لشجرة النساء → خرج من الشجرة العامة: إزالة محلية فورية ثم تحديث من السيرفر
            if toGender == "female", newId != childId {
                allMembers.removeAll { $0.id == childId }
                currentMemberChildren.removeAll { $0.id == childId }
                membersVersion += 1
            }
            await fetchAllMembers(force: true)
            return newId
        } catch {
            Log.error("[Family] خطأ نقل ابن بين الشجرتين: \(error.localizedDescription)")
            if let pg = error as? PostgrestError, pg.hint == "family_links_protected" {
                errorMessage = pg.message
            } else {
                // رفض السيرفر برسالة عربية (مثل «شجرة العائلة للرجال فقط») يُعرض كما هو — K1
                errorMessage = AuthViewModel.serverMessage(
                    error, fallback: L10n.t("فشل حفظ التعديلات. حاول مرة أخرى.", "Save failed. Try again."))
            }
            return nil
        }
    }

    // MARK: - Bulk Gender Update
    /// تحديث الجنس لمجموعة أعضاء دفعة واحدة
    func bulkUpdateGender(memberIds: Set<UUID>, gender: String) async -> Int {
        self.isLoading = true
        var successCount = 0

        for id in memberIds {
            var bulkUpdate: [String: AnyEncodable] = ["gender": AnyEncodable(gender)]
            bulkUpdate.merge(adminAuditFields(for: id)) { _, new in new }

            do {
                try await supabase
                    .from("profiles")
                    .update(bulkUpdate, returning: .minimal)
                    .eq("id", value: id.uuidString)
                    .execute()
                successCount += 1
            } catch {
                Log.error("فشل تحديث جنس العضو \(id): \(error.localizedDescription)")
            }
        }

        await fetchAllMembers(force: true)
        self.isLoading = false
        Log.info("تم تحديث الجنس لـ \(successCount)/\(memberIds.count) عضو")
        return successCount
    }
}
