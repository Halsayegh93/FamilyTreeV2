import SwiftUI

// MARK: - «المناسبات والإعلانات» (إعادة التصميم ٢٠٢٦-١١-٢٦ — spec C.11، الوحدة U14، النموذج ٧)
//
// صفحة واحدة تتمرّر بعناوين صغيرة — بلا تبويبات ولا مبدّلات، وبترتيب اتجاه المالك «أ — فرح وعزاء» (٢٠٢٦-١١-٠٦):
//   الرأس: «‹ الإدارة» · العنوان قائمة الأقسام «المناسبات والإعلانات ⌄» · التاريخ · «＋ إنشاء» ذهبي واحد (بدل زرّي «إرسال
//     إشعار» و«تصميم إعلان» — spec E.15) يفتح المنشئ الواحد `AdminCreateWindow` على «ماذا تنشئ؟» بأنواع دورك وحدها
//     (`AdminCreateKind.allowed`) · سطر أرقام الرأس للمالك والمدير: «1 وفاة لم تُعلن ‹» «3 مجدولة ‹» «2 ذكرى هذا الأسبوع ‹»
//     — كلٌّ يمرّر الصفحة إلى قسمه.
//   ترتيب المالك ٢٠٢٦-١١-٢٨ (`AdminAreaLayout.groups("occasions")`): القادم ← عزاء وذكرى ← أفراح العائلة ← المنشور.
//   ١ «القادم» (المالك والمدير + `occasions.published`): «مجدول» بصفوفه («تعديل» · «إلغاء الموعد»).
//   ٢ «عزاء وذكرى»: وفاة لم تُعلن (المالك والمدير) بـ«إعلان» ← `DeathAnnouncementBox`، ذكرى الراحلين خلال 30 يوماً بحبّة
//     «اليوم»/«بعد 3 أيام»، ثم «متوفون بلا تاريخ وفاة كامل 134 ‹» ← `DeathDatesCampaignPage` (`canEditMembers`).
//   ٣ «أفراح العائلة» (من الأخبار، خلال 30 يوماً): ثلاثة ثم «عرض الكل (N)»، و«بطاقة» على كل فرح ← المصمّم على قالبه.
//   ٤ «الإعلانات عند الفتح» (المالك والمدير): صفوف بـ«إيقاف» (تأكيد). الإنشاء من «＋ إنشاء» وحده (spec E.16).
//   ٥ «المنشور» (المالك والمدير + `occasions.published`): «المنشور N ‹» و«تصل الإشعارات إلى N جهازاً 93٪ ‹» (المالك ←
//     «الأجهزة ووصول الإشعارات» في «التطبيق والنظام»).
// كل أمر = صلاحية الدور × «يعدّل» القسم في جدول السيرفر (`adminCanEdit(.occasions)`): المراقب «للاطلاع» بلا أزرار
// (`AdminOccasionsLogic.Access`). الحالات لكل قسم وحده (هيكل · خطأ بإعادة المحاولة · فارغ)، وآخر الصفحة «آخر تحديث».
// الهبوط: `AdminOccasionsAnchor` — معامل `init` الصريح يغلب `AdminAreaRouter.take(.occasions, hop:)` («اليوم»).
// الكتابة (الإيقاف، إلغاء الموعد، الإرسال) تمرّ بـ`DebugAdminProbe.dryRun` (T0). حارس المكدس: الصفحة والأقسام طبقات خلف
// `AnyView`، والوجهات خلف `AdminLazyPage`، والمنشئ في نافذته المستقلّة (لا مُعدِّل عرض على «اليوم»).
// لا قراءة جديدة على السيرفر: الأعضاء، `death_announcements`، `scheduled_notifications`، الأخبار، وإشعاراتك، والأجهزة.

/// نصوص مشتركة بين الصفحة والمنشئ
enum AdminOccasionsText {
    /// «توفي ١٨ أكتوبر» / «توفيت …» — والتاريخ غير الكامل (السنة فقط، هجري، بلا تاريخ) «لا يوجد تاريخ كامل للوفاة»
    /// بدل يوم خاطئ (السنة وحدها محفوظة ١ يناير — `DeceasedMemorial.classify`)
    static func deathLine(_ m: FamilyMember) -> String {
        let verb = m.isFemale ? L10n.t("توفيت", "Died") : L10n.t("توفي", "Died")
        guard case let .exact(year, month, day) = DeceasedMemorial.classify(m.deathDate),
              let date = DeceasedMemorial.gregorian.date(from: DateComponents(year: year, month: month, day: day)) else {
            return DeathDatesCampaign.noFullDate
        }
        return "\(verb) \(shortDate(date))"
    }

    /// يوم الوفاة في طرف صفّ «وفاة لم تُعلن»: «اليوم» · «أمس» · «18 نوفمبر» — nil للتاريخ غير الكامل
    static func deathDay(_ m: FamilyMember) -> String? {
        guard case let .exact(year, month, day) = DeceasedMemorial.classify(m.deathDate),
              let date = DeceasedMemorial.gregorian.date(from: DateComponents(year: year, month: month, day: day)) else {
            return nil
        }
        return relativeDay(date)
    }

    /// «المرحوم» / «المرحومة»
    static func late(_ m: FamilyMember) -> String {
        m.isFemale ? L10n.t("المرحومة", "the late") : L10n.t("المرحوم", "the late")
    }

    static func dayTitle(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = LanguageManager.shared.locale
        f.dateFormat = L10n.isArabic ? "EEEE d MMMM" : "EEEE d MMM"
        return f.string(from: date)
    }

    /// وصف الرأس: «الخميس، 26 نوفمبر» — أرقام لاتينية (spec A.10، النموذج ٧)
    static func headerDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: L10n.isArabic ? "ar_KW@numbers=latn" : "en_US")
        f.dateFormat = L10n.isArabic ? "EEEE، d MMMM" : "EEEE, d MMMM"
        return f.string(from: date)
    }

    static func time(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: L10n.isArabic ? "ar_KW@numbers=latn" : "en_US")
        f.dateFormat = "h:mm a"
        return f.string(from: date)
    }

    /// «اليوم» · «أمس» · «2 نوفمبر»
    static func relativeDay(_ date: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return L10n.t("اليوم", "today") }
        if cal.isDateInYesterday(date) { return L10n.t("أمس", "yesterday") }
        return shortDate(date)
    }

    static func shortDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: L10n.isArabic ? "ar_KW@numbers=latn" : "en_US")
        f.dateFormat = Calendar.current.isDate(date, equalTo: Date(), toGranularity: .year) ? "d MMMM" : "d MMMM yyyy"
        return f.string(from: date)
    }
}

// MARK: - الصفحة

struct AdminOccasionsPage: View {
    /// قسم يُفتح عليه — يغلب هبوط «اليوم» المخزَّن (`AdminAreaRouter.take(.occasions, hop:)`)
    private let anchor: AdminOccasionsAnchor?

    init(anchor: AdminOccasionsAnchor? = nil) {
        self.anchor = anchor
    }

