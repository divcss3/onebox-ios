import Foundation
import OneBoxCore

/// MetricFact 是卡片底部的一行「名称：数值」。
public struct MetricFact: Equatable, Sendable, Identifiable {
    public let label: String
    public let value: String
    public var id: String { label }
}

/// UsageTone 是使用率条的颜色档位。蓝到橙到红只是辅助：数值本身永远写在旁边，不靠颜色传达。
public enum UsageTone: Equatable, Sendable {
    case normal, warning, danger

    /// 到达 75% 变橙，到达 90% 变红。
    public static func of(_ percent: Double) -> UsageTone {
        let clamped = UsageTone.clamp(percent)
        if clamped >= 90 { return .danger }
        if clamped >= 75 { return .warning }
        return .normal
    }

    /// clamp 把百分比收进 0 到 100；不是数的值当 0。
    public static func clamp(_ percent: Double) -> Double {
        percent.isFinite ? min(100, max(0, percent)) : 0
    }
}

public struct CpuCard: Equatable, Sendable {
    public let usage: Double
    public let cores: String
    public let facts: [MetricFact]
}

public struct MemoryLegendItem: Equatable, Sendable, Identifiable {
    public enum Kind: Equatable, Sendable { case used, cache, free }
    public let kind: Kind
    public let label: String
    public let size: String
    public var id: String { label }
}

public struct MemoryCard: Equatable, Sendable {
    public let percent: Double
    public let caption: String
    /// usedShare 与 cacheShare 是占总量的百分比：三段之和就是总量，已用在前，缓存接着，剩下的轨道就是空闲。
    public let usedShare: Double
    public let cacheShare: Double
    public let legend: [MemoryLegendItem]
    public let facts: [MetricFact]

    /// accessibility 是条给读屏软件的描述。
    public var accessibility: String { legend.map { "\($0.label) \($0.size)" }.joined(separator: "，") }
}

public struct NetworkCard: Equatable, Sendable {
    public let down: String
    public let up: String
    public let facts: [MetricFact]
}

public struct DiskCard: Equatable, Sendable {
    /// partition 是概览看的那个分区；一个都没有时为 nil。
    public let partition: Partition?
    public let facts: [MetricFact]
}

public struct PartitionRow: Equatable, Sendable, Identifiable {
    public let mount: String
    public let device: String
    public let fstype: String
    public let percent: Double
    public let percentText: String
    public let usage: String
    public let free: String
    public let inode: String
    public var id: String { mount }
}

public struct InterfaceRow: Equatable, Sendable, Identifiable {
    public let name: String
    public let countedNote: String
    public let status: String
    public let addresses: [String]
    public let rate: String
    public let totals: String
    public let macMtu: String
    public var id: String { name }
}

public struct ProcessRow: Equatable, Sendable, Identifiable {
    public let pid: Int
    public let name: String
    public let user: String
    public let state: String
    public let cpu: String
    public let mem: String
    public let rss: String
    public var id: Int { pid }
}

/// MonitorPresentation 把接口的读数整理成卡片上要写的字，口径逐条对应 Web 的 `OverviewCards.vue`、`DetailTabs.vue`、`ProcessTable.vue`。
/// 都是纯函数：界面只负责摆，写什么字在这里定，单元测试直接断言。
public enum MonitorPresentation {
    /// 采样比这更旧就提示「数据已过期」：采样协程卡住了，或系统指标读不到。
    public static let staleAfterSeconds = 10.0

    public static func isStale(_ snapshot: Snapshot) -> Bool { snapshot.age >= staleAfterSeconds }

    public static func staleNote(_ snapshot: Snapshot) -> String? {
        isStale(snapshot) ? MonitorMessages.staleNote(seconds: Int(snapshot.age)) : nil
    }

