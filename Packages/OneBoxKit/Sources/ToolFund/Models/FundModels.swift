import Foundation

// 本文件是 `GET /api/fund/funds` 的线上形状，字段与 Web `types.ts`、后端 `api_types.go` 逐项一致，`CodingKeys` 都显式写出。
// 金额在接口出口已取整到分（先加总、后取整），份额保留 4 位：页面只管显示，不再做财务运算。

/// PendingItem 是一笔还没确认的流水：要等它的交易日净值公布后才有份额。
public struct PendingItem: Decodable, Sendable, Equatable, Identifiable {
    public let id: Int
    /// kind 是 `buy`、`dca`、`sell`；按字符串收，服务器日后加了新的也不能让整份持仓读不出来，展示时不认识就原样写。
    public let kind: String
    public let tradeDate: String
    public let amount: Double?
    public let shares: Double?

    enum CodingKeys: String, CodingKey {
        case id, kind
        case tradeDate = "trade_date"
        case amount, shares
    }
}

/// Fund 是一只在持仓里的基金（没有归档）。
public struct Fund: Decodable, Sendable, Equatable, Identifiable {
    public let id: Int
    public let code: String
    public let name: String
    /// nav 与 navDate 是最新净值与它的净值日；一条净值都没取到时是 nil。
    public let nav: Double?
    public let navDate: String?
    /// changePct 是最新净值日的日涨跌幅（%，基金公司公布的）。
    public let changePct: Double?
    public let shares: Double
    public let cost: Double
    public let value: Double
    /// daily 是最新净值日的当日收益。
    public let daily: Double
    /// holdingReturn 是持有收益，等于市值减成本。
    public let holdingReturn: Double
    /// realized 是已实现收益：卖出、减仓或清仓时落袋的部分，永远算在累计收益里。
    public let realized: Double
    /// totalReturn 是累计收益，等于持有收益加已实现收益。
    public let totalReturn: Double
    /// dcaAmount 是每个开放日定投多少元；0 表示没开。
    public let dcaAmount: Double
    public let pending: [PendingItem]
    public let createdAt: String

    enum CodingKeys: String, CodingKey {
        case id, code, name, nav
        case navDate = "nav_date"
        case changePct = "change_pct"
        case shares, cost, value, daily
        case holdingReturn = "holding_return"
        case realized
        case totalReturn = "total_return"
        case dcaAmount = "dca_amount"
        case pending
        case createdAt = "created_at"
    }
}

/// ArchivedFund 是已归档的基金：持仓为零，只剩历史和已实现收益。
public struct ArchivedFund: Decodable, Sendable, Equatable, Identifiable {
    public let id: Int
    public let code: String
    public let name: String
    public let archivedAt: String
    public let realized: Double
    public let totalReturn: Double

    enum CodingKeys: String, CodingKey {
        case id, code, name
        case archivedAt = "archived_at"
        case realized
        case totalReturn = "total_return"
    }
}

/// FundSummary 是全部持仓加在一起的汇总。
public struct FundSummary: Decodable, Sendable, Equatable {
    public let value: Double
    public let cost: Double
    public let daily: Double
    public let holdingReturn: Double
    public let realized: Double
    public let totalReturn: Double
    /// navDate 是组合最新的净值日；一条净值都没有时是 nil。
    public let navDate: String?

    enum CodingKeys: String, CodingKey {
        case value, cost, daily
        case holdingReturn = "holding_return"
        case realized
        case totalReturn = "total_return"
        case navDate = "nav_date"
    }
}

/// NavStatus 说明净值公布到哪一天了。
public struct NavStatus: Decodable, Sendable, Equatable {
    public let latestDate: String?
    /// expectedDate 是按基金公司的公布节奏，此刻应该已经有的最新净值日。
    public let expectedDate: String
    /// behind 为真表示最新净值日比应有的更早：净值还没公布，或抓取失败。
    public let behind: Bool

    enum CodingKeys: String, CodingKey {
        case latestDate = "latest_date"
        case expectedDate = "expected_date"
        case behind
    }
}

/// FundsPayload 是持仓页一次读到的全部内容。
public struct FundsPayload: Decodable, Sendable, Equatable {
    /// today 是服务器按北京时间算的今天：页面一律以它为准，不用手机的日期。
    public let today: String
    public let summary: FundSummary
    public let funds: [Fund]
    public let archived: [ArchivedFund]
    public let nav: NavStatus
    /// calendarDegraded 为真表示取不到中国节假日数据，开放日按「周一到周五」估算，页面要提示。
    public let calendarDegraded: Bool

    enum CodingKeys: String, CodingKey {
        case today, summary, funds, archived, nav
        case calendarDegraded = "calendar_degraded"
    }

    /// isEmpty 为真表示一只基金都没有：既没有持仓，也没有归档的。
    public var isEmpty: Bool { funds.isEmpty && archived.isEmpty }
}
