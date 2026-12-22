import Testing

@testable import ToolBinance

/// 图的读数（只放进无障碍值）：点中了一根就读它，没点中读最新的一根；画在图上的是十字线，文字给读屏软件读。
@Suite
struct BinanceKlineReadoutTests {
    private func readout(
        _ list: [BinanceCandle], selected: Int64? = nil, interval: BinanceKlineInterval = .minutes3
    ) -> BinanceKlineReadout? {
        BinanceKlineReadout(candles: list, selectedOpenTime: selected, interval: interval)
    }

    @Test("一根都没有：没有读数")
    func none() {
        #expect(readout([]) == nil)
    }

    @Test("没点中就读最新的一根：时间与开高低收")
    func latestByDefault() throws {
        let shown = try #require(readout(candles(0, 99)))
        #expect(shown.bar == "11-24 12:57 · 开 649.25 · 高 650.50 · 低 648.50 · 收 649.50")
    }

    @Test("点中了一根就读那一根")
    func selected() throws {
        let list = candles(0, 99)
        let shown = try #require(readout(list, selected: list[10].openTime))
        #expect(shown.bar == "11-24 08:30 · 开 604.75 · 高 606.00 · 低 604.00 · 收 605.00")
    }

    @Test("点中的那一根不在了：回到最新的一根")
    func selectedIsGone() throws {
        let list = candles(0, 99)
        let shown = try #require(readout(list, selected: 1))
        #expect(shown == readout(list))
    }

    @Test("日线的读数写日期")
    func dayInterval() throws {
        let shown = try #require(readout(candles(0, 0), interval: .day1))
        #expect(shown.bar.hasPrefix("2026-11-24 · 开 "))
    }
}
