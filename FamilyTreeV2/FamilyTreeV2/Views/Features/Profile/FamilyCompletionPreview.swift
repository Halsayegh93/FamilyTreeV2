#if DEBUG
import SwiftUI

// MARK: - معاينة «أكمل بيانات أسرتك» ومربّع الإدارة بلا سيرفر (مواصفة daughter-onboarding §٢-٤ — للتصوير فقط)
//
// `-uiPreviewFamily intro|intro-young|mother|mother-outside|mother-family|mother-match|mother-none|mother-registered|marriage|
//   marriage-family|marriage-vis|marriage-outside|marriage-single|marriage-registered|marriage-two|children-family|
//   children-outside|children-load-failed|review|sent|ask|save-failed|home-card|profile-card|profile-card-young|profile-card-pending|
//   home-off|profile-off`
// `-uiPreviewFamilyAdmin bundle|bundle-error|bundle-tree-changed|bundle-ask|bundle-reject|bundle-mother-only|bundle-denied`
// بيانات العيّنات (screens.js): فاطمة اياد عبدالحميد حسن، وأبوها، وزوجة الأب «صباح المدني»، والزوج «سالم أحمد يوسف…».
// لا نداءات ولا كتابة: المتجر في وضع المعاينة (`DaughterFamilyStore.preview`).

enum FamilyCompletionPreview {
    static var mode: String? { arg("-uiPreviewFamily") }
    static var adminMode: String? { arg("-uiPreviewFamilyAdmin") }

