import Foundation
import OneBoxCore
import OneBoxDesign

/// LegendItem 是趋势图旁边图例的一项：色点、名字与数值。
public struct LegendItem: Equatable, Sendable, Identifiable {
    public let id: String
    public let label: String
    public let color: ChartColor
    public let value: String
}

/// TrendLegend 写趋势图的图例，逐条对应 Web `TrendSection.vue` 与 `EnvironmentSection.vue`：
/// 图例是图外的文字，读屏软件读得到，旁边直接写每条线的读数。
public enum TrendLegend {
    /// items 每条线一项。数值是 `selection` 那一格的读数（点选了图上某处时）；没有选中就是最新的一个读数，
    /// 都没有读数（或选中的格子缺读数）写「—」。
    public static func items(
        series: [ChartSeries], format: (Double) -> String, selection: Int? = nil
    ) -> [LegendItem] {
        series.map { item in
            let reading: Double?
            if let selection {
                reading = item.values.indices.contains(selection) ? item.values[selection] : nil
            } else {
                reading = Series.lastValue(item.values)
            }
            return LegendItem(
                id: item.id, label: item.label, color: item.color,
                value: reading.map(format) ?? Format.noFigure)
        }
    }

    /// isEmpty 在所有曲线都没有任何读数时为真：图上写「暂无数据」，而不是画一张空图。
    public static func isEmpty(_ series: [ChartSeries]) -> Bool {
        series.allSatisfy { Series.lastValue($0.values) == nil }
    }

    /// summary 是整张图给读屏软件的一句话：画出来的曲线没有文字可读，这一句把时间范围与当前读数说出来。
    public static func summary(title: String, window: String, items: [LegendItem]) -> String {
        MonitorMessages.trendSummary(
            title: title, window: window,
            readings: items.map { "\($0.label) \($0.value)" }.joined(separator: "，"))
    }
}
