import Foundation
import Combine
import Supabase

/// قيم الإعدادات من السيرفر (`app_config()` — قاعدة المالك ٢٠٢٦-١٠-٢١: الأرقام والقواعد على السيرفر فتتغيّر بلا بناء
/// تطبيق). قارئ صغير مشترك: يجلبها مرة كل ٥ دقائق على الأكثر، ومفتاح غائب أو جلب فاشل = الافتراضي المكتوب عند
/// القارئ. القيم في `values` (أو في الجذر — نفس فكّ `DeathDatesCampaignStore`).
@MainActor
final class AppConfigValues: ObservableObject {
    static let shared = AppConfigValues()

    /// أقل مدّة بين جلبين (ثوانٍ)
    private static let refreshInterval: TimeInterval = 300

    @Published private(set) var values: [String: Any] = [:]
    /// `locked_keys` من `app_config()` (الترحيل 20261130210000): مفاتيح تحدد الصلاحيات أو تحمل معرّفات حسابات — للمالك وحده
    /// ولو كانت «إعدادات التطبيق» مسموحة (المالك: قائمة فارغة)
    @Published private(set) var lockedKeys: Set<String> = []
    private var loadedAt: Date?
    /// الجلب الجاري — من يطلب أثناءه ينتظر نتيجته (لا جلبان معاً)
    private var inFlight: Task<Bool, Never>?

    func refresh(force: Bool = false) async {
        _ = await reload(force: force)
    }

    /// الجلب نفسه بنتيجته: true = القيم من السيرفر (هذا الجلب، أو جلب حديث خلال ٥ دقائق)، false = فشل — للصفحة التي لا
    /// تعرض الافتراضي كأنه قيمة السيرفر (محرّر «صلاحيات الأدوار»: هيكل حتى يصل، و«تعذّر التحميل ↻» إن فشل)
    func reload(force: Bool) async -> Bool {
        if !force, let loadedAt, Date().timeIntervalSince(loadedAt) < Self.refreshInterval { return true }
        if let inFlight { return await inFlight.value }
        let task = Task<Bool, Never> { @MainActor in
            do {
                let data = try await SupabaseConfig.client.rpc("app_config").execute().data
                guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return false }
                self.values = root["values"] as? [String: Any] ?? root
                self.lockedKeys = AdminPermissionsLogic.lockedKeys(fromConfigRoot: root)
                self.loadedAt = Date()
                return true
            } catch {
                if !ErrorHelper.isCancellation(error) {
                    Log.warning("[CONFIG] تعذّر جلب الإعدادات: \(error.localizedDescription)")
                }
                return false
            }
        }
        inFlight = task
        let ok = await task.value
        inFlight = nil
        return ok
    }

    /// قيمة مفتاح كما رجعت من السيرفر بعد كتابة (مثل `set_admin_role_matrix_cell` ← `value`) — بلا جلب كامل
    func store(_ value: Any, forKey key: String) {
        values[key] = value
    }

    /// صفّ هذا المفتاح مقفول «للمالك فقط» لغير المالك؟ (nil = ليس مفتاحاً — لا قفل)
    func isLocked(_ key: String?, isOwner: Bool) -> Bool {
        guard let key else { return false }
        return AdminPermissionsLogic.isConfigKeyLocked(key, lockedKeys: lockedKeys, isOwner: isOwner)
    }

    /// نص من السيرفر (غير فارغ) — وإلا nil
    func string(_ key: String) -> String? {
        guard let s = values[key] as? String else { return nil }
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    /// حسابات مراجعة أبل (`review_account_ids` على السيرفر) — «حساب فاضي» لا يُحسب في أي عدد (طلب المالك ٢٠٢٦-١١-٠٩)
    var reviewAccountIds: Set<UUID> {
        Set((values["review_account_ids"] as? [Any] ?? []).compactMap { ($0 as? String).flatMap(UUID.init(uuidString:)) })
    }

    /// سطر في «عن التطبيق»: الصفة (اختيارية) والاسم
    struct AboutCredit: Hashable {
        let role: String
        let name: String
    }

    /// أسماء «عن التطبيق» بالترتيب (`about_credits` على السيرفر: `[{"role": "فكرة وتنفيذ", "name": "…",
    /// "role_en": "…", "name_en": "…"}]` — الإنجليزي اختياري ويرجع للعربي) — طلب المالك ٢٠٢٦-١١-١٤ «أضيف أكثر من
    /// اسم»؛ مفتاح غائب أو فارغ = اسم المالك وحده كما كان
    var aboutCredits: [AboutCredit] {
        func text(_ row: [String: Any], _ key: String) -> String {
            let ar = (row[key] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !L10n.isArabic else { return ar }
            let en = (row[key + "_en"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return en.isEmpty ? ar : en
        }
        let rows = (values["about_credits"] as? [Any] ?? []).compactMap { $0 as? [String: Any] }
        let credits = rows.compactMap { row -> AboutCredit? in
            let name = text(row, "name")
            return name.isEmpty ? nil : AboutCredit(role: text(row, "role"), name: name)
        }
        if !credits.isEmpty { return credits }
        return [AboutCredit(role: L10n.t("فكرة وتنفيذ", "Idea and development"),
                            name: L10n.t("حسن الصايغ", "Hasan Al-Sayegh"))]
    }

    /// رقم صحيح من السيرفر — وإلا `fallback`
    func int(_ key: String, default fallback: Int) -> Int {
        if let n = values[key] as? NSNumber { return n.intValue }
        if let s = values[key] as? String, let n = Int(s) { return n }
        return fallback
    }
}