    @EnvironmentObject var authVM: AuthViewModel
    @EnvironmentObject var memberVM: MemberViewModel
    @EnvironmentObject var newsVM: NewsViewModel
    @EnvironmentObject var notificationVM: NotificationViewModel
    @Environment(\.adminAreaHop) private var hop
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// المعلن عنهم — nil قبل الجلب أو إن تعذّر (فلا تظهر «وفاة لم تُعلن» خطأً)
    @State private var announced: Set<UUID>? = nil
    @State private var announcedHealth: AdminStoreHealth = .idle
    /// الإشعارات المجدولة — الجلب لا يبلّغ عن فشله (`NotificationViewModel`)، فالحال تحميل ثم وصول
    @State private var scheduledHealth: AdminStoreHealth = .idle
    @State private var newsHealth: AdminStoreHealth = .idle
    /// جلب الأعضاء من هذه الصفحة (`AdminTodayLogic.membersFetchEnded`): علامة الفشل في نموذج الأعضاء تبقى من جلب سابق
    /// حتى ينجح جلب، فلا تُقرأ وحدها أثناء «أعد المحاولة» (F2، كما في «اليوم» F1)
    @State private var membersFetch: AdminStoreHealth = .idle
    /// وصلت إشعاراتك (عدد «المنشور» قبلها «—»)
    @State private var publishedReady = false
    /// ما يُحسب من الأعضاء مرة لكل تغيّر (لا مع كل رسم)
    @State private var feed = AdminUpcomingFeed.empty
    @State private var updatedAt: Date?
    @State private var started = false
    /// الهبوط ينتظر وصول الأرقام، ثم تُمرَّر الصفحة إليه
    @State private var pendingTarget: AdminOccasionsSection?
    @State private var scrollTarget: AdminOccasionsSection?
    /// كل سحب للتحديث يعيد جلب «الإعلانات عند الفتح» أيضاً
    @State private var refreshToken = 0

    private typealias Logic = AdminOccasionsLogic

    // MARK: الظهور

    private var access: Logic.Access {
        let kinds = AdminCreateKind.allowed(for: authVM)
        return .make(isAdmin: authVM.isAdmin, canSendNotifications: authVM.canSendNotifications,
                     cardKind: kinds.contains(.card),
                     announceKind: kinds.contains(.announcement) && authVM.adminCanEdit(.occasionsAnnounce),
                     seesPublished: authVM.adminSees(.occasionsPublished), areaEdit: authVM.adminCanEdit(.occasions),
                     canEditMembers: authVM.canEditMembers, familyEdit: authVM.adminCanEdit(.family),
                     ownerSystem: authVM.adminSees(.teamDevices))
    }

    /// أنواع «＋ إنشاء»: أنواع المنشئ لدورك (`AdminCreateKind.allowed`)، و«إرسال إشعار» بخانة `occasions.announce` كما كان
    private var creatorKinds: [AdminCreateKind] {
        AdminCreateKind.allowed(for: authVM).filter { $0 != .announcement || authVM.adminCanEdit(.occasionsAnnounce) }
    }

    /// الأعضاء: وصلوا = كلمة؛ وإلا حال جلب هذه الصفحة — هيكل أثناء التحميل، و«تعذّر التحميل» بعد أن ينتهي بفشل فقط (F2)
    private var membersHealth: AdminStoreHealth {
        AdminTodayLogic.membersHealth(hasMembers: !memberVM.allMembers.isEmpty, loadedAt: updatedAt, fetch: membersFetch)
    }

    // MARK: الصفحة

    // حارس المكدس: الصفحة طبقة خلف `AnyView`
    var body: some View {
        AnyView(page)
            .debugStackProbe("AdminOccasionsPage")
    }

    private var page: some View {
        let access = self.access
        let shown = Logic.sections(access)
        return ScrollViewReader { proxy in
            AdminHubPage {
                header(access)
            } content: {
                ForEach(shown, id: \.self) { section in
                    sectionView(section, access: access).id(section)
                }
                if let updatedAt {
                    AdminOccasionsFooter(date: updatedAt)
                }
            }
            .onChange(of: scrollTarget) { target in
                guard let target else { return }
                scrollTarget = nil
                if reduceMotion {
                    proxy.scrollTo(target, anchor: .top)
                } else {
                    withAnimation(DS.Anim.smooth) { proxy.scrollTo(target, anchor: .top) }
                }
            }
        }
        .task {
            if !started {
                started = true
                // الهبوط مرة واحدة — الصريح يغلب المخزَّن، والقسم المخفي لدورك يُتجاهل
                pendingTarget = Logic.scrollTarget(explicit: anchor, stored: AdminAreaRouter.take(.occasions, hop: hop),
                                                   shown: shown)
                rebuild()
            }
            // كل ظهور يجدّد المجدول والمعلن عنهم وإشعاراتك (كما كانت الصفحة) — الأعضاء والأخبار حين تفرغ فقط
            await load()
            if let target = pendingTarget {
                pendingTarget = nil
                scrollTarget = target
            }
        }
        .refreshable {
            refreshToken += 1
            await load(force: true)
        }
        .onChange(of: memberVM.membersVersion) { _ in rebuild() }
        .onChange(of: announced) { _ in rebuild() }
        .onReceive(NotificationCenter.default.publisher(for: .deathAnnouncementPublished)) { _ in
            Task { await reloadAnnounced() }
        }
    }

    // MARK: الرأس

    private func header(_ access: Logic.Access) -> some View {
        AdminBandHeader(title: AdminArea.occasions.title, subtitle: AdminOccasionsText.headerDate(Date()),
                        badge: access.readOnly ? AdminPageHeader.readOnlyText : nil,
                        isAreaRoot: true, items: headerItems(access)) {
            if access.create && !creatorKinds.isEmpty {
                AdminPillButton(title: L10n.t("إنشاء", "Create"), icon: "plus", style: .gold, action: openCreator)
                    .accessibilityHint(creatorKinds.map(\.title).joined(separator: L10n.t("، ", ", ")))
            }
        }
    }

    /// مربّعات الرأس (المالك والمدير) بمكوّن مربّعات «الوارد» (ترتيب «أ» ٢٠٢٦-١٢-٠١، `AdminOccasionHeaderTile`): «وفاة لم تُعلن»
    /// رصاصي · «مجدولة» ذهبي · «ذكرى الأسبوع» عنّابي — كل مربّع يمرّر الصفحة إلى قسمه كما كان رقمه، والصفر باهت بلا ضغطة
    /// (`AdminHeaderItemLook`)
    private func headerItems(_ access: Logic.Access) -> [AdminHeaderItem] {
        guard access.headerLine else { return [] }
        let f = feed
        let deathsHealth = AdminStoreHealth.combined([membersHealth, announcedHealth])
        func tile(_ t: AdminOccasionHeaderTile, value: Int, health: AdminStoreHealth, retry: (() -> Void)?,
                  spoken: String) -> AdminHeaderItem {
            AdminHeaderItem(id: t.rawValue, value: value, label: t.word, health: health,
                            tap: .action({ jump(t.section) }), retry: retry, spoken: spoken,
                            icon: t.icon.sfSymbol, fill: t.fill.color)
        }
        var items: [AdminHeaderItem] = [
            tile(.unannounced, value: f.deaths.count, health: deathsHealth, retry: { Task { await reloadAnnounced() } },
                 spoken: L10n.t("\(f.deaths.count) وفاة لم تُعلن، ينقلك إلى عزاء وذكرى",
                                "\(f.deaths.count) unannounced deaths, moves to condolences"))
        ]
        if access.announcements {
            let n = notificationVM.scheduledNotifications.count
            items.append(tile(.scheduled, value: n, health: scheduledHealth, retry: nil,
                              spoken: L10n.t("\(n) إشعارات مجدولة، ينقلك إلى القادم",
                                             "\(n) scheduled pushes, moves to coming up")))
        }
        items.append(tile(.memorialWeek, value: f.memorialWeek, health: membersHealth,
                          retry: { Task { await reloadMembers() } },
                          spoken: L10n.t("\(f.memorialWeek) ذكرى هذا الأسبوع، ينقلك إلى عزاء وذكرى",
                                         "\(f.memorialWeek) memorials this week, moves to condolences")))
        return items
    }

