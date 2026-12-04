//
//  FamilyTreeV2App.swift
//  FamilyTreeV2
//
//  Created by HASAN on 13/02/2026.
//

import SwiftUI
import UserNotifications
import Combine

@main
struct FamilyTreeV2App: App {
    @UIApplicationDelegateAdaptor(PushNotificationDelegate.self) var pushDelegate
    @StateObject private var appState = AppState()
    @ObservedObject private var langManager = LanguageManager.shared
    @AppStorage("appearanceMode") private var appearanceMode: String = "system"

    // Deep link handling is done via NotificationCenter → TreeView

    init() {
        // بلاغات الأعطال أولاً — قبل أي شيء آخر ليُلتقط أي عطل عند الإقلاع
        CrashReporting.start()
        #if DEBUG
        DebugPerfBench.runIfRequested()
        #endif
    }

    private var preferredScheme: ColorScheme? {
        switch appearanceMode {
        case "light":
            return .light
        case "dark":
            return .dark
        default:
            return nil
        }
    }

    /// تاب الإدارة ثم «طلبات المراجعة» — نفس «فتح» الطلب من الإشعار («مسار الموافقات»)، وعلى الطلب نفسه إن عُرف
    /// (`AdminAllRequestsView(focusId:)`)
    private static func openAdminReview(requestId: String? = nil) {
        NotificationCenter.default.post(name: .openAdminRequests, object: nil)
        var info: [String: String] = ["kind": NotificationKind.adminRequest.rawValue]
        if let requestId { info["request_id"] = requestId }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            NotificationCenter.default.post(name: .openAdminReviewForKind, object: nil, userInfo: info)
        }
    }

    /// نقر إشعار KWT SMS («رصيد رسائل الدخول منخفض»، «محاولات دخول مريبة») ← تاب الإدارة ثم صفحة الرسائل (ومحاولات الدخول
    /// فوقها للمريبة). يصل المالك والمدير فقط، والتاب يتحقّق من الصلاحية
    private static func routePushTap(_ object: Any?) {
        guard let info = object as? [AnyHashable: Any], let kind = info["kind"] as? String else { return }
        // موافقة ولي الأمر ← «حسابي» (بعد أن تستقرّ الواجهة إن فُتح التطبيق من الإشعار)
        if kind == NotificationKind.guardianConsent.rawValue {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                NotificationCenter.default.post(name: .openProfileTab, object: nil)
            }
            return
        }
        // «طلب تغيير الصورة الشخصية» ← مربّع تغيير الصورة (`PhotoReminderGate`، ما دام الطلب مفتوحاً)
        if kind == NotificationKind.photoChangeRequest.rawValue {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                NotificationCenter.default.post(name: .openPhotoChangeRequest, object: nil)
            }
            return
        }
        guard AdminNotices.ownerSystemKinds.contains(kind) else { return }
        NotificationCenter.default.post(name: .openAdminRequests, object: nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            NotificationCenter.default.post(name: .openAdminReviewForKind, object: nil, userInfo: ["kind": kind])
        }
    }

    /// يفرض النمط على UIWindow — يضمن تطبيقه على الشيتات والتنبيهات أيضاً
    private func applyWindowStyle() {
        // المكان الواحد لتطبيق الوضع على كل النوافذ (`AppAppearance`)
        AppAppearance.apply(appearanceMode, animated: false)
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .id(appState.sessionRevision)
                .environmentObject(appState.authVM)
                .environmentObject(appState.memberVM)
                .environmentObject(appState.newsVM)
                .environmentObject(appState.notificationVM)
                .environmentObject(appState.adminRequestVM)
                .environmentObject(appState.projectsVM)
                .environmentObject(appState.appSettingsVM)
                .environment(\.locale, langManager.locale)
                .environment(\.layoutDirection, langManager.layoutDirection)
                .environment(\.multilineTextAlignment, langManager.selectedLanguage == "ar" ? .leading : .trailing)
                // الخط الافتراضي لكل نص بلا خط محدّد (نصوص، حقول، أزرار) = خط الهوية بدور «نص»
                // — خط واحد في التطبيق كله (طلب المالك ٢٠٢٦-١٠-٠٧)
                .font(DS.Font.body)
                .preferredColorScheme(preferredScheme)
                #if DEBUG
                .debugAdminProbeRoot()   // أعلام -tmp* لفحص لوحة الإدارة (Core/DebugAdminProbe.swift): سطر الإقلاع والشارة ومقياس المكدس
                #endif
                // preferredColorScheme وحده لا يصل للشيتات والتنبيهات المقدَّمة من UIKit،
                // فنفرض النمط على النافذة نفسها ليشمل كل ما يُعرض فوقها.
                .onChange(of: appearanceMode) { _ in applyWindowStyle() }
                .onAppear {
                    applyWindowStyle()
                    // الضغط في أي مكان يُخفي لوحة المفاتيح (طلب المالك)
                    KeyboardDismisser.shared.install()
                    // لمسة إصبع من قرصة الشجرة على صورة شخص لا تُحسب ضغطة (طلب المالك ٢٠٢٦-١٠-٠٩)
                    TreeTapGuard.install()
                    // بلا اتصال: التطبيق يعمل على آخر بيانات محفوظة وسطر «بدون اتصال» تحت عنوان رأس التبويب؛ الغطاء على
                    // شاشة الدخول والتسجيل وحدها (`OfflineHold`، قرار المالك ٢٠٢٦-١٢-٠١)
                    OfflineHold.shared.install(authVM: appState.authVM)
                }
                .onReceive(NotificationCenter.default.publisher(for: .networkRestoredAfterHold)) { _ in
                    Task {
                        await self.appState.authVM.checkUserProfile()
                        guard self.appState.authVM.status == .fullyAuthenticated else { return }
                        async let m: () = self.appState.memberVM.fetchAllMembers(force: true)
                        async let n: () = self.appState.newsVM.fetchNews(force: true)
                        async let notif: () = self.appState.notificationVM.fetchNotifications(force: true)
                        _ = await (m, n, notif)
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
                    Task {
                        try? await UNUserNotificationCenter.current().setBadgeCount(0)
                        // تحديث الجلسة أولاً (لازم قبل الباقي)
                        await self.appState.authVM.refreshSessionIfNeeded()
                        // الباقي بالتوازي
                        async let d: () = self.appState.notificationVM.verifyDeviceAuthorization()
                        async let p: () = self.appState.authVM.checkUserProfile()
                        async let t: () = self.appState.notificationVM.reRegisterPushTokenIfNeeded()
                        // صلاحياتي في الإدارة (عضو الفريق) — يصله تغيير المالك عند الرجوع للتطبيق (المنتقد ٢)
                        async let perms: () = AdminMyPermissions.shared.refresh(for: self.appState.authVM.currentUser)
                        _ = await (d, p, t, perms)
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: .didReceiveAPNSToken)) { note in
                    guard let token = note.object as? String else { return }
                    Task { await self.appState.notificationVM.registerPushToken(token) }
                }
                .onReceive(NotificationCenter.default.publisher(for: .didReceivePushNotification).merge(with: NotificationCenter.default.publisher(for: .didTapPushNotification))) { note in
                    if note.name == .didTapPushNotification { Self.routePushTap(note.object) }
                    Task {
                        // تحديث الإشعارات + الأعضاء معاً (قد يصل push بطلب انضمام جديد)
                        async let n: () = self.appState.notificationVM.fetchNotifications(force: true)
                        async let m: () = self.appState.memberVM.fetchAllMembers(force: true)
                        _ = await (n, m)
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: .didTapApproveRequestAction)) { note in
                    guard let userInfo    = note.userInfo,
                          let idString    = userInfo["request_id"]   as? String,
                          let requestId   = UUID(uuidString: idString),
                          let requestType = userInfo["request_type"] as? String else { return }

                    // «مسار الموافقات» شغّال: لا قبول سريع من الإشعار لأنواع المسار (الانضمام كان يتجاوز
                    // حارس السيرفر) — يُفتح الطلب في «طلبات المراجعة» ليمشي بخطوات دوره
                    if self.appState.adminRequestVM.approvalsWorkflowOn,
                       ApprovalWorkflow.specialistRole(for: requestType) != nil {
                        Self.openAdminReview()
                        return
                    }

                    // طلبات الانضمام/الربط: ما نوافق مباشرة — نفتح شيت التطابقات
                    // عشان المدير يقرر: ربط بعضو موجود أو موافقة كعضو جديد.
                    let isJoinOrLink = requestType == "join_request" || requestType == "link_request"
                    if isJoinOrLink {
                        self.appState.notificationVM.pendingJoinDeepLinkRequestId = requestId
                        NotificationCenter.default.post(name: .openHomeNotificationsCenter, object: nil)
                        Task {
                            async let n: () = self.appState.notificationVM.fetchNotifications(force: true)
                            async let m: () = self.appState.memberVM.fetchAllMembers(force: true)
                            _ = await (n, m)
                        }
                        return
                    }

                    // باقي أنواع الطلبات: موافقة كاملة تطبّق التعديل (لا تغيير الحالة فقط) — والإخفاء وبلاغ الخبر/التعليق
                    // لا يُقبلان من الإشعار: يُفتح «الوارد» على الطلب نفسه (مربّعه بتأكيده الثاني، الدفعة ٢)
                    Task {
                        let outcome = await self.appState.adminRequestVM.pushApprove(requestId: requestId, requestType: requestType)
                        switch outcome {
                        case .approved:
                            async let n: () = self.appState.notificationVM.fetchNotifications(force: true)
                            async let m: () = self.appState.memberVM.fetchAllMembers(force: true)
                            _ = await (n, m)
                        case .openInInbox:
                            Self.openAdminReview(requestId: idString)
                        case .stays:
                            break
                        }
                    }
                }
                // لا «رفض» من شاشة القفل (فحص الثغرات ب-١): كان يفصل الأبناء ثم يحذف بلا تحقق
                // أن الطلب معلّق، وللمراقب والمشرف، بلا تأكيد، والأخطاء مخفية. الإشعار يفتح المراجعة.
                .onReceive(NotificationCenter.default.publisher(for: .didTapOpenRequestAction)) { note in
                    // طلبات الانضمام/الربط: نفتح مركز الإشعارات + شيت التفاصيل (لرؤية التطابقات)
                    // باقي الطلبات: تاب الإدارة ثم «طلبات المراجعة» نفسها (القبول/الرفض بتأكيد من هناك)
                    let userInfo = note.userInfo ?? [:]
                    let requestType = userInfo["request_type"] as? String
                    let requestIdString = userInfo["request_id"] as? String
                    let isJoinOrLink = requestType == "join_request" || requestType == "link_request"
                    // «مسار الموافقات» شغّال: الانضمام أيضاً يُفتح في «طلبات المراجعة» (لا ربط مباشر من الإشعار)
                    let workflowOn = self.appState.adminRequestVM.approvalsWorkflowOn

                    if isJoinOrLink, !workflowOn, let rid = requestIdString.flatMap(UUID.init(uuidString:)) {
                        // خزّن الـ requestId عشان NotificationsCenterView يفتح الشيت تلقائياً
                        self.appState.notificationVM.pendingJoinDeepLinkRequestId = rid
                        NotificationCenter.default.post(name: .openHomeNotificationsCenter, object: nil)
                    } else {
                        NotificationCenter.default.post(name: .openAdminRequests, object: nil)
                        // بعد ظهور تاب الإدارة: ادفع شاشة «طلبات المراجعة» (نفس مهلة صلة القرابة)
                        // «الوارد» على الطلب نفسه إن عُرف معرّفه (إعادة تصميم اللوحة ٢٠٢٦-١٠-٢٠)
                        var info: [String: String] = ["kind": NotificationKind.adminRequest.rawValue]
                        if let requestIdString { info["request_id"] = requestIdString }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                            NotificationCenter.default.post(name: .openAdminReviewForKind, object: nil, userInfo: info)
                        }
                    }

                    Task {
                        async let n: () = self.appState.notificationVM.fetchNotifications(force: true)
                        async let m: () = self.appState.memberVM.fetchAllMembers(force: true)
                        _ = await (n, m)
                    }
                }
                // Deep Link — QR Code → فتح الشجرة وعرض صلة القرابة
                .onOpenURL { url in
                    // familytree://member/{memberId}
                    guard url.scheme == "familytree",
                          url.host == "member",
                          let idString = url.pathComponents.last,
                          let memberId = UUID(uuidString: idString)
                    else { return }

                    Task { @MainActor in
                    // العضو قد لا يكون محمّلاً (فتح بارد من كاميرا النظام) —
                    // نجلبه من السيرفر بدل الخروج صامتاً بلا أي أثر.
                    var resolved = appState.memberVM.member(byId: memberId)
                    if resolved == nil {
                        await appState.memberVM.fetchSingleMember(id: memberId)
                        resolved = appState.memberVM.member(byId: memberId)
                    }
                    guard let member = resolved,
                          let currentUser = appState.authVM.currentUser else {
                        Log.warning("[DeepLink] تعذّر إيجاد العضو: \(memberId)")
                        return
                    }

                    Log.info("[DeepLink] فتح عضو: \(member.firstName)")

                    // حساب صلة القرابة
                    let result = await KinshipCalculator.familyTree(
                        from: currentUser,
                        to: member,
                        lookup: appState.memberVM._memberById
                    )
                    var pathIds = result.pathA.map(\.id) + result.pathB.map(\.id)
                    pathIds.append(currentUser.id)
                    pathIds.append(member.id)

                    // مهلة قصيرة حتى تجهز الواجهة — ثم تاب الشجرة يفتح ويرسم المسار
                    try? await Task.sleep(nanoseconds: 500_000_000)
                    NotificationCenter.default.post(
                        name: .requestKinshipPath,
                        object: nil,
                        userInfo: [
                            "memberId": member.id,
                            "relationship": result.relationship,
                            "pathIds": pathIds,
                            "viaMother": result.viaMother
                        ]
                    )
                    }
                }
        }
    }
}
