import UIKit

/// OrientationController 管 App 的屏幕方向：默认强制竖屏，只有远程桌面页显式放开时才允许竖屏与左右横屏。
///
/// 真正回答系统支持哪些方向的是 App 的 `UIApplicationDelegate`，它读 `shared.supportedOrientations`；
/// 策略变化时这里请求当前窗口场景更新方向，离开放开的页面就立刻转回竖屏。
@MainActor
public final class OrientationController {
    /// shared 是 App 唯一的控制器：AppDelegate 与工具页读的是同一份状态。
    public static let shared = OrientationController(applyGeometry: { mask in
        OrientationController.liveApply(mask)
    })

    /// 放开时允许的方向与 Info.plist 里声明的一致（竖屏加左右横屏，不含倒置）。
    public static let landscapeAllowed: UIInterfaceOrientationMask = [.portrait, .landscapeLeft, .landscapeRight]
    /// 除明确放开的页面外一律竖屏。
    public static let portraitOnly: UIInterfaceOrientationMask = .portrait

    /// allowsLandscape 表示当前可见页是否放开了横屏；默认是假，启动与登录页都不会转横屏。
    public private(set) var allowsLandscape = false

    /// supportedOrientations 供 `UIApplicationDelegate` 回答系统此刻支持哪些方向。
    public var supportedOrientations: UIInterfaceOrientationMask {
        allowsLandscape ? Self.landscapeAllowed : Self.portraitOnly
    }

    private let applyGeometry: @MainActor (UIInterfaceOrientationMask) -> Void

    /// init 只给测试注入假的窗口更新；生产代码用 `shared`。
    init(applyGeometry: @escaping @MainActor (UIInterfaceOrientationMask) -> Void) {
        self.applyGeometry = applyGeometry
    }

    /// setAllowsLandscape 由远程桌面页报告自己是否在屏幕上（还要结合所在标签是否正在显示）；
    /// 重复相同的值直接忽略，免得无意义地请求窗口场景。
    public func setAllowsLandscape(_ allowed: Bool) {
        guard allowed != allowsLandscape else { return }
        allowsLandscape = allowed
        applyGeometry(supportedOrientations)
    }

    /// reset 复位为竖屏：外壳消失（退出登录、换人）时调用，不让某个页面的放开状态带到登录页。
    public func reset() {
        setAllowsLandscape(false)
    }

    /// liveApply 请求当前前台窗口场景按 `mask` 更新方向：先让根控制器重问支持方向，再请求场景转动。
    /// 传给 `requestGeometryUpdate` 的 mask 决定放开时按设备朝向选择横屏还是竖屏，锁竖屏时立即转回竖屏。
    private static func liveApply(_ mask: UIInterfaceOrientationMask) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let active = scenes.first(where: { $0.activationState == .foregroundActive })
        guard let scene = active ?? scenes.first else { return }
        for window in scene.windows {
            refreshSupportedOrientations(of: window.rootViewController)
        }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { _ in }
    }

    /// refreshSupportedOrientations 让根控制器与其上呈示的控制器都重新询问支持方向；
    /// 只看根控制器时，弹层还在屏幕上会继续按旧方向回答。
    private static func refreshSupportedOrientations(of controller: UIViewController?) {
        guard let controller else { return }
        controller.setNeedsUpdateOfSupportedInterfaceOrientations()
        refreshSupportedOrientations(of: controller.presentedViewController)
    }
}
