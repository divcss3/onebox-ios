import Charts
import SwiftUI

/// TimeAxisOverlay 盖在折线图与柱图上，做两件事：在横轴的刻度处写时刻；点一下绘图区，把点中的那一格交给 `selection`，
/// 再点同一格取消。两件事都按绘图区的实际位置算，位置由 `layout` 定（见 `ChartGeometry.fraction`）：
/// 折线的横轴铺满整个绘图区，柱图的每根柱子占一个等分。
public struct TimeAxisOverlay: View {
    let proxy: ChartProxy
    let labels: [String]
    /// tickLimit 是横轴最多写几个刻度；真正的个数由 `ChartGeometry.axisTicks` 按宽度与标签宽度减到摆得下为止。
    let tickLimit: Int
    /// layout 是格子的铺法，必须与图的横轴一致：不然字会写在别的柱子下面，点中的也不是看见的那一格。
    let layout: AxisLayout
    /// band 是时刻文字占的高度；gap 是绘图区与文字的空隙。图的横轴为它们留出了同样大小的位置。
    let band: Double
    let gap: Double
    /// pinsEnds 为真时，首尾两个字各自往图里面写（首个从刻度起向右，末个到刻度止向左），不以刻度为中心：
    /// 格子很密（K 线一屏六十多格）时首个刻度几乎贴着绘图区的边，居中的字会伸到图外，字大了（无障碍字号）还会被屏幕边缘切掉。
    /// 折线的 `.spread` 本来就是这样写的，这个开关让 `.centered` 也能这样。
    let pinsEnds: Bool
    @Binding var selection: Int?
    /// tickCharWidth 是横轴小字一个字的近似宽度（点），跟着字号缩放：拿它估标签宽度来抽稀刻度。
    @ScaledMetric(relativeTo: .caption2) private var tickCharWidth = 6.6

    public init(
        proxy: ChartProxy, labels: [String], tickLimit: Int, layout: AxisLayout, band: Double, gap: Double,
        pinsEnds: Bool = false, selection: Binding<Int?>
    ) {
        self.proxy = proxy
        self.labels = labels
        self.tickLimit = tickLimit
        self.layout = layout
        self.band = band
        self.gap = gap
        self.pinsEnds = pinsEnds
        _selection = selection
    }

    public var body: some View {
        GeometryReader { geometry in
            if let anchor = proxy.plotFrame {
                let plot = geometry[anchor]
                let ticks = axisTicks(in: plot)
                ZStack(alignment: .topLeading) {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture(coordinateSpace: .local) { location in choose(at: location, in: plot) }
                    ForEach(ticks, id: \.self) { index in
                        if labels.indices.contains(index) { tick(index, of: ticks, in: plot) }
                    }
                }
                .sensoryFeedback(.selection, trigger: selection) { _, chosen in chosen != nil }
            }
        }
    }

    /// axisTicks 按每个标签的估算宽度挑出摆得下、互不重叠的刻度：一个完整日期较长时自动少写几个，
    /// 而不是让两端写出来的字压在一起。字号放大后字更宽，也自然退成更少的刻度。
    private func axisTicks(in plot: CGRect) -> [Int] {
        let widths = labels.map { label in
            let units = label.reduce(0.0) { total, character in
                let wide = character.unicodeScalars.first.map { $0.value > 0x2E80 } ?? false
                return total + (wide ? 2 : 1)
            }
            return Double(units * tickCharWidth)
        }
        return ChartGeometry.axisTicks(
            count: labels.count, limit: tickLimit, layout: layout, pinsEnds: pinsEnds,
            labelWidths: widths, plotWidth: Double(plot.width))
    }

    /// tick 写一个时刻：折线的首尾两个靠着绘图区的边往里写，中间的以刻度为中心；柱图的字都在各自那根柱子的正中（`pinsEnds` 时首尾例外）。
    /// 宽度给 0，文字按对齐方式向一侧或两侧伸出去，不用知道它有多宽。
    private func tick(_ index: Int, of ticks: [Int], in plot: CGRect) -> some View {
        let x = plot.minX + plot.width * CGFloat(ChartGeometry.fraction(of: index, count: labels.count, layout: layout))
        let edge = (layout == .spread || pinsEnds) && ticks.count > 1
        let alignment: Alignment =
            edge && index == ticks.first ? .topLeading : (edge && index == ticks.last ? .topTrailing : .top)
        return Text(labels[index])
            .font(Typography.caption)
            .foregroundStyle(.inkSoft)
            .lineLimit(1)
            .fixedSize()
            .frame(width: 0, height: band, alignment: alignment)
            .position(x: x, y: plot.maxY + gap + band / 2)
            .allowsHitTesting(false)
    }

    /// choose 处理一次点击：落在绘图区里就选中最近的那一格，再点同一格取消；点在坐标轴文字上不算。
    private func choose(at location: CGPoint, in plot: CGRect) {
        guard plot.contains(location),
            let index = ChartGeometry.index(
                atX: location.x - plot.minX, plotWidth: plot.width, count: labels.count, layout: layout)
        else { return }
        selection = selection == index ? nil : index
    }
}
