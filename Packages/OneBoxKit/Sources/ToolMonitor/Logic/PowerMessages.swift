/// PowerMessages 是电源两个动作的固定文案：菜单项与提示逐字取自 Web 的 `PowerButtons.vue`，系统弹窗的文字是 iOS 独有的；
/// 后端的拒绝原因由服务器给，不在这里写。
enum PowerMessages {
    static let rebootLabel = "重启"
    static let poweroffLabel = "关机"

    static let rebootSent = "已发出重启请求，服务器马上开始重启，页面会在它回来后自动恢复"
    static let poweroffSent = "已发出关机请求，服务器马上关机；要再开机，得有人到机器旁按电源键"

    /// iOS 独有：系统确认弹窗的取消按钮（Web 用两步按钮，不用弹窗）。
    static let alertCancel = "取消"
    /// iOS 独有：系统确认弹窗的标题（Web 用两步按钮，不用弹窗）。
    static let rebootConfirmAlertTitle = "重启服务器？"
    /// iOS 独有：系统确认弹窗的标题（Web 用两步按钮，不用弹窗）。
    static let poweroffConfirmAlertTitle = "关机？"
}
