import Foundation

/// أدوات معالجة الأخطاء الموحدة — بدل تكرار نفس الكود بكل ViewModel
enum ErrorHelper {
    /// تحويل خطأ لوصف نصي
    static func description(_ error: Error) -> String {
        "\(error) \(error.localizedDescription)".lowercased()
    }

    /// هل الخطأ بسبب إلغاء المهمة؟
    static func isCancellation(_ error: Error) -> Bool {
        let raw = description(error)
        return raw.contains("cancelled") || raw.contains("canceled") || error is CancellationError
    }

    /// هل الخطأ بسبب عمود مفقود بالداتابيس؟
    static func isMissingColumn(_ error: Error, column: String) -> Bool {
        let raw = description(error)
        // Postgres: «column … does not exist» (42703)؛ PostgREST للإدراج/التحديث: «Could not find the '…' column … in the schema cache» (PGRST204)
        return raw.contains("column") && raw.contains(column.lowercased())
            && (raw.contains("does not exist") || raw.contains("42703") || raw.contains("pgrst204") || raw.contains("schema cache"))
    }

    /// هل الخطأ بسبب جدول مفقود؟
    static func isMissingTable(_ error: Error, table: String) -> Bool {
        let raw = description(error)
        return raw.contains(table) && (raw.contains("does not exist") || raw.contains("42P01") || raw.contains("relation"))
    }

    /// هل الخطأ بسبب rate limiting؟
    static func isRateLimited(_ error: Error) -> Bool {
        let raw = description(error)
        return raw.contains("429") || raw.contains("rate")
    }

    /// «تغيير الرقم لصاحب الحساب فقط» (المالك ٢٠٢٦-١١-٢٧ «رقمه فقط») — السيرفر يرفض `edit_phone` عن غيره
    static let phoneNotSelfMessage = "تغيير الرقم متاح لصاحب الحساب فقط."
    static let phoneNotSelfMessageEnglish = "Only the account owner can change the number."

    // MARK: بلا اتصال (قرار المالك ٢٠٢٦-١٢-٠١): الإجراء يفشل برسالة واضحة لا بخطأ عام

    static let offlineMessage = "لا يوجد اتصال بالإنترنت. حاول مرة أخرى."
    static let offlineMessageEnglish = "No internet connection. Try again."

    /// أخطاء الشبكة نفسها (لا ردّ من الخادم): انقطاع، فقد الاتصال أثناء الطلب، تعذّر الوصول، انتهاء المهلة
    static func isOffline(_ error: Error) -> Bool {
        let ns = error as NSError
        guard ns.domain == NSURLErrorDomain else { return false }
        let codes: Set<Int> = [
            NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost, NSURLErrorDataNotAllowed,
            NSURLErrorInternationalRoamingOff, NSURLErrorCannotFindHost, NSURLErrorDNSLookupFailed,
            NSURLErrorCannotConnectToHost, NSURLErrorTimedOut, NSURLErrorCallIsActive
        ]
        return codes.contains(ns.code)
    }

    // MARK: حدّ الطلبات (السيرفر `20261201110000_admin_request_flood_guard`، hint = rate_limited)

    /// إن لم يكن نصّ السيرفر عربياً
    static let rateLimitedFallback = "أرسلت طلبات كثيرة. حاول مرة أخرى لاحقاً."
    static let rateLimitedFallbackEnglish = "You've sent too many requests. Please try again later."

    /// رفض الحدّ: `hint = rate_limited` (PostgrestError) — لا «429» ولا كلمة «rate» عامة
    static func isRequestRateLimited(_ error: Error) -> Bool {
        if serverField(error, "hint")?.lowercased() == "rate_limited" { return true }
        return description(error).contains("rate_limited")
    }

    /// نصّ السيرفر العربي كما هو، وإلا «أرسلت طلبات كثيرة. حاول مرة أخرى لاحقاً.»
    static func rateLimitedText(serverMessage: String?) -> String {
        guard let text = serverMessage?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty,
              text.range(of: "\\p{Arabic}", options: .regularExpression) != nil else { return rateLimitedFallback }
        return text
    }

    /// حقل نصّي من خطأ الخادم (`PostgrestError.message`/`hint`) — بالانعكاس حتى يبقى هذا الملف بلا Supabase (فحص Q1)
    static func serverField(_ error: Error, _ name: String) -> String? {
        for child in Mirror(reflecting: error).children where child.label == name {
            if let text = child.value as? String, !text.isEmpty { return text }
        }
        return nil
    }

    /// رسالة رسمية لرفض معروف لطلب أو إجراء — nil = الرسالة العامة لمكانه. بالترتيب: بلا اتصال · حدّ الطلبات (نصّ
    /// السيرفر العربي) · تغيير الرقم عن غير صاحبه. التطبيق يمرّر لغته (`ErrorHelper.requestMessage(_:)`)
    static func adminRequestMessage(_ error: Error, isArabic: Bool = true) -> String? {
        if isOffline(error) { return isArabic ? offlineMessage : offlineMessageEnglish }
        if isRequestRateLimited(error) {
            return isArabic ? rateLimitedText(serverMessage: serverField(error, "message")) : rateLimitedFallbackEnglish
        }
        let raw = description(error)
        if raw.contains("admin_request_phone_not_self") { return isArabic ? phoneNotSelfMessage : phoneNotSelfMessageEnglish }
        return nil
    }

    /// هل الخطأ بسبب عدم وجود جلسة؟
    static func isNoSession(_ error: Error) -> Bool {
        let raw = description(error)
        return raw.contains("session not found") || raw.contains("no session") || raw.contains("not authenticated") || raw.contains("refresh_token")
    }
}
