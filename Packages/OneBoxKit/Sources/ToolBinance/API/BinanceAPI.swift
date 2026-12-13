import Foundation
import OneBoxCore

// 币安页的接口按用处拆成几个小协议：一个视图模型只依赖它用到的那一个，测试里的假接口也只要实现那几个方法。
// 下单、撤单、改止盈与一键平仓会动真钱：只在夹具模式里验证，测试与界面测试都不连真实服务器。

/// BinanceStateAPI 是云服务状态的读取（OneBox 代它读，回应里带着线的状态与本地账本的统计）。
public protocol BinanceStateAPI: Sendable {
    func state() async throws -> BinanceReply
}

/// BinanceTradeAPI 是开仓、加仓、撤单、改止盈价与一键平仓。五个接口成功时回的都是和读状态一样的 `BinanceReply`（刷新后的状态）；
/// 失败信封的 `data.code` 说明这次操作有没有可能已经执行，见 `BinanceDoubt`。
public protocol BinanceTradeAPI: Sendable {
    func open(_ request: BinanceOpenRequest) async throws -> BinanceReply
    func add(_ request: BinanceAddRequest) async throws -> BinanceReply
    func cancel(_ request: BinanceCancelRequest) async throws -> BinanceReply
    func setTp(_ request: BinanceTpRequest) async throws -> BinanceReply
    func close(_ request: BinanceCloseRequest) async throws -> BinanceReply
}

/// BinanceKlineAPI 是 K 线的读取。
public protocol BinanceKlineAPI: Sendable {
    /// klines 读 `interval` 周期的 K 线，按开盘时间升序。给了 `from`（毫秒）就只回开盘时间不早于它的那几根，页面用它只补最新的。
    func klines(interval: BinanceKlineInterval, from: Int64?) async throws -> BinanceKlines
}

/// BinanceCrossAPI 是金叉死叉订阅的读与改。
public protocol BinanceCrossAPI: Sendable {
    /// cross 读现在订阅的周期，空串是没有订阅。
    func cross() async throws -> BinanceCrossSubscription
    /// setCross 改订 `interval`（它取代原来订阅的周期），空串是取消；回的是保存后的订阅。
    func setCross(_ interval: String) async throws -> BinanceCrossSubscription
}

/// BinanceHistoryAPI 是日历要的逐日历史。它全部来自 OneBox 的本地账本、不经云服务，所以云服务连不上时照样读得到。
public protocol BinanceHistoryAPI: Sendable {
    /// history 读历史；账本还没开始记账时回应里的 `history` 是 nil。
    func history() async throws -> BinanceHistoryReply
}

/// BinanceAPI 是币安页的状态与下单用到的接口：视图模型一个对象就够。K 线、订阅与历史各有自己的协议，由各自的视图模型持有。
public typealias BinanceAPI = BinanceStateAPI & BinanceTradeAPI

/// LiveBinanceAPI 走 `APIClient` 调后端。
public struct LiveBinanceAPI: BinanceStateAPI, BinanceTradeAPI, BinanceKlineAPI, BinanceCrossAPI, BinanceHistoryAPI {
    /// actionTimeout 是下单类请求的时限，比 OneBox 等云服务的 35 秒再长一点：
    /// 页面先放弃的话，订单可能已经挂出，页面上却成了「超时」。
    public static let actionTimeout: Duration = .seconds(45)

    let client: APIClient

    public init(client: APIClient) { self.client = client }

    public func state() async throws -> BinanceReply {
        try await client.get("/binance/state")
    }

    public func history() async throws -> BinanceHistoryReply {
        try await client.get("/binance/history")
    }

    public func open(_ request: BinanceOpenRequest) async throws -> BinanceReply {
        try await act("/binance/open", request)
    }

    public func add(_ request: BinanceAddRequest) async throws -> BinanceReply {
        try await act("/binance/add", request)
    }

    public func cancel(_ request: BinanceCancelRequest) async throws -> BinanceReply {
        try await act("/binance/cancel", request)
    }

    public func setTp(_ request: BinanceTpRequest) async throws -> BinanceReply {
        try await act("/binance/tp", request)
    }

    public func close(_ request: BinanceCloseRequest) async throws -> BinanceReply {
        try await act("/binance/close", request)
    }

    public func klines(interval: BinanceKlineInterval, from: Int64?) async throws -> BinanceKlines {
        // 参数的先后固定是 interval、from：夹具的路由表按这串文字匹配，和 Web 请求的写法也一样。
        var query = [URLQueryItem(name: "interval", value: interval.rawValue)]
        if let from { query.append(URLQueryItem(name: "from", value: String(from))) }
        return try await client.get("/binance/klines", query: query)
    }

    public func cross() async throws -> BinanceCrossSubscription {
        try await client.get("/binance/cross")
    }

    public func setCross(_ interval: String) async throws -> BinanceCrossSubscription {
        try await client.put("/binance/cross", body: try .json(BinanceCrossRequest(interval: interval)))
    }

    private func act(_ path: String, _ request: some Encodable) async throws -> BinanceReply {
        try await client.post(path, body: try .json(request), options: RequestOptions(timeout: Self.actionTimeout))
    }
}
