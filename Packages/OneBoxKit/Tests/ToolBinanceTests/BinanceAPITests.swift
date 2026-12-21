import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolBinance

@Suite struct BinanceAPITests {
    @Test func readsState() async throws {
        let h = APIHarness()
        let body = String(decoding: try Fixture.data("binance/state.json"), as: UTF8.self)
        h.transport.stub("GET", "/api/binance/state", .json(body))
        let reply = try await LiveBinanceAPI(client: h.api).state()
        #expect(reply.pairs.first?.symbol == "QQQUSDT")
        #expect(reply.state?.positions.count == 2)
    }

    @Test func readsBalance() async throws {
        let h = APIHarness()
        let body = String(decoding: try Fixture.data("binance/balance.json"), as: UTF8.self)
        h.transport.stub("GET", "/api/binance/balance", .json(body))
        let reply = try await LiveBinanceAPI(client: h.api).balance()
        #expect(reply.balance?.total == "125.5")
        #expect(reply.error == "")
    }

    @Test func postsPairOrder() async throws {
        let h = APIHarness()
        let body = String(decoding: try Fixture.data("binance/state-reordered.json"), as: UTF8.self)
        h.transport.stub("POST", "/api/binance/pairs/order", .json(body))
        let reply = try await LiveBinanceAPI(client: h.api).reorderPairs(
            BinancePairOrderRequest(symbols: ["ANTUSDT", "QQQUSDT", "BTCUSDT", "SOLUSDT"]))
        #expect(reply.pairs.map(\.symbol) == ["ANTUSDT", "QQQUSDT", "BTCUSDT", "SOLUSDT"])
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.path == "/api/binance/pairs/order")
        #expect(sent.urlRequest.httpMethod == "POST")
        #expect(sent.urlRequest.timeoutInterval == 45)
        let data = try #require(sent.urlRequest.httpBody)
        let sentBody = try JSONSerialization.jsonObject(with: data) as? [String: [String]]
        #expect(
            sentBody == [
                "symbols": ["ANTUSDT", "QQQUSDT", "BTCUSDT", "SOLUSDT"]
            ])
    }

    @Test func postsOrder() async throws {
        let h = APIHarness()
        let body = String(decoding: try Fixture.data("binance/reply-order-long.json"), as: UTF8.self)
        h.transport.stub("POST", "/api/binance/order", .json(body))
        _ = try await LiveBinanceAPI(client: h.api).order(
            BinanceOrderRequest(symbol: "QQQUSDT", side: .long, qty: "10"))
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.path == "/api/binance/order")
        #expect(sent.urlRequest.timeoutInterval == 45)
    }
}
