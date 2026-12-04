// فحص «أُرسل إليك رمز قبل …» — رفض «متابعة» بمهلة الرقم نفسه ← خطوة الرمز (Core/OTPRecentCode.swift) — بلا محاكي:
//   xcrun swiftc -o /tmp/otprecent FamilyTreeV2/FamilyTreeV2/Core/OTPWaitText.swift FamilyTreeV2/FamilyTreeV2/Core/OTPRecentCode.swift tests/otp-recent-code/main.swift && /tmp/otprecent
import Foundation
var failures = 0
func check<T: Equatable>(_ got: T, _ want: T, _ label: String) {
    if got == want { print("PASS \(label): \(got)") } else { print("FAIL \(label): got \(got) want \(want)"); failures += 1 }
}
let window = 300, life = 300
func step(_ w: Int?) -> OTPRecentCode.Step? { OTPRecentCode.step(wait: w, window: window, lifetime: life) }
func line(_ w: Int?) -> String? { step(w).map { OTPRecentCode.line(sentAgo: $0.sentAgo, arabic: true) } }

// الحالات المطلوبة
check(line(290), "أُرسل إليك رمز قبل أقل من دقيقة — اكتبه هنا.", "w=290 → code step")
check(step(290), OTPRecentCode.Step(sentAgo: 10, resendIn: 290, validFor: 290), "w=290 timers")
check(line(180), "أُرسل إليك رمز قبل دقيقتين — اكتبه هنا.", "w=180 → code step")
check(step(180), OTPRecentCode.Step(sentAgo: 120, resendIn: 180, validFor: 180), "w=180 timers")
check(line(60), "أُرسل إليك رمز قبل 4 دقائق — اكتبه هنا.", "w=60 → code step")
check(step(60), OTPRecentCode.Step(sentAgo: 240, resendIn: 60, validFor: 60), "w=60 timers")
check(step(3600) == nil, true, "w=3600 (locked) → stays on number step")
check(step(nil) == nil, true, "no wait (network/other error) → unchanged")
// الحدود
check(line(300), "أُرسل إليك رمز قبل أقل من دقيقة — اكتبه هنا.", "w=300 (just sent)")
check(step(301) == nil, true, "w=301 > window → number step")
check(step(0) == nil, true, "w=0 → number step")
check(line(230), "أُرسل إليك رمز قبل دقيقة — اكتبه هنا.", "w=230 (70 s) → دقيقة")
check(line(1), "أُرسل إليك رمز قبل 4 دقائق — اكتبه هنا.", "w=1 (299 s)")
// نافذة أطول من صلاحية الرمز: رمز انتهى ← لا خطوة رمز (السلوك الحالي)
check(OTPRecentCode.step(wait: 200, window: 600, lifetime: 300) == nil, true, "window 600, sent 400 s ago → expired → number step")
check(OTPRecentCode.step(wait: 400, window: 600, lifetime: 300), OTPRecentCode.Step(sentAgo: 200, resendIn: 400, validFor: 100), "window 600, sent 200 s ago")
// العربية: ١١ دقيقة فأكثر بالمفرد
check(OTPRecentCode.line(sentAgo: 660, arabic: true), "أُرسل إليك رمز قبل 11 دقيقة — اكتبه هنا.", "11 min form")
// الإنجليزية
check(OTPRecentCode.line(sentAgo: 10, arabic: false), "A code was sent to you less than a minute ago — enter it here.", "english <1")
check(OTPRecentCode.line(sentAgo: 60, arabic: false), "A code was sent to you 1 minute ago — enter it here.", "english 1")
check(OTPRecentCode.line(sentAgo: 240, arabic: false), "A code was sent to you 4 minutes ago — enter it here.", "english 4")
print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
