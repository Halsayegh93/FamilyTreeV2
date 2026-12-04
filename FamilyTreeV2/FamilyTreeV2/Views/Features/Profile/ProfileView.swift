import SwiftUI
import PhotosUI
import Supabase

struct ProfileView: View {
    @EnvironmentObject var authVM: AuthViewModel
    /// «صلاحيات الأعضاء حسب الفئة» (`MemberAccess`) — يُعاد الرسم حين تتغيّر الفئة أو الجدول
    @ObservedObject private var memberAccess = MemberAccessStore.shared
    /// «أكمل بيانات أسرتك» — بطاقتها مكان «الأسرة» للبنت المقبولة بالمسار الجديد حتى القرار
    @ObservedObject private var familyStore = DaughterFamilyStore.shared
    @EnvironmentObject var memberVM: MemberViewModel
    @EnvironmentObject var adminRequestVM: AdminRequestViewModel
    @Binding var selectedTab: Int
    @State private var showingNotifications = false
    @ObservedObject private var langManager = LanguageManager.shared

    @State private var showEditProfile = false
    /// مربّع الحقل الواحد المفتوح من خانات «البيانات الشخصية» (`ProfileFieldEditBox`)
    @State private var fieldBox: ProfileEditField? = nil
    /// معاينة الصورة مكبّرة (طلب المالك)
    @State private var showAvatarPreview = false
    @State private var showQRCode = false
    @State private var showQRScanner = false
    @State private var showSignOutConfirm = false
    @State private var showSettings = false
    @State private var showPrivacySettings = false

    @State private var showAddChild = false
    @State private var editingChild: FamilyMember? = nil
    @State private var editingFamilyMember: WomenFamilyEntry? = nil
    @State private var isReorderingChildren = false
    /// ستر أسماء النساء (الأم/الزوجة/البنات) — مغبّشة افتراضياً، وهزّ الجهاز يبدّل
    /// الأسماء ظاهرة دائماً — أُزيل الإخفاء بهزّ الجهاز (طلب المالك)
    private let womenRevealed = true
    /// «تقليل الحركة» من إعدادات الجهاز (توصية أبل): بلا انزلاق لقائمة الترتيب
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// حجم النص من إعدادات الجهاز — الشبكات تصير عموداً واحداً عند الأحجام الكبيرة (تدقيق ٢٠٢٦-١١-١٠ #1)
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    // «إضافة زوجة» الواحدة (طلب المالك ٢٠٢٦-١٠-٢٥): من أين هي؟ عند الخانة نفسها — من خارج العائلة بالاسم هناك،
    // ومن العائلة مربّع «أبوها ← بناته» المشترك مع شجرة النساء
    @State private var showWifeSource = false
    @State private var showWifeFamily = false
    @State private var showMotherOptions = false
    @State private var fatherWives: [WomanMember] = []
    /// الأم من بنات الشجرة (أبوها في الشجرة) أو إضافة أخت — مربّع بخطوتين (طلب المالك ٢٠٢٦-١٠-٢٤)
    @State private var showMotherFamily = false
    @State private var treeDaughterDoneMessage: String? = nil
    @State private var appeared = false
    @State private var isLoadingChildren = true
    /// الطلب المُختار للإلغاء — يشغّل حوار تأكيد السحب في «طلباتي».
    @State private var requestToCancel: AdminRequest? = nil
    /// سحب الطلب فشل — الرسالة من adminRequestVM
    @State private var cancelRequestError: String? = nil
    /// «مسار الموافقات»: تأكيد «وصل ردّك للإدارة» بعد الرد من «طلباتي»
    @State private var showApprovalReplySent = false
    /// حساب امرأة (دخول النساء ٢٠٢٦-١٠-٢٤): شجرة النساء لعقدتها وأمها وزوجها وأبنائها
    @State private var womenRows: [FamilyMember] = WomenStore.cache
    @State private var womenLoaded = !WomenStore.cache.isEmpty
    /// قريب من شجرة الرجال (الأب، الزوج، الابن) — يفتح تفاصيله
    @State private var relativeDetails: FamilyMember? = nil
    /// مربّعات «عائلتي» عند البنت (الأم/الزوج/الأبناء — اختياري، طلب المالك ٢٠٢٦-١١-٠٩)
    @State private var daughterBox: DaughterFamilyContent.Box?
    /// مربّع «الأم» بمفتاحي «الظهور في شجرة النساء» — لابن البنت / بنت البنت وأمّه بلا حساب (٢٠٢٦-١١-٢٨)
    @State private var motherVisibilityBox: MotherVisibilityItem?
    /// يُعاد الرسم بعد جلب شجرة النساء لحساب الرجل (لمعرفة أمّه بلا حساب)
    @State private var womenStoreTick = 0
    struct MotherVisibilityItem: Identifiable { let id: UUID; let name: String }
    /// ترتيب أبنائها (وضع «ترتيب») — الترتيب المحلي حتى يُحفظ على السيرفر
    @State private var daughterReordering = false
    @State private var daughterOrder: [UUID] = []
    /// ظهور كل فرد في الشجرة من خانته (طلب المالك ٢٠٢٦-١١-٠٩ «خل داخل البطاقات خيار ظهور وإخفاء»)
    @State private var daughterHidden: Set<UUID> = []
    @State private var daughterHiddenSeeded = false
    /// مربّع «الظهور في الشجرة» لفرد من أسرة المرأة (الزوج/الابن) أو لها هي (`isSelf`)
    @State private var familyVisibility: FamilyVisibilityTarget? = nil
    @Environment(\.verticalSizeClass) private var vSizeClass
    /// الوضع الأفقي — الأقسام تتوزع على عمودين
    private var isLandscape: Bool { vSizeClass == .compact }

    var user: FamilyMember? { authVM.currentUser }
    /// حساب مراجعة Apple: بطاقة الزائر مكان الملف و«معلوماتي»، وبلا «عائلتي» (اختيار المالك «ب» ٢٠٢٦-١٠-٣٠)
    @ObservedObject private var reviewCard = ReviewCardStore.shared

    /// عائلة شجرة النساء (الأم/الزوجة/الأبناء) تظهر فقط عند «متزوج».
    private var isCurrentUserMarried: Bool { authVM.currentUser?.isMarried ?? false }
    private var hasWife: Bool { memberVM.currentMemberWomenFamily.contains { $0.role == .wife } }
    /// له أسرة: متزوج أو له زوجة/أبناء مسجّلون — خانات الزوجة والأبناء. الأم تظهر للجميع (قرار المالك ٢٠٢٦-١٠-٢٧)
    private var hasOwnFamily: Bool { isCurrentUserMarried || hasWife || !memberVM.currentMemberChildren.isEmpty }
    private var hasMother: Bool { memberVM.currentMemberWomenFamily.contains { $0.role == .mother } }