    /// machine 是页面顶上说这台机器的一行；读到之前什么都不写。
    public static func machine(_ host: HostInfo) -> String {
        [
            host.hostname,
            MonitorFormat.system(host),
            host.kernel.isEmpty ? "" : MonitorMessages.kernel(host.kernel),
            MonitorMessages.uptime(Format.duration(host.uptime)),
        ].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    public static func cpu(_ snapshot: Snapshot) -> CpuCard {
        let cpu = snapshot.cpu
        var facts = [
            MetricFact(
                label: MonitorMessages.factLoad,
                value: cpu.load.map { MonitorFormat.load($0) }.joined(separator: " · "))
        ]
        // 没有传感器的机器（多数虚拟机、容器）不显示这一行，而不是显示一个假的 0。
        if let temperature = cpu.temperature {
            facts.append(
                MetricFact(label: MonitorMessages.factTemperature, value: MonitorFormat.temperature(temperature)))
        }
        return CpuCard(
            usage: cpu.usage,
            cores: MonitorMessages.cores(physical: cpu.physicalCores, logical: cpu.logicalCores),
            facts: facts)
    }

    public static func memory(_ snapshot: Snapshot) -> MemoryCard {
        let memory = snapshot.memory
        // 总量读不到时给 0：宁可条是空的，也不除以 0。
        func share(_ bytes: Double) -> Double { memory.total > 0 ? bytes / memory.total * 100 : 0 }
        let swap =
            memory.swapTotal > 0
            ? MonitorMessages.swapUsage(
                used: Format.size(memory.swapUsed), total: Format.size(memory.swapTotal),
                percent: MonitorFormat.percent(memory.swapPercent))
            : MonitorMessages.swapOff
        return MemoryCard(
            percent: memory.percent,
            caption: "\(Format.size(memory.used)) / \(Format.size(memory.total))",
            usedShare: share(memory.used),
            cacheShare: share(memory.cache),
            legend: [
                MemoryLegendItem(kind: .used, label: MonitorMessages.legendUsed, size: Format.size(memory.used)),
                MemoryLegendItem(kind: .cache, label: MonitorMessages.legendCache, size: Format.size(memory.cache)),
                MemoryLegendItem(kind: .free, label: MonitorMessages.legendFree, size: Format.size(memory.free)),
            ],
            facts: [MetricFact(label: MonitorMessages.factSwap, value: swap)])
    }

    public static func network(_ snapshot: Snapshot) -> NetworkCard {
        let network = snapshot.network
        var facts = [
            MetricFact(
                label: MonitorMessages.factTotals,
                value: "\(Format.size(network.rxTotal)) / \(Format.size(network.txTotal))")
        ]
        if let connections = network.tcpEstablished {
            facts.append(MetricFact(label: MonitorMessages.factTcp, value: String(connections)))
        }
        return NetworkCard(
            down: MonitorFormat.rate(network.rxRate), up: MonitorFormat.rate(network.txRate), facts: facts)
    }

    /// rootPartition 是概览看的分区：根分区写满了系统就出问题；其余分区在「磁盘分区」里都有。没有根分区时取第一个。
    public static func rootPartition(_ snapshot: Snapshot) -> Partition? {
        let partitions = snapshot.disk.partitions
        return partitions.first { $0.mount == "/" } ?? partitions.first
    }

    public static func disk(_ snapshot: Snapshot) -> DiskCard {
        let disk = snapshot.disk
        return DiskCard(
            partition: rootPartition(snapshot),
            facts: [
                MetricFact(
                    label: MonitorMessages.factRead,
                    value: "\(MonitorFormat.rate(disk.readRate)) · \(MonitorMessages.iops(disk.readIops))"),
                MetricFact(
                    label: MonitorMessages.factWrite,
                    value: "\(MonitorFormat.rate(disk.writeRate)) · \(MonitorMessages.iops(disk.writeIops))"),
            ])
    }

    /// diskCaption 是磁盘卡大数字下面的一行：挂载点与已用、总量。
    public static func diskCaption(_ partition: Partition) -> String {
        "\(partition.mount) · \(Format.size(partition.used)) / \(Format.size(partition.total))"
    }

    // MARK: 明细

    public static func partitionRows(_ snapshot: Snapshot) -> [PartitionRow] {
        snapshot.disk.partitions.map { partition in
            PartitionRow(
                mount: partition.mount, device: partition.device, fstype: partition.fstype,
                percent: partition.percent, percentText: MonitorFormat.percent(partition.percent),
                usage: "\(Format.size(partition.used)) / \(Format.size(partition.total))",
                free: Format.size(partition.free),
                inode: partition.inodePercent.map { MonitorFormat.percent($0) } ?? Format.noFigure)
        }
    }

    public static func interfaceRows(_ snapshot: Snapshot) -> [InterfaceRow] {
        snapshot.network.interfaces.map { nic in
            InterfaceRow(
                name: nic.name,
                countedNote: nic.counted ? MonitorMessages.nicCounted : MonitorMessages.nicUncounted,
                status: nic.up ? MonitorMessages.nicUp : MonitorMessages.nicDown,
                addresses: nic.addresses,
                rate: "\(MonitorFormat.rate(nic.rxRate)) / \(MonitorFormat.rate(nic.txRate))",
                totals: "\(Format.size(nic.rxTotal)) / \(Format.size(nic.txTotal))",
                macMtu: "\(nic.mac.isEmpty ? Format.noFigure : nic.mac) · \(nic.mtu)")
        }
    }

    public static func hostFacts(_ snapshot: Snapshot) -> [MetricFact] {
        let host = snapshot.host
        let cpu = snapshot.cpu
        let memory = snapshot.memory
        return [
            MetricFact(label: MonitorMessages.hostName, value: host.hostname),
            MetricFact(label: MonitorMessages.hostSystem, value: MonitorFormat.system(host)),
            MetricFact(label: MonitorMessages.hostKernel, value: host.kernel),
            MetricFact(label: MonitorMessages.hostArch, value: host.arch),
            // 不在虚拟机或容器里（或没检测出来）时是空的。
            MetricFact(
                label: MonitorMessages.hostVirtualization,
                value: host.virtualization.isEmpty ? Format.noFigure : host.virtualization),
            MetricFact(label: MonitorMessages.hostProcessor, value: cpu.model.isEmpty ? Format.noFigure : cpu.model),
            MetricFact(
                label: MonitorMessages.hostCores,
                value: MonitorMessages.hostCoreCounts(physical: cpu.physicalCores, logical: cpu.logicalCores)),
            MetricFact(label: MonitorMessages.hostMemory, value: Format.size(memory.total)),
            MetricFact(
                label: MonitorMessages.hostSwap,
                value: memory.swapTotal > 0 ? Format.size(memory.swapTotal) : MonitorMessages.swapOff),
            MetricFact(label: MonitorMessages.hostUptime, value: Format.duration(host.uptime)),
        ]
    }

    // MARK: 进程

    /// processSummary 是进程表上方的一行统计。
    public static func processSummary(_ list: ProcessList) -> String {
        if list.matched != list.total {
            return MonitorMessages.processMatched(matched: list.matched, total: list.total)
        }
        // 读不到状态的系统（本地开发用的 macOS）上「运行」恒为 0，这时不显示它，免得误导。
        return list.running > 0
            ? MonitorMessages.processRunning(total: list.total, running: list.running)
            : MonitorMessages.processTotal(list.total)
    }

    /// processTruncatedNote 在命中的进程比显示的多时提示缩小范围。
    public static func processTruncatedNote(_ list: ProcessList) -> String? {
        list.matched > list.processes.count ? MonitorMessages.processTruncated(shown: list.processes.count) : nil
    }

    public static func processRows(_ list: ProcessList) -> [ProcessRow] {
        list.processes.map { process in
            ProcessRow(
                pid: process.pid, name: process.name, user: process.user,
                state: MonitorFormat.processState(process.state),
                cpu: MonitorFormat.percent(process.cpu), mem: MonitorFormat.percent(process.mem),
                rss: Format.size(process.rss))
        }
    }
}

extension HistoryRange {
    /// label 是范围选择器上的字。
    public var label: String {
        switch self {
        case .live: MonitorMessages.rangeLive
        case .hour: MonitorMessages.rangeHour
        case .day: MonitorMessages.rangeDay
        case .week: MonitorMessages.rangeWeek
        }
    }

    /// window 写明这个范围看的是多久。
    public var window: String {
        switch self {
        case .live: MonitorMessages.windowLive
        case .hour: MonitorMessages.windowHour
        case .day: MonitorMessages.windowDay
        case .week: MonitorMessages.windowWeek
        }
    }

    /// seconds 是这个范围覆盖的秒数，横轴的格数 = 秒数 / 服务器回的步长；要与后端 `defaultTiers` 的保留时长一致。
    public var seconds: Int {
        switch self {
        case .live: 300
        case .hour: 3600
        case .day: 86_400
        case .week: 604_800
        }
    }
}

extension ProcessSort {
    public var label: String {
        switch self {
        case .cpu: MonitorMessages.sortCpu
        case .mem: MonitorMessages.sortMem
        case .pid: MonitorMessages.sortPid
        case .name: MonitorMessages.sortName
        }
    }
}
