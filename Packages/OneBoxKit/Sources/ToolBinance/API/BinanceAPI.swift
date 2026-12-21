import Foundation
import OneBoxCore

/// BinanceStateAPI 读状态与维护交易对列表。
public protocol BinanceStateAPI: Sendable {
    func state() async throws -> BinanceReply
    func addPair(_ body: BinancePairWrite) async throws -> BinanceReply
    func updatePair(symbol: String, body: BinancePairPatch) async throws -> BinanceReply
    func deletePair(symbol: String) async throws -> BinanceReply
    func reorderPairs(_ body: BinancePairOrderRequest) async throws -> BinanceReply
}

/// BinanceTradeAPI 是开仓、平仓与撤单。
public protocol BinanceTradeAPI: Sendable {
    func order(_ request: BinanceOrderRequest) async throws -> BinanceReply
    func close(_ request: BinanceCloseRequest) async throws -> BinanceReply
    func closeLimit(_ request: BinanceCloseLimitRequest) async throws -> BinanceReply
    func modify(_ request: BinanceModifyOrderRequest) async throws -> BinanceReply
    func cancel(_ request: BinanceCancelRequest) async throws -> BinanceReply
}

/// BinanceKlineAPI 按交易对读 K 线。
public protocol BinanceKlineAPI: Sendable {
    func klines(symbol: String, interval: BinanceKlineInterval, from: Int64?) async throws -> BinanceKlines
}

/// BinanceCrossAPI 按交易对读改金叉死叉订阅。
public protocol BinanceCrossAPI: Sendable {
    func cross(symbol: String) async throws -> BinanceCrossSubscription
    func setCross(symbol: String, interval: String) async throws -> BinanceCrossSubscription
}

/// BinanceHistoryAPI 读日历历史。
public protocol BinanceHistoryAPI: Sendable {
    func history() async throws -> BinanceHistoryReply
}

/// BinanceBalanceAPI 读账户钱包总余额。
public protocol BinanceBalanceAPI: Sendable {
    func balance() async throws -> BinanceBalanceReply
}

public typealias BinanceAPI = BinanceStateAPI & BinanceTradeAPI & BinanceBalanceAPI

/// LiveBinanceAPI 走 `APIClient` 调后端。
public struct LiveBinanceAPI: BinanceStateAPI, BinanceTradeAPI, BinanceKlineAPI, BinanceCrossAPI,
    BinanceHistoryAPI, BinanceBalanceAPI
{
    public static let actionTimeout: Duration = .seconds(45)

    let client: APIClient

    public init(client: APIClient) { self.client = client }

    public func state() async throws -> BinanceReply {
        try await client.get("/binance/state")
    }

    public func history() async throws -> BinanceHistoryReply {
        try await client.get("/binance/history")
    }

    public func balance() async throws -> BinanceBalanceReply {
        try await client.get("/binance/balance")
    }

    public func addPair(_ body: BinancePairWrite) async throws -> BinanceReply {
        try await act("/binance/pairs", body)
    }

    public func updatePair(symbol: String, body: BinancePairPatch) async throws -> BinanceReply {
        try await act("/binance/pairs/\(symbol)", body, method: .put)
    }

    public func deletePair(symbol: String) async throws -> BinanceReply {
        try await client.delete("/binance/pairs/\(symbol)", options: RequestOptions(timeout: Self.actionTimeout))
    }

    public func reorderPairs(_ body: BinancePairOrderRequest) async throws -> BinanceReply {
        try await act("/binance/pairs/order", body)
    }

    public func order(_ request: BinanceOrderRequest) async throws -> BinanceReply {
        try await act("/binance/order", request)
    }

    public func close(_ request: BinanceCloseRequest) async throws -> BinanceReply {
        try await act("/binance/close", request)
    }

    public func closeLimit(_ request: BinanceCloseLimitRequest) async throws -> BinanceReply {
        try await act("/binance/close-limit", request)
    }

    public func modify(_ request: BinanceModifyOrderRequest) async throws -> BinanceReply {
        try await act("/binance/modify", request)
    }

    public func cancel(_ request: BinanceCancelRequest) async throws -> BinanceReply {
        try await act("/binance/cancel", request)
    }

    public func klines(symbol: String, interval: BinanceKlineInterval, from: Int64?) async throws -> BinanceKlines {
        var query = [
            URLQueryItem(name: "symbol", value: symbol),
            URLQueryItem(name: "interval", value: interval.rawValue),
        ]
        if let from { query.append(URLQueryItem(name: "from", value: String(from))) }
        return try await client.get("/binance/klines", query: query)
    }

    public func cross(symbol: String) async throws -> BinanceCrossSubscription {
        try await client.get("/binance/cross", query: [URLQueryItem(name: "symbol", value: symbol)])
    }

    public func setCross(symbol: String, interval: String) async throws -> BinanceCrossSubscription {
        try await client.put(
            "/binance/cross", body: try .json(BinanceCrossRequest(symbol: symbol, interval: interval)))
    }

    private enum ActMethod { case post, put }

    private func act(_ path: String, _ request: some Encodable, method: ActMethod = .post) async throws
        -> BinanceReply
    {
        let options = RequestOptions(timeout: Self.actionTimeout)
        switch method {
        case .post: return try await client.post(path, body: try .json(request), options: options)
        case .put: return try await client.put(path, body: try .json(request), options: options)
        }
    }
}