    private static func arg(_ key: String) -> String? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: key), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    typealias R = DaughterFamilyRules

    static let meName = "فاطمة اياد عبدالحميد حسن"
    static let fatherName = "اياد عبدالحميد حسن موسى محمدعلي حسن المحمدعلي"
    static let husbandName = "سالم أحمد يوسف حسن المحمدعلي"
    static let outsideHusband = "حسن حسين الموسى"
    static let motherFather = "أحمد زيد حسن علي المحمدعلي"
    static let wifeId = UUID(uuidString: "11111111-2222-4333-8444-555555555555")!
    static let husbandId = UUID(uuidString: "6EA5F129-3B1C-4E8A-9D2F-0A1B2C3D4E60")!
    static let motherFatherId = UUID(uuidString: "6EA5F129-3B1C-4E8A-9D2F-0A1B2C3D4E61")!
    static let outsideHusbandId = UUID(uuidString: "6EA5F129-3B1C-4E8A-9D2F-0A1B2C3D4E64")!
    static let kid1 = UUID(uuidString: "6EA5F129-3B1C-4E8A-9D2F-0A1B2C3D4E62")!
    static let kid2 = UUID(uuidString: "6EA5F129-3B1C-4E8A-9D2F-0A1B2C3D4E63")!

    static var wives: [R.Person] { [R.Person(id: wifeId, fullName: "صباح المدني", outside: true)] }
    static var treeKids: [R.TreeChild] {
        [R.TreeChild(id: kid1, gender: .male, firstName: "عبدالله", birthYear: 2016),
         R.TreeChild(id: kid2, gender: .female, firstName: "نورة", birthYear: 2019)]
    }

    static func state(status: R.Status = .open, short: Bool = false, step: R.Step, draft: R.Draft,
                      wives: [R.Person] = wives, registered: R.Registered = R.Registered(),
                      ask: R.Ask? = nil, reason: String? = nil) -> R.State {
        R.State(status: status, serverSteps: short ? [.mother, .review] : R.fullSteps, step: step, draft: draft,
                updatedAt: step == .intro ? nil : "2026-12-02T10:00:00Z", rejectReason: reason, ask: ask,
                me: R.Me(nodeId: UUID(), firstName: "فاطمة", fullName: meName),
                father: R.Father(id: UUID(), fullName: fatherName, short: "اياد عبدالحميد حسن"),
                fatherWives: wives, registered: registered)
    }

    // المسودات
    static var motherWife: R.Mother { R.Mother(source: .fatherWife, womanId: R.idText(wifeId), name: "صباح المدني") }
    static func familyMarriage(kids: Bool = false) -> R.Marriage {
        var m = R.Marriage(key: "m1", source: .family)
        m.manId = R.idText(husbandId)
        m.name = husbandName
        if kids {
            m.childrenExisting = [R.idText(kid1), R.idText(kid2)]
            m.childrenNew = [R.NewChild(key: "c1", firstName: "يوسف", gender: .male, birth: "2022-05-01")]
        }
        return m
    }
    static func outsideMarriage(kids: Bool = false) -> R.Marriage {
        var m = R.Marriage(key: "m1", source: .outside)
        m.name = outsideHusband
        m.deceased = true
        if kids {
            m.childrenNew = [R.NewChild(key: "c1", firstName: "سارة", gender: .female, birth: "2015-03-01"),
                             R.NewChild(key: "c2")]
        }
        return m
    }
    static func draft(mother: R.Mother? = motherWife, marital: R.Marital? = nil, marriages: [R.Marriage] = []) -> R.Draft {
        var d = R.Draft()
        d.mother = mother
        d.marital = marital
        d.marriages = marriages
        return d
    }

    struct Setup {
        var state: R.State?
        var step: R.Step = .intro
        var sent = false
        var dropdown = false
        var saveFails = false
        /// أبناء الزوج لا يصلون (`daughter_family_husband_children` فشل) — «تعذّر تحميل أبنائه» و«إعادة المحاولة»
        var kidsFail = false
        /// خارج الاستكمال: home | profile | ask
        var screen: String? = nil
    }

    static func setup(_ mode: String) -> Setup {
        let married = draft(marital: .married, marriages: [familyMarriage()])
        let withKids = draft(marital: .married, marriages: [familyMarriage(kids: true)])
        switch mode {
        case "intro": return Setup(state: state(step: .intro, draft: R.Draft()), step: .intro)
        case "intro-young": return Setup(state: state(short: true, step: .intro, draft: R.Draft()), step: .intro)
        case "mother": return Setup(state: state(step: .mother, draft: draft()), step: .mother)
        case "mother-outside":
            return Setup(state: state(step: .mother, draft: draft(mother: R.Mother(source: .outside, name: "منى الخالد"))), step: .mother)
        case "mother-family":
            return Setup(state: state(step: .mother, draft: draft(mother: R.Mother(source: .familyNew, fatherId: R.idText(motherFatherId),
                                                                                   firstName: "منيرة")), wives: []), step: .mother)
        case "mother-match":
            return Setup(state: state(step: .mother, draft: draft(mother: R.Mother(source: .outside, name: "صباح المدني"))), step: .mother)
        case "mother-none": return Setup(state: state(step: .mother, draft: draft(mother: nil), wives: []), step: .mother)
        case "mother-registered":
            return Setup(state: state(step: .mother, draft: draft(mother: nil),
                                      registered: R.Registered(mother: R.Person(id: wifeId, fullName: "صباح المدني"))), step: .mother)
        case "marriage": return Setup(state: state(step: .marriage, draft: draft()), step: .marriage)
        case "marriage-family", "marriage-two": return Setup(state: state(step: .marriage, draft: married), step: .marriage)
        case "marriage-vis": return Setup(state: state(step: .marriage, draft: married), step: .marriage, dropdown: true)
        case "marriage-outside":
            return Setup(state: state(step: .marriage, draft: draft(marital: .married, marriages: [outsideMarriage()])), step: .marriage)
        case "marriage-single": return Setup(state: state(step: .marriage, draft: draft(marital: .single)), step: .marriage)
        case "marriage-registered":
            return Setup(state: state(step: .marriage, draft: draft(),
                                      registered: R.Registered(husband: R.Person(id: husbandId, fullName: husbandName))), step: .marriage)
        case "children-family": return Setup(state: state(step: .children, draft: withKids), step: .children)
        case "children-load-failed":
            return Setup(state: state(step: .children, draft: draft(marital: .married, marriages: [familyMarriage()])), step: .children,
                         kidsFail: true)
        case "children-outside":
            return Setup(state: state(step: .children, draft: draft(marital: .married, marriages: [outsideMarriage(kids: true)])),
                         step: .children)
        case "review": return Setup(state: state(step: .review, draft: withKids), step: .review)
        case "sent": return Setup(state: state(status: .submitted, step: .review, draft: withKids), step: .review, sent: true)
        case "save-failed": return Setup(state: state(step: .marriage, draft: married), step: .marriage, saveFails: true)
        // الزوج المسجّل من خارج العائلة: «الأبناء» تحتها في شجرة النساء وخيار الظهور
        case "children-registered-outside":
            return Setup(state: state(step: .children, draft: draft(),
                                      registered: R.Registered(husband: R.Person(id: outsideHusbandId, fullName: outsideHusband,
                                                                                 family: false))),
                         step: .children)
        case "ask":
            return Setup(state: state(status: .infoRequested, step: .review, draft: withKids,
                                      ask: R.Ask(fields: ["marriage"], note: "يُرجى التأكد من اسم الزوج الثلاثي.")), screen: "profile")
        case "home-card": return Setup(state: state(step: .children, draft: married), screen: "home")
        // الميزة مطفأة على السيرفر (`my_daughter_family` = null): لا بطاقة، و«الأسرة» كما اليوم
        case "home-off": return Setup(state: nil, screen: "home")
        case "profile-off": return Setup(state: nil, screen: "profile")
        case "profile-card": return Setup(state: state(step: .children, draft: married), screen: "profile")
        case "profile-card-young": return Setup(state: state(short: true, step: .review, draft: draft()), screen: "profile")
        case "profile-card-pending":
            return Setup(state: state(status: .submitted, step: .review, draft: withKids), screen: "profile")
        default: return Setup(state: state(step: .intro, draft: R.Draft()), step: .intro)
        }
    }

    static var names: [UUID: String] { [husbandId: husbandName, motherFatherId: motherFather] }
    static var fatima: FamilyMember {
        FamilyMember(firstName: "فاطمة", fullName: meName + " المحمدعلي", familyName: "المحمدعلي", phoneNumber: "96599000000",
                     birthDate: "1998-03-12", gender: "female")
    }
}

