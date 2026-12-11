import Charts
import OneBoxDesign
import SwiftUI

/// ReturnChartView 是累计收益曲线，对应 Web 的 `ReturnChart.vue`：线按零线分段，零以上红、以下绿，穿过零线处颜色恰好换；
/// 填色从零线填到曲线；最高点与最低点各标一个值；纵轴刻度落在整齐的数上（1、2、5 乘以十的幂），上下各留 8% 的空。
///
/// 选一天只认「点一下」，不用系统的 `chartXSelection`，也不用拖动：那两种手势会抢走落在图上的滚动，整页就滚不动了。
/// 整张图对读屏软件是一句话（`FundReturnPresentation.chartSummary`），并可以上下滑动逐日移动选中的那一天。
struct ReturnChartView: View {
    let points: [FundHistoryPoint]
    @Binding var selection: Int?

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .caption) private var plotHeight = 220.0
    @ScaledMetric(relativeTo: .caption2) private var axisBand = 20.0

    /// axisGap 是绘图区与横轴文字之间的空隙（点）；覆盖层里的字按同一个数摆，要与这里一致。
    private static let axisGap = 4.0

    /// 无障碍字号下横轴的字大得放不下几个日期，只留首尾。
    private var tickLimit: Int { typeSize.isAccessibilitySize ? 2 : 5 }

    var body: some View {
        let values = points.map(\.totalReturn)
        let labels = FundReturnPresentation.labels(points)
        let domain = FundChartMath.domain(of: values)
        let ticks = ChartGeometry.tickIndices(count: labels.count, limit: tickLimit)
        let lastIndex = Double(max(labels.count - 1, 1))
        Chart {
            if domain.contains(0) {
                RuleMark(y: .value("零线", 0))
                    .foregroundStyle(Token.ink.opacity(0.18))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
            runMarks(values: values, domain: domain)
            extremaMarks(values: values)
            selectionMarks(values: values)
        }
        .chartXScale(domain: 0...lastIndex)
        .chartYScale(domain: domain)
        .chartXAxis {
            // 横轴的字由下面的覆盖层按刻度的实际位置自己摆（原因见 `LineChartView`）；这里的标签只给它们留出一行高度。
            AxisMarks(values: ticks.map(Double.init)) { _ in
                AxisValueLabel(horizontalSpacing: 0, verticalSpacing: Self.axisGap) {
                    Text(verbatim: " ").font(.caption2).frame(height: axisBand)
                }
            }
        }
        .chartYAxis {
            AxisMarks(
                position: .leading, values: FundChartMath.niceTicks(min: domain.lowerBound, max: domain.upperBound)
            ) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(Token.line.opacity(0.7))
                if let number = value.as(Double.self) {
                    AxisValueLabel {
                        Text(FundFormat.axisTick(number))
                            .font(.caption2)
                            .foregroundStyle(.inkSoft)
                    }
                }
            }
        }
        .chartLegend(.hidden)
        .chartOverlay { proxy in
            TimeAxisOverlay(
                proxy: proxy, labels: labels, ticks: ticks, layout: .spread, band: axisBand, gap: Self.axisGap,
                selection: $selection)
        }
        .frame(height: plotHeight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(FundReturnPresentation.chartSummary(points))
        .accessibilityValue(
            FundReturnPresentation.readout(points, selected: selection).map(FundReturnPresentation.readoutText) ?? ""
        )
        .accessibilityAddTraits(.isImage)
        .accessibilityAdjustableAction(step)
        .accessibilityIdentifier("fund.returns.chart")
    }

    /// step 是读屏软件上下滑动：向上看后一天，向下看前一天；还没选就从最后一天（向下）或第一天（向上）起。
    private func step(_ direction: AccessibilityAdjustmentDirection) {
        guard !points.isEmpty else { return }
        switch direction {
        case .increment: selection = min((selection ?? -1) + 1, points.count - 1)
        case .decrement: selection = max((selection ?? points.count) - 1, 0)
        @unknown default: break
        }
    }

    // MARK: 图元

    /// runMarks 画曲线：每一段在零线同一侧，各自一种颜色，下面填一层淡色（只填到零线，或数据都在零线一侧时填到图的边）。
    @ChartContentBuilder
    private func runMarks(values: [Double], domain: ClosedRange<Double>) -> some ChartContent {
        let baseline = min(max(0, domain.lowerBound), domain.upperBound)
        let runs = FundChartMath.runs(of: values)
        ForEach(runs) { run in
            ForEach(run.points, id: \.x) { point in
                AreaMark(
                    x: .value("日", point.x), yStart: .value("基线", baseline), yEnd: .value("累计收益", point.y),
                    series: .value("填色", "area\(run.id)")
                )
                .foregroundStyle((run.isRise ? Token.rise : Token.fall).opacity(0.06))
            }
        }
        ForEach(runs) { run in
            ForEach(run.points, id: \.x) { point in
                LineMark(
                    x: .value("日", point.x), y: .value("累计收益", point.y), series: .value("曲线", "line\(run.id)")
                )
                .foregroundStyle(run.isRise ? Token.rise : Token.fall)
                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
        }
    }

    /// extremaMarks 标出最高点与最低点：一个点加一枚写着数值的小标签；两个是同一个点（整条线是平的）只标一个。
    @ChartContentBuilder
    private func extremaMarks(values: [Double]) -> some ChartContent {
        let indices = FundChartMath.extremaIndices(of: values)
        ForEach(Array(indices.enumerated()), id: \.element) { order, index in
            let value = values[index]
            let color = value >= 0 ? Token.rise : Token.fall
            PointMark(x: .value("日", Double(index)), y: .value("累计收益", value))
                .symbol { Circle().fill(color).frame(width: 6, height: 6) }
                .annotation(
                    position: order == 0 ? .top : .bottom, spacing: 2,
                    overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))
                ) {
                    Text(verbatim: FundFormat.money(value, sign: true))
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(color)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Token.surface, in: .capsule)
                        .overlay(Capsule().strokeBorder(color.opacity(0.28), lineWidth: 0.5))
                }
        }
    }

    /// selectionMarks 画选中的那一天：一条竖虚线，线与竖线相交处落一个点。
    @ChartContentBuilder
    private func selectionMarks(values: [Double]) -> some ChartContent {
        if let selection, values.indices.contains(selection) {
            let color = values[selection] >= 0 ? Token.rise : Token.fall
            RuleMark(x: .value("日", Double(selection)))
                .foregroundStyle(Token.ink.opacity(0.35))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
            PointMark(x: .value("日", Double(selection)), y: .value("累计收益", values[selection]))
                .symbol {
                    // 描一圈卡片底色：曲线抖得厉害时，点也不会淹在线里。
                    Circle().fill(color).frame(width: 8, height: 8)
                        .overlay(Circle().stroke(Token.surface, lineWidth: 1.5))
                }
        }
    }
}
