/// PowerPresentation 是电源两个动作各自的字：按钮上的、读屏念的、说明后果的与请求发出后的提示。
public enum PowerPresentation {
    public static func label(_ action: PowerAction) -> String {
        switch action {
        case .reboot: PowerMessages.rebootLabel
        case .poweroff: PowerMessages.poweroffLabel
        }
    }

    /// title 是这一项的完整名字：按钮上只有两个字，读屏软件与说明的标题用它。
    public static func title(_ action: PowerAction) -> String {
        switch action {
        case .reboot: PowerMessages.rebootTitle
        case .poweroff: PowerMessages.poweroffTitle
        }
    }

    /// hint 说清这一项的后果：手机上没有悬停，Web 放在悬停提示里的话直接写在页面上。
    public static func hint(_ action: PowerAction) -> String {
        switch action {
        case .reboot: PowerMessages.rebootHint
        case .poweroff: PowerMessages.poweroffHint
        }
    }

    /// sent 是请求被服务器收下之后的提示：只能说「已发出」，执行与否服务器自己也不知道。
    public static func sent(_ action: PowerAction) -> String {
        switch action {
        case .reboot: PowerMessages.rebootSent
        case .poweroff: PowerMessages.poweroffSent
        }
    }

    /// confirmTitle 是确认那一步按钮上的字。
    public static func confirmTitle(_ action: PowerAction) -> String {
        PowerMessages.confirm(label(action))
    }
}