    private func jump(_ section: AdminOccasionsSection) {
        scrollTarget = section
    }

    /// «＋ إنشاء» — المنشئ الواحد في نافذته المستقلّة على «ماذا تنشئ؟» بأنواع دورك
    private func openCreator() {
        let kinds = creatorKinds
        guard let first = kinds.first else { return }
        AdminCreateWindow.open(first, chooser: true, kinds: kinds,
                               authVM: authVM, newsVM: newsVM, notificationVM: notificationVM, memberVM: memberVM)
    }

    // MARK: الأقسام — كلٌّ طبقة خلف `AnyView`

    private func sectionView(_ section: AdminOccasionsSection, access: Logic.Access) -> AnyView {
        switch section {
        case .joys:
            return AnyView(AdminOccasionsJoysCard(health: newsHealth, canCard: access.card,
                                                  retry: { Task { await reloadNews() } }))
        case .grief:
            return AnyView(AdminOccasionsGriefCard(feed: feed, membersHealth: membersHealth,
                                                   announcedHealth: announcedHealth, access: access,
                                                   retryMembers: { Task { await reloadMembers() } },
                                                   retryAnnounced: { Task { await reloadAnnounced() } }))
        case .launch:
            return AnyView(AdminLaunchAnnouncementsCard(canStop: access.stopLaunch, canCreate: access.create,
                                                        refreshToken: refreshToken))
        case .upcoming:
            return AnyView(AdminOccasionsAnnouncementsCard(part: .upcoming, scheduledHealth: scheduledHealth,
                                                           canEdit: access.editScheduled,
                                                           showsReach: access.reach, publishedReady: publishedReady,
                                                           retryScheduled: { Task { await reloadScheduled() } }))
        case .published:
            return AnyView(AdminOccasionsAnnouncementsCard(part: .published, scheduledHealth: scheduledHealth,
                                                           canEdit: access.editScheduled,
                                                           showsReach: access.reach, publishedReady: publishedReady,
                                                           retryScheduled: { Task { await reloadScheduled() } }))
        }
    }

    // MARK: الجلب

    private func rebuild() {
        feed = AdminUpcomingFeed(members: memberVM.allMembers, announced: authVM.isAdmin ? announced : nil,
                                 countsIncomplete: authVM.canEditMembers)
    }

    private func load(force: Bool = false) async {
        if memberVM.allMembers.isEmpty || force { await fetchMembers(force: force) }
        // «أفراح العائلة» من الأخبار المحمّلة نفسها (لكل الأدوار)
        if newsVM.allNews.isEmpty || force {
            await reloadNews(force: force)
        } else if newsHealth == .idle {
            newsHealth = .loaded(at: Date())
        }
        if authVM.isAdmin {
            await withTaskGroup(of: Void.self) { group in
                group.addTask { @MainActor in await reloadScheduled() }
                group.addTask { @MainActor in await reloadAnnounced() }
                group.addTask { @MainActor in
                    await notificationVM.fetchNotifications(force: force)
                    publishedReady = true
                }
                // نفس مخزن «الأجهزة ووصول الإشعارات» (الفريق والأمان — للمالك فقط) — رقم واحد بتعريف واحد في المكانين
                if authVM.adminSees(.teamDevices) {
                    group.addTask { @MainActor in await AdminDeviceReachStore.shared.refresh(force: force) }
                }
            }
        }
        updatedAt = Date()
        rebuild()
    }

    private func reloadMembers() async {
        await fetchMembers(force: true)
        rebuild()
    }

    /// جلب الأعضاء بحاله: أثناءه هيكل، وبعده وصلوا أو فشل حقيقي — الملغى (غادر الصفحة) هيكل يُعاد في الظهور التالي
    private func fetchMembers(force: Bool) async {
        membersFetch = membersFetch.beginning()
        await memberVM.fetchAllMembers(force: force)
        membersFetch = AdminTodayLogic.membersFetchEnded(hasMembers: !memberVM.allMembers.isEmpty,
                                                         loadFailed: memberVM.membersLoadFailed && !Task.isCancelled)
    }

    private func reloadNews(force: Bool = true) async {
        newsHealth = newsHealth.beginning()
        await newsVM.fetchNews(force: force)
        newsHealth = newsHealth.ending(success: newsVM.newsLoadError == nil)
    }

    private func reloadAnnounced() async {
        guard authVM.isAdmin else { return }
        announcedHealth = announcedHealth.beginning()
        let ids = await AdminTodayFetch.announcedDeathIds()
        if let ids { announced = ids }
        announcedHealth = announcedHealth.ending(success: ids != nil)
    }

    private func reloadScheduled() async {
        guard authVM.isAdmin else { return }
        scheduledHealth = scheduledHealth.beginning()
        await notificationVM.fetchScheduledNotifications()
        scheduledHealth = scheduledHealth.ending(success: true)
    }
}

/// «آخر تحديث 9:41» آخر الصفحة — ١٣ رمادي في الوسط (spec A.2)
private struct AdminOccasionsFooter: View {
    let date: Date