    var body: some View {
        NavigationStack {
            ZStack {
                DS.Color.background.ignoresSafeArea()

                if let currentUser = user {
                    VStack(spacing: 0) {
                        MainHeaderView(
                            selectedTab: $selectedTab,
                            showingNotifications: $showingNotifications,
                            title: L10n.t("الملف الشخصي", "My Profile"),
                            subtitle: L10n.t("البيانات الشخصية والإعدادات", "Personal details and settings"),
                            icon: "person.fill",
                            section: .profile,
                            hideNotificationBell: true
                        ) {
                            // زر الإعدادات — يفتح كل تفضيلات التطبيق
                            // عارٍ بلا قرص وبحجم الجرس — نفس معالجة زرّ
                            // الإشعارات في الرئيسية، فيتّسق زرّا الهيدر.
                            DSIconButton(icon: "gearshape.fill",
                                         iconSize: 22,
                                         iconColor: DS.Color.headerGlyph,
                                         fillColor: .clear,
                                         borderColor: .clear) {
                                showSettings = true
                            }
                            .accessibilityLabel(L10n.t("الإعدادات", "Settings"))
                        }

                        ScrollView(showsIndicators: false) {
                            // دخول الأقسام تباعاً مرة عند الظهور — نمط الأخبار والديوانيات
                            // (طلب المالك ٢٠٢٦-٠٩-٢٧): الملف ← المعلومات ← طلباتي ← عائلتي ← الخروج.
                            // «المفضلة» أُزيلت (طلب المالك ٢٠٢٦-١٠-٠٧): لم يكن في التطبيق ما يضيف إليها
                            // «تقليل الحركة»: تلاشٍ فقط (داخل dsCardCascade)
                            Group {
                                if isLandscape {
                                    // الوضع الأفقي: عمودان — يمين (الملف + المعلومات) ويسار (الطلبات + العائلة)
                                    HStack(alignment: .top, spacing: DS.Spacing.md) {
                                        VStack(spacing: DS.Spacing.md) {
                                            // موافقة ولي الأمر — أعلى «حسابي» حين يوجد طلب
                                            AnyView(AdminAlertProfileCard())
                                            if let card = reviewCard.card {
                                                ReviewAccountPassCard(info: card, phone: currentUser.phoneNumber)
                                                    .dsCardCascade(0, appeared: appeared)
                                            } else {
                                                VStack(spacing: 0) {
                                                    GuardianRequestsCard()
                                                    profileHeader(user: currentUser)
                                                        .padding(.top, DS.Spacing.md)
                                                }
                                                .dsCardCascade(0, appeared: appeared)
                                                personalInfoSection(user: currentUser)
                                                    .dsCardCascade(1, appeared: appeared)
                                            }
                                        }
                                        .frame(maxWidth: .infinity)

                                        VStack(spacing: DS.Spacing.md) {
                                            if reviewCard.card != nil || !authVM.memberSees(.profileMyFamily) {
                                                EmptyView()
                                            } else if isWomanAccount && familyStore.showsProfileCard {
                                                // «أكمل بيانات أسرتك» مكان «الأسرة» حتى القرار (daughter-onboarding ٢-٢)
                                                AnyView(FamilyCompletionProfileSection().dsPageMargin())
                                                    .dsCardCascade(4, appeared: appeared)
                                            } else if isWomanAccount {
                                                womenPositionSection
                                                    .dsCardCascade(4, appeared: appeared)
                                            } else {
                                                serverSonsSection
                                                    .dsCardCascade(4, appeared: appeared)
                                            }
                                            signOutButton
                                                .dsCardCascade(5, appeared: appeared)
                                        }
                                        .padding(.top, DS.Spacing.md)
                                        .frame(maxWidth: .infinity)
                                    }
                                } else {
                                    VStack(spacing: DS.Spacing.md) {
                                        // موافقة ولي الأمر — أعلى «حسابي» حين يوجد طلب، ثم الملف
                                        AnyView(AdminAlertProfileCard())
                                        if let card = reviewCard.card {
                                            ReviewAccountPassCard(info: card, phone: currentUser.phoneNumber)
                                                .dsCardCascade(0, appeared: appeared)
                                        } else {
                                            VStack(spacing: 0) {
                                                GuardianRequestsCard()
                                                profileHeader(user: currentUser)
                                                    .padding(.top, DS.Spacing.md)
                                            }
                                            .dsCardCascade(0, appeared: appeared)

                                            // معلوماتي — وفيه صلة القرابة (طلب المالك ٢٠٢٦-١٠-٠٢)
                                            personalInfoSection(user: currentUser)
                                                .dsCardCascade(1, appeared: appeared)
                                        }

                                        // «طلباتي» انتقلت إلى الإشعارات ← «الطلبات المرسلة» (طلب المالك ٢٠٢٦-١١-١٧)

                                        // حساب امرأة: «موقعي في شجرة النساء» بدل «عائلتي» (روابطه من شجرة الرجال)
                                        if reviewCard.card != nil || !authVM.memberSees(.profileMyFamily) {
                                            // حساب المراجعة غير مرتبط بالشجرة — بلا «عائلتي» (ومطفأة لفئته — `MemberAccess`)
                                        } else if isWomanAccount && familyStore.showsProfileCard {
                                            // «أكمل بيانات أسرتك» مكان «الأسرة» تحت «البيانات الشخصية» حتى القرار (daughter-onboarding ٢-٢)
                                            AnyView(FamilyCompletionProfileSection().dsPageMargin())
                                                .dsCardCascade(4, appeared: appeared)
                                        } else if isWomanAccount {
                                            womenPositionSection
                                                .dsCardCascade(4, appeared: appeared)
                                        } else {
                                            // قسم «عائلتي» لكل رجل مفعّل — الأعزب يضيف أمّه (قرار المالك ٢٠٢٦-١٠-٢٧)
                                            serverSonsSection
                                                .dsCardCascade(4, appeared: appeared)
                                        }

                                        // زر تسجيل الخروج بأسفل الصفحة
                                        signOutButton
                                            .dsCardCascade(5, appeared: appeared)
                                    }
                                }
                            }
                            .padding(.bottom, DS.Spacing.xxl)
                            .dsTabBarClearance()   // أفقياً: آخر قسم لا يختفي تحت شريط التبويبات العائم
                            // «طلباتي» تصل بعد الظهور (جلب غير متزامن) أو تُسحب — القسم يظهر/يختفي بتلاشٍ
                            // وما تحته ينزاح بهدوء بدل القفز. «تقليل الحركة»: مباشرة كما كان
                            .animation(reduceMotion ? nil : DS.Anim.smooth,
                                       value: adminRequestVM.myPendingRequests.map(\.id))
                        } // closes ScrollView
                        .refreshable {
                            // مهمة مستقلة: إلغاء السحب (تحديث الشاشة أثناءه) كان يقطع الجلب في نصّه
                            // فتختفي أسماء «عائلتي» (بلاغ المالك ٢٠٢٦-١٠-٣١)
                            let uid = currentUser.id
                            await Task { @MainActor in
                                await memberVM.fetchAllMembers(force: true)
                                await memberVM.fetchChildren(for: uid)
                                await adminRequestVM.fetchMyPendingRequests(force: true)
                                if isWomanAccount { await loadWomenPosition() }
                            }.value
                        }
                        .task {
                            await reviewCard.load(for: currentUser.id)
                            if isWomanAccount { await loadWomenPosition() }
                            isLoadingChildren = true
                            await memberVM.fetchChildren(for: currentUser.id)
                            isLoadingChildren = false
                            await adminRequestVM.fetchMyPendingRequests()
                        }
                        .onAppear {
                            // «مسار الموافقات»: المفتاح يُقرأ طازجاً كلما ظهر الملف (قد يتبدّل أثناء الجلسة)،
                            // و«طلباتي» تتحدّث (بمهلتها) — بلاغ المالك ٢٠٢٦-١٠-١٥: طلبه ظهر بلا شريط المسار
                            Task {
                                await adminRequestVM.refreshApprovalsFlag()
                                await adminRequestVM.fetchMyPendingRequests()
                            }
                            // الحركة نفسها داخل dsCardCascade (توقيت كل قسم + «تقليل الحركة»)
                            guard !appeared else { return }
                            appeared = true
                        }
                    } // closes VStack
                } else {
                    // التحميل الواحد: مجسّم القسم يتنفّس
                    DSPageLoader(L10n.t("جارٍ تحميل الملف…", "Loading profile..."))
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .dsCenterBox(item: $fieldBox) { field in
                if let c = user { ProfileFieldEditBox(field: field, member: c) }
            }
            .dsCenterBox(item: $motherVisibilityBox) { item in
                MotherVisibilityBox(motherId: item.id, motherName: item.name)
            }
            .dsCenterBox(isPresented: $showPrivacySettings) {
                ProfilePrivacyBox(treeNode: isWomanAccount && DaughterFamilyAPI.enabled ? myWomanNode : nil,
                                  onTreeChanged: { Task { await loadWomenPosition() } })
                    .environmentObject(authVM)
                    .environmentObject(memberVM)
            }
            .sheet(isPresented: $showSettings) {
                NavigationStack { SettingsView() }
                    .environment(\.layoutDirection, langManager.layoutDirection)
            }
            // نموذج طويل فيه كتابة وتمرير — مربّع طويل من الأسفل (توصية أبل)
            .dsTallBox(isPresented: $showEditProfile) {
                if let c = user { EditProfileView(member: c) }
            }
            .fullScreenCover(isPresented: $showAvatarPreview) {
                if let c = user {
                    AvatarPreview(member: c) {
                        showAvatarPreview = false
                    } onChangePhoto: { image in
                        await changeAvatar(image, for: c)
                    }
                    .background(ClearPresentationBackground())
                }
            }
            .transaction { t in
                // تظهر في مكانها بلا انزلاق من الأسفل
                if showAvatarPreview { t.disablesAnimations = true }
            }
            // رمز QR — مربّع عرض بمنتصف الشاشة بدل الورقة السفلية (طلب المالك)
            .dsCenterBox(isPresented: $showQRCode, onBackgroundTap: { showQRCode = false }) {
                if let c = user {
                    QRCodeSheet(member: c, selectedTab: $selectedTab)
                }
            }
            .fullScreenCover(isPresented: $showQRScanner) { QRScannerView(selectedTab: $selectedTab) }
            // إضافة/تعديل الأبناء مربّعات بمنتصف الشاشة بنفس تصميم الإضافة (طلب المالك)
            // المدخل الموحّد للمربّعات (`dsCenterBox`): نفس حركة الفتح والإغلاق ولون القسم (طلب المالك ٢٠٢٦-١١-١١)
            .dsCenterBox(isPresented: $showAddChild) {
                if let c = user { AddChildSheet(member: c) }
            }
            // مربّع تسجيل الخروج بتصميم التطبيق الموحّد (طلب المالك ٢٠٢٦-١٠-٠٧ «نطوّره») بدل قائمة النظام —
            // مختصر: جملة واحدة، و«تسجيل الخروج» أحمر و«إلغاء»
            .dsAlert(L10n.t("تسجيل الخروج", "Sign Out"), isPresented: $showSignOutConfirm,
                     icon: "rectangle.portrait.and.arrow.right") {
                Button(L10n.t("إلغاء", "Cancel"), role: .cancel) {}
                Button(L10n.t("تسجيل الخروج", "Sign Out"), role: .destructive) {
                    Task { await authVM.signOut() }
                }
            } message: {
                Text(L10n.t("سيتم تسجيل خروجك من هذا الجهاز.", "You'll be signed out on this device."))
            }
            // تأكيد سحب الطلب — مربّع التطبيق الموحّد بالمنتصف بدل القائمة السفلية
            .dsAlert(
                L10n.t("سحب الطلب", "Withdraw Request"),
                isPresented: Binding(
                    get: { requestToCancel != nil },
                    set: { if !$0 { requestToCancel = nil } }
                ),
                presenting: requestToCancel
            ) { request in
                Button(L10n.t("تراجع", "Keep"), role: .cancel) {}
                Button(L10n.t("سحب الطلب", "Withdraw"), role: .destructive) {
                    Task {
                        await adminRequestVM.cancelMyRequest(request)
                        // فشل السحب (عولج الطلب أو انقطاع) — الطلب رجع للقائمة، وتظهر الرسالة
                        if let message = adminRequestVM.errorMessage, !message.isEmpty {
                            cancelRequestError = message
                        }
                    }
                }
            } message: { _ in
                Text(L10n.t(
                    "سيتم إلغاء هذا الطلب ولن يصل للإدارة.",
                    "This request will be cancelled and won't be sent to the admins."
                ))
            }
            .dsAlert(
                L10n.t("خطأ", "Error"),
                isPresented: Binding(
                    get: { cancelRequestError != nil },
                    set: { if !$0 { cancelRequestError = nil } }
                )
            ) {
                Button(L10n.t("حسناً", "OK")) { cancelRequestError = nil }
            } message: {
                Text(cancelRequestError ?? "")
            }
            // «مسار الموافقات»: تأكيد وصول ردّ العضو للإدارة (الرد نفسه داخل «طلباتي»)
            .dsAlert(L10n.t("تم إرسال ردّك", "Reply sent"), isPresented: $showApprovalReplySent, moment: .sentForApproval) {
                Button(L10n.t("حسناً", "OK")) {}
            } message: {
                Text(L10n.t("وصل الرد إلى الإدارة، ويُستكمل الطلب بعد المراجعة.",
                            "Your reply reached the administration, and your request continues its review."))
            }
            .dsCenterBox(item: $editingChild) { child in
                EditChildSheet(member: child)
            }
            // حساب امرأة: الأب/الزوج/الابن من شجرة الرجال — نفس تفاصيل العضو
            .fullScreenCover(item: $relativeDetails.memberDetailsGate(selfId: authVM.currentUser?.id)) { m in
                MemberDetailsView(member: m, centered: true)
                    .background(ClearPresentationBackground())
            }
            .transaction { t in if relativeDetails != nil { t.disablesAnimations = true } }
            // تعديل فرد من «عائلتي» — مربّع بمنتصف الشاشة بتصميم مربّعات الإضافة (طلب المالك)
            .dsCenterBox(item: $editingFamilyMember) { entry in
                WomanMemberEditSheet(memberVM: memberVM, entry: entry,
                                     canEditGender: authVM.canEditMembers)
            }
            // «إضافة زوجة» من العائلة: أبوها من الشجرة ← بناته المتاحات (لا متزوجة ولا دون ١٨ ولا مولودة حديثاً)
            // أو تُضاف تحته — نفس مربّع شجرة النساء (`DSWifeFlowBox`) ودالة السيرفر الذاتية
            .dsCenterBox(isPresented: $showWifeFamily) {
                if let me = user {
                    ProfileWifeFamilyBox(
                        memberVM: memberVM, me: me,
                        onFatherMissing: { typed in
                            showWifeFamily = false
                            requestMissingFather(typed, me: me, relation: .wife)
                        },
                        onDone: { message in
                            showWifeFamily = false
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { treeDaughterDoneMessage = message }
                        },
                        onCancel: { showWifeFamily = false }
                    )
                }
            }
            // «الأم من العائلة» — نفس مربّع الزوجة (طلب المالك ٢٠٢٦-١٠-٢٥ «الأم نفس طريقة الزوجة»)
            .dsCenterBox(isPresented: $showMotherFamily) {
                if let me = user {
                    ProfileWifeFamilyBox(
                        memberVM: memberVM, me: me, relation: .mother,
                        onFatherMissing: { typed in
                            showMotherFamily = false
                            requestMissingFather(typed, me: me, relation: .mother)
                        },
                        onDone: { message in
                            showMotherFamily = false
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { treeDaughterDoneMessage = message }
                        },
                        onCancel: { showMotherFamily = false }
                    )
                }
            }
            .dsAlert(
                L10n.t("تم", "Done"),
                isPresented: Binding(
                    get: { treeDaughterDoneMessage != nil },
                    set: { if !$0 { treeDaughterDoneMessage = nil } }
                )
            ) {
                Button(L10n.t("حسناً", "OK")) { treeDaughterDoneMessage = nil }
            } message: {
                Text(treeDaughterDoneMessage ?? "")
            }
            .onChange(of: showAddChild) { isPresented in
                guard !isPresented, let currentUser = user else { return }
                Task {
                    await memberVM.fetchChildren(for: currentUser.id)
                    // إضافة ابن تُنشئ طلب موافقة → حدّث «طلباتي»
                    await adminRequestVM.fetchMyPendingRequests(force: true)
                }
            }
            .onChange(of: editingChild) { newValue in
                guard newValue == nil, let currentUser = user else { return }
                Task { await memberVM.fetchChildren(for: currentUser.id) }
            }
            .onChange(of: showEditProfile) { isPresented in
                // إغلاق «تعديل البيانات» قد يعني إرسال طلب رقم/وفاة/اسم → حدّث «طلباتي»
                guard !isPresented else { return }
                Task { await adminRequestVM.fetchMyPendingRequests(force: true) }
            }

        }
        .environment(\.layoutDirection, langManager.layoutDirection)
    }

    /// تغيير الصورة من المعاينة (طلب المالك): أول ٣ تغييرات تُرفع مباشرة،
    /// وبعدها تُرسل اقتراحاً للإدارة — نفس قاعدة شاشة تعديل البيانات.
    /// يرجّع رسالة النتيجة لتُعرض داخل المعاينة.
    @MainActor
    private func changeAvatar(_ image: UIImage, for member: FamilyMember) async -> String {
        await ProfileAvatarChange.run(image, for: member, memberVM: memberVM, adminRequestVM: adminRequestVM).message
    }

    // MARK: - Profile Header — Avatar & Info
    private func profileHeader(user: FamilyMember) -> some View {
        VStack(spacing: 0) {
            // الصورة الشخصية
            ZStack {
                // حلقة خارجية متوهجة
                Circle()
                    .fill(DS.Color.surface)
                    .frame(width: DS.Icon.profileAvatarRing, height: DS.Icon.profileAvatarRing)
                    .dsGlowShadow()
                
                // حلقة بلون واحد (الهوية: بلا تدرّج) — بلون تبويب «حسابي»
                Circle()
                    .stroke(AppSection.profile.ink, lineWidth: DS.Border.widthBold * 2)
                    .frame(width: DS.Icon.profileAvatarRing - DS.Spacing.xs,
                           height: DS.Icon.profileAvatarRing - DS.Spacing.xs)

                // لا صور للإناث (قاعدة المالك ٢٠٢٦-١١-١٧): رمز امرأة محايد بدل الصورة والحرف، بلا معاينة
                if user.isFemale {
                    Circle()
                        .fill(DS.Color.female.opacity(DS.Opacity.tintFill))
                        .frame(width: DS.Icon.profileAvatar, height: DS.Icon.profileAvatar)
                        .overlay(
                            Image(systemName: "figure.stand.dress")
                                .dsGlyph(DS.Glyph.xxl * 2, weight: .regular)
                                .foregroundColor(DS.Color.female)
                        )
                } else if let urlStr = user.avatarUrl, let url = URL(string: urlStr) {
                    CachedAsyncImage(url: url) { img in img.resizable().scaledToFill() }
                    placeholder: { AppSection.profile.ink.opacity(DS.Opacity.tintFill) }
                    .frame(width: DS.Icon.profileAvatar, height: DS.Icon.profileAvatar).clipShape(Circle())
                } else {
                    Circle()
                        .fill(DS.Color.background)
                        .frame(width: DS.Icon.profileAvatar, height: DS.Icon.profileAvatar)
                        .overlay(
                            Text(String(user.firstName.first ?? "P"))
                                .dsFont(.avatarInitial)
                                .foregroundColor(AppSection.profile.ink)
                        )
                }
            }
            // الصورة تقفز للظهور مرة (من ٠٫٥٥ بنابض لطيف، بلا دوران) بعد وصول بطاقة الملف — «تقليل الحركة»: تلاشٍ فقط
            .modifier(DSIconPop(delay: DSMotion.titleDelay, fromAngle: 0))
            .contentShape(Circle())
            .onTapGesture { if !user.isFemale && authVM.memberSees(.profilePhoto) { showAvatarPreview = true } }
            .accessibilityAddTraits(user.isFemale ? [] : .isButton)
            .accessibilityLabel(user.isFemale ? "" : L10n.t("معاينة الصورة", "Preview photo"))
            .accessibilityHidden(user.isFemale)
            .padding(.top, DS.Spacing.xl)
            
            // User Info
            VStack(spacing: DS.Spacing.sm) {
                Button { if authVM.memberSees(.profileEditInfo) { showEditProfile = true } } label: {
                    // سطر واحد إن وسع، وإلا سطران متوازنان (`DSBalanced`) — القلم ملتصق بآخر الاسم
                    let name = user.fullName.isEmpty ? L10n.t("غير معروف", "Unknown") : user.displayFullName
                    ViewThatFits(in: .horizontal) {
                        profileNameLine(name, editable: authVM.memberSees(.profileEditInfo)).lineLimit(1)
                        profileNameLine(DSBalanced.twoLines(name), editable: authVM.memberSees(.profileEditInfo)).lineLimit(2)
                    }
                    .multilineTextAlignment(.center)
                }
                .buttonStyle(DSScaleButtonStyle())
                .accessibilityLabel(L10n.t("تعديل البيانات", "Edit Profile"))
                .dsPageMargin()

                // مستوى الحساب + عدد الأبناء
                HStack(spacing: DS.Spacing.sm) {
                    // الرتبة — كبسولة الحالة المشتركة
                    DSStatusChip(text: user.roleName, icon: "circle.fill", tint: user.roleColor)

                    // عدد الأبناء (شجرة الرجال + شجرة النساء)
                    // الأبناء الذكور لهم نسخة في شجرة النساء — نستثنيها حتى لا يُحسب
                    // الابن مرتين عند الأعضاء المتزوجين (طلب المالك)
                    let totalChildren = memberVM.currentMemberChildren.count + memberVM.currentMemberWomenFamily.filter { $0.role != .child || $0.member.gender != "male" }.count
                    if totalChildren > 0 {
                        DSStatusChip(text: "\(totalChildren) " + L10n.t("من العائلة", "family"),
                                     icon: "person.2.fill", tint: DS.Color.textSecondary)
                            // العدد يتبدّل بلفّة أرقام حين يُضاف فرد — «تقليل الحركة»: مباشرة
                            .contentTransition(.numericText())
                            .animation(reduceMotion ? nil : DS.Anim.smooth, value: totalChildren)
                    }
                }
                // الرتبة وعدد العائلة يصعدان بعد الصورة والاسم — «تقليل الحركة»: تلاشٍ فقط
                .dsEntrance(delay: DSMotion.sectionsAfterHeader, y: DSMotion.footerRise, animation: DSMotion.footer)
            }
            .padding(.top, DS.Spacing.md)
            .padding(.bottom, DS.Spacing.sm)
        }
    }

    /// النص الكبير: من «كبير جداً جداً» (xxLarge) فما فوق
    private var isLargeText: Bool { dynamicTypeSize >= .xxLarge }

    /// عمودان عادةً، وعمود واحد عند النص الكبير حتى لا تُقصّ القيم والأسماء
    private var infoGridColumns: [GridItem] {
        isLargeText ? [GridItem(.flexible())] : [GridItem(.flexible()), GridItem(.flexible())]
    }

    /// شريحة بطرف عنوان البطاقة («مسح رمز»، «رمز العضو»، «ترتيب»، «في الشجرة») — المقاس المصغّر كما كان،
    /// ومساحة الضغط ٤٤ مخفية داخلها. بأحجام النص الخاصة بإمكانية الوصول فقط تصير زرّاً دائرياً بالرمز
    /// وحده (اسمه للقارئ الصوتي) — لا تُقصّ الكلمات (طلب المالك ٢٠٢٦-١١-١٠).
    @ViewBuilder
    private func headerChip(_ title: String, icon: String, tint: Color, isSelected: Bool = false,
                            voiceOver: String? = nil, action: @escaping () -> Void) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            DSHeaderButton(symbol: icon, label: voiceOver ?? title, context: .surface,
                           size: .toolbar, tint: tint, action: action)
        } else {
            DSChipButton(title, icon: icon, tint: tint, isSelected: isSelected, size: .mini, action: action)
                .accessibilityLabel(voiceOver ?? title)
        }
    }

