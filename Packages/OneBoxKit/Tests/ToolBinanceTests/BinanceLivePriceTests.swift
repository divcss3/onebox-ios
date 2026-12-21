import Foundation
import Testing

@testable import ToolBinance

/// 弹层顶部的价格叠到最后一根 K 线上的规则对齐 Web 的 `klines.ts` 里的 `withLivePrice`（与它的 `klines.test.ts` 同一批用例）：
/// 云服务读到这个价格的时刻要落在最后一根的时间窗里，否则不叠；叠的时候只动收盘、最高、最低。
struct BinanceLivePriceTests {
    private let interval = BinanceKlineInterval.minutes3
    private let list = candles(0, 4)

    /// quote 是在最后一根开盘之后 `offset` 毫秒读到的价格。
    private func quote(_ last: Double, at offset: Int64 = 10_000) -> BinanceLiveQuote {
        BinanceLiveQuote(last: last, observedAt: candle(4).openTime + offset)
    }

    @Test("在最后一根的时间窗里：收盘改成顶部的价格，开盘与成交量不动，前面的 K 线原样")
    func overlaysTheLatestCandle() throws {
        let result = BinanceLivePrice.overlay(list, interval: interval, quote: quote(602.5))
        let latest = try #require(result.last)
        #expect(latest.close == 602.5)
        #expect(latest.open == candle(4).open)
        #expect(latest.volume == candle(4).volume)
        #expect(latest.openTime == candle(4).openTime)
        #expect(Array(result.dropLast()) == candles(0, 3))
    }

    @Test("价格冲出这一根的最高或最低：把它撑开；没冲出去就不动")
    func widensTheRange() throws {
        // 样例里最后一根的最高 603、最低 601。
        let above = try #require(BinanceLivePrice.overlay(list, interval: interval, quote: quote(605)).last)
        #expect(above.high == 605)
        #expect(above.low == 601)
        let below = try #require(BinanceLivePrice.overlay(list, interval: interval, quote: quote(599)).last)
        #expect(below.low == 599)
        #expect(below.high == 603)
        let inside = try #require(BinanceLivePrice.overlay(list, interval: interval, quote: quote(602.5)).last)
        #expect(inside.high == 603)
        #expect(inside.low == 601)
    }

    @Test("价格和收盘价一样：原样返回，调用方才好判断有没有变")
    func unchangedPriceChangesNothing() {
        #expect(BinanceLivePrice.overlay(list, interval: interval, quote: quote(602)) == list)
    }

    @Test("读到价格的时刻在这一根开盘之前：不叠，那是更早的价格")
    func notBeforeTheCandleOpened() {
        #expect(BinanceLivePrice.overlay(list, interval: interval, quote: quote(610, at: -1)) == list)
    }

    @Test("时间窗是 [开盘, 下一根开盘)：开盘那一刻算，下一根开盘那一刻不算")
    func theWindowIsHalfOpen() throws {
        let step = BinanceLivePrice.span(of: interval)
        let atOpen = try #require(BinanceLivePrice.overlay(list, interval: interval, quote: quote(610, at: 0)).last)
        #expect(atOpen.close == 610)
        let lastMoment = try #require(
            BinanceLivePrice.overlay(list, interval: interval, quote: quote(610, at: step - 1)).last)
        #expect(lastMoment.close == 610)
        #expect(BinanceLivePrice.overlay(list, interval: interval, quote: quote(610, at: step)) == list)
    }

    @Test("没有行情、没有 K 线、价格不是有限数字：什么也不叠")
    func nothingToOverlay() {
        #expect(BinanceLivePrice.overlay(list, interval: interval, quote: nil) == list)
        #expect(BinanceLivePrice.overlay([], interval: interval, quote: quote(610)).isEmpty)
        #expect(BinanceLivePrice.overlay(list, interval: interval, quote: quote(.nan)) == list)
        #expect(BinanceLivePrice.overlay(list, interval: interval, quote: quote(.infinity)) == list)
    }

    @Test("一根 K 线占多久：与周期一致（币安的 K 线按周期对齐）")
    func spans() {
        #expect(BinanceLivePrice.span(of: .minutes3) == 180_000)
        #expect(BinanceLivePrice.span(of: .minutes5) == 300_000)
        #expect(BinanceLivePrice.span(of: .minutes15) == 900_000)
        #expect(BinanceLivePrice.span(of: .hours4) == 14_400_000)
        #expect(BinanceLivePrice.span(of: .day1) == 86_400_000)
    }

    @Test("换了周期，时间窗跟着变：同一个时刻在 3 分钟线里已经属于下一根，在 15 分钟线里仍是这一根")
    func theWindowFollowsTheInterval() throws {
        let offset: Int64 = 200_000
        #expect(BinanceLivePrice.overlay(list, interval: .minutes3, quote: quote(610, at: offset)) == list)
        let latest = try #require(
            BinanceLivePrice.overlay(list, interval: .minutes15, quote: quote(610, at: offset)).last)
        #expect(latest.close == 610)
    }
}
