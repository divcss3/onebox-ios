import Foundation
import OneBoxDesign

/// FundChartScrub 把触点横坐标换成累计收益曲线上「最近那一天」的下标，供拖动读数用。
enum FundChartScrub {
    /// nearestDayIndex 的 `x` 是相对绘图区左缘的距离（点）；`count` 是区间里的天数。
    static func nearestDayIndex(atX x: Double, plotWidth: Double, count: Int) -> Int? {
        ChartGeometry.index(atX: x, plotWidth: plotWidth, count: count, layout: .spread)
    }
}
