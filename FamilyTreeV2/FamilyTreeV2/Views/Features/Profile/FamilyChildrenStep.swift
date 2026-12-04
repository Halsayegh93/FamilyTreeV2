import SwiftUI

// MARK: - الأبناء (العيّنتان ٠٥أ · ٠٥ب)
//
// زوج من الشجرة (أو مسجّل): «أبناؤكما» — أبناؤه من `daughter_family_husband_children` (بعد حفظه في المسودة؛ السيرفر يرفض غيره)
// بمربّعات ✓ و«لا يوجد أبناء منه»، ثم «ابن أو بنت غير موجود في الشجرة». المسجّل ابناً لها مقفل «مسجّل في الشجرة»، ومن أمّه
// مسجّلة غيرها معطّل «أمّه مسجّلة»، والسنة تظهر فقط إن أرجعها السيرفر. زوج من خارج العائلة: «الأبناء» و«تخطّي — لا يوجد أبناء»،
// يُضافون تحتها في شجرة النساء، و«الظهور في شجرة النساء».

struct FamilyChildrenStep: View {
    typealias R = DaughterFamilyRules
    private typealias A = DaughterFamilyRules.Ar

    let state: R.State
    @Binding var draft: R.Draft

    @ObservedObject private var store = DaughterFamilyStore.shared
    @EnvironmentObject private var memberVM: MemberViewModel
    @State private var loading = false
    /// آخر تحميل لأبنائه فشل (انقطاع أو رفض) — سطر و«إعادة المحاولة»
    @State private var loadFailed = false
    @State private var visOpen = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var marriage: R.Marriage? { draft.marriages.first }
    private var manId: UUID? { marriage?.manId.flatMap(UUID.init(uuidString:)) }
    /// زوج مسجّل من خارج العائلة (`registered.husband.family = false`) — أبناؤه تحتها في شجرة النساء
    private var registeredOutside: Bool { marriage?.source == .registered && state.registeredHusbandOutside }
    /// زوج من رجال الشجرة (مختار أو مسجّل) — «أبناؤكما» و«إضافة ابن» تحته
    private var fromTree: Bool { marriage?.source == .family || (marriage?.source == .registered && !registeredOutside) }
    private var husbandName: String {
        let id = manId
        return id.flatMap { store.pickedNames[$0] ?? memberVM.member(byId: $0)?.fullName }
            ?? state.registered.husband?.fullName ?? marriage?.name ?? ""
    }
    private var treeKids: [R.TreeChild] { store.children(of: manId) }

