/// PowerMessages 是电源两个按钮的固定文案，逐字取自 Web 的 `PowerButtons.vue`；后端的拒绝原因由服务器给，不在这里写。
enum PowerMessages {
    /// 电源一块的标题。iOS 独有：Web 把两个按钮放在页面顶部的工具栏里，没有标题。
    static let sectionTitle = "电源"

    static let rebootLabel = "重启"
    static let poweroffLabel = "关机"

    static let rebootTitle = "重启服务器"
    static let poweroffTitle = "关闭服务器"

    static let rebootHint = "服务器重新启动，页面会断线一两分钟，开机后自己恢复。"
    static let poweroffHint = "服务器关机，不会自己回来：要有人到机器旁按电源键才能再开机。关机期间站点、隧道和每天的微软积分都会停。"

    static let rebootSent = "已发出重启请求，服务器马上开始重启，页面会在它回来后自动恢复"
    static let poweroffSent = "已发出关机请求，服务器马上关机；要再开机，得有人到机器旁按电源键"

    /// confirm 是第二步按钮上的字：Web 里是 `确认${label}`。
    static func confirm(_ label: String) -> String { "确认\(label)" }
}
