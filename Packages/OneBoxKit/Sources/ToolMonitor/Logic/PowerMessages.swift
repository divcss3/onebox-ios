/// PowerMessages 是电源两个动作的固定文案：发出后的提示逐字取自 Web 的 `PowerButton.vue`，
/// 菜单项用较短的「重启」「关机」，系统确认弹窗的标题与「取消」是 iOS 独有的；后端的拒绝原因由服务器给，不在这里写。
enum PowerMessages {
    static let rebootLabel = "重启"
    static let poweroffLabel = "关机"

    static let rebootSent = "已发出重启请求，服务器马上开始重启，页面会在它回来后自动恢复"
    static let poweroffSent = "已发出关机请求，服务器马上关机；要再开机，得有人到机器旁按电源键"

    /// iOS 独有：系统确认弹窗的取消按钮（Web 在「电源管理」弹窗底部放取消）。
    static let alertCancel = "取消"
    /// iOS 独有：系统确认弹窗的标题（Web 在「电源管理」弹窗里写明机器与请确认操作）。
    static let rebootConfirmAlertTitle = "重启服务器？"
    /// iOS 独有：系统确认弹窗的标题（Web 在「电源管理」弹窗里写明机器与请确认操作）。
    static let poweroffConfirmAlertTitle = "关机？"
}
