//
//  SignupPreview.swift
//  FamilyTreeV2
//
//  معاينة شاشات التسجيل الجديد بلا رمز دخول ولا سيرفر — للتصوير فقط (DEBUG):
//  `-uiPreviewSignup choose|complete|family[-f]|spouse[-f]|sent[-f]|admin-spouse[-found]|maintenance|maintenance-msg` (الأخير بسبب صيانة عيّنة) — «التسجيل» بالمربّعين (ومنه «من العائلة»/«من خارج العائلة»)، و«استكمال التسجيل».
//  تسجيل البنت «من العائلة» (مواصفة daughter-onboarding ٢-٤): `form-f` (٤ نقاط بعد «أنثى») · `form-f-unset` (٣ قبلها) · `father` ·
//  `father-two` · `father-search` · `father-empty` · `father-loading` · `father-error` · `father-missing` · `father-many` ·
//  `father-limited` · `waiting-f` (٤ نقاط، الأخيرة = الانتظار) — بيانات وهمية، بلا نداء `signup_father_lookup`.
//  لا شيء يُرسل: لا حساب في هذه المعاينة، وأزرار الإرسال لا تجد جلسة.
//

#if DEBUG
import SwiftUI

/// بيانات العيّنات (screens.js): «فاطمة اياد عبدالحميد حسن» وأبوها، و«مريم احمد جاسم محمد» باسمين مطابقين
enum DaughterSignupPreview {
    static let name = "فاطمة اياد عبدالحميد حسن"
    static let twoName = "مريم احمد جاسم محمد"
    static let father = DaughterJoinRules.Candidate(id: UUID(uuidString: "6EA5F129-3B1C-4E8A-9D2F-0A1B2C3D4E5F")!,
                                                    fullName: "اياد عبدالحميد حسن موسى محمدعلي حسن المحمدعلي")
    static let twins = [
        DaughterJoinRules.Candidate(id: UUID(), fullName: "احمد جاسم محمد يوسف حسن محمدعلي حسن المحمدعلي"),
        DaughterJoinRules.Candidate(id: UUID(), fullName: "احمد جاسم محمد احمد سلمان محمدعلي حسن المحمدعلي"),
    ]

    static func draft(gender: String, two: Bool = false) -> SignupDraft {
        var d = SignupDraft()
        d.fullName = two ? twoName : name
        d.birthDate = DateComponents(calendar: Calendar(identifier: .gregorian), year: 1998, month: 3, day: 12).date ?? Date()
        d.birthDateChosen = true
        d.gender = gender
        return d
    }

    static func memory(_ mode: String) -> SignupFatherMemory {
        var m = SignupFatherMemory()
        m.autoName = SignupOriginRules.tidy(mode == "father-two" ? twoName : name)
        let typed = "اياد عبدالحميد حسن موسى"
        switch mode {
        case "father-two":
            m.screen = .pickMany(twins)
        case "father-search":
            m.history = [.confirmOne(father)]
            m.searchText = typed
            m.screen = .search(.results([father]))
            m.picked = father.id
        case "father-empty":
            m.searchText = "اياد عبدالحميد حسين علي"
            m.screen = .search(.empty)
        case "father-loading":
            m.searchText = typed
            m.screen = .search(.loading)
        case "father-error":
            m.searchText = typed
            m.retryAuto = true
            m.screen = .search(.error)
        case "father-many":
            m.searchText = "اياد عبدالحميد حسن"
            m.screen = .search(.tooMany)
        case "father-missing":
            m.history = [.confirmOne(father), .search(.empty)]
            m.missingName = typed
            m.screen = .missing(limited: false)
        case "father-limited":
            m.missingName = "اياد عبدالحميد حسن"
            m.screen = .missing(limited: true)
        default:
            m.screen = .confirmOne(father)
        }
        return m
    }
}

enum SignupPreview {
    static var mode: String? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-uiPreviewSignup"), i + 1 < args.count else { return nil }
        return args[i + 1]
    }
}

struct SignupPreviewScreen: View {
    let mode: String
    @EnvironmentObject var appSettingsVM: AppSettingsViewModel

