import SwiftUI
import Combine

extension Notification.Name {
    /// رجع الاتصال بعد انقطاع مؤكَّد — حدّث البيانات (الملف + الأعضاء والأخبار والإشعارات)
    static let networkRestoredAfterHold = Notification.Name("networkRestoredAfterHold")
}

// MARK: - OfflineHold
// حال «بلا اتصال» المؤكَّدة للتطبيق كله (قرار المالك ٢٠٢٦-١٢-٠١ «شيل شاشة انتظار الاتصال»، الخيار «ب» — القواعد
// الخالصة في `OfflineRules.swift`):
//  · `isOffline` = لا اتصال بعد التأكد من الخادم (`confirmReachable`) ومهلة ثانيتين أثناء الاستخدام (تبديل واي فاي ↔ بيانات
//    لا يُظهر شيئاً) — يقرؤها السطر الهادئ تحت عنوان رأس التبويب (`OfflineQuietLine` في `MainHeaderView`).
//  · `lastRefreshed` = وقت حفظ نسخة الأعضاء (آخر بيانات وصلت من الخادم لهذا الحساب).
//  · الغطاء (شاشة البداية «لا يوجد اتصال» في نافذة مستقلّة فوق كل شيء) فقط حين لا شيء محفوظ يُعرض: الدخول والتسجيل.
//    التطبيق ببيانات الحساب لا يُغطّى أبداً لانقطاع الاتصال — عند الفتح ولا أثناء الاستخدام.
//  · عند رجوع الاتصال: يختفي السطر/الغطاء وحده ويُنشر `.networkRestoredAfterHold` (التطبيق يعيد فحص الملف ويحدّث
//    الأعضاء والأخبار والإشعارات — `FamilyTreeV2App`).

@MainActor
final class OfflineHold: ObservableObject {
    static let shared = OfflineHold()

    /// بلا اتصال (مؤكَّد)
    @Published private(set) var isOffline = false
    /// متى وصلت البيانات المعروضة من الخادم آخر مرة (نسخة الأعضاء المحفوظة) — nil = لا نسخة
    @Published private(set) var lastRefreshed: Date?

    static let fade: TimeInterval = 0.25

    private var window: UIWindow?
    private weak var previousKey: UIWindow?
    private var pending: Task<Void, Never>?
    private var probing: Task<Void, Never>?
    private var bag: AnyCancellable?
    private var statusBag: AnyCancellable?
    private weak var authVM: AuthViewModel?
    /// اتصلنا مرة على الأقل في هذه الجلسة — بعدها الانقطاع ينتظر مهلة قبل أن يظهر
    private var everOnline = false

    private init() {}

