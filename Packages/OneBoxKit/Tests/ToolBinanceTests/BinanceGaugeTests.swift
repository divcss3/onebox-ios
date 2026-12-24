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

    private func order(_ json: String) throws -> BinanceOrder {
        try JSONDecoder().decode(BinanceOrder.self, from: Data(json.utf8))
    }

    @Test("委托进度按后端给的进度与颜色语义显示")
    func orderProgressUsesServerTone() throws {
        let halfway = try order(
            #"{"id":"o1","symbol":"QQQUSDT","side":"SELL","position_side":"long","tag":"平多","price":120,"qty":10,"filled":0,"time":1,"mark":110,"progress":0.5,"progress_tone":"rise"}"#
        )
        let rising = BinanceGauge.make(order: halfway)
        #expect(rising.fraction == 0.5)
        #expect(rising.tone == .rise)
        #expect(rising.text == "已到委托进度的 50%")

        let losing = try order(
            #"{"id":"o2","symbol":"QQQUSDT","side":"SELL","position_side":"long","tag":"平多","price":90,"qty":10,"filled":0,"time":1,"mark":95,"progress":0.5,"progress_tone":"fall"}"#
        )
        #expect(BinanceGauge.make(order: losing).tone == .fall)

        let untouched = try order(
            #"{"id":"o3","symbol":"QQQUSDT","side":"BUY","position_side":"long","tag":"买入做多","price":100,"qty":10,"filled":0,"time":1,"mark":110,"progress":0,"progress_tone":"neutral"}"#
        )
        let zero = BinanceGauge.make(order: untouched)
        #expect(zero.fraction == 0)
        #expect(zero.tone == .neutral)
        #expect(zero.text == "暂无委托进度")
    }
}
