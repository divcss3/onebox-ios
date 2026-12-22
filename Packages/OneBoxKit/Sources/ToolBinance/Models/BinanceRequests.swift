import Foundation

// 请求体与 Web 的 `types.ts` 一致；会动真钱的接口只在夹具里验证。

/// BinanceOrderRequest 是 `POST /api/binance/order`；price 留空时不编码这个字段（按盘口价下单）。
public struct BinanceOrderRequest: Sendable, Equatable, Encodable {
    public let symbol: String
    public let side: BinanceSide
    public let qty: String
    public let price: String?

    public init(symbol: String, side: BinanceSide, qty: String, price: String? = nil) {
        self.symbol = symbol
        self.side = side
        self.qty = qty
        self.price = price
    }

    enum CodingKeys: String, CodingKey {
        case symbol
        case side
        case qty
        case price
    }
}

/// BinanceCloseRequest 是 `POST /api/binance/close`。
public struct BinanceCloseRequest: Sendable, Equatable, Encodable {
    public let symbol: String
    public let side: BinanceSide

    public init(symbol: String, side: BinanceSide) {
        self.symbol = symbol
        self.side = side
    }

    enum CodingKeys: String, CodingKey {
        case symbol
        case side
    }
}

/// BinanceCloseLimitRequest 是 `POST /api/binance/close-limit`。
public struct BinanceCloseLimitRequest: Sendable, Equatable, Encodable {
    public let symbol: String
    public let side: BinanceSide
    public let price: String
    public let qty: String

    public init(symbol: String, side: BinanceSide, price: String, qty: String) {
        self.symbol = symbol
        self.side = side
        self.price = price
        self.qty = qty
    }

    enum CodingKeys: String, CodingKey {
        case symbol
        case side
        case price
        case qty
    }
}

/// BinanceStopLossRequest 是 `PUT /api/binance/stop-loss`：按亏损金额（负数，0 清除）设置某方向的止损参考价。
public struct BinanceStopLossRequest: Sendable, Equatable, Encodable {
    public let symbol: String
    public let side: BinanceSide
    public let lossAmount: Double

    public init(symbol: String, side: BinanceSide, lossAmount: Double) {
        self.symbol = symbol
        self.side = side
        self.lossAmount = lossAmount
    }

    enum CodingKeys: String, CodingKey {
        case symbol
        case side
        case lossAmount = "loss_amount"
    }
}

/// BinanceModifyOrderRequest 是 `POST /api/binance/modify`。
public struct BinanceModifyOrderRequest: Sendable, Equatable, Encodable {
    public let symbol: String
    public let id: String
    public let price: String
    public let qty: String

    public init(symbol: String, id: String, price: String, qty: String) {
        self.symbol = symbol
        self.id = id
        self.price = price
        self.qty = qty
    }

    enum CodingKeys: String, CodingKey {
        case symbol
        case id
        case price
        case qty
    }
}

/// BinanceCancelRequest 是 `POST /api/binance/cancel`。
public struct BinanceCancelRequest: Sendable, Equatable, Encodable {
    public let symbol: String
    public let id: String

    public init(symbol: String, id: String) {
        self.symbol = symbol
        self.id = id
    }

    enum CodingKeys: String, CodingKey {
        case symbol
        case id
    }
}

/// BinancePairWrite 是添加交易对。
public struct BinancePairWrite: Sendable, Equatable, Encodable {
    public let symbol: String
    public let qty: Double
    public let offset: Double
    public let spread: Double

    public init(symbol: String, qty: Double, offset: Double, spread: Double) {
        self.symbol = symbol
        self.qty = qty
        self.offset = offset
        self.spread = spread
    }

    enum CodingKeys: String, CodingKey {
        case symbol
        case qty
        case offset
        case spread
    }
}

/// BinancePairPatch 是改交易对参数（不含合约名）。
public struct BinancePairPatch: Sendable, Equatable, Encodable {
    public let qty: Double
    public let offset: Double
    public let spread: Double

    public init(qty: Double, offset: Double, spread: Double) {
        self.qty = qty
        self.offset = offset
        self.spread = spread
    }

    enum CodingKeys: String, CodingKey {
        case qty
        case offset
        case spread
    }
}

/// BinancePairOrderRequest 是 `POST /api/binance/pairs/order`：提交全部交易对的新顺序。
public struct BinancePairOrderRequest: Sendable, Equatable, Encodable {
    public let symbols: [String]

    public init(symbols: [String]) {
        self.symbols = symbols
    }

    enum CodingKeys: String, CodingKey {
        case symbols
    }
}

/// BinanceCrossRequest 是改订某交易对的金叉死叉周期。
public struct BinanceCrossRequest: Sendable, Equatable, Encodable {
    public let symbol: String
    public let interval: String

    public init(symbol: String, interval: String) {
        self.symbol = symbol
        self.interval = interval
    }

    enum CodingKeys: String, CodingKey {
        case symbol
        case interval
    }
}
