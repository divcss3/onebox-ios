import Foundation
import OneBoxDesign

/// TrendSpec 描述趋势区的一张图，逐条对应 Web 的 `trends.ts`。
public struct TrendSpec: Sendable, Identifiable {
    /// Line 是图上的一条曲线。
    public struct Line: Sendable, Equatable {
        public let key: HistoryKey
        public let label: String
        public let color: ChartColor
        public let fill: Bool
    }

    /// AxisRule 是纵轴怎么定：百分比固定到 100，一眼看出离满载有多远；速率轴的刻度落在 1024 进制的整齐数字上；
    /// 其余（负载）没有上限，按数据自动。
    public enum AxisRule: Sendable, Equatable {
        case percent, bytes, automatic
    }

    public let id: String
    public let title: String
    public let lines: [Line]
    /// format 写图例、提示和刻度上的数值。
    public let format: @Sendable (Double) -> String
    public let axisRule: AxisRule
    /// stacked 为真时各条曲线向上叠加（内存：已用在下，缓存在上，剩下的空白就是空闲）。
    public let stacked: Bool
    /// wide 为真时独占一整行。
    public let wide: Bool

    /// axis 按画出来的曲线定纵轴。
    public func axis(for series: [ChartSeries]) -> ChartAxis {
        switch axisRule {
        case .percent: ChartAxis.fixed(max: 100)
        case .bytes: ByteAxis.axis(peak: ChartSeries.peak(of: series, stacked: stacked))
        case .automatic: ChartAxis.automatic(peak: ChartSeries.peak(of: series, stacked: stacked))
        }
    }

    /// series 把一组对齐到时间格的点取成每条曲线的数据。
    public func series(rows: [HistoryPoint?]) -> [ChartSeries] {
        lines.map { line in
            ChartSeries(
                id: "\(id).\(line.key)", label: line.label, color: line.color,
                values: Series.pluck(rows, line.key), fill: line.fill)
        }
    }
}

/// Trends 是趋势区的五张图。调色板只有设计 Token 里的几种：蓝（accent）、绿、橙、灰，没有为图表新增颜色。
public enum Trends {
    public static let all: [TrendSpec] = [
        TrendSpec(
            id: "cpu", title: MonitorMessages.trendCpu,
            lines: [
                .init(key: .cpu, label: MonitorMessages.seriesTotal, color: .accent, fill: true),
                .init(key: .user, label: MonitorMessages.seriesUser, color: .success, fill: false),
                .init(key: .system, label: MonitorMessages.seriesSystem, color: .warning, fill: false),
            ],
            format: { MonitorFormat.percent($0) }, axisRule: .percent, stacked: false, wide: true),
        TrendSpec(
            id: "memory", title: MonitorMessages.trendMemory,
            lines: [
                .init(key: .mem, label: MonitorMessages.legendUsed, color: .accent, fill: true),
                .init(key: .cache, label: MonitorMessages.legendCache, color: .muted, fill: true),
            ],
            format: { MonitorFormat.percent($0) }, axisRule: .percent, stacked: true, wide: false),
        TrendSpec(
            id: "network", title: MonitorMessages.trendNetwork,
            lines: [
                .init(key: .rx, label: MonitorMessages.down, color: .accent, fill: true),
                .init(key: .tx, label: MonitorMessages.up, color: .success, fill: false),
            ],
            format: { MonitorFormat.rate($0) }, axisRule: .bytes, stacked: false, wide: false),
        TrendSpec(
            id: "disk", title: MonitorMessages.trendDisk,
            lines: [
                .init(key: .diskRead, label: MonitorMessages.factRead, color: .accent, fill: true),
                .init(key: .diskWrite, label: MonitorMessages.factWrite, color: .success, fill: false),
            ],
            format: { MonitorFormat.rate($0) }, axisRule: .bytes, stacked: false, wide: false),
        TrendSpec(
            id: "load", title: MonitorMessages.trendLoad,
            lines: [.init(key: .load1, label: MonitorMessages.seriesLoad, color: .accent, fill: true)],
            format: { MonitorFormat.load($0) }, axisRule: .automatic, stacked: false, wide: false),
    ]
}
