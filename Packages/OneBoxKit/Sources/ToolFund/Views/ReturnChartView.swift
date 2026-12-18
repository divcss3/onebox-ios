import Charts
import OneBoxDesign
import SwiftUI

/// ReturnChartView 是累计收益曲线，对应 Web 的 `ReturnChart.vue`：线按零线分段，零以上红、以下绿，穿过零线处颜色恰好换；
/// 填色从零线填到曲线；最高点与最低点各标一个值；纵轴刻度落在整齐的数上（1、2、5 乘以十的幂），上下各留 8% 的空。
///
/// 选一天认点一下与横向拖动：拖动用 `FundHorizontalPan`，只认横划为主的手指，竖着划仍交给外面的滚动视图。
/// 选中的那天在图里画竖虚线与圆点，并在图上方的留白里浮一枚 `ink` 底的气泡写出日期与累计收益；
/// 气泡跟着选中的那一天横向移动，在卡片左右留边内收住。
/// 整张图对读屏软件是一句话（`FundReturnPresentation.chartSummary`），并可以上下滑动逐日移动选中的那一天。
struct ReturnChartView: View {
    let points: [FundHistoryPoint]
    @Binding var selection: Int?

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .caption) private var plotHeight = 220.0
    @ScaledMetric(relativeTo: .caption2) private var axisBand = 20.0
    @ScaledMetric(relativeTo: .caption2) private var bubbleBand = 28.0
    /// tooltipBand 是图上方给读数气泡留的高度：没选中时也留着，选中与取消图表都不会跳一下。
    @ScaledMetric(relativeTo: .caption) private var tooltipBand = 28.0
    @State private var tooltipWidth: CGFloat = 0

    /// axisGap 是绘图区与横轴文字之间的空隙（点）；覆盖层里的字按同一个数摆，要与这里一致。
    private static let axisGap = 4.0

    /// 无障碍字号下横轴的字大得放不下几个日期，只留首尾。
    private var tickLimit: Int { typeSize.isAccessibilitySize ? 2 : 5 }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                chart
                    .frame(height: plotHeight)
                    .padding(.top, tooltipBand)
                if let readout = FundReturnPresentation.readout(points, selected: selection) {
                    tooltip(readout)
                        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }, action: { tooltipWidth = $0 })
                        .position(x: tooltipX(containerWidth: geometry.size.width), y: tooltipBand / 2)
                }
            }
            .frame(width: geometry.size.width, height: plotHeight + tooltipBand, alignment: .topLeading)
        }
        .frame(height: plotHeight + tooltipBand)
    }

    private var chart: some View {
        let values = points.map(\.totalReturn)
        let labels = FundReturnPresentation.labels(points)
        let domain = FundChartMath.chartDomain(
            of: values, plotHeight: plotHeight, bubbleHeight: bubbleBand)
        let yTicks = FundChartMath.niceTicks(min: domain.lowerBound, max: domain.upperBound)
        let ticks = ChartGeometry.tickIndices(count: labels.count, limit: tickLimit)
        let lastIndex = Double(max(labels.count - 1, 1))
        return Chart {
            ForEach(yTicks, id: \.self) { tick in
                RuleMark(y: .value("刻度", tick))
                    .foregroundStyle(Token.line.opacity(0.55))
                    .lineStyle(StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
            }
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
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
        .chartOverlay { proxy in
            ReturnChartOverlay(
                proxy: proxy, labels: labels, ticks: ticks, yTicks: yTicks, band: axisBand, gap: Self.axisGap,
                values: values, selection: $selection)
        }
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

    // MARK: 读数气泡

    private func tooltip(_ readout: ReturnReadout) -> some View {
        HStack(spacing: Spacing.xs) {
            Text(verbatim: readout.date)
                .foregroundStyle(Token.canvas)
            Text(verbatim: "·")
                .foregroundStyle(Token.canvas.opacity(0.55))
                .accessibilityHidden(true)
            Text(verbatim: FundFormat.money(readout.value, sign: true))
                .foregroundStyle(FundFormat.tone(readout.value).onInkStyle)
        }
        .font(.caption.weight(.semibold).monospacedDigit())
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, Spacing.sm)
        .padding(.vertical, 2)
        .background(Token.ink, in: .capsule)
        .elevation(Shadow.cardHover)
        .fixedSize()
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(FundReturnPresentation.readoutText(readout))
        .accessibilityIdentifier("fund.returns.readout")
    }

    /// tooltipX 是气泡中心的横坐标：正对选中那一天，再收进卡片左右留边（`Spacing.sm`）里。
    private func tooltipX(containerWidth: CGFloat) -> CGFloat {
        guard let selection, points.indices.contains(selection), containerWidth > 0 else {
            return containerWidth / 2
        }
        let pointX =
            containerWidth * CGFloat(ChartGeometry.fraction(of: selection, count: points.count, layout: .spread))
        guard tooltipWidth > 0 else { return pointX }
        let minX = Spacing.sm + tooltipWidth / 2
        let maxX = containerWidth - Spacing.sm - tooltipWidth / 2
        guard maxX >= minX else { return containerWidth / 2 }
        return min(max(pointX, minX), maxX)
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
                        .background(color.opacity(0.12), in: .capsule)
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