    // MARK: - Personal Info Section
    private func personalInfoSection(user: FamilyMember) -> some View {
        let infoItems = buildInfoItems(user: user)
        let columns = infoGridColumns

        // «معلوماتي» — بطاقة القسم الواحدة، وزرّا الرمز (للقرابة) شريحتان بمقاس «ترتيب» نفسه (طلب المالك ٢٠٢٦-١١-٠٦) بطرف العنوان (طلب المالك ٢٠٢٦-١٠-٠٢)
        return DSFormCard(L10n.t("البيانات الشخصية", "My info"), icon: "person.text.rectangle.fill",
                          color: DS.Color.primary) {
            // كما كانت (dd34de39) — الاسم وحده تغيّر إلى «رمز العضو»؛ بأحجام إمكانية الوصول بالرمز وحده
            if authVM.memberSees(.profileQR) { HStack(spacing: DS.Spacing.sm) {
                headerChip(L10n.t("مسح رمز", "Scan"), icon: "camera.viewfinder", tint: DS.Color.accent,
                           voiceOver: L10n.t("مسح رمز العضو", "Scan member code")) { showQRScanner = true }
                headerChip(L10n.t("رمز العضو", "Member code"), icon: "qrcode", tint: DS.Color.secondary,
                           voiceOver: L10n.t("عرض رمز العضو", "Show member code")) { showQRCode = true }
            } }
        } content: {
            LazyVGrid(columns: columns, spacing: DS.Spacing.md) {
                ForEach(infoItems, id: \.title) { item in
                    // «تعديل بياناتي» / «تغيير الرقم» مطفأة لفئته: الخانة للقراءة فقط
                    if let field = item.editField,
                       authVM.memberSees(field == .phone ? .profileChangePhone : .profileEditInfo) {
                        // الخانة القابلة للتعديل تفتح مربّع التعديل على حقلها (وخصوصيته تحته)
                        Button { openEdit(field) } label: {
                            infoGridCell(icon: item.icon, color: item.color, title: item.title,
                                         value: item.value, editable: true)
                        }
                        .buttonStyle(DSPressStyle())
                        .accessibilityHint(L10n.t("يفتح التعديل", "Opens editing"))
                    } else {
                        infoGridCell(icon: item.icon, color: item.color, title: item.title, value: item.value)
                    }
                }
            }
        }
        .dsPageMargin()
    }

    private struct InfoItem {
        let icon: String
        let color: Color
        let title: String
        let value: String
        /// الحقل في مربّع التعديل — nil = للقراءة فقط (تاريخ الانضمام)
        var editField: ProfileEditField? = nil
    }

    /// الخانة تفتح مربّع حقلها وحده (طلب المالك ٢٠٢٦-١١-١٠)؛ قلم الاسم يفتح «تعديل البيانات» الكامل كما كان
    private func openEdit(_ field: ProfileEditField) { fieldBox = field }

    private func buildInfoItems(user: FamilyMember) -> [InfoItem] {
        var items: [InfoItem] = []

        items.append(InfoItem(
            icon: "phone.fill",
            color: DS.Color.textSecondary,
            title: L10n.t("الهاتف", "Phone"),
            value: user.phoneNumber.flatMap { $0.isEmpty ? nil : KuwaitPhone.display($0) } ?? L10n.t("غير محدد", "N/A"),
            editField: .phone
        ))

        if let birth = user.birthDate, !birth.isEmpty {
            items.append(InfoItem(
                icon: "calendar",
                color: DS.Color.textSecondary,
                title: L10n.t("تاريخ الميلاد", "Birthday"),
                value: DateHelper.displayDate(birth) ?? birth,
                editField: .birth
            ))
        }

        if let married = user.isMarried {
            items.append(InfoItem(
                icon: "heart.fill",
                color: DS.Color.textSecondary,
                title: L10n.t("الحالة الاجتماعية", "Status"),
                value: user.isWomanAccount
                    ? (married ? L10n.t("متزوجة", "Married") : L10n.t("عزباء", "Single"))
                    : (married ? L10n.t("متزوج", "Married") : L10n.t("أعزب", "Single")),
                editField: .marital
            ))
        }

        if let created = user.createdAt, !created.isEmpty {
            items.append(InfoItem(
                icon: "clock.fill",
                color: DS.Color.textSecondary,
                title: L10n.t("تاريخ الانضمام", "Joined"),
                value: formatDateOnly(created)
            ))
        }

        return items
    }

    private func infoGridCell(icon: String, color: Color, title: String, value: String,
                              editable: Bool = false) -> some View {
        HStack(spacing: DS.Spacing.sm) {
            DSStateIcon(icon, tint: color, size: DS.Icon.rowLarge)

            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text(title)
                    .dsFont(.footnote)
                    .foregroundColor(DS.Color.textSecondary)
                    .lineLimit(1)

                Text(value)
                    .dsFont(.chip)
                    .foregroundColor(DS.Color.textPrimary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
            }
        }
        .profileCell()
        // إشارة هادئة بالزاوية أن الخانة تُعدَّل — لا تأخذ من عرض القيمة (الخانة كلها هي الزرّ، أكبر من ٤٤)
        .overlay(alignment: .topTrailing) {
            if editable {
                Image(systemName: "pencil")
                    .dsGlyph(DS.Glyph.xs)
                    .foregroundColor(DS.Color.textTertiary)
                    .padding(DS.Spacing.sm)
                    .accessibilityHidden(true)
            }
        }
    }

    private func formatDateOnly(_ dateString: String) -> String {
        DateHelper.displayDate(dateString) ?? dateString
    }

    // MARK: - موقعي في شجرة النساء (حساب امرأة — دخول النساء ٢٠٢٦-١٠-٢٤)
    // حسابها صفّ في `profiles` مخفيّ بلا أب؛ موقعها عقدتها في `women_members` (`linked_user_id` = معرّفها).
    // روابط «عائلتي» (أم/زوجة/أبناء profiles ودوال `*_self_*`) للرجال — لا تُعرض لها؛ التصحيح بطلب للإدارة.

    private var isWomanAccount: Bool { user?.isWomanAccount ?? false || Self.debugWomanId != nil }

    /// تجربة «موقعي في شجرة النساء» على المحاكي بعقدة حقيقية: DAUGHTER_PROFILE_TEST=<معرّف العقدة> (DEBUG فقط)
    private static let debugWomanId: UUID? = {
        #if DEBUG
        return ProcessInfo.processInfo.environment["DAUGHTER_PROFILE_TEST"].flatMap(UUID.init(uuidString:))
        #else
        return nil
        #endif
    }()

    /// عقدتها في شجرة النساء — من آخر جلب
    private var myWomanNode: FamilyMember? {
        if let id = Self.debugWomanId { return womenRows.first { $0.id == id } }
        guard let me = user, let womanId = WomenStore.womanByLinkedUser[me.id] else { return nil }
        return womenRows.first { $0.id == womanId }
    }

    private func loadWomenPosition() async {
        do {
            womenRows = try await WomenStore.fetch()
        } catch {
            Log.warning("[Women] تعذّر جلب موقع الحساب في شجرة النساء: \(error.localizedDescription)")
        }
        womenLoaded = true
        daughterHiddenSeeded = false   // الحالة من السيرفر من جديد
    }

    /// العين في الخانة: الزوج = `spouse_shown`، الابن = إظهاره/إخفاؤه بعينه (إظهار أول ابن يشغّل «عيالي تحتي»
    /// ويُبقي إخوته كما هم ظاهرين/مخفيين في الخانات) — الحفظ على السيرفر ثم إعادة الجلب
    private func toggleDaughterVisible(_ id: UUID, show: Bool) {
        guard let node = myWomanNode else { return }
        let before = daughterHidden
        if show { daughterHidden.remove(id) } else { daughterHidden.insert(id) }
        guard WomenStore.visibilitySupported else { return }   // قبل الترحيل: عيّنة محلية فقط
        let kids = daughterChildren(node).map(\.id)
        let hidden = daughterHidden
        Task {
            do {
                if id == node.husbandId {
                    try await DaughterFamilyAPI.setVisibility(spouse: show)
                } else if show && !WomenStore.childrenShownIds.contains(node.id) {
                    try await DaughterFamilyAPI.setVisibility(children: true)
                    for k in kids where hidden.contains(k) { try await DaughterFamilyAPI.setChildVisible(k, false) }
                    try await DaughterFamilyAPI.setChildVisible(id, true)
                } else {
                    try await DaughterFamilyAPI.setChildVisible(id, show)
                }
                await loadWomenPosition()
            } catch {
                daughterHidden = before
                Log.warning("[DaughterFamily] toggle: \(error.localizedDescription)")
            }
        }
    }

    private func saveDaughterOrder() {
        let ids = daughterOrder
        guard WomenStore.visibilitySupported else { return }
        Task {
            do { try await DaughterFamilyAPI.reorderChildren(ids); await loadWomenPosition(); daughterOrder = [] }
            catch { Log.warning("[DaughterFamily] reorder: \(error.localizedDescription)") }
        }
    }

    // MARK: - «الخصوصية» — شريحة في رأس «البيانات الشخصية» تفتح مربّع الخصوصية (طلب المالك ٢٠٢٦-١١-١٠:
    // لا تفاصيل خصوصية في الصفحة نفسها؛ كانت بطاقة ثم صفّاً ملخّصاً)

    /// «عائلتي» عند البنت — بنفس شكل «عائلتي» عند الرجال (طلب المالك ٢٠٢٦-١١-٠٩): خانة الأم، خانة الزوج،
    /// ثم الأبناء وخانة «إضافة الأبناء» — كل إضافة اختيارية
    private var womenPositionSection: some View {
        DSFormCard(L10n.t("الأسرة", "My Family"), icon: "person.2.fill", color: DS.Color.textSecondary) {
            if let node = myWomanNode {
                HStack(spacing: DS.Spacing.xs) {
                    if DaughterFamilyAPI.enabled && node.isDeceased != true && daughterChildren(node).count > 1 {
                        headerChip(daughterReordering ? L10n.t("تم", "Done") : L10n.t("ترتيب", "Sort"),
                                   icon: daughterReordering ? "checkmark" : "arrow.up.arrow.down",
                                   tint: daughterReordering ? DS.Color.success : DS.Color.primary,
                                   isSelected: daughterReordering) {
                            if daughterReordering, !daughterOrder.isEmpty { saveDaughterOrder() }
                            withAnimation(DS.Anim.snappy) { daughterReordering.toggle() }
                        }
                    }
                    // «الظهور في الشجرة» للمرأة نفسها (كان في مربّع الخصوصية المحذوف) — مربّع «الخصوصية» الموحّد
                    if DaughterFamilyAPI.enabled {
                        headerChip(L10n.t("الظهور", "Visibility"),
                                   icon: node.isHiddenFromTree == true ? "eye.slash.fill" : "eye.fill",
                                   tint: DS.Color.primary,
                                   voiceOver: L10n.t("الظهور في الشجرة", "Visibility in the tree")) {
                            familyVisibility = FamilyVisibilityTarget(id: node.id, name: "", isHusband: false,
                                                                      hidden: node.isHiddenFromTree == true, isSelf: true)
                        }
                    }
                    headerChip(L10n.t("في الشجرة", "In the tree"), icon: "location.fill",
                               tint: DS.Color.female) { openMyWomenNode() }
                }
            }
        } content: {
            if let node = myWomanNode {
                womenPositionContent(node)
            } else if !womenLoaded {
                DSPageLoader(fillsSpace: false)
                    .padding(.vertical, DS.Spacing.sm)
            } else {
                DSNoteCard(L10n.t("حسابك غير مربوط بشجرة النساء بعد — تربطك الإدارة.",
                                  "Your account isn't linked to the women tree yet — the administration will link you."),
                           icon: "link")
            }
        }
        .dsPageMargin()
        .dsCenterBox(item: $familyVisibility) { target in
            FamilyVisibilityBox(
                title: target.isSelf ? L10n.t("الظهور في شجرة النساء", "Visibility in the women's tree")
                     : target.isHusband ? L10n.t("ظهور الزوج", "Husband's visibility")
                     : L10n.t("ظهور \(target.name)", "\(target.name)'s visibility"),
                subtitle: L10n.t("في شجرة النساء", "In the women's tree"),
                icon: "eye.fill",
                initiallyHidden: target.hidden,
                feminine: target.isSelf,
                shownLine: target.isSelf ? L10n.t("يظهر اسمك في شجرة النساء لأعضاء العائلة.", "Your name is shown in the women's tree.")
                         : L10n.t("يظهر \(target.name) بجانبك في شجرة النساء.", "\(target.name) is shown beside you in the women's tree."),
                hiddenLine: target.isSelf ? L10n.t("لا يظهر اسمك في شجرة النساء لأعضاء العائلة.", "Your name is hidden in the women's tree.")
                          : L10n.t("لا يظهر \(target.name) في شجرة النساء.", "\(target.name) is hidden in the women's tree."),
                onSave: { hidden in
                    if target.isSelf {
                        guard WomenStore.visibilitySupported else { return false }
                        do { try await DaughterFamilyAPI.setVisibility(me: !hidden) } catch { return false }
                        await loadWomenPosition()
                        return true
                    }
                    toggleDaughterVisible(target.id, show: !hidden)   // نفس مسار العين السابق (الزوج/الابن)
                    return true
                })
        }
        .dsCenterBox(item: $daughterBox) { b in
            if let node = myWomanNode {
                switch b {
                case .mother: DaughterMotherBox(node: node, rows: womenRows, onDone: daughterBoxDone)
                case .husband: DaughterHusbandBox(onDone: daughterBoxDone)
                case .child:
                    DaughterChildBox(husbandName: node.husbandId.flatMap { id in
                        memberVM.member(byId: id)?.fullName ?? womenRows.first { $0.id == id }?.fullName
                    }, onDone: daughterBoxDone)
                }
            }
        }
    }

    private func daughterBoxDone() {
        daughterBox = nil
        Task { await loadWomenPosition() }
    }

