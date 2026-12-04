//
//  ContentView.swift
//  FamilyTreeV2
//
//  Created by HASAN on 13/02/2026.
//

import SwiftUI

struct ContentView: View {
    var body: some View {
        #if DEBUG
        // معاينة «المرسل» و«تمت معالجتها» بلا سيرفر (`-uiPreviewRequestTrail <mode>`) — للتصوير فقط
        if let mode = JoinCardPreview.mode {
            // بطاقة «طلب انضمام» (العيّنة ١٨): `-uiPreviewJoinCard match|nomatch|female|box`
            JoinCardPreviewScreen(mode: mode)
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "ar"))
        } else if let mode = FamilyCompletionPreview.mode {
            // «أكمل بيانات أسرتك» للتصوير (مواصفة daughter-onboarding ٢-٤): `-uiPreviewFamily intro|mother|…|profile-card`
            FamilyCompletionPreviewScreen(mode: mode)
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "ar"))
        } else if let mode = FamilyCompletionPreview.adminMode {
            // مربّع «بيانات الأسرة» في «الوارد»: `-uiPreviewFamilyAdmin bundle|bundle-error|…`
            FamilyAdminPreviewScreen(mode: mode)
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "ar"))
        } else if let mode = SignupPreview.mode {
            // شاشات التسجيل الجديد للتصوير: `-uiPreviewSignup choose|complete`
            SignupPreviewScreen(mode: mode)
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "ar"))
        } else if let mode = AdminInboxTilesPreview.mode, AdminRequestPanelPreview.modes.contains(mode) {
            // مربّع الطلب والسحب و«تحديد» و«بانتظار المراجعة» (العيّنتان inbox-box وinbox-header)
            AdminRequestPanelPreviewScreen(mode: mode)
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "ar"))
        } else if let mode = AdminInboxTilesPreview.mode {
            // مربّعات «الوارد» (العيّنة inbox-final): `-uiPreviewInbox requests|done|messages`
            AdminInboxTilesPreviewScreen(mode: mode)
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "ar"))
        } else if let mode = AdminTrailPreview.mode {
            AdminTrailPreviewScreen(mode: mode)
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "ar"))
        } else {
            root
        }
        #else
        root
        #endif
    }

    private var root: some View {
        // بلا اتصال: سطر «بدون اتصال» في رأس التبويب، والغطاء على شاشة الدخول وحدها (`OfflineHold`)
        NavigationStack {
            RootView()
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(AuthViewModel())
}
