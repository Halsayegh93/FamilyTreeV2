import SwiftUI

struct MainHeaderView<TrailingContent: View>: View {
    @EnvironmentObject var authVM: AuthViewModel
    @EnvironmentObject var notificationVM: NotificationViewModel
    @Binding var selectedTab: Int
    @Binding var showingNotifications: Bool
    
    @State private var isAnimating = false
    @State private var showSignOutConfirm = false

    /// الوضع الأفقي (ارتفاع قصير) — هيدر مضغوط حتى يظهر كاملاً بلا اقتصاص
    @Environment(\.verticalSizeClass) private var vSizeClass
    /// قسم التبويب — لون الهيدر إن لم يُمرَّر تدرّج صريح (وأزرار الهيدر الزجاجية بلونه)
    @Environment(\.dsSection) private var section
    /// بلا اتصال (مؤكَّد): سطر «بدون اتصال · آخر تحديث» تحت العنوان (`OfflineQuietLine`، قرار المالك ٢٠٢٦-١٢-٠١)
    @ObservedObject private var offline = OfflineHold.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// الهيدر يظهر كاملاً في الوضعين — لا نضغطه أفقياً (طلب المالك)
    private var isLandscape: Bool { false }
    /// أفقي فعلاً — للهوامش الجانبية فقط (النوتش)
    private var physicallyLandscape: Bool { vSizeClass == .compact }
    /// قسم الرأس: الممرَّر صراحةً، وإلا قسم البيئة
    private var headerSection: AppSection? { explicitSection ?? section }

    // Customization properties
    let customTitle: String?
    let customSubtitle: String?
    let customIcon: String?
    /// شعار العائلة المسطّح مكان الأيقونة الدائرية (رأس الرئيسية — طلب المالك ٢٠٢٦-١١-٢٩)
    let showsFamilyLogo: Bool
    let backgroundGradient: LinearGradient?
    /// قسم الرأس صراحةً (لونه في «الهادئ الفاتح» وتدرّجه في الأصلي) — nil = قسم البيئة
    let explicitSection: AppSection?
    let hasDropShadow: Bool
    let showNotificationBell: Bool
    /// إخفاء الجرس صراحةً حتى لو كان الهيدر بلا عنوان مخصّص (البروفايل)
    let hideNotificationBell: Bool
    let subtitleAbove: Bool
    /// عرض العنوان الفرعي ككبسولة زجاجية (مثل عدد الأفراد في الشجرة)
    let subtitleChip: Bool
    let trailingContent: TrailingContent

