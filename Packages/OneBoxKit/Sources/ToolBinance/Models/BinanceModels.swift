import Foundation
import OneBoxCore

// 字段与 Web 的 `modules/binance/types.ts`、设计文档 4.1 `BinanceReply` 逐项一致；`CodingKeys` 显式写出。

/// BinanceSide 是持仓方向。
public enum BinanceSide: String, Sendable, Equatable, Codable, CaseIterable {
    case long
    case short
}

/// BinanceOrderSide 是委托方向（币安回 BUY / SELL）。
public enum BinanceOrderSide: String, Sendable, Equatable, Decodable {
    case buy = "BUY"
    case sell = "SELL"
}

/// BinanceLink 是 OneBox 与云服务之间那条线的状态。
public struct BinanceLink: Sendable, Equatable, Decodable {
    public let status: String
    public let message: String

    public static let ok = "ok"
    public static let notConfigured = "not_configured"
    public static let invalidConfig = "invalid_config"
    public static let failed = "failed"

    enum CodingKeys: String, CodingKey {
        case status
        case message
    }
}

/// BinanceProblem 是让交易暂时不能进行的原因。
public struct BinanceProblem: Sendable, Equatable, Decodable {
    public let code: String
    public let message: String

    enum CodingKeys: String, CodingKey {
        case code
        case message
    }
}

/// BinanceMarketSession 是美股或 A 股合约当前所处的标的交易时段；NO_TRADING 表示标的休市（币安合约仍 24 小时交易），起止时间是刚结束那段的窗口。
public struct BinanceMarketSession: Sendable, Equatable, Decodable {
    public let type: String
    public let startTime: Int64
    public let endTime: Int64

    enum CodingKeys: String, CodingKey {
        case type
        case startTime = "start_time"
        case endTime = "end_time"
    }
}

/// BinancePair 是 OneBox 库里的一条交易对配置，并带上行情读数。
public struct BinancePair: Sendable, Equatable, Decodable, Identifiable {
    public var id: String { symbol }
    public let symbol: String
    public let qty: Double
    public let offset: Double
    public let spread: Double
    public let last: Double?
    public let changePct: Double?
    public let priceDecimals: Int
    public let qtyDecimals: Int
    public let session: BinanceMarketSession?

    enum CodingKeys: String, CodingKey {
        case symbol
        case qty
        case offset
        case spread
        case last
        case changePct = "change_pct"
        case priceDecimals = "price_decimals"
        case qtyDecimals = "qty_decimals"
        case session
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        symbol = try c.decode(String.self, forKey: .symbol)
        qty = try c.decode(Double.self, forKey: .qty)
        offset = try c.decode(Double.self, forKey: .offset)
        spread = try c.decode(Double.self, forKey: .spread)
        last = try c.decodeIfPresent(Double.self, forKey: .last)
        changePct = try c.decodeIfPresent(Double.self, forKey: .changePct)
        priceDecimals = try c.decodeIfPresent(Int.self, forKey: .priceDecimals) ?? 2
        qtyDecimals = try c.decodeIfPresent(Int.self, forKey: .qtyDecimals) ?? 2
        session = try c.decodeIfPresent(BinanceMarketSession.self, forKey: .session)
    }
}

/// BinancePosition 是一个方向的持仓。
public struct BinancePosition: Sendable, Equatable, Decodable, Identifiable {
    public var id: String { "\(symbol)-\(side.rawValue)" }
    public let symbol: String
    public let side: BinanceSide
    public let qty: Double
    public let entry: Double
    public let mark: Double
    public let last: Double?
    public let unrealized: Double
    public let closePrice: Double
    public let liquidation: Double
    public let fundingRate: Double
    public let nextFundingTime: Int64
    public let fundingFee: Double
    public let target: Double
    public let stopLoss: Double
    public let stopLossAmount: Double
    public let progress: Double
    public let configured: Bool
    public let priceDecimals: Int
    public let qtyDecimals: Int

    enum CodingKeys: String, CodingKey {
        case symbol
        case side
        case qty
        case entry
        case mark
        case last
        case unrealized
        case closePrice = "close_price"
        case liquidation
        case fundingRate = "funding_rate"
        case nextFundingTime = "next_funding_time"
        case fundingFee = "funding_fee"
        case target
        case stopLoss = "stop_loss"
        case stopLossAmount = "stop_loss_amount"
        case progress
        case configured
        case priceDecimals = "price_decimals"
        case qtyDecimals = "qty_decimals"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        symbol = try c.decode(String.self, forKey: .symbol)
        side = try c.decode(BinanceSide.self, forKey: .side)
        qty = try c.decode(Double.self, forKey: .qty)
        entry = try c.decode(Double.self, forKey: .entry)
        mark = try c.decode(Double.self, forKey: .mark)
        last = try c.decodeIfPresent(Double.self, forKey: .last)
        unrealized = try c.decode(Double.self, forKey: .unrealized)
        closePrice = try c.decodeIfPresent(Double.self, forKey: .closePrice) ?? 0
        liquidation = try c.decodeIfPresent(Double.self, forKey: .liquidation) ?? 0
        fundingRate = try c.decodeIfPresent(Double.self, forKey: .fundingRate) ?? 0
        nextFundingTime = try c.decodeIfPresent(Int64.self, forKey: .nextFundingTime) ?? 0
        fundingFee = try c.decodeIfPresent(Double.self, forKey: .fundingFee) ?? 0
        target = try c.decodeIfPresent(Double.self, forKey: .target) ?? 0
        stopLoss = try c.decodeIfPresent(Double.self, forKey: .stopLoss) ?? 0
        stopLossAmount = try c.decodeIfPresent(Double.self, forKey: .stopLossAmount) ?? 0
        progress = try c.decodeIfPresent(Double.self, forKey: .progress) ?? 0
        configured = try c.decodeIfPresent(Bool.self, forKey: .configured) ?? false
        priceDecimals = try c.decodeIfPresent(Int.self, forKey: .priceDecimals) ?? 2
        qtyDecimals = try c.decodeIfPresent(Int.self, forKey: .qtyDecimals) ?? 2
    }
}

