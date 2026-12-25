import Charts
import OneBoxDesign
import SwiftUI

/// BinanceKlineOverlay 盖在 K 线上：横轴时刻按绘图区宽度抽稀、点选与上下拖动的十字线，以及竖线底部的时间、水平线右侧的价格。
/// 对应 Web 的 lightweight-charts 十字光标与币安 App 的读数方式；画布里的字读屏软件读不到，图上的读数另有无障碍值（见 `KlineSectionView`）。
struct BinanceKlineOverlay: View {
    let proxy: ChartProxy
    let frame: BinanceKlineFrame
    let interval: BinanceKlineInterval
    @Binding var selection: Int?
    @Binding var crosshairPrice: Double?

    /// 横轴最多留四个刻度；摆不下时由 `BinanceKlineAxis.ticks` 逐个减少。
    private let tickLimit = 4
    /// tickCharWidth 是横轴小字一个字的近似宽度（点），跟着字号缩放：拿它估标签宽度来抽稀刻度与收住十字标签。
    @ScaledMetric(relativeTo: .caption2) private var tickCharWidth = 6.6
    /// labelCharWidth 是十字线深色标签里稍粗的等宽数字一个字的近似宽度（点）。
    @ScaledMetric(relativeTo: .caption2) private var labelCharWidth = 7.0
    /// axisBand 与 `CandleChartView` 横轴占位字的高度一致，横轴的字与选中时间的标签写在同一条带子里。
    @ScaledMetric(relativeTo: .caption2) private var axisBand = 20.0
    private static let axisGap = 4.0
    private static let crosshairLine = StrokeStyle(lineWidth: 1, dash: [4, 4])
    /// crosshairOpacity 是虚线的不透明度；标签底用 ink、字用 surface，浅色与深色两套都反着来。
    private static let crosshairOpacity = 0.35

    var body: some View {
        GeometryReader { geometry in
            if let anchor = proxy.plotFrame {
                let plot = geometry[anchor]
                let ticks = ticks(in: plot)
                ZStack(alignment: .topLeading) {
                    Color.clear
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .contentShape(Rectangle())
                        .onTapGesture(coordinateSpace: .local) { location in tap(at: location, in: plot) }
                        .gesture(
                            CrosshairPan(
                                onChange: { location in drag(at: location, in: plot) },
                                onEnd: {}))
                    ForEach(ticks, id: \.self) { index in
                        if frame.labels.indices.contains(index) {
                            axisTick(index, in: plot, isFirst: index == ticks.first, isLast: index == ticks.last)
                        }
                    }
                    if let bar = selectedBar {
                        let x = slotX(bar.slot, in: plot)
                        crosshairLines(x: x, in: plot, geometry: geometry)
                        if let price = crosshairPrice {
                            priceLabel(
                                BinanceKlineFormat.axisPrice(price), y: priceY(price, in: plot),
                                geometry: geometry)
                        }
                        timeLabel(bar, x: x, in: plot)
                    }
                }
                .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
                .sensoryFeedback(.selection, trigger: selection) { _, chosen in chosen != nil }
            }
        }
    }

    private var selectedBar: BinanceKlineFrame.Bar? {
        guard let selection else { return nil }
        return frame.bars.first { $0.slot == selection }
    }

    // MARK: 横轴刻度

    /// ticks 按每个标签的估算宽度挑出摆得下、互不重叠的刻度；宽标签（四小时、日线）比窄的自动少写几个。
    private func ticks(in plot: CGRect) -> [Int] {
        let widths = frame.labels.map { Double(CGFloat($0.count) * tickCharWidth) }
        return BinanceKlineAxis.ticks(
            barCount: frame.bars.count, slots: frame.labels.count, labelWidths: widths,
            plotWidth: Double(plot.width), limit: tickLimit)
    }

    private func axisTick(_ index: Int, in plot: CGRect, isFirst: Bool, isLast: Bool) -> some View {
        let alignment: Alignment = isFirst ? .topLeading : (isLast ? .topTrailing : .top)
        return Text(verbatim: frame.labels[index])
            .font(Typography.caption)
            .foregroundStyle(.inkSoft)
            .lineLimit(1)
            .fixedSize()
            .frame(width: 0, height: axisBand, alignment: alignment)
            .position(x: slotX(index, in: plot), y: plot.maxY + Self.axisGap + axisBand / 2)
            .allowsHitTesting(false)
    }

