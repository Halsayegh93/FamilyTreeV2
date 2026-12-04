import SwiftUI
import Supabase
import PostgREST

nonisolated struct SpouseLinkPlacePayload: Decodable {
    struct Person: Decodable, Identifiable {
        let id: UUID?
        let name: String?
        let parentId: UUID?
        let parentName: String?
        enum CodingKeys: String, CodingKey { case id, name, parentId = "parent_id", parentName = "parent_name" }
    }
    let state: String
    let source: String?
    let focusId: UUID?
    let wife: Person?
    let husband: Person?
    let children: [Person]?
    let childrenCount: Int?
    enum CodingKeys: String, CodingKey { case state, source, wife, husband, children, focusId = "focus_id", childrenCount = "children_count" }
    var linked: Bool { state == "linked" && wife?.id != nil && husband?.id != nil && focusId != nil }
    var proposed: Bool { state == "proposed" && wife != nil && husband != nil }
    var sourceText: String { source == "family" ? "الزوج من العائلة" : source == "outside" ? "الزوج من خارج العائلة" : "مصدر الزوج غير مسجّل" }
    @MainActor static func applies(_ request: AdminRequest) -> Bool {
        ["pending", "approved"].contains(request.status) && (SignupOriginRules.isSpouseLink(details: request.details) || SignupOriginRules.isDaughterFamily(details: request.details) || isLegacy(request))
    }
    static func isLegacy(_ request: AdminRequest) -> Bool {
        guard request.requestType == "tree_edit", let p = request.treeEditPayload, p.action == "add" else { return false }
        if ["husband", "wife"].contains(p.women?.kind ?? "") { return true }
        guard let notes = p.notes else { return false }
        let header = notes.components(separatedBy: "\n").first ?? ""
        return header.contains("طلب ربط زوج") || header.contains("طلب إضافة زوج")
    }

}

/// المعاينة من العلاقة المحفوظة فعلًا؛ فتح الشجرة يقرأ بياناتها من جديد.
struct SpouseLinkPlaceSection: View {
    let requestId: UUID
    var preview: SpouseLinkPlacePayload? = nil
    var candidate: SpouseLinkCandidate? = nil
    var onReady: ((Bool) -> Void)? = nil
    @EnvironmentObject private var authVM: AuthViewModel
    @EnvironmentObject private var memberVM: MemberViewModel
    @State private var payload: SpouseLinkPlacePayload?
    @State private var failed = false
    @State private var opening = false
    @State private var women: [FamilyMember] = []
    @State private var resolved: TreePlaceResolved?
    @State private var showingTree = false
    private var value: SpouseLinkPlacePayload? { preview ?? payload }

