import Foundation

// 本文件是 `GET /api/monitor/case` 的线上形状，字段与 Web `caseTypes.ts`、后端 `casetemp.go`、`casestore.go` 逐项一致；
// `CodingKeys` 都显式写出。传感器的状态按字符串收：服务器日后加了新状态也不能让整份曲线读不出来，展示时再翻译。

/// CaseRange 是机箱温湿度能看的两个范围，也是 `/case?range=` 的取值。
public enum CaseRange: String, Sendable, CaseIterable, Equatable {
    case day = "24h"
    case threeDays = "3d"
}

/// CaseSensor 是传感器此刻的状态。
public struct CaseSensor: Decodable, Sendable, Equatable {
    /// state 现在是 `searching`（刚启动，还没找过）、`absent`（系统里没有 CP2112，出厂的样子）、`error`（读不出来）、`ok`。
    public let state: String
    /// message 是给人看的一句话；`ok` 时为空。
    public let message: String

    enum CodingKeys: String, CodingKey {
        case state, message
    }
}

/// CaseReading 是传感器最后一次读到的值，读失败期间也留着。
public struct CaseReading: Decodable, Sendable, Equatable {
    /// temperature 是摄氏度，一位小数。
    public let temperature: Double
    /// humidity 是相对湿度，百分比，一位小数。
    public let humidity: Double
    /// age 是读到它到现在的秒数。
    public let age: Double

    enum CodingKeys: String, CodingKey {
        case temperature, humidity, age
    }
}

/// CasePoint 是曲线上的一格：这一格里所有读数的平均。
public struct CasePoint: Decodable, Sendable, Equatable {
    /// t 是这一格的起点，Unix 秒，是步长的整数倍。
    public let t: Int
    public let temp: Double
    public let rh: Double

    enum CodingKeys: String, CodingKey {
        case t, temp, rh
    }
}

/// CaseHistory 是 `/case` 的回答。
public struct CaseHistory: Decodable, Sendable, Equatable {
    /// range 是服务器回显的范围名；页面以自己请求的为准。
    public let range: String
    /// step 是相邻两格相隔的秒数（24 小时是 300，3 天是 900）。
    public let step: Int
    /// now 是服务器此刻的 Unix 秒；横轴以它为右端。
    public let now: Int
    public let sensor: CaseSensor
    /// reading 从没读到过时为 nil。
    public let reading: CaseReading?
    /// points 只有读到过数的格子：拔了传感器、服务停了的那段时间没有点，曲线在那里断开。
    public let points: [CasePoint]

    enum CodingKeys: String, CodingKey {
        case range, step, now, sensor, reading, points
    }
}
