import OneBoxDesign
import SwiftUI

/// ChartLegendView 是折线图外的一排图例：色点、名字与当前读数（点选了某一格时换成那一格的）。
/// 读屏软件把一项读成一句话；窄屏放不下就换行，不截断。
struct ChartLegendView: View {
    let items: [LegendItem]
    let prefix: String
    var spacing: CGFloat = Spacing.md

    var body: some View {
        WrapLayout(spacing: spacing, lineSpacing: Spacing.xs) {
            ForEach(items) { item in
                HStack(spacing: Spacing.xs) {
                    Circle()
                        .fill(item.color.color)
                        .frame(width: 8, height: 8)
                        .accessibilityHidden(true)
                    Text(item.label)
                        .foregroundStyle(.inkSoft)
                    Text(item.value)
                        .font(Typography.rowDetail.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(.ink)
                }
                .font(Typography.note)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(prefix + item.id)
            }
        }
    }
}

/// ChartPlotView 按状态在固定的图位里放折线图、「正在加载…」或「暂无数据」，三种状态高度一样，页面不跳动。
struct ChartPlotView: View {
    let identifier: String
    let labels: [String]
    let series: [ChartSeries]
    let axis: ChartAxis
    var rightAxis: ChartAxis? = nil
    var rightFormat: (@Sendable (Double) -> String)? = nil
    var stacked = false
    let format: @Sendable (Double) -> String
    let summary: String
    let loading: Bool
    let empty: Bool
    @Binding var selection: Int?

    var body: some View {
        if loading {
            ChartPlaceholder(LoadMessages.loading, identifier: "\(identifier).loading")
        } else if empty {
            ChartPlaceholder(MonitorMessages.noData, identifier: "\(identifier).empty")
        } else {
            LineChartView(
                labels: labels, series: series, axis: axis, rightAxis: rightAxis, rightFormat: rightFormat,
                stacked: stacked, format: format, summary: summary, identifier: identifier, selection: $selection)
        }
    }
}
