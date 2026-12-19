import Foundation
import Testing

@testable import ToolBinance

@Suite struct BinanceRequestsTests {
    @Test func orderEncodesSortedKeys() throws {
        let body = try JSONEncoder.sorted().encode(BinanceOrderRequest(symbol: "BTCUSDT", side: .long))
        #expect(String(data: body, encoding: .utf8) == "{\"side\":\"long\",\"symbol\":\"BTCUSDT\"}")
    }

    @Test func closeEncodesSymbol() throws {
        let body = try JSONEncoder.sorted().encode(BinanceCloseRequest(symbol: "QQQUSDT", side: .short))
        #expect(String(data: body, encoding: .utf8) == "{\"side\":\"short\",\"symbol\":\"QQQUSDT\"}")
    }
}

extension JSONEncoder {
    fileprivate static func sorted() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }
}