    private func update(_ change: (inout R.Marriage) -> Void) {
        guard var m = draft.marriages.first else { return }
        change(&m)
        draft.marriages[0] = m
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            if fromTree { familyContent } else { outsideContent }
        }
        .animation(reduceMotion ? DSMotion.fade : DSMotion.reveal, value: marriage?.childrenNew.map(\.key))
        .task(id: manId) { await loadKids() }
        .onAppear {
            // الزوج المسجّل: زواجه في المسودة قبل أي شيء (لو فُتحت هذه الخطوة أولاً)
            draft = R.withRegisteredHusband(draft, state.registered.husband)
            // زوج من خارج العائلة: صفّ فارغ جاهز للكتابة (الفارغ لا يُحفظ)
            guard !fromTree, let m = marriage, m.childrenNew.isEmpty, !m.childrenNone else { return }
            addKid()
        }
    }

    // MARK: زوج من الشجرة (٠٥أ)

    @ViewBuilder
    private var familyContent: some View {
        SignupBoxTitle(icon: "person.2.fill", title: L10n.t(A.yourChildren, "Your children"), tint: DS.Color.palmFill)
        treeBox
        FamilyMiniLabel(L10n.t(A.notInTreeKids, "A son or daughter not in the tree"))
        kidRows
        FamilyAddKidButton(action: addKid)
        FamilyInfoLine(text: L10n.t(A.addSonHint(R.first(husbandName)),
                                    "«Add son» under him: sons in the family tree, daughters in the women's tree."))
    }

    private var treeBox: some View {
        let shape = RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous)
        let m = marriage
        return VStack(spacing: 0) {
            (Text(L10n.t(A.underPrefix, "Under ")) + Text(verbatim: R.short(husbandName)).fontWeight(.semibold)
             + Text(L10n.t(A.underTail, " in the tree")))
                .dsFont(.footnote).foregroundColor(DS.Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, DS.Spacing.md)
                .padding(.vertical, DS.Spacing.sm)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DS.Color.fieldFill.opacity(DS.Opacity.selectedStroke))
            if loading && treeKids.isEmpty {
                SignupFatherSkeleton().padding(DS.Spacing.sm)
            } else if loadFailed && treeKids.isEmpty {
                failedLine
            }
            ForEach(treeKids) { c in
                Rectangle().fill(DS.Color.cardBorder.opacity(DS.Opacity.selectedStroke)).frame(height: DS.Border.width)
                let picked = c.isMine || (m?.childrenExisting.contains { R.sameId($0, c.id) } ?? false)
                FamilyCheckRow(title: c.firstName, sub: c.birthYear.map { "\($0)" },
                               checked: picked, disabled: c.isMine || c.hasOtherMother,
                               note: c.isMine ? L10n.t(A.registeredHusband, "Recorded in the tree")
                                     : c.hasOtherMother ? L10n.t(A.hasMother, "Mother recorded") : nil) {
                    toggle(c)
                }
            }
            Rectangle().fill(DS.Color.cardBorder.opacity(DS.Opacity.selectedStroke)).frame(height: DS.Border.width)
            FamilyCheckRow(title: L10n.t(A.noChildrenFromHim, "No children from him"), checked: m?.childrenNone ?? false) {
                update { m in
                    m.childrenNone.toggle()
                    if m.childrenNone { m.childrenExisting = []; m.childrenNew = [] }
                }
            }
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(DS.Color.cardBorder, lineWidth: DS.Border.width))
    }

    private func toggle(_ c: R.TreeChild) {
        update { m in
            let id = R.idText(c.id)
            if let i = m.childrenExisting.firstIndex(where: { R.sameId($0, c.id) }) {
                m.childrenExisting.remove(at: i)
            } else {
                m.childrenExisting.append(id)
                m.childrenNone = false
            }
        }
    }

    // MARK: زوج من خارج العائلة (٠٥ب)

    @ViewBuilder
    private var outsideContent: some View {
        HStack(spacing: DS.Spacing.sm) {
            SignupBoxTitle(icon: "person.2.fill", title: L10n.t(A.children, "Children"), tint: DS.Color.palmFill)
            Button(action: skip) {
                Text(L10n.t(A.skipNone, "Skip — no children"))
                    .dsFont(.chip).foregroundColor(DS.Color.info)
                    .frame(minHeight: DS.Icon.tapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .fixedSize()
        }
        Text(L10n.t(A.fromOutsideHusband(R.tidy(husbandName)), "From him — added under you in the women's tree."))
            .dsFont(.footnote).foregroundColor(DS.Color.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
        if marriage?.childrenNone == true {
            FamilyCheckRow(title: L10n.t(A.noChildren, "No children"), checked: true) { update { $0.childrenNone = false } }
        }
        // الزوج المسجّل من خارج العائلة: أبناؤه المسجّلون تحتها (إن وُجدوا) بمربّعات ✓
        if registeredOutside && !treeKids.isEmpty { treeBox }
        if registeredOutside && loadFailed && treeKids.isEmpty { failedLine }
        kidRows
        FamilyAddKidButton(action: addKid)
        FamilyDropdownField(label: L10n.t(A.visibleInWomenTree, "Shown in the women's tree"), options: FamilyVisibilityOptions.all,
                            selection: Binding(get: { marriage?.childrenVisible ?? R.defaultVisible },
                                               set: { v in update { $0.childrenVisible = v } }),
                            isOpen: $visOpen)
    }

    /// «تخطّي — لا يوجد أبناء»: يُعلَّم ويُمسح المكتوب (الإرسال يتجاهل الأبناء)
    private func skip() {
        update { m in
            m.childrenNone = true
            m.childrenNew = []
            m.childrenExisting = []
        }
    }

    // MARK: الأبناء الجدد

    @ViewBuilder
    private var kidRows: some View {
        if let m = marriage {
            ForEach(Array(m.childrenNew.enumerated()), id: \.element.key) { i, c in
                FamilyKidRow(index: i + 1, child: Binding(get: { draft.marriages.first?.childrenNew.first { $0.key == c.key } ?? c },
                                                          set: { v in update { mm in
                                                              if let j = mm.childrenNew.firstIndex(where: { $0.key == c.key }) { mm.childrenNew[j] = v }
                                                          } }),
                             onRemove: { update { $0.childrenNew.removeAll { $0.key == c.key } } })
                    .transition(.dsReveal(reduceMotion: reduceMotion))
            }
        }
    }

    private func addKid() {
        update { m in
            guard m.childrenNew.count < R.maxNewChildren else { return }
            m.childrenNone = false
            m.childrenNew.append(R.NewChild(key: R.nextChildKey(m)))
        }
    }

    /// «تعذّر تحميل أبنائه» + «إعادة المحاولة» (كالأندرويد `_failedLine`)
    private var failedLine: some View {
        HStack(spacing: DS.Spacing.sm) {
            FamilyInfoLine(text: L10n.t(A.kidsLoadFailed, "Couldn't load his children — check the connection"),
                           icon: "wifi.slash", tint: DS.Color.error)
            Button { Task { await loadKids(force: true) } } label: {
                Text(L10n.t(A.retry, "Try again"))
                    .dsFont(.chip).foregroundColor(DS.Color.info)
                    .padding(.horizontal, DS.Spacing.sm)
                    .frame(minHeight: DS.Icon.tapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .fixedSize()
            .disabled(loading)
        }
        .padding(.leading, DS.Spacing.md)
        .padding(.trailing, DS.Spacing.xs)
        .padding(.vertical, DS.Spacing.xs)
    }

    private func loadKids(force: Bool = false) async {
        guard fromTree || registeredOutside, let id = manId else { return }
        loading = true
        loadFailed = false
        loadFailed = await store.husbandChildren(id, force: force) == nil
        loading = false
    }
}
