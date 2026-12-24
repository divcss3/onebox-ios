import Foundation
import OneBoxDesign
import Testing

@testable import ToolMonitor

/// 逐条对应 Web 的 `OverviewCards.test.ts` 与 `MonitorView.test.ts` 里关于「写什么字」的断言。
struct MonitorPresentationTests {
    // MARK: 页面顶上的机器与过期提示

    @Test("页面顶上写主机名、系统、内核与已运行时间")
    func machineLine() throws {
        #expect(
            MonitorPresentation.machine(try makeSnapshot().host)
                == "box-1 · debian 12.7 · 内核 6.1.0-26-amd64 · 已运行 3 天 4 小时")
    }

    @Test("读不到内核名时那一段整个不写，不留一个空的分隔")
    func machineLineWithoutKernel() throws {
        let host = try makeSnapshot { $0.set("host.kernel", "") }.host
        #expect(MonitorPresentation.machine(host) == "box-1 · debian 12.7 · 已运行 3 天 4 小时")
    }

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

    @Test("处理器卡：使用率打头，核心数与温度在下")
    func cpuCard() throws {
        let card = MonitorPresentation.cpu(try makeSnapshot())
        #expect(card.usage == 33.3)
        #expect(card.cores == "4 物理核心 · 8 逻辑核心")
        #expect(
            card.facts == [
                MetricFact(label: "温度", value: "47.3 °C")
            ])
    }

    @Test("没有传感器的机器不显示温度，读不到物理核心就只写逻辑核心")
    func cpuCardLeavesOutWhatItCouldNotRead() throws {
        let card = MonitorPresentation.cpu(
            try makeSnapshot {
                $0.set("cpu.temperature", NSNull())
                $0.set("cpu.physical_cores", 0)
            })
        #expect(card.facts.isEmpty)
        #expect(card.cores == "8 逻辑核心")
    }

    // MARK: 概览卡：内存

    @Test("内存卡：用了多少打头，把总量分成已用、缓存与空闲")
    func memoryCard() throws {
        let card = MonitorPresentation.memory(try makeSnapshot())
        #expect(card.percent == 37.5)
        #expect(card.caption == "3.0 GB / 8.0 GB")
        #expect(card.accessibility == "已用 3.0 GB，缓存 2.0 GB，空闲 3.0 GB")
        #expect(card.legend.map(\.kind) == [.used, .cache, .free])
        #expect(card.legend.map(\.label) == ["已用", "缓存", "空闲"])
    }

    @Test("条上每一段的宽度是它占总量的比例")
    func memoryShares() throws {
        let card = MonitorPresentation.memory(try makeSnapshot())
        #expect(card.usedShare == 37.5)
        #expect(card.cacheShare == 25)
    }

    @Test("交换区写用了多少，或者写没启用")
    func swapFact() throws {
        #expect(
            MonitorPresentation.memory(try makeSnapshot()).facts == [
                MetricFact(label: "交换区", value: "512.0 MB / 2.0 GB（25.0%）")
            ])
        let off = try makeSnapshot {
            $0.set("memory.swap_total", 0)
            $0.set("memory.swap_used", 0)
            $0.set("memory.swap_percent", 0)
        }
        #expect(MonitorPresentation.memory(off).facts == [MetricFact(label: "交换区", value: "未启用")])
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

    // MARK: 概览卡：网络

    @Test("网络卡：两个方向的速度打头，累计与连接数在下")
    func networkCard() throws {
        let card = MonitorPresentation.network(try makeSnapshot())
        #expect(card.down == "1.5 MB/s")
        #expect(card.up == "340.0 KB/s")
        #expect(
            card.facts == [
                MetricFact(label: "累计（下行 / 上行）", value: "12.0 GB / 3.0 GB"),
                MetricFact(label: "TCP 连接", value: "42"),
            ])
    }

    @Test("系统没说连接数时不写这一行")
    func networkLeavesOutTheConnections() throws {
        let card = MonitorPresentation.network(try makeSnapshot { $0.set("network.tcp_established", NSNull()) })
        #expect(card.facts.map(\.label) == ["累计（下行 / 上行）"])
    }

    // MARK: 概览卡：磁盘

    @Test("磁盘卡：看根分区，读写速度在下")
    func diskCard() throws {
        let snapshot = try makeSnapshot()
        let card = MonitorPresentation.disk(snapshot)
        let partition = try #require(card.partition)
        #expect(partition.mount == "/")
        #expect(MonitorFormat.percent(partition.percent) == "46.0%")
        #expect(MonitorPresentation.diskCaption(partition) == "/ · 46.0 GB / 100.0 GB")
        #expect(
            card.facts == [
                MetricFact(label: "读取", value: "2.0 MB/s · 120 IOPS"),
                MetricFact(label: "写入", value: "512.0 KB/s · 33 IOPS"),
            ])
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
        #expect(HistoryRange.allCases.map(\.label) == ["实时", "1 小时", "24 小时", "7 天"])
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

    @Test("趋势区有四张图：CPU、内存、网络、磁盘，CPU 独占一整行")
    func trendSpecs() {
        #expect(Trends.all.map(\.id) == ["cpu", "memory", "network", "disk"])
        #expect(
            Trends.all.map(\.title) == ["CPU 使用率", "内存使用", "网络吞吐", "磁盘读写"])
        #expect(Trends.all.map(\.wide) == [true, false, false, false])
        #expect(Trends.all.map(\.stacked) == [false, true, false, false])
        #expect(Trends.all.map(\.axisRule) == [.percent, .percent, .bytes, .bytes])
        #expect(Trends.all[0].lines.map(\.label) == ["总使用率", "用户态", "内核态"])
        #expect(Trends.all[0].lines.map(\.key) == [.cpu, .user, .system])
        #expect(Trends.all[1].lines.map(\.key) == [.mem, .cache])
        #expect(Trends.all[2].lines.map(\.label) == ["下行", "上行"])
        #expect(Trends.all[3].lines.map(\.label) == ["读取", "写入"])
        // 只有每张图的第一条曲线填色；调色板只用设计 Token 里的几种。
        #expect(
            Trends.all.map { $0.lines.map(\.fill) } == [
                [true, false, false], [true, true], [true, false], [true, false],
            ])
        #expect(Trends.all[0].lines.map(\.color) == [.accent, .success, .warning])
        #expect(Trends.all[1].lines.map(\.color) == [.accent, .muted])
    }

    @Test("每张图的数值写法：百分比与速率")
    func trendFormats() {
        #expect(Trends.all.map { $0.format(1536) } == ["1536.0%", "1536.0%", "1.5 KB/s", "1.5 KB/s"])
    }

    @Test("百分比图固定到 100，速率图按峰值走速率轴")
    func trendAxes() {
        let rows: [HistoryPoint?] = [makePoint(1, cpu: 10, rx: 800_000), makePoint(2, cpu: 20, rx: 100)]
        let byID = Dictionary(uniqueKeysWithValues: Trends.all.map { ($0.id, $0) })
        for id in ["cpu", "memory"] {
            let spec = byID[id]!
            let axis = spec.axis(for: spec.series(rows: rows))
            #expect(axis.max == 100)
            #expect(axis.step == 25)
        }
        let network = byID["network"]!
        let networkAxis = network.axis(for: network.series(rows: rows))
        #expect(networkAxis.max == 800 * 1024)
        #expect(networkAxis.step == 200 * 1024)
    }

    @Test("按格子取出每条曲线的数据，缺的格子保持空")
    func trendSeriesFollowTheRows() {
        let spec = Trends.all[0]
        let series = spec.series(rows: [makePoint(1, cpu: 5, user: 3, system: 2), nil])
        #expect(series.map(\.id) == ["cpu.cpu", "cpu.user", "cpu.system"])
        #expect(series.map(\.values) == [[5, nil], [3, nil], [2, nil]])
        #expect(series.map(\.fill) == [true, false, false])
    }

    @Test("内存图叠加：轴顶要装得下已用加缓存，而不是单条的最大值")
    func stackedPeak() {
        let spec = Trends.all[1]
        let series = spec.series(rows: [makePoint(1, mem: 60, cache: 30), makePoint(2, mem: 20, cache: 10)])
        #expect(ChartSeries.peak(of: series, stacked: true) == 90)
        #expect(ChartSeries.peak(of: series, stacked: false) == 60)
    }
}
