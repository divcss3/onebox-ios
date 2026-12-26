import Charts
import OneBoxDesign
import SwiftUI

/// ReturnChartOverlay 盖在累计收益图上：横轴刻度、点一下选日、横向拖动逐日读数。
struct ReturnChartOverlay: View {
    let proxy: ChartProxy
    let labels: [String]
    let ticks: [Int]
    let yTicks: [Double]
    let band: Double
    let gap: Double
    /// values 是整条曲线的累计收益：最高点与最低点的圆点画在哪，刻度数字要让开它们。
    let values: [Double]
    @Binding var selection: Int?

    @ScaledMetric(relativeTo: .caption2) private var tickHeight = 14.0
    @ScaledMetric(relativeTo: .caption2) private var tickCharWidth = 6.6

    var body: some View {
        GeometryReader { geometry in
            if let anchor = proxy.plotFrame {
                let plot = geometry[anchor]
                let dots = extremaDots(in: plot)
                ZStack(alignment: .topLeading) {
                    ForEach(yTicks, id: \.self) { value in
                        yTickLabel(value, in: plot, dots: dots)
                    }
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture(coordinateSpace: .local) { location in toggle(at: location, in: plot) }
                        .gesture(
                            FundHorizontalPan(
                                onChange: { location, _ in scrub(at: location, in: plot) },
                                onEnd: {}))
                    ForEach(ticks, id: \.self) { index in
                        if labels.indices.contains(index) { tick(index, in: plot) }
                    }
                }
                .sensoryFeedback(.selection, trigger: selection) { _, chosen in chosen != nil }
            }
        }
    }

    /// yTickLabel 把刻度数字写在它那条虚线的上方，左缘与绘图区（也就是横轴第一个日期）对齐；
    /// 压在线上会让虚线从字中间穿过，居中摆则让宽的数字探出绘图区的左边。
    /// 最高点、最低点的圆点也靠着绘图区的左缘，圆点压住数字时挪到虚线下方，上下都压住就不写。
    @ViewBuilder private func yTickLabel(_ value: Double, in plot: CGRect, dots: [(x: Double, y: Double)]) -> some View
    {
        let y = proxy.position(forY: value) ?? 0
        let text = FundFormat.axisTick(value)
        let side = FundChartMath.tickLabelSide(
            gridY: y, leftX: plot.minX, labelWidth: CGFloat(text.count) * tickCharWidth + Self.dotRadius,
            labelHeight: tickHeight, lift: Self.tickLift, dots: dots, dotRadius: Self.dotRadius)
        // 零大小的框把文字的一角钉在框的中心：数字向右、向外长出去，与字有多宽无关。
        switch side {
        case .above:
            tickText(text)
                .frame(width: 0, height: 0, alignment: .bottomLeading)
                .position(x: plot.minX, y: y - Self.tickLift)
        case .below:
            tickText(text)
                .frame(width: 0, height: 0, alignment: .topLeading)
                .position(x: plot.minX, y: y + Self.tickLift)
        case .hidden:
            EmptyView()
        }
    }

    private func tickText(_ text: String) -> some View {
        Text(text)
            .font(Typography.caption)
            .foregroundStyle(.inkSoft)
            .fixedSize()
            .allowsHitTesting(false)
    }

    /// extremaDots 是最高点与最低点的圆点（`ReturnChartView` 里画的 6 pt 小圆）在覆盖层里的中心。
    private func extremaDots(in plot: CGRect) -> [(x: Double, y: Double)] {
        FundChartMath.extremaIndices(of: values).compactMap { index -> (x: Double, y: Double)? in
            guard let x = proxy.position(forX: Double(index)), let y = proxy.position(forY: values[index]) else {
                return nil
            }
            return (x: Double(plot.minX + x), y: Double(y))
        }
    }

    /// tickLift 是刻度数字离虚线的空隙（点）。
    private static let tickLift = 2.0

    /// dotRadius 是让开圆点时按多大算：圆点本身半径 3，再留一点空隙，字宽是估的，也加上它。
    private static let dotRadius = 4.0

    private func tick(_ index: Int, in plot: CGRect) -> some View {
        let x =
            plot.minX + plot.width * CGFloat(ChartGeometry.fraction(of: index, count: labels.count, layout: .spread))
        let edge = ticks.count > 1
        let alignment: Alignment =
            edge && index == ticks.first ? .topLeading : (edge && index == ticks.last ? .topTrailing : .top)
        return Text(verbatim: labels[index])
            .font(Typography.caption)
            .foregroundStyle(.inkSoft)
            .lineLimit(1)
            .fixedSize()
            .frame(width: 0, height: band, alignment: alignment)
            .position(x: x, y: plot.maxY + gap + band / 2)
            .allowsHitTesting(false)
    }

    private func toggle(at location: CGPoint, in plot: CGRect) {
        guard plot.contains(location), let index = index(at: location, in: plot) else { return }
        selection = selection == index ? nil : index
    }

    private func scrub(at location: CGPoint, in plot: CGRect) {
        guard plot.contains(location), let index = index(at: location, in: plot) else { return }
        selection = index
    }

    private func index(at location: CGPoint, in plot: CGRect) -> Int? {
        FundChartScrub.nearestDayIndex(
            atX: Double(location.x - plot.minX), plotWidth: Double(plot.width), count: labels.count)
    }
}
