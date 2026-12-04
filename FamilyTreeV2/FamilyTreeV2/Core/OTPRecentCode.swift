import Foundation

// MARK: - «أُرسل إليك رمز قبل …» — رمز أُرسل لهذا الرقم قبل قليل (قرار المالك ٢٠٢٦-١٢-٠١ «تم»)
//
// العضو يكتب رقمه ← يُرسَل الرمز ← يرجع لخطوة الرقم ← «متابعة» من جديد ← السيرفر يرفض بمهلة «رمز واحد لكل رقم»
// (`sms_resend_seconds()`، اليوم ٣٠٠ ث). كان يبقى على خطوة الرقم بعدّاد ٥ دقائق ولا يقدر يكتب الرمز الذي وصله
// (٥٠ حجباً من ٣٤ رقماً في ٤٤ يوماً، ٦ لم يدخلوا بعدها). الآن: مهلة السيرفر `w` مع 0 < w ≤ النافذة = رمز أُرسل لهذا
// الرقم قبل (النافذة − w) ثانية ← خطوة الرمز مباشرة بسطر هادئ، وعدّاد «إعادة عبر SMS» = w.
// أكبر من النافذة (قفل الرقم ٣٦٠٠، الحد اليومي)، أو بلا مهلة (شبكة، رقم ممنوع، أي خطأ آخر) ← كما كان.
// مستقل عن واجهة التطبيق (`arabic:` بدل `L10n`) حتى يُفحص بسكربت سويفت وحده (tests/otp-recent-code).

enum OTPRecentCode {
    /// خطوة الرمز بعد الرفض: منذ متى أُرسل · بعد كم تُتاح «إعادة عبر SMS» · كم يبقى الرمز صالحاً (بالثواني)
    struct Step: Equatable {
        let sentAgo: Int
        let resendIn: Int
        let validFor: Int
    }

    /// `wait` مهلة السيرفر، `window` بين رمز ورمز، `lifetime` صلاحية الرمز — nil = يبقى على خطوة الرقم كما كان
    static func step(wait: Int?, window: Int, lifetime: Int) -> Step? {
        guard let w = wait, w > 0, w <= window else { return nil }
        let sentAgo = window - w
        // نافذة أطول من صلاحية الرمز (لو رفعها المالك): الرمز السابق انتهى ← لا رمز يُكتب
        guard sentAgo < lifetime else { return nil }
        return Step(sentAgo: sentAgo, resendIn: w, validFor: max(0, lifetime - sentAgo))
    }

    /// «أُرسل إليك رمز قبل أقل من دقيقة — اكتبه هنا.» · «… قبل دقيقة …» · «… قبل دقيقتين …» · «… قبل 4 دقائق …»
    /// (الدقائق الكاملة المنقضية، بصيغ العدد في `OTPWaitText.minutesArabic`)
    static func line(sentAgo: Int, arabic: Bool) -> String {
        let m = max(0, sentAgo) / 60
        if arabic {
            let ago = m == 0 ? "أقل من دقيقة" : OTPWaitText.minutesArabic(m)
            return "أُرسل إليك رمز قبل \(ago) — اكتبه هنا."
        }
        let ago = m == 0 ? "less than a minute" : (m == 1 ? "1 minute" : "\(m) minutes")
        return "A code was sent to you \(ago) ago — enter it here."
    }
}