    var body: some View {
        Group {
            if value?.state != "not_applicable" {
                DSComposerSection(title: "مكان الربط بالشجرة", icon: "person.2.fill", tint: AppSection.tree.ink, index: 0) {
                    if failed {
                        Text("تعذّر تحميل مكان الربط. أعد المحاولة.").dsFont(.footnote).foregroundColor(DS.Color.error)
                        DSButton("إعادة المحاولة") { Task { await load() } }
                    } else if let p = value {
                        if p.linked || p.proposed, let wife = p.wife, let husband = p.husband {
                            VStack(spacing: DS.Spacing.md) {
                                Text("\(p.proposed ? "معاينة الربط المقترح — لم يُحفظ بعد" : "الربط الحالي") · \(p.sourceText)").dsFont(.footnote).foregroundColor(DS.Color.textSecondary)
                                VStack(spacing: 0) {
                                    HStack(alignment: .bottom, spacing: DS.Spacing.lg) {
                                        parent(wife, role: "الزوجة")
                                        parent(husband, role: "الزوج")
                                    }
                                    HStack(spacing: 0) {
                                        branch(wife, role: "الزوجة", female: true)
                                        SpouseLinkCoupleStem(hasChildren: !(p.children ?? []).isEmpty)
                                            .stroke(DS.Color.cardBorder, lineWidth: DS.Border.widthBold)
                                            .frame(width: DS.Spacing.md).frame(maxHeight: .infinity)
                                        branch(husband, role: "الزوج", female: false)
                                    }.fixedSize(horizontal: false, vertical: true)
                                    .accessibilityElement(children: .combine)
                                    if let children = p.children, !children.isEmpty {
                                        Rectangle().fill(DS.Color.cardBorder).frame(width: DS.Border.widthBold, height: DS.Spacing.md)
                                        VStack(spacing: DS.Spacing.sm) {
                                            Text("الأبناء المرتبطون بهما").dsFont(.caption).foregroundColor(DS.Color.textSecondary)
                                            Text(children.map { $0.name ?? "الاسم غير مسجّل" }.joined(separator: " · "))
                                                .dsFont(.footnote).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                                            if (p.childrenCount ?? children.count) > children.count {
                                                Text("بقية الأبناء ظاهرون في الشجرة الكاملة.").dsFont(.caption).foregroundColor(DS.Color.textSecondary)
                                            }
                                        }
                                    }
                                }
                                if !p.proposed { DSButton(opening ? "جارٍ فتح الشجرة…" : "افتح مكان الربط بالشجرة الكاملة", icon: "arrow.up.left.and.arrow.down.right", size: .large) {
                                    Task { await openTree() }
                                }.disabled(opening || preview != nil) }
                            }
                        } else {
                            Text(p.state == "requires_selection" ? "اختر اسم الزوج أو الزوجة من خيارات الربط لتظهر معاينة مكانه قبل الموافقة." : p.state == "changed" ? "تغيّر الربط منذ معالجة الطلب؛ لا تظهر معاينة قديمة كأنها الربط الحالي." : p.state == "missing" ? "مكان الربط لم يعد موجودًا في الشجرة." : "تعذّر تحديد مكان الربط بدقة من البيانات المحفوظة.")
                                .dsFont(.footnote).foregroundColor(DS.Color.textSecondary).fixedSize(horizontal: false, vertical: true)
                        }
                    } else {
                        DSPageLoader("جارٍ تحميل مكان الربط…", fillsSpace: false)
                    }
                }
            }
        }
        .task(id: "\(requestId)-\(candidate?.automatic == true ? "automatic" : candidate?.id.uuidString ?? "")-\(authVM.currentUser?.id.uuidString ?? "")") { if preview == nil { await load() } }
        .fullScreenCover(isPresented: $showingTree) {
            if let resolved {
                TreePlacePreviewScreen(resolved: resolved, men: memberVM.allMembers, women: women, primaryTitle: nil,
                                       onBack: { showingTree = false }, onPrimary: {})
            }
        }
    }
    private func parent(_ person: SpouseLinkPlacePayload.Person, role: String) -> some View {
        VStack(spacing: 0) {
            Text(person.parentName.map { "والد \(role): \($0)" } ?? "والد \(role) غير مسجّل")
                .dsFont(.caption).foregroundColor(DS.Color.textSecondary)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            if person.parentName != nil {
                Rectangle().fill(DS.Color.cardBorder).frame(width: DS.Border.widthBold, height: DS.Spacing.md)
            }
        }.frame(maxWidth: .infinity)
    }
    private func branch(_ person: SpouseLinkPlacePayload.Person, role: String, female: Bool) -> some View {
        VStack(spacing: 0) {
            VStack(spacing: DS.Spacing.xxs) {
                Text(role).dsFont(.caption).foregroundColor(DS.Color.textSecondary)
                Text(person.name ?? "الاسم غير مسجّل").dsFont(.footnote).foregroundColor(DS.Color.textPrimary)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .padding(DS.Spacing.sm).frame(maxWidth: .infinity)
            .background(DS.Color.surface, in: RoundedRectangle(cornerRadius: DS.Radius.md))
            .overlay(RoundedRectangle(cornerRadius: DS.Radius.md).stroke(female ? DS.Color.female : DS.Color.accentLight, lineWidth: DS.Border.widthBold))
        }.frame(maxWidth: .infinity)
    }
    @MainActor private func load() async {
        onReady?(false)
        payload = nil; failed = false; women = []; resolved = nil; showingTree = false
        guard let account = authVM.currentUser?.id else { return }
        do {
            struct Params: Encodable { let p_request_id: String }
            let result: SpouseLinkPlacePayload
            if let candidate {
                if candidate.automatic {
                    result = try await SupabaseConfig.client.rpc("admin_spouse_request_place", params: Params(p_request_id: requestId.uuidString)).execute().value
                } else {
                    result = try await SupabaseConfig.client.rpc("admin_spouse_link_candidate", params: candidate.params(requestId)).execute().value
                }
            } else {
                result = try await SupabaseConfig.client.rpc("admin_spouse_request_place", params: Params(p_request_id: requestId.uuidString)).execute().value
            }
            guard !Task.isCancelled, authVM.currentUser?.id == account else { return }
            payload = result
            onReady?(result.proposed)
        } catch { if authVM.currentUser?.id == account { failed = true } }
    }
    @MainActor private func openTree() async {
        guard let id = value?.focusId, let account = authVM.currentUser?.id, !opening else { return }
        opening = true
        defer { opening = false }
        do {
            let fresh = try await WomenStore.fetch()
            guard !Task.isCancelled, authVM.currentUser?.id == account else { return }
            let place = TreePlace(tree: .women, change: .subject(id), kindLabel: "ربط الزوج", tense: .past)
            guard let result = place.resolve(TreePlaceData(men: memberVM.allMembers, women: fresh)) else { failed = true; return }
            women = fresh; resolved = result; showingTree = true
        } catch { if authVM.currentUser?.id == account { failed = true } }
    }
}

private struct SpouseLinkCoupleStem: Shape {
    let hasChildren: Bool
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        if hasChildren {
            path.move(to: CGPoint(x: rect.midX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        }
        return path
    }
}

/// The exact chosen targets are shared by the read-only preview and the final mutation.
struct SpouseLinkCandidate: Identifiable {
    let id = UUID()
    var targetId: UUID? = nil
    var wifeNodeId: UUID? = nil
    var fatherId: UUID? = nil
    var firstName: String? = nil
    var automatic: Bool { targetId == nil && fatherId == nil }
    func params(_ requestId: UUID) -> [String: String] {
        var p = ["p_request_id": requestId.uuidString]
        if let targetId { p["p_target_id"] = targetId.uuidString }
        if let wifeNodeId { p["p_wife_node_id"] = wifeNodeId.uuidString }
        if let fatherId { p["p_father_id"] = fatherId.uuidString }
        if let firstName { p["p_first_name"] = firstName }
        return p
    }
}

struct SpouseLinkCandidateBox: View {
    let requestId: UUID
    let candidate: SpouseLinkCandidate
    let onConfirm: () -> Void
    let onCancel: () -> Void
    @State private var ready = false
    var body: some View {
        DSComposer(title: "معاينة الربط قبل الموافقة", subtitle: "راجع الاسمين ومكانهما بالشجرة قبل الحفظ",
                   icon: "person.2.fill", tint: AppSection.tree.ink,
                   actionTitle: "موافقة وتأكيد الربط", canSubmit: ready,
                   onSubmit: onConfirm, onCancel: onCancel) {
            SpouseLinkPlaceSection(requestId: requestId, candidate: candidate, onReady: { ready = $0 })
        }
    }
}
