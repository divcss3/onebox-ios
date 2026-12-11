import Foundation

// 本文件是 `GET /api/monitor/snapshot`、`/history`、`/processes` 的线上形状，字段与 Web `types.ts`、后端 `types.go`、`history.go` 逐项一致；
// `CodingKeys` 都显式写出。字节数与速率都用 `Double`：大磁盘的字节数仍在 2^53 以内，而速率本来就是小数。

/// HistoryRange 是历史曲线的四个范围，也是 `/history?range=` 的取值。
public enum HistoryRange: String, Sendable, CaseIterable, Equatable {
    case live
    case hour = "1h"
    case day = "24h"
    case week = "7d"
}

/// ProcessSort 是进程表的排序依据，也是 `/processes?sort=` 的取值。
public enum ProcessSort: String, Sendable, CaseIterable, Equatable {
    case cpu, mem, pid, name
}

public struct HostInfo: Decodable, Sendable, Equatable {
    public let hostname: String
    public let os: String
    public let platform: String
    public let platformVersion: String
    public let kernel: String
    public let arch: String
    /// virtualization 不在虚拟机或容器里时为空串。
    public let virtualization: String
    /// uptime 是开机以来的秒数。
    public let uptime: Double

    enum CodingKeys: String, CodingKey {
        case hostname, os, platform, kernel, arch, virtualization, uptime
        case platformVersion = "platform_version"
    }
}

public struct CpuInfo: Decodable, Sendable, Equatable {
    public let model: String
    /// physicalCores 读不到时为 0。
    public let physicalCores: Int
    public let logicalCores: Int
    public let usage: Double
    public let user: Double
    public let system: Double
    public let perCore: [Double]
    /// load 是 1、5、15 分钟平均负载。
    public let load: [Double]
    /// temperature 是摄氏度；没有传感器时为 nil。
    public let temperature: Double?

    enum CodingKeys: String, CodingKey {
        case model, usage, user, system, load, temperature
        case physicalCores = "physical_cores"
        case logicalCores = "logical_cores"
        case perCore = "per_core"
    }
}

public struct MemoryInfo: Decodable, Sendable, Equatable {
    public let total: Double
    public let used: Double
    public let cache: Double
    public let free: Double
    public let percent: Double
    public let swapTotal: Double
    public let swapUsed: Double
    public let swapPercent: Double

    enum CodingKeys: String, CodingKey {
        case total, used, cache, free, percent
        case swapTotal = "swap_total"
        case swapUsed = "swap_used"
        case swapPercent = "swap_percent"
    }
}

public struct NetworkInterface: Decodable, Sendable, Equatable {
    public let name: String
    public let up: Bool
    public let addresses: [String]
    public let mac: String
    public let mtu: Int
    /// counted 表示它是否计入总流量。
    public let counted: Bool
    public let rxRate: Double
    public let txRate: Double
    public let rxTotal: Double
    public let txTotal: Double

    enum CodingKeys: String, CodingKey {
        case name, up, addresses, mac, mtu, counted
        case rxRate = "rx_rate"
        case txRate = "tx_rate"
        case rxTotal = "rx_total"
        case txTotal = "tx_total"
    }
}

public struct NetworkInfo: Decodable, Sendable, Equatable {
    public let rxRate: Double
    public let txRate: Double
    public let rxTotal: Double
    public let txTotal: Double
    /// tcpEstablished 读不到时为 nil。
    public let tcpEstablished: Int?
    public let interfaces: [NetworkInterface]

    enum CodingKeys: String, CodingKey {
        case interfaces
        case rxRate = "rx_rate"
        case txRate = "tx_rate"
        case rxTotal = "rx_total"
        case txTotal = "tx_total"
        case tcpEstablished = "tcp_established"
    }
}

public struct Partition: Decodable, Sendable, Equatable {
    public let mount: String
    public let device: String
    public let fstype: String
    public let total: Double
    public let used: Double
    public let free: Double
    public let percent: Double
    /// inodePercent 文件系统没有固定 inode 总数时为 nil。
    public let inodePercent: Double?