    var body: some View {
        switch mode {
        case "maintenance":
            MaintenanceModeView()
        case "maintenance-msg":
            MaintenanceModeView()
                .onAppear {
                    appSettingsVM.settings.maintenanceMessage =
                        "نحدّث بيانات الشجرة وصور الأعضاء، ونعود خلال ساعات قليلة إن شاء الله."
                }
        case "complete":
            CompleteRegistrationPage(status: nil, onSent: {}, onLater: nil)
        case "form-f", "form-f-unset", "form-m":
            // `form-m`: الذكر «من العائلة» كما اليوم (٣ نقاط و«إرسال الطلب إلى الإدارة») — فحص عدم الانحدار
            SignupOriginFlow(previewOrigin: .family,
                             draft: DaughterSignupPreview.draft(gender: mode == "form-f" ? "female" : mode == "form-m" ? "male" : ""))
        case "waiting-f":
            WaitingForApprovalView(previewSteps: [.choose, .form, .father, .waiting])
        case _ where mode.hasPrefix("father"):
            let two = mode == "father-two"
            SignupOriginFlow(previewOrigin: .family, draft: DaughterSignupPreview.draft(gender: "female", two: two),
                             father: DaughterSignupPreview.memory(mode))
        // «هل أحد أفراد أسرتك من العائلة؟» وبيانات الزوجة/الزوج و«تم إرسال البيانات» (العيّنة spouse2)؛ -f = حساب امرأة
        case "family", "family-f":
            CompleteRegistrationPage(preview: .family, gender: mode.hasSuffix("-f") ? "female" : "male")
        case "spouse", "spouse-f":
            CompleteRegistrationPage(preview: .spouse, gender: mode.hasSuffix("-f") ? "female" : "male")
        case "sent", "sent-f":
            let female = mode.hasSuffix("-f")
            CompleteRegistrationPage(preview: .spouse, gender: female ? "female" : "male",
                                     sent: .init(relation: female ? .husband : .wife,
                                                 typedName: female ? "زيد حسن علي أحمد" : "فاطمة أحمد زيد حسن"))
        // بطاقة «الوارد» لطلب ربط الزوج (بيانات معاينة، بلا سيرفر)
        case "admin-spouse-place", "admin-spouse-place-outside", "admin-spouse-place-proposed":
            ScrollView {
                SpouseLinkPlaceSection(requestId: UUID(), preview: SpouseLinkPlacePreviewData.value(outside: mode.hasSuffix("outside"), proposed: mode.hasSuffix("proposed")))
                    .padding(DS.Spacing.lg)
            }.background(DS.Color.background)
        case "admin-spouse", "admin-spouse-found":
            OutsideSpouseRequestPreview(found: mode == "admin-spouse-found")
        // «الأسرة» عند الزوجة صاحبة الحساب وزوجها من خارج العائلة: خانة الزوج ثم المفتاحان (المكوّن الحقيقي `.own`، بلا حفظ)
        case "profile-spouse":
            ScrollView {
                DSFormCard(L10n.t("الأسرة", "My Family"), icon: "person.2.fill", color: DS.Color.textSecondary) {
                    VStack(spacing: DS.Spacing.sm) {
                        DSRow(icon: "person.fill", tint: DS.Color.male, title: "محمد حسن حسين الكندري",
                              subtitle: L10n.t("الزوج · من خارج العائلة", "Husband · outside the family")) { EmptyView() }
                            .profileCell()
                        WomanVisibilityAdminSection(womanId: UUID(), mode: .own)
                    }
                }
                .dsPageMargin()
                .padding(.top, DS.Spacing.xxl)
            }
            .background(DS.Color.background.ignoresSafeArea())
        default:
            SignupOriginFlow()
        }
    }
}

private enum SpouseLinkPlacePreviewData {
    static func value(outside: Bool, proposed: Bool = false) -> SpouseLinkPlacePayload {
        let json = outside ? #"{"state": "linked", "request_id": "44444444-1234-4234-8234-123456789abc", "source": "outside", "focus_id": "22222222-1234-4234-8234-123456789abc", "tree": "women", "wife": {"id": "11111111-1234-4234-8234-123456789abc", "name": "فاطمة إياد عبدالحميد حسن المحمدعلي", "parent_id": "33333333-1234-4234-8234-123456789abc", "parent_name": "إياد عبدالحميد حسن المحمدعلي"}, "husband": {"id": "22222222-1234-4234-8234-123456789abc", "name": "حسن حسين الموسى", "parent_id": null, "parent_name": null}, "children": [{"id": "66666666-1234-4234-8234-123456789abc", "name": "ناصر سالم أحمد"}], "children_count": 1}"# : #"{"state": "linked", "request_id": "44444444-1234-4234-8234-123456789abc", "source": "family", "focus_id": "22222222-1234-4234-8234-123456789abc", "tree": "women", "wife": {"id": "11111111-1234-4234-8234-123456789abc", "name": "فاطمة إياد عبدالحميد حسن المحمدعلي", "parent_id": "33333333-1234-4234-8234-123456789abc", "parent_name": "إياد عبدالحميد حسن المحمدعلي"}, "husband": {"id": "22222222-1234-4234-8234-123456789abc", "name": "سالم أحمد يوسف حسن المحمدعلي", "parent_id": "55555555-1234-4234-8234-123456789abc", "parent_name": "أحمد يوسف حسن المحمدعلي"}, "children": [{"id": "66666666-1234-4234-8234-123456789abc", "name": "ناصر سالم أحمد"}], "children_count": 1}"#
        var object = try! JSONSerialization.jsonObject(with: Data(json.utf8)) as! [String: Any]
        if proposed { object["state"] = "proposed"; object["focus_id"] = NSNull(); object["children"] = []; object["children_count"] = 0 }
        return try! JSONDecoder().decode(SpouseLinkPlacePayload.self, from: JSONSerialization.data(withJSONObject: object))
    }
}
#endif