    var body: some View {
        Text(AdminStoreHealthText.updated(date))
            .dsFont(.subtitle)
            .foregroundColor(DS.Color.textTertiary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
    }
}

// MARK: - قطع مشتركة

/// قسم: العنوان (spec A.4) ثم بطاقته على بُعد ٨ — والبطاقتان في قسم واحد على بُعد ١٢
struct AdminOccasionsSectionStack<Content: View>: View {
    let title: String
    var note: String? = nil
    var link: AnyView? = nil
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Hub.sectionHeadingGap) {
            AdminSectionLabel(title: title, trailing: note, link: link)
            VStack(alignment: .leading, spacing: DS.Hub.cardGap) { content() }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// رابط «عرض الكل (N)» / «أقل» في طرف عنوان القسم — ١٥ كحلي، لمسه ٤٤ (spec A.4)
struct AdminOccasionsToggleLink: View {
    let total: Int
    @Binding var expanded: Bool

    var body: some View {
        Button {
            withAnimation(DS.Anim.snappy) { expanded.toggle() }
        } label: {
            AdminCardLinkLabel(title: expanded ? L10n.t("أقل", "Less")
                                               : L10n.t("عرض الكل (\(total))", "Show all (\(total))"),
                               showsChevron: false)
        }
        .buttonStyle(DSPressStyle())
        .accessibilityAddTraits(.isButton)
    }
}

/// صفّ في بطاقات الصفحة (spec A.6): البادئ (صورة العضو أو مربّع الأيقونة، أو لا شيء) · العنوان ١٥ / الوصف ١٣ رمادي
/// سطران · الطرف (حبّة، قيمة، سهم). ٤٤ لسطر و٥٦ لسطرين. من أحجام إمكانية الوصول الطرف تحت النص فلا يُضغط النص
struct AdminOccasionsRow<Leading: View, Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var leading: () -> Leading
    @ViewBuilder var trailing: () -> Trailing
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let twoLines = subtitle.map { !$0.isEmpty } ?? false
        let stacked = typeSize.isAccessibilitySize
        HStack(alignment: stacked ? .top : .center, spacing: DS.Spacing.md) {
            leading()
            if stacked {
                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    text
                    trailing()
                }
                Spacer(minLength: 0)
            } else {
                text
                Spacer(minLength: DS.Spacing.xs)
                trailing()
            }
        }
        .padding(.vertical, DS.Spacing.xsm)
        .frame(minHeight: twoLines ? DS.Hub.rowMinHeightTwoLines : DS.Hub.rowMinHeight)
        .contentShape(Rectangle())
    }

    private var text: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
            Text(title)
                .dsFont(.body)
                .foregroundColor(DS.Color.textPrimary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .dsFont(.subtitle)
                    .foregroundColor(DS.Color.textTertiary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// قسم فارغ: بطاقة بسطر واحد هادئ (ما الفارغ — وأول إجراء إن وُجد)
struct AdminOccasionsQuietLine: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(spacing: DS.Spacing.md) {
            AdminIconSquare(symbol: icon, tint: DS.Color.textTertiary, filled: false, glyph: DS.Glyph.md)
            Text(text)
                .dsFont(.subtitle)
                .foregroundColor(DS.Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: DS.Hub.rowMinHeight, alignment: .leading)
        .adminCard()
        .accessibilityElement(children: .combine)
    }
}

/// صفّ «تعذّر …» داخل بطاقة قسم يعرض بقية بياناته (كل مخزن يفشل وحده — spec C.11): مربّع خفيف + السطر + «أعد المحاولة»
struct AdminOccasionsRetryRow: View {
    let text: String
    let retry: () -> Void

    var body: some View {
        AdminOccasionsRow(title: text) {
            AdminIconSquare(symbol: "exclamationmark.triangle.fill", tint: DS.Color.error, filled: false)
        } trailing: {
            AdminPillButton(title: AdminStoreHealthText.retry, icon: "arrow.clockwise", style: .soft, action: retry)
        }
    }
}

// MARK: - صفوف بترتيب «الوارد» «أ» (٢٠٢٦-١٢-٠١، occasions.png)

/// صفّ «المناسبات» = صفّ «الوارد» نفسه (`AdminInboxRow(inCard:)`) داخل بطاقة القسم: مربّع النوع ٤٠ بلونه ورمزه الأبيض، وحرف
/// الشخص أو صورته على ركنه حين يكون الصفّ عن شخص · الاسم والوقت · كلمة النوع بلونه « · » التفاصيل الرمادية · الأزرار تحته.
/// القرار (الكلمة، اللون، الرمز، حرف الشخص) من `AdminOccasionTypeLook`
enum AdminOccasionsRows {
    static func model(_ look: AdminOccasionTypeLook, name: String, person: String? = nil, personURL: String? = nil,
                      meta: String = "", detail: String) -> AdminInboxRowModel {
        AdminInboxRowModel(name: name, avatarName: look.showsPerson ? (person ?? "") : "",
                           avatarURL: look.showsPerson ? personURL : nil,
                           typeIcon: look.icon.sfSymbol, typeFill: look.fill.color,
                           typeWord: look.word, typeInk: look.ink.color, time: meta, ask: detail)
    }

    /// صفّ باب («متوفون بلا تاريخ وفاة كامل»، «المنشور»): مربّع بلون نوعه · الاسم · سطر رمادي اختياري — بلا كلمة نوع
    static func door(_ door: AdminOccasionDoor, title: String, detail: String = "") -> AdminInboxRowModel {
        AdminInboxRowModel(name: title, avatarName: "", avatarURL: nil, typeIcon: door.icon.sfSymbol,
                           typeFill: door.fill.color, time: "", ask: detail)
    }

    /// الفاصل بين صفّين يبدأ من النص بعد مربّع النوع
    static let dividerInset: CGFloat = DS.Hub.inboxTypeSquare + DSNoticeMetrics.gap

    /// الأزرار تحت النص (كما كانت: «تعديل» · «إلغاء الموعد» · «إعلان» · «بطاقة» · «إيقاف»)
    static func buttons<Content: View>(@ViewBuilder _ content: () -> Content) -> AnyView {
        let pills = content()
        return AnyView(AdminPillRow { pills }.padding(.top, DS.Spacing.xs))
    }
}

extension View {
    /// بطاقة قسم صفوفها صفوف «الوارد» (`inCard`): الحشوة الأفقية من البطاقة والعمودية من الصفّ
    func adminOccasionsCard() -> some View {
        self
            .padding(.horizontal, DS.Hub.cardPadding)
            .padding(.vertical, DS.Spacing.xxs)
            .frame(maxWidth: .infinity, alignment: .leading)
            .adminCard(padding: 0)
    }
}

/// صفّ باب بالسهم والعدد (`AdminOccasionsRows.door`) — «‹» حين يفتح
private struct AdminOccasionsDoorTrailing: View {
    let value: String
    var opens: Bool = true

    var body: some View {
        HStack(spacing: DS.Spacing.sm) {
            AdminRowValue(text: value)
            if opens { DSChevron() }
        }
    }
}

// MARK: - ١ «أفراح العائلة»

/// أخبار الزواج والمواليد والتهاني المنشورة خلال ٣٠ يوماً — الأحدث أولاً، ثلاثة ثم «عرض الكل (N)»؛ «بطاقة» تفتح المصمّم
/// على قالبها (زواج ← عقد قران، مولود ← قدوم مولود)
struct AdminOccasionsJoysCard: View {
    let health: AdminStoreHealth
    /// «بطاقة» (تصميم البطاقات × «يعدّل» القسم)
    let canCard: Bool
    let retry: () -> Void

    @EnvironmentObject private var authVM: AuthViewModel
    @EnvironmentObject private var memberVM: MemberViewModel
    @EnvironmentObject private var newsVM: NewsViewModel
    @EnvironmentObject private var notificationVM: NotificationViewModel
    @State private var showsAll = false

    static let joyTypes: [String] = ["زواج", "مولود", "تهنئة"]
    private static let windowDays = 30

    private var joys: [NewsPost] {
        let since = Date().addingTimeInterval(-Double(Self.windowDays) * 86_400)
        return newsVM.allNews
            .filter { Self.joyTypes.contains($0.type) && $0.timestamp >= since
                && ($0.approval_status == nil || $0.approval_status == "approved") }
            .sorted { $0.timestamp > $1.timestamp }
    }

    var body: some View {
        let all = joys
        let count = AdminOccasionsLogic.visibleCount(total: all.count, limit: AdminOccasionsLogic.collapsedRows,
                                                     expanded: showsAll)
        let visible = Array(all.prefix(count))
        AdminOccasionsSectionStack(
            title: AdminAreaGroup.joys.title,
            note: L10n.t("من الأخبار", "From News"),
            link: AdminOccasionsLogic.needsToggle(total: all.count, limit: AdminOccasionsLogic.collapsedRows)
                ? AnyView(AdminOccasionsToggleLink(total: all.count, expanded: $showsAll)) : nil
        ) {
            if all.isEmpty {
                switch health.look {
                case .skeleton:
                    AdminPageStateCard(.loading(L10n.t("جارٍ تحميل الأخبار…", "Loading news…"), rows: 2))
                case .unknown:
                    AdminPageStateCard(.error(L10n.t("تعذّر تحميل الأخبار", "Couldn't load news"),
                                              message: L10n.t("الأفراح تأتي من الأخبار", "Joys come from News"),
                                              retry: retry))
                default:
                    AdminOccasionsQuietLine(icon: "heart",
                                            text: L10n.t("لا أفراح في الأخبار خلال 30 يوماً",
                                                         "No joyful news in the last 30 days"))
                }
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(visible.enumerated()), id: \.element.id) { index, post in
                        if index > 0 { AdminRowDivider(inset: AdminOccasionsRows.dividerInset) }
                        row(post)
                    }
                }
                .adminOccasionsCard()
            }
        }
    }

    /// «فرح» (`AdminOccasionTypeLook`) بشكل الأندرويد نفسه: مربّع أخضر بقلب وحرف ناشر الخبر على ركنه · اسم الناشر · التاريخ في
    /// الطرف «28 نوفمبر» (والسنة إن لم تكن هذه السنة) · «زواج · <أول سطر الخبر>» سطراً واحداً يُقصّ بـ«…» · «بطاقة» تحته.
    /// خبر بلا ناشر: أول سطر الخبر هو العنوان، وبلا حرف
    private func row(_ post: NewsPost) -> some View {
        let firstLine = (post.content.split(separator: "\n").first.map(String.init) ?? post.content)
            .trimmingCharacters(in: .whitespaces)
        let author = post.author_id.flatMap { memberVM.member(byId: $0) }
        let authorName = ((author?.shortFullName).flatMap { $0.isEmpty ? nil : $0 } ?? post.author_name)
            .trimmingCharacters(in: .whitespaces)
        let look = AdminOccasionTypeLook.make(.joy, joyWord: post.type)
        var model = AdminOccasionsRows.model(look, name: authorName.isEmpty ? firstLine : authorName,
                                             person: authorName.isEmpty ? nil : authorName, personURL: author?.avatarUrl,
                                             meta: AdminOccasionsText.shortDate(post.timestamp),
                                             detail: authorName.isEmpty ? "" : firstLine)
        model.askLines = 1
        return AdminInboxRow(model: model, position: .single,
                             footer: canCard ? AdminOccasionsRows.buttons {
                                 AdminPillButton(title: L10n.t("بطاقة", "Card"), style: .soft) { card(post) }
                                     .accessibilityLabel(L10n.t("تصميم بطاقة", "Design a card"))
                             } : nil,
                             inCard: true)
            .accessibilityElement(children: .contain)
    }

    private func card(_ post: NewsPost) {
        let template: String? = switch post.type {
        case "زواج": "wedding"
        case "مولود": "newborn"
        default: nil
        }
        // فرح بإعلان معروف (زواج ← عقد قران، مولود ← قدوم مولود) يفتح المصمّم عليه مباشرة؛ غيره يختار الإعلان أولاً
        AdminCreateWindow.open(.card, cardTemplate: template, chooser: false,
                               authVM: authVM, newsVM: newsVM, notificationVM: notificationVM, memberVM: memberVM)
    }
}

