import Testing

@testable import ToolBinance

/// 图上方的两行读数：点中了一根就读它，没点中读最新的一根；读数是文字，读屏软件读得到。
@Suite
struct BinanceKlineReadoutTests {
    private func averages(_ list: [BinanceCandle]) -> [[Double?]] {
        let closes = list.map(\.close)
        return BinanceEMALine.allCases.map { BinanceEMA.series(closes, period: $0.period) }
    }

    private func readout(
        _ list: [BinanceCandle], selected: Int64? = nil, interval: BinanceKlineInterval = .minutes3
    ) -> BinanceKlineReadout? {
        BinanceKlineReadout(
            candles: list, averages: averages(list), selectedOpenTime: selected, interval: interval)
    }

    @Test("一根都没有：没有读数")
    func none() {
        #expect(readout([]) == nil)
    }

    @Test("还没有 K 线时三条均线的位置也在，值都是破折号，次序与均线一致")
    func blankAverages() {
        #expect(BinanceKlineReadout.blankAverages.map(\.line) == [.fast, .mid, .slow])
        #expect(BinanceKlineReadout.blankAverages.map(\.text) == ["—", "—", "—"])
    }

    @Test("没点中就读最新的一根：时间与开高低收，加三条均线在这一根上的值")
    func latestByDefault() throws {
        let list = candles(0, 99)
        let shown = try #require(readout(list))
        #expect(shown.bar == "11-24 12:57 · 开 649.25 · 高 650.50 · 低 648.50 · 收 649.50")
        #expect(shown.averages.map(\.line) == [.fast, .mid, .slow])
        let closes = list.map(\.close)
        for (index, line) in BinanceEMALine.allCases.enumerated() {
            let value = try #require(BinanceEMA.series(closes, period: line.period)[99])
            #expect(shown.averages[index].text == BinanceFormat.price(value, decimals: 2), "\(line.name)")
        }
    }

    @Test("点中了一根就读那一根")
    func selected() throws {
        let list = candles(0, 99)
        let shown = try #require(readout(list, selected: list[10].openTime))
        #expect(shown.bar == "11-24 08:30 · 开 604.75 · 高 606.00 · 低 604.00 · 收 605.00")
        let value = try #require(BinanceEMA.series(list.map(\.close), period: 5)[10])
        #expect(shown.averages[0].text == BinanceFormat.price(value, decimals: 2))
    }

    @Test("点中的那一根不在了：回到最新的一根")
    func selectedIsGone() throws {
        let list = candles(0, 99)
        let shown = try #require(readout(list, selected: 1))
        #expect(shown == readout(list))
    }

    @Test("K 线不够一个周期的那几条均线写破折号")
    func notEnoughBars() throws {
        let shown = try #require(readout(candles(0, 9)))
        #expect(shown.averages[0].text != "—")
        #expect(shown.averages[1].text == "—")
        #expect(shown.averages[2].text == "—")
    }

    @Test("均线的个数与周期对不上时不崩：缺的写破折号")
    func shortAverages() throws {
        let list = candles(0, 9)
        let shown = try #require(
            BinanceKlineReadout(
                candles: list, averages: [[], [], []], selectedOpenTime: nil, interval: .minutes15))
        #expect(shown.averages.map(\.text) == ["—", "—", "—"])
    }

    @Test("日线的读数写日期")
    func dayInterval() throws {
        let shown = try #require(readout(candles(0, 0), interval: .day1))
        #expect(shown.bar.hasPrefix("2026-11-24 · 开 "))
    }
}
