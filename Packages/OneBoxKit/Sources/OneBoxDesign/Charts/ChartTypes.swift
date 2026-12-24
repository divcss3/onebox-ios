import Foundation
import SwiftUI

/// ChartColor 是曲线可以用的颜色：都是设计 Token 的名字，不是色值（与 Web `chart.ts` 的 `TokenColor` 一致）。
public enum ChartColor: Sendable, Equatable {
    case accent, success, warning, danger, muted

    public var color: Color {
        switch self {
        case .accent: Token.accent
        case .success: Token.success
        case .warning: Token.warning
        case .danger: Token.danger
        case .muted: Token.inkMuted
        }
    }
}

/// ChartAxisSide 是一条曲线对应的纵轴：多数图只有左轴；机箱温湿度的双轴图把湿度放到右轴。
public enum ChartAxisSide: Sendable, Equatable {
    case left, right
}

/// ChartSeries 是一条曲线：数值与横轴的格子一一对应，没有读数的格子是 nil，曲线在那里断开，不拿直线冒充读数。
public struct ChartSeries: Sendable, Identifiable, Equatable {
    public let id: String
    public let label: String
    public let color: ChartColor
    public let values: [Double?]
    /// fill 为真时在曲线下方填一层淡色。
    public let fill: Bool
    /// axis 是这条曲线对应的纵轴；`LineChartView` 给了右轴时才用到 `.right`。
    public let axis: ChartAxisSide

    public init(
        id: String, label: String, color: ChartColor, values: [Double?], fill: Bool = false,
        axis: ChartAxisSide = .left
    ) {
        self.id = id
        self.label = label
        self.color = color
        self.values = values
        self.fill = fill
        self.axis = axis
    }
}

extension ChartSeries {
    /// peak 是这组曲线要装得下的最高点：叠加时是各条曲线逐格相加的和，而不是单条的最大值；缺读数的格子不占高度。
    public static func peak(of series: [ChartSeries], stacked: Bool) -> Double {
        if stacked {
            let slots = series.map(\.values.count).max() ?? 0
            var peak = 0.0
            for slot in 0..<slots {
                let sum = series.reduce(0.0) { total, item in
                    total + (slot < item.values.count ? (item.values[slot] ?? 0) : 0)
                }
                peak = max(peak, sum)
            }
            return peak
        }
        var peak = 0.0
        for item in series {
            for case let value? in item.values where value > peak { peak = value }
        }
        return peak
    }
}

/// ChartAxis 是纵轴要定下的数：轴的上限、相邻两条刻度线的间隔，以及刻度怎么写（不给就用图表自己的数值写法去掉没有信息的零）。
public struct ChartAxis: Sendable {
    public let max: Double
    public let step: Double
    public let label: (@Sendable (Double) -> String)?

    public init(max: Double, step: Double, label: (@Sendable (Double) -> String)? = nil) {
        self.max = max
        self.step = step
        self.label = label
    }

    /// ticks 是从 0 到轴顶的所有刻度值；步长不合理时只有 0 与轴顶。
    public var ticks: [Double] {
        guard step > 0, max / step <= 1000 else { return [0, max] }
        let count = Int((max / step).rounded())
        return (0...count).map { Double($0) * step }
    }

    /// fixed 是上限固定的轴（百分比固定到 100，一眼看出离满载有多远），刻度均分成 `steps` 格。
    public static func fixed(max: Double, steps: Int = 4) -> ChartAxis {
        ChartAxis(max: max, step: max / Double(steps))
    }

    /// automatic 按数据定轴：找最小的「整齐」间隔（1、2、2.5、5 的十的整数倍），让峰值不超过 `maxSteps` 格，上限是装得下峰值的整数格。
    /// 没有数据（或全是零）时用 `emptyTop` 当峰值，免得整张图只剩一条零线。
    public static func automatic(peak: Double, maxSteps: Int = 4, emptyTop: Double = 1) -> ChartAxis {
        let top = peak.isFinite && peak > 0 ? peak : emptyTop
        let magnitude = pow(10, floor(log10(top / Double(maxSteps))))
        for mantissa in [1.0, 2.0, 2.5, 5.0, 10.0] {
            let step = mantissa * magnitude
            let steps = Int((top / step).rounded(.up))
            if steps <= maxSteps { return ChartAxis(max: Double(steps) * step, step: step) }
        }
        // 十倍的间隔一定装得下，走不到这里；留一个均分兜底。
        return ChartAxis(max: top, step: top / Double(maxSteps))
    }
}

/// ChartLabels 是图上文字的写法。
public enum ChartLabels {
    /// trimTick 去掉刻度上没有信息的零：「100.0%」写成「100%」，「2.50」写成「2.5」，「195.3 KB/s」不动。
    /// 图例与提示里仍用定长的写法，那里的数字要上下对齐、读起来一致。
    public static func trimTick(_ label: String) -> String {
        let characters = Array(label)
        var result = ""
        var index = 0
        while index < characters.count {
            guard isDigit(characters[index]) else {
                result.append(characters[index])
                index += 1
                continue
            }
            var wholeEnd = index
            while wholeEnd < characters.count, isDigit(characters[wholeEnd]) { wholeEnd += 1 }
            let whole = String(characters[index..<wholeEnd])
            guard wholeEnd + 1 < characters.count, characters[wholeEnd] == ".", isDigit(characters[wholeEnd + 1]) else {
                result += whole
                index = wholeEnd
                continue
            }
            var fractionEnd = wholeEnd + 1
            while fractionEnd < characters.count, isDigit(characters[fractionEnd]) { fractionEnd += 1 }
            var fraction = String(characters[(wholeEnd + 1)..<fractionEnd])
            while fraction.hasSuffix("0") { fraction.removeLast() }
            result += fraction.isEmpty ? whole : "\(whole).\(fraction)"
            index = fractionEnd
        }
        return result
    }

    /// 只认 ASCII 数字：`Character.isNumber` 会把全角数字之类也算进去，与 Web 的 `\d` 不同。
    private static func isDigit(_ character: Character) -> Bool {
        character.isASCII && character.isNumber
    }
}