// MARK: - ٢ «عزاء وذكرى»

/// وفيات لم يُعلن عنها («إعلان» — المالك والمدير)، ثم ذكرى الراحلين خلال ٣٠ يوماً (ثلاث ثم «عرض الكل»)، ثم
/// «متوفون بلا تاريخ وفاة كامل N ‹» ← «تواريخ الوفاة» (`canEditMembers`)
struct AdminOccasionsGriefCard: View {
    let feed: AdminUpcomingFeed
    let membersHealth: AdminStoreHealth
    let announcedHealth: AdminStoreHealth
    let access: AdminOccasionsLogic.Access
    let retryMembers: () -> Void
    let retryAnnounced: () -> Void

    @State private var showsAll = false

    /// صفوف البطاقة بترتيبها
    private enum Row: Identifiable {
        case death(FamilyMember)
        case announceFailed
        case memorial(DeceasedMemorialBoard.Upcoming)
        case dates(Int)

        var id: String {
            switch self {
            case .death(let m):    return "death-\(m.id)"
            case .announceFailed:  return "announce-failed"
            case .memorial(let u): return "memorial-\(u.id)"
            case .dates:           return "dates"
            }
        }

        /// بداية الفاصل فوق الصفّ = بداية نصّه
        var dividerInset: CGFloat {
            switch self {
            case .death, .memorial, .dates: return AdminOccasionsRows.dividerInset
            case .announceFailed:           return AdminRowDivider.iconInset
            }
        }
    }

    private func rows() -> [Row] {
        var list: [Row] = []
        if access.deaths {
            if announcedHealth.look == .unknown { list.append(.announceFailed) }
            list += feed.deaths.map { Row.death($0) }
        }
        let count = AdminOccasionsLogic.visibleCount(total: feed.memorials.count, limit: AdminOccasionsLogic.collapsedRows,
                                                     expanded: showsAll)
        list += feed.memorials.prefix(count).map { Row.memorial($0) }
        if access.datesRow && feed.incomplete > 0 { list.append(.dates(feed.incomplete)) }
        return list
    }

    var body: some View {
        let total = feed.memorials.count
        AdminOccasionsSectionStack(
            title: AdminAreaGroup.grief.title,
            link: AdminOccasionsLogic.needsToggle(total: total, limit: AdminOccasionsLogic.collapsedRows)
                ? AnyView(AdminOccasionsToggleLink(total: total, expanded: $showsAll)) : nil
        ) {
            switch membersHealth.look {
            case .skeleton:
                AdminPageStateCard(.loading(L10n.t("جارٍ تحميل الذكرى…", "Loading memorials…"), rows: 3))
            case .unknown:
                AdminPageStateCard(.error(L10n.t("تعذّر تحميل الأعضاء", "Couldn't load members"),
                                          message: L10n.t("الذكرى والوفيات تُحسب منهم", "Memorials and deaths come from them"),
                                          retry: retryMembers))
            default:
                content
            }
        }
    }

    @ViewBuilder private var content: some View {
        let list = rows()
        if list.isEmpty {
            AdminOccasionsQuietLine(icon: "leaf", text: L10n.t("لا ذكرى خلال 30 يوماً", "No memorial in the next 30 days"))
        } else {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(list.enumerated()), id: \.element.id) { index, row in
                    if index > 0 { AdminRowDivider(inset: row.dividerInset) }
                    view(row)
                }
            }
            .adminOccasionsCard()
        }
    }

    private func view(_ row: Row) -> AnyView {
        switch row {
        case .death(let m):
            return AnyView(deathRow(m))
        case .announceFailed:
            return AnyView(AdminOccasionsRetryRow(text: L10n.t("تعذّر معرفة الوفيات غير المعلنة",
                                                               "Couldn't check unannounced deaths"),
                                                  retry: retryAnnounced))
        case .memorial(let u):
            return AnyView(memorialRow(u))
        case .dates(let n):
            return AnyView(AdminOccasionsDatesRow(count: n, opens: access.datesOpens))
        }
    }

    /// «وفاة» (`AdminOccasionTypeLook`): مربّع رصاصي بورقة وحرف المتوفى على ركنه · الاسم · يوم الوفاة («اليوم»، «أمس») ·
    /// «وفاة · لم تُعلن بعد» (والتاريخ غير الكامل «لا يوجد تاريخ كامل للوفاة») · «إعلان» تحته
    private func deathRow(_ m: FamilyMember) -> some View {
        let model = AdminOccasionsRows.model(.make(.death), name: m.shortFullName, person: m.fullName, personURL: m.avatarUrl,
                                             meta: AdminOccasionsText.deathDay(m) ?? "",
                                             detail: AdminOccasionsText.deathDay(m) == nil
                                                ? L10n.t("لم تُعلن بعد · \(DeathDatesCampaign.noFullDate)",
                                                         "Not announced yet · \(DeathDatesCampaign.noFullDate)")
                                                : L10n.t("لم تُعلن بعد", "Not announced yet"))
        return AdminInboxRow(model: model, position: .single,
                             footer: access.announceDeath ? AdminOccasionsRows.buttons {
                                 AdminPillButton(title: L10n.t("إعلان", "Announce"), style: .navy) { announce(m) }
                                     .accessibilityLabel(L10n.t("إعلان وفاة \(m.shortFullName)", "Announce \(m.shortFullName)'s death"))
                             } : nil,
                             inCard: true)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(L10n.t("وفاة لم تُعلن", "Death not announced"))
    }

    /// «ذكرى» (`AdminOccasionTypeLook`): مربّع عنّابي بتقويم وحرف الراحل على ركنه · الاسم · متى في الطرف («اليوم»،
    /// «بعد 3 أيام») · «ذكرى · سنة على الوفاة» (العيّنة والأندرويد — `AdminOccasionsLogic.memorialYearsText`)
    private func memorialRow(_ u: DeceasedMemorialBoard.Upcoming) -> some View {
        let when = DeceasedMemorial.whenLabel(u.anniversary.daysUntil, arabic: L10n.isArabic)
        let model = AdminOccasionsRows.model(.make(.memorial), name: u.member.shortFullName, person: u.member.fullName,
                                             personURL: u.member.avatarUrl, meta: when,
                                             detail: AdminOccasionsLogic.memorialYearsText(u.anniversary.years))
        return AdminInboxRow(model: model, position: .single, inCard: true)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: model.spoken))
    }

    /// مربّع «إعلان وفاة» مباشرة والمتوفى جاهز (كصفحة المتوفى) — نافذته المستقلّة
    private func announce(_ m: FamilyMember) {
        DeathAnnouncementPresenter.open(DeathAnnouncementTarget(id: m.id, name: m.fullName, isFemale: m.isFemale,
                                                                deathDate: m.deathDate))
    }
}

