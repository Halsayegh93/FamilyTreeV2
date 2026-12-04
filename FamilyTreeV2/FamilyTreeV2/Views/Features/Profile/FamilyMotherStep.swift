import SwiftUI

// MARK: - «من هي الأم؟» (العيّنات ٠٣أ–د، مواصفة daughter-onboarding §٢-٢)
//
// زوجات الأب من السيرفر (`father_wives` — بلا المخفيات إلا أمّها) ← اختيار واحدة، أو «ليست في القائمة» ← «الأم» من العائلة
// (أبوها من شجرة العائلة + اسمها الأول) أو من خارجها (الاسم الثلاثي + «متوفاة»). إن طابق المكتوب إحدى زوجات الأب يُسأل «هل هي …؟».
// بلا زوجات للأب: «ليست في القائمة» مختارة. الأم المسجّلة في الشجرة: مقفلة «مسجّلة في الشجرة» ولا بند.

struct FamilyMotherStep: View {
    typealias R = DaughterFamilyRules
    private typealias A = DaughterFamilyRules.Ar

    let state: R.State
    @Binding var draft: R.Draft
    /// سؤال «هل هي …؟» مفتوح — «التالي» ينتظر
    @Binding var asking: Bool

    @ObservedObject private var store = DaughterFamilyStore.shared
    @EnvironmentObject private var memberVM: MemberViewModel
    /// «ليست في القائمة» مختارة
    @State private var notInList = false
    /// المكتوب الذي أجابت عنه «لا، شخص آخر» — لا يُسأل عنه مرة ثانية
    @State private var dismissedMatch: String?
    @State private var search = ""
    @State private var didSetup = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var wives: [R.Person] { state.fatherWives }
    private var mother: R.Mother? { draft.mother }

    private var origin: Binding<Bool?> {
        Binding(get: {
            switch draft.mother?.source {
            case .familyNew: return true
            case .outside: return false
            default: return nil
            }
        }, set: { v in
            guard let v else { return }
            let src: R.MotherSource = v ? .familyNew : .outside
            if draft.mother?.source != src { draft.mother = R.Mother(source: src) }
        })
    }

    private var typedName: Binding<String> {
        Binding(get: { draft.mother?.name ?? "" }, set: { draft.mother?.name = $0 })
    }
    private var firstName: Binding<String> {
        Binding(get: { draft.mother?.firstName ?? "" }, set: { draft.mother?.firstName = $0 })
    }
    private var deceased: Binding<Bool> {
        Binding(get: { draft.mother?.deceased ?? false }, set: { draft.mother?.deceased = $0 })
    }