    func install(authVM: AuthViewModel) {
        self.authVM = authVM
        guard bag == nil else { return }
        let net = NetworkMonitor.shared
        bag = net.$isConnected.combineLatest(net.$hasStatus)
            .receive(on: RunLoop.main)
            .sink { [weak self] connected, known in
                guard known else { return }
                self?.update(connected: connected)
            }
        // الغطاء يتبع الشاشة: دخل الحساب (بيانات محفوظة) ← يرفع؛ خرج لشاشة الدخول وهو بلا اتصال ← يغطّي
        statusBag = authVM.$status.removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refreshCover() }
    }

    private func update(connected: Bool) {
        pending?.cancel()
        pending = nil
        if connected {
            everOnline = true
            goOnline()
            return
        }
        guard !isOffline else { return }
        // لا «بلا اتصال» قبل التأكد أن الخادم لا يرد فعلاً — مراقب الشبكة قد يخطئ والإنترنت شغّال
        // (طلب المالك ٢٠٢٦-١٠-٢٤ «لا يعلق ولا يثبت بصفحة»)
        let grace = OfflineRules.grace(everOnline: everOnline)
        pending = Task { [weak self] in
            if grace > 0 { try? await Task.sleep(nanoseconds: UInt64(grace * 1_000_000_000)) }
            guard !Task.isCancelled, !NetworkMonitor.shared.isConnected else { return }
            if await NetworkMonitor.shared.confirmReachable() { return }
            guard !Task.isCancelled, !NetworkMonitor.shared.isConnected else { return }
            self?.goOffline()
        }
    }

    private func goOffline() {
        isOffline = true
        refreshLastRefreshed()
        refreshCover()
        keepProbing()
    }

    private func goOnline() {
        probing?.cancel()
        probing = nil
        let wasOffline = isOffline
        isOffline = false
        refreshCover()
        guard wasOffline else { return }
        #if DEBUG
        // تجربة المحاكي بانقطاع مصطنع (`-tmpOfflineFrom`): لا تحديث من الخادم عند «الرجوع»
        if UserDefaults.standard.object(forKey: "tmpOfflineFrom") != nil { return }
        #endif
        NotificationCenter.default.post(name: .networkRestoredAfterHold, object: nil)
    }

    /// وقت آخر بيانات من الخادم = وقت حفظ نسخة الأعضاء لهذا الحساب (يُقرأ على طابور الكاش)
    private func refreshLastRefreshed() {
        Task { [weak self] in
            let saved = await CacheManager.shared.savedAtAsync(for: .members)
            guard let self, self.isOffline else { return }
            self.lastRefreshed = saved
        }
    }

    /// وبلا اتصال: تأكيد كل لحظات — يرجع التطبيق وحده ولو لم يبلّغ مراقب الشبكة بعودة الاتصال
    private func keepProbing() {
        probing?.cancel()
        probing = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(OfflineRules.probeEverySeconds * 1_000_000_000))
                guard !Task.isCancelled, self?.isOffline == true else { return }
                // النجاح يصحّح `isConnected` فيصل للمشترك أعلاه فيختفي السطر/الغطاء
                await NetworkMonitor.shared.confirmReachable()
            }
        }
    }

    // MARK: - الغطاء (لا شيء محفوظ يُعرض)

    private var screen: OfflineRules.Screen {
        switch authVM?.status {
        case .unauthenticated?, .authenticatedNoProfile?: return .signIn
        case .checking?, nil: return .launchCheck
        default: return .content
        }
    }

    private func refreshCover() {
        if OfflineRules.coversApp(offline: isOffline, screen: screen) { showCover() } else { hideCover() }
    }

    private func showCover() {
        guard window == nil, let authVM,
              let scene = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive })
                ?? UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first
        else { return }
        // لوحة المفاتيح نافذة فوق الكل — تُغلق (النص المكتوب يبقى في حقله)
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        previousKey = scene.windows.first(where: \.isKeyWindow)
        let lang = LanguageManager.shared
        let root = SplashScreenView(waitingForNetwork: true)
            .environmentObject(authVM)
            .environment(\.locale, lang.locale)
            .environment(\.layoutDirection, lang.layoutDirection)
            .font(DS.Font.body)
        let host = UIHostingController(rootView: root)
        let w = UIWindow(windowScene: scene)
        w.windowLevel = .alert + 2          // فوق نافذة المربّعات والتنبيهات (`DSPopupPresenter` = .alert + 1)
        w.overrideUserInterfaceStyle = DSPopupPresenter.appInterfaceStyle(in: scene)
        w.rootViewController = host
        w.alpha = everOnline ? 0 : 1        // عند الفتح: نفس شاشة البداية تحتها، فلا تلاشي
        w.makeKeyAndVisible()
        window = w
        if everOnline { UIView.animate(withDuration: Self.fade) { w.alpha = 1 } }
    }

    private func hideCover() {
        guard let w = window else { return }
        window = nil
        UIView.animate(withDuration: Self.fade, animations: { w.alpha = 0 }) { [weak self] _ in
            w.isHidden = true
            w.rootViewController = nil
            self?.previousKey?.makeKey()
        }
    }
}
