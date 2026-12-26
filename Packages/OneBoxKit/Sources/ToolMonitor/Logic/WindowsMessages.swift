import Foundation

/// WindowsMessages 是服务器监控页 Windows 主机部分的固定中文，与 Web 的 `MonitorView.vue`、`WindowsMonitor.vue`、
/// `WindowsPowerButton.vue`、`EnvironmentSection.vue` 逐字一致（`scripts/ios-app-strings.test.mjs` 守着）。
/// 含数字或主机名的句子是 `static func` 模板，不在守卫范围内，但措辞同样照抄 Web；iOS 独有的几条已标注。
public enum WindowsMessages {
    // MARK: 主机切换

    public static let hostLabel = "监控的主机"
    public static let linux = "Linux"
    public static let windows = "Windows · 主力机"
    public static let defaultName = "主力机"

    public static func linuxWithName(_ hostname: String) -> String { "Linux · \(hostname)" }

    // MARK: 页面

    public static let loadFailureTitle = "无法读取 Windows 状态"
    public static let refreshFailureTitle = "Windows 状态刷新失败"
    public static let lastReading = "最后读数"
    public static let specsTitle = "Windows 规格"
    public static let specSystemVersion = "系统版本"
    public static let specSystemDisk = "系统盘"
    public static let specAgentVersion = "程序版本"
    public static let memorySwap = "虚拟内存"

    public static let neverTitle = "还没有收到 Windows 上报"
    public static let neverBody =
        "在这台 Windows 上安装并启动 OneBox Windows 程序，填好服务器地址和设备密钥后，这里会出现 CPU、内存、网络、磁盘与电源操作。Windows 插座的电量仍可在下面查看。"

    /// specsLabel 是状态胶囊给读屏软件的名字：点开能看到 Windows 规格，括号里是此刻的机器说明。
    public static func specsLabel(_ pill: String) -> String { "Windows 规格：\(pill)" }

    /// retryNote 把失败原因和「会继续重试」接在一起。
    public static func retryNote(_ reason: String) -> String { "\(reason)，会继续自动重试" }

    /// notConnected 是尚未收到过 Windows 上报时的状态胶囊。
    public static func notConnected(_ name: String) -> String { "\(name) · 尚未连接" }

    /// offlinePill 是离线时状态胶囊里的说明。
    public static func offlinePill(host: String, ago: String) -> String { "\(host) · 离线 · 上次上报 \(ago)" }
    public static func onlinePill(host: String, online: String, system: String) -> String {
        "\(host) · 在线 \(online) · \(system)"
    }

    public static func offlineNotice(ago: String) -> String {
        "Windows 当前离线，下面是 \(ago)最后一次上报的数据；在线状态恢复后会自动刷新。"
    }

    public static func channelListenError(_ reason: String) -> String {
        "Windows 上报端口没有在监听：\(reason)。请到「系统管理 → Windows 主机」检查监听地址和设备密钥。"
    }

    public static let channelNotOpen =
        "还没有打开 Windows 上报端口：请到「系统管理 → Windows 主机」填写监听地址与设备密钥，然后启动 Windows 程序。"
    public static let channelNotConfigured =
        "还没有配置 Windows 上报端口：请到「系统管理 → Windows 主机」填写监听地址和设备密钥，然后在 Windows 上启动 OneBox Windows 程序。"

    public static func staleNote(seconds: Int) -> String {
        "Windows 已超过 \(seconds) 秒没有上报新数据，下面的读数可能已经过期。"
    }

    // MARK: 环境与能耗（Windows 插座）

    public static let envTodayUsage = "今日用电"
    public static let envMonthUsage = "本月用电"
    public static let envTodayTotal = "今日累计"
    public static let envMonthTotal = "本月累计"

    // MARK: Windows 电源

    public static let powerTitle = "Windows 电源管理"
    public static let powerButtonLabel = "Windows 电源操作"
    public static let powerButtonHint = "唤醒、重启、睡眠或关闭 Windows"
    public static let powerCancel = "取消"
    public static let powerReboot = "重启 Windows"
    public static let powerSleep = "睡眠 Windows"
    public static let powerShutdown = "关闭 Windows"
    public static let powerWake = "开机 / 唤醒 Windows"

    public static let wakeHint =
        "通过网线发送网络唤醒包。需要 Windows 的主板和有线网卡已开启网络唤醒，并关闭快速启动；发出后通常要等十几秒才会显示在线。"
    public static let rebootHint =
        "Windows 会立即重启，没保存的内容可能丢失；重启期间页面会先显示离线，程序启动后自动恢复。"
    public static let shutdownHint =
        "Windows 会立即关机，没保存的内容可能丢失；关机后这里只能再发网络唤醒包让它开机。"
    public static let sleepHint =
        "Windows 会进入睡眠，正在跑的任务会暂停；之后可以在这里发网络唤醒包，或在电脑旁按电源键唤醒。"
    public static let noMac =
        "还没有拿到这台 Windows 有线网卡的 MAC 地址：先让 Windows 程序成功上报一次，或在「系统管理 → Windows 主机」里填写，才能网络唤醒。"

    public static let wakeSent = "已发出网络唤醒包，Windows 上线后这里会自动显示在线"
    public static let rebootSent = "已发出重启请求，Windows 下次上报时会收到并执行"
    public static let shutdownSent = "已发出关机请求，Windows 下次上报时会收到并执行"
    public static let sleepSent = "已发出睡眠请求，Windows 下次上报时会收到并执行"

    public static func confirming(_ hostname: String) -> String { "\(hostname) · 请确认操作" }
    public static func offlineDescription(_ hostname: String) -> String { "\(hostname) · 当前不在线" }
    public static func pendingReboot() -> String {
        "上一条重启请求还在等待 Windows 接收（最多 30 秒）。"
    }
    public static func pendingShutdown() -> String {
        "上一条关机请求还在等待 Windows 接收（最多 30 秒）。"
    }
    public static func pendingSleep() -> String {
        "上一条睡眠请求还在等待 Windows 接收（最多 30 秒）。"
    }
    public static func pendingMacosStart() -> String {
        "上一条启动 macOS 的请求还在等待 Windows 接收（最多 30 秒）。"
    }
    public static func pendingMacosStop() -> String {
        "上一条关机 macOS 的请求还在等待 Windows 接收（最多 30 秒）。"
    }

    /// iOS 独有：系统确认弹窗的标题（Web 在「Windows 电源管理」弹窗里点按钮即发）。
    public static let rebootConfirmTitle = "重启 Windows？"
    /// iOS 独有：系统确认弹窗的标题（Web 在「Windows 电源管理」弹窗里点按钮即发）。
    public static let shutdownConfirmTitle = "关闭 Windows？"
    /// iOS 独有：系统确认弹窗的标题（Web 在「Windows 电源管理」弹窗里点按钮即发）。
    public static let wakeConfirmTitle = "唤醒 Windows？"
    /// iOS 独有：系统确认弹窗的标题（Web 在「Windows 电源管理」弹窗里点按钮即发）。
    public static let sleepConfirmTitle = "睡眠 Windows？"
}
