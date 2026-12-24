import Foundation
import OneBoxDesign
import Testing

@testable import ToolMonitor

/// 逐条对应 Web 的 `OverviewCards.test.ts`、`MonitorView.test.ts`、`TrendSection.test.ts` 里关于「写什么字」的断言。
struct MonitorPresentationTests {
    // MARK: 顶部状态胶囊与服务器规格

    @Test("状态胶囊写主机名、在线时长与系统，读屏名字带「服务器规格：」")
    func statusPill() throws {
        let snapshot = try makeSnapshot()
        #expect(MonitorPresentation.pill(snapshot.host) == "box-1 · 在线 3 天 4 小时 · debian 12.7")
        #expect(
            MonitorPresentation.specsLabel(snapshot.host)
                == "服务器规格：box-1 · 在线 3 天 4 小时 · debian 12.7")
    }

    @Test("服务器规格有七行：主机、系统、内核、处理器、内存与 Swap、根分区挂载点、在线时长")
    func specsRows() throws {
        let rows = MonitorPresentation.specs(try makeSnapshot())
        #expect(rows.map(\.label) == ["主机名", "操作系统", "内核版本", "处理器", "内存总量", "挂载点", "在线时长"])
        #expect(
            rows.map(\.value) == [
                "box-1",
                "debian 12.7",
                "6.1.0-26-amd64",
                "4 物理核心 / 8 逻辑核心",
                "8.0 GB + 2.0 GB Swap",
                "/ · 100.0 GB（已用 46.0 GB）",
                "3 天 4 小时",
            ])
    }

    @Test("读不到内核、没有 Swap、没有分区时对应行写破折号或只写内存")
    func specsWhenValuesAreMissing() throws {
        let snapshot = try makeSnapshot {
            $0.set("host.kernel", "")
            $0.set("memory.swap_total", 0)
            $0.set("disk.partitions", [JSONObject]())
        }
        let rows = MonitorPresentation.specs(snapshot)
        #expect(rows.first { $0.id == "kernel" }?.value == "—")
        #expect(rows.first { $0.id == "memory" }?.value == "8.0 GB")
        #expect(rows.first { $0.id == "mount" }?.value == "—")
    }

    // MARK: 过期提示

    @Test("采样停滞十秒以上才提示读数可能过期")
    func staleNote() throws {
        let stale = try makeSnapshot { $0.set("age", 12) }
        #expect(MonitorPresentation.isStale(stale))
        #expect(MonitorPresentation.staleNote(stale) == "服务器已有 12 秒没有采到新数据，下面的读数可能已经过期。")
        for age in [0, 9] {
            let fresh = try makeSnapshot { $0.set("age", age) }
            #expect(!MonitorPresentation.isStale(fresh))
            #expect(MonitorPresentation.staleNote(fresh) == nil)
        }
        #expect(MonitorPresentation.isStale(try makeSnapshot { $0.set("age", 10) }))
    }

    // MARK: 概览卡：处理器

    @Test("处理器卡：使用率、核心数、负载档与温度")
    func cpuCard() throws {
        let card = MonitorPresentation.cpu(try makeSnapshot())
        #expect(card.usage == 33.3)
        #expect(card.cores == "4C / 8T")
        #expect(card.load == "正常")
        #expect(card.temperature == "47.3 °C")
    }

    @Test("没有传感器的机器不显示温度，读不到物理核心就只写逻辑核心")
    func cpuCardLeavesOutWhatItCouldNotRead() throws {
        let card = MonitorPresentation.cpu(
            try makeSnapshot {
                $0.set("cpu.temperature", NSNull())
                $0.set("cpu.physical_cores", 0)
            })
        #expect(card.temperature == nil)
        #expect(card.cores == "8T")
    }

    @Test("负载档按使用率分：十以下空闲，五十五十正常，八十繁忙，再高是高负载")
    func cpuLoad() {
        #expect(MonitorFormat.cpuLoad(0) == "空闲")
        #expect(MonitorFormat.cpuLoad(9.9) == "空闲")
        #expect(MonitorFormat.cpuLoad(10) == "正常")
        #expect(MonitorFormat.cpuLoad(49.9) == "正常")
        #expect(MonitorFormat.cpuLoad(50) == "繁忙")
        #expect(MonitorFormat.cpuLoad(79.9) == "繁忙")
        #expect(MonitorFormat.cpuLoad(80) == "高负载")
        #expect(MonitorFormat.cpuLoad(.nan) == "—")
    }

    // MARK: 概览卡：内存

    @Test("内存卡：用了多少、比例胶囊、两段使用条、缓存与 Swap")
    func memoryCard() throws {
        let card = MonitorPresentation.memory(try makeSnapshot())
        #expect(card.percent == 37.5)
        #expect(card.ratio == "3.0 / 8.0 GB")
        #expect(card.barLabel == "已用 3.0 GB，缓存 2.0 GB，空闲 3.0 GB")
        #expect(card.cache == "2.0 GB")
        #expect(card.swap == "25.0%")
    }

    @Test("条上每一段的宽度是它占总量的比例，最多收到 100")
    func memoryShares() throws {
        let card = MonitorPresentation.memory(try makeSnapshot())
        #expect(card.usedShare == 37.5)
        #expect(card.cacheShare == 25)
    }

    @Test("没有交换区时写未启用")
    func swapOff() throws {
        let off = try makeSnapshot {
            $0.set("memory.swap_total", 0)
            $0.set("memory.swap_used", 0)
            $0.set("memory.swap_percent", 0)
        }
        #expect(MonitorPresentation.memory(off).swap == "未启用")
    }

    @Test("总量没读到时不除以零：条是空的")
    func memoryDoesNotDivideByAnUnreadTotal() throws {
        let card = MonitorPresentation.memory(
            try makeSnapshot {
                for key in ["total", "used", "cache", "free", "percent"] { $0.set("memory.\(key)", 0) }
            })
        #expect(card.usedShare == 0)
        #expect(card.cacheShare == 0)
    }

    @Test("两个容量同单位时共用一个单位，单位不同或读不懂时分开放")
    func sizeRatio() {
        #expect(MonitorFormat.sizeRatio(used: 3 * gib, total: 8 * gib) == "3.0 / 8.0 GB")
        #expect(MonitorFormat.sizeRatio(used: 512 * mib, total: 2 * gib) == "512.0 MB / 2.0 GB")
        #expect(MonitorFormat.sizeRatio(used: .nan, total: 8 * gib) == "— / 8.0 GB")
    }

    // MARK: 概览卡：网络

    @Test("网络卡：下行与上行速率、累计流量与 TCP 连接数")
    func networkCard() throws {
        let card = MonitorPresentation.network(try makeSnapshot())
        #expect(card.down == "1.5 MB/s")
        #expect(card.up == "340.0 KB/s")
        #expect(card.total == "12.0 GB / 3.0 GB")
        #expect(card.tcp == 42)
    }

    @Test("系统没说连接数时不写这一行")
    func networkLeavesOutTheConnections() throws {
        let card = MonitorPresentation.network(try makeSnapshot { $0.set("network.tcp_established", NSNull()) })
        #expect(card.tcp == nil)
    }

    // MARK: 概览卡：磁盘

    @Test("磁盘卡：根分区使用率、比例胶囊与读写合计 IOPS")
    func diskCard() throws {
        let card = MonitorPresentation.disk(try makeSnapshot())
        let partition = try #require(card.partition)
        #expect(partition.mount == "/")
        #expect(MonitorFormat.percent(partition.percent) == "46.0%")
        #expect(card.ratio == "46.0 / 100.0 GB")
        #expect(card.iops == "153 IOPS")
    }

    @Test("没有根分区时取第一个")
    func diskTakesTheFirstPartitionWithoutARootOne() throws {
        let snapshot = try makeSnapshot {
            $0.set(
                "disk.partitions",
                [
                    [
                        "mount": "/boot", "total": 0.5 * gib,
                        "used": 0.1 * gib, "percent": 20,
                    ] as JSONObject
                ])
        }
        let partition = try #require(MonitorPresentation.disk(snapshot).partition)
        #expect(partition.mount == "/boot")
        #expect(partition.percent == 20)
    }

    @Test("一个分区也没读到时卡片里没有分区")
    func diskWithoutPartitions() throws {
        let snapshot = try makeSnapshot { $0.set("disk.partitions", [JSONObject]()) }
        #expect(MonitorPresentation.disk(snapshot).partition == nil)
        #expect(MonitorPresentation.disk(snapshot).ratio == nil)
        #expect(MonitorPresentation.rootPartition(snapshot) == nil)
    }

    @Test("IOPS 取整")
    func iops() {
        #expect(MonitorMessages.iops(120.4) == "120 IOPS")
        #expect(MonitorMessages.iops(120.5) == "121 IOPS")
        #expect(MonitorMessages.iops(0) == "0 IOPS")
    }

    // MARK: 使用率条

    @Test("到 75% 变橙，到 90% 变红，只是辅助：数值永远写在旁边")
    func usageTones() {
        #expect(UsageTone.of(0) == .normal)
        #expect(UsageTone.of(74.9) == .normal)
        #expect(UsageTone.of(75) == .warning)
        #expect(UsageTone.of(89.9) == .warning)
        #expect(UsageTone.of(90) == .danger)
        #expect(UsageTone.of(100) == .danger)
    }

    @Test("越界或不是数的值收进 0 到 100")
    func usageClamp() {
        #expect(UsageTone.clamp(-5) == 0)
        #expect(UsageTone.clamp(130) == 100)
        #expect(UsageTone.clamp(.nan) == 0)
        #expect(UsageTone.clamp(.infinity) == 0)
        #expect(UsageTone.clamp(42.5) == 42.5)
        #expect(UsageTone.of(.nan) == .normal)
    }

    // MARK: 范围

    @Test("四个范围的名字、时长说明与秒数")
    func rangeLabels() {
        #expect(HistoryRange.allCases.map(\.label) == ["实时", "1h", "24h", "7d"])
        #expect(HistoryRange.allCases.map(\.window) == ["最近 5 分钟", "最近 1 小时", "最近 24 小时", "最近 7 天"])
        #expect(HistoryRange.allCases.map(\.seconds) == [300, 3600, 86_400, 604_800])
    }

    @Test("横轴的格数是秒数除以步长，四个范围都是整数")
    func rangeSecondsDivideByTheStep() {
        for range in HistoryRange.allCases {
            #expect(range.seconds % stepSeconds(of: range) == 0, "\(range)")
        }
    }

    // MARK: 趋势

    @Test("四个指标：CPU、内存、网络、磁盘，名称与切换器上的字")
    func metricOptions() {
        #expect(MetricId.allCases.map(\.rawValue) == ["cpu", "mem", "net", "disk"])
        #expect(MetricId.allCases.map(\.label) == ["CPU", "内存", "网络", "磁盘"])
    }

    @Test("四张趋势图的标题、曲线与调色板")
    func trendSpecs() {
        #expect(Trends.all.map(\.id) == ["cpu", "mem", "net", "disk"])
        #expect(Trends.all.map(\.title) == ["CPU 使用率", "内存使用", "网络吞吐", "磁盘读写"])
        #expect(Trends.all.map(\.axisRule) == [.percent, .percent, .bytes, .bytes])
        #expect(Trends.all[0].lines.map(\.label) == ["总计", "内核态"])
        #expect(Trends.all[0].lines.map(\.key) == ["total", "system"])
        #expect(Trends.all[1].lines.map(\.label) == ["已用+缓存", "已用"])
        #expect(Trends.all[1].lines.map(\.key) == ["mem_cache", "mem"])
        #expect(Trends.all[2].lines.map(\.label) == ["下行", "上行"])
        #expect(Trends.all[3].lines.map(\.label) == ["读取", "写入"])
        #expect(Trends.all[0].lines.map(\.color) == [.accent, .warning])
        #expect(Trends.all[1].lines.map(\.color) == [.muted, .accent])
        #expect(Trends.all[2].lines.map(\.color) == [.accent, .success])
        #expect(Trends.all[3].lines.map(\.color) == [.accent, .success])
        #expect(
            Trends.all.map { $0.lines.map(\.fill) } == [
                [true, false], [true, true], [true, false], [true, false],
            ])
    }

    @Test("每张图的数值写法：百分比与速率")
    func trendFormats() {
        #expect(Trends.all.map { $0.format(1536) } == ["1536.0%", "1536.0%", "1.5 KB/s", "1.5 KB/s"])
    }

    @Test("百分比图固定到 100，速率图按峰值走速率轴")
    func trendAxes() {
        let rows: [HistoryPoint?] = [makePoint(1, cpu: 10, rx: 800_000), makePoint(2, cpu: 20, rx: 100)]
        let byID = Dictionary(uniqueKeysWithValues: Trends.all.map { ($0.id, $0) })
        for id in ["cpu", "mem"] {
            let spec = byID[id]!
            let axis = spec.axis(for: spec.series(rows: rows))
            #expect(axis.max == 100)
            #expect(axis.step == 25)
        }
        let network = byID["net"]!
        let networkAxis = network.axis(for: network.series(rows: rows))
        #expect(networkAxis.max == 800 * 1024)
        #expect(networkAxis.step == 200 * 1024)
    }

    @Test("按格子取出每条曲线的数据，缺的格子保持空")
    func trendSeriesFollowTheRows() {
        let spec = Trends.spec(.cpu)
        let series = spec.series(rows: [makePoint(1, cpu: 5, system: 2), nil])
        #expect(series.map(\.id) == ["cpu.total", "cpu.system"])
        #expect(series.map(\.label) == ["总计", "内核态"])
        #expect(series.map(\.values) == [[5, nil], [2, nil]])
        #expect(series.map(\.fill) == [true, false])
    }

    @Test("内存图的两条线：已用加缓存与已用")
    func memorySeriesSumsUsedAndCache() {
        let spec = Trends.spec(.mem)
        let series = spec.series(rows: [makePoint(1, mem: 40, cache: 10), nil])
        #expect(series.map(\.label) == ["已用+缓存", "已用"])
        #expect(series.map(\.values) == [[50, nil], [40, nil]])
    }
}
