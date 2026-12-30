import Foundation

/// BinanceSpark 是交易对卡片上的小折线图口径，对应 Web 的 `sparkline.ts`。
/// 美股与 A 股在连续的盘中时段按当前时段画：只取时段内的 5 分钟收盘价，虚线基准是时段开盘价；
/// 标的休市或 A 股的盘前、午休、收盘竞价、已收盘时，和其他合约与旧云服务一样按近 12 小时画，最多 144 个点。
enum BinanceSpark {
    /// pointCount 是滚动小图上最多画多少个点：12 小时按 5 分钟取，正好 144 个。
    static let pointCount = 144
    /// interval 是取点的 K 线周期，与 Web 的 `SPARK_INTERVAL` 一致。
    static let interval: BinanceKlineInterval = .minutes5

    /// TimedPoint 是带开盘时刻的价格点，给按交易时段画的小图用。
    struct TimedPoint: Equatable, Sendable {
        let time: Int64
        let value: Double
    }

    /// SessionBase 是一个标的交易时段的基础序列：当前时段内的收盘价与时段开盘价。
    struct SessionBase: Equatable, Sendable {
        let key: String
        let points: [TimedPoint]
        let baseline: Double?
    }

    /// SessionSeries 是叠上最新价之后的时段序列；change 用来决定折线颜色。
    struct SessionSeries: Equatable, Sendable {
        let points: [TimedPoint]
        let baseline: Double?
        let change: Double
    }

    /// usesSessionChart 是否按当前交易时段画分时图；A 股只有两个盘中时段画分时，其余细分时段按近 12 小时画。
    static func usesSessionChart(_ session: BinanceMarketSession?) -> Bool {
        guard let session else { return false }
        switch session.type {
        case "PRE_MARKET", "REGULAR", "AFTER_MARKET", "OVERNIGHT": return true
        default: return false
        }
    }

    /// sessionKey 是时段身份：类型或起止时间任何一项变了都算换盘。
    static func sessionKey(_ session: BinanceMarketSession?) -> String {
        guard let session else { return "" }
        return "\(session.type):\(session.startTime):\(session.endTime)"
    }

    /// sessionBase 只留下时段内的 K 线，并取第一根的开盘价作为虚线基准。
    static func sessionBase(candles: [BinanceCandle], session: BinanceMarketSession) -> SessionBase {
        var baseline: Double?
        var points: [TimedPoint] = []
        for candle in candles where candle.openTime >= session.startTime && candle.openTime < session.endTime {
            if baseline == nil, candle.open.isFinite {
                baseline = candle.open
            }
            if candle.close.isFinite {
                points.append(TimedPoint(time: candle.openTime, value: candle.close))
            }
        }
        return SessionBase(key: sessionKey(session), points: points, baseline: baseline)
    }

    /// sessionSeries 把最新价叠到当前时刻的位置：新盘开始时在左边，随交易时间向右推进；
    /// 时段结束后 now 已超过 endTime，点停在右边缘。
    static func sessionSeries(
        base: SessionBase, last: Double?, now: Int64, session: BinanceMarketSession
    ) -> SessionSeries {
        var points = base.points
        let span = session.endTime - session.startTime
        if let last, last.isFinite, span > 0 {
            let clamped = min(max(now, session.startTime), session.endTime)
            let time = max(clamped, points.last?.time ?? clamped)
            let live = TimedPoint(time: time, value: last)
            if points.last?.time == live.time {
                points[points.count - 1] = live
            } else {
                points.append(live)
            }
        }
        let baseline = base.baseline ?? points.first?.value
        let change: Double
        if let baseline, let latest = points.last?.value {
            change = latest - baseline
        } else {
            change = 0
        }
        return SessionSeries(points: points, baseline: baseline, change: change)
    }

    /// closes 从一系列 5 分钟 K 线里只取最近 144 根的收盘价。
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
        let xs = points.indices.map { Double($0) / Double(points.count - 1) }
        return make(xs: xs, values: points, baseline: baseline)
    }

    /// make 按交易时段映射：x 是点的时间在时段起止之间的进度，新盘刚开始时折线只占左边一小段。
    static func make(
        sessionPoints points: [BinanceSpark.TimedPoint], baseline: Double?, session: BinanceMarketSession
    ) -> BinanceSparkGeometry? {
        let span = session.endTime - session.startTime
        guard span > 0, points.count >= 2, points.allSatisfy({ $0.value.isFinite }) else { return nil }
        let xs = points.map { point in
            min(1, max(0, Double(point.time - session.startTime) / Double(span)))
        }
        return make(xs: xs, values: points.map(\.value), baseline: baseline)
    }

    private static func make(xs: [Double], values points: [Double], baseline: Double?) -> BinanceSparkGeometry? {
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
                x: xs[index],
                y: 1 - (value - floor) / range)
        }
        var baselineY: Double?
        if baselineOK, let baseline {
            baselineY = 1 - (baseline - floor) / range
        }
        return BinanceSparkGeometry(points: mapped, baselineY: baselineY)
    }
}
