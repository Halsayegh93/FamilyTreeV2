import SwiftUI

// MARK: - «الإعلانات عند الفتح» في «المناسبات والإعلانات» (إعادة التصميم ٢٠٢٦-١١-٢٦ — spec C.11 البند ٣، الوحدة U14)
//
// المالك والمدير. صفّ لكل إعلان لم ينتهِ: مصغّرة الصورة · لمن «الكل»/«32 عضو» · «حتى 5 ديسمبر · زر «حدّث الآن»»
// وحبّة «إيقاف» (تأكيد ← stopped_at = الآن)، ثم «انتهت» (آخر ١٠) سطر عنوان داخل البطاقة بلا أزرار.
// **لا إنشاء هنا** (spec E.16): الإعلان عند الفتح يُنشأ من «＋ إنشاء» ← «إرسال إشعار» ← «يظهر عند فتح التطبيق؟» وحده.
// «إيقاف» = المالك والمدير × «يعدّل» القسم (`canStop`)، وأثناء تجربة دور لا كتابة (`DebugAdminProbe.dryRun`).
// الحالات: هيكل أول التحميل، «تعذّر التحميل» + «أعد المحاولة»، وبعد فشل تحديث تبقى الصفوف و«آخر تحديث» تحتها.

struct AdminLaunchAnnouncementsCard: View {
    /// «إيقاف» (المالك والمدير × «يعدّل» القسم)
    var canStop: Bool = true
    /// سطر الفراغ يدلّ على «＋ إنشاء» لمن يملكه
    var canCreate: Bool = true
    /// كل تغيّر = إعادة جلب (سحب الصفحة للتحديث)
    var refreshToken: Int = 0

    @State private var rows: [LaunchAnnouncement]? = nil
    @State private var health: AdminStoreHealth = .idle
    @State private var stopTarget: LaunchAnnouncement? = nil
    @State private var stoppingId: UUID? = nil
    @State private var stopFailed = false
    /// أُوقفت أثناء تجربة دور (لا كتابة) — تُعرض منتهية
    @State private var dryStopped: Set<UUID> = []

    private static let endedLimit = 10

    var body: some View {
        AdminOccasionsSectionStack(title: L10n.t("الإعلانات عند الفتح", "Shown when the app opens")) {
            content
        }
        .task { await load() }
        .onChange(of: refreshToken) { _ in Task { await load() } }
        .onReceive(NotificationCenter.default.publisher(for: .launchAnnouncementsChanged)) { _ in
            Task { await load() }
        }
        .dsAlert(L10n.t("إيقاف الإعلان؟", "Stop the announcement?"), isPresented: Binding(
            get: { stopTarget != nil },
            set: { if !$0 { stopTarget = nil } }
        ), icon: "stop.circle") {
            Button(L10n.t("إيقاف", "Stop"), role: .destructive) {
                guard let item = stopTarget else { return }
                stopTarget = nil
                stop(item)
            }
            Button(L10n.t("تراجع", "Keep it"), role: .cancel) { stopTarget = nil }
        } message: {
            Text(L10n.t("لن يظهر للأعضاء عند فتح التطبيق بعد الآن.", "Members won't see it when they open the app anymore."))
        }
        .dsAlert(L10n.t("تعذّر الإيقاف", "Couldn't stop"), isPresented: $stopFailed) {
            Button(L10n.t("حسناً", "OK"), role: .cancel) {}
        } message: {
            Text(L10n.t("حاول مرة أخرى.", "Try again."))
        }
    }