    enum CodingKeys: String, CodingKey {
        case mount, device, fstype, total, used, free, percent
        case inodePercent = "inode_percent"
    }
}

public struct DiskInfo: Decodable, Sendable, Equatable {
    public let readRate: Double
    public let writeRate: Double
    public let readIops: Double
    public let writeIops: Double
    public let partitions: [Partition]

    enum CodingKeys: String, CodingKey {
        case partitions
        case readRate = "read_rate"
        case writeRate = "write_rate"
        case readIops = "read_iops"
        case writeIops = "write_iops"
    }
}

/// Snapshot 是此刻的读数。
public struct Snapshot: Decodable, Sendable, Equatable {
    /// time 是最新一次采样的时间，Unix 秒。
    public let time: Double
    /// age 是这次采样距响应时已过去的秒数；采样停滞时越来越大。
    public let age: Double
    public let host: HostInfo
    public let cpu: CpuInfo
    public let memory: MemoryInfo
    public let network: NetworkInfo
    public let disk: DiskInfo

    enum CodingKeys: String, CodingKey {
        case time, age, host, cpu, memory, network, disk
    }
}

/// HistoryPoint 是历史曲线上的一个点：除 `t` 外都是这个时间桶里的平均。
public struct HistoryPoint: Decodable, Sendable, Equatable {
    /// t 是所在时间桶的起始时刻，Unix 秒。
    public let t: Int
    public let cpu: Double
    public let user: Double
    public let system: Double
    public let mem: Double
    public let cache: Double
    public let swap: Double
    public let rx: Double
    public let tx: Double
    public let diskRead: Double
    public let diskWrite: Double
    public let load1: Double

    enum CodingKeys: String, CodingKey {
        case t, cpu, user, system, mem, cache, swap, rx, tx, load1
        case diskRead = "disk_read"
        case diskWrite = "disk_write"
    }
}

/// History 是 `/history` 的回答。
public struct History: Decodable, Sendable, Equatable {
    /// range 是服务器回显的范围名；页面以自己请求的为准。
    public let range: String
    /// step 是相邻两点的间隔，秒。
    public let step: Int
    /// now 是服务器此刻的 Unix 秒；图表的横轴以它为右端。
    public let now: Int
    public let points: [HistoryPoint]

    enum CodingKeys: String, CodingKey {
        case range, step, now, points
    }
}

/// MonitorProcess 是进程表里的一行。取名避开 Foundation 的 `ProcessInfo`。
public struct MonitorProcess: Decodable, Sendable, Equatable, Identifiable {
    public let pid: Int
    public let name: String
    public let user: String
    /// state 非 Linux 系统读不到时为空串。
    public let state: String
    /// cpu 是占整台机器全部逻辑核心的百分比。
    public let cpu: Double
    /// mem 是常驻内存占物理内存的百分比。
    public let mem: Double
    /// rss 是常驻内存，字节。
    public let rss: Double

    public var id: Int { pid }

    enum CodingKeys: String, CodingKey {
        case pid, name, user, state, cpu, mem, rss
    }
}

/// ProcessList 是 `/processes` 的回答。
public struct ProcessList: Decodable, Sendable, Equatable {
    public let total: Int
    public let running: Int
    /// matched 是通过搜索条件的个数；没有条件时等于 `total`。
    public let matched: Int
    public let processes: [MonitorProcess]

    enum CodingKeys: String, CodingKey {
        case total, running, matched, processes
    }
}

/// ProcessQuery 是一次进程请求的条件。
public struct ProcessQuery: Sendable, Equatable {
    public var sort: ProcessSort
    /// q 按进程名或 PID 搜索；空串表示不过滤。
    public var q: String

    public init(sort: ProcessSort = .cpu, q: String = "") {
        self.sort = sort
        self.q = q
    }
}
