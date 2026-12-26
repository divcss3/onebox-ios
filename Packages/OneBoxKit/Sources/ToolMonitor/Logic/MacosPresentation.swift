import Foundation
import OneBoxCore

/// MacosPresentation 把 Windows 状态里 macOS 虚拟机的探测结果整理成顶部卡片上要写的字与按钮状态，
/// 对应 Web 的 `MacosManager.vue`。
public enum MacosPresentation {
    /// statusText 是状态圆点旁的文字：加载中、Windows 不在线、探测中、在线或离线。
    public static func statusText(_ status: WindowsStatus?) -> String {
        guard let status else { return MacosMessages.statusLoading }
        if !status.online { return MacosMessages.statusWindowsOffline }
        guard let online = status.macosOnline else { return MacosMessages.statusProbing }
        return online ? MacosMessages.statusOnline : MacosMessages.statusOffline
    }

    /// statusTone 是圆点语气：在线绿色，探测中琥珀，其余灰色；真正结论永远在旁边的文字里。
    public static func statusTone(_ status: WindowsStatus?) -> NoteTone {
        guard let status, status.online else { return .idle }
        guard let online = status.macosOnline else { return .warn }
        return online ? .ok : .idle
    }

    public static func canManage(_ status: WindowsStatus?) -> Bool {
        status?.online == true
    }

    /// pendingText 说明队列里上一条命令还在等待 Windows 领取；共用的命令队列没空时启停按钮都要禁用。
    public static func pendingText(_ status: WindowsStatus?) -> String? {
        WindowsPowerPresentation.pendingText(status)
    }

    public static func label(_ action: WindowsMacosAction) -> String {
        switch action {
        case .start: MacosMessages.start
        case .stop: MacosMessages.stop
        }
    }

    public static func sent(_ action: WindowsMacosAction) -> String {
        switch action {
        case .start: MacosMessages.startSent
        case .stop: MacosMessages.stopSent
        }
    }

    /// confirmAlertTitle 是 iOS 系统确认弹窗的标题（iOS 独有）。
    public static func confirmAlertTitle(_ action: WindowsMacosAction) -> String {
        switch action {
        case .start: MacosMessages.startConfirmTitle
        case .stop: MacosMessages.stopConfirmTitle
        }
    }
}
