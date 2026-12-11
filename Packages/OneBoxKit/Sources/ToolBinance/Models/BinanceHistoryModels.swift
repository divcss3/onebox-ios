import Foundation

// 字段与 Web 的 `modules/binance/types.ts`（`CalendarDay`、`History`、`HistoryReply`）、后端 `ledger.go` 的 `calendarDay`、`history` 逐项一致；
// `CodingKeys` 一律显式写出，不靠键名转换策略。月与年的合计复用 `BinancePeriod`（定义在 `BinanceModels.swift`，统计也用它）。

/// BinanceCalendarDay 是日历里有过收入流水的一天；没有流水的日子不会出现在列表里。
public struct BinanceCalendarDay: Sendable, Equatable, Decodable {
    /// date 是北京日，如 `2026-11-24`。
    public let date: String
    /// pnl 是当天净盈亏。
    public let pnl: Double
    /// ratio 是当天净盈亏 / 当天期初资金，0.0123 表示 1.23%。
    public let ratio: Double

    enum CodingKeys: String, CodingKey {
        case date
        case pnl
        case ratio = "return"
    }
}

/// BinanceHistory 是日历用的完整历史：从记账起点到今天，凡是有过收入流水的北京日、月、年各一项（旧到新）。
public struct BinanceHistory: Sendable, Equatable, Decodable {
    /// first 是记账起点所在的北京日：日历不往更早翻。
    public let first: String
    /// today 是云服务说的今天（北京日）：日历不往后翻，也以它定一开始翻到哪个月；不用手机的日期。
    public let today: String
    public let days: [BinanceCalendarDay]
    /// months 的 `label` 形如 `2026-11`。
    public let months: [BinancePeriod]
    /// years 的 `label` 形如 `2026`。
    public let years: [BinancePeriod]

    public init(
        first: String, today: String, days: [BinanceCalendarDay], months: [BinancePeriod], years: [BinancePeriod]
    ) {
        self.first = first
        self.today = today
        self.days = days
        self.months = months
        self.years = years
    }

    enum CodingKeys: String, CodingKey {
        case first
        case today
        case days
        case months
        case years
    }

    /// 三个列表没有内容时后端可能回 `null`（Go 的空切片），当作空列表。
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        first = try container.decode(String.self, forKey: .first)
        today = try container.decode(String.self, forKey: .today)
        days = try container.decodeIfPresent([BinanceCalendarDay].self, forKey: .days) ?? []
        months = try container.decodeIfPresent([BinancePeriod].self, forKey: .months) ?? []
        years = try container.decodeIfPresent([BinancePeriod].self, forKey: .years) ?? []
    }
}

/// BinanceHistoryReply 是 `GET /api/binance/history` 的回应。逐日的历史全部来自 OneBox 的本地账本，不经云服务，所以没有线的状态。
public struct BinanceHistoryReply: Sendable, Equatable, Decodable {
    /// history 为 nil 表示账本还没开始记账。
    public let history: BinanceHistory?

    public init(history: BinanceHistory?) {
        self.history = history
    }

    enum CodingKeys: String, CodingKey {
        case history
    }
}
