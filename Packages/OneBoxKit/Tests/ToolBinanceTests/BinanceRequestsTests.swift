import Foundation
import Testing

@testable import ToolBinance

@Suite struct BinanceRequestsTests {
    @Test func orderEncodesSortedKeys() throws {
        let body = try JSONEncoder.sorted().encode(BinanceOrderRequest(symbol: "BTCUSDT", side: .long, qty: "0.1"))
        #expect(
            String(data: body, encoding: .utf8)
                == "{\"qty\":\"0.1\",\"side\":\"long\",\"symbol\":\"BTCUSDT\"}")
    }

    @Test func orderEncodesPriceWhenPresent() throws {
        let body = try JSONEncoder.sorted().encode(
            BinanceOrderRequest(symbol: "QQQUSDT", side: .long, qty: "10", price: "499.50"))
        #expect(
            String(data: body, encoding: .utf8)
                == "{\"price\":\"499.50\",\"qty\":\"10\",\"side\":\"long\",\"symbol\":\"QQQUSDT\"}")
    }

    @Test func closeEncodesSymbol() throws {
        let body = try JSONEncoder.sorted().encode(BinanceCloseRequest(symbol: "QQQUSDT", side: .short))
        #expect(String(data: body, encoding: .utf8) == "{\"side\":\"short\",\"symbol\":\"QQQUSDT\"}")
    }

    @Test func closeLimitEncodesPriceAndQty() throws {
        let body = try JSONEncoder.sorted().encode(
            BinanceCloseLimitRequest(symbol: "QQQUSDT", side: .long, price: "506.51", qty: "10"))
        #expect(
            String(data: body, encoding: .utf8)
                == "{\"price\":\"506.51\",\"qty\":\"10\",\"side\":\"long\",\"symbol\":\"QQQUSDT\"}")
    }

    @Test func modifyEncodesIdPriceAndQty() throws {
        let body = try JSONEncoder.sorted().encode(
            BinanceModifyOrderRequest(symbol: "QQQUSDT", id: "o123456", price: "507.00", qty: "8"))
        #expect(
            String(data: body, encoding: .utf8)
                == "{\"id\":\"o123456\",\"price\":\"507.00\",\"qty\":\"8\",\"symbol\":\"QQQUSDT\"}")
    }
}

extension JSONEncoder {
    fileprivate static func sorted() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }
}
