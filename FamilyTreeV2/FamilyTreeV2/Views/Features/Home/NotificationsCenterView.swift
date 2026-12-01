import SwiftUI
import Supabase

// MARK: - Notification Kind Style (data-driven icon/color/label mapping)

private struct NotificationKindStyle {
    let icon: String
    let gradient: LinearGradient
    let color: Color
    let labelAr: String
    let labelEn: String

    var label: String { L10n.t(labelAr, labelEn) }

    private static let styles: [String: NotificationKindStyle] = [
        // — كل الأيقونات تستخدم ألوان Vivid Spectrum (الأزرق/الأخضر/البنفسجي) —
        "approval":          .init(icon: "checkmark.circle.fill",                    gradient: DS.Color.gradientPrimary, color: DS.Color.success,     labelAr: "عضوية",           labelEn: "Membership"),
        "join_approved":     .init(icon: "checkmark.circle.fill",                    gradient: DS.Color.gradientPrimary, color: DS.Color.success,     labelAr: "عضوية",           labelEn: "Membership"),
        "join_request":      .init(icon: "link.circle.fill",                         gradient: DS.Color.gradientPrimary, color: DS.Color.warning,     labelAr: "طلب انضمام",      labelEn: "Join Request"),
        "news":              .init(icon: "newspaper.fill",                           gradient: DS.Color.gradientPrimary, color: DS.Color.accent,      labelAr: "أخبار",           labelEn: "News"),
        "news_add":          .init(icon: "newspaper.fill",                           gradient: DS.Color.gradientPrimary, color: DS.Color.accent,      labelAr: "أخبار",           labelEn: "News"),
        "admin":             .init(icon: "megaphone.fill",                           gradient: DS.Color.gradientAccent,  color: DS.Color.accent,      labelAr: "إعلان من الإدارة", labelEn: "Admin Announcement"),
        "admin_broadcast":   .init(icon: "megaphone.fill",                           gradient: DS.Color.gradientAccent,  color: DS.Color.accent,      labelAr: "إعلان من الإدارة", labelEn: "Admin Announcement"),
        "admin_request":     .init(icon: "shield.fill",                              gradient: DS.Color.gradientAccent,  color: DS.Color.warning,     labelAr: "إدارة",           labelEn: "Admin"),
        "deceased_report":   .init(icon: "heart.fill",                               gradient: DS.Color.gradientAccent,  color: DS.Color.accent,      labelAr: "وفاة",            labelEn: "Deceased"),
        "child_add":         .init(icon: "person.badge.plus",                        gradient: DS.Color.gradientPrimary, color: DS.Color.secondary,   labelAr: "إضافة ابن",       labelEn: "Child Add"),
        "admin_edit_child_add":   .init(icon: "person.badge.plus",                   gradient: DS.Color.gradientPrimary, color: DS.Color.secondary,   labelAr: "إضافة ابن",       labelEn: "Child Add"),
        "admin_edit_child_remove":.init(icon: "person.badge.minus",                  gradient: DS.Color.gradientPrimary, color: DS.Color.error,       labelAr: "حذف ابن",         labelEn: "Child Removed"),
        "member_delete":     .init(icon: "trash.fill",                               gradient: DS.Color.gradientAccent,  color: DS.Color.error,       labelAr: "حذف عضو",         labelEn: "Member Removed"),
        "women_add":         .init(icon: "figure.dress.line.vertical.figure",      gradient: DS.Color.gradientPrimary, color: DS.Color.female,      labelAr: "إضافة بشجرة النساء", labelEn: "Women Add"),
        "women_edit":        .init(icon: "square.and.pencil",                       gradient: DS.Color.gradientPrimary, color: DS.Color.female,      labelAr: "تعديل بشجرة النساء", labelEn: "Women Edit"),
        "women_delete":      .init(icon: "trash",                                   gradient: DS.Color.gradientPrimary, color: DS.Color.error,       labelAr: "حذف من شجرة النساء", labelEn: "Women Delete"),
        "member_add":        .init(icon: "person.fill.badge.plus",                   gradient: DS.Color.gradientPrimary, color: DS.Color.secondary,   labelAr: "إضافة عضو",       labelEn: "Member Added"),
        "member_change":     .init(icon: "person.text.rectangle",                    gradient: DS.Color.gradientAccent,  color: DS.Color.accent,      labelAr: "تغيير بيانات عضو", labelEn: "Member Change"),
        "my_profile_change": .init(icon: "person.crop.circle.badge.checkmark",       gradient: DS.Color.gradientAccent,  color: DS.Color.accent,      labelAr: "تعديل بياناتك",   labelEn: "Your Data Edited"),
        "photo_change_request": .init(icon: "camera.badge.ellipsis",                 gradient: DS.Color.gradientPrimary, color: DS.Color.sadu,        labelAr: "طلب تغيير الصورة", labelEn: "Photo Change Request"),
        "admin_edit":        .init(icon: "pencil.circle.fill",                       gradient: DS.Color.gradientAccent,  color: DS.Color.accent,      labelAr: "تعديل بيانات",    labelEn: "Edit"),
        "admin_edit_name":   .init(icon: "pencil",                                   gradient: DS.Color.gradientAccent,  color: DS.Color.accent,      labelAr: "تعديل اسم",       labelEn: "Name Edit"),
        "admin_edit_dates":  .init(icon: "calendar",                                 gradient: DS.Color.gradientAccent,  color: DS.Color.accent,      labelAr: "تعديل تواريخ",    labelEn: "Dates Edit"),
        "admin_edit_phone":  .init(icon: "phone.arrow.right",                        gradient: DS.Color.gradientAccent,  color: DS.Color.sea,      labelAr: "تعديل رقم",       labelEn: "Phone Edit"),
        "admin_edit_phone_remove": .init(icon: "phone.down.fill",                    gradient: DS.Color.gradientAccent,  color: DS.Color.error,       labelAr: "حذف رقم",         labelEn: "Phone Removed"),
        "admin_edit_role":   .init(icon: "shield.lefthalf.filled",                   gradient: DS.Color.gradientAccent,  color: DS.Color.accent,      labelAr: "تعديل صلاحية",    labelEn: "Role Edit"),
        "admin_edit_father": .init(icon: "person.2.fill",                            gradient: DS.Color.gradientAccent,  color: DS.Color.accent,      labelAr: "تعديل أب",        labelEn: "Father Edit"),
        "admin_edit_avatar": .init(icon: "camera.circle.fill",                       gradient: DS.Color.gradientPrimary, color: DS.Color.sadu,        labelAr: "تعديل صورة",      labelEn: "Photo Edit"),
        "admin_edit_avatar_remove": .init(icon: "camera.metering.unknown",           gradient: DS.Color.gradientPrimary, color: DS.Color.error,       labelAr: "حذف صورة",        labelEn: "Photo Removed"),
        "admin_child_add":   .init(icon: "person.badge.plus",                        gradient: DS.Color.gradientPrimary, color: DS.Color.secondary,   labelAr: "إضافة ابن",       labelEn: "Child Add"),
        "phone_change":      .init(icon: "phone.arrow.right",                        gradient: DS.Color.gradientPrimary, color: DS.Color.sea,         labelAr: "تغيير رقم",       labelEn: "Phone Change"),
        "news_report":       .init(icon: "exclamationmark.triangle.fill",            gradient: DS.Color.gradientPrimary, color: DS.Color.error,       labelAr: "بلاغ خبر",        labelEn: "News Report"),
        "news_deleted":      .init(icon: "trash.fill",                               gradient: DS.Color.gradientPrimary, color: DS.Color.error,       labelAr: "حذف منشور",       labelEn: "Post Deleted"),
        "contact_message":   .init(icon: "envelope.fill",                            gradient: DS.Color.gradientPrimary, color: DS.Color.sea,         labelAr: "تواصل",           labelEn: "Contact"),
        "contact_reply":     .init(icon: "envelope.open.fill",                       gradient: DS.Color.gradientPrimary, color: DS.Color.sea,         labelAr: "رد من الإدارة",   labelEn: "Admin Reply"),
        "link_request":      .init(icon: "link.circle.fill",                         gradient: DS.Color.gradientPrimary, color: DS.Color.warning,     labelAr: "طلب ربط",         labelEn: "Link Request"),
        "gallery_add":       .init(icon: "photo.fill",                               gradient: DS.Color.gradientPrimary, color: DS.Color.sadu,        labelAr: "معرض صور",        labelEn: "Gallery"),
        "news_comment":      .init(icon: "bubble.left.fill",                         gradient: DS.Color.gradientPrimary, color: DS.Color.sea,         labelAr: "تعليق",           labelEn: "Comment"),
        "news_like":         .init(icon: "heart.fill",                               gradient: DS.Color.gradientPrimary, color: DS.Color.sadu,        labelAr: "إعجاب",           labelEn: "Like"),
        "news_published":    .init(icon: "megaphone.fill",                           gradient: DS.Color.gradientPrimary, color: DS.Color.accent,      labelAr: "خبر جديد",        labelEn: "New Post"),
        "profile_update":    .init(icon: "person.crop.circle.badge.checkmark",       gradient: DS.Color.gradientPrimary, color: DS.Color.secondary,   labelAr: "تحديث بيانات",    labelEn: "Profile Update"),
        "account_activated": .init(icon: "checkmark.seal.fill",                      gradient: DS.Color.gradientPrimary, color: DS.Color.success,     labelAr: "تفعيل حساب",      labelEn: "Activated"),
        "role_change":       .init(icon: "shield.lefthalf.filled",                   gradient: DS.Color.gradientAccent,  color: DS.Color.accent,      labelAr: "تغيير الصلاحية",  labelEn: "Role Change"),
        "weekly_digest":     .init(icon: "list.clipboard.fill",                      gradient: DS.Color.gradientPrimary, color: DS.Color.primary,     labelAr: "ملخص أسبوعي",     labelEn: "Weekly Digest"),
        "tree_edit":         .init(icon: "pencil.circle.fill",                       gradient: DS.Color.gradientAccent,  color: DS.Color.accent,      labelAr: "تعديل شجرة",      labelEn: "Tree Edit"),
        "photo_suggestion":  .init(icon: "camera.badge.ellipsis",                    gradient: DS.Color.gradientPrimary, color: DS.Color.sadu,        labelAr: "اقتراح صورة",     labelEn: "Photo Suggestion"),
        "gallery_pending":   .init(icon: "photo.fill",                               gradient: DS.Color.gradientPrimary, color: DS.Color.warning,     labelAr: "صورة معرض",        labelEn: "Gallery Photo"),
        "gallery_approved":  .init(icon: "photo.fill",                               gradient: DS.Color.gradientPrimary, color: DS.Color.success,     labelAr: "صورة معتمدة",      labelEn: "Photo Approved"),
        "gallery_rejected":  .init(icon: "photo.fill",                               gradient: DS.Color.gradientPrimary, color: DS.Color.error,       labelAr: "صورة مرفوضة",      labelEn: "Photo Rejected"),
        "diwaniya_pending":  .init(icon: "tent.fill",                                gradient: DS.Color.gradientPrimary, color: DS.Color.warning,     labelAr: "ديوانية جديدة",   labelEn: "New Diwaniya"),
        "diwaniya_approved": .init(icon: "tent.fill",                                gradient: DS.Color.gradientPrimary, color: DS.Color.success,     labelAr: "ديوانية معتمدة",   labelEn: "Diwaniya Approved"),
        "diwaniya_rejected": .init(icon: "tent.fill",                                gradient: DS.Color.gradientPrimary, color: DS.Color.error,       labelAr: "ديوانية مرفوضة",   labelEn: "Diwaniya Rejected"),
        "project_pending":   .init(icon: "briefcase.fill",                           gradient: DS.Color.gradientAccent,  color: DS.Color.warning,     labelAr: "مشروع جديد",       labelEn: "New Project"),
        "project_approved":  .init(icon: "briefcase.fill",                           gradient: DS.Color.gradientPrimary, color: DS.Color.success,     labelAr: "مشروع معتمد",      labelEn: "Project Approved"),
        "project_rejected":  .init(icon: "briefcase.fill",                           gradient: DS.Color.gradientPrimary, color: DS.Color.error,       labelAr: "مشروع مرفوض",      labelEn: "Project Rejected"),
    ]

