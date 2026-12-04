import Foundation

/// ملاحظات كل إصدار — تُعبّأ تلقائياً في شاشة «تحديثات التطبيق» عند النشر،
/// فيصل الأعضاء في «المستجدات» وصفاً لما تغيّر في التطبيق (طلب المالك).
/// المفتاح = رقم البناء (CFBundleVersion). أضف مدخلاً جديداً مع كل إصدار.
enum AppReleaseNotes {
    static let byBuild: [String: (ar: String, en: String)] = [
        "51": (
            ar: """
            • تصميم موحّد وأوضح في كل الشاشات، والإعدادات مرتّبة في مجموعات.
            • خصوصية أبسط: مفتاح واحد لكل معلومة.
            • إضافة الزوجة والأم من مربّع واحد، واختيار الزوج من العائلة أو من خارجها.
            • إظهار الزوجة أو إخفاؤها في شجرة النساء من «تعديل الملف الشخصي».
            • إعلانات العائلة تظهر عند فتح التطبيق، وشاشة «ما الجديد» بعد كل تحديث.
            • تحميل أسرع لبيانات العائلة، وإصلاحات عامة.
            """,
            en: """
            • A clearer, unified design across all screens, with settings in groups.
            • Simpler privacy: one switch per detail.
            • Add a wife or mother from one box, and choose a husband from the family or outside it.
            • Show or hide your wife in the women's tree from «Edit profile».
            • Family announcements appear when you open the app, and «What's new» after each update.
            • Faster loading of family data, and general fixes.
            """
        ),
        "50": (
            ar: """
            • إضافة الأبناء أسهل، وتذكير لطيف بإضافة صورتك.
            • ربط حسابك بالشجرة أوضح، مع إصلاح ظهور الاقتراحات.
            • رمز الدخول: تركيز تلقائي ورسائل أوضح عند ضعف الاتصال.
            • «ذكرى الراحلين» ومجلدات في مكتبة العائلة.
            • تصميم إعلانات المناسبات أسهل، بنماذج تتحدّث من السيرفر.
            • تحسينات وإصلاحات في الإشعارات والشاشات.
            """,
            en: """
            • Adding children is easier, with a gentle reminder to add your photo.
            • Linking your account to the tree is clearer, and suggestions show again.
            • Login code: automatic focus and clearer messages on weak connections.
            • «In memory» and folders in the Family Library.
            • Designing occasion announcements is easier, with templates updated from the server.
            • Improvements and fixes in notifications and screens.
            """
        ),
        "43": (
            ar: """
            • هوية ألوان جديدة رسمية (كحلي وذهبي) وأزرار بتصميم iOS 27.
            • الرئيسية: رجوع مربّعي الشجرة والديوانيات، ترحيب أوضح، وبطاقة أخبار أنعم.
            • علامة ⓘ بجانب الجرس: معلومات التطبيق ورقم الإصدار.
            • الأخبار: اسحب الخبر لليمين للحذف أو الإبلاغ، وزر إضافة مبسّط.
            • مكتبة العائلة والمشاريع: واجهة أبسط بلا تصنيفات.
            • الاسم الأخير يطابق العائلة المختارة في كل التطبيق.
            • تعديل الملف: الحفظ أعلى الشاشة، وبعد ٣ تعديلات يُرسل التعديل لموافقة الإدارة.
            • شجرة النساء: الإناث بالوردي، والمتوفّاة بوردي أغمق.
            • في كل النوافذ: الحفظ/الإضافة يميناً والإغلاق يساراً.
            """,
            en: """
            • A new formal color identity (navy & gold) with iOS 27–style buttons.
            • Home: the Tree and Diwaniyas tiles are back, a clearer greeting, and a smoother news card.
            • ⓘ next to the bell: app info and version.
            • News: swipe a post right to delete or report, and a simpler add button.
            • Family Library & Projects: simpler screens without categories.
            • Your last name now matches your chosen family everywhere.
            • Edit profile: Save is at the top; after 3 edits, changes go to the admins for approval.
            • Women's tree: women in pink, deceased in a darker pink.
            • In every sheet: Save/Add on the right, Close on the left.
            """
        ),
    ]

    static var currentBuild: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
    }

    /// الإصدار وحده («1.0.2») — رقم البناء لا يظهر للأعضاء (قاعدة المالك ٢٠٢٦-١١-٢٩)
    static var currentVersionLabel: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }

    /// ملاحظات الإصدار الحالي بلغة الواجهة، أو nil إن لم تُكتب بعد
    static var current: String? {
        guard let notes = byBuild[currentBuild] else { return nil }
        return L10n.isArabic ? notes.ar : notes.en
    }
}
