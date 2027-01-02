import Charts
import OneBoxDesign
import SwiftUI

/// CandleChartView 是 K 线图，对应 Web 的 `KlineChart.vue`：涨红跌绿的蜡烛（实体、影线同色）加 EMA(5)、EMA(15)、EMA(30) 三条均线。
/// 图上只画蜡烛、均线与十字线；读数（点中或最新一根的开高低收与水平线价格）在图的无障碍值里给读屏软件读。
///
/// 横轴是格子（见 `BinanceKlineWindow`）：第 `k` 格的 K 线画在 `k + 0.5` 处，所以点中哪一格、字写在哪一格下面，
/// 都按绘图区等分算（`ChartGeometry` 的 `.centered`）；横轴的字与十字线的读数由 `BinanceKlineOverlay` 按绘图区实际位置摆。
///
/// 长按（`CrosshairPress`）触发十字线并跟手移动，手指离开 1 秒后隐藏；十字线显示着时横向不能翻图，
/// 隐藏后横向拖动（`HorizontalPan`）回头看更早的 K 线。图不接竖向拖动：它是下单弹层滚动视图里的一节，下拉关闭弹层与滚动页面照常。
struct CandleChartView: View {
    let frame: BinanceKlineFrame
    let interval: BinanceKlineInterval
    /// selection 是十字线选中的那一格；空着的格子没有 K 线，由调用方挡掉。
    let selection: Int?
    /// crosshairPrice 是水平十字线的价格；十字线隐藏时是 nil。
    let crosshairPrice: Double?
    /// latestCandle 是完整 K 线里的最后一根（不在当前这一屏时也要能标出现价与倒计时）。
    let latestCandle: BinanceCandle?
    let priceDecimals: Int
    let qtyDecimals: Int
    /// offset 是图此刻往回翻了多少根；onPan 请求翻到离最新 `offset` 根的位置，收进范围是调用方的事。
    let offset: Int
    /// onCrosshair 把跟手的十字线放到这一格与这个价格。
    let onCrosshair: @MainActor (Int, Double) -> Void
    /// onHoldBegan、onHoldEnded、onHoldCancelled 对应长按成立、松手与被打断。
    let onHoldBegan: @MainActor () -> Void
    let onHoldEnded: @MainActor () -> Void
    let onHoldCancelled: @MainActor () -> Void
    let onPan: (Int) -> Void
    /// summary 是整张图的一句话，value 是此刻读数的第一行，读屏软件一起读出来。
    let summary: String
    let value: String
    let identifier: String

    @ScaledMetric(relativeTo: .caption) private var plotHeight = BinanceKlineFrame.plotPoints
    @ScaledMetric(relativeTo: .caption2) private var axisBand = 20.0
    @State private var plotWidth: CGFloat = 0
    /// dragStart 是这一次拖动开始时图的位置；没在拖动是 nil。
    @State private var dragStart: Int?

    /// 横轴最多留四个刻度。
    private let tickLimit = 4
    private static let axisGap = 4.0
    /// 蜡烛实体占一格的宽度比例，其余是相邻两根之间的缝。
    private static let bodyInset = 0.15

