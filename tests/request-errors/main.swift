// فحص رسائل رفض الطلبات (Core/ErrorHelper.swift، ٢٠٢٦-١٢-٠١): بلا اتصال، وحدّ الطلبات `rate_limited` من السيرفر
// (`20261201110000_admin_request_flood_guard`) — بلا محاكي:
//   xcrun swiftc -o /tmp/request-errors FamilyTreeV2/FamilyTreeV2/Core/ErrorHelper.swift tests/request-errors/main.swift \
//     && /tmp/request-errors
import Foundation

var failures = 0
func check<T: Equatable>(_ got: T, _ want: T, _ label: String) {
    if got == want { print("PASS \(label)") } else { print("FAIL \(label): got \(got) want \(want)"); failures += 1 }
}

/// نفس شكل `PostgrestError` في supabase-swift (detail/hint/code/message) — يُقرأ بالانعكاس
struct FakePostgrestError: Error, CustomStringConvertible {
    let detail: String? = nil
    let hint: String?
    let code: String?
    let message: String
    var description: String { "PostgrestError(detail: nil, hint: \(hint ?? "nil"), code: \(code ?? "nil"), message: \(message))" }
}

let hourly = FakePostgrestError(hint: "rate_limited", code: "P0001",
                                message: "أرسلت طلبات كثيرة من هذا النوع خلال وقت قصير. حاول مرة أخرى لاحقاً.")
let daily = FakePostgrestError(hint: "rate_limited", code: "P0001", message: "أرسلت طلبات كثيرة اليوم. حاول مرة أخرى غداً.")
let english = FakePostgrestError(hint: "rate_limited", code: "P0001", message: "too many requests")

// MARK: حدّ الطلبات
check(ErrorHelper.isRequestRateLimited(hourly), true, "hint rate_limited detected")
check(ErrorHelper.adminRequestMessage(hourly), "أرسلت طلبات كثيرة من هذا النوع خلال وقت قصير. حاول مرة أخرى لاحقاً.",
      "server's Arabic text shown as is (per type)")
check(ErrorHelper.adminRequestMessage(daily), "أرسلت طلبات كثيرة اليوم. حاول مرة أخرى غداً.", "server's Arabic text (daily)")
check(ErrorHelper.adminRequestMessage(english), "أرسلت طلبات كثيرة. حاول مرة أخرى لاحقاً.", "non-Arabic server text → fallback")
check(ErrorHelper.adminRequestMessage(english, isArabic: false), ErrorHelper.rateLimitedFallbackEnglish, "english UI → english")
check(ErrorHelper.rateLimitedText(serverMessage: "   "), "أرسلت طلبات كثيرة. حاول مرة أخرى لاحقاً.", "blank → fallback")
check(ErrorHelper.isRequestRateLimited(FakePostgrestError(hint: "duplicate_request", code: "P0001", message: "x")), false,
      "duplicate_request is not a rate limit")
check(ErrorHelper.isRequestRateLimited(FakePostgrestError(hint: nil, code: "42501", message: "generate_rate_report denied")), false,
      "the word «rate» alone is not a rate limit")

// MARK: بلا اتصال
let offline = URLError(.notConnectedToInternet)
check(ErrorHelper.isOffline(offline), true, "not connected → offline")
check(ErrorHelper.isOffline(URLError(.networkConnectionLost)), true, "connection lost mid-request → offline")
check(ErrorHelper.isOffline(URLError(.timedOut)), true, "timed out → offline")
check(ErrorHelper.isOffline(URLError(.cancelled)), false, "cancelled is not offline")
check(ErrorHelper.isOffline(URLError(.badServerResponse)), false, "server answered → not offline")
check(ErrorHelper.adminRequestMessage(offline), "لا يوجد اتصال بالإنترنت. حاول مرة أخرى.", "offline → the owner's sentence")
check(ErrorHelper.adminRequestMessage(offline, isArabic: false), "No internet connection. Try again.", "english")

// MARK: ما بقي كما كان (فحص Q1)
struct FakeError: Error, CustomStringConvertible { let description: String }
check(ErrorHelper.adminRequestMessage(FakeError(description: "PostgrestError(code: P0001, hint: admin_request_phone_not_self)")),
      ErrorHelper.phoneNotSelfMessage, "phone_not_self unchanged")
check(ErrorHelper.adminRequestMessage(FakeError(description: "network timeout")), nil, "unknown → nil (screen's generic text)")

print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
