/// PowerPresentation 是电源两个动作各自的字：菜单项与弹窗确认键上的、系统确认弹窗的标题与请求发出后的提示。
public enum PowerPresentation {
    public static func label(_ action: PowerAction) -> String {
        switch action {
        case .reboot: PowerMessages.rebootLabel
        case .poweroff: PowerMessages.poweroffLabel
        }
    }

    /// sent 是请求被服务器收下之后的提示：只能说「已发出」，执行与否服务器自己也不知道。
    public static func sent(_ action: PowerAction) -> String {
        switch action {
        case .reboot: PowerMessages.rebootSent
        case .poweroff: PowerMessages.poweroffSent
        }
    }

    /// confirmAlertTitle 是 iOS 系统确认弹窗的标题。
    public static func confirmAlertTitle(_ action: PowerAction) -> String {
        switch action {
        case .reboot: PowerMessages.rebootConfirmAlertTitle
        case .poweroff: PowerMessages.poweroffConfirmAlertTitle
        }
    }
}