struct FamilyCompletionPreviewScreen: View {
    let mode: String
    @EnvironmentObject private var authVM: AuthViewModel
    @State private var tab = 0
    private let setup: FamilyCompletionPreview.Setup

    init(mode: String) {
        self.mode = mode
        let s = FamilyCompletionPreview.setup(mode)
        self.setup = s
        DaughterFamilyStore.shared.preview(s.state, children: s.kidsFail ? [:] : [FamilyCompletionPreview.husbandId: FamilyCompletionPreview.treeKids,
                                                                       FamilyCompletionPreview.outsideHusbandId: FamilyCompletionPreview.treeKids],
                                           names: FamilyCompletionPreview.names, saveFails: s.saveFails)
    }

    var body: some View {
        Group {
            switch setup.screen {
            case "home":
                HomeNewsView(selectedTab: $tab)
                    .dsSection(.home)
                    .background(DS.Color.background.ignoresSafeArea())
            case "profile":
                ProfileView(selectedTab: $tab)
                    .dsSection(.profile)
                    .background(DS.Color.background.ignoresSafeArea())
            default:
                FamilyCompletionFlow(previewStep: setup.step, sent: setup.sent, draft: setup.state?.draft,
                                     dropdownOpen: setup.dropdown, saveFailed: setup.saveFails)
            }
        }
        .onAppear {
            if setup.screen != nil { authVM.currentUser = FamilyCompletionPreview.fatima }
        }
    }
}

// MARK: - مربّع الإدارة (٠٩)

