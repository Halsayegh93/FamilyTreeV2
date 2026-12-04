import SwiftUI

/// سطر «بدون اتصال · آخر تحديث 9:12» الهادئ تحت عنوان رأس التبويب (قرار المالك ٢٠٢٦-١٢-٠١، الخيار «ب»). يرسمه
/// `MainHeaderView` فقط حين `OfflineHold.isOffline` (بعد تأكيد الانقطاع: فحص الخادم + مهلة ثانيتين أثناء الاستخدام) — متصلاً
/// لا يُرسم شيء والرأس كما هو تماماً — ويختفي وحده عند رجوع الاتصال. نص ثانوي على الشريط = ذهبي `headerSubtitle` (قاعدة
/// الذهبي على الكحلي)، بدور صغير ورمز `wifi.slash` صغير؛ القارئ الصوتي يقرؤه سطراً واحداً.
struct OfflineQuietLine: View {
    @ObservedObject private var offline = OfflineHold.shared

    var body: some View {
        // الوقت يتجدّد كل دقيقة («آخر تحديث 9:12» يصير «أمس 9:12» بعد منتصف الليل)
        TimelineView(.everyMinute) { context in
            HStack(spacing: DS.Spacing.xs) {
                Image(systemName: "wifi.slash")
                    .dsGlyph(DS.Glyph.xs, weight: .semibold)
                Text(OfflineRules.lineText(lastRefreshed: offline.lastRefreshed, now: context.date))
                    .dsFont(.caption)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundColor(DS.Color.headerSubtitle)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(OfflineRules.spokenText(lastRefreshed: offline.lastRefreshed, now: context.date))
        }
    }
}
