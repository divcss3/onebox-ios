import OneBoxCore
import OneBoxDesign
import SwiftUI

/// TrendsSectionView 是「趋势」一节：小标题（写明看的是多久）、时间范围、四张图。
/// 范围只管这几张图，选择器就放在它们上面：换了范围，图在手边；概览里的读数是此刻的，不受它管。
/// 自己读视图模型里的曲线与范围：读数每秒变而曲线只在横轴或点变了才重算，页面骨架重画时这一节不跟着重画。
struct TrendsSectionView: View {
    let model: MonitorViewModel

    private var range: Binding<HistoryRange> {
        Binding(get: { model.range }, set: { model.select($0) })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            VStack(alignment: .leading, spacing: Spacing.md) {
                GroupedHeader("\(MonitorMessages.trendsTitle) \(MonitorMessages.trendsWindow(model.range.window))")
                    .padding(.horizontal, Spacing.lg)
                    .accessibilityIdentifier("monitor.trendsHeader")
                SegmentedChoice(
                    label: MonitorMessages.rangeLabel, options: HistoryRange.allCases, selection: range,
                    title: { $0.label }, identifier: "monitor.range")
            }
            ForEach(Trends.all) { spec in
                // trend 为 nil 表示历史还没回来：卡片里的图写「正在加载…」。
                let trend = model.trends.first { $0.id == spec.id }
                ChartCardView(
                    identifier: "monitor.trend.\(spec.id)", legendPrefix: "monitor.trend.", title: spec.title,
                    labels: model.labels, series: trend?.series ?? spec.series(rows: []),
                    axis: trend?.axis ?? ChartAxis.automatic(peak: 0), stacked: spec.stacked, format: spec.format,
                    loading: trend == nil
                ) {
                    // CPU 的各核心使用率放在它的图下面，别的图没有。
                    if spec.id == "cpu" { CoreBarsView(model: model) }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("monitor.trends")
    }
}
