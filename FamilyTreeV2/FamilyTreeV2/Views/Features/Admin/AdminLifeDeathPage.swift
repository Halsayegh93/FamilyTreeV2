import SwiftUI

// MARK: - «الأحياء والوفيات» (طلب المالك ٢٠٢٦-١١-٢٩)
//
// مربّعا «هل ما زالوا أحياء؟» و«تواريخ وفاة ناقصة» في «يحتاج مراجعتك» صارا مربّعاً واحداً يفتح هذه الصفحة: قسمان بعنوانيهما
// بالترتيب — القائمة نفسها بأفعالها («حي ✓» / «متوفى») ثم صفحة تواريخ الوفاة نفسها («أدخل التاريخ»). كل رابط قديم لأيّهما
// (`AdminReviewListPage(review: .living)`، `DeathDatesCampaignPage()`) يصل هنا على قسمه (`start`).

struct AdminLifeDeathPage: View {
    enum Section: String, Hashable { case living, death }

    var start: Section = .living

    static var title: String { L10n.t("الأحياء والوفيات", "Living & deaths") }

    var body: some View {
        ScrollViewReader { proxy in
            AdminPage(header: AdminPageHeader(title: Self.title,
                                              subtitle: L10n.t("من لم يُراجَع بعد، ومن ينقصه تاريخ وفاة",
                                                               "Who still needs a check, and who lacks a death date")),
                      content: AnyView(content))
                .onAppear {
                    guard start == .death else { return }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                        withAnimation(DS.Anim.smooth) { proxy.scrollTo(Section.death, anchor: .top) }
                    }
                }
        }
        .debugStackProbe("AdminLifeDeathPage")
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: DS.Hub.sectionGap) {
            VStack(alignment: .leading, spacing: DS.Hub.sectionHeadingGap) {
                AdminSectionLabel(title: L10n.t("هل ما زالوا أحياء؟", "Still alive?"))
                AnyView(AdminReviewListPage(review: .living, branchSet: nil, embedded: true))
            }
            .id(Section.living)
            VStack(alignment: .leading, spacing: DS.Hub.sectionHeadingGap) {
                AdminSectionLabel(title: L10n.t("تواريخ وفاة ناقصة", "Missing death dates"))
                AnyView(DeathDatesCampaignPage(embedded: true))
            }
            .id(Section.death)
        }
    }
}
