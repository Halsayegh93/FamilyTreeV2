import Foundation

// رسائل `ErrorHelper` بلغة التطبيق — هنا لا في ErrorHelper.swift حتى يبقى ذاك يُفحص وحده بلا `L10n` (فحص Q1 وrequest-errors)
extension ErrorHelper {
    /// رفض معروف لطلب أو إجراء بلغة التطبيق: «لا يوجد اتصال بالإنترنت. حاول مرة أخرى.» · نصّ حدّ الطلبات من السيرفر ·
    /// «تغيير الرقم متاح لصاحب الحساب فقط.» — nil = الرسالة العامة لمكانه
    static func requestMessage(_ error: Error) -> String? {
        adminRequestMessage(error, isArabic: L10n.isArabic)
    }

    /// «لا يوجد اتصال بالإنترنت. حاول مرة أخرى.»
    static var offlineText: String { L10n.t(offlineMessage, offlineMessageEnglish) }
}