    private func womenPositionContent(_ node: FamilyMember) -> some View {
        let columns = infoGridColumns
        let byId = Dictionary(womenRows.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let mother = node.motherId.flatMap { byId[$0] }
        let husband = node.husbandId.flatMap { byId[$0] }
        let husbandProfile = node.husbandId.flatMap { memberVM.member(byId: $0) }
        let husbandOutside = node.husbandId.map { WomenStore.outsideFamilyIds.contains($0) } ?? false
        let children = daughterChildren(node)
        let canEdit = DaughterFamilyAPI.enabled && node.isDeceased != true
        // عيالها من زوج من العائلة يظهرون تحت أبيهم دائماً — العين لعيالها من زوج من خارجها فقط
        let kidsToggle = husband == nil || husbandOutside
        // زوجها من خارج العائلة: مفتاحا «إظهار الزوج في الشجرة» و«إظهار الأبناء» تحت خانة الزوج (العيّنة spouse2 القسم ٤)
        // بدل عين الزوج — الحقل نفسه `spouse_shown` عبر `women_family_set_visibility`، فلا مفتاحان للشيء نفسه
        let ownToggles = MotherVisibilityLogic.ownShowsToggles(canEdit: canEdit && WomenStore.visibilitySupported,
                                                                isFemale: node.isFemale, husbandId: node.husbandId,
                                                                outsideIds: WomenStore.outsideFamilyIds)
        seedDaughterHidden(node, husbandOutside: husbandOutside, children: children)
        if daughterReordering && canEdit {
            return AnyView(VStack(spacing: 0) {
                ForEach(Array(children.enumerated()), id: \.element.id) { index, c in
                    if index > 0 { DSDivider() }
                    HStack(spacing: DS.Spacing.md) {
                        reorderIndexBadge(index + 1, color: c.isFemale ? DS.Color.female : DS.Color.male)
                        Text(PersonName.displayFirst(firstName: c.firstName, fullName: c.fullName))
                            .dsFont(.rowTitle).foregroundColor(DS.Color.textPrimary).lineLimit(1)
                        Spacer()
                        reorderArrows(canUp: index > 0, canDown: index < children.count - 1,
                                      up: { moveDaughterChild(children, index, by: -1) },
                                      down: { moveDaughterChild(children, index, by: 1) })
                    }
                    .padding(.vertical, DS.Spacing.xs)
                }
            }
            .padding(.vertical, DS.Spacing.xs))
        }
        return AnyView(VStack(spacing: DS.Spacing.sm) {
            LazyVGrid(columns: columns, spacing: DS.Spacing.md) {
                if let mother {
                    // الأم تظهر دائماً — بلا إخفاء؛ بلا حساب وزوجها من خارج العائلة ← مربّع «الأم» بمفتاحي الظهور
                    if let mid = MotherVisibilityTarget.motherId(fatherId: node.fatherId, motherId: mother.id) {
                        Button { motherVisibilityBox = MotherVisibilityItem(id: mid, name: mother.fullName.isEmpty ? mother.firstName : mother.fullName) } label: {
                            daughterFamilyCell(mother, role: L10n.t("الأم", "Mother"))
                        }
                        .buttonStyle(DSPressStyle())
                        .accessibilityHint(L10n.t("الظهور في شجرة النساء", "Shown in the women's tree"))
                    } else {
                        daughterFamilyCell(mother, role: L10n.t("الأم", "Mother"))
                    }
                } else if canEdit {
                    addFamilyActionCell(title: L10n.t("إضافة الأم", "Add Mother"), icon: "person.fill",
                                        color: DS.Color.accent) { daughterBox = .mother }
                }
                if let husband {
                    Button { if let p = husbandProfile { relativeDetails = p } } label: {
                        daughterFamilyCell(husbandProfile ?? husband, role: L10n.t("الزوج", "Husband"),
                                           canToggle: canEdit && !ownToggles, toggleId: husband.id)
                    }
                    .buttonStyle(DSPressStyle())
                    .disabled(husbandProfile == nil)
                } else if canEdit {
                    addFamilyActionCell(title: L10n.t("إضافة الزوج", "Add Husband"), icon: "heart.fill",
                                        color: DS.Color.male) { daughterBox = .husband }
                }
            }
            if ownToggles {
                WomanVisibilityAdminSection(womanId: node.id, mode: .own) { await loadWomenPosition() }
                    .id(womenStoreTick)
            }
            if !children.isEmpty || (canEdit && (husband == nil || husbandOutside)) {
                Divider().padding(.vertical, DS.Spacing.xxs)
                LazyVGrid(columns: columns, spacing: DS.Spacing.md) {
                    ForEach(children, id: \.id) { c in
                        if let p = c.isFemale ? nil : memberVM.member(byId: c.id) {
                            Button { relativeDetails = p } label: { daughterFamilyCell(c, role: nil, canToggle: canEdit && kidsToggle) }
                                .buttonStyle(DSPressStyle())
                        } else {
                            daughterFamilyCell(c, role: nil, canToggle: canEdit && kidsToggle)
                        }
                    }
                    // زوجها من العائلة: أبناؤها في شجرة العائلة تحت أبيهم — بلا إضافة هنا
                    if canEdit && (husband == nil || husbandOutside) {
                        addFamilyActionCell(title: L10n.t("إضافة الأبناء", "Add Children"), icon: "plus",
                                            color: DS.Color.primary) { daughterBox = .child }
                    }
                }
            }
        })
    }

    /// خانة فرد بنفس شكل خانات «عائلتي» (صورة/أيقونة + الاسم الأول + الدور)
    private func daughterFamilyCell(_ m: FamilyMember, role: String?, canToggle: Bool = false,
                                    toggleId: UUID? = nil) -> some View {
        let id = toggleId ?? m.id
        let shown = !daughterHidden.contains(id)
        return HStack(spacing: DS.Spacing.sm) {
            Group {
                if let urlStr = m.avatarUrl ?? m.photoURL, let url = URL(string: urlStr) {
                    CachedAsyncImage(url: url) { img in img.resizable().scaledToFill() } placeholder: { womanAvatarFallback }
                } else {
                    womanAvatarFallback
                }
            }
            .frame(width: DS.Icon.rowLarge, height: DS.Icon.rowLarge)
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(AppSection.profile.ink.opacity(DS.Opacity.tintStroke), lineWidth: DS.Border.width))
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                // الاسم كامل، ثم الدور سطراً، ثم الحالة كبسولة ملوّنة (اختيار المالك «ب» ٢٠٢٦-١١-٠٩)
                let status = canToggle
                    ? (shown ? (m.isFemale ? L10n.t("ظاهرة في الشجرة", "Shown in the tree") : L10n.t("ظاهر في الشجرة", "Shown in the tree"))
                             : (m.isFemale ? L10n.t("مخفية من الشجرة", "Hidden from the tree") : L10n.t("مخفي من الشجرة", "Hidden from the tree")))
                    : nil
                let statusColor = shown ? DS.Color.success : DS.Color.textTertiary
                let name = PersonName.displayFirst(firstName: m.firstName, fullName: m.fullName)
                Text(name).dsFont(.chip).foregroundColor(DS.Color.textPrimary)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                if let role { Text(role).dsFont(.caption).foregroundColor(DS.Color.textSecondary) }
                if let status {
                    Text(status).dsFont(.micro).foregroundColor(statusColor)
                        .padding(.horizontal, DS.Spacing.xsm).padding(.vertical, DS.Spacing.xxs)
                        .lineLimit(1).minimumScaleFactor(0.5)
                        .background(Capsule().fill(statusColor.opacity(DS.Opacity.tintFill)))
                }
                if m.isDeceased == true {
                    DSStatusChip(text: m.isFemale ? L10n.t("متوفية", "Deceased") : L10n.t("متوفى", "Deceased"),
                                 tint: DS.Color.error, size: .mini)
                        .fixedSize()
                }
            }
            Spacer(minLength: 0)
            // إظهار/إخفاء من الخانة نفسها
            if canToggle {
                Button {
                    // مربّع «الخصوصية» بدل التبديل الفوري (نفس تصميم مربّعات الحقول)
                    familyVisibility = FamilyVisibilityTarget(id: id, name: m.firstName.isEmpty ? m.fullName : m.firstName,
                                                              isHusband: id == myWomanNode?.husbandId, hidden: !shown)
                } label: {
                    Image(systemName: shown ? "eye.fill" : "eye.slash.fill")
                        .dsGlyph(DS.Glyph.md)
                        .foregroundColor(shown ? DS.Color.success : DS.Color.textTertiary)
                        .dsTapArea(width: DS.Icon.tapTarget, height: DS.Icon.tapTarget)
                }
                .buttonStyle(DSPressStyle())
                .accessibilityLabel(L10n.t("الظهور في الشجرة", "Visibility in the tree"))
                .accessibilityValue(shown ? L10n.t("ظاهر", "Shown") : L10n.t("مخفي", "Hidden"))
            }
        }
        .profileCell()
    }

    /// أبناؤها بترتيبها المحلي (وضع «ترتيب») ثم ترتيب الشجرة
    private func daughterChildren(_ node: FamilyMember) -> [FamilyMember] {
        let kids = womenRows
            .filter { $0.id != node.id && ($0.motherId == node.id || $0.fatherId == node.id) }
            .sorted { $0.sortOrder < $1.sortOrder }
        guard !daughterOrder.isEmpty else { return kids }
        let rank = Dictionary(daughterOrder.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        return kids.sorted { (rank[$0.id] ?? Int.max) < (rank[$1.id] ?? Int.max) }
    }

    private func moveDaughterChild(_ list: [FamilyMember], _ index: Int, by step: Int) {
        var ids = list.map(\.id)
        let target = index + step
        guard ids.indices.contains(target) else { return }
        ids.swapAt(index, target)
        withAnimation(DS.Anim.snappy) { daughterOrder = ids }
    }

    /// الأصل: الزوج مخفي (إلا من خارج العائلة الظاهر اليوم)، والأبناء مع الزوج، والأم ظاهرة
    private func seedDaughterHidden(_ node: FamilyMember, husbandOutside: Bool, children: [FamilyMember]) {
        guard !daughterHiddenSeeded else { return }
        DispatchQueue.main.async {
            guard !daughterHiddenSeeded else { return }
            daughterHiddenSeeded = true
            if WomenStore.visibilitySupported {
                // اختيارها المحفوظ على السيرفر (الافتراضي مخفي)
                var h = Set<UUID>()
                if let hid = node.husbandId, !WomenStore.spouseShownIds.contains(node.id) { h.insert(hid) }
                let kidsOn = WomenStore.childrenShownIds.contains(node.id)
                for c in children where !kidsOn || WomenStore.hiddenChildIds.contains(c.id) { h.insert(c.id) }
                daughterHidden = h
            } else if let h = node.husbandId, !husbandOutside {
                daughterHidden.insert(h)
                children.forEach { daughterHidden.insert($0.id) }
            }
        }
    }

    /// صفّ قرابة — يفتح تفاصيل العضو إن كان من شجرة الرجال
    @ViewBuilder
    private func womanRelationRow(icon: String, tint: Color, title: String, name: String,
                                  open member: FamilyMember?) -> some View {
        if let member {
            Button { relativeDetails = member } label: {
                DSRow(icon: icon, tint: tint, title: title, subtitle: name) { DSChevron() }
            }
            .buttonStyle(DSPressStyle())
        } else {
            DSRow(icon: icon, tint: tint, title: title, subtitle: name)
        }
    }

    /// تبويب الشجرة ← النساء متمركزة على عقدتها (`WomenClassicTreeView.autoLocate`)
    private func openMyWomenNode() {
        TreeTabContainer.openWomenOnAppear = true
        NotificationCenter.default.post(name: .openWomenTree, object: nil)
    }

    // MARK: - Children Section
    /// يمكن ترتيب الأبناء (شجرة الرجال — profiles) لأي عضو لعائلته نفسه.
    private var canReorderSons: Bool { memberVM.currentMemberChildren.count > 1 }
    /// ترتيب البنات (شجرة النساء — women_members) مقيّد على الإدارة حسب RLS.
    private var canReorderDaughters: Bool { womenChildrenList.count > 1 }   // self-service عبر RPC مقيّد على النفس
    /// هل يوجد ما يمكن لهذا العضو ترتيبه فعلاً؟ (يتحكم بظهور زر «ترتيب» ووضع الترتيب)
    private var canReorderChildren: Bool { canReorderSons || canReorderDaughters }

    private var serverSonsSection: some View {
        // «عائلتي» — بطاقة القسم الواحدة، و«ترتيب/تم» شريحة بطرف العنوان
        DSFormCard(L10n.t("الأسرة", "My Family"), icon: "person.2.fill", color: DS.Color.textSecondary) {
            if canReorderChildren {
                headerChip(isReorderingChildren ? L10n.t("تم", "Done") : L10n.t("ترتيب", "Sort"),
                           icon: isReorderingChildren ? "checkmark" : "arrow.up.arrow.down",
                           tint: isReorderingChildren ? DS.Color.success : DS.Color.primary,
                           isSelected: isReorderingChildren) {
                    withAnimation(DS.Anim.snappy) {
                        isReorderingChildren.toggle()
                    }
                }
            }
        } content: {
            if isLoadingChildren && memberVM.currentMemberChildren.isEmpty {
                // التحميل الواحد: مجسّم القسم يتنفّس (بدل صفوف الهيكل الرمادية)
                DSPageLoader(fillsSpace: false)
                    .padding(.vertical, DS.Spacing.sm)
                    .transition(.opacity)
            } else if isReorderingChildren && canReorderChildren {
                // وضع ترتيب موحّد — الأبناء (وللإدارة: البنات أيضاً) في قائمة واحدة
                childrenReorderView
            } else {
                // الوضع العادي — شبكة قابلة للنقر للتعديل
                childrenGridView
                    .transition(.opacity)
            }
        }
        .animation(DS.Anim.medium, value: isLoadingChildren)
        .dsPageMargin()
        // ابن البنت: شجرة النساء لا تُجلب لحساب الرجل — جلب واحد لمعرفة إن كانت أمّه بلا حساب (مفتاحا الظهور)
        .task(id: memberVM.currentMemberWomenPlace?.id) {
            guard memberVM.currentMemberWomenPlace != nil, WomenStore.cache.isEmpty else { return }
            _ = try? await WomenStore.fetch()
            womenStoreTick += 1
        }
    }

    // MARK: - Grid View (الوضع العادي)
    /// خلية إجراء إضافة (زوجة/أم) بنفس شكل خلية «إضافة ابن».
    private func addFamilyActionCell(title: String, icon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: DS.Spacing.sm) {
                DSStateIcon(icon, tint: color, size: DS.Icon.rowLarge)
                    .accessibilityHidden(true)   // زخرفة — العنوان يكفي للقارئ الصوتي
                Text(title).dsFont(.chip).foregroundColor(color.dsReadableGlyph)
                    // سطران مع الخط الكبير بدل «…» (مقاسات Apple، ٢٠٢٦-١٠-٠٨)
                    .lineLimit(2).minimumScaleFactor(0.85).fixedSize(horizontal: false, vertical: true)
            }
            // خانة إضافة: صندوق الصفوف بإطار متقطّع بلونها (نفس خانات «+» المشتركة)
            .profileCell(dashed: color)
        }
        .buttonStyle(DSPressStyle())   // ضغطة ناعمة موحّدة (كانت بلا أي إحساس بالضغط)
    }

    /// خلية فرد عائلة (أم/زوجة/ابنة) — قابلة للنقر لأي عضو لإدارة عائلته نفسه.
    /// إجراءات الإضافة/الإزالة داخل الورقة مقيّدة على النفس (RPCs)، والتعديل المباشر
    /// يظهر خطأً واضحاً إن رفضته RLS — لا صمت.
    private func familyMemberButton(_ entry: WomenFamilyEntry) -> some View {
        Button { editingFamilyMember = entry } label: { womanFamilyGridCell(entry: entry) }
            .buttonStyle(DSPressStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(familyMemberAccessibilityLabel(entry))
            .accessibilityHint(L10n.t("تعديل", "Edit"))
    }

    private func womenTreeMotherName(_ m: WomanMember) -> String { m.fullName.isEmpty ? m.firstName : m.fullName }

    /// «الأم: سهيلة علي موسى …» — أمّ ابن البنت من عقدته في شجرة النساء؛ أمّه بلا حساب ← تفتح مربّع «الأم» بمفتاحي الظهور (M1)
    private func womenTreeMotherLine(_ mother: WomanMember) -> some View {
        let name = mother.fullName.isEmpty ? mother.firstName : mother.fullName
        return HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.sm) {
            Image(systemName: "person.fill")
                .dsGlyph(DS.Glyph.md, weight: .semibold)
                .foregroundColor(DS.Color.female)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text(L10n.t("الأم", "Mother"))
                    .dsFont(.footnote)
                    .foregroundColor(DS.Color.textSecondary)
                Text(name)
                    .dsFont(.rowTitle)
                    .foregroundColor(DS.Color.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .blur(radius: womenRevealed ? 0 : 5)   // ستر أسماء النساء كبقية الخانات
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            if mother.isDeceased {
                DSStatusChip(text: L10n.t("متوفاة", "Deceased"), tint: DS.Color.deceased, size: .mini)
            }
        }
        .profileCell()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.t("الأم: ", "Mother: ") + name
                            + (mother.isDeceased ? L10n.t("، متوفاة", ", deceased") : ""))
    }

    /// «من أين الزوجة؟» + الإضافة بالاسم في مربّع عند الخانة نفسها (طلب المالك)
    private func wifeSourcePopover<V: View>(_ anchor: V, editing wife: WomenFamilyEntry? = nil) -> some View {
        // مربّع بالمنتصف كبقية المربّعات (كان منبثقاً بسهم عند الخانة)
        anchor.dsCenterBox(isPresented: $showWifeSource) {
            WifeSourceCard(
                onFamily: {
                    showWifeSource = false
                    // المربّع يُفتح فوراً ويحمّل بداخله
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { showWifeFamily = true }
                },
                onAdd: { name, hidden in
                    let ok = await memberVM.addSelfWife(name: name, hidden: hidden)
                    if ok {
                        showWifeSource = false
                        if memberVM.lastSelfRelativeAwaitingApproval {
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                                treeDaughterDoneMessage = WomenStore.sentForApprovalMessage
                            }
                        }
                        return nil
                    }
                    return memberVM.errorMessage ?? L10n.t("تعذّرت الإضافة.", "Couldn't add.")
                },
                onCancel: { showWifeSource = false },
                onEdit: wife.map { w in {
                    showWifeSource = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { editingFamilyMember = w }
                } },
                existingName: wife.flatMap { $0.member.firstName.isEmpty ? nil : $0.member.firstName }
            )
        }
    }

    /// القارئ الصوتي: الاسم + الدور (أم/زوجة) + «متوفى» — نفس ما تعرضه الخلية
    private func familyMemberAccessibilityLabel(_ entry: WomenFamilyEntry) -> String {
        var parts = [entry.member.firstName.isEmpty ? L10n.t("فرد", "Member") : entry.member.firstName]
        if entry.role != .child { parts.append(L10n.t(entry.role.label, entry.role.labelEn)) }
        if entry.member.isDeceased { parts.append(L10n.t("متوفى", "deceased")) }
        if entry.member.isHiddenFromTree { parts.append(L10n.t("مخفية من شجرة النساء", "hidden from the women's tree")) }
        return parts.joined(separator: L10n.t("، ", ", "))
    }

    private var childrenGridView: some View {
        let columns = infoGridColumns
        let parents = memberVM.currentMemberWomenFamily.filter { $0.role == .mother || $0.role == .wife }
        let womenKids = womenOnlyChildren
        let motherEntry = parents.first { $0.role == .mother }
        let wifeEntries = parents.filter { $0.role == .wife }
        // صف الأم يظهر لكل عضو، والزوجة لمن له أسرة — الإضافة/الاختيار مقيّدة على النفس.
        let showParents = true
        // ابن البنت (ومن مكانه في شجرة النساء، M1): أمّه من عقدته هناك — سطر للقراءة باسمها كاملاً، بلا «إضافة»
        // ولا تعديل (دوال «أمّي» تكتب `profiles.mother_id` الذي لا يحمل أمّاً من شجرة النساء)
        let womenTreeMother = memberVM.currentMemberWomenPlace != nil ? motherEntry : nil
        return VStack(spacing: DS.Spacing.sm) {
            if let womenTreeMother {
                let _ = womenStoreTick
                if let mid = MotherVisibilityTarget.motherId(fatherId: memberVM.currentMemberWomenPlace?.parentId,
                                                             motherId: womenTreeMother.member.id) {
                    Button { motherVisibilityBox = MotherVisibilityItem(id: mid, name: womenTreeMotherName(womenTreeMother.member)) } label: {
                        womenTreeMotherLine(womenTreeMother.member)
                    }
                    .buttonStyle(DSPressStyle())
                    .accessibilityHint(L10n.t("الظهور في شجرة النساء", "Shown in the women's tree"))
                } else {
                    womenTreeMotherLine(womenTreeMother.member)
                }
            }
            // ═══ الأم / الزوجة — أماكن ثابتة (البطاقة أو زر الإضافة/الاختيار) ═══
            if showParents {
                LazyVGrid(columns: columns, spacing: DS.Spacing.md) {
                    // خانة الأم (ثابتة أولاً)
                    if womenTreeMother != nil {
                        // سطرها فوق الشبكة
                    } else if let motherEntry {
                        familyMemberButton(motherEntry)
                    } else {
                        // إضافة/اختيار الأم متاحة لأي عضو (set_self_mother/add_self_mother مقيّدة على النفس)
                        addFamilyActionCell(title: L10n.t("إضافة الأم أو اختيارها", "Add/Pick Mother"),
                                            icon: "person.fill", color: DS.Color.accent) {
                            // ابن البنت (عينة «٢ و٣»، ٢٠٢٦-١١-٢٥): حسابه لم يكتمل ← «أكمل حسابك» نفسها (أمه تُختار هناك)؛
                            // اكتمل ولا أم ← مربّع «أمك من العائلة» مباشرة بلا خيارات (زوجات الأب وخارج العائلة لا تخصّه)
                            if LineageGateStore.shared.isRestricted {
                                LineageGateStore.shared.openPage()
                            } else if let me = user, DaughterSonsIndex.shared.contains(me.id) {
                                showMotherFamily = true
                            } else {
                                Task { fatherWives = await memberVM.fetchFatherWives(); showMotherOptions = true }
                            }
                        }
                        // الاختيار/الإضافة في مربّع عند الخانة نفسها (طلب المالك)
                        .dsCenterBox(isPresented: $showMotherOptions) {
                            MotherPickCard(
                                wives: fatherWives,
                                onPick: { id in
                                    showMotherOptions = false
                                    Task { await memberVM.setSelfMother(motherId: id) }
                                },
                                onAdd: { name in
                                    showMotherOptions = false
                                    Task {
                                        let ok = await memberVM.addSelfMother(name: name)
                                        if ok && memberVM.lastSelfRelativeAwaitingApproval {
                                            treeDaughterDoneMessage = WomenStore.sentForApprovalMessage
                                        }
                                    }
                                },
                                onTree: {
                                    showMotherOptions = false
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { showMotherFamily = true }
                                },
                                onCancel: { showMotherOptions = false }
                            )
                        }
                    }
                    // خانة الزوجة (ثابتة بعد الأم) — آخر زوجة تفتح مربّع «إضافة زوجة» وفيه «تعديل» زوجتك
                    // (طلب المالك ٢٠٢٦-١٠-٢٨: «زوجة أخرى» بلا خانة مستقلة ولا «+»)
                    ForEach(wifeEntries) { entry in
                        if hasOwnFamily && entry.id == wifeEntries.last?.id {
                            wifeSourcePopover(
                                Button { showWifeSource = true } label: { womanFamilyGridCell(entry: entry) }
                                    .buttonStyle(DSPressStyle())
                                    .accessibilityElement(children: .ignore)
                                    .accessibilityLabel(familyMemberAccessibilityLabel(entry)),
                                editing: entry)
                        } else {
                            familyMemberButton(entry)
                        }
                    }
                    // إضافة الزوجة الأولى لمن له أسرة — اختياري لا إجبار
                    if hasOwnFamily && wifeEntries.isEmpty {
                        wifeSourcePopover(addFamilyActionCell(title: L10n.t("إضافة زوجة", "Add Wife"),
                                                              icon: "heart.fill", color: DS.Color.neonPink) {
                            showWifeSource = true
                        })
                    }
                    // الأخت لا تظهر ولا تُضاف من «حسابي» — من الشجرة فقط، تحت الأب (طلب المالك ٢٠٢٦-١٠-٢٤)
                }
                DSDivider()
            }

            // ═══ الأبناء ═══
            LazyVGrid(columns: columns, spacing: DS.Spacing.md) {
                // الأبناء ثم البنات يصعدون تباعاً بعد وصول «الأسرة» (مرة مع ظهور الصفحة؛ الخانة المبنية لاحقاً
                // تظهر مباشرة) — «تقليل الحركة»: تلاشٍ فقط
                let sons = memberVM.currentMemberChildren
                ForEach(Array(sons.enumerated()), id: \.element.id) { index, son in
                    Button { editingChild = son } label: { childGridCell(son: son) }
                        .buttonStyle(DSPressStyle())
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel((son.firstName.isEmpty ? L10n.t("ابن بدون اسم", "Unnamed child") : son.firstName)
                                            + ((son.isDeceased ?? false) ? L10n.t("، متوفى", ", deceased") : ""))
                        .accessibilityHint(L10n.t("تعديل", "Edit"))
                        .dsStaggerWhen(Self.childStaggerFirst + index, active: appeared)
                }
                // البنات — قابلة للنقر للتعديل لأي عضو؛ الترتيب انتقل للوضع الموحّد.
                ForEach(Array(womenKids.enumerated()), id: \.element.id) { index, entry in
                    familyMemberButton(entry)
                        .dsStaggerWhen(Self.childStaggerFirst + sons.count + index, active: appeared)
                }
                // إضافة ابن — نفس خانة الإضافة (لمن له أسرة)
                if hasOwnFamily {
                    addFamilyActionCell(title: L10n.t("إضافة الأبناء", "Add children"), icon: "plus",
                                        color: AppSection.profile.ink) { showAddChild = true }
                }
            }
        }
    }

    /// أول خانة أبناء تدخل بعد بطاقة «الأسرة» نفسها (`dsCardCascade(4)` ≈ ٠٫٢٤ ث)
    private static let childStaggerFirst = 4

    private func childGridCell(son: FamilyMember) -> some View {
        let info = childIconInfo(for: son)

        return HStack(spacing: DS.Spacing.sm) {
            childAvatarView(for: son, iconFont: DS.Glyph.lg, size: DS.Icon.rowLarge)

            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text(son.firstName.isEmpty ? L10n.t("الاسم", "Name") : son.firstName)
                    .dsFont(.chip)
                    .foregroundColor(DS.Color.textPrimary)
                    .lineLimit(isLargeText ? 2 : 1)

                if son.isDeceased ?? false {
                    DSStatusChip(text: L10n.t("متوفى", "Deceased"), tint: info.color, size: .mini)
                }
                // «طلب حذف من الشجرة» معلّق عليه (§9)
                if SelfRemovalText.isPending(son.id, in: adminRequestVM.myPendingRequests) {
                    DSStatusChip(text: SelfRemovalText.pendingChip, tint: DS.Color.slate, size: .mini)
                }
            }
        }
        .profileCell()
    }

    /// أبناء شجرة النساء بالترتيب الحالي (للترتيب).
    private var womenChildrenList: [WomanMember] {
        womenOnlyChildren.map { $0.member }
    }

    /// أبناء شجرة النساء بدون الأبناء الذكور المنسوخين لها بنفس المعرّف — كان الابن يظهر مرتين
    /// في «عائلتي» و«ترتيب» (مرة من الأبناء ومرة من شجرة النساء). طلب المالك ٢٠٢٦-١٠-١٥.
    /// والابن المنسوخ يُستبعد بجنسه أيضاً — لو لم تُحدَّث قائمة الأبناء بعد إضافته كان يظهر كابنة،
    /// وحذفه من هناك يحذف النسخة فقط ويبقى الابن (طلب المالك ٢٠٢٦-١٠-١٥ «علي حذفته ليش موجود»).
    private var womenOnlyChildren: [WomenFamilyEntry] {
        let sonIds = Set(memberVM.currentMemberChildren.map(\.id))
        return memberVM.currentMemberWomenFamily.filter {
            $0.role == .child && !sonIds.contains($0.member.id) && $0.member.gender != "male"
        }
    }

    /// نقل ابن/ابنة أعلى/أسفل في الترتيب.
    private func moveWomanChild(_ child: WomanMember, up: Bool) {
        var list = womenChildrenList
        guard let idx = list.firstIndex(where: { $0.id == child.id }) else { return }
        let target = up ? idx - 1 : idx + 1
        guard target >= 0, target < list.count else { return }
        list.swapAt(idx, target)
        Task { await memberVM.reorderSelfWomenChildren(list.map { $0.id }) }
    }

    // خلية فرد «عائلتي» — بنفس شكل خلايا الأبناء القديمة (صورة + اسم)، دور رمادي خفيف.
    private func womanFamilyGridCell(entry: WomenFamilyEntry) -> some View {
        let woman = entry.member
        return HStack(spacing: DS.Spacing.sm) {
            Group {
                if let urlStr = woman.displayImageUrl, let url = URL(string: urlStr) {
                    CachedAsyncImage(url: url) { img in
                        img.resizable().scaledToFill()
                    } placeholder: { womanAvatarFallback }
                } else {
                    womanAvatarFallback
                }
            }
            .frame(width: DS.Icon.rowLarge, height: DS.Icon.rowLarge)
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(AppSection.profile.ink.opacity(DS.Opacity.tintStroke), lineWidth: DS.Border.width))

            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                // الاسم وحده هو المستور — الصورة والدور يبقيان ظاهرين
                Text(woman.firstName.isEmpty ? L10n.t("الاسم", "Name") : woman.firstName)
                    .dsFont(.chip)
                    .foregroundColor(DS.Color.textPrimary)
                    .lineLimit(isLargeText ? 2 : 1)
                    .blur(radius: womenRevealed ? 0 : 5)

                HStack(spacing: DS.Spacing.xs) {
                    // الدور (زوجة/أم) — يُخفى للأبناء
                    if entry.role != .child {
                        Text(L10n.t(entry.role.label, entry.role.labelEn))
                            .dsFont(.footnote)
                            .foregroundColor(DS.Color.textSecondary)
                            .lineLimit(1)
                    }
                    if woman.isDeceased {
                        DSStatusChip(text: L10n.t("متوفى", "Deceased"), tint: DS.Color.error, size: .mini)
                    }
                    // مخفية من شجرة النساء (من «تعديل الملف الشخصي» أو مربّع الزوجة)
                    if woman.isHiddenFromTree {
                        DSStatusChip(text: L10n.t("مخفية", "Hidden"), tint: DS.Color.slate, size: .mini)
                    }
                    // «طلب حذف من الشجرة» معلّق عليها (§9)
                    if SelfRemovalText.isPending(woman.id, in: adminRequestVM.myPendingRequests) {
                        DSStatusChip(text: SelfRemovalText.pendingChip, tint: DS.Color.slate, size: .mini)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .profileCell()
    }

    private var womanAvatarFallback: some View {
        ZStack {
            AppSection.profile.ink.opacity(DS.Opacity.tintFillSoft)
            Image(systemName: "person.fill")
                .dsGlyph(DS.Glyph.lg)
                .foregroundColor(AppSection.profile.ink)
        }
    }

    // MARK: - Reorder View (وضع ترتيب موحّد — الأبناء + البنات)
    /// قائمة ترتيب واحدة تجمع الأبناء (شجرة الرجال) والبنات (شجرة النساء، للإدارة)
    /// بنفس عناصر التحكم. كل فئة تحفظ ترتيبها في جدولها عبر دوال الـ repo القائمة.
    private var childrenReorderView: some View {
        let sons = memberVM.currentMemberChildren
        // البنات تظهر في وضع الترتيب فقط لمن يملك صلاحية حفظ ترتيبها (RLS إدارية).
        let daughters = canReorderDaughters ? womenChildrenList : []
        return VStack(spacing: 0) {
            ForEach(Array(sons.enumerated()), id: \.element.id) { index, son in
                if index > 0 { DSDivider() }
                sonReorderRow(son, index: index, total: sons.count)
            }
            if !sons.isEmpty && !daughters.isEmpty { DSDivider() }
            ForEach(Array(daughters.enumerated()), id: \.element.id) { index, daughter in
                if index > 0 { DSDivider() }
                daughterReorderRow(daughter, index: index, total: daughters.count)
            }
        }
        .padding(.vertical, DS.Spacing.xs)
        // «تقليل الحركة»: تلاشٍ فقط بدل الانزلاق من الأعلى
        .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
    }

    /// صف ترتيب ابن (شجرة الرجال — يحفظ في profiles.sort_order).
    private func sonReorderRow(_ son: FamilyMember, index: Int, total: Int) -> some View {
        let info = childIconInfo(for: son)
        return HStack(spacing: DS.Spacing.md) {
            reorderIndexBadge(index + 1, color: info.color)
            childAvatarView(for: son, iconFont: DS.Glyph.md, size: DS.Icon.avatar)
            Text(son.firstName.isEmpty ? L10n.t("الاسم", "Name") : son.firstName)
                .dsFont(.rowTitle)
                .foregroundColor(DS.Color.textPrimary)
                .lineLimit(1)
            Spacer()
            reorderArrows(
                canUp: index > 0,
                canDown: index < total - 1,
                up: {
                    var r = memberVM.currentMemberChildren
                    r.swapAt(index, index - 1)
                    Task { await memberVM.reorderChildren(r) }
                },
                down: {
                    var r = memberVM.currentMemberChildren
                    r.swapAt(index, index + 1)
                    Task { await memberVM.reorderChildren(r) }
                }
            )
        }
        .dsPageMargin()
        .padding(.vertical, DS.Spacing.xs)
    }

    /// صف ترتيب ابنة (شجرة النساء — يحفظ في women_members.sort_order).
    private func daughterReorderRow(_ daughter: WomanMember, index: Int, total: Int) -> some View {
        let color = daughter.isDeceased ? DS.Color.error : DS.Color.neonPink
        return HStack(spacing: DS.Spacing.md) {
            reorderIndexBadge(index + 1, color: color)
            womanReorderAvatar(daughter)
            Text(daughter.firstName.isEmpty ? L10n.t("الاسم", "Name") : daughter.firstName)
                .dsFont(.rowTitle)
                .foregroundColor(DS.Color.textPrimary)
                .lineLimit(1)
            Spacer()
            reorderArrows(
                canUp: index > 0,
                canDown: index < total - 1,
                up: { moveWomanChild(daughter, up: true) },
                down: { moveWomanChild(daughter, up: false) }
            )
        }
        .dsPageMargin()
        .padding(.vertical, DS.Spacing.xs)
    }

    /// شارة رقم الترتيب.
    private func reorderIndexBadge(_ number: Int, color: Color) -> some View {
        Text("\(number)")
            .dsFont(.chip)
            .foregroundColor(DS.Color.readableText(on: color))
            .frame(width: DS.Icon.orderBadge, height: DS.Icon.orderBadge)
            .background(color)
            .clipShape(Circle())
    }

    /// صورة مصغّرة لابنة شجرة النساء (لصف الترتيب).
    private func womanReorderAvatar(_ woman: WomanMember) -> some View {
        Group {
            if let urlStr = woman.displayImageUrl, let url = URL(string: urlStr) {
                CachedAsyncImage(url: url) { img in img.resizable().scaledToFill() }
                placeholder: { womanAvatarFallback }
            } else {
                womanAvatarFallback
            }
        }
        .frame(width: DS.Icon.avatar, height: DS.Icon.avatar)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(AppSection.profile.ink.opacity(DS.Opacity.tintStroke), lineWidth: DS.Border.width))
    }

    /// أسهم أعلى/أسفل موحّدة (≥44pt) مع تسميات وصول — تُستخدم للأبناء والبنات.
    private func reorderArrows(canUp: Bool, canDown: Bool,
                               up: @escaping () -> Void, down: @escaping () -> Void) -> some View {
        VStack(spacing: DS.Spacing.xs) {
            Button(action: up) {
                Image(systemName: "chevron.up")
                    .dsGlyph(DS.Glyph.md)
                    .foregroundColor(canUp ? AppSection.profile.ink : DS.Color.textTertiary.opacity(DS.Opacity.divider))
                    .frame(width: DS.Icon.tapTarget, height: DS.Icon.tapTarget)
                    .contentShape(Rectangle())
            }
            .disabled(!canUp)
            .accessibilityLabel(L10n.t("نقل لأعلى", "Move up"))

            Button(action: down) {
                Image(systemName: "chevron.down")
                    .dsGlyph(DS.Glyph.md)
                    .foregroundColor(canDown ? AppSection.profile.ink : DS.Color.textTertiary.opacity(DS.Opacity.divider))
                    .frame(width: DS.Icon.tapTarget, height: DS.Icon.tapTarget)
                    .contentShape(Rectangle())
            }
            .disabled(!canDown)
            .accessibilityLabel(L10n.t("نقل لأسفل", "Move down"))
        }
    }

    // MARK: - Helpers

    /// Derives the SF Symbol name and accent color for a child member.
    private func childIconInfo(for member: FamilyMember) -> (name: String, color: Color) {
        let isDeceased = member.isDeceased ?? false
        let isFemale = member.gender?.lowercased() == "female"
        let iconName: String = {
            if isDeceased { return "person.fill.xmark" }
            return isFemale ? "figure.stand.dress" : "person.fill"
        }()
        let iconColor = isDeceased ? DS.Color.error : (isFemale ? DS.Color.neonPink : DS.Color.male)
        return (iconName, iconColor)
    }

    /// Avatar circle for a child — shows the photo if available, otherwise an icon.
    private func childAvatarView(for member: FamilyMember, iconFont: CGFloat, size: CGFloat) -> some View {
        let info = childIconInfo(for: member)
        return ZStack {
            if let urlStr = member.avatarUrl, let url = URL(string: urlStr) {
                CachedAsyncImage(url: url) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Image(systemName: info.name)
                        .dsGlyph(iconFont)
                        .foregroundColor(info.color)
                }
                .frame(width: size, height: size)
                .clipShape(Circle())
            } else {
                Image(systemName: info.name)
                    .dsGlyph(iconFont)
                    .foregroundColor(info.color)
                    .frame(width: size, height: size)
                    .background(info.color.opacity(DS.Opacity.tintFill))
                    .clipShape(Circle())
            }
        }
    }

    // MARK: - General Section (Privacy, Settings)
    /// تسجيل الخروج — زرّ عريض رمادي هادئ (إجراء عادي يرجع منه بالدخول مجدداً) أسفل «حسابي»؛
    /// «حذف الحساب» نصّ أحمر صغير آخر «الإعدادات» — يختلفان شكلاً وحجماً ومكاناً (طلب المالك ٢٠٢٦-١٠-١٠)
    private var signOutButton: some View {
        DSButton(L10n.t("تسجيل الخروج", "Sign Out"), icon: "rectangle.portrait.and.arrow.right",
                 role: .cancel, size: .large) {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            showSignOutConfirm = true
        }
        .dsPageMargin()
        .padding(.top, DS.Spacing.md)
    }
}

