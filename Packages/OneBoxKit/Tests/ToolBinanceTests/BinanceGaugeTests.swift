import Foundation
import Testing

@testable import ToolBinance

struct BinanceGaugeTests {
    private func position(_ json: String) throws -> BinancePosition {
        try JSONDecoder().decode(BinancePosition.self, from: Data(json.utf8))
    }

    @Test("亏损按目标距离填充绿色进度条")
    func lossFillsTheGreenBar() throws {
        let position = try position(
            #"{"symbol":"QQQUSDT","side":"short","qty":10,"entry":670.74,"mark":678.17,"unrealized":-74.52,"target":664.03,"progress":1,"price_decimals":2,"qty_decimals":2}"#
        )
        let gauge = BinanceGauge.make(position: position)
        #expect(gauge.fraction == 1)
        #expect(gauge.tone == .fall)
        #expect(gauge.text == "亏损 74.52 美元，已到目标距离的 100%")
    }

    @Test("盈利仍是红色进度条")
    func profitStaysRed() throws {
        let position = try position(
            #"{"symbol":"QQQUSDT","side":"long","qty":10,"entry":500,"mark":505,"unrealized":50,"target":510,"progress":0.5,"price_decimals":2,"qty_decimals":2}"#
        )
        let gauge = BinanceGauge.make(position: position)
        #expect(gauge.fraction == 0.5)
        #expect(gauge.tone == .rise)
    }
}
