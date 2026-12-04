import SwiftUI
import Combine
import Supabase

// MARK: - «أكمل بيانات أسرتك»: المتجر الواحد (مواصفة daughter-onboarding النسخة ٣، §٢-١ و§١-٤ ج)
//
// السيرفر يقرّر من تظهر لها البطاقة (`my_daughter_family()` — المقبولات بالمسار الجديد وحدهن، و`null` لغيرهن).
// المسودة على السيرفر: `save_daughter_family_draft(p_draft, p_step)` مع كل «التالي» و«أكمل لاحقاً»، والإرسال
// `submit_daughter_family()`، وأبناء الزوج `daughter_family_husband_children(p_man_id)` بعد حفظ الزوج في المسودة.
// قبل نشر الدوال (أو أي فشل في القراءة): لا بطاقة ولا تغيير على أي شاشة — الرئيسية والملف كما هما.

@MainActor
final class DaughterFamilyStore: ObservableObject {
    static let shared = DaughterFamilyStore()

    typealias R = DaughterFamilyRules

    /// nil = لا بطاقة (لا صفّ، أو الدالة غير منشورة بعد، أو قُرّر)
    @Published private(set) var state: R.State?
    /// «لاحقاً» في بطاقة الرئيسية (س١٤) — في الذاكرة فقط، فيعود مع الفتح التالي للتطبيق
    @Published var homeHiddenThisLaunch = false
    /// فُتح الاستكمال من البطاقة — الخطوة التي يبدأ منها (nil = بلا فتح)
    @Published var openAt: R.Step?
    /// أبناء كل رجل محفوظ في المسودة (`daughter_family_husband_children`) — بعد حفظه فقط
    @Published private(set) var childrenByMan: [UUID: [R.TreeChild]] = [:]
    /// أسماء العرض لمن اختارتهم من الشجرة (الزوج، أبو الأم) — لا تُرسل، للمراجعة والبطاقة فقط
    @Published var pickedNames: [UUID: String] = [:]

    private let client = SupabaseConfig.client
    // Invalidate pending responses as well as cached state when accounts change.
    private var accountId: UUID?
    private var sessionGeneration = UUID()

    private func prepareSession() -> UUID {
        let id = client.auth.currentUser?.id
        if id != accountId {
            clear()
            accountId = id
        }
        return sessionGeneration
    }

    private func isCurrent(_ generation: UUID) -> Bool {
        generation == sessionGeneration && accountId != nil && accountId == client.auth.currentUser?.id
    }
    private var accessSub: AnyCancellable?

    init() {
        // «صلاحيات الأعضاء حسب الفئة»: إقفال «عائلتي» يخفي البطاقة والدخول (`memberSees(.profileMyFamily)`)
        accessSub = MemberAccessStore.shared.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
    }

    // MARK: القراءة

    func refresh() async {
        #if DEBUG
        if previewLocked { return }
        #endif
        let generation = prepareSession()
        guard accountId != nil else { return }
        do {
            let data = try await client.rpc("my_daughter_family").execute().data
            guard isCurrent(generation) else { return }
            let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !text.isEmpty, text != "null" else {
                state = nil
                return
            }
            state = try JSONDecoder().decode(R.State.self, from: data)
        } catch {
            // قبل نشر الدالة أو بلا اتصال: لا بطاقة جديدة، وما ظهر قبلها يبقى
            if !ErrorHelper.isCancellation(error) {
                Log.warning("[DaughterFamily] my_daughter_family: \(error.localizedDescription)")
            }
        }
    }

    /// تظهر بطاقة الرئيسية؟ (قبل الإرسال، وما لم تُخفَ بـ«لاحقاً»، و«عائلتي» ظاهرة لفئتها)
    var showsHomeCard: Bool {
        R.showsHomeCard(state, hiddenThisLaunch: homeHiddenThisLaunch, sees: MemberAccessStore.shared.sees(.profileMyFamily))
    }

    /// تحلّ بطاقة الملف مكان «الأسرة»؟ (حتى القرار)
    var showsProfileCard: Bool { R.showsProfileCard(state, sees: MemberAccessStore.shared.sees(.profileMyFamily)) }

