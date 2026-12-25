import Charts
import SwiftUI

/// LineChartView 是折线图，对应 Web 的 `LineChart.vue`：横轴是时间格，纵轴从 0 起，曲线缺读数处断开，
/// 百分比的轴固定到 100、速率轴落在整齐的 1024 进制刻度上（由调用方传来的 `ChartAxis` 决定）。
///
/// 图例与数值不画在图里：它们是图外的文字，读屏软件读得到，旁边直接写每条线的最新读数（见 `selection`：
/// 点一下图上某处，图例的数值就换成那一格的读数，再点同一处取消，对应 Web 的提示框）。整张图对读屏软件是一句话（`summary`），
/// 画出来的东西没有文字可读，这一句把当前读数说出来。
///
/// 选读数只认「点一下」，不用系统的 `chartXSelection`，也不用长按之后拖动：这两种手势都会抢走手指落在图上的拖动，
/// 整页的图占了大半个屏幕，页面就滚不动（界面测试里实测：从图上起手拖动，页面纹丝不动）。点按不影响滚动。
public struct LineChartView: View {
    private let labels: [String]
    private let series: [ChartSeries]
    private let axis: ChartAxis
    /// rightAxis 是第二条纵轴（右轴）：`.right` 的曲线按它的上限折算到主轴的高度上画，右边再按它自己的刻度写数字。
    private let rightAxis: ChartAxis?
    private let rightFormat: (@Sendable (Double) -> String)?
    private let stacked: Bool
    private let format: @Sendable (Double) -> String
    private let summary: String
    private let identifier: String
    @Binding private var selection: Int?

    @ScaledMetric(relativeTo: .caption) private var plotHeight = ChartMetrics.plotHeight
    @ScaledMetric(relativeTo: .caption2) private var axisBand = 20.0

    public init(
        labels: [String], series: [ChartSeries], axis: ChartAxis, rightAxis: ChartAxis? = nil,
        rightFormat: (@Sendable (Double) -> String)? = nil, stacked: Bool = false,
        format: @escaping @Sendable (Double) -> String, summary: String, identifier: String,
        selection: Binding<Int?>
    ) {
        self.labels = labels
        self.series = series
        self.axis = axis
        self.rightAxis = rightAxis
        self.rightFormat = rightFormat
        self.stacked = stacked
        self.format = format
        self.summary = summary
        self.identifier = identifier
        _selection = selection
    }

    /// 横轴最多留四个刻度。
    private let tickLimit = 4

    private var lastIndex: Int { max(labels.count - 1, 1) }

