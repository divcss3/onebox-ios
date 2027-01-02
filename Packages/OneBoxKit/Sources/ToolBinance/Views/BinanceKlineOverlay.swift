import Charts
import OneBoxDesign
import SwiftUI

/// BinanceKlineOverlay 盖在 K 线上：横轴时刻按绘图区宽度抽稀、长按触发的跟手十字线、竖线底部的时间与右侧价格，
/// 十字线点中一根时在另一侧显示蜡烛详情卡片，并在右侧价格轴上标出当前价与当前蜡烛的收盘倒计时。
/// 对应 Web 的 lightweight-charts 叠加层与币安 App 的读数方式；画布里的字读屏软件读不到，图上的读数另有无障碍值（见 `KlineSectionView`）。
struct BinanceKlineOverlay: View {
    let proxy: ChartProxy
    let frame: BinanceKlineFrame
    let interval: BinanceKlineInterval
    let selection: Int?
    let crosshairPrice: Double?
    let latestCandle: BinanceCandle?
    let priceDecimals: Int
    let qtyDecimals: Int
    let onCrosshair: @MainActor (Int, Double) -> Void
    let onHoldBegan: @MainActor () -> Void
    let onHoldEnded: @MainActor () -> Void
    let onHoldCancelled: @MainActor () -> Void

    /// 横轴最多留四个刻度；摆不下时由 `BinanceKlineAxis.ticks` 逐个减少。
    private let tickLimit = 4
    /// tickCharWidth 是横轴小字一个字的近似宽度（点），跟着字号缩放：拿它估标签宽度来抽稀刻度与收住十字标签。
    @ScaledMetric(relativeTo: .caption2) private var tickCharWidth = 6.6
    /// labelCharWidth 是十字线深色标签里稍粗的等宽数字一个字的近似宽度（点）。
    @ScaledMetric(relativeTo: .caption2) private var labelCharWidth = 7.0
    /// axisBand 与 `CandleChartView` 横轴占位字的高度一致，横轴的字与选中时间的标签写在同一条带子里。
    @ScaledMetric(relativeTo: .caption2) private var axisBand = 20.0
    /// cardWidth 是十字线详情卡片的宽度（点），跟着字号缩放；绘图区更窄时再收一点，别压到竖线。
    @ScaledMetric(relativeTo: .caption) private var cardWidth: CGFloat = 132
    private static let axisGap = 4.0
    private static let crosshairLine = StrokeStyle(lineWidth: 1, dash: [4, 4])
    /// crosshairOpacity 是虚线的不透明度；标签底用 ink、字用 surface，浅色与深色两套都反着来。
    private static let crosshairOpacity = 0.35
    /// markerHalfHeight 是右侧现价标签的一半高度，守住绘图区上下边时留出它。
    private static let markerHalfHeight: CGFloat = 18.0
    /// markerWidth 是右侧现价标签的固定宽度（点），价格与倒计时在里面居中。
    private static let markerWidth: CGFloat = 58
    /// markerLineDash 是现价标签左侧虚线的样式。
    private static let markerLineDash = StrokeStyle(lineWidth: 1, dash: [4, 4])

    var body: some View {
        GeometryReader { geometry in
            if let anchor = proxy.plotFrame {
                let plot = geometry[anchor]
                let ticks = ticks(in: plot)
                ZStack(alignment: .topLeading) {
                    Color.clear
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .contentShape(Rectangle())
                        .gesture(
                            CrosshairPress(
                                onBegin: { location in beginPress(at: location, in: plot) },
                                onChange: { location in moveCrosshair(at: location, in: plot) },
                                onEnd: onHoldEnded,
                                onCancel: onHoldCancelled))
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
                                BinanceKlineFormat.axisPrice(price, decimals: priceDecimals),
                                y: priceY(price, in: plot),
                                geometry: geometry)
                        }
                        timeLabel(bar, x: x, in: plot)
                    }
                    currentPriceMarker(in: plot, geometry: geometry)
                    if let bar = selectedBar,
                        let card = BinanceKlineCard(
                            candle: bar.candle, interval: interval, priceDecimals: priceDecimals,
                            qtyDecimals: qtyDecimals)
                    {
                        cardOverlay(card, for: bar, in: plot)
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

    // MARK: 十字线详情卡片

    private func cardOverlay(_ card: BinanceKlineCard, for bar: BinanceKlineFrame.Bar, in plot: CGRect) -> some View {
        let x = slotX(bar.slot, in: plot)
        let side = BinanceKlineCardSide.forCrosshair(x: Double(x), plotWidth: Double(plot.width))
        let width = min(cardWidth, max(104, plot.width * 0.46))
        let left = side == .left ? plot.minX + Spacing.xs : plot.maxX - width - Spacing.xs
        return cardView(card)
            .frame(width: width, alignment: .leading)
            .offset(x: left, y: plot.minY + Spacing.xs)
    }

    private func cardView(_ card: BinanceKlineCard) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            cardRow(BinanceMessages.klineCardTime, card.time)
            cardRow(BinanceMessages.klineCardOpen, card.open)
            cardRow(BinanceMessages.klineCardHigh, card.high)
            cardRow(BinanceMessages.klineCardLow, card.low)
            cardRow(BinanceMessages.klineCardClose, card.close)
            cardRow(BinanceMessages.klineCardChange, card.change, tone: card.tone)
            cardRow(BinanceMessages.klineCardChangePercent, card.changePercent, tone: card.tone)
            cardRow(BinanceMessages.klineCardAmplitude, card.amplitude)
            cardRow(BinanceMessages.klineCardVolume, card.volume)
            cardRow(BinanceMessages.klineCardQuoteVolume, card.quoteVolume)
        }
        .font(Typography.caption.monospacedDigit())
        .padding(.horizontal, Spacing.sm)
        .padding(.vertical, Spacing.xs)
        .background(Token.canvas, in: .rect(cornerRadius: Radius.thumb))
        .overlay(
            RoundedRectangle(cornerRadius: Radius.thumb).stroke(Token.line.opacity(0.7), lineWidth: 0.5)
        )
        .elevation(Shadow.card)
        .allowsHitTesting(false)
    }