enum FamilyAdminPreviewData {
    typealias AR = DaughterFamilyAdminRules

    static var member: AR.Member {
        AR.Member(fullName: FamilyCompletionPreview.meName, birthYear: 1998, age: 28, fatherShort: "اياد عبدالحميد")
    }

    static var items: [AR.Item] {
        [AR.Item(key: "mother", type: .mother, source: "father_wife", name: "صباح المدني"),
         AR.Item(key: "m1", type: .husband, source: "family", name: FamilyCompletionPreview.husbandName, manId: "x"),
         AR.Item(key: "m1.kids", type: .childrenExisting, names: ["عبدالله", "نورة"], manId: "x",
                 manName: FamilyCompletionPreview.husbandName),
         AR.Item(key: "m1.c1", type: .childNew, name: "يوسف", gender: "male", birth: "2022-05-01", manId: "x",
                 manName: FamilyCompletionPreview.husbandName)]
    }

    static func box(_ mode: String) -> DaughterFamilyBundleBox {
        let when = "اليوم 4:40 م"
        switch mode {
        case "bundle-error":
            var its = items
            its[1] = AR.Item(key: "m1", type: .husband, source: "family", name: FamilyCompletionPreview.husbandName, manId: "x",
                             precheck: "women_has_husband", precheckMessage: "لها زوج مسجّل في الشجرة.")
            its[2] = AR.Item(key: "m1.kids", type: .childrenExisting, names: ["عبدالله", "نورة"], manId: "x",
                             manName: FamilyCompletionPreview.husbandName, precheck: "depends_failed")
            its[3] = AR.Item(key: "m1.c1", type: .childNew, name: "يوسف", gender: "male", birth: "2022-05-01", manId: "x",
                             manName: FamilyCompletionPreview.husbandName, precheck: "depends_failed")
            let p = AR.Payload(member: member, marital: "married", edits: 1, items: its)
            var d = AR.initialDecisions(its)
            d["mother"] = .approve
            return DaughterFamilyBundleBox(preview: p, decisions: d, when: when)
        case "bundle-tree-changed":
            let p = AR.Payload(member: member, marital: "married", treeChanged: true, items: items)
            return DaughterFamilyBundleBox(preview: p, decisions: [:], when: when)
        case "bundle-ask":
            let p = AR.Payload(member: member, marital: "married", items: items)
            return DaughterFamilyBundleBox(preview: p, decisions: [:], mode: .ask, askSteps: ["marriage"], when: when)
        case "bundle-reject":
            let p = AR.Payload(member: member, marital: "married", items: items)
            return DaughterFamilyBundleBox(preview: p, decisions: [:], mode: .reject, when: when)
        case "bundle-denied":
            // فتح المربّع بحساب لا يملك القرار: نصّ السيرفر (`private.daughter_family_precheck_message('not_allowed')`) بلا «إعادة المحاولة»
            let f = AR.loadFailure(hint: "not_allowed", serverMessage: "غير متاح لحسابك.")
            return DaughterFamilyBundleBox(preview: nil, decisions: [:], loadFailedText: f.text, when: when)
        case "bundle-mother-only":
            let p = AR.Payload(member: member, marital: "single", items: [items[0]])
            return DaughterFamilyBundleBox(preview: p, decisions: [:], when: when)
        default:
            let p = AR.Payload(member: member, marital: "married", items: items)
            return DaughterFamilyBundleBox(preview: p, decisions: ["mother": .approve, "m1": .approve, "m1.kids": .approve,
                                                                   "m1.c1": .reject], when: when)
        }
    }
}

struct FamilyAdminPreviewScreen: View {
    let mode: String

    var body: some View {
        ZStack {
            DS.Hub.background.ignoresSafeArea()
            DSCenterPanel(onBackgroundTap: nil, hugsContent: true) {
                FamilyAdminPreviewData.box(mode)
            }
        }
        .dsSection(.admin)
    }
}
#endif