    // MARK: الفتح

    /// البطاقة ← الاستكمال: المسودة الفارغة من البداية، وإلا من الخطوة المحفوظة؛ طلب المراجعة/الرفض على أول خطوة طُلبت أو المراجعة
    func open() {
        guard let s = state, showsProfileCard else { return }
        switch s.status {
        case .open: openAt = s.started ? R.resolve(s.step, in: s.steps) : .intro
        case .infoRequested: openAt = R.askEntry(s)
        case .rejected, .submitted: openAt = .review
        case .done: openAt = nil
        }
    }

    func close() { openAt = nil }

    /// حساب آخر (أو رجل): لا شيء من حساب سابق يبقى
    func clear() {
        #if DEBUG
        if previewLocked { return }
        #endif
        sessionGeneration = UUID()
        accountId = nil
        state = nil
        openAt = nil
        childrenByMan = [:]
        pickedNames = [:]
        homeHiddenThisLaunch = false
    }

    /// «لاحقاً» في بطاقة الرئيسية
    func hideHomeCard() { homeHiddenThisLaunch = true }

    // MARK: الحفظ والإرسال

    nonisolated private struct SaveParams: Encodable {
        let p_draft: DaughterFamilyRules.Draft
        let p_step: String
    }

    enum SaveOutcome: Equatable {
        case saved
        /// بلا اتصال (أو انقطع) — سطر «لم تُحفظ المسودة — تحقّقي من الاتصال»
        case offline
        /// رفض السيرفر — نصّه العربي الرسمي (`private.daughter_family_fail`)
        case rejected(String)
    }

    /// يحفظ المسودة والخطوة — الفشل يُبقي ما كُتب: الانقطاع سطر الاتصال، ورفض السيرفر نصّه
    func save(_ draft: R.Draft, step: R.Step) async -> SaveOutcome {
        let clean = R.cleaned(draft)
        #if DEBUG
        if previewLocked {
            state?.draft = clean
            state?.step = step
            return previewSaveFails ? .offline : .saved
        }
        #endif
        let generation = prepareSession()
        guard accountId != nil else { return .offline }
        do {
            let data = try await client.rpc("save_daughter_family_draft",
                                            params: SaveParams(p_draft: clean, p_step: step.rawValue)).execute().data
            guard isCurrent(generation) else { return .offline }
            let stamp = String(data: data, encoding: .utf8)?.trimmingCharacters(in: CharacterSet(charactersIn: "\" \n"))
            state?.draft = clean
            state?.step = step
            state?.updatedAt = stamp
            return .saved
        } catch {
            if !ErrorHelper.isCancellation(error) {
                Log.warning("[DaughterFamily] save_daughter_family_draft: \(error.localizedDescription)")
            }
            guard isCurrent(generation) else { return .offline }
            // ردّ من السيرفر برمز = رفض؛ غيره (شبكة، مهلة، إلغاء) = انقطاع
            if let pg = error as? PostgrestError, pg.hint != nil || pg.code != nil {
                if pg.hint == "not_allowed" { Task { await refresh() } }
                return .rejected(R.message(hint: pg.hint, serverMessage: pg.message))
            }
            return .offline
        }
    }

    nonisolated private struct SubmitResult: Decodable {
        let requestId: UUID?
        let done: Bool?
        enum CodingKeys: String, CodingKey { case requestId = "request_id", done }
    }

    enum SubmitOutcome: Equatable {
        case sent
        /// لا بنود (كل ما كتبته مسجّل في الشجرة) — اكتمل بلا طلب: يُغلق الاستكمال برسالة نجاح، ويعود «الأسرة»
        case completed
        /// بلا اتصال — الرسالة العلوية ظهرت (`requireOnline`)، ولا سطر في المربّع
        case offline
        case failed(String)
    }

