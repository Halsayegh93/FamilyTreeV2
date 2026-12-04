import SwiftUI

// MARK: - الزواج (العيّنات ٠٤د · ٠٤أ · ٠٤ج · ٠٤ب · ٠٤هـ، قرار المالك ٢٠٢٦-١٢-٠٢)
//
// تُفتح بالبلاطتين وحدهما «متزوجة / غير متزوجة» و«التالي» معطّل حتى الاختيار. «متزوجة» ← «الزوج» من العائلة (من الشجرة) أو من
// خارجها (الاسم الثلاثي) ← «حالته» مربّعان ← «إظهار الزوج» قائمة منسدلة (الافتراضي «ظاهر لأفراد العائلة»). «غير متزوجة» تُخفي
// الزوج وتُسقط «الأبناء» (الشريط «الأم · الزواج · المراجعة»). الزوج المسجّل في الشجرة: مقفل «مسجّل في الشجرة» بلا البلاطتين،
// و`marital = married` تلقائياً. «إضافة زواج آخر» مؤجّل (س١ — `DaughterFamilyRules.allowsOtherMarriage`).

struct FamilyMarriageStep: View {
    typealias R = DaughterFamilyRules
    private typealias A = DaughterFamilyRules.Ar

    let state: R.State
    @Binding var draft: R.Draft
    /// المعاينة تفتح القائمة (٠٤ج)
    var dropdownOpen: Bool = false

    @ObservedObject private var store = DaughterFamilyStore.shared
    @EnvironmentObject private var memberVM: MemberViewModel
    @State private var search = ""
    @State private var visOpen = false
    @State private var didSetup = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var marriage: R.Marriage? { draft.marriages.first }

    private func update(_ change: (inout R.Marriage) -> Void) {
        guard var m = draft.marriages.first else { return }
        change(&m)
        draft.marriages[0] = m
    }

    private var origin: Binding<Bool?> {
        Binding(get: {
            switch marriage?.source {
            case .family: return true
            case .outside: return false
            default: return nil
            }
        }, set: { v in
            guard let v else { return }
            let m = R.firstMarriage(draft, source: v ? .family : .outside)
            if draft.marriages.isEmpty { draft.marriages = [m] } else { draft.marriages[0] = m }
        })
    }

    private var name: Binding<String> { Binding(get: { marriage?.name ?? "" }, set: { v in update { $0.name = v } }) }
    private var deceased: Binding<Bool> { Binding(get: { marriage?.deceased ?? false }, set: { v in update { $0.deceased = v } }) }
    private var visible: Binding<Bool> {
        Binding(get: { marriage?.visible ?? R.defaultVisible }, set: { v in update { $0.visible = v } })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            if let h = state.registered.husband {
                FamilyMiniLabel(L10n.t(A.husband, "Husband"))
                FamilyPickedRow(name: h.fullName, sub: L10n.t(A.registeredHusband, "Recorded in the tree"), onChange: nil)
            } else {
                tiles
                if draft.marital == .married { husbandFields }
            }
        }
        .animation(reduceMotion ? DSMotion.fade : DSMotion.reveal, value: draft.marital)
        .animation(reduceMotion ? DSMotion.fade : DSMotion.reveal, value: marriage?.source)
        .onAppear(perform: setup)
    }

    private var tiles: some View {
        HStack(spacing: DS.Spacing.sm) {
            SignupChoiceTile(title: L10n.t(A.married, "Married"), glyph: .rings, tint: DS.Color.saduFill,
                             selected: draft.marital == .married) { draft.marital = .married }
            SignupChoiceTile(title: L10n.t(A.single, "Not married"), glyph: .symbol("xmark"), tint: DS.Color.slateFill,
                             selected: draft.marital == .single) { draft.marital = .single }
        }
    }

    @ViewBuilder
    private var husbandFields: some View {
        FamilyMiniLabel(L10n.t(A.husband, "Husband"))
        FamilyOriginPills(fromFamily: origin)
        if let m = marriage {
            if m.source == .family {
                if let id = m.manId.flatMap(UUID.init(uuidString:)) {
                    FamilyPickedRow(name: manName(id), sub: L10n.t(A.fromFamilyTree, "From the family tree")) {
                        update { $0.manId = nil; $0.childrenExisting = [] }
                    }
                } else {
                    FamilyManSearch(placeholder: L10n.t(A.searchHusband, "Search for your husband in the tree"), text: $search) { man in
                        store.pickedNames[man.id] = man.fullName
                        update { $0.manId = R.idText(man.id); $0.name = man.fullName; $0.childrenExisting = [] }
                        search = ""
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    DSComposerField(icon: "person.fill", label: L10n.t(A.threeName, "Three-part name"),
                                    placeholder: L10n.t(SignupText.outsideNameExample, "e.g. Khalid Abdullah Yousef"),
                                    text: name, limit: R.nameMaxLength, required: true)
                    FamilyNameHint(state: R.outsideNameState(m.name ?? ""))
                }
            }
            FamilyMiniLabel(L10n.t(A.hisStatus, "His status"))
            FamilyStatusToggle(deceased: deceased)
            FamilyDropdownField(label: L10n.t(A.showHusband, "Show husband"), options: FamilyVisibilityOptions.all,
                                selection: visible, isOpen: $visOpen)
            if R.showsOtherMarriage(serverAllows: state.otherMarriages) {
                SignupFatherLink(L10n.t(A.addOtherMarriage, "Add another marriage")) {}
            }
        }
    }

    private func manName(_ id: UUID) -> String {
        store.pickedNames[id] ?? memberVM.member(byId: id)?.fullName ?? marriage?.name ?? ""
    }

    private func setup() {
        guard !didSetup else { return }
        didSetup = true
        visOpen = dropdownOpen
        // الزوج المسجّل: «متزوجة» تلقائياً وزواجه في المسودة (لأبنائه في الخطوة التالية) — لا بند له
        draft = R.withRegisteredHusband(draft, state.registered.husband)
    }
}