    private func cardRow(_ label: String, _ value: String, tone: BinanceTone? = nil) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
            Text(label)
                .foregroundStyle(.inkSoft)
            Spacer(minLength: Spacing.xs)
            Text(value)
                .foregroundStyle(valueColor(tone))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.85)
    }

    private func valueColor(_ tone: BinanceTone?) -> Color {
        guard let tone else { return Token.ink }
        switch tone {
        case .rise: return Token.rise
        case .fall: return Token.fall
        case .neutral: return Token.ink
        }
    }

    // MARK: 当前价与倒计时

    @ViewBuilder
    private func currentPriceMarker(in plot: CGRect, geometry: GeometryProxy) -> some View {
        if let candle = latestCandle, frame.yDomain.contains(candle.close),
            !currentMarkerCollidesWithCrosshair(candle.close, in: plot),
            !currentMarkerHidesForCard(in: plot)
        {
            let y = priceY(candle.close, in: plot)
            let minY = plot.minY + Self.markerHalfHeight
            let maxY = max(plot.maxY - Self.markerHalfHeight, minY)
            let shownY = min(max(y, minY), maxY)
            let tagLeft = plot.maxX + 4
            let lineStart = max(plot.minX, plot.maxX - 16)
            ZStack(alignment: .topLeading) {
                Path { path in
                    path.move(to: CGPoint(x: lineStart, y: shownY))
                    path.addLine(to: CGPoint(x: tagLeft - 3, y: shownY))
                }
                .stroke(Token.ink.opacity(0.55), style: Self.markerLineDash)
                .frame(width: geometry.size.width, height: geometry.size.height)
                .allowsHitTesting(false)
                TimelineView(.periodic(from: Date(), by: 1)) { timeline in
                    let nowMs = Int64(timeline.date.timeIntervalSince1970 * 1000)
                    let countdown = BinanceKlineFormat.countdown(
                        openTime: candle.openTime, interval: interval, nowMs: nowMs)
                    currentPriceTag(price: candle.close, countdown: countdown)
                        .frame(width: 0, height: 0, alignment: .leading)
                        .position(x: tagLeft, y: shownY)
                }
            }
        }
    }

    private func currentMarkerCollidesWithCrosshair(_ price: Double, in plot: CGRect) -> Bool {
        guard let crosshairPrice else { return false }
        return abs(priceY(price, in: plot) - priceY(crosshairPrice, in: plot)) < 32
    }

    /// 卡片贴在右边（竖线在左半边）时会占住现价标签的右半边，先把现价标签让开，避免字被压在卡片下面。
    private func currentMarkerHidesForCard(in plot: CGRect) -> Bool {
        guard let bar = selectedBar else { return false }
        let x = slotX(bar.slot, in: plot)
        return BinanceKlineCardSide.forCrosshair(x: Double(x), plotWidth: Double(plot.width)) == .right
    }

    private func currentPriceTag(price: Double, countdown: String) -> some View {
        VStack(spacing: 0) {
            Text(verbatim: BinanceKlineFormat.axisPrice(price, decimals: priceDecimals))
                .font(Typography.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(.ink)
            Text(verbatim: countdown)
                .font(Typography.caption.monospacedDigit())
                .foregroundStyle(.inkSoft)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.85)
        .frame(width: Self.markerWidth)
        .padding(.vertical, 2)
        .background(Token.surface, in: .rect(cornerRadius: Radius.thumb))
        .overlay(RoundedRectangle(cornerRadius: Radius.thumb).stroke(Token.line, lineWidth: 0.75))
        .fixedSize(horizontal: false, vertical: true)
        .allowsHitTesting(false)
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

    /// beginPress 在长按成立时把十字线放到手指下；落在绘图区外或还没有 K 线不算成立。
    private func beginPress(at location: CGPoint, in plot: CGRect) -> Bool {
        guard plot.contains(location), !frame.bars.isEmpty else { return false }
        onHoldBegan()
        moveCrosshair(at: location, in: plot)
        return true
    }

    /// moveCrosshair 让十字线跟手：横坐标按格选最近的一根（右边留空的格子收在最后一根），纵坐标在绘图区里收边。
    private func moveCrosshair(at location: CGPoint, in plot: CGRect) {
        let y = min(max(location.y, plot.minY), plot.maxY)
        guard
            let slot = BinanceKlineAxis.crosshairSlot(
                atX: Double(location.x - plot.minX), plotWidth: Double(plot.width), slots: frame.slots,
                barCount: frame.bars.count)
        else { return }
        onCrosshair(slot, price(atY: y, in: plot))
    }
}
