import Foundation

// 请求体与 Web 的 `types.ts`（`OpenRequest`、`AddRequest`、`CancelRequest`、`SetTPRequest`、`CloseRequest`）逐字段一致，
// OneBox 的后端与云服务按这些字段解码；`CodingKeys` 一律显式写出。
// 这几个请求会动真钱：只在夹具模式里验证，测试与界面测试都不连真实服务器。

/// BinanceOpenRequest 是 `POST /api/binance/open`：以买一价（做多）或卖一价（做空）挂开仓单。
public struct BinanceOpenRequest: Sendable, Equatable, Encodable {
    public let side: BinanceSide
    /// qty 是张数，页面只给 0.5 的整数倍（`BinanceQuantity` 收过；云服务本身认 0.1 的整数倍），编码成 JSON 数字（`1`、`0.5`）；云服务不接受字符串。
    public let qty: Double
    /// tpUSD 是整个持仓赚到这么多美元就平仓，如 "15.0"；是文本，云服务按十进制精确解析。
    public let tpUSD: String
    /// price 留了空就不编码进请求体；给了就按这个价格挂开仓单。
    public let price: String?

    public init(side: BinanceSide, qty: Double, tpUSD: String, price: String? = nil) {
        self.side = side
        self.qty = qty
        self.tpUSD = tpUSD
        self.price = price
    }

    enum CodingKeys: String, CodingKey {
        case side
        case qty
        case tpUSD = "tp_usd"
        case price
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(side, forKey: .side)
        try container.encode(qty, forKey: .qty)
        try container.encode(tpUSD, forKey: .tpUSD)
        try container.encodeIfPresent(price, forKey: .price)
    }
}

/// BinanceAddRequest 是 `POST /api/binance/add`：给 `side` 方向现有的持仓加仓。
public struct BinanceAddRequest: Sendable, Equatable, Encodable {
    public let side: BinanceSide
    public let qty: Double
    /// tpUSD 给了就在这次加仓成交后改用新的止盈目标；nil 不写进请求体，云服务沿用这个方向原来的。
    /// 页面的加仓表单不选止盈金额（要改止盈去「改止盈价」），所以总是 nil；云服务仍认这个字段。
    public let tpUSD: String?
    public let price: String?

    public init(side: BinanceSide, qty: Double, tpUSD: String? = nil, price: String? = nil) {
        self.side = side
        self.qty = qty
        self.tpUSD = tpUSD
        self.price = price
    }

    enum CodingKeys: String, CodingKey {
        case side
        case qty
        case tpUSD = "tp_usd"
        case price
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(side, forKey: .side)
        try container.encode(qty, forKey: .qty)
        try container.encodeIfPresent(tpUSD, forKey: .tpUSD)
        try container.encodeIfPresent(price, forKey: .price)
    }
}

/// BinanceCancelRequest 是 `POST /api/binance/cancel`：撤销 `side` 方向还没成交的开仓或加仓单；
/// 持仓和它的止盈单、另一个方向的挂单都不受影响。
public struct BinanceCancelRequest: Sendable, Equatable, Encodable {
    public let side: BinanceSide

    public init(side: BinanceSide) {
        self.side = side
    }

    enum CodingKeys: String, CodingKey {
        case side
    }
}

/// BinanceTpRequest 是 `POST /api/binance/tp`：把 `side` 方向的止盈单改挂到 `tpPrice`。
public struct BinanceTpRequest: Sendable, Equatable, Encodable {
    public let side: BinanceSide
    /// tpPrice 是十进制文本，如 "618.80"，云服务按它精确解析。
    public let tpPrice: String

    public init(side: BinanceSide, tpPrice: String) {
        self.side = side
        self.tpPrice = tpPrice
    }

    enum CodingKeys: String, CodingKey {
        case side
        case tpPrice = "tp_price"
    }
}

/// BinanceCloseRequest 是 `POST /api/binance/close`：把 `side` 方向的持仓一键平掉。
/// 它不是市价单：价格由云服务定，离现价 0.1 美元、只挂不吃（空头挂在现价之下、多头挂在现价之上）。请求里不带价格，带了云服务会拒绝。
public struct BinanceCloseRequest: Sendable, Equatable, Encodable {
    public let side: BinanceSide

    public init(side: BinanceSide) {
        self.side = side
    }

    enum CodingKeys: String, CodingKey {
        case side
    }
}

/// BinanceCrossRequest 是 `PUT /api/binance/cross`：改订这个周期的金叉死叉推送（它取代原来订阅的周期）。
/// 它不动钱，只改推送订阅，所以不像上面几个那样要两步确认。`interval` 一定要写出来，空串是取消订阅；漏写后端回 400。
public struct BinanceCrossRequest: Sendable, Equatable, Encodable {
    public let interval: String

    public init(interval: String) { self.interval = interval }

    enum CodingKeys: String, CodingKey {
        case interval
    }
}
