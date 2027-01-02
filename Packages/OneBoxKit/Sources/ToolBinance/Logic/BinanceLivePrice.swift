import Foundation

/// BinanceLiveQuote 是下单弹层顶部的最新成交价，连同云服务读到它的时刻（毫秒）。
public struct BinanceLiveQuote: Sendable, Equatable {
    public let last: Double
    public let observedAt: Int64

    public init(last: Double, observedAt: Int64) {
        self.last = last
        self.observedAt = observedAt
    }
}

/// BinanceLivePrice 把弹层顶部的最新成交价叠到还没收盘的最后一根 K 线上，口径逐条对应 Web 的 `klines.ts` 里的 `withLivePrice`。
/// K 线是隔几秒轮询来的，比状态晚，不叠的话图上的价格会一直落后顶部那个数。
enum BinanceLivePrice {
    /// span 是一根 K 线占多久（毫秒）：币安的 K 线按周期对齐地一根接一根排下去。
    static func span(of interval: BinanceKlineInterval) -> Int64 {
        switch interval {
        case .minutes3: 3 * 60_000
        case .minutes5: 5 * 60_000
        case .minutes15: 15 * 60_000
        case .hours4: 4 * 3_600_000
        case .day1: 24 * 3_600_000
        }
    }

    /// overlay 把 `quote` 当作最后一根的收盘价叠上去，并按需撑高最高、最低；返回新数组，传进来的不动。
    /// 云服务读到这个价格的时刻不在最后一根的时间窗里就不叠：价格比这根还早，或者已经属于下一根（那一根还没读到），
    /// 都不能把它画进别的 K 线里。
    static func overlay(
        _ candles: [BinanceCandle], interval: BinanceKlineInterval, quote: BinanceLiveQuote?
    ) -> [BinanceCandle] {
        guard let latest = candles.last, let quote, quote.last.isFinite else { return candles }
        guard quote.observedAt >= latest.openTime, quote.observedAt < latest.openTime + span(of: interval),
            latest.close != quote.last
        else { return candles }
        var next = candles
        next[next.count - 1] = BinanceCandle(
            openTime: latest.openTime, open: latest.open, high: max(latest.high, quote.last),
            low: min(latest.low, quote.last), close: quote.last, volume: latest.volume,
            quoteVolume: latest.quoteVolume)
        return next
    }
}
