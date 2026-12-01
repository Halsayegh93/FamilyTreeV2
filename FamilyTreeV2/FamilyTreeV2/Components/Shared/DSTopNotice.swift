import SwiftUI
import UIKit
import Combine

// MARK: - DSTopNotice — الرسالة العلوية (طلب المالك ٢٠٢٦-١٢-٠١ «خلها رسالة علوية»)
//
// رسالة قصيرة تنزل من أعلى تحت شريط الحالة: رمز + عنوان + سطر، بلا زرّ. تختفي وحدها بعد `DS.TopNotice.hold` ثوانٍ، والضغط
// عليها أو سحبها لأعلى يغلقها. لا تحجب الشاشة: نافذة مستقلّة تمرّر كل لمسة خارج الرسالة نفسها، ولا تأخذ لوحة المفاتيح.
// واحدة في كل مرة — عرضها ثانيةً يبدّل نصّها ويعيد المهلة (لا تتكدّس). القارئ الصوتي يعلنها. «تقليل الحركة»: تلاشٍ فقط.
// أول استعمال: «لا يوجد اتصال بالإنترنت / حاول مرة أخرى.» لكل إجراء بلا اتصال (`NetworkMonitor.requireOnline()`).
// لحظة النجاح تبقى `DSMomentToast`، والمربّعات `dsAlert` كما هي.

@MainActor
enum DSTopNotice {
    private static let model = DSTopNoticeModel()
    private static var window: DSTopNoticeWindow?
    private static var holdTask: Task<Void, Never>?
    private static var hideTask: Task<Void, Never>?

    /// «لا يوجد اتصال بالإنترنت / حاول مرة أخرى.» — رسالة كل إجراء بلا اتصال
    static func showOffline() {
        show(icon: "wifi.slash",
             title: L10n.t("لا يوجد اتصال بالإنترنت", "No Internet Connection"),
             message: L10n.t("حاول مرة أخرى.", "Try again."))
    }

    /// يعرض الرسالة — وإن كانت ظاهرة يبدّل نصّها ويعيد مهلتها
    static func show(icon: String, title: String, message: String? = nil, tint: Color? = nil) {
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive })
            ?? UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first
        else { return }
        hideTask?.cancel()
        hideTask = nil
        model.content = DSTopNoticeModel.Content(icon: icon, title: title, message: message, tint: tint ?? DS.Color.warning)
        let w = window ?? makeWindow(in: scene)
        w.overrideUserInterfaceStyle = DSPopupPresenter.appInterfaceStyle(in: scene)
        w.isHidden = false
        window = w
        if !model.visible {
            withAnimation(UIAccessibility.isReduceMotionEnabled ? DSMotion.fade : DS.Anim.bouncy) { model.visible = true }
        }
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        UIAccessibility.post(notification: .announcement, argument: model.content?.spoken)
        holdTask?.cancel()
        holdTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(DS.TopNotice.hold * 1_000_000_000))
            guard !Task.isCancelled else { return }
            dismiss()
        }
    }

    /// يصعد ويختفي (الضغط، السحب لأعلى، انتهاء المهلة)
    static func dismiss() {
        holdTask?.cancel()
        holdTask = nil
        guard model.visible else { return }
        window?.bannerFrame = .zero   // اللمس يمرّ للتطبيق فوراً أثناء الاختفاء
        withAnimation(UIAccessibility.isReduceMotionEnabled ? DSMotion.fade : DS.Anim.smooth) { model.visible = false }
        hideTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(DS.MomentToast.fadeOut * 1_000_000_000))
            guard !Task.isCancelled, !model.visible else { return }
            window?.isHidden = true
        }
    }

    private static func makeWindow(in scene: UIWindowScene) -> DSTopNoticeWindow {
        let lang = LanguageManager.shared
        let root = DSTopNoticeView(model: model,
                                   onFrame: { frame in window?.bannerFrame = model.visible ? frame : .zero },
                                   dismiss: { dismiss() })
            .environment(\.layoutDirection, lang.layoutDirection)
            .environment(\.locale, lang.locale)
            .font(DS.Font.body)
        let host = UIHostingController(rootView: root)
        host.view.backgroundColor = .clear
        let w = DSTopNoticeWindow(windowScene: scene)
        // فوق المربّعات والتنبيهات (`DSPopupPresenter` = .alert + 1) وتحت غطاء «لا يوجد اتصال» (`OfflineHold` = .alert + 2)
        w.windowLevel = UIWindow.Level(rawValue: UIWindow.Level.alert.rawValue + 1.5)
        w.backgroundColor = .clear
        w.rootViewController = host
        return w
    }
}

