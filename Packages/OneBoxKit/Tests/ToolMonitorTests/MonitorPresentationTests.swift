import Foundation
import OneBoxDesign
import Testing

@testable import ToolMonitor

/// 逐条对应 Web 的 `OverviewCards.test.ts`、`DetailTabs.test.ts`、`ProcessTable.test.ts` 与 `MonitorView.test.ts` 里关于「写什么字」的断言。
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

    @Test("处理器卡：使用率打头，核心数、负载与温度在下")
    func cpuCard() throws {
        let card = MonitorPresentation.cpu(try makeSnapshot())
        #expect(card.usage == 33.3)
        #expect(card.cores == "4 物理核心 · 8 逻辑核心")
        #expect(
            card.facts == [
                MetricFact(label: "负载（1 / 5 / 15 分钟）", value: "2.29 · 2.00 · 1.75"),
                MetricFact(label: "温度", value: "47.3 °C"),
            ])
    }

    @Test("没有传感器的机器不显示温度，读不到物理核心就只写逻辑核心")
    func cpuCardLeavesOutWhatItCouldNotRead() throws {
        let card = MonitorPresentation.cpu(
            try makeSnapshot {
                $0.set("cpu.temperature", NSNull())
                $0.set("cpu.physical_cores", 0)
            })
        #expect(card.facts.map(\.label) == ["负载（1 / 5 / 15 分钟）"])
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
                        "mount": "/boot", "device": "/dev/sda1", "fstype": "ext4", "total": 0.5 * gib,
                        "used": 0.1 * gib, "free": 0.4 * gib, "percent": 20, "inode_percent": 1,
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

    // MARK: 明细

    @Test("磁盘分区逐个列出设备、类型、用了多少与剩多少")
    func partitionRows() throws {
        let rows = MonitorPresentation.partitionRows(try makeSnapshot())
        #expect(
            rows == [
                PartitionRow(
                    mount: "/boot", device: "/dev/sda1", fstype: "ext4", percent: 20, percentText: "20.0%",
                    usage: "102.4 MB / 512.0 MB", free: "409.6 MB", inode: "1.0%"),
                PartitionRow(
                    mount: "/", device: "/dev/sda2", fstype: "ext4", percent: 46, percentText: "46.0%",
                    usage: "46.0 GB / 100.0 GB", free: "54.0 GB", inode: "12.5%"),
                PartitionRow(
                    mount: "/data", device: "/dev/sdb1", fstype: "xfs", percent: 20, percentText: "20.0%",
                    usage: "100.0 GB / 500.0 GB", free: "400.0 GB", inode: "—"),
            ])
        #expect(rows.map(\.id) == ["/boot", "/", "/data"])
    }

    @Test("网络接口逐个列出状态、地址、速率与累计")
    func interfaceRows() throws {
        let rows = MonitorPresentation.interfaceRows(try makeSnapshot())
        #expect(
            rows == [
                InterfaceRow(
                    name: "eth0", countedNote: "计入总量", status: "启用", addresses: ["192.168.1.2/24", "fe80::1/64"],
                    rate: "1.5 MB/s / 340.0 KB/s", totals: "12.0 GB / 3.0 GB", macMtu: "02:42:ac:11:00:02 · 1500"),
                InterfaceRow(
                    name: "docker0", countedNote: "不计入总量", status: "停用", addresses: [],
                    rate: "0 B/s / 0 B/s", totals: "0 B / 0 B", macMtu: "— · 1500"),
            ])
    }

    @Test("主机硬件逐项描述这台机器")
    func hostFacts() throws {
        let facts = MonitorPresentation.hostFacts(try makeSnapshot())
        #expect(
            facts.map { [$0.label, $0.value] } == [
                ["主机名", "box-1"], ["操作系统", "debian 12.7"], ["内核", "6.1.0-26-amd64"], ["架构", "x86_64"],
                ["虚拟化", "—"], ["处理器", "Intel(R) Xeon(R) CPU"], ["核心", "4 物理 · 8 逻辑"], ["内存", "8.0 GB"],
                ["交换区", "2.0 GB"], ["已运行", "3 天 4 小时"],
            ])
    }

    @Test("写出在什么里面运行，系统名退回内核名，读不到的写破折号或不写")
    func hostFactsWithGaps() throws {
        let snapshot = try makeSnapshot {
            $0.set("host.platform", "")
            $0.set("host.platform_version", "")
            $0.set("host.virtualization", "kvm")
            $0.set("cpu.model", "")
            $0.set("cpu.physical_cores", 0)
            $0.set("memory.swap_total", 0)
        }
        let facts = Dictionary(
            uniqueKeysWithValues: MonitorPresentation.hostFacts(snapshot).map { ($0.label, $0.value) })
        #expect(facts["操作系统"] == "linux")
        #expect(facts["虚拟化"] == "kvm")
        #expect(facts["处理器"] == "—")
        #expect(facts["核心"] == "8 逻辑")
        #expect(facts["交换区"] == "未启用")
    }

    // MARK: 进程

    @Test("没有搜索条件时写共多少个，有进程在运行再加上运行数")
    func processSummary() {
        #expect(
            MonitorPresentation.processSummary(makeProcessList([makeProcess(1), makeProcess(2, state: "running")]))
                == "共 2 个 · 运行 1 个")
    }

    @Test("读不到状态的系统上运行数恒为零，这时不写它，免得误导")
    func processSummaryHidesAZeroRunningCount() {
        #expect(MonitorPresentation.processSummary(makeProcessList([makeProcess(1), makeProcess(2)])) == "共 2 个")
    }

    @Test("搜索时写匹配多少个、一共多少个")
    func processSummaryWhenSearching() {
        let list = makeProcessList([makeProcess(842, name: "nginx")], total: 3, matched: 1)
        #expect(MonitorPresentation.processSummary(list) == "匹配 1 个，共 3 个")
    }

    @Test("只显示了前几个时提示缩小范围，免得人以为其余的不存在")
    func processTruncation() {
        let truncated = makeProcessList([makeProcess(1), makeProcess(2)], total: 300, matched: 300)
        #expect(MonitorPresentation.processTruncatedNote(truncated) == "只显示前 2 个，输入进程名或 PID 可以缩小范围")
        #expect(MonitorPresentation.processTruncatedNote(makeProcessList([makeProcess(1)])) == nil)
    }

    @Test("每一行进程：状态译成中文，CPU 与内存是百分比，常驻内存是大小")
    func processRows() {
        let list = makeProcessList([
            makeProcess(1, name: "systemd", state: "sleep", cpu: 0.1, mem: 0.2, rss: 12 * mib),
            makeProcess(842, name: "nginx", user: "www-data", state: "running", cpu: 12.3, mem: 1.5, rss: 150 * mib),
            makeProcess(7, name: "legacy", state: ""),
        ])
        let rows = MonitorPresentation.processRows(list)
        #expect(
            rows == [
                ProcessRow(
                    pid: 1, name: "systemd", user: "root", state: "睡眠", cpu: "0.1%", mem: "0.2%", rss: "12.0 MB"),
                ProcessRow(
                    pid: 842, name: "nginx", user: "www-data", state: "运行", cpu: "12.3%", mem: "1.5%",
                    rss: "150.0 MB"),
                ProcessRow(pid: 7, name: "legacy", user: "root", state: "—", cpu: "1.2%", mem: "0.5%", rss: "40.0 MB"),
            ])
        #expect(rows.map(\.id) == [1, 842, 7])
    }

    // MARK: 范围与排序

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

    @Test("四种排序的名字")
    func sortLabels() {
        #expect(ProcessSort.allCases.map(\.label) == ["CPU", "内存", "PID", "名称"])
    }

    // MARK: 趋势

    @Test("趋势区有五张图：CPU、内存、网络、磁盘、负载，CPU 独占一整行")
    func trendSpecs() {
        #expect(Trends.all.map(\.id) == ["cpu", "memory", "network", "disk", "load"])
        #expect(
            Trends.all.map(\.title) == ["CPU 使用率", "内存使用", "网络吞吐", "磁盘读写", "系统负载（1 分钟）"])
        #expect(Trends.all.map(\.wide) == [true, false, false, false, false])
        #expect(Trends.all.map(\.stacked) == [false, true, false, false, false])
        #expect(Trends.all.map(\.axisRule) == [.percent, .percent, .bytes, .bytes, .automatic])
        #expect(Trends.all[0].lines.map(\.label) == ["总使用率", "用户态", "内核态"])
        #expect(Trends.all[0].lines.map(\.key) == [.cpu, .user, .system])
        #expect(Trends.all[1].lines.map(\.key) == [.mem, .cache])
        #expect(Trends.all[2].lines.map(\.label) == ["下行", "上行"])
        #expect(Trends.all[3].lines.map(\.label) == ["读取", "写入"])
        #expect(Trends.all[4].lines.map(\.label) == ["负载"])
        // 只有每张图的第一条曲线填色；调色板只用设计 Token 里的几种。
        #expect(
            Trends.all.map { $0.lines.map(\.fill) } == [
                [true, false, false], [true, true], [true, false], [true, false], [true],
            ])
        #expect(Trends.all[0].lines.map(\.color) == [.accent, .success, .warning])
        #expect(Trends.all[1].lines.map(\.color) == [.accent, .muted])
    }

    @Test("每张图的数值写法：百分比、速率、负载")
    func trendFormats() {
        #expect(Trends.all.map { $0.format(1536) } == ["1536.0%", "1536.0%", "1.5 KB/s", "1.5 KB/s", "1536.00"])
    }

    @Test("百分比图固定到 100，速率图按峰值走速率轴，负载图按数据自动")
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
        let load = byID["load"]!
        let loadAxis = load.axis(for: load.series(rows: [makePoint(1, load1: 2.29)]))
        #expect(loadAxis.max == 3)
        #expect(loadAxis.step == 1)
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