/// خلية داخل بطاقات «حسابي» (معلوماتي، طلباتي، عائلتي): صندوق الصفوف الموحّد (`dsRowBox`) —
/// وخانة الإضافة بإطار متقطّع بلونها (نفس خانات «+» المشتركة `DSAddChipLabel`)
extension View {
    func profileCell(dashed tint: Color? = nil) -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .dsRowBox()
            .overlay {
                // إطار رفيع يفصل الخانة عن البطاقة في الوضعين (فحص التوحيد ١١-٠٦ A5)
                RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
                    .strokeBorder(tint == nil ? DS.Color.cardBorder : .clear, lineWidth: DS.Border.width)
            }
            .overlay {
                if let tint {
                    RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
                        .strokeBorder(tint.opacity(DSAddChipLabel.strokeOpacity), style: DSAddChipLabel.dash)
                }
            }
    }
}

// MARK: - Woman-tree family member edit sheet

/// تعديل فرد من «عائلتي» (شجرة النساء): الاسم/تاريخ الميلاد/متوفى + حذف.
struct WomanMemberEditSheet: View {
    @ObservedObject var memberVM: MemberViewModel
    @EnvironmentObject var authVM: AuthViewModel
    @EnvironmentObject var adminRequestVM: AdminRequestViewModel
    let entry: WomenFamilyEntry
    /// تغيير جنس الابن/الابنة (نقل بين الشجرتين) لمن يعدّل الشجرة فقط — مثل أندرويد
    var canEditGender: Bool = false
    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var hasBirthDate: Bool
    @State private var birthDate: Date
    @State private var isDeceased: Bool
    @State private var selectedGender: String
    @State private var deathDate: Date
    @State private var hasDeathDate: Bool
    @State private var selectedUIImage: UIImage? = nil
    @State private var isHidden: Bool
    @State private var isSaving = false
    @State private var showDeleteConfirm = false
    /// غير الإدارة: أُرسل «طلب حذف من الشجرة» (٢٠٢٦-١١-١٣) — تبقى حتى الموافقة
    @State private var removalRequested = false
    @State private var errorBanner: String? = nil
    /// نُقل بين الشجرتين بتغيير الجنس — رسالة «تم الحفظ» ثم إغلاق (مثل أندرويد)
    @State private var showMovedAlert = false
    /// أم الابنة من زوجاتي (طلب المالك ٢٠٢٦-١١-٠٥) — nil = غير محدّدة
    @State private var selectedMotherId: UUID?