    private static let fallback = NotificationKindStyle(
        icon: "bell.fill", gradient: DS.Color.gradientPrimary, color: DS.Color.primary,
        labelAr: "إشعار", labelEn: "Notification"
    )

    static func style(for kind: String) -> NotificationKindStyle {
        styles[kind] ?? fallback
    }

    /// إعلان وفاة: بثّ «admin_broadcast» يحمل `details.type` — يُعرض بشكل الوفاة
    /// الهادئ بدل «إعلان من الإدارة»
    private static let deathAnnouncement = NotificationKindStyle(
        icon: "heart.fill", gradient: DS.Color.gradientAccent, color: DS.Color.newsDeath,
        labelAr: "وفاة", labelEn: "Obituary"
    )

    /// «أضف صورتك الشخصية» (طلب إضافة لا تغيير — F4، S-3)
    private static let photoAdd = NotificationKindStyle(
        icon: "person.crop.circle.badge.plus", gradient: DS.Color.gradientPrimary, color: DS.Color.sadu,
        labelAr: "طلب إضافة صورة", labelEn: "Photo Request"
    )

    static func style(for notification: AppNotification) -> NotificationKindStyle {
        if notification.isDeathAnnouncement { return deathAnnouncement }
        if notification.kind == NotificationKind.photoChangeRequest.rawValue, notification.details?.photoAdd == true {
            return photoAdd
        }
        return style(for: notification.kind)
    }

    /// لون رأس مربّع التفاصيل — درجات غامقة تبقى الكتابة البيضاء واضحة عليها في
    /// الوضعين (ألوان الأنواع نفسها تفتح في الداكن): الحذف/الرفض أحمر، الذهبي
    /// ذهبي غامق، الأخضر أخضر غامق، الوفاة رمادي، والباقي كحلي
    static func headerTint(for notification: AppNotification) -> Color {
        notification.isDeathAnnouncement ? DS.Color.textSecondary : headerTint(for: notification.kind)
    }

    static func headerTint(for kind: String) -> Color {
        if kind == "deceased_report" { return DS.Color.textSecondary }
        let c = style(for: kind).color
        if c == DS.Color.error { return DS.Color.error }
        if c == DS.Color.accent { return DS.Color.composerLibrary }
        if c == DS.Color.secondary || c == DS.Color.success { return DS.Color.composerProject }
        return DS.Color.actionNavy
    }
}

struct NotificationsCenterView: View {
    @EnvironmentObject var authVM: AuthViewModel
    @EnvironmentObject var notificationVM: NotificationViewModel
    @EnvironmentObject var memberVM: MemberViewModel
    @EnvironmentObject var adminRequestVM: AdminRequestViewModel
    @Environment(\.dismiss) var dismiss
    @Environment(\.verticalSizeClass) private var vSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// قسم التبويب الذي فُتحت منه الصفحة (nil خارج التبويبات ← الرئيسية)
    @Environment(\.dsSection) private var section
    /// الوضع الأفقي — نضغط المسافات العمودية حتى لا يُقتص المحتوى
    private var isLandscape: Bool { vSizeClass == .compact }
    /// تعليقات وإعجابات المحظورين لا تظهر في الإشعارات (Guideline 1.2)
    @ObservedObject private var blockedStore = BlockedMembersStore.shared

    @AppStorage("notif_comments") private var notifComments: Bool = true
    @AppStorage("notif_likes") private var notifLikes: Bool = true
    @AppStorage("notif_profile_updates") private var notifProfileUpdates: Bool = true

    @State private var appeared = false
    @State private var isSelecting = false
    @State private var selectedIds: Set<UUID> = []
    @State private var selectedNotification: AppNotification? = nil
    /// «طلب تغيير الصورة» المفتوح من تفاصيل إشعاره — مربّع العضو فوق المركز (`PhotoChangeRequestPresenter`)
    @State private var photoChangeRequestOpen: PhotoChangeRequest? = nil
    /// العضو المختار لفتح تفاصيله من داخل الإشعار (مثل الشجرة).
    @State private var selectedMember: FamilyMember? = nil
    /// طلب admin_requests المرتبط بالإشعار الحالي — يُحمَّل عند فتح الشيت (للمرحلة ٣)
    @State private var loadedAdminRequest: AdminRequest? = nil
    /// نتائج مطابقة اسم/أب لطلبات الانضمام
    @State private var joinMatchCandidates: [FamilyMember] = []
    /// هل كرت التطابقات موسّع — افتراضياً مغلق
    @State private var joinMatchesExpanded: Bool = false
    /// true بعد انتهاء loadJoinMatchCandidates — يميّز بين "جاري التحميل" و"لا توجد مطابقات"
    @State private var joinMatchesLoaded: Bool = false
    /// confirmation dialog لخيارات الموافقة على طلب الانضمام (ربط أو إنشاء جديد)
    @State private var joinApproveDialog: AppNotification? = nil
    /// «مسار الموافقات»: طلب العضو الذي يرد فيه على سؤال المختص من الإشعار نفسه
    @State private var approvalReplyRequest: AdminRequest? = nil
    /// تأكيد «وصل ردّك للإدارة» بعد الرد من الإشعار
    @State private var approvalReplySent = false
    /// alert تأكيد قبل ربط طلب انضمام بعضو موجود (من قائمة المطابقات المحتملة)
    @State private var linkConfirmTarget: LinkConfirmation? = nil

    /// بيانات ربط مؤقتة — تُحمل في alert التأكيد
    private struct LinkConfirmation: Identifiable {
        let id = UUID()
        let notificationId: UUID
        let requesterId: UUID
        let candidate: FamilyMember
    }
    @State private var selectedTab: NotifTab = .notifications

    enum NotifTab: Hashable {
        case notifications // إشعاراتي — ما يخصّني شخصياً
        case activity      // المستجدات — تحديثات التطبيق والإعلانات العامة
        case sent          // الطلبات المرسلة — طلبات العضو المعلّقة وسحبها (كانت «طلباتي» في الملف)
    }

    /// تغييرات بيانات الأعضاء من السيرفر (للإدارة — مكانها «إشعارات الإدارة» فقط) وتعديل الإدارة على بياناتي (للعضو)
    static let memberChangeKind = "member_change"
    static let myProfileChangeKind = "my_profile_change"

    // MARK: - Date Formatters