/// «متوفون بلا تاريخ وفاة كامل 134 ‹» — بيت الاستكمال «تواريخ الوفاة» (تحت «العائلة»)؛ بلا سهم لمن لا يعدّل الأعضاء
private struct AdminOccasionsDatesRow: View {
    let count: Int
    let opens: Bool

    var body: some View {
        if opens {
            NavigationLink {
                AdminLazyPage {
                    AnyView(DeathDatesCampaignPage().adminBackTitle(AdminArea.occasions.title).adminArea(.family))
                }
            } label: {
                face
            }
            .buttonStyle(AdminRowPressStyle())
            .accessibilityHint(L10n.t("يفتح تواريخ الوفاة", "Opens death dates"))
        } else {
            face
        }
    }

    /// صفّ باب بلون «وفاة» (`AdminOccasionDoor.incompleteDates`)
    private var face: some View {
        AdminInboxRow(model: AdminOccasionsRows.door(.incompleteDates,
                                                     title: L10n.t("متوفون بلا تاريخ وفاة كامل", "Deceased without a full death date")),
                      position: .single,
                      trailing: AnyView(AdminOccasionsDoorTrailing(value: AdminNumberText.grouped(count), opens: opens)),
                      inCard: true)
            .accessibilityElement(children: .combine)
    }
}

// MARK: - ٤ «الإعلانات» (المالك والمدير)

/// «مجدول» بصفوفه («تعديل» · «إلغاء الموعد») أو سطر هادئ، ثم بطاقة الأبواب: «المنشور N ‹» ووصول الإشعارات (للمالك)
struct AdminOccasionsAnnouncementsCard: View {
    /// «القادم» (المجدول) أو «المنشور» (المنشور ووصول الإشعارات) — قسمان منفصلان بترتيب المالك ٢٠٢٦-١١-٢٨
    enum Part { case upcoming, published }
    let part: Part
    let scheduledHealth: AdminStoreHealth
    /// «تعديل» · «إلغاء الموعد» (المالك والمدير × «يعدّل» القسم)
    let canEdit: Bool
    let showsReach: Bool
    let publishedReady: Bool
    let retryScheduled: () -> Void

    @ObservedObject private var devices = AdminDeviceReachStore.shared
    @EnvironmentObject private var authVM: AuthViewModel
    @EnvironmentObject private var memberVM: MemberViewModel
    @EnvironmentObject private var newsVM: NewsViewModel
    @EnvironmentObject private var notificationVM: NotificationViewModel
    @State private var cancelTarget: NotificationViewModel.ScheduledNotification? = nil
    @State private var cancellingId: UUID? = nil
    @State private var cancelFailed = false

    var body: some View {
        AdminOccasionsSectionStack(title: part == .upcoming ? AdminAreaGroup.upcoming.title : AdminAreaGroup.published.title) {
            if part == .upcoming {
                scheduledCard
            } else {
                doorsCard
            }
        }
        .dsAlert(L10n.t("إلغاء الموعد؟", "Cancel the schedule?"), isPresented: Binding(
            get: { cancelTarget != nil },
            set: { if !$0 { cancelTarget = nil } }
        ), icon: "clock.badge.xmark") {
            Button(L10n.t("إلغاء الموعد", "Cancel the schedule"), role: .destructive) {
                guard let n = cancelTarget else { return }
                cancelTarget = nil
                cancel(n)
            }
            Button(L10n.t("تراجع", "Keep it"), role: .cancel) { cancelTarget = nil }
        } message: {
            Text(L10n.t("«\(cancelTarget.map(Self.previewText) ?? "")» لن يُرسل.", "“\(cancelTarget.map(Self.previewText) ?? "")” won't be sent."))
        }
        .dsAlert(L10n.t("تعذّر الإلغاء", "Couldn't cancel"), isPresented: $cancelFailed) {
            Button(L10n.t("حسناً", "OK"), role: .cancel) {}
        } message: {
            Text(L10n.t("حاول مرة أخرى.", "Try again."))
        }
    }

    /// أول النص (للتأكيد)
    nonisolated static func previewText(_ n: NotificationViewModel.ScheduledNotification) -> String {
        let text = n.body.trimmingCharacters(in: .whitespacesAndNewlines)
        let line = text.isEmpty ? n.title : text
        return line.count > 40 ? String(line.prefix(40)) + "…" : line
    }

    // MARK: «مجدول»

    @ViewBuilder private var scheduledCard: some View {
        let list = notificationVM.scheduledNotifications
            .sorted { ($0.scheduledDate ?? .distantPast) < ($1.scheduledDate ?? .distantPast) }
        if list.isEmpty && scheduledHealth.look == .skeleton {
            AdminPageStateCard(.loading(L10n.t("جارٍ تحميل المجدول…", "Loading scheduled pushes…"), rows: 2))
        } else if list.isEmpty && scheduledHealth.look == .unknown {
            AdminPageStateCard(.error(L10n.t("تعذّر تحميل المجدول", "Couldn't load scheduled pushes"), retry: retryScheduled))
        } else {
            VStack(alignment: .leading, spacing: 0) {
                groupLine(count: list.count)
                if list.isEmpty {
                    Text(L10n.t("لا إشعارات مجدولة", "No scheduled pushes"))
                        .dsFont(.subtitle)
                        .foregroundColor(DS.Color.textTertiary)
                        .frame(maxWidth: .infinity, minHeight: DS.Hub.rowMinHeight, alignment: .leading)
                }
                ForEach(Array(list.enumerated()), id: \.element.id) { index, item in
                    // لا فاصل تحت «مجدول» (سطر عنوان)، وبين صفّين من بداية النص
                    if index > 0 { AdminRowDivider(inset: AdminOccasionsRows.dividerInset) }
                    AdminScheduledPushRow(item: item, date: item.scheduledDate,
                                          audience: AdminAnnounceKit.audienceLabel(ids: item.targetMemberIds,
                                                                                   members: memberVM.allMembers),
                                          canEdit: canEdit, isBusy: cancellingId == item.id,
                                          onEdit: { edit(item) }, onCancel: { cancelTarget = item })
                }
            }
            .adminOccasionsCard()
        }
    }