/// المحتوى والظهور — نموذج واحد للنافذة الواحدة
@MainActor
final class DSTopNoticeModel: ObservableObject {
    struct Content: Equatable {
        let icon: String
        let title: String
        let message: String?
        let tint: Color
        /// القارئ الصوتي: العنوان ثم السطر
        var spoken: String { [title, message].compactMap { $0 }.joined(separator: L10n.t("، ", ", ")) }
    }
    @Published var content: Content?
    @Published var visible = false
}

/// نافذة لا تلتقط إلا اللمس على الرسالة نفسها — ما سواها يصل للتطبيق تحتها
final class DSTopNoticeWindow: UIWindow {
    var bannerFrame: CGRect = .zero
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        bannerFrame.contains(point)
    }
}

private struct DSTopNoticeView: View {
    @ObservedObject var model: DSTopNoticeModel
    let onFrame: (CGRect) -> Void
    let dismiss: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drag: CGFloat = 0

    var body: some View {
        VStack(spacing: 0) {
            if model.visible, let content = model.content {
                banner(content)
                    .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
    }

    private func banner(_ content: DSTopNoticeModel.Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: DS.TopNotice.radius, style: .continuous)
        return HStack(spacing: DS.Spacing.md) {
            Image(systemName: content.icon)
                .dsGlyph(DS.TopNotice.glyph, weight: .semibold)
                .foregroundColor(content.tint)
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text(content.title)
                    .dsFont(.rowTitle)
                    .foregroundColor(DS.Color.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                if let message = content.message {
                    Text(message)
                        .dsFont(.footnote)
                        .foregroundColor(DS.Color.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, DS.MomentToast.padding)
        .padding(.vertical, DS.Spacing.sm)
        .frame(minHeight: DS.MomentToast.minHeight)
        .frame(maxWidth: DS.TopNotice.maxWidth)
        .background(shape.fill(DS.Color.surface))
        .overlay(shape.strokeBorder(DS.Color.textTertiary.opacity(DS.Opacity.cardStroke), lineWidth: DS.Border.width))
        .dsCardShadow()
        .contentShape(shape)
        // مساحة اللمس = إطار الرسالة نفسها في النافذة (الضغط والسحب) — ما سواه يمرّ للتطبيق
        .background(GeometryReader { geo in
            Color.clear
                .onAppear { onFrame(geo.frame(in: .global)) }
                .onChange(of: geo.frame(in: .global)) { onFrame($0) }
                .onDisappear { onFrame(.zero) }
        })
        .offset(y: min(0, drag))
        .onTapGesture(perform: dismiss)
        .gesture(
            DragGesture(minimumDistance: DS.Spacing.xs)
                .onChanged { drag = $0.translation.height }
                .onEnded { value in
                    if value.translation.height < -DS.TopNotice.dismissDrag { dismiss() }
                    withAnimation(reduceMotion ? DSMotion.fade : DS.Anim.smooth) { drag = 0 }
                }
        )
        .padding(.top, DS.MomentToast.topInset)
        .padding(.horizontal, DS.Spacing.lg)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(content.spoken)
        .accessibilityAddTraits(.isStaticText)
        .accessibilityAction { dismiss() }
    }
}