    private static let relativeDateFormatter: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .full
        return f
    }()

    private func relativeTime(_ date: Date) -> String {
        Self.relativeDateFormatter.locale = L10n.isArabic ? Locale(identifier: "ar") : Locale(identifier: "en_US")
        return Self.relativeDateFormatter.localizedString(for: date, relativeTo: Date())
    }

    private func fullDateTime(_ date: Date) -> String { DateHelper.displayDateTime(date) }

    // MARK: - الهيدر — نفس رأس صفحات الرئيسية الفرعية (المكتبة، المشاريع، الأخبار…)

    /// قسم الصفحة: التبويب الذي فُتحت منه (الرئيسية افتراضياً) — الرأس والتحديد بلونه
    private var pageSection: AppSection { section ?? .home }

    /// الرأس الموحّد `DSSubPageHeader` (مكان واحد لكل الصفحات الفرعية): رجوع ← مجسّم الجرس ← العنوان والوصف،
    /// وزخرفة «مجسّمات» تحته بلون القسم — كان نسخة يدوية من رأس صفحات الرئيسية
    private var notificationsHeader: some View {
        DSSubPageHeader(title: L10n.t("الإشعارات", "Notifications"),
                        subtitle: L10n.t("آخر ما وصل من العائلة", "The latest from your family"),
                        section: pageSection, icon: "bell.fill",
                        onBack: { dismiss() })
    }

    // MARK: - Body

    var body: some View {
        ZStack {
            DS.Color.background.ignoresSafeArea()

            VStack(spacing: 0) {
                notificationsHeader

                if isSelecting {
                    // وضع التحديد (Select2): لوحة كحلية بحلقة التقدّم والعدد واختيارات سريعة
                    selectionPanel
                } else {
                // صفحتان — إشعاراتي + المستجدات (تحديثات وإعلانات) للجميع
                do {
                    let visible = visibleNotifications
                    let notifUnread = visible.filter { (belongsToNotificationsTab($0) || belongsToActivityTab($0)) && !$0.read }.count
                    let activityUnread = visible.filter { belongsToActivityTab($0) && !$0.read }.count

                    // «الطلبات المرسلة» = «طلباتي» (`profile.my_requests`): مخفية لـ«لم يستكمل» و«مقيّد» — بلا مبدّل
                    if authVM.memberSees(.profileMyRequests) {
                        segmentedTabBar(notifCount: notifUnread, activityCount: activityUnread,
                                        sentCount: adminRequestVM.myPendingRequests.count)
                            .dsPageMargin()
                            .padding(.top, DS.Spacing.sm)
                            .padding(.bottom, DS.Spacing.xs)
                    }
                }

                // شريط الأدوات الموحد (لا تحديد ولا «قراءة الكل» في «الطلبات المرسلة»)
                if selectedTab != .sent { actionBar }
                }

                if selectedTab == .sent && authVM.memberSees(.profileMyRequests) {
                    MySentRequestsList(section: pageSection)
                } else if notificationVM.isLoading && filteredNotifications.isEmpty {
                    // هيكل صفوف الإشعارات بدل المجسّم (طلب المالك ٢٠٢٦-١١-١٧)
                    ScrollView {
                        DSCardSkeleton(style: .notice, count: 5,
                                       label: L10n.t("جارٍ تحميل الإشعارات…", "Loading notifications…"))
                            .dsPageMargin()
                            .padding(.vertical, DS.Spacing.sm)
                    }
                    .scrollDisabled(true)
                    .dsStaggerIn(0)
                } else if filteredNotifications.isEmpty {
                    emptyState
                        .frame(maxHeight: .infinity)
                } else {
                    notificationsList
                        .dsRecordsTapOrigin()   // مربّع الإشعار يكبر من مكان الضغط
                }
            }

            // «المرسى» الكحلي العائم أسفل الشاشة في وضع التحديد: مقروء · غير مقروء · حذف
            if isSelecting {
                VStack {
                    Spacer()
                    selectionDock
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task {
            await notificationVM.fetchNotifications()
            // Deep-link من push خارجي لطلب انضمام: افتح شيت التفاصيل مباشرة
            if let rid = notificationVM.pendingJoinDeepLinkRequestId {
                if let target = notificationVM.notifications.first(where: { $0.requestId == rid }) {
                    selectedNotification = target
                }
                notificationVM.pendingJoinDeepLinkRequestId = nil
            }
        }
        .onChange(of: notificationVM.pendingJoinDeepLinkRequestId) { newValue in
            // إذا وصل deep-link بينما الشاشة مفتوحة، استهلكه فوراً
            guard let rid = newValue else { return }
            if let target = notificationVM.notifications.first(where: { $0.requestId == rid }) {
                selectedNotification = target
            }
            notificationVM.pendingJoinDeepLinkRequestId = nil
        }
        .environment(\.layoutDirection, LanguageManager.shared.layoutDirection)
        // جلسات الاستخدام: «الإشعارات» ما دام المركز ظاهراً
        .appUsageScreen(.notifications)
        // تفاصيل كل إشعار ورقة من الأسفل (مطابقة للأندرويد، طلب المالك ٢٠٢٦-١١-٠١ — كانت مربّعاً بالمنتصف)،
        // تُغلق بالسحب أو بزرّ «إغلاق»
        // تفاصيل كل إشعار مربّع غني بمنتصف الشاشة (طلب المالك ٢٠٢٦-١١-٠١ — «الورقة ناشفة») — يُغلق بـ× أو بالضغط خارجه
        .dsCenterBox(item: $selectedNotification,
                     onBackgroundTap: { selectedNotification = nil }) { notification in
            notificationDetailSheet(notification)
        }
        .modifier(PhotoChangeRequestPresenter(request: $photoChangeRequestOpen))
        .dsAlert(
            {
                if case .failure = adminRequestVM.mergeResult {
                    return L10n.t("لم يتم الربط", "Link Failed")
                }
                return L10n.t("تم الربط بنجاح", "Linked Successfully")
            }(),
            isPresented: Binding(
                get: { adminRequestVM.mergeResult != nil },
                set: { if !$0 { adminRequestVM.mergeResult = nil } }
            ),
            presenting: adminRequestVM.mergeResult
        ) { _ in
            Button(L10n.t("حسناً", "OK")) {
                adminRequestVM.mergeResult = nil
            }
        } message: { result in
            switch result {
            case .success(let msg), .failure(let msg):
                Text(msg)
            }
        }
    }

    // MARK: - Action Bar — صف أزرار مرتّب: كلها بنفس الارتفاع والشكل وبعرض متساوٍ (طلب المالك)

    /// أزرار الشريط بمواصفة أزرار المربّعات الموحّدة (`DSBoxButtonStyle`): الإجراء بتعبئة القسم،
    /// الحذف أحمر، والثانوي رمادي هادئ — نفس الارتفاع والزوايا والخط في كل التطبيق
    private enum BarStyle {
        case secondary       // رمادي هادئ (تحديد، الكل، إلغاء)
        case filled          // تعبئة القسم (الإجراء)
        case danger          // أحمر (حذف)
    }

    private var actionBar: some View {
        let unreadCount = filteredNotifications.filter { !$0.read }.count
        let showSelect = !isSelecting && !filteredNotifications.isEmpty
        let showReadAll = !isSelecting && unreadCount > 0
        // «نشر تحديث» كان هنا — بيته الوحيد صار «المناسبات والإعلانات» ← «إنشاء» ← «إعلان تحديث التطبيق» (٢٠٢٦-١٠-٢٠)
        // وضع التحديد له لوحته (`selectionPanel`) بدل هذا الشريط
        let hasButtons = !isSelecting && (showSelect || showReadAll)

        return Group {
            if hasButtons {
                HStack(spacing: DS.Spacing.sm) {
                    do {
                        // ── الوضع العادي ──
                        if showSelect {
                            barButton(icon: "checklist.unchecked", label: L10n.t("تحديد", "Select"),
                                      style: .secondary) {
                                withAnimation(reduceMotion ? nil : DS.Anim.snappy) { isSelecting = true; selectedIds.removeAll() }
                                UISelectionFeedbackGenerator().selectionChanged()
                            }
                        }

                        // قراءة الكل — وعدد غير المقروء داخله بدل شارة منفصلة
                        if showReadAll {
                            barButton(icon: "envelope.open.fill",
                                      label: L10n.t("قراءة الكل (\(unreadCount))", "Read All (\(unreadCount))"),
                                      style: .filled) {
                                UINotificationFeedbackGenerator().notificationOccurred(.success)
                                Task { await notificationVM.markAllNotificationsAsRead() }
                            }
                        }
                    }
                }
                .dsPageMargin()
                .padding(.vertical, DS.Spacing.xs)
                .animation(reduceMotion ? nil : DS.Anim.snappy, value: isSelecting)
                .animation(reduceMotion ? nil : DS.Anim.snappy, value: selectedIds.count)
            }
        }
    }

    // MARK: - وضع التحديد (Select2، طلب المالك ٢٠٢٦-١١-٠١)

    /// اختيارات سريعة: الكل · غير المقروءة · اليوم · من الإدارة
    private enum QuickSelect: CaseIterable {
        case all, unread, today, admin

        var title: String {
            switch self {
            case .all:    return L10n.t("الكل", "All")
            case .unread: return L10n.t("غير المقروءة", "Unread")
            case .today:  return L10n.t("اليوم", "Today")
            case .admin:  return L10n.t("من الإدارة", "From admin")
            }
        }
    }

    private func quickIds(_ q: QuickSelect) -> Set<UUID> {
        let all = filteredNotifications
        switch q {
        case .all:    return Set(all.map(\.id))
        case .unread: return Set(all.filter { !$0.read }.map(\.id))
        case .today:  return Set(all.filter { Calendar.current.isDateInToday($0.createdDate) }.map(\.id))
        case .admin:
            return Set(all.filter { n in n.details?.sender.map(\.isAdmin) ?? adminOnlyKinds.contains(n.kind) }.map(\.id))
        }
    }

    private func exitSelection() {
        withAnimation(reduceMotion ? nil : DS.Anim.snappy) {
            isSelecting = false
            selectedIds.removeAll()
        }
    }

    /// لوحة التحديد: حلقة ذهبية (المحدّد من الكل) · «محدّد N من M» و«K غير مقروء ضمنها» · «إلغاء» — ثم الاختيارات السريعة
    private var selectionPanel: some View {
        let all = filteredNotifications
        let total = all.count
        let count = selectedIds.count
        let unreadIn = all.filter { selectedIds.contains($0.id) && !$0.read }.count
        return VStack(alignment: .leading, spacing: DS.Spacing.md) {
            HStack(spacing: DS.Spacing.md) {
                NotifSelectionRing(count: count, total: total)
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(verbatim: L10n.t("محدّد \(count) من \(total)", "\(count) of \(total) selected"))
                        .dsFont(.title)
                        .foregroundColor(DS.Color.textOnPrimary)
                        .monospacedDigit()
                    Text(verbatim: L10n.t("\(unreadIn) غير مقروء ضمنها", "\(unreadIn) unread among them"))
                        .dsFont(.caption)
                        .foregroundColor(DS.Color.headerSubtitleOnTile)
                }
                Spacer(minLength: DS.Spacing.xs)
                Button(action: exitSelection) {
                    HStack(spacing: DS.Spacing.xsm) {
                        Image(systemName: "xmark").dsGlyph(DS.Glyph.sm, weight: .bold)
                        Text(L10n.t("إلغاء", "Cancel"))
                    }
                    .dsFont(.button)
                    .foregroundColor(DS.Color.textOnPrimary)
                    .padding(.horizontal, DS.Spacing.md)
                    .frame(minHeight: DS.Icon.tapTarget)
                    .background(RoundedRectangle(cornerRadius: DSBox.buttonRadius, style: .continuous)
                        .fill(DS.Color.textOnPrimary.opacity(DS.Opacity.tintFill)))
                }
                .buttonStyle(.plain)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: DS.Spacing.sm) {
                    ForEach(QuickSelect.allCases, id: \.self) { q in quickChip(q) }
                }
            }
        }
        .padding(DS.Spacing.lg)
        .background(RoundedRectangle(cornerRadius: DS.Radius.xl, style: .continuous).fill(DS.Color.navyDeep))
        .dsPageMargin()
        .padding(.vertical, DS.Spacing.sm)
        .environment(\.layoutDirection, LanguageManager.shared.layoutDirection)
    }

    private func quickChip(_ q: QuickSelect) -> some View {
        let ids = quickIds(q)
        let on = !ids.isEmpty && selectedIds == ids
        return Button {
            withAnimation(reduceMotion ? nil : DS.Anim.snappy) { selectedIds = on ? [] : ids }
            UISelectionFeedbackGenerator().selectionChanged()
        } label: {
            Text(q.title)
                .dsFont(.chip)
                .foregroundColor(on ? DS.Color.navyDeep : DS.Color.textOnPrimary)
                .padding(.horizontal, DS.Spacing.md)
                .frame(minHeight: DS.Icon.row + DS.Spacing.xxs)
                .background(Capsule().fill(on ? DS.Color.accentLight : Color.clear))
                .overlay(Capsule().strokeBorder(on ? Color.clear : DS.Color.textOnPrimary.opacity(DS.Opacity.tintStroke),
                                                lineWidth: DS.Border.width))
        }
        .buttonStyle(.plain)
        .disabled(ids.isEmpty)
        .opacity(ids.isEmpty ? DS.Opacity.disabled : 1)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// المرسى العائم: مقروء (N) · غير مقروء (N) · حذف (N) — الحذف للجميع (كل عضو يحذف نسخته)
    private var selectionDock: some View {
        let count = selectedIds.count
        return HStack(spacing: DS.Spacing.sm) {
            dockButton(icon: "envelope.open.fill", label: L10n.t("مقروء (\(count))", "Read (\(count))"), danger: false) {
                let ids = selectedIds
                exitSelection()
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                Task { await notificationVM.markNotificationsAsRead(ids: ids) }
            }
            dockButton(icon: "envelope.badge.fill", label: L10n.t("غير مقروء (\(count))", "Unread (\(count))"), danger: false) {
                let ids = selectedIds
                exitSelection()
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                Task { await notificationVM.markNotificationsAsUnread(ids: ids) }
            }
            dockButton(icon: "trash.fill", label: L10n.t("حذف (\(count))", "Delete (\(count))"), danger: true) {
                let ids = selectedIds
                exitSelection()
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                Task { await notificationVM.deleteNotifications(ids: ids) }
            }
        }
        .padding(DS.Spacing.smd)
        .background(RoundedRectangle(cornerRadius: DS.Radius.xl, style: .continuous).fill(DS.Color.navyDeep))
        .dsGlowShadow()
        .dsPageMargin()
        .padding(.bottom, DS.Spacing.sm)
        .environment(\.layoutDirection, LanguageManager.shared.layoutDirection)
    }

    private func dockButton(icon: String, label: String, danger: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: DS.Spacing.xs) {
                Image(dsSymbol: icon).dsGlyph(DS.Glyph.xl).accessibilityHidden(true)
                Text(verbatim: label).dsFont(.badge).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundColor(DS.Color.textOnPrimary)
            .frame(maxWidth: .infinity, minHeight: DS.Icon.floatingButton)
            .background(RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous)
                .fill(danger ? DS.Color.errorFill : DS.Color.textOnPrimary.opacity(DS.Opacity.tintFill)))
        }
        .buttonStyle(.plain)
        .disabled(selectedIds.isEmpty)
        .opacity(selectedIds.isEmpty ? DS.Opacity.disabled : 1)
    }

    /// عنوان اليوم — في وضع التحديد بزرّ «تحديد اليوم/أمس/…» (أو «إلغاء تحديد …» إن كان كله محدّداً)
    private func dayHeader(_ day: DSDayGroup<AppNotification>) -> AnyView {
        guard isSelecting else { return AnyView(DSDayHeader(title: day.title, count: day.items.count)) }
        let ids = Set(day.items.map(\.id))
        let all = ids.isSubset(of: selectedIds)
        return AnyView(HStack(spacing: DS.Spacing.sm) {
            Text(day.title)
                .dsFont(.sectionTitle)
                .foregroundColor(DS.Color.textSecondary)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            Button {
                withAnimation(reduceMotion ? nil : DS.Anim.snappy) {
                    if all { selectedIds.subtract(ids) } else { selectedIds.formUnion(ids) }
                }
                UISelectionFeedbackGenerator().selectionChanged()
            } label: {
                Text(verbatim: all ? L10n.t("إلغاء تحديد \(day.title)", "Deselect \(day.title)")
                                   : L10n.t("تحديد \(day.title)", "Select \(day.title)"))
                    .dsFont(.chip)
                    .foregroundColor(DS.Color.primary)
                    .underline()
                    .frame(minHeight: DS.Icon.tapTarget)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, DS.Spacing.xs))
    }

    /// زر الشريط: زرّ المربّعات الموحّد (ارتفاع ٤٠، زوايا ١٢، خط ١٤ عريض) بعرض متساوٍ مع جيرانه، أيقونة + نص
    private func barButton(icon: String, label: String, style: BarStyle,
                           disabled: Bool = false, action: @escaping () -> Void) -> some View {
        let role: ButtonRole?
        switch style {
        case .secondary: role = .cancel
        case .filled:    role = nil
        case .danger:    role = .destructive
        }
        return Button(action: action) {
            HStack(spacing: DSBox.buttonSpacing) {
                Image(dsSymbol: icon)
                    .dsGlyph(DSButtonSize.regular.glyph)
                    .accessibilityHidden(true)
                Text(label)
            }
        }
        .buttonStyle(.ds(role))
        .disabled(disabled)
    }

    // MARK: - Filtered Notifications

    private var hiddenKinds: Set<String> {
        var kinds = Set<String>()
        if !notifComments { kinds.insert("news_comment") }
        if !notifLikes { kinds.insert("news_like") }
        if !notifProfileUpdates { kinds.insert("profile_update") }
        return kinds
    }

    // MARK: - التبويبان — المبدّل الكبير المرتّب (DSSegmentedSwitch)

    /// «إشعاراتي» · «المستجدات» للجميع («تغييرات الأعضاء» للإدارة في «إشعارات الإدارة» — طلب المالك ٢٠٢٦-١١-٠١)
    private func segmentedTabBar(notifCount: Int, activityCount: Int, sentCount: Int) -> some View {
        DSSegmentedSwitch(
            options: [
                DSSegmentOption(id: NotifTab.notifications,
                                title: L10n.t("الإشعارات", "Notifications"),
                                icon: "bell.badge.fill", count: notifCount),
                DSSegmentOption(id: NotifTab.sent,
                                title: L10n.t("الطلبات المرسلة", "Sent requests"),
                                icon: "paperplane.fill", count: sentCount)
            ],
            selection: $selectedTab
        )
    }

    /// إجراءات تمّت — تظهر في تاب "المستجدات" للأدمن فقط (موافقة/رفض/تعديل/تفعيل/نشر)
    private static let completedActionKinds: Set<String> = [
        // تعديلات أدمن مباشرة
        NotificationKind.adminEdit.rawValue,
        NotificationKind.adminEditName.rawValue,
        NotificationKind.adminEditDates.rawValue,
        NotificationKind.adminEditPhone.rawValue,
        NotificationKind.adminEditPhoneRemove.rawValue,
        NotificationKind.adminEditRole.rawValue,
        NotificationKind.adminEditFather.rawValue,
        NotificationKind.adminEditAvatar.rawValue,
        NotificationKind.adminEditAvatarRemove.rawValue,
        NotificationKind.adminEditChildAdd.rawValue,
        NotificationKind.adminEditChildRemove.rawValue,
        NotificationKind.memberDelete.rawValue,
        // عضوية (تم تفعيل)
        NotificationKind.joinApproved.rawValue,
        NotificationKind.accountActivated.rawValue,
        NotificationKind.roleChange.rawValue,
        // موافقات/رفض على إجراءات
        NotificationKind.diwaniyaApproved.rawValue,
        NotificationKind.diwaniyaRejected.rawValue,
        NotificationKind.projectApproved.rawValue,
        NotificationKind.projectRejected.rawValue,
        NotificationKind.galleryApproved.rawValue,
        NotificationKind.galleryRejected.rawValue,
        // نشر محتوى
        NotificationKind.newsPublished.rawValue,
        // حذف محتوى (إجراء منفّذ — مو طلب معلّق)
        "news_deleted",
    ]

    /// كل الإشعارات بعد تطبيق فلتر الإعدادات (الأنواع المخفية)
    private var visibleNotifications: [AppNotification] {
        let all = notificationVM.notifications.filter { !isFromBlockedMember($0) }
        guard !hiddenKinds.isEmpty else { return all }
        return all.filter { !hiddenKinds.contains($0.kind) }
    }

    /// تعليق أو إعجاب من عضو حظره المستخدم — لا يظهر (طلبات الإدارة لا تتأثر)
    private func isFromBlockedMember(_ n: AppNotification) -> Bool {
        blockedStore.hidesNotification(kind: n.kind, createdBy: n.createdBy, body: n.body)
    }

    /// تاب "إشعاراتي":
    /// - الطلبات اللي تنتظر موافقتي (للأدمن)
    /// - الإشعارات الموجّهة لي شخصياً (ليست إجراءً تمّ على آخرين)
    /// - الإشعارات اليتيمة (kind غير معروف وغير موجّهة لشخص محدد) — كانت
    ///   تختفي قبل، الآن تظهر هنا عشان المستخدم يقدر يقرأها/يحذفها
    private func belongsToNotificationsTab(_ n: AppNotification) -> Bool {
        guard let myId = authVM.currentUser?.id else { return false }

        // «المستجدات» لها تبويبها المستقل
        if belongsToActivityTab(n) { return false }

        // «تغييرات الأعضاء» مكانها «إشعارات الإدارة» وحدها — لا تظهر هنا أبداً
        if n.kind == Self.memberChangeKind { return false }

        // إشعارات الإدارة (الطلبات، نشاط الفريق، تنبيهات النظام) مكانها «إشعارات الإدارة» — جرس «اليوم»
        // (طلب المالك ٢٠٢٦-١٠-٢٠: صفحة واحدة)، فلا يظهر الإشعار نفسه في قائمتين. العضو العادي لا يتأثر.
        if authVM.canModerate, AdminNotices.category(of: n, me: myId) != nil { return false }

        let isPendingApproval = Self.pendingApprovalKinds.contains(n.kind)
        let isCompletedAction = Self.completedActionKinds.contains(n.kind)
        let titleIndicatesCompleted = n.title.hasPrefix("تم قبول")
            || n.title.hasPrefix("تم رفض")
            || n.title.contains("Approved")
            || n.title.contains("Rejected")

        // إشعاراتي = ما يخصّني أنا: وضع طلباتي، وأي تغيير على بياناتي.
        // طلبات الآخرين وحركات الإدارة شغل إداري — مكانها «إشعارات الإدارة»، لا هنا (طلب المالك).
        if isPendingApproval || isCompletedAction || titleIndicatesCompleted {
            if n.createdBy == myId { return false }   // أنا من نفّذها
            return n.subjectMemberId == myId          // تخصّني شخصياً فقط
        }

        // إشعار موجّه لي (نتيجة طلبي، رسالة إدارية، ترحيب…)
        if n.targetMemberId == myId { return true }

        // إشعار يتيم بلا هدف — يظهر للجميع
        return n.targetMemberId == nil
    }

    /// أنواع الطلبات الجديدة اللي تنتظر موافقة الأدمن — تظهر في "إشعاراتي" فقط
    private static let pendingApprovalKinds: Set<String> = [
        NotificationKind.adminRequest.rawValue,
        NotificationKind.linkRequest.rawValue,
        NotificationKind.newsReport.rawValue,
        NotificationKind.treeEdit.rawValue,
        NotificationKind.deceasedReport.rawValue,
        NotificationKind.childAdd.rawValue,
        NotificationKind.phoneChange.rawValue,
        NotificationKind.nameChange.rawValue,
        NotificationKind.photoSuggestion.rawValue,
        NotificationKind.galleryPending.rawValue,
        NotificationKind.diwaniyaPending.rawValue,
        NotificationKind.projectPending.rawValue,
        NotificationKind.newsAdd.rawValue,
        NotificationKind.contactMessage.rawValue,
    ]

    /// تاب «المستجدات»: إعلانات الإدارة وتحديثات التطبيق فقط.
    /// (تنبيهات مثل «فلان نشر منشوراً» هي حركة إدارية ومكانها «إشعارات الإدارة»
    /// في لوحة الإدارة — طلب المالك)
    /// «المستجدات» = ما يخصّ التطبيق نفسه: إصدار جديد، ميزة، صيانة، تنويه.
    /// أي رسالة موجّهة للأعضاء (بث إداري) مكانها «إشعاراتي» — فهي تخصّ العضو
    /// لا التطبيق (طلب المالك).
    private func belongsToActivityTab(_ n: AppNotification) -> Bool {
        n.kind == "app_update"
    }

    private var filteredNotifications: [AppNotification] {
        let visible = visibleNotifications
        switch selectedTab {
        // «المستجدات» حُذفت (طلب المالك ٢٠٢٦-١١-١٧ «شيل المستجدات») — ما كان فيها يظهر في «الإشعارات»
        case .notifications: return visible.filter { belongsToNotificationsTab($0) || belongsToActivityTab($0) }
        case .activity:      return visible.filter(belongsToActivityTab)
        case .sent:          return []
        }
    }

    // MARK: - Date Grouping

    /// بالأيام (طلب المالك ٢٠٢٦-١٠-٢٤ «حتى اشعارات العامة»): اليوم · أمس · التاريخ — كان «هذا الأسبوع / أقدم» (يتبدّل
    /// معناه مع بداية الأسبوع فيضيع الأمس تحت «أقدم»)
    private var groupedNotifications: [DSDayGroup<AppNotification>] {
        let sorted = filteredNotifications.sorted { $0.createdDate > $1.createdDate }
        return DSDayBuckets.group(sorted, date: \.createdDate)
    }

    // MARK: - Notifications List

    /// كل يوم: عنوانه بعدده ثم صفوفه بطاقة واحدة (كل صفّ جزءه منها — أزرار السحب والتحديد لكل صفّ). اليوم كله (العنوان
    /// وبطاقته) يصعد ويظهر معاً، والأيام تباعاً (نمط الأخبار والديوانيات؛ «تقليل الحركة»: تلاشٍ فقط) — وما يُبنى بالتمرير
    /// يظهر مباشرة. العنوان صفّ عادي لا رأس قسم (لا يلتصق فوق البطاقات أثناء التمرير)
    private var notificationsList: some View {
        let groups = groupedNotifications
        return List {
            ForEach(Array(groups.enumerated()), id: \.element.id) { dayIndex, day in
                dayHeader(day)
                    .dsCardCascade(dayIndex, appeared: appeared)
                    .listRowInsets(EdgeInsets(top: DS.Spacing.md, leading: DS.Spacing.lg,
                                              bottom: DSNoticeMetrics.headerGap, trailing: DS.Spacing.lg))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                ForEach(Array(day.items.enumerated()), id: \.element.id) { index, item in
                    let iconInfo = NotificationKindStyle.style(for: item)
                    let isUnread = !item.read

                    notificationRow(item: item, iconInfo: iconInfo, isUnread: isUnread,
                                    position: DSGroupPosition(index: index, count: day.items.count))
                        .dsCardCascade(dayIndex, appeared: appeared)
                        .listRowInsets(EdgeInsets(top: 0, leading: DS.Spacing.lg, bottom: 0, trailing: DS.Spacing.lg))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        // الحذف بضغطة على الزرّ فقط — السحب الكامل كان يحذف بلا تراجع (تدقيق ٢٠٢٦-١١-١٠ #14)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            // كل عضو يحذف نسخته الخاصة من الإشعار
                            Button(role: .destructive) {
                                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                Task { await notificationVM.deleteNotification(id: item.id) }
                            } label: {
                                Label(L10n.t("حذف", "Delete"), systemImage: "trash")
                            }
                        }
                        .swipeActions(edge: .leading, allowsFullSwipe: true) {
                            if isUnread {
                                Button {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    Task { await notificationVM.markNotificationAsRead(id: item.id) }
                                } label: {
                                    Label(L10n.t("مقروء", "Read"), systemImage: "envelope.open")
                                }
                                .tint(DS.Color.primaryFill)
                            }
                        }
                }
            }
            // آخر بطاقة لا تلتصق بأسفل الشاشة
            Color.clear
                // في وضع التحديد: مساحة تحت آخر بطاقة حتى لا يغطيها المرسى العائم
                .frame(height: isSelecting ? DS.Icon.floatingButton * 2 : DS.Spacing.lg)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .accessibilityHidden(true)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .environment(\.defaultMinListRowHeight, 0)
        .refreshable {
            await notificationVM.fetchNotifications(force: true)
        }
        // مرة واحدة حين تظهر القائمة (بعد التحميل إن لم تكن محمّلة) — نفس الأخبار والديوانيات؛
        // بعد أول تخطيط (خلايا `List` تُبنى فيه) حتى تبدأ أول الصفوف مخفية ثم تصعد
        .onAppear { DispatchQueue.main.async { appeared = true } }
    }

    // MARK: - Notification Row (صف موحّد: أيقونة النوع + العنوان والوقت + النص + شارات)

    private func notificationRow(item: AppNotification, iconInfo: NotificationKindStyle, isUnread: Bool,
                                 position: DSGroupPosition) -> some View {
        let isSelected = selectedIds.contains(item.id)
        return Button {
            if isSelecting {
                withAnimation(reduceMotion ? nil : DS.Anim.snappy) {
                    if selectedIds.contains(item.id) {
                        selectedIds.remove(item.id)
                    } else {
                        _ = selectedIds.insert(item.id)
                    }
                }
                UISelectionFeedbackGenerator().selectionChanged()
            } else {
                // كل صفّ يفتح مربّع تفاصيله (طلب المالك ٢٠٢٦-١١-١٠) — موافقة ولي الأمر أيضاً، وزرّ «فتح الملف
                // الشخصي» داخل المربّع (القرار نفسه في «حسابي»)
                selectedNotification = item
                if isUnread {
                    Task { await notificationVM.markNotificationAsRead(id: item.id) }
                }
            }
        } label: {
            // الصفّ (إعادة التصميم ٢٠٢٦-١٠-٣١): مربّع المرسل · «المرسل · الوقت» ونقطة «جديد» · العنوان · سطر النص
            // أو شرائح الحقول المتغيّرة (وللإدارة على `member_change` مربّع «قبل ← بعد»). اسم النوع للقارئ الصوتي
            notificationRowContent(item: item, iconInfo: iconInfo, isUnread: isUnread, isSelected: isSelected)
            // جزء الصفّ من بطاقة يومه؛ المحدّد بتعبئة خفيفة بلون القسم
            .dsGroupedRow(position, radius: DS.Card.radius,
                          dividerInset: DSNoticeMetrics.dividerInset(icon: DS.Icon.avatar),
                          highlight: isSelected ? DS.Color.cardBackgroundSoft : nil)
            // المحدّد: خلفية كريمية وحلقة ذهبية ٢ نقطة (Select2)
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: DS.Card.radius, style: .continuous)
                        .strokeBorder(DS.Color.accentLight, lineWidth: DS.Spacing.xxs)
                        .allowsHitTesting(false)
                }
            }
            .contentShape(Rectangle())
        }
        // ضغطة الصفّ تعبئة خفيفة (الصفّ جزء من بطاقة — لا تصغير)
        .buttonStyle(DSNoticePressStyle())
        .accessibilityValue(iconInfo.label)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityHint(isUnread ? L10n.t("غير مقروء", "Unread") : "")
        .contextMenu {
            if isUnread {
                Button {
                    Task { await notificationVM.markNotificationAsRead(id: item.id) }
                } label: {
                    Label(L10n.t("تعليم كمقروء", "Mark as Read"), systemImage: "envelope.open")
                }
            }
            Button(role: .destructive) {
                Task { await notificationVM.deleteNotification(id: item.id) }
            } label: {
                Label(L10n.t("حذف", "Delete"), systemImage: "trash")
            }
        }
    }

    /// محتوى الصفّ — نوع مستقل خلف `AnyView` (حارس المكدس)
    private func notificationRowContent(item: AppNotification, iconInfo: NotificationKindStyle,
                                        isUnread: Bool, isSelected: Bool) -> AnyView {
        let changes = rowChanges(item)
        let body = richBodyView(
            item.displayBody,
            font: DS.Font.role(.subtitle),
            color: isUnread ? DS.Color.textSecondary : DS.Color.textTertiary,
            lineLimit: 1
        )
        return AnyView(NotificationRowContent(
            title: item.displayTitle,
            sender: senderInfo(item, iconInfo: iconInfo),
            time: relativeTime(item.createdDate),
            unread: isUnread,
            changes: changes,
            showsInlineChanges: authVM.canModerate && item.kind == Self.memberChangeKind,
            isSelecting: isSelecting,
            isSelected: isSelected,
            tint: pageSection.ink,
            bodyText: AnyView(body)
        ))
    }

    /// التغييرات التي تُعرض في الصفّ وتفتح ورقتها: للإدارة كل ما يحمل `details.changes` (كما كان قسم «ما الذي تغيّر»
    /// للإدارة)، وللعضو `my_profile_change` فقط
    private func rowChanges(_ item: AppNotification) -> [AppNotification.NotificationDetails.ChangeEntry] {
        guard let changes = item.details?.changes, !changes.isEmpty else { return [] }
        if authVM.canModerate || item.kind == Self.myProfileChangeKind { return changes }
        return []
    }

    /// المرسل من `details.sender` — المصدر الواحد `NotificationSenderInfo.resolve` (المركز و«إشعارات الإدارة»)
    private func senderInfo(_ item: AppNotification, iconInfo: NotificationKindStyle) -> NotificationSenderInfo {
        NotificationSenderInfo.resolve(item, isStaff: authVM.canModerate, kindIcon: iconInfo.icon,
                                       legacyName: senderLine(item)?.text ?? iconInfo.label,
                                       member: { memberVM.member(byId: $0) })
    }

    /// «من فلان» (أو «الإدارة» لتعديلات المدير — الاسم الفعلي في مربّع التفاصيل فقط) — للمالك والمدير، كما كان
    private func senderLine(_ item: AppNotification) -> (text: String, icon: String, tint: Color)? {
        guard authVM.isAdmin, let creatorId = item.createdBy else { return nil }
        let isAdminNotif = Self.completedActionKinds.contains(item.kind)
        let creator = memberVM.member(byId: creatorId)
        let creatorName = isAdminNotif
            ? L10n.t("الإدارة", "Admin")
            : (creator?.shortFullName ?? L10n.t("الإدارة", "Admin"))
        let roleColor: Color = isAdminNotif ? DS.Color.primary : (creator?.roleColor ?? DS.Color.accent)
        return (isAdminNotif ? creatorName : L10n.t("من \(creatorName)", "from \(creatorName)"),
                isAdminNotif ? "shield.fill" : "person.fill", roleColor)
    }

    // MARK: - Empty State

    private var emptyState: some View {
        // الصفحة الفاضية الموحّدة: مجسّم الجرس (أو «المستجدات») + عنوان + سطر
        let isActivity = authVM.isAdmin && selectedTab == .activity
        return DSEmptyView(
            isActivity ? L10n.t("لا يوجد نشاط", "No Activity") : L10n.t("لا توجد إشعارات", "No Notifications"),
            message: isActivity
                ? L10n.t("نشاط النظام يظهر هنا", "System activity appears here")
                : L10n.t("الإشعارات الموجهة لك تظهر هنا", "Notifications for you appear here"),
            section: pageSection,
            icon: isActivity ? "sparkles" : "bell.fill"
        )
        .dsStaggerIn(0)   // تصعد وتظهر (تلاشٍ فقط مع «تقليل الحركة»)
    }

    // MARK: - Detail Box (مربّع تفاصيل الإشعار بمنتصف الشاشة — طلب المالك)

    /// تفاصيل إشعار واحد بنفس مربّعات التطبيق: رأس بلون نوع الإشعار، أقسام،
    /// وشريط سفلي — «تعليم كمقروء» كحلي يمين (لغير المقروء) و«إغلاق» يسار.
    /// للقراءة فقط كما كان: الموافقة والرفض والمراجعة من أقسام الإدارة المختصّة،
    /// والحذف من قائمة الإشعار في القائمة (طلب المالك).
    private func notificationDetailSheet(_ notification: AppNotification) -> some View {
        let iconInfo = NotificationKindStyle.style(for: notification)
        let isStaff = authVM.canModerate
        // «العضو المعني» للإدارة فقط — العضو لا يرى اسم أحد من الإدارة ولا صورته
        let subject: FamilyMember? = isStaff
            ? NotificationDetailParts.subjectMember(notification, member: { memberVM.member(byId: $0) }) : nil
        let subjectName: String? = isStaff ? (notification.details?.subject?.name ?? subject?.shortFullName) : nil

        return NotificationDetailBox(
            notification: notification,
            isStaff: isStaff,
            sender: senderInfo(notification, iconInfo: iconInfo),
            kindLabel: iconInfo.label,
            kindIcon: iconInfo.icon,
            // التاريخ بالصيغة الموحّدة مع الوقت (`DateHelper.displayDateTime`)
            time: fullDateTime(notification.createdDate),
            quote: detailQuote(notification),
            changes: rowChanges(notification),
            subjectMember: subject,
            subjectName: subjectName,
            extra: AnyView(detailBoxSections(notification, iconInfo: iconInfo, hasSubject: subject != nil)),
            onClose: { selectedNotification = nil },
            onOpenProfile: {
                selectedNotification = nil
                // بعد إغلاق المربّع — «حسابي» يغلق مركز الإشعارات ويفتح تبويبه
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    NotificationCenter.default.post(name: .openProfileTab, object: nil)
                }
            },
            onOpenRequest: { rid in
                selectedNotification = nil
                NotificationCenter.default.post(name: .openAdminRequests, object: nil)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                    NotificationCenter.default.post(name: .openAdminReviewForKind, object: nil,
                                                    userInfo: ["kind": notification.kind, "request_id": rid.uuidString])
                }
            },
            onOpenNews: { nid in
                selectedNotification = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    NotificationCenter.default.post(name: .openNewsPost, object: nil, userInfo: ["id": nid])
                }
            }
        )
        .environmentObject(authVM)
        .environmentObject(memberVM)
        .environmentObject(adminRequestVM)
        .task(id: notification.id) {
            joinMatchesExpanded = false
            joinMatchesLoaded = false
            await loadJoinMatchCandidates(for: notification)
            joinMatchesLoaded = true
            // «مسار الموافقات»: طلبات العضو لزرّ «الرد على الإدارة» (إشعار المسار فقط) — لا يعتمد على المفتاح
            // المحلي؛ الطلب المذكور غير موجود في «طلباتي» بعد → جلب فوري بلا مهلة
            if notification.details?.type == "approval_workflow" {
                let known = myWorkflowRequest(notification) != nil
                await adminRequestVM.fetchMyPendingRequests(force: !known)
            }
        }
        .dsCenterBox(item: $approvalReplyRequest) { request in
            if let flow = adminRequestVM.memberApprovalSnapshot(for: request) {
                ApprovalReplyBox(adminRequestVM: adminRequestVM, snapshot: flow,
                                 requestTitle: notification.title,
                                 onClose: { approvalReplyRequest = nil },
                                 onSent: {
                                     approvalReplyRequest = nil
                                     approvalReplySent = true
                                 })
            } else {
                Color.clear.onAppear { approvalReplyRequest = nil }
            }
        }
        .dsAlert(L10n.t("تم إرسال ردّك", "Reply sent"), isPresented: $approvalReplySent, moment: .sentForApproval) {
            Button(L10n.t("حسناً", "OK")) {}
        } message: {
            Text(L10n.t("وصل الرد إلى الإدارة، ويُستكمل الطلب بعد المراجعة.",
                        "Your reply reached the administration, and your request continues its review."))
        }
        // مربّع التطبيق الموحّد (`dsAlert`) بدل قائمة النظام (طلب المالك ٢٠٢٦-١١-١١ «رتّب الأماكن القديمة»)
        .dsAlert(
            L10n.t("اختر طريقة الموافقة", "Choose approval method"),
            isPresented: Binding(
                get: { joinApproveDialog != nil },
                set: { if !$0 { joinApproveDialog = nil } }
            ),
            presenting: joinApproveDialog
        ) { activeNotification in
            ForEach(joinMatchCandidates.prefix(8)) { candidate in
                Button(L10n.t("ربط مع: ", "Link with: ") + chainFourNames(candidate)) {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    let nid = activeNotification.id
                    guard let rid = activeNotification.requestId else {
                        joinApproveDialog = nil
                        return
                    }
                    // ⚠️ لا تربط مباشرة — أظهر alert تأكيد (الإجراء غير قابل للتراجع)
                    joinApproveDialog = nil
                    linkConfirmTarget = LinkConfirmation(
                        notificationId: nid,
                        requesterId: rid,
                        candidate: candidate
                    )
                }
            }
            Button(L10n.t("الموافقة كعضو جديد", "Approve as new member")) {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                let nid = activeNotification.id
                let n = activeNotification
                joinApproveDialog = nil
                selectedNotification = nil
                Task {
                    _ = await notificationVM.approveRequestFromNotification(n)
                    await notificationVM.markNotificationAsRead(id: nid)
                }
            }
            Button(L10n.t("إلغاء", "Cancel"), role: .cancel) {
                joinApproveDialog = nil
            }
        } message: { _ in
            Text(L10n.t(
                "وُجدت \(joinMatchCandidates.count) تطابقات بنفس الاسم في الشجرة. اربطه بأحدهم أو أنشئه كعضو جديد.",
                "\(joinMatchCandidates.count) matches found in the tree. Link to one of them or approve as a new member."
            ))
        }
        .dsAlert(
            L10n.t("تأكيد الربط", "Confirm Link"),
            isPresented: Binding(
                get: { linkConfirmTarget != nil },
                set: { if !$0 { linkConfirmTarget = nil } }
            ),
            presenting: linkConfirmTarget
        ) { target in
            Button(L10n.t("تأكيد الربط", "Link"), role: .destructive) {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                let nid = target.notificationId
                let requesterId = target.requesterId
                let candidateId = target.candidate.id
                linkConfirmTarget = nil
                selectedNotification = nil
                // نظّف نتيجة الدمج السابقة قبل الاستدعاء عشان التنبيه يطلق بس على النتيجة الجديدة
                adminRequestVM.mergeResult = nil
                Task {
                    await adminRequestVM.mergeMemberIntoTreeMember(
                        newMemberId: requesterId,
                        existingTreeMemberId: candidateId
                    )
                    await notificationVM.markNotificationAsRead(id: nid)
                }
            }
            Button(L10n.t("إلغاء", "Cancel"), role: .cancel) {
                linkConfirmTarget = nil
            }
        } message: { target in
            Text(L10n.t(
                "هل تريد ربط طلب الانضمام بـ \(chainFourNames(target.candidate))؟\n\nسيتم دمج البيانات في حساب موجود ولا يمكن التراجع.",
                "Link this join request to \(chainFourNames(target.candidate))?\n\nData will be merged into an existing account and cannot be undone."
            ))
        }
        .environment(\.layoutDirection, LanguageManager.shared.layoutDirection)
    }

    /// أقسام النوع داخل المربّع الغني (بعد الاقتباس والطلب والتغييرات والعضو المعني): العضو الأكثر صلة (للإدارة حين
    /// لا عضو معنيّ) ← تطابقات الانضمام و«ربط» ← مسار الموافقات ← رسائل الدخول
    @ViewBuilder
    private func detailBoxSections(_ notification: AppNotification, iconInfo: NotificationKindStyle,
                                   hasSubject: Bool) -> some View {
        // العضو العادي لا يرى من الإدارة اسماً ولا صورة — المرسل «الإدارة» فقط (طلب المالك ٢٠٢٦-١٠-٣١)
        let relatedMember = authVM.canModerate && !hasSubject ? relatedMemberForNotification(notification) : nil
        let isJoinRequest = notification.kind == RequestType.joinRequest.rawValue
            || notification.kind == NotificationKind.linkRequest.rawValue
        // قسم التطابقات المحتملة — قبل نص الإشعار للأهمية
        // ملاحظة: الإشعارات اللي من trigger تحفظ pending ID في created_by،
        // والإشعارات من admin_requests تحفظه في request_id — نستخدم fallback
        let showMatchesSection = isJoinRequest && authVM.canModerate
        let matchesRequesterId: UUID? = showMatchesSection
            ? (notification.requestId ?? notification.createdBy) : nil
        // الأقسام تدخل تباعاً (0، 1، 2…) حسب الظاهر منها
        let memberIndex = 0
        let matchesIndex = memberIndex + (relatedMember == nil ? 0 : 1)
        let kindIndex = matchesIndex + (matchesRequesterId == nil ? 0 : 1)

        if let member = relatedMember {
            DSComposerSection(title: L10n.t("العضو", "Member"),
                              icon: "person.fill",
                              tint: DS.Color.primary,
                              index: memberIndex) {
                detailMemberCard(member: member)
            }
        }

        // دخول النساء (٢٠٢٦-١٠-٢٤): طلب الأنثى لا يُربط بشجرة الرجال — «ربط بشجرة النساء» من «الوارد»
        if let requesterId = matchesRequesterId, memberVM.member(byId: requesterId)?.isFemale == true {
            DSComposerSection(title: L10n.t("شجرة النساء", "Women's tree"),
                              icon: "figure.stand.dress",
                              tint: DS.Color.female,
                              index: matchesIndex) {
                DSNoteCard(L10n.t("طلب أنثى — يُربط بعقدتها في شجرة النساء من «الوارد» ← «ربط بشجرة النساء».",
                                  "A woman's request — link her to her node in the women's tree from the inbox ← «Link to women's tree»."),
                           icon: "link.badge.plus", tint: DS.Color.female)
            }
        } else if let requesterId = matchesRequesterId {
            joinMatchesCard(
                candidates: joinMatchCandidates,
                requesterId: requesterId,
                iconInfo: iconInfo,
                isLoading: !joinMatchesLoaded,
                index: matchesIndex
            )
        }

        // «مسار الموافقات»: فتح الطلب من إشعاره — صاحب الطلب يرى طلبه إن كان يحمل مرحلة من السيرفر،
        // والطاقم «فتح في طلبات المراجعة» والمسار شغّال (داخل approvalLinkSection)
        if notification.details?.type == "approval_workflow" {
            approvalLinkSection(notification, index: kindIndex)
        }

        // موافقة ولي الأمر: القرار في «حسابي» — زرّ يفتحه من المربّع (كان الصفّ يقفز إليه مباشرة بلا تفاصيل)
        if notification.kind == NotificationKind.guardianConsent.rawValue {
            DSButton(L10n.t("فتح الملف الشخصي", "Open my profile"), icon: "person.crop.circle.fill") {
                selectedNotification = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    NotificationCenter.default.post(name: .openProfileTab, object: nil)
                }
            }
            .dsStaggerIn(kindIndex)
        }

        // «طلب تغيير الصورة الشخصية» ← مربّع تغيير الصورة نفسه (ما دام الطلب مفتوحاً) بعد إغلاق التفاصيل
        if notification.kind == NotificationKind.photoChangeRequest.rawValue {
            PhotoChangeRequestNoticeButton { pending in
                selectedNotification = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + DSMotion.boxHandoff) {
                    photoChangeRequestOpen = pending
                }
            }
            .dsStaggerIn(kindIndex)
        }

        // «رصيد رسائل الدخول منخفض» ← صفحة رسائل الدخول في «الدخول والأمان» (إعادة تصميم اللوحة ٢٠٢٦-١٠-٢٠)
        if notification.kind == "sms_balance_low" && authVM.canOpenSystemNotice(kind: notification.kind) {
            DSButton(L10n.t("فتح رسائل الدخول", "Open sign-in messages"), icon: "ellipsis.message.fill") {
                selectedNotification = nil
                NotificationCenter.default.post(name: .openAdminRequests, object: nil)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                    NotificationCenter.default.post(name: .openAdminReviewForKind, object: nil,
                                                    userInfo: ["kind": "sms_balance_low"])
                }
            }
            .dsStaggerIn(kindIndex)
        }
    }

    // MARK: - «مسار الموافقات» (طلب المالك ٢٠٢٦-١٠-١٥)

    /// طلب العضو نفسه المذكور في إشعار المسار (من «طلباتي»)
    private func myWorkflowRequest(_ notification: AppNotification) -> AdminRequest? {
        guard let rid = notification.details?.workflowRequestId.flatMap(UUID.init(uuidString:)) else { return nil }
        return adminRequestVM.myPendingRequests.first { $0.id == rid }
    }

    /// صاحب الطلب والإدارة تطلب منه → «الرد على الإدارة» (بلا أدوار)؛ الطاقم → «فتح في طلبات المراجعة»
    @ViewBuilder
    private func approvalLinkSection(_ notification: AppNotification, index: Int) -> some View {
        let mine = myWorkflowRequest(notification)
        let flow = mine.flatMap(adminRequestVM.memberApprovalSnapshot(for:))
        if let mine, let flow, flow.stage == .info {
            DSComposerSection(title: L10n.t("طلبك", "Your request"), icon: "questionmark.bubble.fill",
                              tint: DS.Color.composerDiwaniya, index: index) {
                ApprovalTracker(stage: flow.stage, audience: .member)
                ApprovalStageChips(snapshot: flow, audience: .member)
                DSButton(L10n.t("الرد على الإدارة", "Reply to the administration"), icon: "arrowshape.turn.up.left.fill") {
                    approvalReplyRequest = mine
                }
            }
        } else if let flow {
            DSComposerSection(title: L10n.t("طلبك", "Your request"), icon: "point.topleft.down.to.point.bottomright.curvepath.fill",
                              tint: DS.Color.actionNavy, index: index) {
                ApprovalTracker(stage: flow.stage, audience: .member)
                ApprovalStageChips(snapshot: flow, audience: .member)
            }
        } else if authVM.canModerate && adminRequestVM.approvalsWorkflowOn {
            DSButton(L10n.t("فتح في الوارد", "Open in the inbox"),
                     icon: "point.topleft.down.to.point.bottomright.curvepath.fill") {
                selectedNotification = nil
                NotificationCenter.default.post(name: .openAdminRequests, object: nil)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                    NotificationCenter.default.post(name: .openAdminReviewForKind, object: nil,
                                                    userInfo: ["kind": NotificationKind.adminRequest.rawValue])
                }
            }
            .dsStaggerIn(index)
        }
    }

    /// اسم رباعي — wrapper للـcomputed property على FamilyMember
    /// (يبقى local helper عشان call sites الموجودة ما تحتاج تغيير)
    private func fourPartName(_ member: FamilyMember) -> String {
        member.fourPartName
    }

    /// أربع كلمات من السلسلة (الأول + الثاني + الثالث + الرابع)
    /// يُستخدم في عرض التطابقات وحوار الربط ليُعطي سلسلة نسب فعلية بدون اسم العائلة.
    private func chainFourNames(_ member: FamilyMember) -> String {
        member.chainFourNames
    }

    /// يحدّد العضو الأكثر صلة بالإشعار (الأهم بصرياً) — لعرض بطاقة العضو في تفاصيل الإشعار
    /// - للطلبات: مقدّم الطلب (createdBy) لو معروف وموجود
    /// - للإشعارات الشخصية: المرسل (createdBy) لو معروف وليس مدير
    private func relatedMemberForNotification(_ n: AppNotification) -> FamilyMember? {
        // إشعار تحديث صورة عضو في «المستجدات» — نعرض العضو صاحب الصورة (الاسم + الصورة
        // المحدّثة): العضو الهدف لو موجود (تعديل المدير)، وإلا المُنفّذ (العضو حدّث صورته بنفسه).
        if n.kind == NotificationKind.adminEditAvatar.rawValue {
            if let tid = n.targetMemberId, let m = memberVM.member(byId: tid) { return m }
            if let cid = n.createdBy, let m = memberVM.member(byId: cid) { return m }
            return nil
        }
        // استبعاد إشعارات الإدارة المُعمَّمة — اسم الشخص لا يهم
        if adminOnlyKinds.contains(n.kind) { return nil }
        guard let creatorId = n.createdBy,
              creatorId != authVM.currentUser?.id else { return nil }
        return memberVM.member(byId: creatorId)
    }

    /// قائمة kinds التي تُعرض كـ "الإدارة" بدل اسم الشخص — متطابقة مع منطق row/hero
    private var adminOnlyKinds: Set<String> {
        Self.completedActionKinds.union([
            NotificationKind.adminEdit.rawValue,
            NotificationKind.adminEditName.rawValue,
            NotificationKind.adminEditDates.rawValue,
            NotificationKind.adminEditPhone.rawValue,
            NotificationKind.adminEditRole.rawValue,
            NotificationKind.adminEditFather.rawValue,
            NotificationKind.adminEditAvatar.rawValue,
            NotificationKind.adminEditChildAdd.rawValue,
            NotificationKind.adminEditChildRemove.rawValue,
            // الإعلانات العامة — اسم المرسِل ليس "موضوع" الإشعار
            "admin",
            "admin_broadcast",
        ])
    }

    // MARK: - Detail: Member Row (صورة + اسم + دور) — يفتح تفاصيل العضو
    private func detailMemberCard(member: FamilyMember) -> some View {
        Button {
            selectedMember = member
        } label: {
            detailMemberCardBody(member: member)
        }
        .buttonStyle(DSScaleButtonStyle())
        .fullScreenCover(item: $selectedMember.memberDetailsGate(selfId: authVM.currentUser?.id)) { m in
            MemberDetailsView(member: m, centered: true)
                .background(ClearPresentationBackground())
        }
        .transaction { t in
            // يظهر المربّع في مكانه بلا انزلاق — والإغلاق بلا انزلاق يتم داخل المربّع
            if selectedMember != nil { t.disablesAnimations = true }
        }
    }

    private func detailMemberCardBody(member: FamilyMember) -> some View {
        HStack(spacing: DS.Spacing.sm) {
            // صورة العضو (الصورة الموحّدة `DSMemberAvatar`) بحلقة بلون دوره
            DSMemberAvatar(name: member.firstName, avatarUrl: member.avatarUrl,
                           size: DS.Icon.avatar, roleColor: member.roleColor)
                .overlay(Circle().stroke(member.roleColor.opacity(DS.Opacity.tintStroke), lineWidth: DS.Border.widthBold)
                    .padding(-DS.Spacing.xxs))
                .accessibilityHidden(true)   // الصورة زخرفة — الاسم يُقرأ بعدها

            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text(fourPartName(member))
                    .dsFieldFont(.headlineCompact)
                    .foregroundColor(DS.Color.fieldLabel)
                    .lineLimit(1)
                    .truncationMode(.tail)

                // رقاقة الدور
                DSStatusChip(text: member.roleName, tint: member.roleColor, size: .mini)
            }

            Spacer(minLength: 0)

            // سهم — إشارة أن الصف يفتح تفاصيل العضو
            Image(systemName: L10n.isArabic ? "chevron.left" : "chevron.right")
                .dsGlyph(DS.Glyph.sm)
                .foregroundColor(DS.Color.textTertiary)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .dsRowBox()
        .contentShape(Rectangle())
    }

    // MARK: - Detail: الاقتباس (نص الإشعار كاملاً)

    /// نص الإشعار كاملاً بالأسماء الملوّنة — اسم المدير المنفّذ يُحذف من بدايته (ظاهر في الرأس «بواسطة»)
    private func detailQuote(_ notification: AppNotification) -> AnyView? {
        let isAdminSender = adminOnlyKinds.contains(notification.kind)
        let actualCreator: FamilyMember? = {
            guard !isAdminSender, authVM.isAdmin,
                  let creatorId = notification.createdBy else { return nil }
            return memberVM.member(byId: creatorId)
        }()
        let bodyText = bodyWithoutCreatorPrefix(notification.displayBody, creator: actualCreator)
        guard !bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        // الإعلانات الإدارية بخط أكبر — الرسالة نفسها هي محتوى الإشعار
        let isBroadcast = (notification.kind == "admin" || notification.kind == "admin_broadcast")
        return AnyView(richBodyView(bodyText, font: DS.Font.role(isBroadcast ? .headline : .body),
                                    color: DS.Color.textPrimary))
    }

    // MARK: - Detail: Matches Section (قسم التطابقات المحتملة)

    /// العنوان يطوي/يفتح القائمة (مطويّة افتراضياً) — لا طيّ أثناء البحث أو بلا
    /// نتائج، فتظهر حالة البحث أو «لا توجد مطابقات» مباشرة
    private func joinMatchesCard(
        candidates: [FamilyMember],
        requesterId: UUID,
        iconInfo: NotificationKindStyle,
        isLoading: Bool,
        index: Int
    ) -> some View {
        let collapsible = !isLoading && !candidates.isEmpty
        let expanded = Binding<Bool>(
            get: { joinMatchesExpanded },
            set: { newValue in
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                joinMatchesExpanded = newValue
            }
        )
        return DSComposerSection(
            title: L10n.t("تطابقات محتملة", "Possible Matches"),
            icon: "person.2.fill",
            tint: iconInfo.color,
            trailing: isLoading ? nil : "\(candidates.count)",
            index: index,
            isOpen: collapsible ? expanded : nil
        ) {
            joinMatchesSection(
                candidates: candidates,
                requesterId: requesterId,
                iconInfo: iconInfo,
                isLoading: isLoading
            )
        }
    }

    // MARK: - Phase 3: Join Request Match Card

    /// يحمّل قائمة الأعضاء المرشّحين كتطابقات لطلب الانضمام/الربط
    /// يظهر الكرت لو فيه عضو بنفس الاسم الأول في الشجرة
    private func loadJoinMatchCandidates(for notification: AppNotification) async {
        joinMatchCandidates = []

        let isJoinKind = notification.kind == RequestType.joinRequest.rawValue
            || notification.kind == NotificationKind.linkRequest.rawValue
            || notification.kind == RequestType.linkRequest.rawValue
        guard isJoinKind else {
            Log.info("[JoinMatch] skip — kind=\(notification.kind) ليس join/link")
            return
        }

        // 1) جرب المسار السريع: requester عبر requestId/createdBy
        var requester: FamilyMember? = nil
        if let rid = notification.requestId ?? notification.createdBy {
            requester = memberVM.member(byId: rid)
            if requester == nil {
                Log.info("[JoinMatch] requester \(rid.uuidString.prefix(8)) غير موجود في allMembers — سنحاول fetch")
                await memberVM.fetchAllMembers(force: true)
                requester = memberVM.member(byId: rid)
            }
        }

        // الأنثى: لا مطابقات (ولا «ربط») من شجرة الرجال
        if requester?.isFemale == true {
            Log.info("[JoinMatch] skip — طلب أنثى يُربط بشجرة النساء")
            return
        }

        // 2) استخرج الاسم الكامل للمتقدم من requester أو من body كـ fallback
        let fullName: String = {
            if let r = requester, !r.fullName.trimmingCharacters(in: .whitespaces).isEmpty {
                return r.fullName.trimmingCharacters(in: .whitespaces)
            }
            // Body example: "عبدالله محمد مصطفى يطلب الانضمام للشجرة"
            // نأخذ كل النص قبل "يطلب"
            let body = notification.body
            if let range = body.range(of: "يطلب") {
                return String(body[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
            }
            return body.components(separatedBy: .whitespacesAndNewlines).first ?? ""
        }()

        guard !fullName.isEmpty else {
            Log.info("[JoinMatch] fullName فارغ — إلغاء")
            return
        }

        let requesterId2 = requester?.id

        // 3) المسار الأول: RPC السيرفر search_members_by_name (v2: exact word + 75% + top-4 parts)
        let serverMatchIds: [UUID] = await fetchServerMatches(fullName: fullName, excluding: requesterId2)

        // عضو "مرتبط بحساب" = عنده رقم هاتف غير فاضي (مؤشّر إنه سجّل ودخل التطبيق).
        // نستثنيه من المرشّحين لأنه أصلاً ربط حسابه — ما يصير ربط آخر معه.
        func isAlreadyLinked(_ m: FamilyMember) -> Bool {
            !(m.phoneNumber ?? "").trimmingCharacters(in: .whitespaces).isEmpty
        }

        // 4) حول IDs إلى FamilyMember — مع استثناء المتوفّين والمُلحقين بحسابات
        var matches: [FamilyMember] = []
        for id in serverMatchIds {
            if let m = memberVM.member(byId: id),
               m.id != requesterId2,
               m.isDeceased != true,
               !isAlreadyLinked(m) {
                matches.append(m)
            }
        }

        // 5) Fallback محلي: لو السيرفر ما رجع شيء (مثلاً اسم من جزء واحد)،
        //    نستخدم المطابقة المحلية على أول كلمة، مع نفس الاستثناءات
        if matches.isEmpty {
            let firstName = fullName
                .components(separatedBy: .whitespacesAndNewlines)
                .first?
                .trimmingCharacters(in: CharacterSet.punctuationCharacters) ?? ""

            if !firstName.isEmpty {
                let localMatches = memberVM.allMembers.filter { candidate in
                    guard candidate.id != requesterId2 else { return false }
                    guard candidate.isDeceased != true else { return false }
                    guard !isAlreadyLinked(candidate) else { return false }
                    let candidateFirst = candidate.firstName
                        .components(separatedBy: .whitespacesAndNewlines)
                        .first?
                        .trimmingCharacters(in: CharacterSet.punctuationCharacters) ?? ""
                    return candidateFirst == firstName
                }
                matches = localMatches
                Log.info("[JoinMatch] السيرفر فاضي — fallback محلي على firstName='\(firstName)' أعطى \(matches.count)")
            }
        }

        // 6) استخراج سلسلة اسم المُسجِّل (عبدالله، محمد، مصطفى، الصايغ)
        //    من بروفايله لو موجود، أو من body كـ fallback
        let requesterChain: [String] = {
            if let r = requester {
                return r.fullName
                    .components(separatedBy: .whitespacesAndNewlines)
                    .filter { !$0.isEmpty }
            }
            let words = notification.body.components(separatedBy: .whitespacesAndNewlines)
            var chain: [String] = []
            for w in words {
                if w.contains("يطلب") || w.contains("requests") { break }
                let cleaned = w.trimmingCharacters(in: CharacterSet.punctuationCharacters)
                if !cleaned.isEmpty { chain.append(cleaned) }
            }
            return chain
        }()

        // تطبيع الاسم — يلغي الفروق الإملائية البسيطة:
        //   * يشيل المسافات داخل الاسم: "عبد الله" → "عبدالله"
        //   * يطبّع الألف والياء والتاء المربوطة
        func normalize(_ s: String) -> String {
            var n = s.replacingOccurrences(of: " ", with: "")
            n = n.replacingOccurrences(of: "أ", with: "ا")
            n = n.replacingOccurrences(of: "إ", with: "ا")
            n = n.replacingOccurrences(of: "آ", with: "ا")
            n = n.replacingOccurrences(of: "ى", with: "ي")
            n = n.replacingOccurrences(of: "ة", with: "ه")
            return n
        }

        let normalizedRequesterChain = requesterChain.map(normalize)

        // درجة التطابق بمقارنة 5 مواقع منفصلة:
        //   الأول + الثاني + الثالث + الرابع + الأخير (اسم العائلة).
        //   كل موقع متطابق = نقطة. أقصى درجة = 5.
        //   مهم: المقارنة مستقلة لكل موقع (مو سلسلة متتالية)،
        //   فلو فرق في موقع 2 ما يلغي تطابق موقع 3 أو الأخير.
        func matchScore(_ candidate: FamilyMember) -> Int {
            let cChain = candidate.fullName
                .components(separatedBy: .whitespacesAndNewlines)
                .filter { !$0.isEmpty }
                .map(normalize)
            guard !cChain.isEmpty, !normalizedRequesterChain.isEmpty else { return 0 }

            var score = 0
            // أول 4 مواقع (كل موقع مستقل)
            for i in 0..<4 {
                guard i < normalizedRequesterChain.count, i < cChain.count else { break }
                if normalizedRequesterChain[i] == cChain[i] { score += 1 }
            }
            // الأخير (العائلة) — نقطة إضافية فقط إذا الـ last خارج أول 4
            // (الاسم 5 أجزاء أو أكثر، عشان ما يُحسب مرتين)
            if normalizedRequesterChain.count > 4, cChain.count > 4,
               let rLast = normalizedRequesterChain.last,
               let cLast = cChain.last,
               rLast == cLast {
                score += 1
            }
            return score
        }

        // 7) فلتر متدرّج بناءً على أعلى تطابق متاح:
        //    لو فيه شخص يطابق 3+ من المواقع نعرض من وصلوا لأعلى درجة فقط.
        //    لو ضعيف، نعرض الأفضل المتاح بدل ما القائمة تطلع فاضية.
        let topScore = matches.map(matchScore).max() ?? 0
        let effectiveMin: Int = {
            if topScore >= 3 { return topScore }
            if topScore >= 1 { return topScore }
            return 0
        }()

        // 8) فلترة: على الأقل موقع واحد متطابق
        let candidates = matches.filter { matchScore($0) >= max(1, effectiveMin) }

        // 9) ترتيب الأنسب أول:
        //    1) درجة المواقع الأعلى أولاً (يطابق 5 أنسب من 3)
        //    2) نفس fatherId (لو ربط فعلي موجود)
        //    3) الأعضاء النشطين قبل pending
        //    4) ترتيب السيرفر كـ tiebreaker
        let sorted = candidates.enumerated().sorted { a, b in
            let aScore = matchScore(a.element)
            let bScore = matchScore(b.element)
            if aScore != bScore { return aScore > bScore }

            let reqFatherId = requester?.fatherId
            let aMatchesFather = reqFatherId != nil && a.element.fatherId == reqFatherId
            let bMatchesFather = reqFatherId != nil && b.element.fatherId == reqFatherId
            if aMatchesFather != bMatchesFather { return aMatchesFather }

            let aActive = a.element.role != .pending
            let bActive = b.element.role != .pending
            if aActive != bActive { return aActive }

            return a.offset < b.offset
        }.map(\.element)

        // سقف 8 احتراز للأسماء الشائعة
        joinMatchCandidates = Array(sorted.prefix(8))
        Log.info("[JoinMatch] fullName='\(fullName)', chain=\(requesterChain.prefix(5).joined(separator: " ")) — قبل=\(matches.count), topScore=\(topScore)/5, effectiveMin=\(effectiveMin), بعد=\(candidates.count), نهائي=\(joinMatchCandidates.count)")
    }

    /// استدعاء RPC السيرفر search_members_by_name v2 — exact word + 75% threshold + top-4 parts
    private func fetchServerMatches(fullName: String, excluding excludeId: UUID?) async -> [UUID] {
        struct MatchRow: Decodable {
            let memberId: UUID
            let fullName: String
            let matchScore: Int64
            enum CodingKeys: String, CodingKey {
                case memberId = "member_id"
                case fullName = "full_name"
                case matchScore = "match_score"
            }
        }

        do {
            let results: [MatchRow] = try await SupabaseConfig.client
                .rpc("search_members_by_name", params: ["p_query": AnyEncodable(fullName)])
                .execute()
                .value
            let ids = results.compactMap { row -> UUID? in
                row.memberId == excludeId ? nil : row.memberId
            }
            Log.info("[JoinMatch] السيرفر رجّع \(ids.count) مطابقة لـ '\(fullName)'")
            return ids
        } catch {
            Log.warning("[JoinMatch] فشل استدعاء search_members_by_name: \(error.localizedDescription)")
            return []
        }
    }

    /// محتوى قسم التطابقات: جاري البحث | لا توجد مطابقات | القائمة (عند فتح القسم)
    /// يظهر دائماً للأدمن على طلبات الانضمام
    @ViewBuilder
    private func joinMatchesSection(
        candidates: [FamilyMember],
        requesterId: UUID,
        iconInfo: NotificationKindStyle,
        isLoading: Bool = false
    ) -> some View {
        if isLoading {
            // التحميل الموحّد (مجسّم يتنفّس + نص قصير) بدل الدوّارة
            DSPageLoader(L10n.t("جارٍ البحث عن التطابقات…", "Searching for matches..."),
                         icon: "person.2.fill", size: DSBox.composerIcon, fillsSpace: false)
                .dsRowBox()
        } else if candidates.isEmpty {
            // Empty state — يظهر دائماً (بدون توسيع) لأن المعلومة مهمة
            HStack(spacing: DS.Spacing.sm) {
                DSFieldIcon(name: "person.fill.questionmark", tint: DS.Color.textTertiary)
                    .accessibilityHidden(true)
                Text(L10n.t(
                    "لا توجد مطابقات في الشجرة — قد يكون عضو جديد",
                    "No matches found in the tree — may be a new member"
                ))
                .dsFieldFont(.subtitle)
                .foregroundColor(DS.Color.fieldValue)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .dsRowBox()
        } else {
            // القائمة — تظهر عند فتح القسم (القسم المطويّ يخفيها)
            VStack(spacing: DS.Spacing.sm) {
                ForEach(candidates) { candidate in
                    joinMatchRow(candidate: candidate, requesterId: requesterId)
                }
            }
        }
    }

    private func joinMatchRow(candidate: FamilyMember, requesterId: UUID) -> some View {
        HStack(spacing: DS.Spacing.sm) {
            DSMemberAvatar(name: candidate.firstName, avatarUrl: candidate.avatarUrl, size: DS.Icon.row,
                           roleColor: candidate.roleColor)
                .accessibilityHidden(true)   // الصورة زخرفة — الاسم يُقرأ بعدها

            Text(chainFourNames(candidate))
                .dsFieldFont(.rowTitleCompact)
                .foregroundColor(DS.Color.fieldLabel)
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: 0)

            // زر ربط/دمج (الشريحة الموحّدة) — يفتح alert تأكيد قبل الدمج (لا يربط مباشرة).
            // «مسار الموافقات» شغّال: الربط تنفيذٌ يأتي بعد اعتماد المدير من «طلبات المراجعة» — فلا زرّ هنا
            if !adminRequestVM.approvalsWorkflowOn {
                DSChipButton(L10n.t("ربط", "Link"), icon: "link", tint: DS.Color.secondary, size: .small) {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    guard let nid = selectedNotification?.id else { return }
                    linkConfirmTarget = LinkConfirmation(
                        notificationId: nid,
                        requesterId: requesterId,
                        candidate: candidate
                    )
                }
            }
        }
        .dsRowBox()
    }

    // MARK: - Helpers

    private func cleanBody(_ body: String) -> String {
        body.components(separatedBy: "\n")
            .filter { !$0.hasPrefix("بواسطة:") }
            .joined(separator: "\n")
    }

    /// يحذف اسم المدير المنفّذ من بداية نص الإشعار في التفاصيل
    /// (لأنه ظاهر ككبسولة فوق — لا حاجة لتكراره في النص)
    private func bodyWithoutCreatorPrefix(_ body: String, creator: FamilyMember?) -> String {
        let cleaned = cleanBody(body)
        guard let creator else { return cleaned }

        let trimmed = cleaned.trimmingCharacters(in: .whitespaces)
        let candidates = [
            creator.firstName,
            creator.shortFullName,
            fourPartName(creator),
            creator.displayFullName,   // النصوص الجديدة تُحفظ بالعائلة المختارة
            creator.fullName
        ]

        // الأطول أولاً — حتى لا يُحذف الاسم الأول وحده من نصّ يبدأ بالاسم الكامل
        for name in candidates.sorted(by: { $0.count > $1.count }) {
            let n = name.trimmingCharacters(in: .whitespaces)
            guard !n.isEmpty else { continue }
            if trimmed.hasPrefix(n) {
                // احذف الاسم + المسافة اللي بعده
                let after = trimmed.dropFirst(n.count).trimmingCharacters(in: .whitespaces)
                if !after.isEmpty { return after }
            }
        }
        return cleaned
    }

    /// Renders body text, wrapping «name» delimiters in styled capsules.
    /// Supports \n for hard line breaks (each line becomes its own row).
    @ViewBuilder
    private func richBodyView(_ body: String, font: Font, color: Color, lineLimit: Int? = nil) -> some View {
        let cleaned = cleanBody(body)
        let lines = cleaned.components(separatedBy: "\n")

        if lines.count > 1 {
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                ForEach(lines.indices, id: \.self) { idx in
                    let line = lines[idx]
                    let segs = BodySegment.parse(line)
                    if segs.contains(where: \.isCapsule) {
                        WrappingHStack(segments: segs, font: font, color: color, lineLimit: lineLimit)
                    } else {
                        Text(line)
                            .font(font)
                            .foregroundColor(color)
                            .lineLimit(lineLimit)
                            .multilineTextAlignment(.leading)
                    }
                }
            }
        } else {
            let segments = BodySegment.parse(cleaned)
            if segments.contains(where: \.isCapsule) {
                WrappingHStack(segments: segments, font: font, color: color, lineLimit: lineLimit)
            } else {
                Text(cleaned)
                    .font(font)
                    .foregroundColor(color)
                    .lineLimit(lineLimit)
                    .multilineTextAlignment(.leading)
            }
        }
    }

    struct BodySegment: Identifiable {
        let id = UUID()
        let text: String
        let isCapsule: Bool

        /// Splits text on «name» delimiters into plain and capsule segments.
        static func parse(_ text: String) -> [BodySegment] {
            var segments: [BodySegment] = []
            var remaining = text[...]

            while let open = remaining.range(of: "«") {
                let before = remaining[remaining.startIndex..<open.lowerBound]
                if !before.isEmpty { segments.append(.init(text: String(before), isCapsule: false)) }

                let afterOpen = remaining[open.upperBound...]
                guard let close = afterOpen.range(of: "»") else {
                    // No closing delimiter -- treat the rest as plain text
                    segments.append(.init(text: String(remaining[open.lowerBound...]), isCapsule: false))
                    return segments
                }
                let name = afterOpen[afterOpen.startIndex..<close.lowerBound]
                if !name.isEmpty { segments.append(.init(text: String(name), isCapsule: true)) }
                remaining = afterOpen[close.upperBound...]
            }

            if !remaining.isEmpty { segments.append(.init(text: String(remaining), isCapsule: false)) }
            return segments
        }
    }

}