    var body: some View {
        let ticks = ChartGeometry.tickIndices(count: frame.bars.count, limit: tickLimit)
        Chart {
            candleContent
            emaContent
        }
        .chartXScale(domain: 0...Double(max(frame.slots, 1)))
        .chartYScale(domain: frame.yDomain)
        .chartXAxis {
            // 横轴的字由覆盖层按每一格的实际位置自己摆；这里的标签只用来给覆盖层的字留出一行高度。
            AxisMarks(values: ticks.map { Double($0) + 0.5 }) { _ in
                AxisValueLabel(horizontalSpacing: 0, verticalSpacing: Self.axisGap) {
                    Text(verbatim: " ").font(Typography.caption).frame(height: axisBand)
                }
            }
        }
        .chartYAxis {
            // 价格在右边，和行情软件的习惯一致；去掉小数末尾无信息的 0（680.00 写成 680）。
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 5)) { mark in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(Token.line.opacity(0.7))
                if let price = mark.as(Double.self) {
                    AxisValueLabel {
                        Text(verbatim: BinanceKlineFormat.axisPrice(price, decimals: priceDecimals))
                            .font(Typography.caption)
                            .monospacedDigit()
                            .foregroundStyle(.inkSoft)
                            // 给右侧现价标签留出轴宽：标签贴在绘图区外，不能盖住蜡烛。
                            .padding(.leading, 20)
                    }
                }
            }
        }
        .chartLegend(.hidden)
        .chartPlotStyle { plot in
            plot.onGeometryChange(for: CGFloat.self, of: { $0.size.width }, action: { plotWidth = $0 })
        }
        .chartOverlay { proxy in
            BinanceKlineOverlay(
                proxy: proxy, frame: frame, interval: interval, selection: selection,
                crosshairPrice: crosshairPrice, latestCandle: latestCandle, priceDecimals: priceDecimals,
                qtyDecimals: qtyDecimals, onCrosshair: onCrosshair, onHoldBegan: onHoldBegan,
                onHoldEnded: onHoldEnded, onHoldCancelled: onHoldCancelled)
        }
        .frame(height: plotHeight)
        .gesture(pan)
        // 整张图对读屏软件是一个元素：画出来的蜡烛没有文字可读。
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary)
        .accessibilityValue(value)
        .accessibilityHint(BinanceMessages.klineAdjustHint)
        .accessibilityAddTraits(.isImage)
        .accessibilityIdentifier(identifier)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onPan(offset - Self.adjustStep)
            case .decrement: onPan(offset + Self.adjustStep)
            @unknown default: break
            }
        }
    }

    @ChartContentBuilder private var candleContent: some ChartContent {
        ForEach(frame.bars) { bar in
            let tone = bar.candle.isRising ? Token.rise : Token.fall
            let center = Double(bar.slot) + 0.5
            RuleMark(
                x: .value("时间", center), yStart: .value("最低", bar.candle.low),
                yEnd: .value("最高", bar.candle.high)
            )
            .lineStyle(StrokeStyle(lineWidth: 1))
            .foregroundStyle(tone)
            RectangleMark(
                xStart: .value("开盘", Double(bar.slot) + Self.bodyInset),
                xEnd: .value("收盘", Double(bar.slot + 1) - Self.bodyInset),
                yStart: .value("实体下沿", bar.bodyLow), yEnd: .value("实体上沿", bar.bodyHigh)
            )
            .foregroundStyle(tone)
        }
    }

    @ChartContentBuilder private var emaContent: some ChartContent {
        ForEach(Array(BinanceEMALine.allCases.enumerated()), id: \.offset) { index, line in
            ForEach(frame.averages[index]) { dot in
                LineMark(
                    x: .value("时间", Double(dot.slot) + 0.5), y: .value("均线", dot.value),
                    series: .value("均线", line.name)
                )
                .foregroundStyle(Self.color(of: line))
                .lineStyle(StrokeStyle(lineWidth: line.width, lineCap: .round, lineJoin: .round))
            }
        }
    }

    /// adjustStep 是读屏软件每划动一次翻多少根：一屏的六分之一。
    private static let adjustStep = BinanceKlineWindow.visibleBars / 6

    private static func color(of line: BinanceEMALine) -> Color {
        switch line {
        case .fast: Token.emaFast
        case .mid: Token.emaMid
        case .slow: Token.emaSlow
        }
    }

    /// pan 是横向拖动：往右拖是看更早的（`offset` 变大）。只认横向为主的拖动，竖向交给外层滚动视图（下拉关弹层与滚页面）；
    /// 十字线显示着时停用，隐藏后才能翻图；一次拖动认定为横向之后一直算数，哪怕手指后来斜了。
    private var pan: HorizontalPan {
        HorizontalPan(
            onChange: { translation in
                if dragStart == nil { dragStart = offset }
                guard let start = dragStart, plotWidth > 0, frame.slots > 0 else { return }
                let slotWidth = plotWidth / CGFloat(frame.slots)
                onPan(start + Int((translation / slotWidth).rounded()))
            },
            onEnd: { dragStart = nil }, isEnabled: selection == nil)
    }
}
