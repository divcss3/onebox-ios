import Foundation
import OneBoxCore

/// SignedPoint 是累计收益曲线上的一个点：x 是横轴的位置（整数是第几天，小数是两天之间穿过零线的那一刻），y 是累计收益。
struct SignedPoint: Equatable {
    let x: Double
    let y: Double
}

/// SignedRun 是曲线上同一侧的一段：零线以上（涨，红）或以下（跌，绿）。曲线穿过零线时在那一点把它切开，
/// 两段在零线上共用一个端点，所以颜色恰好在零线处换，不用渐变。
struct SignedRun: Identifiable, Equatable {
    let id: Int
    let isRise: Bool
    let points: [SignedPoint]
}

/// FundChartMath 是累计收益曲线的纯计算，逐条对应 Web 的 `chart.ts`：整齐的纵轴刻度、刻度文字、曲线按正负分段、高低点。
enum FundChartMath {
    /// maxTicks 是纵轴最多标几条刻度：标签画在曲线旁边，再多就和曲线、高低点标记挤在一起。
    static let maxTicks = 4

    /// epsilon 是浮点误差的容限：刚好落在区间端点上的整数倍不能因为 0.3 / 0.1 = 2.9999999999999996 而丢掉。
    private static let epsilon = 1e-9

    /// niceTicks 在 `min` 到 `max` 里取「整」的刻度：步长是 1、2、5 乘以十的整数次幂，取能让刻度不超过四条的最小步长。
    /// 刻度全在区间里面（零在区间里时必有零），不像按数据端点均分那样标出一串 1234.56。
    static func niceTicks(min: Double, max: Double) -> [Double] {
        guard min.isFinite, max.isFinite, max > min, (max - min).isFinite else { return [] }
        let start = Int(floor(log10(max - min))) - 2
        for exponent in start...(start + 3) {
            for base in [1, 2, 5] {
                // 用字符串造步长：5 * 10 ** -2 不一定等于 0.05。
                guard let step = Double("\(base)e\(exponent)") else { continue }
                let firstNumber = ceil(min / step - epsilon)
                let lastNumber = floor(max / step + epsilon)
                // 数大得转不成整数（服务器给了离谱的值）就不标刻度，别让转换把程序带崩。
                guard firstNumber.magnitude < 1e15, lastNumber.magnitude < 1e15 else { return [] }
                let first = Int(firstNumber)
                let last = Int(lastNumber)
                if last - first + 1 > maxTicks { continue }
                // 整数倍乘出来带浮点尾巴（3 * 0.05 = 0.15000000000000002），按步长的小数位取整；负零写成零。
                let decimals = Swift.max(0, -exponent)
                return (first...last).map { index in
                    let value = Double(Format.toFixed(Double(index) * step, decimals)) ?? 0
                    return value == 0 ? 0 : value
                }
            }
        }
        return []
    }

    /// domain 是纵轴的范围：数据的最低与最高，上下各多留数据跨度的 8%，给刻度标签留地方。
    /// 所有数都相等时先往两边各展开 1，免得范围的宽度是零。
    static func domain(of values: [Double]) -> ClosedRange<Double> {
        paddedDomain(of: values, extraFraction: 0.08)
    }

    /// paddedDomain 在数据范围上下各按比例扩一圈；`extraFraction` 是相对跨度的比例（如 0.08 即 8%）。
    static func paddedDomain(of values: [Double], extraFraction: Double) -> ClosedRange<Double> {
        guard var low = values.min(), var high = values.max() else { return -1...1 }
        if low == high {
            low -= 1
            high += 1
        }
        let grace = (high - low) * extraFraction
        return (low - grace)...(high + grace)
    }

    /// chartDomain 在 `domain` 之外再按绘图区高度为高低点气泡留出纵向空间，避免气泡压住横轴。
    static func chartDomain(
        of values: [Double], plotHeight: Double, bubbleHeight: Double, baseFraction: Double = 0.08
    ) -> ClosedRange<Double> {
        let core = paddedDomain(of: values, extraFraction: baseFraction)
        let span = core.upperBound - core.lowerBound
        guard span > 0, plotHeight > 0, bubbleHeight > 0 else { return core }
        let pad = span * bubbleHeight / plotHeight
        return (core.lowerBound - pad)...(core.upperBound + pad)
    }

    /// extremaIndices 是最高点与最低点的位置（并列时取第一个）；两个是同一个点时只返回一个。
    static func extremaIndices(of values: [Double]) -> [Int] {
        guard values.count > 1 else { return [] }
        var lowest = 0
        var highest = 0
        for index in 1..<values.count {
            if values[index] < values[lowest] { lowest = index }
            if values[index] > values[highest] { highest = index }
        }
        return lowest == highest ? [highest] : [highest, lowest]
    }

    /// runs 把累计收益曲线按「在零线哪一侧」切成几段。零算涨（与 Web 的 `value >= 0` 一致）。
    static func runs(of values: [Double]) -> [SignedRun] {
        var result: [SignedRun] = []
        var current: [SignedPoint] = []
        var currentRise = true
        var previous: Double?
        /// flush 收尾一段；只有一个点画不成线，丢掉（与 Web 不画孤立点一致）。
        func flush() {
            if current.count > 1 {
                result.append(SignedRun(id: result.count, isRise: currentRise, points: current))
            }
            current = []
        }
        for (index, value) in values.enumerated() {
            defer { previous = value }
            let point = SignedPoint(x: Double(index), y: value)
            let rise = value >= 0
            guard let previous else {
                currentRise = rise
                current = [point]
                continue
            }
            if rise != currentRise {
                // 穿过零线：交点在两个整数位置之间，线性内插；前一段与后一段都拿它当端点。
                let crossing = SignedPoint(x: Double(index - 1) + (0 - previous) / (value - previous), y: 0)
                if current.last != crossing { current.append(crossing) }
                flush()
                currentRise = rise
                current = [crossing]
            }
            if current.last != point { current.append(point) }
        }
        flush()
        return result
    }

    /// TickLabelSide 是纵轴刻度的数字相对它那条虚线的位置。
    enum TickLabelSide: Equatable {
        case above, below, hidden
    }

    /// tickLabelSide 决定刻度数字写在虚线上方还是下方：默认上方；被高低点的圆点压住就挪到下方，
    /// 上下都压住（圆点正骑在虚线上）就不写，虚线还在，圆点旁边的标签自己写着数值。
    /// 数字与圆点都靠着绘图区的左缘，不让开的话圆点会盖住数字的头一位。
    /// 量都是图里的点：`gridY` 向下增大；数字从 `leftX` 起向右占 `labelWidth`，底边抬离虚线 `lift`；
    /// `dots` 是圆点的中心，按半径为 `dotRadius` 的外接正方形算。
    static func tickLabelSide(
        gridY: Double, leftX: Double, labelWidth: Double, labelHeight: Double, lift: Double,
        dots: [(x: Double, y: Double)], dotRadius: Double
    ) -> TickLabelSide {
        func isClear(top: Double) -> Bool {
            dots.allSatisfy { dot in
                let overlapsX = dot.x + dotRadius > leftX && dot.x - dotRadius < leftX + labelWidth
                let overlapsY = dot.y + dotRadius > top && dot.y - dotRadius < top + labelHeight
                return !(overlapsX && overlapsY)
            }
        }
        if isClear(top: gridY - lift - labelHeight) { return .above }
        if isClear(top: gridY + lift) { return .below }
        return .hidden
    }
}
