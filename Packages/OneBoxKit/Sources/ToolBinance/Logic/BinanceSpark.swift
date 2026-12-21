import Foundation

/// BinanceSpark 是交易对卡片上 24 小时小折线图的取点与基准价口径，对应 Web 的 `sparkline.ts`。
/// 小图只画收盘价连成的折线，不画蜡烛：一条折线加下方渐变，再加一条 24 小时前价格的虚线基准。
enum BinanceSpark {
    /// pointCount 是图上最多画多少个点：24 小时按 5 分钟取，正好 288 个。
    static let pointCount = 288
    /// interval 是取点的 K 线周期，与 Web 的 `SPARK_INTERVAL` 一致。
    static let interval: BinanceKlineInterval = .minutes5

    /// closes 从一系列 5 分钟 K 线里只取最近 288 根的收盘价。
    static func closes(_ candles: [BinanceCandle]) -> [Double] {
        candles.suffix(pointCount).map(\.close)
    }

    /// points 把每 2 秒读到的最新成交价叠在最后一个点上；没有有效最新价时原样返回。
    static func points(closes: [Double], last: Double?) -> [Double] {
        let kept = Array(closes.suffix(pointCount))
        guard !kept.isEmpty, let last, last.isFinite else { return kept }
        var next = kept
        next[next.count - 1] = last
        return next
    }

    /// baseline 由最新价与 24 小时涨跌幅反推 24 小时前的价格；算不出时没有虚线。
    static func baseline(last: Double?, changePct: Double?) -> Double? {
        guard let last, last.isFinite, let changePct, changePct.isFinite else { return nil }
        let factor = 1 + changePct / 100
        guard factor > 0 else { return nil }
        let baseline = last / factor
        return baseline.isFinite ? baseline : nil
    }
}

/// BinanceSparkPoint 是归一化到 0...1 的小图坐标：x 从左到右，y 从上到下。
struct BinanceSparkPoint: Equatable, Sendable {
    let x: Double
    let y: Double
}

/// BinanceSparkGeometry 是归一化后的折线与基准线位置；点数不足两个时 make 返回 nil。
struct BinanceSparkGeometry: Equatable, Sendable {
    let points: [BinanceSparkPoint]
    let baselineY: Double?

    /// make 把价格点映射到 0...1 的坐标里；基准价也参与纵轴范围，虚线不会落在图外。
    static func make(points: [Double], baseline: Double?) -> BinanceSparkGeometry? {
        guard points.count >= 2, points.allSatisfy({ $0.isFinite }) else { return nil }
        let baselineOK = baseline.map({ $0.isFinite }) ?? false
        var values = points
        if baselineOK, let baseline { values.append(baseline) }
        let low = values.min() ?? 0
        let high = values.max() ?? 0
        let span = high - low
        let pad = span == 0 ? max(abs(high) * 0.001, 1e-6) : span * 0.06
        let floor = low - pad
        let ceiling = high + pad
        let range = ceiling - floor
        let mapped = points.enumerated().map { index, value in
            BinanceSparkPoint(
                x: Double(index) / Double(points.count - 1),
                y: 1 - (value - floor) / range)
        }
        var baselineY: Double?
        if baselineOK, let baseline {
            baselineY = 1 - (baseline - floor) / range
        }
        return BinanceSparkGeometry(points: mapped, baselineY: baselineY)
    }
}