    init(
        selectedTab: Binding<Int>,
        showingNotifications: Binding<Bool>,
        title: String? = nil,
        subtitle: String? = nil,
        icon: String? = nil,
        familyLogo: Bool = false,
        backgroundGradient: LinearGradient? = nil,
        section: AppSection? = nil,
        hasDropShadow: Bool = true,
        showNotificationBell: Bool = false,
        hideNotificationBell: Bool = false,
        subtitleAbove: Bool = false,
        subtitleChip: Bool = false,
        @ViewBuilder trailingContent: () -> TrailingContent = { EmptyView() }
    ) {
        self._selectedTab = selectedTab
        self._showingNotifications = showingNotifications
        self.customTitle = title
        self.customSubtitle = subtitle
        self.customIcon = icon
        self.showsFamilyLogo = familyLogo
        self.backgroundGradient = backgroundGradient
        self.explicitSection = section
        self.hasDropShadow = hasDropShadow
        self.showNotificationBell = showNotificationBell
        self.hideNotificationBell = hideNotificationBell
        self.subtitleAbove = subtitleAbove
        self.subtitleChip = subtitleChip
        self.trailingContent = trailingContent()
    }
    
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: DS.Spacing.md) {
                if let customTitle = customTitle {
                    HStack(spacing: isLandscape ? DS.Spacing.sm : DS.Spacing.md) {
                        if showsFamilyLogo {
                            familyLogo
                                .scaleEffect(isAnimating ? 1.0 : 0.8)
                                .opacity(isAnimating ? 1.0 : 0.0)
                        } else if let icon = customIcon {
                            leadingIcon(symbol: icon)
                                .scaleEffect(isAnimating ? 1.0 : 0.8)
                                .opacity(isAnimating ? 1.0 : 0.0)
                        }

                        if isLandscape {
                            // الوضع الأفقي: العنوان والعنوان الفرعي على سطر واحد (ارتفاع أقل)
                            HStack(spacing: DS.Spacing.sm) {
                                Text(customTitle)
                                    .dsFont(.title)
                                    .foregroundColor(DS.Color.headerTitle)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.6)

                                if let customSubtitle = customSubtitle, !customSubtitle.isEmpty {
                                    if subtitleChip {
                                        Text(customSubtitle)
                                            .dsFont(.badge)
                                            .foregroundColor(DS.Color.headerTitle)
                                            .lineLimit(1)
                                            .padding(.horizontal, DS.Spacing.sm)
                                            .padding(.vertical, DS.Spacing.xxs)
                                            .background(DS.Color.headerChipFill, in: Capsule())
                                            .overlay(Capsule().stroke(DS.Color.headerChipStroke, lineWidth: 1))
                                    } else {
                                        Text(customSubtitle)
                                            .dsFont(.micro)
                                            .foregroundColor(DS.Color.headerSubtitle)
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.7)
                                    }
                                }
                            }
                            .offset(x: isAnimating ? 0 : 15)
                            .opacity(isAnimating ? 1.0 : 0.0)
                        } else {
                        VStack(alignment: .leading, spacing: DSBox.headerLineGap) {
                            if subtitleAbove, let customSubtitle = customSubtitle, !customSubtitle.isEmpty {
                                Text(customSubtitle)
                                    .dsFont(.bodySemibold)
                                    .foregroundColor(DS.Color.headerSubtitle)
                            }
                            Text(customTitle)
                                .dsFont(.tabTitle)
                                .foregroundColor(DS.Color.headerTitle)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            if !subtitleAbove, let customSubtitle = customSubtitle, !customSubtitle.isEmpty {
                                if subtitleChip {
                                    // كبسولة زجاجية بنفس لغة أيقونات الهيدر (خلفية شفافة + إطار خفيف)
                                    Text(customSubtitle)
                                        .dsFont(.chip)
                                        .foregroundColor(DS.Color.headerTitle)
                                        .padding(.horizontal, DS.Spacing.smd)
                                        .padding(.vertical, DS.Spacing.xs)
                                        .background(DS.Color.headerChipFill, in: Capsule())
                                        .overlay(Capsule().stroke(DS.Color.headerChipStroke, lineWidth: 1))
                                        .padding(.top, DS.Spacing.xxs)
                                } else {
                                    // الوصف أصغر درجة من قبل (كان callout) — لا يزاحم العنوان
                                    Text(customSubtitle)
                                        .dsFont(.pageSubtitle)
                                        .foregroundColor(DS.Color.headerSubtitle)
                                }
                            }
                            if offline.isOffline { offlineLine }
                        }
                        .animation(offlineAnimation, value: offline.isOffline)
                        .offset(x: isAnimating ? 0 : 15)
                        .opacity(isAnimating ? 1.0 : 0.0)
                        }
                    }
                } else {
                    Button(action: { selectedTab = 3 }) {
                        HStack(spacing: isLandscape ? DS.Spacing.sm : DS.Spacing.md) {
                            leadingInitial
                                .scaleEffect(isAnimating ? 1.0 : 0.8)
                                .opacity(isAnimating ? 1.0 : 0.0)

                            VStack(alignment: .leading, spacing: isLandscape ? 0 : DSBox.headerLineGap) {
                                Text(L10n.t("مرحباً بك", "Welcome Back"))
                                    .dsFont(isLandscape ? .micro : .tabGreeting)
                                    .foregroundColor(DS.Color.headerSubtitle)
                                Text(authVM.currentUser?.displayName ?? "Member")
                                    .dsFont(isLandscape ? .title : .tabTitle)
                                    .foregroundColor(DS.Color.headerTitle)
                                    .lineLimit(1)
                                    .minimumScaleFactor(isLandscape ? 0.7 : 1.0)
                                if offline.isOffline { offlineLine }
                            }
                            .animation(offlineAnimation, value: offline.isOffline)
                            .offset(x: isAnimating ? 0 : 15)
                            .opacity(isAnimating ? 1.0 : 0.0)
                        }
                    }
                    .buttonStyle(BounceButtonStyle())
                    .accessibilityHint(L10n.t("افتح الملف الشخصي", "Open profile"))
                }

                Spacer()

                HStack(spacing: isLandscape ? DS.Spacing.sm : DS.Spacing.md) {
                    trailingContent

                    if customTitle == nil {
                        Button(action: { showSignOutConfirm = true }) {
                            headerIconView(icon: "rectangle.portrait.and.arrow.right")
                        }
                        .buttonStyle(BounceButtonStyle())
                        .accessibilityLabel(L10n.t("تسجيل الخروج", "Sign Out"))
                    }

                    if !hideNotificationBell, customTitle == nil || showNotificationBell {
                        NavigationLink(destination: NotificationsCenterView()) {
                            ZStack(alignment: .topTrailing) {
                                headerIconView(
                                    icon: notificationVM.unreadNotificationsCount > 0 ? "bell.badge.fill" : "bell.fill"
                                )

                                if notificationVM.unreadNotificationsCount > 0 {
                                    Text(notificationVM.unreadNotificationsCount > 99 ? "99+" : "\(notificationVM.unreadNotificationsCount)")
                                        .dsFont(.badge)
                                        .foregroundColor(.white)
                                        .padding(.horizontal, DS.Spacing.xs)
                                        .padding(.vertical, DS.Spacing.xxs)
                                        .background(DS.Color.errorFill)
                                        .clipShape(Capsule())
                                        .offset(x: 6, y: -4)
                                }
                            }
                        }
                        .buttonStyle(BounceButtonStyle())
                        .accessibilityLabel(notificationVM.unreadNotificationsCount > 0
                            ? L10n.t("\(notificationVM.unreadNotificationsCount) إشعار غير مقروء", "\(notificationVM.unreadNotificationsCount) unread notifications")
                            : L10n.t("الإشعارات", "Notifications"))
                    }
                }
                .scaleEffect(isAnimating ? 1.0 : 0.5)
                .opacity(isAnimating ? 1.0 : 0.0)
            }
            .dsPageMargin()
            .padding(.horizontal, physicallyLandscape ? DS.Spacing.xxl : 0)
            .padding(.bottom, isLandscape ? DS.Spacing.xs : DS.Spacing.sm)
            .padding(.top, isLandscape ? DS.Spacing.xs : 0)
            // نفس ارتفاع رأس الصفحة الفرعية (`DSBox.pageHeaderHeight`) — مكان واحد
            .frame(minHeight: isLandscape ? DSBox.pageHeaderHeightCompact : DSBox.pageHeaderHeight, alignment: .bottom)

            // زخرفة «مجسّمات» تحت رأس التبويب بلون قسمه — ساكنة وخفيفة
            if let ornament = FT5STrial.tabHeaderOrnament(section: "\(headerSection ?? .home)",
                                                          tint: (headerSection ?? .home).fill) {
                ornament
                    .padding(.horizontal, DS.Spacing.xl)
                    .padding(.bottom, DS.Spacing.xs)
            }
        }
        .background(headerBackground)
        // نص شريط الحالة أبيض فوق الهيدر الملوّن في كل التبويبات (كان «الشجرة» بوقت أسود)
        .dsLightStatusBar()
        .environment(\.layoutDirection, LanguageManager.shared.layoutDirection)
        // تأكيد بمربّع التطبيق الموحّد في المنتصف (كان ورقة النظام من الأسفل)
        .dsAlert(
            L10n.t("تسجيل الخروج", "Sign Out"),
            isPresented: $showSignOutConfirm,
            icon: "rectangle.portrait.and.arrow.right"
        ) {
            Button(L10n.t("تسجيل الخروج", "Sign Out"), role: .destructive) {
                Task { await authVM.signOut() }
            }
            Button(L10n.t("إلغاء", "Cancel"), role: .cancel) {}
        } message: {
            Text(L10n.t("هل تريد الخروج من حسابك على هذا الجهاز؟", "Do you want to sign out of your account on this device?"))
        }
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.7, blendDuration: 0.2)) {
                isAnimating = true
            }
        }
    }

    /// السطر الهادئ — يظهر ويختفي بتلاشٍ قصير («تقليل الحركة»: بلا حركة)
    private var offlineLine: some View {
        OfflineQuietLine()
            .transition(.opacity)
    }
    private var offlineAnimation: Animation? { reduceMotion ? nil : DSMotion.fade }

    private var headerBackground: some View {
        // تدرّج القسم + طبقة الرأس — «الهادئ الفاتح»: لون القسم الخفيف (مكان واحد: `DSHeaderBackground`)
        DSHeaderBackground(section: headerSection, gradient: backgroundGradient)
        // أفقياً: يمتد من أول الشاشة لآخرها (يتجاوز حواف الأمان الجانبية)
        .ignoresSafeArea(edges: physicallyLandscape ? [.top, .horizontal] : .top)
        .shadow(color: hasDropShadow ? DS.Shadow.card.color : .clear, radius: DS.Shadow.card.radius, x: DS.Shadow.card.x, y: DS.Shadow.card.y)
    }

    private var leadingInitial: some View {
        ZStack {
            Circle()
                .fill(DS.Color.headerChipFill)
                .frame(width: isLandscape ? 38 : 52, height: isLandscape ? 38 : 52)
                .overlay(
                    Circle().stroke(DS.Color.headerChipStroke, lineWidth: 1.5)
                )
            Text(String(authVM.currentUser?.fullName.first ?? "U"))
                .font(DS.Font.scaled(isLandscape ? 16 : 20, weight: .bold))
                .foregroundColor(AppSection.headerInk(for: headerSection))
        }
    }

    /// شعار «المحمدعلي» الكريمي على الشريط — بلا دائرة ولا ظلّ، وربع ارتفاعه فراغ حوله (قواعد الشعار)
    private var familyLogo: some View {
        Image("FamilyLogoCream")
            .resizable()
            .scaledToFit()
            .frame(height: DS.Icon.headerLogo)
            .padding(DS.Icon.headerLogo / 4)
            .accessibilityLabel(L10n.t("شعار عائلة المحمدعلي", "Al-Mohammad Ali family logo"))
    }

    private func leadingIcon(symbol: String) -> some View {
        ZStack {
            Circle()
                .fill(DS.Color.headerChipFill)
                .frame(width: isLandscape ? 38 : 52, height: isLandscape ? 38 : 52)
                .overlay(
                    Circle().stroke(DS.Color.headerChipStroke, lineWidth: 1.5)
                )
            Image(systemName: symbol)
                .font(DS.Font.icon(isLandscape ? 16 : 20, weight: .bold))
                .foregroundColor(AppSection.headerInk(for: headerSection))
        }
    }

    /// زرّ الرأس — نفس دائرة أزرار الرجوع/الإغلاق فوق اللون (`DSNavButtonLabel`، مقاساتها في `DSBox.nav*`)
    private func headerIconView(icon: String) -> some View {
        Image(dsSymbol: icon)
            .font(DS.Font.scaled(isLandscape ? DSBox.navGlyphCompact : DSBox.navGlyph, weight: .bold))
            .foregroundColor(DS.Color.headerGlyph)
            .frame(width: isLandscape ? DSBox.navButtonCompact : DSBox.navButtonOnColor,
                   height: isLandscape ? DSBox.navButtonCompact : DSBox.navButtonOnColor)
            .dsHeaderGlassCircle()
            .contentShape(Circle())
    }
}

// MARK: - Bounce Animation ButtonStyle
struct BounceButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.85 : 1.0)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: configuration.isPressed)
    }
}
