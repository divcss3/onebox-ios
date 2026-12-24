import Foundation

/// MonitorMessages 是服务器监控页上固定的中文，除标了「iOS 独有」的几条，都与 Web 的 `MonitorView.vue`、`OverviewCards.vue`、
/// `CoreBars.vue`、`TrendSection.vue`、`EnvironmentSection.vue`、`PowerButton.vue`、`constants.ts`、`trends.ts`、`format.ts`
/// 逐字一致（`scripts/ios-app-strings.test.mjs` 守着）。含数字的句子是 `static func` 模板，不在守卫范围内，但措辞同样照抄 Web。
public enum MonitorMessages {
    // MARK: 时间范围

    public static let rangeLabel = "时间范围"
    public static let rangeLive = "实时"
    public static let rangeHour = "1h"
    public static let rangeDay = "24h"
    public static let rangeWeek = "7d"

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

    // MARK: 页面骨架与顶部

    public static let overviewTitle = "核心状态"
    public static let liveBadge = "实时更新"
    public static let trendSectionTitle = "趋势详情"
    public static let environmentTitle = "环境与能耗"
    public static let noData = "暂无数据"

    public static let specsTitle = "服务器规格"
    public static let specHostname = "主机名"
    public static let specOs = "操作系统"
    public static let specKernel = "内核版本"
    public static let specCpu = "处理器"
    public static let specMemory = "内存总量"
    public static let specMount = "挂载点"
    public static let specUptime = "在线时长"

    /// specsLabel 是顶部状态胶囊给读屏软件的名字：点开能看到服务器规格，括号里是此刻的机器说明。
    public static func specsLabel(_ pill: String) -> String { "服务器规格：\(pill)" }

    /// pill 是顶部状态胶囊里写的一行：主机名、在线时长与系统。
    public static func pill(_ host: String, online: String, system: String) -> String {
        "\(host) · 在线 \(online) · \(system)"
    }

    /// pillRest 是状态胶囊里主机名之后的几段，与主机名之间有分隔点。
    public static func pillRest(online: String, system: String) -> String { " · 在线 \(online) · \(system)" }

    // MARK: 概览卡

    public static let cardCpu = "CPU"
    public static let cardMemory = "内存"
    public static let cardNetwork = "网络"
    public static let cardDisk = "磁盘"

    public static let cpuUsage = "CPU 使用率"
    public static let temperature = "温度"
    public static let legendUsed = "已用"
    public static let legendCache = "缓存"
    public static let legendFree = "空闲"
    public static let swap = "Swap"
    public static let swapOff = "未启用"
    public static let down = "下行"
    public static let up = "上行"
    public static let totalPrefix = "累计"
    public static let tcpPrefix = "TCP"
    public static let readPrefix = "读取"
    public static let writePrefix = "写入"
    public static let noPartitions = "没有读到磁盘分区"
    public static let rootPartitionLabel = "根分区 /"

    public static let loadIdle = "空闲"
    public static let loadNormal = "正常"
    public static let loadBusy = "繁忙"
    public static let loadHeavy = "高负载"

    public static func cores(physical: Int, logical: Int) -> String {
        physical > 0 ? "\(physical) 物理核心 / \(logical) 逻辑核心" : "\(logical) 逻辑核心"
    }

    public static func iops(_ value: Double) -> String { "\(Int(value.rounded())) IOPS" }
    public static func usageOf(_ mount: String) -> String { "\(mount) 使用率" }
    public static func swapRatio(_ percent: String) -> String { "Swap \(percent)" }
    public static func cacheSize(_ size: String) -> String { "缓存 \(size)" }
    public static func tcpCount(_ count: Int) -> String { "TCP \(count)" }
    public static func totalTraffic(_ total: String) -> String { "累计 \(total)" }
    public static func partitionLabel(_ mount: String) -> String {
        mount == "/" ? rootPartitionLabel : "分区 \(mount)"
    }
    public static func memoryBarLabel(used: String, cache: String, free: String) -> String {
        "已用 \(used)，缓存 \(cache)，空闲 \(free)"
    }

