import Foundation

// MARK: - OfflineRules — قواعد «بلا اتصال» الخالصة
// قرار المالك ٢٠٢٦-١٢-٠١ «شيل شاشة انتظار الاتصال» (الخيار «ب»): بلا اتصال يفتح التطبيق ويعمل على آخر بيانات
// محفوظة، وتحت عنوان رأس التبويب سطر هادئ «بدون اتصال · آخر تحديث 9:12» يختفي وحده عند رجوع الاتصال — بلا شرائط
// حمراء/خضراء (أُزيلت ٢٠٢٦-١٠-٠٨). غطاء «لا يوجد اتصال» (شاشة البداية) يبقى فقط حين لا شيء محفوظ يُعرض: شاشة الدخول
// والتسجيل (أول فتح، بعد تسجيل الخروج). فحص «جاري التحقق» بلا نسخة محفوظة له حالته على شاشة البداية («تعذّر الاتصال»).
// التطبيق (النافذة والسطر) في `OfflineHold.swift` و`OfflineQuietLine.swift`. فحص بلا محاكي:
//   xcrun swiftc -D ADMIN_LOGIC_TEST -o /tmp/offline-line \
//     FamilyTreeV2/FamilyTreeV2/Views/Features/Admin/AdminContracts.swift \
//     FamilyTreeV2/FamilyTreeV2/Core/OfflineRules.swift tests/offline-line/main.swift && /tmp/offline-line

nonisolated enum OfflineRules {
    /// ما تعرضه الشاشة تحت الغطاء
    enum Screen: Equatable {
        /// «جاري التحقق» (شاشة البداية نفسها — بلا نسخة محفوظة تعرض «تعذّر الاتصال» وحدها)
        case launchCheck
        /// الدخول والتسجيل — لا بيانات محفوظة تُعرض
        case signIn
        /// التطبيق ببيانات الحساب (التبويبات، الانتظار، المجمّد، الأجهزة)
        case content
    }

    /// انقطاع قصير أثناء الاستخدام (تبديل واي فاي ↔ بيانات) لا يُظهر شيئاً. عند الفتح بلا اتصال: فوراً.
    static let graceSeconds: Double = 2
    static func grace(everOnline: Bool) -> Double { everOnline ? graceSeconds : 0 }

    /// وبلا اتصال (مؤكَّد): كل كم ثانية يُسأل الخادم — يختفي السطر ولو لم يبلّغ مراقب الشبكة برجوع الاتصال
    static let probeEverySeconds: Double = 5

    /// غطاء «لا يوجد اتصال» فوق التطبيق — فقط حين لا شيء محفوظ يُعرض
    static func coversApp(offline: Bool, screen: Screen) -> Bool { offline && screen == .signIn }

    /// السطر الهادئ تحت عنوان رأس التبويب
    static func showsLine(offline: Bool, screen: Screen) -> Bool { offline && screen == .content }

    static var offlineWord: String { L10n.t("بدون اتصال", "Offline") }

    /// «بدون اتصال · آخر تحديث 9:12» · «… أمس 9:12» · «… 24/11» (صيغة `AdminStoreHealthText.updated`)،
    /// وبلا وقت معروف «بدون اتصال» وحدها
    static func lineText(lastRefreshed: Date?, now: Date = Date(), calendar: Calendar = .current) -> String {
        guard let lastRefreshed else { return offlineWord }
        return offlineWord + " · " + AdminStoreHealthText.updated(lastRefreshed, now: now, calendar: calendar)
    }

    /// القارئ الصوتي: فاصلة بدل النقطة الوسطى
    static func spokenText(lastRefreshed: Date?, now: Date = Date(), calendar: Calendar = .current) -> String {
        guard let lastRefreshed else { return offlineWord }
        return offlineWord + L10n.t("، ", ", ") + AdminStoreHealthText.updated(lastRefreshed, now: now, calendar: calendar)
    }
}
