import Foundation

// 本文件是 `GET /api/fund/history` 的线上形状，字段与 Web `types.ts`、后端 `api_types.go` 逐项一致，`CodingKeys` 都显式写出。

/// FundHistoryPoint 是组合在某个净值日收盘后的状态；缺净值的基金沿用它上一次的快照。
public struct FundHistoryPoint: Decodable, Sendable, Equatable {
    public let date: String
    public let value: Double
    public let cost: Double
    /// daily 是当日收益。
    public let daily: Double
    /// totalReturn 是累计收益（含已实现）。
    public let totalReturn: Double
    public let realized: Double

    enum CodingKeys: String, CodingKey {
        case date, value, cost, daily
        case totalReturn = "total_return"
        case realized
    }

    public init(
        date: String, value: Double, cost: Double, daily: Double, totalReturn: Double, realized: Double
    ) {
        self.date = date
        self.value = value
        self.cost = cost
        self.daily = daily
        self.totalReturn = totalReturn
        self.realized = realized
    }
}

/// FundHistory 是收益曲线与盈亏日历一次读到的全部内容。
public struct FundHistory: Decodable, Sendable, Equatable {
    /// today 是服务器按北京时间算的今天，日历里「今天」的高亮与翻页的上限都以它为准，不用手机的日期。
    public let today: String
    /// firstDate 与 latestDate 是历史里最早与最晚的净值日；一个点都没有时是 nil。
    public let firstDate: String?
    public let latestDate: String?
    /// points 按净值日升序，每个净值日一个点。
    public let points: [FundHistoryPoint]
    /// restDays 是日历里标「休」的工作日：中国休市日、没有净值的工作日，以及净值还没到的将来的美国休市日；可以晚于今天。
    public let restDays: [String]

    enum CodingKeys: String, CodingKey {
        case today
        case firstDate = "first_date"
        case latestDate = "latest_date"
        case points
        case restDays = "rest_days"
    }

    public init(
        today: String, firstDate: String?, latestDate: String?, points: [FundHistoryPoint], restDays: [String]
    ) {
        self.today = today
        self.firstDate = firstDate
        self.latestDate = latestDate
        self.points = points
        self.restDays = restDays
    }
}