/// BinanceOrderProgressTone 是委托进度条的颜色语义：盈利方向红、亏损方向绿、还没动是中性。
public enum BinanceOrderProgressTone: String, Sendable, Equatable, Decodable {
    case rise
    case fall
    case neutral
}

/// BinanceOrder 是一张委托或条件单。
public struct BinanceOrder: Sendable, Equatable, Decodable, Identifiable {
    public let id: String
    public let symbol: String
    public let side: BinanceOrderSide
    public let positionSide: BinanceSide
    public let tag: String
    public let price: Double
    public let qty: Double
    public let filled: Double
    public let time: Int64
    public let mark: Double
    public let last: Double?
    public let progress: Double
    public let progressTone: BinanceOrderProgressTone
    public let priceDecimals: Int
    public let qtyDecimals: Int

    enum CodingKeys: String, CodingKey {
        case id
        case symbol
        case side
        case positionSide = "position_side"
        case tag
        case price
        case qty
        case filled
        case time
        case mark
        case last
        case progress
        case progressTone = "progress_tone"
        case priceDecimals = "price_decimals"
        case qtyDecimals = "qty_decimals"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        symbol = try c.decode(String.self, forKey: .symbol)
        side = try c.decode(BinanceOrderSide.self, forKey: .side)
        positionSide = try c.decodeIfPresent(BinanceSide.self, forKey: .positionSide) ?? .long
        tag = try c.decode(String.self, forKey: .tag)
        price = try c.decode(Double.self, forKey: .price)
        qty = try c.decode(Double.self, forKey: .qty)
        filled = try c.decode(Double.self, forKey: .filled)
        time = try c.decode(Int64.self, forKey: .time)
        mark = try c.decode(Double.self, forKey: .mark)
        last = try c.decodeIfPresent(Double.self, forKey: .last)
        progress = try c.decodeIfPresent(Double.self, forKey: .progress) ?? 0
        progressTone = try c.decodeIfPresent(BinanceOrderProgressTone.self, forKey: .progressTone) ?? .neutral
        priceDecimals = try c.decodeIfPresent(Int.self, forKey: .priceDecimals) ?? 2
        qtyDecimals = try c.decodeIfPresent(Int.self, forKey: .qtyDecimals) ?? 2
    }
}

/// BinanceAccountState 是云服务读到的账户快照（经 OneBox 合并交易对参数）。
public struct BinanceAccountState: Sendable, Equatable, Decodable {
    public let serverTime: Int64
    public let observedAt: Int64
    public let stale: Bool
    public let problem: BinanceProblem?
    public let positions: [BinancePosition]
    public let orders: [BinanceOrder]

    enum CodingKeys: String, CodingKey {
        case serverTime = "server_time"
        case observedAt = "observed_at"
        case stale
        case problem
        case positions
        case orders
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        serverTime = try c.decode(Int64.self, forKey: .serverTime)
        observedAt = try c.decode(Int64.self, forKey: .observedAt)
        stale = try c.decode(Bool.self, forKey: .stale)
        problem = try c.decodeIfPresent(BinanceProblem.self, forKey: .problem)
        positions = try c.decodeIfPresent([BinancePosition].self, forKey: .positions) ?? []
        orders = try c.decodeIfPresent([BinanceOrder].self, forKey: .orders) ?? []
    }
}

/// BinancePeriod 是一段时间的净盈亏与收益率。
public struct BinancePeriod: Sendable, Equatable, Decodable {
    public let label: String
    public let pnl: Double
    public let opening: Double
    public let ratio: Double

    enum CodingKeys: String, CodingKey {
        case label
        case pnl
        case opening
        case ratio = "return"
    }
}

/// BinanceStats 是本地账本算出的收益统计。
public struct BinanceStats: Sendable, Equatable, Decodable {
    public let startCapital: Double
    public let capital: Double
    public let total: BinancePeriod
    public let today: BinancePeriod
    public let month: BinancePeriod
    public let year: BinancePeriod

    enum CodingKeys: String, CodingKey {
        case startCapital = "start_capital"
        case capital
        case total
        case today
        case month
        case year
    }
}

/// BinanceReply 是读状态与各写接口成功时的共同形状。
public struct BinanceReply: Sendable, Equatable, Decodable {
    public let link: BinanceLink
    public let pairs: [BinancePair]
    public let state: BinanceAccountState?
    public let stats: BinanceStats?

    enum CodingKeys: String, CodingKey {
        case link
        case pairs
        case state
        case stats
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        link = try c.decode(BinanceLink.self, forKey: .link)
        pairs = try c.decodeIfPresent([BinancePair].self, forKey: .pairs) ?? []
        state = try c.decodeIfPresent(BinanceAccountState.self, forKey: .state)
        stats = try c.decodeIfPresent(BinanceStats.self, forKey: .stats)
    }
}
