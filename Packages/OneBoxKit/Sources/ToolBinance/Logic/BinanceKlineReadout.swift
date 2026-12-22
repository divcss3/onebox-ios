import Foundation

/// BinanceKlineReadout 是图的读数：点中（没点中是最新）那一根的时间与开高低收，不画在图上，
/// 只放进图的无障碍值里给读屏软件读。点中的那一根不在了，也回到最新的。
struct BinanceKlineReadout: Equatable {
    let bar: String

    /// init 没有 K 线时是 nil。
    init?(candles: [BinanceCandle], selectedOpenTime: Int64?, interval: BinanceKlineInterval) {
        guard !candles.isEmpty else { return nil }
        let index =
            selectedOpenTime.flatMap { time in candles.firstIndex { $0.openTime == time } } ?? candles.count - 1
        bar = BinanceKlineFormat.bar(candles[index], interval: interval)
    }
}