    /// «إرسال للإدارة» — الخطأ رسالة رسمية بالـhint
    func submit() async -> SubmitOutcome {
        guard NetworkMonitor.shared.requireOnline() else { return .offline }
        #if DEBUG
        if previewLocked {
            if previewCompletes { state = nil; return .completed }
            state?.status = .submitted
            return .sent
        }
        #endif
        let generation = prepareSession()
        guard accountId != nil else { return .offline }
        do {
            let r: SubmitResult = try await client.rpc("submit_daughter_family").execute().value
            guard isCurrent(generation) else { return .offline }
            homeHiddenThisLaunch = false
            if r.done == true && r.requestId == nil {
                // اكتمل بلا طلب: لا بطاقة، والمتجر يعود فارغاً (يُغلق الاستكمال من التدفّق)
                state = nil
                return .completed
            }
            state?.status = .submitted
            state?.requestId = r.requestId ?? state?.requestId
            Task { await refresh() }
            return .sent
        } catch {
            guard isCurrent(generation) else { return .offline }
            let pg = error as? PostgrestError
            if !ErrorHelper.isCancellation(error) {
                Log.warning("[DaughterFamily] submit_daughter_family: \(pg?.hint ?? error.localizedDescription)")
            }
            return .failed(R.message(hint: pg?.hint, serverMessage: pg?.message))
        }
    }

    // MARK: أبناء الزوج (بعد حفظ الرجل في المسودة — السيرفر يرفض غيره)

    nonisolated private struct ManParams: Encodable { let p_man_id: String }

    func husbandChildren(_ manId: UUID, force: Bool = false) async -> [R.TreeChild]? {
        #if DEBUG
        if previewLocked { return childrenByMan[manId] }
        #endif
        let generation = prepareSession()
        guard accountId != nil else { return nil }
        if !force, let cached = childrenByMan[manId] { return cached }
        do {
            let rows: [R.TreeChild] = try await client.rpc("daughter_family_husband_children",
                                                          params: ManParams(p_man_id: R.idText(manId))).execute().value
            guard isCurrent(generation) else { return nil }
            childrenByMan[manId] = rows
            return rows
        } catch {
            if !ErrorHelper.isCancellation(error) {
                Log.warning("[DaughterFamily] daughter_family_husband_children: \(error.localizedDescription)")
            }
            return nil
        }
    }

    func children(of manId: UUID?) -> [R.TreeChild] {
        manId.flatMap { childrenByMan[$0] } ?? []
    }

    // MARK: معاينة DEBUG (`-uiPreviewFamily`) — بلا سيرفر

    #if DEBUG
    private var previewLocked = false
    private var previewSaveFails = false
    private var previewCompletes = false

    func preview(_ s: R.State?, children: [UUID: [R.TreeChild]] = [:], names: [UUID: String] = [:], saveFails: Bool = false,
                 completes: Bool = false) {
        previewLocked = true
        previewSaveFails = saveFails
        previewCompletes = completes
        state = s
        childrenByMan = children
        pickedNames = names
    }
    #endif
}

// MARK: - البوابة: يُفتح الاستكمال من البطاقة وحدها، ويُحدَّث المتجر عند الفتح والرجوع وكل إشعار

private struct FamilyCompletionGate: ViewModifier {
    @ObservedObject private var store = DaughterFamilyStore.shared
    @EnvironmentObject private var authVM: AuthViewModel

    /// للنساء المفعّلات وحدهن — الرجال والمعلّقون بلا نداء إضافي
    private var eligibleAccount: Bool {
        guard let me = authVM.currentUser else { return false }
        return me.isFemale && me.role != .pending
    }

    private func reload() async {
        if eligibleAccount { await store.refresh() } else { store.clear() }
    }

    func body(content: Content) -> some View {
        content
            .task(id: authVM.currentUser?.id) { await reload() }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
                Task { await reload() }
            }
            .onReceive(NotificationCenter.default.publisher(for: .didReceivePushNotification)) { _ in
                Task { await reload() }
            }
            .fullScreenCover(isPresented: Binding(get: { store.openAt != nil }, set: { if !$0 { store.close() } })) {
                FamilyCompletionFlow()
                    .interactiveDismissDisabled()
            }
    }
}

extension View {
    /// «أكمل بيانات أسرتك» — تفتحه البطاقة في الرئيسية أو الملف (لا يفرض نفسه عند الفتح)
    func familyCompletionGate() -> some View { modifier(FamilyCompletionGate()) }
}
