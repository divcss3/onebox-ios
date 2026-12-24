import Foundation
import OneBoxCore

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
    public let load: String
    /// temperature 是「47.3 °C」；没有传感器时为 nil。
    public let temperature: String?
}

public struct MemoryCard: Equatable, Sendable {
    public let percent: Double
    public let ratio: String
    /// usedShare 与 cacheShare 是占总量的百分比：三段之和就是总量，已用在前，缓存接着，剩下的轨道就是空闲。
    public let usedShare: Double
    public let cacheShare: Double
    public let barLabel: String
    public let cache: String
    /// swap 是「25.0%」或「未启用」。
    public let swap: String
}

public struct NetworkCard: Equatable, Sendable {
    public let down: String
    public let up: String
    public let total: String
    /// tcp 是连接数；系统读不到时为 nil。
    public let tcp: Int?
}

public struct DiskCard: Equatable, Sendable {
    /// partition 是概览看的那个分区；一个都没有时为 nil。
    public let partition: Partition?
    /// ratio 是「46.0 / 100.0 GB」；没有分区时为 nil。
    public let ratio: String?
    public let iops: String
}

/// SpecRow 是「服务器规格」弹层里的一行。
public struct SpecRow: Equatable, Sendable, Identifiable {
    public let id: String
    public let label: String
    public let value: String
}

/// MonitorPresentation 把接口的读数整理成卡片与弹层上要写的字，口径逐条对应 Web 的 `OverviewCards.vue` 与 `MonitorView.vue`。
/// 都是纯函数：界面只负责摆，写什么字在这里定，单元测试直接断言。
public enum MonitorPresentation {
    /// 采样比这更旧就提示「数据已过期」：采样协程卡住了，或系统指标读不到。
    public static let staleAfterSeconds = 10.0

    public static func isStale(_ snapshot: Snapshot) -> Bool { snapshot.age >= staleAfterSeconds }

    public static func staleNote(_ snapshot: Snapshot) -> String? {
        isStale(snapshot) ? MonitorMessages.staleNote(seconds: Int(snapshot.age)) : nil
    }

    /// pill 是顶部状态胶囊里的机器说明：主机名、在线时长与系统。
    public static func pill(_ host: HostInfo) -> String {
        MonitorMessages.pill(
            host.hostname, online: Format.duration(host.uptime), system: MonitorFormat.system(host))
    }

    /// specsLabel 是顶部状态胶囊给读屏软件的名字。
    public static func specsLabel(_ host: HostInfo) -> String {
        MonitorMessages.specsLabel(pill(host))
    }

    /// specs 是「服务器规格」弹层里的七行，按 Web 的顺序。
    public static func specs(_ snapshot: Snapshot) -> [SpecRow] {
        let host = snapshot.host
        let cpu = snapshot.cpu
        let memory = snapshot.memory
        let root = rootPartition(snapshot)
        return [
            SpecRow(id: "hostname", label: MonitorMessages.specHostname, value: host.hostname),
            SpecRow(id: "os", label: MonitorMessages.specOs, value: MonitorFormat.system(host)),
            SpecRow(
                id: "kernel", label: MonitorMessages.specKernel,
                value: host.kernel.isEmpty ? Format.noFigure : host.kernel),
            SpecRow(
                id: "cpu", label: MonitorMessages.specCpu,
                value: MonitorMessages.cores(physical: cpu.physicalCores, logical: cpu.logicalCores)),
            SpecRow(
                id: "memory", label: MonitorMessages.specMemory,
                value: memory.swapTotal > 0
                    ? "\(Format.size(memory.total)) + \(Format.size(memory.swapTotal)) Swap"
                    : Format.size(memory.total)),
            SpecRow(
                id: "mount", label: MonitorMessages.specMount,
                value: root.map {
                    "\($0.mount) · \(Format.size($0.total))（已用 \(Format.size($0.used))）"
                } ?? Format.noFigure),
            SpecRow(id: "uptime", label: MonitorMessages.specUptime, value: Format.duration(host.uptime)),
        ]
    }

    public static func cpu(_ snapshot: Snapshot) -> CpuCard {
        let cpu = snapshot.cpu
        return CpuCard(
            usage: cpu.usage,
            cores: MonitorFormat.cores(physical: cpu.physicalCores, logical: cpu.logicalCores),
            load: MonitorFormat.cpuLoad(cpu.usage),
            temperature: cpu.temperature.map(MonitorFormat.temperature))
    }

    public static func memory(_ snapshot: Snapshot) -> MemoryCard {
        let memory = snapshot.memory
        // 总量读不到时给 0：宁可条是空的，也不除以 0；最大值收到 100，与 Web 一致。
        func share(_ bytes: Double) -> Double {
            min(100, memory.total > 0 ? bytes / memory.total * 100 : 0)
        }
        return MemoryCard(
            percent: memory.percent,
            ratio: MonitorFormat.sizeRatio(used: memory.used, total: memory.total),
            usedShare: share(memory.used),
            cacheShare: share(memory.cache),
            barLabel: MonitorMessages.memoryBarLabel(
                used: Format.size(memory.used), cache: Format.size(memory.cache), free: Format.size(memory.free)),
            cache: Format.size(memory.cache),
            swap: memory.swapTotal > 0 ? MonitorFormat.percent(memory.swapPercent) : MonitorMessages.swapOff)
    }

    public static func network(_ snapshot: Snapshot) -> NetworkCard {
        let network = snapshot.network
        return NetworkCard(
            down: MonitorFormat.rate(network.rxRate),
            up: MonitorFormat.rate(network.txRate),
            total: "\(Format.size(network.rxTotal)) / \(Format.size(network.txTotal))",
            tcp: network.tcpEstablished)
    }

    /// rootPartition 是概览看的分区：根分区写满了系统就出问题。没有根分区时取第一个。
    public static func rootPartition(_ snapshot: Snapshot) -> Partition? {
        let partitions = snapshot.disk.partitions
        return partitions.first { $0.mount == "/" } ?? partitions.first
    }

    public static func disk(_ snapshot: Snapshot) -> DiskCard {
        let disk = snapshot.disk
        let partition = rootPartition(snapshot)
        return DiskCard(
            partition: partition,
            ratio: partition.map { MonitorFormat.sizeRatio(used: $0.used, total: $0.total) },
            iops: MonitorMessages.iops(disk.readIops + disk.writeIops))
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
