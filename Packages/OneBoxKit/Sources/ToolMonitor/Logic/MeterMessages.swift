import Foundation

/// MeterMessages 是「电量」一节上固定的中文，与 Web 的 `ElectricitySection.vue`、`electricity.ts` 逐字一致
/// （`scripts/ios-app-strings.test.mjs` 守着）。含数字的句子是 `static func` 模板，不在守卫范围内，但措辞同样照抄 Web。
public enum MeterMessages {
    public static let title = "电量"
    public static let subtitle = "· 智能插座"
    public static let loadFailureTitle = "无法读取电量"
    public static let refreshFailureTitle = "电量刷新失败"

    public static let tilePower = "功率"
    public static let tileToday = "今日"
    public static let tileMonth = "本月"
    public static let powerTitle = "功率 · 最近 12 小时"
    public static let powerSeries = "功率"

    public static let usageTitle = "用电量"
    public static let usageByLabel = "统计口径"
    public static let byDay = "按日"
    public static let byMonth = "按月"
    public static let previousMonth = "上一个月"
    public static let nextMonth = "下一个月"
    public static let lastTwelveMonths = "最近 12 个月"

    public static let listeningOff = "还没有开启接收：在「系统管理」的「智能插座」里填上 MQTT 监听地址，再把插座的 MQTT 服务器指向这台机器。"
    public static let connectedWaiting = "插座已连接，等第一次上报…"

    /// retryNote 把失败原因和「会继续重试」接在一起。
    public static func retryNote(_ reason: String) -> String { "\(reason)，会继续自动重试" }
    /// total 是用电量一栏右边的合计。
    public static func total(_ kwh: String) -> String { "合计 \(kwh)" }
    public static func connected(ago: String) -> String { "插座已连接 · \(ago)上报" }
    public static func waitingToConnect(address: String) -> String { "正在监听 \(address)，等插座连上来…" }
    public static func disconnected(ago: String) -> String { "插座已断开 · 最后一次上报：\(ago)" }
    public static func voltage(_ volts: String) -> String { "电压 \(volts) V" }
    public static func current(_ amps: String) -> String { "电流 \(amps) A" }
    /// barSummary 是柱图给读屏软件的描述：画出来的东西没有文字可读，这一句把统计的范围与合计说出来。
    public static func barSummary(scope: String, total: String) -> String { "\(scope)的用电量，合计 \(total)" }
    public static func dailyScope(month: String) -> String { "\(month)每天" }
    public static let monthlyScope = "最近 12 个月每月"
}