    /// تاريخا الميلاد والوفاة كما فُتح المربّع («yyyy-MM-dd» أو nil) — لمقارنة التغييرات
    private let startBirthKey: String?
    private let startDeathKey: String?

    init(memberVM: MemberViewModel, entry: WomenFamilyEntry, canEditGender: Bool = false) {
        self.memberVM = memberVM
        self.entry = entry
        self.canEditGender = canEditGender
        _name = State(initialValue: entry.member.firstName)
        _isDeceased = State(initialValue: entry.member.isDeceased)
        _isHidden = State(initialValue: entry.member.isHiddenFromTree)
        _selectedGender = State(initialValue: entry.member.gender)
        _selectedMotherId = State(initialValue: entry.member.motherId)
        // DateHelper: ميلادي بأرقام لاتينية — formatter الجهاز يقرأ التاريخ خطأ بالتقويم الهجري
        if let d = DateHelper.parse(entry.member.birthDate) {
            _hasBirthDate = State(initialValue: true)
            _birthDate = State(initialValue: d)
            startBirthKey = Self.dayKey(d)
        } else {
            _hasBirthDate = State(initialValue: false)
            _birthDate = State(initialValue: Date())
            startBirthKey = nil
        }
        if let d = DateHelper.parse(entry.member.deathDate) {
            _hasDeathDate = State(initialValue: true)
            _deathDate = State(initialValue: d)
            startDeathKey = Self.dayKey(d)
        } else {
            _hasDeathDate = State(initialValue: false)
            _deathDate = State(initialValue: Date())
            startDeathKey = nil
        }
    }

    private static func dayKey(_ date: Date) -> String { DateHelper.format(date) }

    /// أي حقل يختلف عمّا فُتح عليه المربّع (أو صورة جديدة) — «إلغاء» يسأل قبل التجاهل
    private var hasUnsavedChanges: Bool {
        let m = entry.member
        if selectedUIImage != nil || selectedMotherId != m.motherId { return true }
        if name != m.firstName || isDeceased != m.isDeceased
            || isHidden != m.isHiddenFromTree || selectedGender != m.gender { return true }
        let birthKey = hasBirthDate ? Self.dayKey(birthDate) : nil
        let deathKey = hasDeathDate ? Self.dayKey(deathDate) : nil
        return birthKey != startBirthKey || deathKey != startDeathKey
    }

