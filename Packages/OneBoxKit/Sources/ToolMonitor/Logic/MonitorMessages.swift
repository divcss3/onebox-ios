import Foundation

/// MonitorMessages 是服务器监控页上固定的中文，除标了「iOS 独有」的几条，都与 Web 的 `MonitorView.vue`、`OverviewCards.vue`、
/// `DetailTabs.vue`、`ProcessTable.vue`、`CoreBars.vue`、`TrendCard.vue`、`constants.ts`、`trends.ts` 逐字一致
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
    public static let detailsTitle = "明细"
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
    public static let factLoad = "负载（1 / 5 / 15 分钟）"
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
    public static let trendLoad = "系统负载（1 分钟）"
    public static let seriesTotal = "总使用率"
    public static let seriesUser = "用户态"
    public static let seriesSystem = "内核态"
    public static let seriesLoad = "负载"

    /// trendSummary 是图给读屏软件的描述：画出来的东西没有文字可读，这一句把当前读数说出来。
    public static func trendSummary(title: String, readings: String) -> String { "\(title)趋势，当前：\(readings)" }

    // MARK: 各核心

    public static let coresTitle = "各核心使用率"
    public static let coresAverage = "平均"
    public static func core(_ index: Int) -> String { "核心 \(index)" }
    public static func coreUsage(_ index: Int) -> String { "核心 \(index) 使用率" }

    // MARK: 明细

    public static let detailsLabel = "详细信息"
    public static let tabDisk = "磁盘分区"
    public static let tabNetwork = "网络接口"
    public static let tabHost = "主机硬件"
    public static let noInterfaces = "没有读到网络接口"

    public static let partitionDevice = "设备"
    public static let partitionType = "类型"
    public static let partitionUsed = "已用 / 总量"
    public static let partitionFree = "可用"
    public static let partitionInode = "Inode"

    public static let nicStatus = "状态"
    public static let nicUp = "启用"
    public static let nicDown = "停用"
    public static let nicCounted = "计入总量"
    public static let nicUncounted = "不计入总量"
    public static let nicAddresses = "地址"
    public static let nicRate = "速率（下行 / 上行）"
    public static let nicMacMtu = "MAC · MTU"

    public static let hostName = "主机名"
    public static let hostSystem = "操作系统"
    public static let hostKernel = "内核"
    public static let hostArch = "架构"
    public static let hostVirtualization = "虚拟化"
    public static let hostProcessor = "处理器"
    public static let hostCores = "核心"
    public static let hostMemory = "内存"
    public static let hostSwap = "交换区"
    public static let hostUptime = "已运行"

    public static func hostCoreCounts(physical: Int, logical: Int) -> String {
        physical > 0 ? "\(physical) 物理 · \(logical) 逻辑" : "\(logical) 逻辑"
    }

    // MARK: 进程

    public static let processesTitle = "进程"
    public static let processSearchLabel = "搜索进程"
    public static let processSearchPlaceholder = "进程名或 PID"
    public static let processSortLabel = "排序"
    public static let processSortAccessibility = "排序方式"
    public static let sortCpu = "CPU"
    public static let sortMem = "内存"
    public static let sortPid = "PID"
    public static let sortName = "名称"
    public static let processFailureTitle = "读取进程失败"
    public static let processEmpty = "没有匹配的进程，换个进程名或 PID 试试。"
    public static let processRss = "常驻内存"
    public static let processUser = "用户"
    public static let processState = "状态"

    public static func processMatched(matched: Int, total: Int) -> String { "匹配 \(matched) 个，共 \(total) 个" }
    public static func processTotal(_ total: Int) -> String { "共 \(total) 个" }
    public static func processRunning(total: Int, running: Int) -> String { "共 \(total) 个 · 运行 \(running) 个" }
    public static func processTruncated(shown: Int) -> String { "只显示前 \(shown) 个，输入进程名或 PID 可以缩小范围" }
    public static func processStale(reason: String, at time: String) -> String { "\(reason)，下面是 \(time) 的数据" }
}