    @ViewBuilder private var content: some View {
        let now = Date()
        let all = rows ?? []
        let live = all.filter { !isOver($0, now) }.sorted { ($0.starts ?? now) < ($1.starts ?? now) }
        let ended = Array(all.filter { isOver($0, now) }
            .sorted { Self.endDate($0) > Self.endDate($1) }
            .prefix(Self.endedLimit))
        if rows == nil {
            switch health.look {
            case .unknown:
                AdminPageStateCard(.error(L10n.t("تعذّر تحميل الإعلانات عند الفتح", "Couldn't load the announcements"),
                                          retry: { Task { await load() } }))
            default:
                AdminPageStateCard(.loading(L10n.t("جارٍ تحميل الإعلانات عند الفتح…", "Loading the announcements…"), rows: 1))
            }
        } else if all.isEmpty {
            AdminOccasionsQuietLine(icon: "rectangle.portrait.on.rectangle.portrait",
                                    text: canCreate
                                        ? L10n.t("لا إعلان عند الفتح. أنشئه من ＋ إنشاء.", "Nothing shows when the app opens. Create one from ＋ Create.")
                                        : L10n.t("لا إعلان عند الفتح.", "Nothing shows when the app opens."))
        } else {
            VStack(alignment: .leading, spacing: 0) {
                if live.isEmpty {
                    Text(L10n.t("لا إعلان يظهر الآن", "Nothing is showing now"))
                        .dsFont(.subtitle)
                        .foregroundColor(DS.Color.textTertiary)
                        .frame(maxWidth: .infinity, minHeight: DS.Hub.rowMinHeight, alignment: .leading)
                }
                ForEach(Array(live.enumerated()), id: \.element.id) { index, item in
                    if index > 0 { AdminRowDivider(inset: AdminOccasionsRows.dividerInset) }
                    row(item, now: now, live: true)
                }
                if !ended.isEmpty {
                    AdminRowDivider()
                    groupLine(L10n.t("انتهت", "Ended"))
                    ForEach(Array(ended.enumerated()), id: \.element.id) { index, item in
                        if index > 0 { AdminRowDivider(inset: AdminOccasionsRows.dividerInset) }
                        row(item, now: now, live: false)
                    }
                }
                if case .failed(let since?) = health {
                    AdminStaleStamp(since: since)
                        .padding(.vertical, DS.Spacing.sm)
                }
            }
            .adminOccasionsCard()
        }
    }

    private func isOver(_ item: LaunchAnnouncement, _ now: Date) -> Bool {
        dryStopped.contains(item.id) || item.isOver(at: now)
    }

    private func load() async {
        health = health.beginning()
        if let list = await LaunchAnnouncementsService.fetchAll() {
            rows = list
            health = health.ending(success: true)
        } else {
            health = health.ending(success: false)
        }
    }

    /// «إيقاف» بعد التأكيد — أثناء تجربة دور لا كتابة ويُصطنع النجاح محلياً
    private func stop(_ item: LaunchAnnouncement) {
        if DebugAdminProbe.dryRun("stop launch announcement \(item.id)") {
            withAnimation(DS.Anim.quick) { _ = dryStopped.insert(item.id) }
            return
        }
        Task {
            stoppingId = item.id
            let ok = await LaunchAnnouncementsService.stop(item.id)
            stoppingId = nil
            if !ok { stopFailed = true }
        }
    }

    private static func endDate(_ item: LaunchAnnouncement) -> Date {
        item.stopped ?? item.ends ?? .distantPast
    }

