import Foundation
import OneBoxDesign

/// MetricId 是趋势卡上的四个指标，也是概览卡与趋势切换共用的四个值，与 Web 的 `trends.ts` 一致。
public enum MetricId: String, CaseIterable, Sendable, Identifiable, Equatable {
    case cpu, mem, net, disk

    public var id: String { rawValue }

    /// label 是趋势切换器上的字。
    public var label: String {
        switch self {
        case .cpu: MonitorMessages.cardCpu
        case .mem: MonitorMessages.cardMemory
        case .net: MonitorMessages.cardNetwork
        case .disk: MonitorMessages.cardDisk
        }
    }
}

/// TrendSpec 描述趋势区的一张图，逐条对应 Web 的 `trends.ts`。
public struct TrendSpec: Sendable {
    /// Line 是图上的一条曲线：数值从历史点里按 `value` 取。
    public struct Line: Sendable {
        public let key: String
        public let label: String
        public let color: ChartColor
        public let fill: Bool
        public let value: @Sendable (HistoryPoint) -> Double
    }

    /// AxisRule 是纵轴怎么定：百分比固定到 100，一眼看出离满载有多远；速率轴的刻度落在 1024 进制的整齐数字上；
    /// 其余没有上限，按数据自动。
    public enum AxisRule: Sendable, Equatable {
        case percent, bytes, automatic
    }

    public let metric: MetricId
    public let title: String
    public let lines: [Line]
    /// format 写图例、提示和刻度上的数值。
    public let format: @Sendable (Double) -> String
    public let axisRule: AxisRule

    public var id: String { metric.rawValue }

    /// axis 按画出来的曲线定纵轴。
    public func axis(for series: [ChartSeries]) -> ChartAxis {
        switch axisRule {
        case .percent: ChartAxis.fixed(max: 100)
        case .bytes: ByteAxis.axis(peak: ChartSeries.peak(of: series, stacked: false))
        case .automatic: ChartAxis.automatic(peak: ChartSeries.peak(of: series, stacked: false))
        }
    }

    /// series 把一组对齐到时间格的点取成每条曲线的数据。
    public func series(rows: [HistoryPoint?]) -> [ChartSeries] {
        lines.map { line in
            ChartSeries(
                id: "\(metric.rawValue).\(line.key)", label: line.label, color: line.color,
                values: rows.map { $0.map(line.value) }, fill: line.fill)
        }
    }
}

/// Trends 是趋势区的四个指标。调色板只有设计 Token 里的几种：蓝（accent）、绿、橙、灰，没有为图表新增颜色。
public enum Trends {
    public static let all: [TrendSpec] = [
        TrendSpec(
            metric: .cpu, title: MonitorMessages.trendCpu,
            lines: [
                .init(
                    key: "total", label: MonitorMessages.seriesTotal, color: .accent, fill: true,
                    value: { $0.cpu }),
                .init(
                    key: "system", label: MonitorMessages.seriesSystem, color: .warning, fill: false,
                    value: { $0.system }),
            ],
            format: { MonitorFormat.percent($0) }, axisRule: .percent),
        TrendSpec(
            metric: .mem, title: MonitorMessages.trendMemory,
            lines: [
                .init(
                    key: "mem_cache", label: MonitorMessages.seriesUsedCache, color: .muted, fill: true,
                    value: { $0.mem + $0.cache }),
                .init(
                    key: "mem", label: MonitorMessages.seriesUsed, color: .accent, fill: true,
                    value: { $0.mem }),
            ],
            format: { MonitorFormat.percent($0) }, axisRule: .percent),
        TrendSpec(
            metric: .net, title: MonitorMessages.trendNetwork,
            lines: [
                .init(
                    key: "rx", label: MonitorMessages.seriesDown, color: .accent, fill: true,
                    value: { $0.rx }),
                .init(
                    key: "tx", label: MonitorMessages.seriesUp, color: .success, fill: false,
                    value: { $0.tx }),
            ],
            format: { MonitorFormat.rate($0) }, axisRule: .bytes),
        TrendSpec(
            metric: .disk, title: MonitorMessages.trendDisk,
            lines: [
                .init(
                    key: "disk_read", label: MonitorMessages.seriesRead, color: .accent, fill: true,
                    value: { $0.diskRead }),
                .init(
                    key: "disk_write", label: MonitorMessages.seriesWrite, color: .success, fill: false,
                    value: { $0.diskWrite }),
            ],
            format: { MonitorFormat.rate($0) }, axisRule: .bytes),
    ]

    /// spec 按指标取那一张图的定义。
    public static func spec(_ metric: MetricId) -> TrendSpec {
        all.first { $0.metric == metric }!
    }
}