    /// «هل هي …؟» لِما كُتب في «من خارج العائلة»
    private var match: R.Person? {
        guard mother?.source == .outside else { return nil }
        let typed = R.tidy(mother?.name ?? "")
        guard typed != dismissedMatch else { return nil }
        return R.wifeMatch(typed: typed, wives: wives)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            SignupBoxTitle(icon: "person.fill", title: L10n.t(A.motherTitle, "Who is your mother?"), tint: DS.Color.femaleFill)
            if let registered = state.registered.mother {
                FamilyPickedRow(name: registered.fullName, sub: L10n.t(A.registeredMother, "Recorded in the tree"),
                                female: true, onChange: nil)
            } else {
                if !wives.isEmpty, let f = state.father {
                    (Text(L10n.t(A.wivesOf, "Your father's wives in the women's tree: "))
                     + Text(verbatim: f.short ?? R.short(f.fullName)).fontWeight(.semibold).foregroundColor(DS.Color.textPrimary))
                        .dsFont(.footnote).foregroundColor(DS.Color.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(wives) { w in
                    FamilyChoiceRow(lead: .letter(w.fullName, female: true), title: w.fullName,
                                    sub: w.outside == false ? L10n.t(A.wifeFamily, "Father's wife · from the family")
                                                            : L10n.t(A.wifeOutside, "Father's wife · outside the family"),
                                    selected: !notInList && R.sameId(mother?.womanId, w.id)) {
                        pickWife(w)
                    }
                }
                FamilyChoiceRow(lead: .plus, title: L10n.t(A.notInList, "Not in the list"),
                                sub: L10n.t(A.typeMother, "Type your mother's name"), selected: notInList, dashed: true) {
                    openNotInList()
                }
                if notInList { notInListFields }
            }
        }
        .animation(reduceMotion ? DSMotion.fade : DSMotion.reveal, value: notInList)
        .animation(reduceMotion ? DSMotion.fade : DSMotion.reveal, value: mother?.source)
        .animation(reduceMotion ? DSMotion.fade : DSMotion.reveal, value: match?.id)
        .onAppear(perform: setup)
        .onChange(of: match?.id) { _ in asking = match != nil }
    }

    // MARK: «ليست في القائمة»

    @ViewBuilder
    private var notInListFields: some View {
        FamilyMiniLabel(L10n.t(A.mother, "Mother"))
        FamilyOriginPills(fromFamily: origin)
        if mother?.source == .outside {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                DSComposerField(icon: "person.fill", label: L10n.t(A.threeName, "Three-part name"),
                                placeholder: L10n.t(SignupText.outsideNameExample, "e.g. Khalid Abdullah Yousef"),
                                text: typedName, limit: R.nameMaxLength, required: true)
                if let w = match {
                    FamilyMatchAsk(name: w.fullName, onYes: { pickWife(w) },
                                   onNo: { dismissedMatch = R.tidy(mother?.name ?? ""); asking = false })
                        .transition(.dsReveal(reduceMotion: reduceMotion))
                } else {
                    FamilyNameHint(state: R.outsideNameState(mother?.name ?? ""))
                }
            }
            if match == nil {
                Toggle(isOn: deceased) {
                    Text(L10n.t(A.deceasedFemale, "Deceased")).dsFont(.rowTitle).foregroundColor(DS.Color.textPrimary)
                }
                .tint(DS.Color.toggleOn)
                .frame(minHeight: DS.Icon.tapTarget)
            }
        } else if mother?.source == .familyNew {
            FamilyMiniLabel(L10n.t(A.herFatherFromTree, "Her father, from the family tree"))
            if let fid = mother?.fatherId.flatMap(UUID.init(uuidString:)) {
                FamilyPickedRow(name: fatherName(fid), sub: L10n.t(A.fromFamilyTree, "From the family tree")) {
                    draft.mother?.fatherId = nil
                }
            } else {
                FamilyManSearch(placeholder: L10n.t(A.searchHerFather, "Search for her father in the tree"), text: $search) { m in
                    store.pickedNames[m.id] = m.fullName
                    draft.mother?.fatherId = R.idText(m.id)
                    search = ""
                }
            }
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                DSComposerField(icon: "person.fill", label: L10n.t(A.motherFirstName, "Mother's first name"),
                                placeholder: L10n.t(A.firstName, "First name"), text: firstName,
                                limit: R.firstNameMaxLength, required: true)
                Text(L10n.t(A.adminSearchesDaughters, "The admins look for her among her father's daughters."))
                    .dsFont(.footnote).foregroundColor(DS.Color.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func fatherName(_ id: UUID) -> String {
        store.pickedNames[id] ?? memberVM.member(byId: id)?.fullName ?? ""
    }

    // MARK: الاختيار

    private func setup() {
        guard !didSetup else { return }
        didSetup = true
        if state.hasRegisteredMother {
            draft.mother = R.Mother(source: .registered)
            return
        }
        // بلا زوجات للأب: «ليست في القائمة» مختارة
        let src = draft.mother?.source
        notInList = wives.isEmpty || src == .familyNew || src == .outside
        asking = match != nil
    }

    private func pickWife(_ w: R.Person) {
        notInList = false
        dismissedMatch = nil
        asking = false
        draft.mother = R.Mother(source: .fatherWife, womanId: R.idText(w.id), name: w.fullName)
    }

    private func openNotInList() {
        notInList = true
        if draft.mother?.source == .fatherWife { draft.mother = nil }
    }
}
