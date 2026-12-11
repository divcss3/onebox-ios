import Foundation

/// BinanceKlineReadout 是图上方的两行读数：一行是某一根 K 线的时间与开高低收，一行是三条均线在那一根上的值。
/// 读数是文字而不是画在图里：画布里的字读屏软件读不到。点中了一根就读它，没点中读最新的一根；点中的那一根不在了，也回到最新的。
struct BinanceKlineReadout: Equatable {
    /// Average 是一条均线在这一根上的读数。
    struct Average: Equatable {
        let line: BinanceEMALine
        let text: String
    }

    let bar: String
    let averages: [Average]

    /// blankAverages 是还没有 K 线时三条均线的读数：都写破折号，和 Web 一致，也和「有 K 线却不够一个周期」写的一样。
    static let blankAverages = BinanceEMALine.allCases.map {
        Average(line: $0, text: BinanceKlineFormat.average(nil))
    }

    /// init 没有 K 线时是 nil（两行读数的位置仍占着，免得图被顶得上下跳）。
    /// `averages` 与 `BinanceEMALine.allCases` 一一对应、与 `candles` 等长。
    init?(
        candles: [BinanceCandle], averages all: [[Double?]], selectedOpenTime: Int64?,
        interval: BinanceKlineInterval
    ) {
        guard !candles.isEmpty else { return nil }
        let index =
            selectedOpenTime.flatMap { time in candles.firstIndex { $0.openTime == time } } ?? candles.count - 1
        bar = BinanceKlineFormat.bar(candles[index], interval: interval)
        averages = zip(BinanceEMALine.allCases, all).map { line, values in
            Average(
                line: line, text: BinanceKlineFormat.average(values.indices.contains(index) ? values[index] : nil))
        }
    }
}
