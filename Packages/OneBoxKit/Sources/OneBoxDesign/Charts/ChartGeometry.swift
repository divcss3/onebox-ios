import Foundation

/// ChartPoint 是折线上的一个点：x 是横轴的格子序号，y 是读数。
public struct ChartPoint: Equatable, Sendable {
    public let x: Int
    public let y: Double

    public init(x: Int, y: Double) {
        self.x = x
        self.y = y
    }
}

/// ChartRun 是一条曲线上连续有读数的一段。缺读数的格子把曲线断成几段，每段单独画：不拿直线连过去冒充有数据。
public struct ChartRun: Identifiable, Equatable, Sendable {
    public let id: String
    public let color: ChartColor
    public let points: [ChartPoint]
}

/// ChartBandPoint 是色带在一格上的上下边。
public struct ChartBandPoint: Equatable, Sendable {
    public let x: Int
    public let lower: Double
    public let upper: Double

    public init(x: Int, lower: Double, upper: Double) {
        self.x = x
        self.lower = lower
        self.upper = upper
    }
}

/// ChartBand 是曲线下方填的一层淡色，同样随缺读数的格子断开。
public struct ChartBand: Identifiable, Equatable, Sendable {
    public let id: String
    public let color: ChartColor
    public let points: [ChartBandPoint]
}

/// AxisLayout 是横轴的格子怎么铺：折线的格子铺满整个绘图区（第一格贴着左边、最后一格贴着右边）；
/// 柱图每根柱子占一个等分，字写在它的正中。
public enum AxisLayout: Sendable, Equatable {
    case spread, centered
}

/// ChartGeometry 把曲线数据整理成要画的线段与色带，逐条对应 Web `chart.ts` 里 Chart.js 的配置。
/// 纯函数：不碰画布，不用界面就能测。
public enum ChartGeometry {
    /// fillAlpha 是填色的不透明度，与 Web 一致。
    public static let fillAlpha = 0.12

    /// Level 是一条曲线在每个格子上画在多高：`top` 是线的高度，`base` 是它下面一层的高度（各画各的时是 0）。
    private struct Level {
        let top: [Double?]
        let base: [Double]
    }

    /// lines 是每条曲线要画的线段。叠加时每条线画在它与下面各条之和的高度上（内存：缓存叠在已用上面）。
    public static func lines(for series: [ChartSeries], stacked: Bool) -> [ChartRun] {
        zip(series, levels(of: series, stacked: stacked)).flatMap { item, level in
            runs(of: level.top).enumerated().map { index, points in
                ChartRun(id: "\(item.id)#\(index)", color: item.color, points: points)
            }
        }
    }

    /// bands 是要填色的曲线下方的色带：各画各的时从 0 填到曲线，叠加时填在这条线与下一层之间，不然上层会盖住下层。
    public static func bands(for series: [ChartSeries], stacked: Bool) -> [ChartBand] {
        var result: [ChartBand] = []
        for (item, level) in zip(series, levels(of: series, stacked: stacked)) where item.fill {
            var current: [ChartBandPoint] = []
            var index = 0
            func close() {
                if current.count > 1 {
                    result.append(ChartBand(id: "\(item.id)#\(index)", color: item.color, points: current))
                    index += 1
                }
                current = []
            }
            for (x, top) in level.top.enumerated() {
                guard let top else {
                    close()
                    continue
                }
                current.append(ChartBandPoint(x: x, lower: level.base[x], upper: top))
            }
            close()
        }
        return result
    }

    /// tickIndices 在 `count` 个格子里挑出横轴上要写字的位置：首尾加中间，均匀分布，最多 `limit` 个。
    /// 手机窄，四个时刻已经几乎首尾相接；字号放大后调用方传更小的上限。
    public static func tickIndices(count: Int, limit: Int) -> [Int] {
        guard count > 0, limit > 0 else { return [] }
        guard count > 1, limit > 1 else { return [0] }
        let shown = min(count, limit)
        var result: [Int] = []
        for slot in 0..<shown {
            let index = Int((Double(slot) * Double(count - 1) / Double(shown - 1)).rounded())
            if result.last != index { result.append(index) }
        }
        return result
    }

    /// fraction 是第 `index` 格在绘图区宽度里的位置（0 到 1）：折线铺满整个绘图区，柱图的柱子在各自那一等分的正中。
    public static func fraction(of index: Int, count: Int, layout: AxisLayout) -> Double {
        switch layout {
        case .spread: count > 1 ? Double(index) / Double(count - 1) : 0
        case .centered: count > 0 ? (Double(index) + 0.5) / Double(count) : 0
        }
    }

    /// index 把绘图区里的横坐标换成格子序号，与 `fraction` 互为反函数：折线（`.spread`）取最近的一格，
    /// 柱图（`.centered`）取落在哪一等分里；超出两端的取到首尾，量不出宽度时是 nil。
    public static func index(atX x: Double, plotWidth: Double, count: Int, layout: AxisLayout = .spread) -> Int? {
        guard count > 0, plotWidth > 0, x.isFinite else { return nil }
        guard count > 1 else { return 0 }
        let ratio = min(max(x / plotWidth, 0), 1)
        switch layout {
        case .spread: return Int((ratio * Double(count - 1)).rounded())
        case .centered: return min(Int((ratio * Double(count)).rounded(.down)), count - 1)
        }
    }

    // MARK: 内部

    /// levels 算出每条曲线每一格画在多高。叠加时是它与下面各条读数之和，缺读数的按 0 算（不占高度）；
    /// 这条线自己没有读数的格子仍是 nil，让它在那里断开。
    private static func levels(of series: [ChartSeries], stacked: Bool) -> [Level] {
        guard stacked else {
            return series.map { Level(top: $0.values, base: Array(repeating: 0, count: $0.values.count)) }
        }
        let slots = series.map(\.values.count).max() ?? 0
        var running = Array(repeating: 0.0, count: slots)
        return series.map { item in
            let base = running
            var top: [Double?] = []
            for slot in 0..<slots {
                let value = slot < item.values.count ? item.values[slot] : nil
                running[slot] += value ?? 0
                top.append(value == nil ? nil : running[slot])
            }
            return Level(top: top, base: base)
        }
    }

    /// runs 把一条线按「这一格有没有读数」切成连续的段。
    /// 只有一个点的段画不出线，丢掉，与 Chart.js 不画孤立点（`pointRadius: 0`）一致。
    private static func runs(of heights: [Double?]) -> [[ChartPoint]] {
        var result: [[ChartPoint]] = []
        var current: [ChartPoint] = []
        for (x, height) in heights.enumerated() {
            if let height {
                current.append(ChartPoint(x: x, y: height))
            } else {
                if current.count > 1 { result.append(current) }
                current = []
            }
        }
        if current.count > 1 { result.append(current) }
        return result
    }
}