    /// «انتهت» — عنوان مجموعة داخل البطاقة (spec A.5: سطر لا صندوق)
    private func groupLine(_ title: String) -> some View {
        Text(title)
            .dsFont(.sectionTitle)
            .foregroundColor(DS.Color.textSecondary)
            .frame(maxWidth: .infinity, minHeight: DS.Icon.tapTarget, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: الصفّ

    private func row(_ item: LaunchAnnouncement, now: Date, live: Bool) -> some View {
        AdminLaunchAnnouncementRow(item: item, now: now, live: live, canStop: canStop,
                                   stopping: stoppingId == item.id, stoppedHere: dryStopped.contains(item.id),
                                   onStop: { stopTarget = item })
    }
}

/// صفّ إعلان «عند الفتح» بترتيب «الوارد» «أ» (٢٠٢٦-١٢-٠١): صورة الإعلان هي المربّع (مصغّرة ٤:٥ في خانة المربّع ٤٠) · لمن
/// «الكل»/«32 عضو» · «إعلان» ذهبية « · » «حتى 5 ديسمبر · زر «حدّث الآن»» · «إيقاف» تحته (تأكيد)
struct AdminLaunchAnnouncementRow: View {
    let item: LaunchAnnouncement
    let now: Date
    let live: Bool
    var canStop: Bool = true
    var stopping: Bool = false
    /// أُوقف أثناء تجربة دور (لا كتابة) — يُعرض منتهياً
    var stoppedHere: Bool = false
    let onStop: () -> Void

    var body: some View {
        AdminInboxRow(model: AdminOccasionsRows.model(.make(.announcement), name: audience, detail: details),
                      position: .single, footer: live && canStop ? stopButton : nil,
                      leading: AnyView(thumbnail), inCard: true)
            .accessibilityElement(children: .contain)
    }

    private var stopButton: AnyView {
        if stopping {
            return AdminOccasionsRows.buttons {
                AdminStatePill(title: L10n.t("جارٍ الإيقاف", "Stopping"), tone: .off, isBusy: true)
            }
        }
        return AdminOccasionsRows.buttons {
            AdminPillButton(title: L10n.t("إيقاف", "Stop"), style: .reject, action: onStop)
                .accessibilityHint(L10n.t("يسأل قبل الإيقاف — لن يظهر عند فتح التطبيق",
                                          "Asks first — it won't show when the app opens"))
        }
    }

    /// صورة الإعلان هي مربّع النوع نفسه: ٤٠×٤٠ بزاوية ١٢ (العيّنة occasions.png `.pic`)، الصورة تملؤه (موقّعة عبر
    /// `CachedAsyncImage`) على أرضية الإعلان الكحلية قبل وصولها
    private var thumbnail: some View {
        let side = DS.Hub.inboxTypeSquare
        let shape = RoundedRectangle(cornerRadius: DS.Hub.inboxTypeSquareRadius, style: .continuous)
        return ZStack {
            shape.fill(DS.LaunchCard.fill)
            CachedAsyncImage(url: item.imageURL) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                Image(systemName: "photo")
                    .dsGlyph(DS.Glyph.sm)
                    .foregroundColor(DS.Color.textOnPrimary)
            }
            .frame(width: side, height: side)
        }
        .frame(width: side, height: side)
        .clipShape(shape)
        .accessibilityHidden(true)
    }

    /// «الكل» · «32 عضو»
    private var audience: String {
        guard let ids = item.memberIds, !ids.isEmpty else { return L10n.t("الكل", "Everyone") }
        return AdminAnnounceKit.membersCount(ids.count)
    }

    /// «حتى 5 ديسمبر · زر «حدّث الآن»» / «يبدأ 3 ديسمبر · …» / «انتهى 10 نوفمبر» / «أُوقف 10 نوفمبر»
    private var details: String {
        var parts: [String] = []
        if live {
            // «حتى 5 ديسمبر» بالشهر مكتوباً بلا ساعة — كالعيّنة والأندرويد (المنتقد ٢٠٢٦-١٢-٠١ الجولة ٢)
            if let s = item.starts, s > now {
                parts.append(L10n.t("يبدأ \(AdminOccasionsText.shortDate(s))", "starts \(AdminOccasionsText.shortDate(s))"))
            }
            if let e = item.ends {
                parts.append(L10n.t("حتى \(AdminOccasionsText.shortDate(e))", "until \(AdminOccasionsText.shortDate(e))"))
            }
        } else if let stopped = item.stopped {
            parts.append(L10n.t("أُوقف \(AdminOccasionsText.shortDate(stopped))", "stopped \(AdminOccasionsText.shortDate(stopped))"))
        } else if stoppedHere {
            parts.append(L10n.t("أُوقف \(AdminOccasionsText.shortDate(now))", "stopped \(AdminOccasionsText.shortDate(now))"))
        } else if let e = item.ends {
            parts.append(L10n.t("انتهى \(AdminOccasionsText.shortDate(e))", "ended \(AdminOccasionsText.shortDate(e))"))
        }
        if let title = item.buttonText {
            parts.append(L10n.t("زر «\(title)»", "button “\(title)”"))
        } else {
            parts.append(L10n.t("بدون زر", "no button"))
        }
        return parts.joined(separator: " · ")
    }
}
