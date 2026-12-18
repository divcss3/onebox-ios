import Foundation
import OneBoxTestSupport
import Testing

@testable import ToolBinance

@Suite struct BinanceKlineAPITests {
    @Test func readsKlinesWithSymbol() async throws {
        let h = APIHarness()
        let body = String(decoding: try Fixture.data("binance/klines-15m.json"), as: UTF8.self)
        h.transport.stub("GET", "/api/binance/klines", .json(body))
        _ = try await LiveBinanceAPI(client: h.api).klines(symbol: "BTCUSDT", interval: .minutes15, from: nil)
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.path.contains("symbol=BTCUSDT"))
        #expect(sent.path.contains("interval=15m"))
    }

    @Test func writesCrossWithSymbol() async throws {
        let h = APIHarness()
        h.transport.stub("PUT", "/api/binance/cross", .json(#"{"interval":"15m"}"#))
        _ = try await LiveBinanceAPI(client: h.api).setCross(symbol: "BTCUSDT", interval: "15m")
        let sent = try #require(h.transport.lastRequest)
        let text = String(decoding: try #require(sent.body), as: UTF8.self)
        #expect(text.contains("BTCUSDT"))
        #expect(text.contains("15m"))
    }
}
