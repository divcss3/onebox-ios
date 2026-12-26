import Foundation

/// MacosMessages 是服务器监控页 Windows 主机顶部 macOS 虚拟机管理的固定中文，与 Web 的 `MacosManager.vue`、
/// `windowsCommands.ts` 逐字一致（`scripts/ios-app-strings.test.mjs` 守着）。带「iOS 独有」的是系统确认弹窗上 Web 没有的字。
public enum MacosMessages {
    public static let title = "macOS 虚拟机"
    public static let statusOnline = "在线"
    public static let statusOffline = "离线"
    public static let statusProbing = "探测中…"
    public static let statusWindowsOffline = "Windows 不在线"
    public static let statusLoading = "正在加载…"
    public static let start = "启动 macOS"
    public static let stop = "关机 macOS"
    public static let startHint =
        "在 Windows 上执行 reims-go vm start macos-tahoe 启动 macOS 虚拟机，之后等探测确认在线。"
    public static let stopHint =
        "在 Windows 上执行 reims-go vm stop macos-tahoe 关机 macOS 虚拟机，里面没保存的内容可能丢失。"
    public static let startSent = "已发出启动 macOS 的请求，Windows 下次上报时会收到并执行"
    public static let stopSent = "已发出关机 macOS 的请求，Windows 下次上报时会收到并执行"

    /// iOS 独有：系统确认弹窗的取消按钮（Web 在卡片上点按钮即发请求）。
    public static let alertCancel = "取消"
    /// iOS 独有：系统确认弹窗的标题（Web 在卡片上点按钮即发请求）。
    public static let startConfirmTitle = "启动 macOS？"
    /// iOS 独有：系统确认弹窗的标题（Web 在卡片上点按钮即发请求）。
    public static let stopConfirmTitle = "关机 macOS？"
}