    public var body: some View {
        let drawn = scaledForRightAxis(series)
        let runs = ChartGeometry.lines(for: drawn, stacked: stacked)
        let bands = ChartGeometry.bands(for: drawn, stacked: stacked)
        let ticks = ChartGeometry.tickIndices(count: labels.count, limit: tickLimit)
        Chart {
            ForEach(bands) { band in
                ForEach(band.points, id: \.x) { point in
                    AreaMark(
                        x: .value("时间", point.x), yStart: .value("下沿", point.lower),
                        yEnd: .value("上沿", point.upper), series: .value("曲线", band.id)
                    )
                    .foregroundStyle(band.color.color.opacity(ChartGeometry.fillAlpha))
                    .interpolationMethod(.monotone)
                }
            }
            ForEach(runs) { run in
                ForEach(run.points, id: \.x) { point in
                    LineMark(
                        x: .value("时间", point.x), y: .value("读数", point.y), series: .value("曲线", run.id)
                    )
                    .foregroundStyle(run.color.color)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                    .interpolationMethod(.monotone)
                }
            }
            if let selection {
                RuleMark(x: .value("时间", selection))
                    .foregroundStyle(Token.shade.opacity(0.25))
                    .lineStyle(StrokeStyle(lineWidth: 1))
                // 每条线在选中那一格上落一个点：图例里换了数，眼睛要能在线上找到它们。
                ForEach(runs) { run in
                    if let point = run.points.first(where: { $0.x == selection }) {
                        PointMark(x: .value("时间", point.x), y: .value("读数", point.y))
                            .symbol {
                                // 描一圈卡片底色：曲线抖得厉害时，点也不会淹在线里。
                                Circle().fill(run.color.color).frame(width: 8, height: 8)
                                    .overlay(Circle().stroke(Token.surface, lineWidth: 1.5))
                            }
                    }
                }
            }
        }
        .chartXScale(domain: 0...lastIndex)
        .chartYScale(domain: 0...max(axis.max, 1))
        .chartXAxis {
            // 横轴的字由下面的覆盖层按刻度的实际位置自己摆：系统在这条整数轴上把标签的左缘放在刻度处，
            // 居中与首尾内收都不生效，最后两个时刻还会互相压住。这里的标签只用来给覆盖层的字留出一行高度。
            AxisMarks(values: ticks) { _ in
                AxisValueLabel(horizontalSpacing: 0, verticalSpacing: Self.axisGap) {
                    Text(verbatim: " ").font(Typography.caption).frame(height: axisBand)
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: axis.ticks) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(Token.line.opacity(0.7))
                if let number = value.as(Double.self) {
                    AxisValueLabel {
                        Text(axisLabel(number))
                            .font(Typography.caption)
                            .foregroundStyle(.inkSoft)
                    }
                }
            }
            if let rightAxis {
                AxisMarks(position: .trailing, values: rightTickValues(rightAxis)) { value in
                    if let number = value.as(Double.self) {
                        AxisValueLabel {
                            Text(rightAxisLabel(number, rightAxis: rightAxis))
                                .font(Typography.caption)
                                .foregroundStyle(.inkSoft)
                        }
                    }
                }
            }
        }
        .chartLegend(.hidden)
        .chartOverlay { proxy in
            TimeAxisOverlay(
                proxy: proxy, labels: labels, tickLimit: tickLimit, layout: .spread, band: axisBand,
                gap: Self.axisGap, selection: $selection)
        }
        .frame(height: plotHeight)
        // 整张图对读屏软件是一句话：画出来的曲线没有文字可读。
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary)
        .accessibilityAddTraits(.isImage)
        .accessibilityIdentifier(identifier)
    }

    /// axisLabel 写纵轴刻度：轴自己有写法就用它（速率轴），否则用页面上的数值写法再去掉没有信息的零（「100.0%」写成「100%」）。
    private func axisLabel(_ value: Double) -> String {
        axis.label?(value) ?? ChartLabels.trimTick(format(value))
    }

    /// scaledForRightAxis 把右轴曲线的读数按两个轴的上限折算到主轴上，这样两条线能画在同一张图里。
    private func scaledForRightAxis(_ series: [ChartSeries]) -> [ChartSeries] {
        guard let rightAxis else { return series }
        let leftMax = max(axis.max, 1)
        let rightMax = max(rightAxis.max, 1)
        return series.map { item in
            guard item.axis == .right else { return item }
            return ChartSeries(
                id: item.id, label: item.label, color: item.color,
                values: item.values.map { $0.map { $0 / rightMax * leftMax } }, fill: item.fill, axis: item.axis)
        }
    }

    /// rightTickValues 把右轴的刻度换算到主轴上画在右边，位置才与折算后的曲线对得上。
    private func rightTickValues(_ rightAxis: ChartAxis) -> [Double] {
        let leftMax = max(axis.max, 1)
        let rightMax = max(rightAxis.max, 1)
        return rightAxis.ticks.map { $0 / rightMax * leftMax }
    }

    /// rightAxisLabel 把主轴上的刻度换回右轴的值再写出来。
    private func rightAxisLabel(_ value: Double, rightAxis: ChartAxis) -> String {
        let leftMax = max(axis.max, 1)
        let rightMax = max(rightAxis.max, 1)
        let raw = value / leftMax * rightMax
        return rightFormat?(raw) ?? ChartLabels.trimTick(format(raw))
    }

    /// axisGap 是绘图区与横轴文字之间的空隙（点）；覆盖层里的字按同一个数摆，要与这里一致。
    private static let axisGap = 4.0
}

/// ChartMetrics 是图的尺寸：图、「正在加载」与「暂无数据」三种状态用同一个高度，页面不会跳动。
public enum ChartMetrics {
    /// plotHeight 是图的高度（点），随字号放大；对应 Web 的 `h-48`。
    public static let plotHeight = 168.0
}

/// ChartPlaceholder 占着一张图的位置写一句话（正在加载、暂无数据）：高度与图一样。
public struct ChartPlaceholder: View {
    private let text: String
    private let identifier: String

    @ScaledMetric(relativeTo: .caption) private var plotHeight = ChartMetrics.plotHeight

    public init(_ text: String, identifier: String) {
        self.text = text
        self.identifier = identifier
    }

    public var body: some View {
        Text(text)
            .font(Typography.rowTitle)
            .foregroundStyle(.inkSoft)
            .frame(maxWidth: .infinity, minHeight: plotHeight, maxHeight: plotHeight)
            .accessibilityIdentifier(identifier)
    }
}
