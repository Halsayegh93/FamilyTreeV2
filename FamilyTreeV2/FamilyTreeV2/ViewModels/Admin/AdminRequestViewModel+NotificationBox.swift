import Foundation
import Supabase

// MARK: - مربّع تفاصيل الإشعار (التصميم الغني ٢٠٢٦-١١-٠١، موافقة المالك)
//
// المربّع يقرأ طلب `admin_requests` المذكور في الإشعار (`request_id`) ليعرض «رحلة الطلب» للعضو أو تفاصيله وقراره
// للإدارة. القرار من المربّع = **نفس دوال القبول/الرفض الموجودة** لكل نوع (الشاشة وزرّ الإشعار الخارجي) — لا منطق جديد،
// ومسار الموافقات يبقى في «الوارد» (المربّع يعرض «فتح الطلب كامل» فقط حين يكون الطلب داخل المسار).

extension AdminRequestViewModel {
    /// طلب واحد بمعرّفه (أي حالة) — العضو يقرأ طلباته هو فقط (RLS: requester_id)، والإدارة بمجالها
    func fetchRequest(id: UUID) async -> AdminRequest? {
        do {
            let rows: [AdminRequest] = try await supabase
                .adminRequestsSelect("*, member:members_masked!member_id(*)", push: .init(ids: [id]))
                .eq("id", value: id.uuidString)
                .limit(1)
                .execute()
                .value
            return rows.first
        } catch {
            Log.warning("[NotifBox] تعذّر جلب الطلب \(id.uuidString.prefix(8)): \(error.localizedDescription)")
            return nil
        }
    }

    /// أنواع يقبلها/يرفضها المربّع بدوالها الموجودة (`approveFromPush` + دالة الرفض لكل نوع) — المصدر الواحد في
    /// `AdminMemberCardLogic` (يُفحص في tests/admin-redesign/V3، ويقرؤه شريط «طلبات عنه» في كرت العضو)
    private static var boxDecidableTypes: Set<String> { AdminMemberCardLogic.boxDecidableTypes }

    private func boxAllowed(_ request: AdminRequest) -> Bool {
        Self.boxDecidableTypes.contains(request.requestType) && boxOpenForMe(request)
    }

    /// طلب معلّق خارج المسار وليس طلبك أنت — شرط القرار أو «المراجعة» من المربّع
    private func boxOpenForMe(_ request: AdminRequest) -> Bool {
        guard request.status == ApprovalStatus.pending.rawValue else { return false }
        // داخل «مسار الموافقات» — القرار من «الوارد» بمراحله
        if approvalsWorkflowOn || request.stage != nil { return false }
        // طلبك أنت يعالجه غيرك (إلا المالك)
        if let me = authVM?.currentUser?.id, authVM?.currentUser?.role != .owner,
           request.requesterId == me || request.memberId == me { return false }
        return true
    }

    private func isContentType(_ request: AdminRequest) -> Bool {
        request.requestType == RequestType.newsReport.rawValue
    }

    /// يظهر «موافقة» في المربّع — نفس صلاحيات `approveFromPush`. الإخفاء وبلاغ الخبر/التعليق بلا «موافقة» هنا:
    /// «فتح الطلب» يحوّل إلى مربّعهما في «الوارد» (قرار الدفعة ٢ رقم ١)
    func canApproveFromBox(_ request: AdminRequest) -> Bool {
        guard boxAllowed(request), !Self.approvalValueHidden(request), !request.decidedOnlyInBox else { return false }
        return isContentType(request) ? (authVM?.canModerateContent ?? false)
                                      : (authVM?.canApproveTreeRequests ?? false)
    }

    /// يظهر «رفض» — نفس صلاحيات الرفض في «الوارد» (`canReject`). الإخفاء والبلاغ لا يُرفضان من هنا: «مراجعة…»
    /// (`reviewTitleFromBox`) تفتح مربّعهما في «الوارد» (قرار الدفعة ٢ رقم ١ — البلاغ رفضه يغلق كل بلاغات المحتوى، قرار ٦)
    func canRejectFromBox(_ request: AdminRequest) -> Bool {
        guard boxAllowed(request), !request.decidedOnlyInBox else { return false }
        return isContentType(request) ? (authVM?.canModerateContent ?? false)
                                      : (authVM?.canRejectRequests ?? false)
    }

    /// الإخفاء وبلاغ الخبر/التعليق: بدل «موافقة/رفض» زرّ «مراجعة الإخفاء» / «مراجعة البلاغ» يفتح «الوارد» على الطلب
    /// (نفس طريق الإشعار — مربّعهما هناك، مثل الأندرويد). nil = لا زرّ (ليس منها، أو داخل المسار، أو ليس من مجالك)
    func reviewTitleFromBox(_ request: AdminRequest) -> String? {
        guard request.decidedOnlyInBox, boxOpenForMe(request) else { return nil }
        if request.isFamilyHideRequest {
            guard (authVM?.canApproveTreeRequests ?? false) || (authVM?.canRejectRequests ?? false) else { return nil }
            return L10n.t("مراجعة الإخفاء", "Review the hide request")
        }
        guard authVM?.canModerateContent ?? false else { return nil }
        return L10n.t("مراجعة البلاغ", "Review the report")
    }

    /// القبول = `approveFromPush` نفسه (يعيد فحص المسار والصلاحية ويستدعي دالة النوع)
    func approveFromBox(_ request: AdminRequest) async -> Bool {
        guard canApproveFromBox(request) else { return false }
        return await approveFromPush(requestId: request.id, requestType: request.requestType)
    }

    /// الرفض = دالة الرفض الموجودة لكل نوع
    /// يعيد نجاح الرفض فعلاً على السيرفر (`awaitDecision`) — حارس محلي أو خطأ = false
    func rejectFromBox(_ request: AdminRequest, reason: String?) async -> Bool {
        guard canRejectFromBox(request) else { return false }
        let r = reason?.trimmingCharacters(in: .whitespacesAndNewlines)
        let why = (r?.isEmpty ?? true) ? nil : r
        switch request.requestType {
        case RequestType.treeEdit.rawValue:         await rejectTreeEditRequest(request: request, reason: why)
        case RequestType.deceasedReport.rawValue:   await rejectDeceasedRequest(request: request, reason: why)
        case RequestType.nameChange.rawValue:       await rejectNameChangeRequest(request: request, reason: why)
        case RequestType.photoSuggestion.rawValue:  await rejectPhotoSuggestion(request: request, reason: why)
        case RequestType.newsReport.rawValue:       await rejectNewsReport(request: request)
        default: return false
        }
        return await awaitDecision(request.id)
    }
}
