import Foundation

// 本文件是基金的流水与写操作的线上形状：`GET /api/fund/funds/:id/transactions` 的流水、记一笔交易的回答，
// 以及各个写操作的请求体。字段与 Web `types.ts`、后端一一对应，`CodingKeys` 都显式写出。
// 请求体里没有值的项不写进 JSON（合成的编码对可选值就是这样），与 Web 里 `undefined` 的字段被丢掉一致。

/// FundTransaction 是一笔流水：买入、定投、卖出或校准。
public struct FundTransaction: Decodable, Sendable, Equatable, Identifiable {
    public let id: Int
    /// kind 是 `buy`、`dca`、`sell`、`calibrate`；按字符串收，服务器日后加了新的也不能让整张流水读不出来，展示时不认识就原样写。
    public let kind: String
    /// status 是 `pending`（等交易日的净值公布）或 `confirmed`。
    public let status: String
    public let tradeDate: String
    /// amount 在买入与定投是买入金额，卖出是成交金额，校准是校准后的持仓成本；待确认时可能还没有。
    public let amount: Double?
    /// shares 在买入与定投是确认的份额，卖出是卖出份额，校准是校准后的持有份额。
    public let shares: Double?
    public let nav: Double?
    public let createdAt: String

    enum CodingKeys: String, CodingKey {
        case id, kind, status
        case tradeDate = "trade_date"
        case amount, shares, nav
        case createdAt = "created_at"
    }
}

/// RecordTradeResult 是记一笔买入或卖出的回答：这笔流水，以及记完之后这只基金的样子。
public struct RecordTradeResult: Decodable, Sendable, Equatable {
    public let transaction: FundTransaction
    public let fund: Fund
}

/// AddFundInput 是添加基金的请求体。不填名称就由服务器按代码去东方财富查；份额与持有收益是从基金 App 抄来的，两个都不填就只建基金、不建仓。
public struct AddFundInput: Encodable, Sendable, Equatable {
    public var code: String
    public var name: String?
    public var shares: Double?
    public var holdingReturn: Double?
    public var dcaAmount: Double?

    enum CodingKeys: String, CodingKey {
        case code, name, shares
        case holdingReturn = "holding_return"
        case dcaAmount = "dca_amount"
    }
}

/// UpdateFundInput 是改名或改定投金额的请求体，一次只带要改的那一项。
public struct UpdateFundInput: Encodable, Sendable, Equatable {
    public var name: String?
    public var dcaAmount: Double?

    enum CodingKeys: String, CodingKey {
        case name
        case dcaAmount = "dca_amount"
    }
}

/// CalibrateInput 是校准持仓的请求体：以最新净值日为准，整体重置份额与持有收益。
public struct CalibrateInput: Encodable, Sendable, Equatable {
    public var shares: Double
    public var holdingReturn: Double

    enum CodingKeys: String, CodingKey {
        case shares
        case holdingReturn = "holding_return"
    }
}

/// RecordTradeInput 是记一笔买入或卖出的请求体。买入带金额；卖出带份额，或者 `all` 为真表示全部卖出；
/// 日期不填由服务器按此刻定（15:00 前当天，之后下一个开放日），非开放日顺延到下一个开放日。
public struct RecordTradeInput: Encodable, Sendable, Equatable {
    public var kind: String
    public var amount: Double?
    public var shares: Double?
    public var all: Bool?
    public var date: String?
}
