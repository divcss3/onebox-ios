import Foundation

// 本文件是 `GET /api/meter/status`、`/power`、`/usage` 的线上形状，字段与 Web `meterTypes.ts`、后端 `meter/module.go`、`store.go` 逐项一致；
// `CodingKeys` 都显式写出。电量由独立的 meter 工具提供，页面却长在服务器监控里：监控页是看这台机器的地方，插座量的正是它的功耗。

/// MeterDevice 是统计的是哪一个插座：Linux 服务器插座或 Windows 主机插座，也是接口 `?device=` 的取值。
public enum MeterDevice: String, Sendable, CaseIterable, Equatable {
    case linux
    case windows
}

/// MeterReading 是插座最近一次上报的读数；插座没报的量是 nil。
public struct MeterReading: Decodable, Sendable, Equatable {
    /// power 是瓦。
    public let power: Double
    /// voltage 是伏。
    public let voltage: Double?
    /// current 是安。
    public let current: Double?
    /// energy 是插座自己的累计电量，千瓦时；页面不用它画图，统计以服务器记下的增量为准。
    public let energy: Double?
    /// age 是收到它到现在的秒数。
    public let age: Double

    enum CodingKeys: String, CodingKey {
        case power, voltage, current, energy, age
    }
}

/// MeterStatus 是 `/meter/status` 的回答。
public struct MeterStatus: Decodable, Sendable, Equatable {
    /// listening 表示接收口是否开着：只有管理员在「系统管理」里填了监听地址才开。
    public let listening: Bool
    /// address 是实际监听的地址，没开时为空。
    public let address: String
    /// listenError 是设了地址却开不起来的原因（端口被占用、地址写错），否则为空。
    public let listenError: String
    /// clients 是已连着的插座数。
    public let clients: Int
    /// reading 从没收到过读数时为 nil。
    public let reading: MeterReading?
    /// today 是今天的日期（北京时间，`YYYY-MM-DD`）：电量按北京时间的自然日、自然月统计。
    public let today: String
    public let todayKWh: Double
    public let monthKWh: Double

    enum CodingKeys: String, CodingKey {
        case listening, address, clients, reading, today
        case listenError = "listen_error"
        case todayKWh = "today_kwh"
        case monthKWh = "month_kwh"
    }
}

/// PowerPoint 是功率曲线上的一个点。
public struct PowerPoint: Decodable, Sendable, Equatable {
    /// t 是这一分钟的起点，Unix 秒。
    public let t: Int
    /// w 是这一分钟的平均功率，瓦。
    public let w: Double

    enum CodingKeys: String, CodingKey {
        case t, w
    }
}

/// PowerHistory 是 `/power` 的回答。
public struct PowerHistory: Decodable, Sendable, Equatable {
    /// step 是相邻两点相隔的秒数。
    public let step: Int
    /// now 是服务器此刻的 Unix 秒；横轴以它为右端。
    public let now: Int
    public let points: [PowerPoint]

    enum CodingKeys: String, CodingKey {
        case step, now, points
    }
}

/// UsageBy 是统计的口径，也是 `/usage?by=` 的取值：每天，或每个月。
public enum UsageBy: String, Sendable, CaseIterable, Equatable {
    case day, month
}

/// UsageRow 是用电量的一行。
public struct UsageRow: Decodable, Sendable, Equatable {
    /// key 日是 `2026-11-27`，月是 `2026-11`。
    public let key: String
    /// kwh 是千瓦时，最多六位小数：服务器不取整，页面把各行相加之后才取三位，合计才与 `MeterStatus` 里的本月对得上。
    public let kwh: Double

    enum CodingKeys: String, CodingKey {
        case key, kwh
    }
}

/// Usage 是 `/usage` 的回答。
public struct Usage: Decodable, Sendable, Equatable {
    /// by 是服务器回显的口径名，页面据它决定按日还是按月画。
    public let by: String
    /// month 在 `by` 为 `day` 时是看的哪个月（`YYYY-MM`），为 `month` 时为空。
    public let month: String
    /// from 是能看的最早的月份：统计只保留当月加前 11 个月。
    public let from: String
    /// to 是能看的最晚的月份，即当月。
    public let to: String
    /// today 是今天的日期（北京时间）。
    public let today: String
    /// rows 只有记录过的日或月；没记录的日子不出现。
    public let rows: [UsageRow]

    enum CodingKeys: String, CodingKey {
        case by, month, from, to, today, rows
    }
}
