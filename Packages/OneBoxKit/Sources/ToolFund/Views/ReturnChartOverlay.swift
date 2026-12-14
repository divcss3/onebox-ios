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
    @Binding var selection: Int?

    var body: some View {
        GeometryReader { geometry in
            if let anchor = proxy.plotFrame {
                let plot = geometry[anchor]
                ZStack(alignment: .topLeading) {
                    ForEach(yTicks, id: \.self) { value in
                        yTickLabel(value, in: plot)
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

    private func yTickLabel(_ value: Double, in plot: CGRect) -> some View {
        let y = proxy.position(forY: value) ?? 0
        return Text(FundFormat.axisTick(value))
            .font(.caption2)
            .foregroundStyle(.inkSoft)
            .fixedSize()
            .position(x: plot.minX + Spacing.sm, y: y)
            .allowsHitTesting(false)
    }

    private func tick(_ index: Int, in plot: CGRect) -> some View {
        let x =
            plot.minX + plot.width * CGFloat(ChartGeometry.fraction(of: index, count: labels.count, layout: .spread))
        let edge = ticks.count > 1
        let alignment: Alignment =
            edge && index == ticks.first ? .topLeading : (edge && index == ticks.last ? .topTrailing : .top)
        return Text(verbatim: labels[index])
            .font(.caption2)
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
