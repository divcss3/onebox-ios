import Foundation

/// MonitorMessages 是服务器监控页上固定的中文，除标了「iOS 独有」的几条，都与 Web 的 `MonitorView.vue`、`OverviewCards.vue`、
/// `CoreBars.vue`、`TrendCard.vue`、`constants.ts`、`trends.ts` 逐字一致
/// （`scripts/ios-app-strings.test.mjs` 守着）。含数字的句子是 `static func` 模板，不在守卫范围内，但措辞同样照抄 Web。
public enum MonitorMessages {
    // MARK: 时间范围

    public static let rangeLabel = "时间范围"
    public static let rangeLive = "实时"
    public static let rangeHour = "1 小时"
    public static let rangeDay = "24 小时"
    public static let rangeWeek = "7 天"

    public static let windowLive = "最近 5 分钟"
    public static let windowHour = "最近 1 小时"
    public static let windowDay = "最近 24 小时"
    public static let windowWeek = "最近 7 天"

    // MARK: 读取

    public static let loadFailureTitle = "无法读取服务器指标"
    public static let refreshFailureTitle = "刷新失败"

    /// retryNote 把失败原因和「会继续重试」接在一起。
    public static func retryNote(_ reason: String) -> String { "\(reason)，会继续自动重试" }

    /// staleNote 在采样停滞时提醒读数可能过期。
    public static func staleNote(seconds: Int) -> String {
        "服务器已有 \(seconds) 秒没有采到新数据，下面的读数可能已经过期。"
    }

    // MARK: 页面骨架

    public static let overviewTitle = "资源概览"
    public static let trendsTitle = "趋势"
    public static let noData = "暂无数据"

    public static func kernel(_ name: String) -> String { "内核 \(name)" }
    public static func uptime(_ duration: String) -> String { "已运行 \(duration)" }
    /// trendsWindow 是趋势小标题旁写明的时长。
    public static func trendsWindow(_ window: String) -> String { "· \(window)" }

    // MARK: 概览卡

    public static let cardCpu = "CPU"
    public static let cardMemory = "内存"
    public static let cardNetwork = "网络"
    public static let cardDisk = "磁盘"

    public static let cpuUsage = "CPU 使用率"
    public static let factTemperature = "温度"
    public static let factSwap = "交换区"
    public static let swapOff = "未启用"
    public static let factTotals = "累计（下行 / 上行）"
    public static let factTcp = "TCP 连接"
    public static let factRead = "读取"
    public static let factWrite = "写入"
    public static let down = "下行"
    public static let up = "上行"
    public static let legendUsed = "已用"
    public static let legendCache = "缓存"
    public static let legendFree = "空闲"
    public static let noPartitions = "没有读到磁盘分区"

    public static func cores(physical: Int, logical: Int) -> String {
        physical > 0 ? "\(physical) 物理核心 · \(logical) 逻辑核心" : "\(logical) 逻辑核心"
    }

    public static func swapUsage(used: String, total: String, percent: String) -> String {
        "\(used) / \(total)（\(percent)）"
    }

    public static func iops(_ value: Double) -> String { "\(Int(value.rounded())) IOPS" }
    public static func usageOf(_ mount: String) -> String { "\(mount) 使用率" }

    // MARK: 趋势

    public static let trendCpu = "CPU 使用率"
    public static let trendMemory = "内存使用"
    public static let trendNetwork = "网络吞吐"
    public static let trendDisk = "磁盘读写"
    public static let seriesTotal = "总使用率"
    public static let seriesUser = "用户态"
    public static let seriesSystem = "内核态"

    /// trendSummary 是图给读屏软件的描述：画出来的东西没有文字可读，这一句把当前读数说出来。
    public static func trendSummary(title: String, readings: String) -> String { "\(title)趋势，当前：\(readings)" }

    // MARK: 各核心

    public static let coresTitle = "各核心使用率"
    public static let coresAverage = "平均"
    public static func core(_ index: Int) -> String { "核心 \(index)" }
    public static func coreUsage(_ index: Int) -> String { "核心 \(index) 使用率" }
}