    /// «مجدول · 3» — عنوان مجموعة داخل البطاقة (spec A.5: سطر لا صندوق)
    private func groupLine(count: Int) -> some View {
        HStack(spacing: DS.Spacing.xs) {
            Text(L10n.t("مجدول", "Scheduled"))
                .dsFont(.sectionTitle)
                .foregroundColor(DS.Color.textSecondary)
            if count > 0 {
                // النقطة والعدد نصّان منفصلان — نصّ واحد «· 3» يقلب النقطة بعد العدد في العربية
                Text(verbatim: "·")
                    .dsFont(.sectionTitle)
                    .foregroundColor(DS.Color.textTertiary)
                Text(verbatim: "\(count)")
                    .dsFont(.sectionTitle)
                    .monospacedDigit()
                    .foregroundColor(DS.Color.textTertiary)
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: DS.Icon.tapTarget)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    // MARK: الأبواب

    private var doorsCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            publishedRow
            if showsReach {
                AdminRowDivider(inset: AdminOccasionsRows.dividerInset)
                reachRow
            }
        }
        .adminOccasionsCard()
    }

    /// «المنشور N ‹» ← القائمة كاملة
    private var publishedRow: some View {
        let count = AdminOccasionsPublishedCard.items(news: newsVM.allNews, notifications: notificationVM.notifications).count
        return NavigationLink {
            AdminLazyPage { AnyView(AdminOccasionsPublishedPage().adminBackTitle(AdminArea.occasions.title).adminArea(.occasions)) }
        } label: {
            // صفّ باب بلون «إعلان» (`AdminOccasionDoor.published`)
            AdminInboxRow(model: AdminOccasionsRows.door(.published, title: L10n.t("المنشور", "Published")),
                          position: .single,
                          trailing: AnyView(AdminOccasionsDoorTrailing(
                            value: publishedReady ? AdminNumberText.grouped(count) : AdminStoreHealthText.placeholder)),
                          inCard: true)
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(AdminRowPressStyle())
    }

    /// «تصل الإشعارات إلى 412 جهازاً» «93٪ ‹» — نفس مخزن «الأجهزة ووصول الإشعارات» (رقم واحد بتعريف واحد)
    @ViewBuilder private var reachRow: some View {
        let stats = devices.stats.flatMap { $0.total > 0 ? $0 : nil }
        if devices.rows == nil && devices.failed {
            AdminInboxRow(model: AdminOccasionsRows.door(.reach, title: L10n.t("وصول الإشعارات", "Notification reach")),
                          position: .single,
                          trailing: AnyView(AdminStatePill(health: .failed(lastGood: nil), title: "", tone: .off,
                                                           retry: { Task { await devices.refresh(force: true) } })),
                          inCard: true)
        } else {
            NavigationLink {
                AdminLazyPage { AnyView(AdminPushHealthView().adminBackTitle(AdminArea.occasions.title).adminArea(.app)) }
            } label: {
                // صفّ باب بلون «إعلان» (`AdminOccasionDoor.reach`)
                AdminInboxRow(model: AdminOccasionsRows.door(
                                .reach,
                                title: stats.map { L10n.t("تصل الإشعارات إلى \(AdminNumberText.grouped($0.reach)) جهازاً",
                                                          "Notifications reach \(AdminNumberText.grouped($0.reach)) devices") }
                                    ?? L10n.t("وصول الإشعارات", "Notification reach"),
                                detail: stats.map { L10n.t("من \(AdminNumberText.grouped($0.total)) جهازاً مسجّلاً",
                                                           "of \(AdminNumberText.grouped($0.total)) registered devices") } ?? ""),
                              position: .single,
                              trailing: AnyView(AdminOccasionsDoorTrailing(
                                value: stats.map { L10n.t("\($0.reachPercent)٪", "\($0.reachPercent)%") }
                                    ?? AdminStoreHealthText.placeholder)),
                              inCard: true)
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(AdminRowPressStyle())
            .accessibilityHint(L10n.t("الأجهزة ووصول الإشعارات", "Devices & notification reach"))
        }
    }

    // MARK: الأوامر

    /// «تعديل» = المنشئ نفسه بمسودّة الإشعار المجدول (النص، المستلمون، الموعد) — الحفظ يعدّل الصف نفسه
    private func edit(_ n: NotificationViewModel.ScheduledNotification) {
        AdminCreateWindow.open(.announcement, announce: AdminAnnounceDraft(editing: n, members: memberVM.allMembers),
                               authVM: authVM, newsVM: newsVM, notificationVM: notificationVM, memberVM: memberVM)
    }

    /// «إلغاء الموعد» بعد التأكيد — أثناء تجربة دور لا كتابة (`DebugAdminProbe.dryRun`) ويُصطنع النجاح محلياً
    private func cancel(_ n: NotificationViewModel.ScheduledNotification) {
        if DebugAdminProbe.dryRun("cancel scheduled notification \(n.id)") {
            withAnimation(DS.Anim.quick) { notificationVM.scheduledNotifications.removeAll { $0.id == n.id } }
            return
        }
        Task {
            cancellingId = n.id
            let ok = await notificationVM.cancelScheduledNotification(n.id)
            cancellingId = nil
            if !ok { cancelFailed = true }
        }
    }
}

/// «المنشور» كاملاً (من سطر «الإعلانات»)
struct AdminOccasionsPublishedPage: View {
    var body: some View {
        AdminPage(header: AdminPageHeader(title: L10n.t("المنشور", "Published"),
                                          subtitle: L10n.t("الإعلانات وإعلانات الوفاة والتحديث والإشعارات المرسلة",
                                                           "Announcements, obituaries, updates and pushes sent"),
                                          glyph: "bell.fill"),
                  content: AnyView(AdminOccasionsPublishedCard(showsTitle: false)))
    }
}

// MARK: - ما يُحسب من الأعضاء

/// الوفيات التي لم يُعلن عنها، والذكرى خلال ٣٠ يوماً، وعدد المتوفين بلا تاريخ كامل — يُحسب مرة لكل تغيّر في الأعضاء
/// أو المعلن عنهم (لا مع كل رسم)
struct AdminUpcomingFeed {
    /// الوفيات الحديثة التي لم يُعلن عنها (المالك والمدير — فارغة قبل معرفة المعلن عنهم)
    let deaths: [FamilyMember]
    /// ذكراهم خلال ٣٠ يوماً — الأقرب أولاً
    let memorials: [DeceasedMemorialBoard.Upcoming]
    /// ذكرى خلال ٧ أيام (رقم الرأس)
    let memorialWeek: Int
    /// متوفون بلا تاريخ وفاة كامل (`DeathDatesCampaign.stats` — لمن يعدّل الأعضاء، وإلا ٠)
    let incomplete: Int

    static let empty = AdminUpcomingFeed(deaths: [], memorials: [], memorialWeek: 0, incomplete: 0)

    private init(deaths: [FamilyMember], memorials: [DeceasedMemorialBoard.Upcoming], memorialWeek: Int, incomplete: Int) {
        self.deaths = deaths
        self.memorials = memorials
        self.memorialWeek = memorialWeek
        self.incomplete = incomplete
    }

    init(members: [FamilyMember], announced: Set<UUID>?, countsIncomplete: Bool) {
        let board = DeceasedMemorialBoard(members)
        memorials = board.upcoming
        memorialWeek = board.withinWeek
        incomplete = countsIncomplete ? DeathDatesCampaign.stats(members).incomplete : 0
        if let announced {
            deaths = members
                .filter { $0.isDeceased == true && $0.role != .pending && DeathRecency.isRecent($0.deathDate, within: DeathRecency.alertDays)
                    && !announced.contains($0.id) }
                .sorted { ($0.deathDate ?? "") > ($1.deathDate ?? "") }
        } else {
            deaths = []
        }
    }
}

/// إشعار مجدول بترتيب «الوارد» «أ» (٢٠٢٦-١٢-٠١): صفّ «إعلان» بلا حرف شخص (المجدول نصّ ولمن ووقت فقط) — مربّع ذهبي بمكبّر
/// الصوت · النص (وعنوانه إن لم يكن الافتراضي) · اليوم والوقت «الخميس 8:00 م» في الطرف · «إعلان · للكل» · «تعديل» و«إلغاء
/// الموعد» تحته لمن يعدّل. القارئ الصوتي جملة واحدة والحبّتان إجراءان مسمّيان
struct AdminScheduledPushRow: View {
    let item: NotificationViewModel.ScheduledNotification
    let date: Date?
    /// «الكل» · «الكويت (210)» · «32 عضو»
    let audience: String
    /// الحبّتان لمن يعدّل (المالك والمدير × «يعدّل» القسم)
    var canEdit: Bool = true
    let isBusy: Bool
    let onEdit: () -> Void
    let onCancel: () -> Void

    /// النص الذي كتبه المرسل — وعنوانه إن لم يكن الافتراضي
    private var text: String {
        let body = item.body.trimmingCharacters(in: .whitespacesAndNewlines)
        return body.isEmpty ? item.title : body
    }
    private var customTitle: String? {
        let t = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty || t == AdminAnnounceKit.defaultTitle || t == text ? nil : t
    }

    /// «الخميس 8:00 م» · «غداً 9:00 ص» — «—» قبل معرفة الموعد
    private var when: String {
        guard let date else { return AdminStoreHealthText.placeholder }
        return "\(AdminAnnounceKit.dayWord(date)) \(AdminOccasionsText.time(date))"
    }

    var body: some View {
        let name = customTitle.map { L10n.t("\($0): \(text)", "\($0): \(text)") } ?? text
        AdminInboxRow(model: AdminOccasionsRows.model(.make(.announcement), name: name, meta: when, detail: audience),
                      position: .single, footer: canEdit ? pills : nil, inCard: true)
            // عنصر واحد بجملته (لا ينفّذ شيئاً بالضغط المزدوج)، والحبّتان إجراءان مسمّيان لمن يعدّل
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken)
            .modifier(AdminScheduledActions(enabled: canEdit && !isBusy, onEdit: onEdit, onCancel: onCancel))
    }

    private var pills: AnyView {
        if isBusy {
            return AdminOccasionsRows.buttons {
                AdminStatePill(title: L10n.t("جارٍ الإلغاء", "Cancelling"), tone: .off, isBusy: true)
            }
        }
        return AdminOccasionsRows.buttons {
            AdminPillButton(title: L10n.t("تعديل", "Edit"), style: .soft, action: onEdit)
            AdminPillButton(title: L10n.t("إلغاء الموعد", "Cancel the schedule"), style: .reject, action: onCancel)
                .accessibilityHint(L10n.t("يسأل قبل الإلغاء", "Asks before cancelling"))
        }
    }

    private var spoken: String {
        let when = date.map { AdminAnnounceKit.when($0) } ?? ""
        return L10n.t("إشعار مجدول \(when): \(text). المستلمون: \(audience)", "Scheduled push \(when): \(text). To: \(audience)")
    }
}

/// إجراءات القارئ الصوتي على صفّ المجدول (نفس الحبّتين) — لمن يعدّل فقط
private struct AdminScheduledActions: ViewModifier {
    let enabled: Bool
    let onEdit: () -> Void
    let onCancel: () -> Void