    private var roleTitle: String { L10n.t(entry.role.label, entry.role.labelEn) }
    private var canSave: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty && !isSaving }

    /// الاسم الثلاثي (الأول والثاني والأخير) — عنوان فرعي في رأس المربّع، لأن التعديل على بيانات هذا الشخص
    private var memberName: String {
        // شجرة النساء بلا سلسلة مسجّلة ← نص حرّ (PersonName القاعدة ٣)
        (entry.member.fullName.isEmpty ? entry.member.firstName : entry.member.fullName).nameThreeParts
    }

    var body: some View {
        // مربّع بمنتصف الشاشة بنفس تصميم مربّعات الإضافة (طلب المالك): رأس ملوّن،
        // أقسام تدخل تباعاً، و«حفظ» كحلي يمين و«إلغاء» يسار أسفل المربّع
        DSComposer(
            title: L10n.t("تعديل \(roleTitle)", "Edit \(roleTitle)"),
            subtitle: memberName,
            icon: "person.crop.circle.badge.checkmark",
            tint: DS.Color.actionNavy,
            actionTitle: L10n.t("حفظ", "Save"),
            actionIcon: "checkmark",
            canSubmit: canSave,
            isBusy: isSaving,
            hasUnsavedChanges: hasUnsavedChanges,
            // حفظ · إلغاء · حذف في صفّ واحد (طلب المالك ٢٠٢٦-١١-٠٥)
            extraActions: [DSComposerAction(id: "remove-family-member", title: L10n.t("حذف", "Delete"),
                                            icon: "trash", role: .destructive, isEnabled: !isSaving) {
                showDeleteConfirm = true
            }],
            extraInline: true,
            onSubmit: { save() },
            onCancel: { dismiss() }
        ) {
            // الصورة للذكر فقط — الأنثى بلا خيار صورة
            if selectedGender != "female" {
                // الصورة — قسم مثل أقسام مربّعات الإضافة
                DSComposerSection(title: L10n.t("الصورة الشخصية", "Profile Photo"), icon: "camera.fill",
                                  tint: DS.Color.primary, trailing: L10n.t("اختياري", "Optional"), index: 0) {
                    DSProfilePhotoPicker(
                        selectedImage: $selectedUIImage,
                        existingURL: entry.member.displayImageUrl,
                        enableCrop: true,
                        cropShape: .circle,
                        trailing: nil,
                        compactEmptyState: true
                    )
                    .frame(maxWidth: .infinity)
                }
            }

            personalInfoSection
            datesSection
            privacySection
            // أم الابنة من زوجاتي
            if entry.role == .child && !wives.isEmpty {
                DSComposerSection(title: L10n.t("الأم", "Mother"), icon: "person.fill",
                                  tint: DS.Color.female, index: 3) {
                    ChildMotherPicker(wives: wives, selection: $selectedMotherId)
                }
            }

            if let errorBanner {
                DSNoteCard(errorBanner, icon: "exclamationmark.triangle.fill", tint: DS.Color.error)
            }
        }
        .environment(\.layoutDirection, LanguageManager.shared.layoutDirection)
        .dsAlert(removalAsksAdmin ? SelfRemovalText.confirmTitle : L10n.t("حذف من العائلة", "Remove from family"),
                 isPresented: $showDeleteConfirm) {
            Button(removalAsksAdmin ? SelfRemovalText.sendButton : L10n.t("حذف", "Delete"),
                   role: removalAsksAdmin ? nil : .destructive) {
                Task {
                    // كلها RPCs مقيّدة على النفس — تعمل لأي دور (الأب/الزوج نفسه).
                    // الأم: فكّ الارتباط · الزوجة: حذف/فكّ · الابنة: حذف السجل (غير الإدارة: طلب للمالك والمدير).
                    let result: MemberViewModel.SelfChildRemoval
                    switch entry.role {
                    case .mother: result = await memberVM.setSelfMother(motherId: nil) ? .deleted : .failed
                    case .wife:   result = await memberVM.removeSelfWife(wifeId: entry.member.id)
                    default:      result = await memberVM.removeSelfWomanChild(id: entry.member.id)
                    }
                    // نجاح → إغلاق؛ طلب → «أُرسل…» ثم إغلاق؛ فشل (مثلاً رفض RLS) → رسالة واضحة بدل لا-عمل صامت.
                    switch result {
                    case .deleted:
                        dismiss()
                    case .requested:
                        await adminRequestVM.fetchMyPendingRequests(force: true)
                        removalRequested = true
                    case .failed, .serverMissing:
                        errorBanner = memberVM.errorMessage
                            ?? L10n.t("تعذّر الحذف — قد يتطلب موافقة الإدارة.",
                                      "Couldn't remove — this may require an admin.")
                    }
                }
            }
            Button(L10n.t("إلغاء", "Cancel"), role: .cancel) {}
        } message: {
            Text(entry.role == .mother
                 ? L10n.t("إزالة الأم «\(name)» من عائلتك؟ (لن تُحذف من الشجرة)", "Unlink mother “\(name)”?")
                 : removalAsksAdmin ? SelfRemovalText.confirmMessage(name)
                 : L10n.t("حذف «\(name)» من عائلتك؟", "Remove “\(name)” from your family?"))
        }
        .dsAlert(SelfRemovalText.sentTitle, isPresented: $removalRequested, moment: .sentForApproval) {
            Button(L10n.t("حسناً", "OK")) { dismiss() }
        } message: {
            Text(SelfRemovalText.sentMessage)
        }
        .dsAlert(L10n.t("تم الحفظ", "Saved"), isPresented: $showMovedAlert) {
            Button(L10n.t("موافق", "OK")) { dismiss() }
        } message: {
            Text(L10n.t("تم تحديث بيانات الابن بنجاح.", "Child info updated successfully."))
        }
    }

    /// الزوجة والبنت لغير الإدارة: الحذف طلب للمالك والمدير (الأم فكّ ارتباط كما كان)
    private var removalAsksAdmin: Bool {
        entry.role != .mother && !authVM.canModerate
    }

    /// الاسم (+ الجنس للأبناء، + الإخفاء للزوجة)
    private var personalInfoSection: some View {
        DSComposerSection(title: L10n.t("البيانات الشخصية", "Personal Info"),
                          icon: "person.text.rectangle",
                          tint: DS.Color.primary,
                          index: 1) {
            DSComposerField(icon: "person.fill",
                            label: L10n.t("الاسم", "Name"),
                            placeholder: L10n.t("الاسم", "Name"),
                            text: $name)
            // الجنس — للأبناء فقط (الأم/الزوجة أنثى دائمًا). تغييره ينقل بين الشجرتين
            // (`move_child_gender`) فهو لمن يعدّل الشجرة؛ لغيرهم للقراءة (مثل أندرويد)
            if entry.role == .child {
                // نفس «إضافة فرد» و«تعديل ابن» (طلب المالك ٢٠٢٦-١١-١١): الجنس زرّان، ثم الميلاد والحالة متجاوران
                if canEditGender {
                    DSGenderPicker(selection: $selectedGender, buttons: true)
                } else {
                    DSGenderReadOnlyRow(gender: entry.member.gender)
                }
                lifeDates
            }
        }
    }

    private var lifeDates: some View {
        DSLifeDatesBox(hasBirthDate: $hasBirthDate, birthDate: $birthDate,
                       isDeceased: $isDeceased,
                       hasDeathDate: $hasDeathDate, deathDate: $deathDate,
                       // بصيغة الجنس: الأم والزوجة والابنة «متوفاة»
                       deceasedTitle: (entry.role != .child || selectedGender == "female")
                           ? L10n.t("متوفاة", "Deceased") : L10n.t("متوفى", "Deceased"))
    }

    /// «الخصوصية» — للزوجة فقط (إعداد ذاتي عبر RPC مقيّد)، آخر الأقسام فوق الأزرار وبعنوان الأقسام نفسه
    /// (طلب المالك ٢٠٢٦-١١-١٠ «ترتيب الأوامر») — القيمة والحفظ كما هما
    @ViewBuilder
    private var privacySection: some View {
        if entry.role == .wife, WomenStore.linkedUserByWoman[entry.member.id] == nil {
            DSComposerSection(title: L10n.t("الخصوصية", "Privacy"), icon: "lock.fill",
                              tint: DS.Color.primary, index: 3) {
                DSVisibilityPicker(
                    hidden: $isHidden,
                    shownLine: L10n.t("تظهر الزوجة في الشجرة.", "The wife is shown in the tree."),
                    hiddenLine: L10n.t("لا تظهر الزوجة لأحد في الشجرة، وتبقى مسجّلة لديك فقط.",
                                       "The wife appears to no one in the tree — she stays recorded for you only."),
                    rowTitle: L10n.t("الظهور في شجرة النساء", "Shown in the women's tree"), feminine: true)
            }
        }
    }

    /// الميلاد ← متوفى ← الوفاة — للأم والزوجة قسم وحده؛ للابن/الابنة داخل «البيانات الشخصية» مثل «إضافة فرد»
    @ViewBuilder
    private var datesSection: some View {
        if entry.role != .child {
            DSComposerSection(title: L10n.t("التواريخ والحالة", "Dates & Status"),
                              icon: "calendar",
                              tint: DS.Color.warning,
                              index: 2) {
                lifeDates
            }
        }
    }

    /// زوجاتي — خيارات «الأم» للابنة
    private var wives: [WomenFamilyEntry] {
        memberVM.currentMemberWomenFamily.filter { $0.role == .wife }
    }

    private func save() {
        Task {
            isSaving = true
            // تغيير جنس الابن/الابنة = نقل بين الشجرتين عبر السيرفر ثم حفظ بقية الحقول على
            // السجل بعد النقل (مثل أندرويد) — لمن يعدّل الشجرة فقط
            let wasMale = entry.member.gender.lowercased() == "male"
            let picked = selectedGender.lowercased()
            if entry.role == .child, canEditGender,
               (picked == "male" && !wasMale) || (picked == "female" && wasMale) {
                await saveMovingGender(toFemale: picked == "female")
                return
            }
            let ok: Bool
            if entry.role == .child {
                // ابنة العضو نفسه — RPC مقيّد على النفس (يعمل لأي دور). تغيير الجنس
                // (نقل بين الشجرتين) يبقى للإدارة؛ هنا الاسم/الميلاد/الوفاة فقط.
                // اسمها الكامل «الاسم + اسم أبيها (أنا)» — يُحفظ كاملاً ويُعرض بالاسم الأول
                let saved = PersonName.daughterSave(typedFirst: name, storedFull: entry.member.fullName,
                                                    storedFirst: entry.member.firstName,
                                                    fatherFullName: authVM.currentUser?.fullName)
                ok = await memberVM.updateSelfWomanChild(
                    id: entry.member.id,
                    firstName: saved.first,
                    fullName: saved.full,
                    birthDate: hasBirthDate ? birthDate : nil,
                    isDeceased: isDeceased,
                    deathDate: hasDeathDate ? deathDate : nil
                )
            } else {
                // الاسم الأول تغيّر ← الاسم الكامل يتبعه (السلسلة كما هي) — كان يبقى بالاسم القديم
                let cleanName = PersonName.clean(name)
                let renamedFull = cleanName == PersonName.clean(entry.member.firstName)
                    ? nil
                    : PersonName.replacingFirstName(in: entry.member.fullName,
                                                    old: entry.member.firstName, new: cleanName)
                ok = await memberVM.updateWomanMember(
                    id: entry.member.id,
                    firstName: name,
                    birthDate: hasBirthDate ? birthDate : nil,
                    isDeceased: isDeceased,
                    deathDate: hasDeathDate ? deathDate : nil,
                    gender: selectedGender,
                    fullName: renamedFull
                )
            }
            if ok, let img = selectedUIImage {
                await memberVM.updateWomanAvatar(id: entry.member.id, image: img)
            }
            // أم الابنة من زوجاتي — بعد حفظ بقية الحقول
            if ok, entry.role == .child, selectedMotherId != entry.member.motherId,
               !(await memberVM.setChildMother(childId: entry.member.id, motherId: selectedMotherId)) {
                isSaving = false
                errorBanner = memberVM.errorMessage
                return
            }
            // الإخفاء يمرّ بـRPC ذاتي منفصل (updateWomanMember لا يملك صلاحيته للعضو).
            if ok, entry.role == .wife, isHidden != entry.member.isHiddenFromTree {
                _ = await memberVM.setSelfWifeHidden(wifeId: entry.member.id, hidden: isHidden)
            }
            isSaving = false
            if ok { dismiss() } else { errorBanner = memberVM.errorMessage }
        }
    }

    /// النقل بين الشجرتين ثم حفظ الاسم/التواريخ على السجل الجديد: ذكر → `profiles`
    /// (+ الصورة)، أنثى → `women_members`. أي فشل يظهر في شريط الخطأ (رسالة حماية الروابط كما هي).
    private func saveMovingGender(toFemale: Bool) async {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        // نستبدل الاسم الأول القديم كاملاً (ولو مركّباً) ونحافظ على باقي السلسلة (PersonName القاعدة ١)
        let finalFullName = PersonName.replacingFirstName(in: entry.member.fullName,
                                                          old: entry.member.firstName, new: cleanName)

        guard let newId = await memberVM.moveChildGender(childId: entry.member.id,
                                                         toGender: toFemale ? "female" : "male") else {
            isSaving = false
            errorBanner = memberVM.errorMessage
                ?? L10n.t("تعذّر حفظ التعديلات، يرجى المحاولة مرة أخرى.", "Save failed. Try again.")
            return
        }
        let ok: Bool
        if toFemale {
            ok = await memberVM.updateWomanMember(
                id: newId, firstName: cleanName,
                birthDate: hasBirthDate ? birthDate : nil,
                isDeceased: isDeceased,
                deathDate: hasDeathDate ? deathDate : nil,
                gender: "female", fullName: finalFullName)
            // يخرج من «الأبناء» في الشجرة العامة
            if let fatherId = entry.member.parentId { await memberVM.fetchChildren(for: fatherId) }
        } else {
            ok = await memberVM.updateChildRow(
                id: newId, fatherId: entry.member.parentId, fullName: finalFullName,
                firstName: cleanName, phoneNumber: nil,
                birthDate: hasBirthDate ? DateHelper.format(birthDate) : nil,
                isDeceased: isDeceased,
                deathDate: isDeceased && hasDeathDate ? DateHelper.format(deathDate) : nil,
                gender: nil)
            if let img = selectedUIImage { await memberVM.uploadAvatar(image: img, for: newId) }
        }
        isSaving = false
        if ok {
            showMovedAlert = true
        } else {
            errorBanner = memberVM.errorMessage ?? L10n.t("تعذّر حفظ التعديلات، يرجى المحاولة مرة أخرى.", "Save failed. Try again.")
        }
    }
}

/// معاينة الصورة الشخصية مكبّرة (طلب المالك) — «تغيير» يفتح معرض الصور مباشرة،
/// ثم قصّ دائري، ثم الرفع (بحدّ الـ٣ تغييرات).
private struct AvatarPreview: View {
    let member: FamilyMember
    let onClose: () -> Void
    let onChangePhoto: (UIImage) async -> String

    @State private var appeared = false
    @State private var pickerItem: PhotosPickerItem?
    @State private var cropItem: CropItem?
    @State private var newImage: UIImage?
    @State private var isUploading = false
    @State private var resultMessage: String?

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width - DS.Spacing.xxl * 2, DSBox.mediaMaxSide)
            ZStack {
                DS.Color.overlayDark.opacity(appeared ? DS.Opacity.mediaDim : 0)
                    .ignoresSafeArea()
                    .onTapGesture { if !isUploading { onClose() } }

                VStack(spacing: DS.Spacing.lg) {
                    ZStack {
                        if let newImage {
                            Image(uiImage: newImage).resizable().scaledToFill()
                        } else if let urlStr = member.avatarUrl, let url = URL(string: urlStr) {
                            CachedAsyncImage(url: url) { img in img.resizable().scaledToFill() }
                            placeholder: { ZStack { DS.Color.surface; DSPageLoader(section: .profile) } }
                        } else {
                            DS.Color.surface
                            Text(String(member.firstName.first ?? "?"))
                                .dsFont(.avatarInitialLarge)
                                .foregroundColor(AppSection.profile.ink)
                        }
                        if isUploading {
                            // الرفع: غطاء خافت + التحميل الواحد (المجسّم يتنفّس)
                            DS.Color.hierarchicalSecondary
                            DSPageLoader(section: .profile)
                        }
                    }
                    .frame(width: side, height: side)
                    // سطح المربّع الموحّد (زوايا + إطار + ظلّ)
                    .dsBoxChrome(strong: true)

                    Text(member.displayFullName)
                        .dsFont(.title)
                        .foregroundColor(DS.Color.textOnPrimary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, DS.Spacing.xl)

                    if let resultMessage {
                        Text(resultMessage)
                            .dsFont(.callout)
                            .foregroundColor(DS.Color.overlayTextFull)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, DS.Spacing.xl)
                    }

                    // «إغلاق» يسار والإجراء في الجهة الأخرى (قاعدة التطبيق) — الزرّ الواحد بمقاس ٤٨
                    HStack(spacing: DSBox.buttonSpacing) {
                        PhotosPicker(selection: $pickerItem, matching: .images) {
                            Label(L10n.t("تغيير", "Change"), systemImage: "photo.on.rectangle")
                                .modifier(DSButtonFace(size: .large, enabled: !isUploading))
                        }
                        .buttonStyle(DSPressStyle())
                        .disabled(isUploading)

                        // فوق الصورة الداكنة: زجاج أبيض خفيف بدل الرمادي (نصّ أبيض يُقرأ)
                        Button(L10n.t("إغلاق", "Close"), action: onClose)
                            .buttonStyle(.ds(size: .large, tint: DS.Color.overlayIcon))
                            .disabled(isUploading)
                    }
                    .frame(width: side)
                }
                .scaleEffect(appeared ? 1 : 0.92)
                .opacity(appeared ? 1 : 0)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .environment(\.layoutDirection, LanguageManager.shared.layoutDirection)
        .onAppear { withAnimation(DS.Anim.snappy) { appeared = true } }
        .onChange(of: pickerItem) { item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let img = UIImage(data: data) {
                    await MainActor.run { cropItem = CropItem(image: img) }
                }
                await MainActor.run { pickerItem = nil }
            }
        }
        .fullScreenCover(item: $cropItem) { item in
            ImageCropperView(image: item.image, cropShape: .circle) { cropped in
                cropItem = nil
                upload(cropped)
            } onCancel: {
                cropItem = nil
            }
        }
    }

    private func upload(_ image: UIImage) {
        newImage = image
        isUploading = true
        resultMessage = nil
        Task {
            let message = await onChangePhoto(image)
            await MainActor.run {
                isUploading = false
                resultMessage = message
            }
        }
    }

    private struct CropItem: Identifiable {
        let id = UUID()
        let image: UIImage
    }
}


// MARK: - مربّعات الأم/الزوجة عند الخانة نفسها (طلب المالك ٢٠٢٦-٠٩-٢٤)

extension View {
    /// مربّع صغير يخرج من العنصر نفسه (لا ورقة سفلية ولا وسط الشاشة) — فوقه أو
    /// تحته حسب المساحة المتاحة
    @ViewBuilder
    func anchoredPopover<Content: View>(isPresented: Binding<Bool>,
                                        @ViewBuilder content: @escaping () -> Content) -> some View {
        if #available(iOS 18.0, *) {
            popover(isPresented: isPresented, attachmentAnchor: .rect(.bounds), arrowEdge: nil) {
                content().presentationCompactAdaptation(.popover)
            }
        } else {
            popover(isPresented: isPresented, arrowEdge: .bottom) {
                if #available(iOS 16.4, *) {
                    content().presentationCompactAdaptation(.popover)
                } else {
                    content()
                }
            }
        }
    }
}

/// أزرار المربّع — صفّ الأزرار الموحّد: الإجراء بتعبئة القسم و«إلغاء» رمادي على اليسار (قاعدة التطبيق)
private struct AnchoredCardButtons: View {
    let actionTitle: String
    var actionEnabled = true
    var busy = false
    let onAction: () -> Void
    let onCancel: () -> Void

    var body: some View {
        DSBoxButtons {
            Button(action: onAction) {
                if busy { ProgressView().tint(DS.Color.textOnPrimary) } else { Text(actionTitle) }
            }
            .disabled(!actionEnabled || busy)
            Button(L10n.t("إلغاء", "Cancel"), role: .cancel, action: onCancel)
        }
    }
}

/// صف اختيار داخل المربّع
/// صفّ الأمر الموحّد في مربّعات الأوامر — صار مشتركاً (`DSCommandRow`) لمربّعات الأوامر في بقية التطبيق
private typealias AnchoredChoiceRow = DSCommandRow

/// نصوص أوامر مربّعات «الأسرة» (الأم، الزوجة) — مجموعة واحدة بترتيب واحد: «تعديل» ثم «اختيار من العائلة»
/// ثم «إضافة من خارج العائلة» ثم «إلغاء» (طلب المالك ٢٠٢٦-١١-١٠ «ترتيب الأوامر»)
private enum FamilyCommandText {
    static var edit: String { L10n.t("تعديل", "Edit") }
    static var editHint: String { L10n.t("الاسم والتواريخ والخصوصية", "Name, dates and privacy") }
    static var pickFamily: String { L10n.t("اختيار من العائلة", "Pick from the family") }
    static var addOutside: String { L10n.t("إضافة من خارج العائلة", "Add from outside the family") }
    static var pickFamilyHint: String { L10n.t("من بنات الشجرة", "From the daughters in the tree") }
    static var addOutsideHint: String { L10n.t("بكتابة الاسم", "By typing the name") }
    static var chooseHow: String { L10n.t("اختر طريقة الإضافة", "Choose how to add") }
}

