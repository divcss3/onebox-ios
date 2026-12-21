import SwiftUI
import UIKit

/// ToastOverlayHost 把 ToastHost 挂到当前场景上的一个独立透明窗口里，窗口层级高于弹层与系统 alert。
///
/// SwiftUI 的 `.sheet` 在另一个展示层，挂在页面上的 `.overlay` 会被它盖住；独立窗口放在 `.alert + 1`，
/// 并且只让提示卡片那几块接住触摸，其余位置交给下面的页面与弹层。整个登录期间只放一个，外壳消失时跟着销毁。
public struct ToastOverlayHost: View {
    private let center: ToastCenter
    @Environment(\.colorScheme) private var colorScheme

    public init(_ center: ToastCenter) {
        self.center = center
    }

    public var body: some View {
        ToastSceneAnchor(center: center, colorScheme: colorScheme)
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
    }
}

private struct ToastSceneAnchor: UIViewRepresentable {
    let center: ToastCenter
    let colorScheme: ColorScheme

    func makeUIView(context: Context) -> ToastAnchorView {
        let view = ToastAnchorView()
        view.toastCenter = center
        view.colorScheme = colorScheme
        return view
    }

    func updateUIView(_ view: ToastAnchorView, context: Context) {
        view.toastCenter = center
        view.colorScheme = colorScheme
        view.attach()
    }

    static func dismantleUIView(_ uiView: ToastAnchorView, coordinator: ()) {
        uiView.detach()
    }
}

@MainActor
private final class ToastAnchorView: UIView {
    weak var toastCenter: ToastCenter?
    var colorScheme: ColorScheme = .light

    override func didMoveToWindow() {
        super.didMoveToWindow()
        attach()
    }

    /// attach 只在视图已经落进主窗口时挂上浮层窗口；`updateUIView` 时可能还不在窗口里，等 `didMoveToWindow` 再来一次。
    func attach() {
        guard let toastCenter, let scene = window?.windowScene else { return }
        ToastOverlayCoordinator.shared.attach(center: toastCenter, to: scene, colorScheme: colorScheme)
    }

    func detach() {
        guard let toastCenter else { return }
        ToastOverlayCoordinator.shared.detach(center: toastCenter)
    }
}

@MainActor
private final class ToastOverlayCoordinator {
    static let shared = ToastOverlayCoordinator()

    private var window: ToastOverlayWindow?
    private var hosting: UIHostingController<ToastWindowRoot>?
    private var regions: ToastHitRegions?
    private var center: ToastCenter?

    func attach(center: ToastCenter, to scene: UIWindowScene, colorScheme: ColorScheme) {
        if let window, self.center === center, window.windowScene === scene {
            apply(colorScheme, to: window)
            return
        }
        teardown()
        let regions = ToastHitRegions()
        let root = ToastWindowRoot(center: center, regions: regions)
        let hosting = UIHostingController(rootView: root)
        hosting.view.backgroundColor = .clear
        hosting.view.isOpaque = false
        let window = ToastOverlayWindow(windowScene: scene, regions: regions)
        window.rootViewController = hosting
        window.backgroundColor = .clear
        window.isOpaque = false
        window.windowLevel = ToastOverlayWindow.overlayLevel
        apply(colorScheme, to: window)
        window.isHidden = false
        self.regions = regions
        self.hosting = hosting
        self.window = window
        self.center = center
    }

    func detach(center: ToastCenter) {
        guard self.center === center else { return }
        teardown()
    }

    private func teardown() {
        window?.isHidden = true
        window?.rootViewController = nil
        window = nil
        hosting = nil
        regions?.clear()
        regions = nil
        center = nil
    }

    /// apply 让浮层窗口跟着主界面的外观（包括 Debug 样张与界面测试里强制的浅色/深色）。
    private func apply(_ colorScheme: ColorScheme, to window: UIWindow) {
        window.overrideUserInterfaceStyle = colorScheme == .dark ? .dark : .light
    }
}

private struct ToastWindowRoot: View {
    let center: ToastCenter
    let regions: ToastHitRegions

    var body: some View {
        ToastHost(center)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .environment(\.toastHitRegions, regions)
            .onChange(of: center.toasts) { _, toasts in
                if toasts.isEmpty { regions.clear() }
            }
    }
}

private final class ToastOverlayWindow: UIWindow {
    /// overlayLevel 比系统 alert 高一档，才能盖在 SwiftUI 弹层与 alert 之上。
    static let overlayLevel = UIWindow.Level(rawValue: UIWindow.Level.alert.rawValue + 1)

    private let regions: ToastHitRegions

    init(windowScene: UIWindowScene, regions: ToastHitRegions) {
        self.regions = regions
        super.init(windowScene: windowScene)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var canBecomeKey: Bool { false }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard regions.contains(point) else { return nil }
        return super.hitTest(point, with: event)
    }
}