    func body(content: Content) -> some View {
        if enabled {
            content
                .accessibilityAction(named: L10n.t("تعديل", "Edit"), onEdit)
                .accessibilityAction(named: L10n.t("إلغاء الموعد", "Cancel the schedule"), onCancel)
        } else {
            content
        }
    }
}

// MARK: - «المنشور»

/// ما نُشر للأعضاء: الإعلانات وإعلانات الوفاة (الأخبار)، إعلانات التحديث والإشعارات المرسلة (إشعاراتك) — الأحدث أولاً
struct AdminOccasionsPublishedCard: View {
    @EnvironmentObject private var newsVM: NewsViewModel
    @EnvironmentObject private var notificationVM: NotificationViewModel
    /// false = داخل صفحة «المنشور» (العنوان في رأسها)
    var showsTitle: Bool = true
    @State private var limit = Self.pageSize

    private static let pageSize = 20

    struct Item: Identifiable {
        let id: String
        let kind: AdminCreateKind?
        let kindTitle: String
        let icon: String
        let tint: Color
        let title: String
        let date: Date
    }

    /// كل المنشور — الأحدث أولاً (يقرؤه سطر «المنشور» في «الإعلانات» أيضاً)
    static func items(news: [NewsPost], notifications: [AppNotification]) -> [Item] {
        var list: [Item] = []
        for post in news where post.type == "إعلان" || post.type == "وفاة" {
            let death = post.type == "وفاة"
            let firstLine = post.content.split(separator: "\n").first.map(String.init) ?? post.content
            list.append(Item(id: "news-\(post.id)", kind: death ? .death : .announcement,
                             kindTitle: death ? L10n.t("إعلان وفاة", "Obituary") : L10n.t("إعلان في الأخبار", "Announcement in News"),
                             icon: death ? AdminCreateKind.death.icon : AdminCreateKind.announcement.icon,
                             tint: death ? DS.Color.slate : DS.Color.sea, title: firstLine, date: post.timestamp))
        }
        for n in notifications where n.kind == "app_update" || n.kind == "admin_broadcast" {
            let update = n.kind == "app_update"
            list.append(Item(id: "notif-\(n.id)", kind: update ? .appUpdate : .announcement,
                             kindTitle: update ? L10n.t("إعلان تحديث التطبيق", "App update notice") : L10n.t("إشعار للأعضاء", "Push to members"),
                             icon: update ? AdminCreateKind.appUpdate.icon : "bell.fill",
                             tint: update ? DS.Color.accent : DS.Color.info, title: n.title, date: n.createdDate))
        }
        return list.sorted { $0.date > $1.date }
    }

    var body: some View {
        let all = Self.items(news: newsVM.allNews, notifications: notificationVM.notifications)
        VStack(alignment: .leading, spacing: DS.Hub.sectionHeadingGap) {
            if showsTitle {
                AdminSectionLabel(title: L10n.t("المنشور", "Published"),
                                  trailing: all.isEmpty ? nil : AdminNumberText.grouped(all.count))
            }
            if all.isEmpty {
                AdminPageStateCard(.empty(L10n.t("لم يُنشر شيء بعد", "Nothing published yet"),
                                          message: L10n.t("يظهر هنا ما يُنشر من «＋ إنشاء»", "What you publish from Create appears here")))
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(all.prefix(limit).enumerated()), id: \.element.id) { index, item in
                        if index > 0 { AdminRowDivider(inset: AdminRowDivider.iconInset) }
                        AdminListRow(icon: item.icon, tint: item.tint, title: item.title,
                                     subtitle: "\(item.kindTitle) · \(AdminOccasionsText.shortDate(item.date))",
                                     showsChevron: false)
                    }
                    if all.count > limit {
                        AdminPillButton(title: L10n.t("عرض المزيد (\(all.count - limit))", "Show more (\(all.count - limit))"),
                                        icon: "chevron.down", style: .soft) {
                            withAnimation(DS.Anim.snappy) { limit += Self.pageSize }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, DS.Spacing.sm)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .adminCard()
            }
        }
    }
}
