import Charts
import SwiftUI

/// BarChartView 是柱图，对应 Web 的 `BarChart.vue`：一根柱子一格，纵轴从 0 起，没有读数的格子不画柱（是空的，不是 0）；
/// 要突出的一根（今天、当月）用实色，其余画成淡色。点一下某一列选中它（再点同一列取消），选中的那根改用实色、其余变淡。
///
/// 横轴用分类轴：每根柱子占一个等分，没有读数的格子也占着位置，柱子才不会因为缺了几天而挤到一起。
/// 与折线图一样，数值与时间不画在图里：它们是图外的文字，整张图对读屏软件是一句话（`summary`）。
public struct BarChartView: View {
    private let labels: [String]
    private let values: [Double?]
    private let highlight: Int?
    private let axis: ChartAxis
    private let format: @Sendable (Double) -> String
    private let summary: String
    private let identifier: String
    @Binding private var selection: Int?

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .caption) private var plotHeight = ChartMetrics.plotHeight
    @ScaledMetric(relativeTo: .caption2) private var axisBand = 20.0

    public init(
        labels: [String], values: [Double?], highlight: Int?, axis: ChartAxis,
        format: @escaping @Sendable (Double) -> String, summary: String, identifier: String,
        selection: Binding<Int?>
    ) {
        self.labels = labels
        self.values = values
        self.highlight = highlight
        self.axis = axis
        self.format = format
        self.summary = summary
        self.identifier = identifier
        _selection = selection
    }

    /// 淡色柱子的不透明度，与 Web 的 `FADED_ALPHA` 一致。
    private static let fadedAlpha = 0.45
    private static let axisGap = 4.0

    /// 无障碍字号下横轴的字大得放不下几个，只留首尾与中间。
    private var tickLimit: Int { typeSize.isAccessibilitySize ? 3 : 6 }

    /// emphasized 判断这一根用实色：选中了某一根就只有它；没选就是要突出的那一根；两者都没有则全是实色。
    private func emphasized(_ index: Int) -> Bool {
        if let selection { return index == selection }
        if let highlight { return index == highlight }
        return true
    }

    public var body: some View {
        let ticks = ChartGeometry.tickIndices(count: labels.count, limit: tickLimit)
        Chart {
            ForEach(values.indices, id: \.self) { index in
                if let value = values[index] {
                    BarMark(x: .value("日期", String(index)), y: .value("读数", value), width: .ratio(0.7))
                        .foregroundStyle(emphasized(index) ? Token.accent : Token.accent.opacity(Self.fadedAlpha))
                        .cornerRadius(2)
                }
            }
        }
        .chartXScale(domain: labels.indices.map(String.init))
        .chartYScale(domain: 0...(axis.max > 0 ? axis.max : 1))
        .chartXAxis {
            // 横轴的字由覆盖层按每根柱子的实际位置自己摆；这里的标签只用来给覆盖层的字留出一行高度。
            AxisMarks(values: ticks.map(String.init)) { _ in
                AxisValueLabel(horizontalSpacing: 0, verticalSpacing: Self.axisGap) {
                    Text(verbatim: " ").font(.caption2).frame(height: axisBand)
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: axis.ticks) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(Token.line.opacity(0.7))
                if let number = value.as(Double.self) {
                    AxisValueLabel {
                        Text(axisLabel(number))
                            .font(.caption2)
                            .foregroundStyle(.inkSoft)
                    }
                }
            }
        }
        .chartLegend(.hidden)
        .chartOverlay { proxy in
            TimeAxisOverlay(
                proxy: proxy, labels: labels, ticks: ticks, layout: .centered, band: axisBand, gap: Self.axisGap,
                selection: $selection)
        }
        .frame(height: plotHeight)
        // 整张图对读屏软件是一句话：画出来的柱子没有文字可读。
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary)
        .accessibilityAddTraits(.isImage)
        .accessibilityIdentifier(identifier)
    }

    /// axisLabel 写纵轴刻度：轴自己有写法就用它，否则用页面上的数值写法再去掉没有信息的零（「0.500 kWh」写成「0.5 kWh」）。
    private func axisLabel(_ value: Double) -> String {
        axis.label?(value) ?? ChartLabels.trimTick(format(value))
    }
}