    // MARK: 趋势

    public static let metricLabel = "趋势指标"
    public static let trendCpu = "CPU 使用率"
    public static let trendMemory = "内存使用"
    public static let trendNetwork = "网络吞吐"
    public static let trendDisk = "磁盘读写"
    public static let seriesTotal = "总计"
    public static let seriesSystem = "内核态"
    public static let seriesUser = "用户态"
    public static let seriesUsed = "已用"
    public static let seriesUsedCache = "已用+缓存"
    public static let seriesDown = "下行"
    public static let seriesUp = "上行"
    public static let seriesRead = "读取"
    public static let seriesWrite = "写入"

    /// trendSummary 是图给读屏软件的描述：画出来的东西没有文字可读，这一句把时间范围与当前读数说出来。
    public static func trendSummary(title: String, window: String, readings: String) -> String {
        "\(title)趋势（\(window)），当前：\(readings)"
    }

    // MARK: 趋势卡底部补充

    public static let footerTotal = "总计"
    public static let footerUser = "用户态"
    public static let footerKernel = "内核态"
    public static let footerTemperature = "温度"
    public static let footerSwap = "交换区 (Swap)"
    public static let footerTotalDown = "累计下行"
    public static let footerUp = "上行"
    public static let footerTcp = "TCP 连接"
    public static let footerPartition = "分区"
    public static let footerUsed = "已用"
    public static let footerCache = "缓存"
    public static let footerFree = "空闲"

    // MARK: 各核心

    public static let coresTitle = "各核心使用率"
    public static let coresAverage = "平均"
    public static func coresHeader(_ count: Int) -> String { "各核心使用率（\(count) 核）" }
    public static func core(_ index: Int) -> String { "C\(index)" }
    public static func coreUsage(_ index: Int) -> String { "核心 \(index) 使用率" }
    public static func coresAverageValue(_ value: String) -> String { "平均 \(value)" }

    // MARK: 环境与能耗

    public static let envTabLabel = "环境与能耗内容"
    public static let envPowerTab = "功率 (12h)"
    public static let envEnergyTab = "用电统计"
    public static let envTempTab = "机箱温湿度"
    public static let envRealtimePower = "实时功率"
    public static let envTodayPrefix = "今日"
    public static let envBoxTemperature = "机箱温度"
    public static let envBoxHumidity = "机箱湿度"
    public static let envSensor = "传感器"
    public static let envInside = "机箱内"
    public static let envPeak = "峰值"
    public static let envMonthPrefix = "本月"
    public static let envTempRangeLabel = "机箱温度的时间范围"
    public static let envTempSensorFooter = "机箱内温湿度传感器"
    public static let envTempAxisFooter = "左轴温度 · 右轴湿度"
    public static let envPowerSummaryLabel = "功率摘要"
    public static let envTempLegendLabel = "温湿度读数"

    public static func envToday(_ kwh: String) -> String { "今日 \(kwh)" }
    public static func envSensorAgo(_ ago: String) -> String { "传感器 · \(ago)" }
    public static func envTempTitle(_ window: String) -> String { "温度 \(window)" }
    public static func envHumidityTitle(_ window: String) -> String { "湿度 \(window)" }
    public static func envPowerSummary(realtime: String, peak: String) -> String {
        "功率趋势，当前：实时功率 \(realtime)，峰值 \(peak)"
    }
    public static func envTempSummary(temperature: String, humidity: String) -> String {
        "机箱温湿度趋势，当前：温度 \(temperature)，湿度 \(humidity)"
    }
    public static func envPowerLabel(value: String) -> String { "实时功率 \(value)" }
    public static func envPeakValue(_ value: String) -> String { "峰值 \(value)" }
    public static func envMonthValue(_ kwh: String) -> String { "本月 \(kwh)" }
    public static func envReadings(temperature: String, humidity: String) -> String {
        "温度 \(temperature)，湿度 \(humidity)"
    }
}
