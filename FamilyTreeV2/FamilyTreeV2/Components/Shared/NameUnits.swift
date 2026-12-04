import Foundation

// MARK: - عدد أجزاء الاسم كما يعدّه السيرفر (`private.name_unit_count`، الترحيل 20261201150000_women_relative_requests)
//
// مواصفة «تسجيل البنت» ٢-٢: عدّاد منفصل عن `PersonName.units` (يرسم الشجرة) وعن `NameSearch.words` (البحث) — لا يُستعمل
// إلا حيث يقرّر السيرفر بالقاعدة نفسها («الاسم الثلاثي» لمن هو من خارج العائلة، و«بيانات الأب» في التسجيل).
// القاعدة حرفياً كما في الدالة:
//  ١) تُحذف المحارف الخفية (U+200B…U+200F، U+061C، U+FEFF).
//  ٢) يُحذف كل ما ليس حرفاً لاتينياً أو عربياً أو رقماً أو فراغاً — ومنه الرموز والتطويل «ـ» والتشكيل.
//  ٣) الفراغات (ومنها غير الفاصل U+00A0 وU+2000…U+200A وU+202F وU+3000) تفصل الكلمات.
//  ٤) الكلمة جزء فقط إن فيها حرف («هند - العلي» جزءان، «هند 3 العلي» جزءان، «- . ـ» صفر).
//  ٥) البادئات `عبد، أبو، ابو، بو، آل، بن، ابن، إبن، بنت، أم، ام` تلتصق بالكلمة التي بعدها (والمتتالية كلها بأول كلمة
//     بعدها)، و«المحمد علي» جزء واحد، والبادئة (أو سلسلتها) في آخر الاسم جزء واحد.
// المتجهات المشتركة مع السيرفر والأندرويد: `tests/daughter-onboarding/vectors.json` (`name_units` = N0a…N0zo)، والفحص
// `tests/daughter-onboarding/NU1`. أي تغيير في الدالة على السيرفر يحدّث هذا الملف والمتجهات في الالتزام نفسه.

enum NameUnits {

    /// البادئات الملتصقة بما بعدها — كما كُتبت في الدالة (بلا تطبيع)
    static let prefixes: Set<String> = ["عبد", "أبو", "ابو", "بو", "آل", "بن", "ابن", "إبن", "بنت", "أم", "ام"]

    /// عدد الأجزاء (الاسم الفارغ صفر)
    static func count(_ name: String?) -> Int {
        let raw = words(name)
        var i = 0, units = 0
        while i < raw.count {
            var w = raw[i]
            while i < raw.count - 1, prefixes.contains(w) || (w == "المحمد" && raw[i + 1] == "علي") {
                i += 1
                w = raw[i]
            }
            i += 1
            units += 1
        }
        return units
    }

    /// الكلمات بعد الحذف والفصل، وفيها حرف — بالترتيب
    static func words(_ name: String?) -> [String] {
        var cleaned = String.UnicodeScalarView()
        var lastWasSpace = false
        for s in (name ?? "").unicodeScalars where !isInvisible(s.value) && isKept(s.value) {
            if isSpace(s.value) {
                if !lastWasSpace { cleaned.append(" ") }
                lastWasSpace = true
            } else {
                cleaned.append(s)
                lastWasSpace = false
            }
        }
        return String(cleaned).split(separator: " ").map(String.init).filter { $0.unicodeScalars.contains { isLetter($0.value) } }
    }

    // MARK: فئات المحارف (أرقام الدالة نفسها)

    private static func isInvisible(_ v: UInt32) -> Bool {
        (0x200B...0x200F).contains(v) || v == 0x061C || v == 0xFEFF
    }

    /// `\s` في تعبير Postgres = فراغات ASCII، ومعها ما أضافته الدالة صراحةً
    private static func isSpace(_ v: UInt32) -> Bool {
        v == 0x20 || (0x09...0x0D).contains(v) || v == 0xA0 || (0x2000...0x200A).contains(v) || v == 0x202F || v == 0x3000
    }

    private static func isKept(_ v: UInt32) -> Bool {
        isLetter(v) || (0x30...0x39).contains(v) || (0x0660...0x0669).contains(v)
            || (0x0620...0x063F).contains(v) || (0x0641...0x064A).contains(v) || (0x066E...0x06D3).contains(v)
            || v == 0x06D5 || (0x06EE...0x06FC).contains(v) || (0x0750...0x077F).contains(v) || isSpace(v)
    }

    private static func isLetter(_ v: UInt32) -> Bool {
        (0x41...0x5A).contains(v) || (0x61...0x7A).contains(v) || (0xC0...0x24F).contains(v)
            || (0x0620...0x063F).contains(v) || (0x0641...0x064A).contains(v) || (0x066E...0x06D3).contains(v)
            || v == 0x06D5 || v == 0x06EE || v == 0x06EF || (0x06FA...0x06FC).contains(v) || (0x0750...0x077F).contains(v)
    }
}
