import OneBoxCore
import OneBoxDesign
import SwiftUI

/// ChartCardView 是一张带图例的曲线图卡片：标题、图例（每条线旁边写当前读数）、图，以及可选的补充内容。
/// 数据没回来时图的位置写「正在加载…」，回来了却没有任何读数写「暂无数据」，三种状态高度一样。
/// 趋势区的五张图、机箱的温湿度与电量的功率曲线都用它。
struct ChartCardView<Extra: View>: View {
    /// identifier 是卡片的标识；图、「正在加载」与「暂无数据」的标识是它加上 `.chart`、`.loading`、`.empty`。
    let identifier: String
    /// legendPrefix 接在图例每一项的曲线编号前面，拼成图例的标识。
    let legendPrefix: String
    let title: String
    let labels: [String]
    let series: [ChartSeries]
    let axis: ChartAxis
    let stacked: Bool
    let format: @Sendable (Double) -> String
    /// loading 为真表示数据还没回来：图的位置写「正在加载…」，图例的数值是破折号。
    let loading: Bool
    private let extra: Extra

    /// selectedLabel 是点中的那一格的时刻：图例的数值换成那一格的读数，标题旁写出这个时刻。
    /// 记时刻而不是格子的序号：实时图每秒向左滑一格，序号不变的话选中的点会悄悄换成另一个时刻；
    /// 记时刻，选中的点随曲线往左走，滑出窗口就自然取消。
    @State private var selectedLabel: String?

    init(
        identifier: String, legendPrefix: String, title: String, labels: [String], series: [ChartSeries],
        axis: ChartAxis, stacked: Bool = false, format: @escaping @Sendable (Double) -> String, loading: Bool,
        @ViewBuilder extra: () -> Extra
    ) {
        self.identifier = identifier
        self.legendPrefix = legendPrefix
        self.title = title
        self.labels = labels
        self.series = series
        self.axis = axis
        self.stacked = stacked
        self.format = format
        self.loading = loading
        self.extra = extra()
    }

    private var selection: Int? { selectedLabel.flatMap { labels.firstIndex(of: $0) } }

    private var selectionBinding: Binding<Int?> {
        Binding(
            get: { selection },
            set: { index in selectedLabel = index.flatMap { labels.indices.contains($0) ? labels[$0] : nil } })
    }

    var body: some View {
        let legend = TrendLegend.items(series: series, format: format, selection: selection)
        OneBoxCard {
            VStack(alignment: .leading, spacing: Spacing.md) {
                header
                legendView(legend)
                plot
                extra
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
        .haptic(.selection, trigger: selectedLabel)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
            Text(title)
                .font(Typography.cardTitle)
                .foregroundStyle(.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Spacing.sm)
            if let selection, labels.indices.contains(selection) {
                Text(labels[selection])
                    .font(Typography.caption.monospacedDigit())
                    .foregroundStyle(.inkSoft)
                    .accessibilityHidden(true)
            }
        }
    }

    /// 图例是图外的文字：读屏软件读得到，旁边直接写每条线的读数。
    private func legendView(_ items: [LegendItem]) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.lg) { legendItems(items) }
            VStack(alignment: .leading, spacing: Spacing.xs) { legendItems(items) }
        }
        .font(Typography.rowDetail)
    }

    private func legendItems(_ items: [LegendItem]) -> some View {
        ForEach(items) { item in
            HStack(spacing: Spacing.sm) {
                Circle()
                    .fill(item.color.color)
                    .frame(width: 8, height: 8)
                    .accessibilityHidden(true)
                Text(item.label).foregroundStyle(.inkSoft)
                Text(item.value)
                    .font(Typography.rowDetail.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(.ink)
            }
            // 名字与读数合成一句「总使用率 33.3%」读给读屏软件。
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(legendPrefix + item.id)
        }
    }

    @ViewBuilder private var plot: some View {
        if loading {
            ChartPlaceholder(LoadMessages.loading, identifier: "\(identifier).loading")
        } else if TrendLegend.isEmpty(series) {
            ChartPlaceholder(MonitorMessages.noData, identifier: "\(identifier).empty")
        } else {
            LineChartView(
                labels: labels, series: series, axis: axis, stacked: stacked, format: format,
                summary: TrendLegend.summary(title: title, items: TrendLegend.items(series: series, format: format)),
                identifier: "\(identifier).chart", selection: selectionBinding)
        }
    }
}

extension ChartCardView where Extra == EmptyView {
    init(
        identifier: String, legendPrefix: String, title: String, labels: [String], series: [ChartSeries],
        axis: ChartAxis, stacked: Bool = false, format: @escaping @Sendable (Double) -> String, loading: Bool
    ) {
        self.init(
            identifier: identifier, legendPrefix: legendPrefix, title: title, labels: labels, series: series,
            axis: axis, stacked: stacked, format: format, loading: loading
        ) { EmptyView() }
    }
}
