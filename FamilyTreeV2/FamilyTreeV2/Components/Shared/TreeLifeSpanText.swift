import Foundation

/// سطر سنوات المتوفّى في عقد الشجرتين (قرار المالك ٢٠٢٦-١١-٢٨):
/// الميلاد يميناً والوفاة يساراً، و«م» بعد كل سنة بالقراءة العربية «1920م - 2000م»
/// (أي يسار رقمها على الشاشة). مطابق أندرويد `TreeLifeSpanRow`.
///
/// السنة المجهولة لا تُكتب «0000» أبداً (توحيد «طلب تعديل» ٢٠٢٦-١١-٣٠، البند ٨ — كان «0000م - 1940م» في الشجرتين):
/// الوفاة وحدها «توفي 1940م» / «توفيت 1940م»، والميلاد وحده «مواليد 1920م»، وكلاهما مجهول = nil (يكتب المستدعي
/// «متوفى/متوفية» كما كان).
///
/// الاتجاه ثابت مهما كانت لغة الواجهة: علامة RLM في أوله تجعل الفقرة من اليمين (بدونها كانت تُحسب
/// من اليسار لأن السنوات وحدها داخل عوازل)، وكل سنة داخل عزل RTL (U+2067…U+2069) فتبقى «م»
/// ملتصقة بيسار رقمها ولا تنتقل لجهة السنة الأخرى.
enum TreeLifeSpanText {
    static let rlm = "\u{200F}"

    /// السنة المعروفة (أربعة أرقام) — الفارغة أو «0000» مجهولة
    static func known(_ y: String?) -> String? {
        guard let y = y?.trimmingCharacters(in: .whitespaces), !y.isEmpty, y != "0000" else { return nil }
        return y
    }

    /// السنة كما تُرسم: «1920م» داخل عزل RTL
    static func year(_ y: String) -> String {
        "\u{2067}\(y)م\u{2069}"
    }

    /// «ميلاد - وفاة» بالقراءة العربية (الميلاد يميناً على الشاشة)؛ سنة واحدة معروفة بكلمتها؛ لا سنة = nil
    static func span(birthYear: String?, deathYear: String?, female: Bool = false) -> String? {
        switch (known(birthYear), known(deathYear)) {
        case let (b?, d?): return "\(rlm)\(year(b)) - \(year(d))"
        case let (nil, d?): return "\(rlm)\(female ? "توفيت" : "توفي") \(year(d))"
        case let (b?, nil): return "\(rlm)مواليد \(year(b))"
        case (nil, nil): return nil
        }
    }
}