// MARK: - Wrapping HStack for capsule names

private struct WrappingHStack: View {
    let segments: [NotificationsCenterView.BodySegment]
    let font: Font
    let color: Color
    let lineLimit: Int?

    /// يحدد لون الكبسولة حسب محتواها — للأدوار فقط (الأسماء ما لها كبسولة)
    private func roleColor(for text: String) -> Color? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        switch trimmed {
        case "مدير", "Admin":       return FamilyMember.UserRole.admin.color
        case "مشرف", "Supervisor":  return FamilyMember.UserRole.supervisor.color
        case "مراقب", "Monitor":    return FamilyMember.UserRole.monitor.color
        case "عضو", "Member":       return FamilyMember.UserRole.member.color
        default:                     return nil
        }
    }

    var body: some View {
        // الأدوار تبقى في كبسولات ملوّنة، الأسماء bold بدون كبسولة
        FlowLayout(spacing: DS.Spacing.xs) {
            ForEach(segments) { segment in
                if segment.isCapsule, let capColor = roleColor(for: segment.text) {
                    // كبسولة للأدوار فقط
                    Text(segment.text)
                        .font(font).fontWeight(.medium)
                        .foregroundColor(capColor)
                        .padding(.horizontal, DS.Spacing.sm)
                        .padding(.vertical, DS.Spacing.xxs)
                        .background(capColor.opacity(DS.Opacity.tintFill))
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(capColor.opacity(DS.Opacity.tintStroke), lineWidth: 0.5))
                } else if segment.isCapsule {
                    // اسم شخص — bold يلتف على سطرين لو طويل
                    Text(segment.text)
                        .font(font).fontWeight(.medium)
                        .foregroundColor(color)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.vertical, DS.Spacing.xxs)
                } else {
                    Text(segment.text)
                        .font(font)
                        .foregroundColor(color)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.vertical, DS.Spacing.xxs)
                }
            }
        }
    }
}

