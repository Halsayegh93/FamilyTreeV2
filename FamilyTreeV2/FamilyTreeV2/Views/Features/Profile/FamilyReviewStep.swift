import SwiftUI

// MARK: - «مراجعة البيانات» (العيّنة ٠٦)
//
// الأب (مربوط ✓ · من التسجيل) · الأم · الزوج (أو «غير متزوجة») · الأبناء، و«تعديل» لكل صفّ يرجع لخطوته ثم إلى المراجعة.
// لا يصل شيء للإدارة قبل «إرسال للإدارة» (الزرّ في الصدفة)، وخطأ الإرسال سطر أحمر هنا.

struct FamilyReviewStep: View {
    typealias R = DaughterFamilyRules
    private typealias A = DaughterFamilyRules.Ar

    let state: R.State
    let draft: R.Draft
    let error: String?
    let onEdit: (R.Step) -> Void

    @ObservedObject private var store = DaughterFamilyStore.shared
    @EnvironmentObject private var memberVM: MemberViewModel

    private var rows: [R.ReviewRow] {
        var s = state
        s.draft = draft
        let manId = draft.marriages.first?.manId.flatMap(UUID.init(uuidString:))
        let picked = manId.flatMap { store.pickedNames[$0] ?? memberVM.member(byId: $0)?.fullName }
        let motherFatherId = draft.mother?.fatherId.flatMap(UUID.init(uuidString:))
        let motherFather = motherFatherId.flatMap { store.pickedNames[$0] ?? memberVM.member(byId: $0)?.fullName }
        return R.reviewRows(s, husbandPicked: picked, children: store.children(of: manId), motherFatherName: motherFather)
    }

    /// الرجل المحفوظ في المسودة (من الشجرة أو المسجّل) — أبناؤه يُطلبون عند الظهور (بعد إعادة فتح التطبيق ليسوا في الذاكرة)
    private var treeManId: UUID? {
        guard let m = draft.marriages.first, m.source != .outside, !m.childrenExisting.isEmpty else { return nil }
        return m.manId.flatMap(UUID.init(uuidString:))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            SignupBoxTitle(icon: "doc.fill", title: L10n.t(A.reviewTitle, "Review your details"))
            let shape = RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous)
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                    if i > 0 { Rectangle().fill(DS.Color.cardBorder).frame(height: DS.Border.width) }
                    rowView(row)
                }
            }
            .padding(.horizontal, DS.Spacing.md)
            .background(shape.fill(DS.Color.cardBackgroundSoft.opacity(DS.Opacity.selectedStroke)))
            .overlay(shape.strokeBorder(DS.Color.cardBorder, lineWidth: DS.Border.width))
            if let error {
                DSNoteCard(error, icon: "exclamationmark.triangle.fill", tint: DS.Color.error)
            }
        }
        .task(id: treeManId) { if let id = treeManId { _ = await store.husbandChildren(id) } }
    }

    private func rowView(_ row: R.ReviewRow) -> some View {
        HStack(alignment: .top, spacing: DS.Spacing.smd) {
            Text(row.label)
                .dsFont(.footnote).foregroundColor(DS.Color.textSecondary)
                .frame(width: DS.Icon.rowLarge + DS.Spacing.lg, alignment: .leading)
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                ForEach(Array(row.lines.enumerated()), id: \.offset) { _, line in
                    VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                        Text(verbatim: line.value).dsFont(.body).foregroundColor(DS.Color.textPrimary).monospacedDigit()
                            .fixedSize(horizontal: false, vertical: true)
                        if !line.sub.isEmpty || line.linked {
                            subText(line)
                                .dsFont(.footnote).foregroundColor(DS.Color.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let step = row.edit {
                Button { onEdit(step) } label: {
                    Label(L10n.t(A.edit, "Edit"), systemImage: "pencil")
                        .dsFont(.chip).foregroundColor(DS.Color.info)
                        .frame(minWidth: DS.Icon.tapTarget, minHeight: DS.Icon.tapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.t(A.edit, "Edit") + " " + row.label)
            }
        }
        .padding(.vertical, DS.Spacing.sm)
        .accessibilityElement(children: .contain)
    }

    private func subText(_ line: R.ReviewLine) -> Text {
        guard line.linked else { return Text(verbatim: line.sub) }
        return Text(L10n.t(A.linked, "Linked ✓")).foregroundColor(DS.Color.success) + Text(verbatim: " · " + line.sub)
    }
}