/// حقل الاسم داخل المربّع — نفس شكل حقول المربّعات
private struct AnchoredNameField: View {
    let placeholder: String
    @Binding var text: String
    @FocusState private var focused: Bool

    var body: some View {
        TextField(placeholder, text: $text)
            .dsAlertField()
            .focused($focused)
            .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { focused = true } }
    }
}

/// الأم: زوجات الأب للاختيار، أو «من أين الأم؟» — من العائلة (مربّع الأب ← بناته) أو من خارجها بالاسم
private struct MotherPickCard: View {
    let wives: [WomanMember]
    let onPick: (UUID) -> Void
    let onAdd: (String) -> Void
    /// «اختيار من العائلة» — مربّع «أبوها ← بناته» نفسه مع الزوجة
    let onTree: () -> Void
    let onCancel: () -> Void
    @State private var adding = false
    @State private var name = ""

    var body: some View {
        // مربّع بالمنتصف بنفس رأس المربّعات وأزرارها (طلب المالك ٢٠٢٦-١١-١٠ «التصاميم مو موحدة»)
        DSComposer(
            title: adding ? L10n.t("إضافة الأم", "Add Mother") : L10n.t("الأم", "Mother"),
            subtitle: adding ? L10n.t("من خارج العائلة", "From outside the family") : FamilyCommandText.chooseHow,
            icon: "person.fill",
            tint: DS.Color.actionNavy,
            actionTitle: L10n.t("إضافة", "Add"),
            actionIcon: "plus",
            showsAction: adding,
            cancelTitle: adding ? L10n.t("رجوع", "Back") : L10n.t("إلغاء", "Cancel"),
            canSubmit: !name.trimmingCharacters(in: .whitespaces).isEmpty,
            onSubmit: { onAdd(name.trimmingCharacters(in: .whitespaces)) },
            onCancel: { if adding { withAnimation(DS.Anim.snappy) { adding = false } } else { onCancel() } }
        ) {
            if adding {
                DSComposerSection(title: L10n.t("البيانات الشخصية", "Personal Info"),
                                  icon: "person.text.rectangle", tint: DS.Color.primary, index: 0) {
                    DSComposerField(icon: "person.fill", label: L10n.t("اسم الأم", "Mother's name"),
                                    placeholder: L10n.t("اسم الأم", "Mother's name"), text: $name)
                }
            } else {
                VStack(spacing: DS.Spacing.sm) {
                    // زوجات الأب أولاً (اختيار جاهز)، ثم «اختيار من العائلة»، ثم «إضافة من خارج العائلة»
                    ForEach(wives) { w in
                        AnchoredChoiceRow(title: L10n.t("اختيار \(w.firstName.isEmpty ? "زوجة الأب" : w.firstName)",
                                                        "Pick \(w.firstName.isEmpty ? "father's wife" : w.firstName)"),
                                          icon: "person.fill",
                                          hint: L10n.t("من زوجات الأب", "One of the father's wives")) { onPick(w.id) }
                    }
                    AnchoredChoiceRow(title: FamilyCommandText.pickFamily, icon: "tree.fill",
                                      hint: FamilyCommandText.pickFamilyHint, action: onTree)
                    AnchoredChoiceRow(title: FamilyCommandText.addOutside, icon: "person.crop.circle.badge.plus",
                                      hint: FamilyCommandText.addOutsideHint) {
                        withAnimation(DS.Anim.snappy) { adding = true }
                    }
                }
            }
        }
        .environment(\.layoutDirection, LanguageManager.shared.layoutDirection)
    }
}

/// «الزوجة» / «إضافة زوجة» (طلب المالك ٢٠٢٦-١٠-٢٥): «تعديل» للزوجة الموجودة، ثم «اختيار من العائلة» (مربّع
/// «أبوها ← بناته» المشترك مع شجرة النساء) أو «إضافة من خارج العائلة» بالاسم مع خصوصيتها — مربّع بالمنتصف
private struct WifeSourceCard: View {
    let onFamily: () -> Void
    /// يرجع رسالة الخطأ، أو nil عند النجاح
    let onAdd: (String, Bool) async -> String?
    let onCancel: () -> Void
    /// زوجة موجودة: «تعديل» أول الأوامر (طلب المالك ٢٠٢٦-١٠-٢٨)
    var onEdit: (() -> Void)? = nil
    /// اسم الزوجة الموجودة — عنوان فرعي للمربّع حين يوجد «تعديل»
    var existingName: String? = nil
    @State private var adding = false
    @State private var name = ""
    @State private var hidden = false
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        DSComposer(
            title: (adding || onEdit == nil) ? L10n.t("إضافة زوجة", "Add Wife") : L10n.t("الزوجة", "Wife"),
            subtitle: adding ? L10n.t("من خارج العائلة", "From outside the family")
                             : (onEdit != nil ? (existingName ?? L10n.t("الزوجة المسجّلة", "Recorded wife"))
                                              : FamilyCommandText.chooseHow),
            icon: "heart.fill",
            tint: DS.Color.actionNavy,
            actionTitle: L10n.t("إضافة", "Add"),
            actionIcon: "plus",
            showsAction: adding,
            cancelTitle: adding ? L10n.t("رجوع", "Back") : L10n.t("إلغاء", "Cancel"),
            canSubmit: !name.trimmingCharacters(in: .whitespaces).isEmpty && !busy,
            isBusy: busy,
            onSubmit: {
                busy = true; error = nil
                Task {
                    let e = await onAdd(name.trimmingCharacters(in: .whitespaces), hidden)
                    busy = false
                    error = e
                }
            },
            onCancel: {
                if adding { withAnimation(DS.Anim.snappy) { adding = false; error = nil } } else { onCancel() }
            }
        ) {
            if adding {
                DSComposerSection(title: L10n.t("البيانات الشخصية", "Personal Info"),
                                  icon: "person.text.rectangle", tint: DS.Color.primary, index: 0) {
                    DSComposerField(icon: "person.fill", label: L10n.t("اسم الزوجة", "Wife's name"),
                                    placeholder: L10n.t("اسم الزوجة", "Wife's name"), text: $name)
                }
                DSComposerSection(title: L10n.t("الخصوصية", "Privacy"), icon: "lock.fill",
                                  tint: DS.Color.primary, index: 1) {
                    DSVisibilityPicker(
                        hidden: $hidden,
                        shownLine: L10n.t("تظهر الزوجة في الشجرة.", "The wife is shown in the tree."),
                        hiddenLine: L10n.t("لا تظهر الزوجة لأحد في الشجرة، وتبقى مسجّلة لديك فقط.",
                                           "The wife appears to no one in the tree — she stays recorded for you only."),
                        rowTitle: L10n.t("الظهور في شجرة النساء", "Shown in the women's tree"), feminine: true)
                }
                if let error {
                    DSNoteCard(error, icon: "exclamationmark.triangle.fill", tint: DS.Color.error)
                }
            } else {
                VStack(spacing: DS.Spacing.sm) {
                    // «تعديل» أولاً، ثم أمرا الإضافة (مع زوجة موجودة: «إضافة زوجة أخرى» عنواناً صغيراً)
                    if let onEdit {
                        AnchoredChoiceRow(title: FamilyCommandText.edit, icon: "pencil",
                                          hint: FamilyCommandText.editHint, action: onEdit)
                        Text(L10n.t("إضافة زوجة أخرى", "Add another wife"))
                            .dsFont(.footnote)
                            .foregroundColor(DS.Color.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, DS.Spacing.xs)
                            .accessibilityAddTraits(.isHeader)
                    }
                    AnchoredChoiceRow(title: FamilyCommandText.pickFamily, icon: "tree.fill",
                                      hint: FamilyCommandText.pickFamilyHint, action: onFamily)
                    AnchoredChoiceRow(title: FamilyCommandText.addOutside, icon: "person.crop.circle.badge.plus",
                                      hint: FamilyCommandText.addOutsideHint) {
                        withAnimation(DS.Anim.snappy) { adding = true }
                    }
                }
            }
        }
        .environment(\.layoutDirection, LanguageManager.shared.layoutDirection)
    }
}

// MARK: - اسم «حسابي» مع القلم
extension ProfileView {
    /// `editable: false` (الملف للعرض فقط — «لم يستكمل»/«مقيّد»): الاسم بلا القلم
    func profileNameLine(_ name: String, editable: Bool = true) -> Text {
        let title = Text(name)
            .font(DS.Font.role(.pageTitle))
            .foregroundColor(DS.Color.textPrimary)
        guard editable else { return title }
        return title
        + Text("  ")
        + Text(Image(systemName: "pencil.circle.fill"))
            .font(DS.Glyph.font(DS.Glyph.xl))
            .foregroundColor(AppSection.profile.ink)
    }
}

// MARK: - «الأب غير موجود؟» من مربّع الزوجة/الأم — طلب للإدارة (طلب المالك ٢٠٢٦-١٠-٢٥)
extension ProfileView {
    func requestMissingFather(_ typed: String, me: FamilyMember, relation: DSWifeFlowBox.Relation) {
        guard NetworkMonitor.shared.requireOnline() else { return }
        let payload = WifeCandidateRules.missingFatherPayload(typed: typed, memberId: me.id,
                                                              memberName: me.displayFullName, relation: relation)
        Task {
            let sent = await adminRequestVM.submitTreeEditRequest(payload: payload)
            try? await Task.sleep(nanoseconds: 350_000_000)
            treeDaughterDoneMessage = sent
                ? L10n.t("وصل الطلب إلى الإدارة لإضافة الأب أو تصحيح بياناته، ثم يُستكمل الربط.",
                         "Sent to the admins — they'll add or fix the father, then complete the link.")
                : adminRequestVM.lastTreeEditError ?? L10n.t("لم يُرسل الطلب. تحقّق من الاتصال وحاول مرة أخرى.",
                                                             "The request wasn't sent. Check your connection and try again.")
        }
    }
}

// MARK: - «إضافة زوجة» من العائلة في «حسابي» (طلب المالك ٢٠٢٦-١٠-٢٥ «حتى في الملف الشخصي»)

/// نفس مربّع شجرة النساء (`DSWifeFlowBox`) بآلية «عائلتي»: أبوها من الشجرة ← بناته المتاحات (قواعد
/// `WifeCandidateRules`: لا متزوجة ولا دون ١٨ ولا مولودة حديثاً) ← ربطها، أو «أضفها تحت أبيها» — كله بدالة
/// السيرفر الذاتية `add_or_link_self_relative` (كان «اختيار من العائلة» بالاسم الرباعي و«من بنات الشجرة» خيارين)
private struct ProfileWifeFamilyBox: View {
    @ObservedObject var memberVM: MemberViewModel
    let me: FamilyMember
    /// زوجتك أو أمك — المربّع نفسه ودالة السيرفر نفسها بنوعها
    var relation: DSWifeFlowBox.Relation = .wife
    /// «الأب غير موجود؟» — المضيف يرسل الطلب للإدارة
    var onFatherMissing: ((String) -> Void)? = nil
    let onDone: (String) -> Void
    let onCancel: () -> Void

    @State private var people: [FamilyMember] = WomenStore.cache
    @State private var isLoading = WomenStore.cache.isEmpty
    @State private var busy = false
    @State private var error: String?

    /// أبو صاحب المربّع: أبوه في الشجرة العامة، أو — لابن البنت — أبوه في شجرة النساء (زوج أمه من خارج العائلة)،
    /// حتى لا تُخفى أمه «المتزوجة بغير أبيه» من قائمة بنات أبيها (كان يُدفع لإضافة أم مكرّرة)
    private var personFatherId: UUID? {
        if let f = me.fatherId { return f }
        // ابن البنت: أبوه في عقدته بشجرة النساء (من «عائلتي» — يشمل عقدة صفّ ابن البنت، M1)، وإلا العقدة المربوطة
        if let f = memberVM.currentMemberWomenPlace?.parentId { return f }
        guard let node = WomenStore.womanByLinkedUser[me.id] else { return nil }
        return WomenStore.cache.first { $0.id == node }?.fatherId
    }

    var body: some View {
        DSWifeFlowBox(mode: .selfFamily, relation: relation, husbandId: me.id, personFatherId: personFatherId,
                      husbandName: me.firstName.isEmpty ? me.fullName : me.firstName,
                      subtitle: relation == .mother ? L10n.t("الأم من العائلة", "Your mother from the family")
                                                    : L10n.t("زوجتك من العائلة", "Your wife from the family"),
                      people: people, isLoading: isLoading, startsAtFather: true,
                      isBusy: busy, error: error,
                      onLink: { daughter, father in write(father: father, womanId: daughter.id, name: nil) },
                      onAddUnderFather: { name, father in write(father: father, womanId: nil, name: name) },
                      onFatherMissing: onFatherMissing,
                      onCancel: onCancel)
            // شجرة النساء طازجة (الآباء والبنات) — جلب فارغ أو فاشل يُبقي آخر نسخة
            .task {
                let cached = WomenStore.cache
                let fresh = (try? await WomenStore.fetch()) ?? []
                people = fresh.isEmpty ? cached : fresh
                isLoading = false
            }
    }

    private func write(father: FamilyMember, womanId: UUID?, name: String?) {
        guard !busy, NetworkMonitor.shared.requireOnline() else { return }
        busy = true; error = nil
        Task {
            do {
                let kind = relation == .mother ? "mother" : "wife"
                let newId = try await WomenStore.addOrLinkSelfRelative(kind: kind, fatherId: father.id, womanId: womanId, name: name)
                Log.info("[Women] add_or_link_self_relative \(kind) \(womanId == nil ? "new" : "link")")
                // نفس التحديث بعد اختيار الأم وإضافتها
                await memberVM.fetchWomenFamily(for: me.id)
                busy = false
                // nil = أُرسلت للإدارة (`relative_add`) — تظهر بعد الموافقة
                guard newId != nil else { onDone(WomenStore.sentForApprovalMessage); return }
                onDone(relation == .mother ? L10n.t("أُضيفت الأم إلى «الأسرة».", "She's now your mother in «My family».")
                                           : L10n.t("أُضيفت الزوجة إلى «الأسرة».", "She's now your wife in «My family»."))
            } catch {
                busy = false
                Log.error("[Women] add_or_link_self_relative: \(error.localizedDescription)")
                self.error = Self.message(for: error)
            }
        }
    }

    /// رموز السيرفر (`hint`) ← رسائل قصيرة
    static func message(for error: Error) -> String {
        switch (error as? PostgrestError)?.hint {
        case "not_allowed":
            return L10n.t("حسابك غير مفعّل بعد.", "Your account isn't active yet.")
        case "no_node":
            return L10n.t("السجل غير موجود في الشجرة — تواصل مع الإدارة.", "Not found in the tree — contact the admins.")
        case "not_daughter":
            return L10n.t("المختارة ليست من بنات هذا الأب.", "She isn't a daughter of this father.")
        case "already_married":
            return L10n.t("هذه البنت مرتبطة بزوج آخر.", "She's already linked to a husband.")
        case "name_required":
            return L10n.t("اكتب الاسم.", "Enter the name.")
        case "mother_set_not_allowed":
            return L10n.t("الأم محدّدة مسبقاً — تواصل مع الإدارة لتغييرها.", "Your mother is already set — contact the admins to change it.")
        case "no_own_father":
            return L10n.t("الأب غير مسجّل في الشجرة بعد.", "Your father isn't in the tree yet.")
        default:
            return WomenStore.failureMessage(error)
        }
    }
}


/// من يُفتح له مربّع «الظهور في الشجرة» في أسرة المرأة
struct FamilyVisibilityTarget: Identifiable {
    let id: UUID
    let name: String
    let isHusband: Bool
    let hidden: Bool
    var isSelf = false
}