// MARK: - Flow Layout (wrapping horizontal layout)
private struct FlowLayout: Layout {
    var spacing: CGFloat = 4

    /// يحسب حجم subview — لو طوله الطبيعي يتجاوز maxWidth، يجبره يلتف بـ proposal محدود
    private func subviewSize(_ subview: LayoutSubview, maxWidth: CGFloat) -> CGSize {
        let natural = subview.sizeThatFits(.unspecified)
        if natural.width > maxWidth && maxWidth.isFinite {
            return subview.sizeThatFits(ProposedViewSize(width: maxWidth, height: nil))
        }
        return natural
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var lineHeight: CGFloat = 0

        for subview in subviews {
            let size = subviewSize(subview, maxWidth: maxWidth)
            if currentX + size.width > maxWidth && currentX > 0 {
                currentY += lineHeight + spacing
                currentX = 0
                lineHeight = 0
            }
            currentX += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }

        return CGSize(width: maxWidth, height: currentY + lineHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let maxWidth = bounds.width
        var currentX: CGFloat = bounds.minX
        var currentY: CGFloat = bounds.minY
        var lineHeight: CGFloat = 0

        for subview in subviews {
            let size = subviewSize(subview, maxWidth: maxWidth)
            if currentX + size.width > bounds.maxX && currentX > bounds.minX {
                currentY += lineHeight + spacing
                currentX = bounds.minX
                lineHeight = 0
            }
            // لو subview طويل بطبيعته، نمرر له width محدود ليلتف داخلياً
            let natural = subview.sizeThatFits(.unspecified)
            let placeProposal: ProposedViewSize = (natural.width > maxWidth && maxWidth.isFinite)
                ? ProposedViewSize(width: maxWidth, height: nil)
                : ProposedViewSize(width: size.width, height: size.height)
            subview.place(at: CGPoint(x: currentX, y: currentY), proposal: placeProposal)
            currentX += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }
    }
}

// MARK: - حلقة التحديد (المحدّد من الكل بقوس ذهبي)

private struct NotifSelectionRing: View {
    let count: Int
    let total: Int

    var body: some View {
        let fraction = total > 0 ? CGFloat(count) / CGFloat(total) : 0
        let line = DS.Spacing.xs + DS.Border.width
        return ZStack {
            Circle().stroke(DS.Color.textOnPrimary.opacity(DS.Opacity.tintFill), lineWidth: line)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(DS.Color.accentLight, style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(DS.Anim.snappy, value: fraction)
            Text(verbatim: "\(count)")
                .dsFont(.headline)
                .monospacedDigit()
                .foregroundColor(DS.Color.textOnPrimary)
        }
        .frame(width: DS.Icon.state, height: DS.Icon.state)
        .accessibilityHidden(true)
    }
}
