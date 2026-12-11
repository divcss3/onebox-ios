import Foundation

/// BinanceKlineFrame 是此刻要画的那一屏：每根 K 线放在第几格、三条均线上的点、纵轴的范围与横轴每一格的字。
/// 纯数据，不碰画布，不用界面就能测；格子的含义见 `BinanceKlineWindow`。
struct BinanceKlineFrame: Equatable {
    /// Bar 是一根画出来的 K 线。实体的上下沿（`bodyLow`、`bodyHigh`）至少有 1 点高：开盘与收盘相同的平盘不能画成什么都看不见。
    struct Bar: Equatable, Identifiable {
        let slot: Int
        let candle: BinanceCandle
        let bodyLow: Double
        let bodyHigh: Double

        var id: Int { slot }
    }

    /// Dot 是一条均线上的一个点：落在第 `slot` 格那根 K 线的位置。
    struct Dot: Equatable, Identifiable {
        let slot: Int
        let value: Double

        var id: Int { slot }
    }

    /// plotPoints 是图的高度（点，字号放大时界面按比例放大）。Web 的图是 `h-93.5`，约 374 像素，手机上放不下这么高，取 280。
    /// 也用来换算「1 点是多少价格」，给平盘的实体定最小高度；差几个点无所谓。
    static let plotPoints = 280.0

    /// slots 是格数（含右边还空着的）；bars 里的 `slot` 都在 `0..<slots` 之内。
    let slots: Int
    let bars: [Bar]
    /// averages 与 `BinanceEMALine.allCases` 一一对应，每条线只有有值的那些点。
    let averages: [[Dot]]
    /// yDomain 是纵轴的范围：这一屏里所有 K 线的最低到最高（含均线），上下各留一点空，免得贴着边。
    let yDomain: ClosedRange<Double>
    /// labels 是横轴每一格的字，空着的格子是空串；个数等于 `slots`。
    let labels: [String]

    private init(slots: Int, bars: [Bar], averages: [[Dot]], yDomain: ClosedRange<Double>, labels: [String]) {
        self.slots = slots
        self.bars = bars
        self.averages = averages
        self.yDomain = yDomain
        self.labels = labels
    }

    /// init 把整段 K 线与对应的均线（与 K 线等长）截出往回翻了 `offset` 根之后的这一屏。
    init(candles: [BinanceCandle], averages all: [[Double?]], offset: Int, interval: BinanceKlineInterval) {
        let window = BinanceKlineWindow(total: candles.count, offset: offset)
        let range = window.range
        let shown = Array(candles[range])
        let dots = all.map { values -> [Dot] in
            range.compactMap { index -> Dot? in
                guard values.indices.contains(index), let value = values[index] else { return nil }
                return Dot(slot: index - range.lowerBound, value: value)
            }
        }
        let domain = Self.domain(of: shown, dots: dots)
        let minBody = (domain.upperBound - domain.lowerBound) / Self.plotPoints
        let bars = shown.enumerated().map { slot, candle -> Bar in
            var low = min(candle.open, candle.close)
            var high = max(candle.open, candle.close)
            if high - low < minBody {
                let middle = (high + low) / 2
                low = middle - minBody / 2
                high = middle + minBody / 2
            }
            return Bar(slot: slot, candle: candle, bodyLow: low, bodyHigh: high)
        }
        var labels = shown.map { BinanceKlineFormat.axisLabel($0.openTime, interval: interval) }
        labels += Array(repeating: "", count: max(window.slots - labels.count, 0))
        self.init(slots: window.slots, bars: bars, averages: dots, yDomain: domain, labels: labels)
    }

    /// span 是这一屏画的第一根与最后一根的开盘时间，一根都没有是 nil：读屏软件看不见图，靠它知道翻到了哪一段。
    var span: ClosedRange<Int64>? {
        guard let first = bars.first?.candle.openTime, let last = bars.last?.candle.openTime else { return nil }
        return first...last
    }

    /// slot 是开盘时间为 `openTime` 的那根 K 线所在的格；不在这一屏里是 nil。
    func slot(ofOpenTime openTime: Int64) -> Int? {
        bars.first { $0.candle.openTime == openTime }?.slot
    }

    /// domain 算纵轴范围；一根都没有时是 0 到 1。价格一动不动（最高等于最低）时按价格的千分之二留空，免得范围缩成一个点。
    private static func domain(of shown: [BinanceCandle], dots: [[Dot]]) -> ClosedRange<Double> {
        let values = shown.flatMap { [$0.low, $0.high] } + dots.flatMap { $0.map(\.value) }
        guard let low = values.min(), let high = values.max() else { return 0...1 }
        let span = high - low
        let margin = span > 0 ? span * 0.08 : max(abs(high) * 0.002, 0.01)
        return (low - margin)...(high + margin)
    }
}
