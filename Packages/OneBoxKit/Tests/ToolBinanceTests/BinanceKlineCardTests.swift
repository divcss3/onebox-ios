import Testing

@testable import ToolBinance

/// 十字线详情卡片与右侧现价标签的口径：与 Web 的 `klineOverlay.ts` 一致，纯数据测试。
@Suite
struct BinanceKlineCardTests {
    private let sample = BinanceCandle(
        openTime: 1_798_329_600_000, open: 290.87, high: 291.1, low: 290.56, close: 290.8,
        volume: 8_370.82, quoteVolume: 2_434_300)

    @Test("字段与公式和币安 App 的卡片一致")
    func matchesTheBinanceCard() throws {
        let card = try #require(BinanceKlineCard(candle: sample, interval: .minutes15))

        #expect(card.time == "12-27 08:00")
        #expect(card.open == "290.87")
        #expect(card.high == "291.10")
        #expect(card.low == "290.56")
        #expect(card.close == "290.80")
        #expect(card.change == "-0.07")
        #expect(card.changePercent == "-0.02%")
        #expect(card.amplitude == "0.19%")
        #expect(card.volume == "8,370.82")
        #expect(card.quoteVolume == "243.43万")
        #expect(card.tone == .fall)
    }

    @Test("涨为红、平为中性，涨跌带加号")
    func tonesAndSigns() throws {
        let rising = try #require(
            BinanceKlineCard(
                candle: BinanceCandle(
                    openTime: sample.openTime, open: 100, high: 110, low: 90, close: 101, volume: 1, quoteVolume: 1),
                interval: .day1))
        #expect(rising.change == "+1.00")
        #expect(rising.changePercent == "+1.00%")
        #expect(rising.tone == .rise)
        #expect(rising.time == "2026-12-27")

        let flat = try #require(
            BinanceKlineCard(
                candle: BinanceCandle(
                    openTime: sample.openTime, open: 100, high: 100, low: 100, close: 100, volume: 1, quoteVolume: 1),
                interval: .minutes3))
        #expect(flat.change == "0.00")
        #expect(flat.changePercent == "0.00%")
        #expect(flat.amplitude == "0.00%")
        #expect(flat.tone == .neutral)
    }

    @Test("价格按交易对小数位、量按数量小数位")
    func precision() throws {
        let candle = BinanceCandle(
            openTime: sample.openTime, open: 0.12345, high: 0.13, low: 0.12, close: 0.12456, volume: 1.23456,
            quoteVolume: 1)
        let card = try #require(
            BinanceKlineCard(candle: candle, interval: .minutes15, priceDecimals: 4, qtyDecimals: 4))
        #expect(card.open == "0.1235")
        #expect(card.close == "0.1246")
        #expect(card.change == "+0.0011")
        #expect(card.volume == "1.2346")
    }

    @Test("开盘价不合法时不出卡片")
    func invalidOpen() {
        let zero = BinanceCandle(
            openTime: sample.openTime, open: 0, high: 1, low: 0, close: 1, volume: 1, quoteVolume: 1)
        #expect(BinanceKlineCard(candle: zero, interval: .minutes15) == nil)
    }

    @Test("成交额单位：一万以下千分位、一万起万、一亿起亿")
    func quoteVolumeUnits() {
        #expect(BinanceKlineCard.quoteVolumeText(2_434_300) == "243.43万")
        #expect(BinanceKlineCard.quoteVolumeText(123_456_789) == "1.23亿")
        #expect(BinanceKlineCard.quoteVolumeText(9_999.5) == "9,999.50")
        #expect(BinanceKlineCard.quoteVolumeText(-20_000) == "-2.00万")
        #expect(BinanceKlineCard.quoteVolumeText(.nan) == "—")
    }

    @Test("符号与小数：0 不加符号")
    func signedPrice() {
        #expect(BinanceKlineCard.signedPrice(1, decimals: 2) == "+1.00")
        #expect(BinanceKlineCard.signedPrice(-1, decimals: 2) == "-1.00")
        #expect(BinanceKlineCard.signedPrice(0.001, decimals: 2) == "0.00")
        #expect(BinanceKlineCard.signedPrice(.infinity, decimals: 2) == "—")
    }

    @Test("卡片放竖线对面：竖线在右半边贴左，否则贴右")
    func cardSide() {
        #expect(BinanceKlineCardSide.forCrosshair(x: 151, plotWidth: 300) == .left)
        #expect(BinanceKlineCardSide.forCrosshair(x: 150, plotWidth: 300) == .right)
        #expect(BinanceKlineCardSide.forCrosshair(x: 149, plotWidth: 300) == .right)
        #expect(BinanceKlineCardSide.forCrosshair(x: .nan, plotWidth: 300) == .right)
        #expect(BinanceKlineCardSide.forCrosshair(x: 10, plotWidth: 0) == .right)
    }

    @Test("倒计时：按当前蜡烛开盘时刻加周期长度，过期收到 00:00:00")
    func countdown() {
        #expect(
            BinanceKlineFormat.countdown(
                openTime: sample.openTime, interval: .minutes15, nowMs: sample.openTime + 13 * 60_000) == "00:02:00")
        #expect(
            BinanceKlineFormat.countdown(
                openTime: sample.openTime, interval: .minutes15, nowMs: sample.openTime + 15 * 60_000) == "00:00:00")
        #expect(
            BinanceKlineFormat.countdown(openTime: sample.openTime, interval: .day1, nowMs: sample.openTime)
                == "24:00:00")
        #expect(
            BinanceKlineFormat.countdown(
                openTime: sample.openTime, interval: .minutes3, nowMs: sample.openTime + 60_000) == "00:02:00")
    }
}