    // MARK: 十字线

    private func crosshairLines(x: CGFloat, in plot: CGRect, geometry: GeometryProxy) -> some View {
        let path = Path { path in
            path.move(to: CGPoint(x: x, y: plot.minY))
            path.addLine(to: CGPoint(x: x, y: plot.maxY))
            if let crosshairPrice {
                let y = priceY(crosshairPrice, in: plot)
                path.move(to: CGPoint(x: plot.minX, y: y))
                path.addLine(to: CGPoint(x: plot.maxX, y: y))
            }
        }
        return
            path
            .stroke(Token.ink.opacity(Self.crosshairOpacity), style: Self.crosshairLine)
            .frame(width: geometry.size.width, height: geometry.size.height)
            .allowsHitTesting(false)
    }

    private func priceLabel(_ text: String, y: CGFloat, geometry: GeometryProxy) -> some View {
        let halfHeight = 10.0
        let shownY = min(max(y, halfHeight), max(geometry.size.height - halfHeight, halfHeight))
        return crosshairLabel(text)
            .frame(width: 0, height: 0, alignment: .trailing)
            .position(x: geometry.size.width - 1, y: shownY)
            .allowsHitTesting(false)
    }

    private func timeLabel(_ bar: BinanceKlineFrame.Bar, x: CGFloat, in plot: CGRect) -> some View {
        let text = BinanceKlineFormat.barTime(bar.candle.openTime, interval: interval)
        let estimate = CGFloat(text.count) * labelCharWidth + 12
        let minX = plot.minX + estimate / 2
        let maxX = plot.maxX - estimate / 2
        let shownX = maxX >= minX ? min(max(x, minX), maxX) : plot.midX
        return crosshairLabel(text)
            .frame(width: 0, height: 0, alignment: .center)
            .position(x: shownX, y: plot.maxY + Self.axisGap + axisBand / 2)
            .allowsHitTesting(false)
    }

    private func crosshairLabel(_ text: String) -> some View {
        Text(verbatim: text)
            .font(Typography.caption.weight(.medium).monospacedDigit())
            .foregroundStyle(Token.surface)
            .lineLimit(1)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(Token.ink, in: .rect(cornerRadius: Radius.thumb))
            .fixedSize()
    }

    // MARK: 坐标与手势

    private func slotX(_ slot: Int, in plot: CGRect) -> CGFloat {
        let fraction = ChartGeometry.fraction(of: slot, count: frame.labels.count, layout: .centered)
        return plot.minX + plot.width * CGFloat(fraction)
    }

    private func priceY(_ price: Double, in plot: CGRect) -> CGFloat {
        let fraction = BinanceKlineAxis.fractionFromTop(of: price, in: frame.yDomain)
        return plot.minY + plot.height * CGFloat(fraction)
    }

    private func price(atY y: CGFloat, in plot: CGRect) -> Double {
        let fraction = Double((y - plot.minY) / max(plot.height, 1))
        return BinanceKlineAxis.price(atFractionFromTop: fraction, in: frame.yDomain)
    }

    /// validSlot 把手指横坐标换成一根真有 K 线的格子；贴在右边空着的几格不算。
    private func validSlot(atX x: CGFloat, in plot: CGRect) -> Int? {
        guard
            let index = ChartGeometry.index(
                atX: x - plot.minX, plotWidth: plot.width, count: frame.labels.count, layout: .centered),
            frame.bars.contains(where: { $0.slot == index })
        else { return nil }
        return index
    }

    /// tap 点选一根 K 线：竖线落在它上面，水平线落在手指的高度；再点同一根取消。
    private func tap(at location: CGPoint, in plot: CGRect) {
        guard plot.contains(location), let slot = validSlot(atX: location.x, in: plot) else { return }
        if selection == slot {
            selection = nil
            crosshairPrice = nil
            return
        }
        selection = slot
        crosshairPrice = price(atY: location.y, in: plot)
    }

    /// drag 是上下拖动：竖线留在这一根（还没选就选手指下面最近的一根），水平线跟手指上下走。
    private func drag(at location: CGPoint, in plot: CGRect) {
        let y = min(max(location.y, plot.minY), plot.maxY)
        if selection == nil {
            guard let slot = validSlot(atX: location.x, in: plot) else { return }
            selection = slot
        }
        crosshairPrice = price(atY: y, in: plot)
    }
}
