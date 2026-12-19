import Charts
import OneBoxDesign
import SwiftUI

/// CandleChartView 是 K 线图，对应 Web 的 `KlineChart.vue`：涨红跌绿的蜡烛（实体、影线同色）加 EMA(5)、EMA(15)、EMA(30) 三条均线。
/// 数值与时间不画在图里：它们是图外的读数（见 `KlineSectionView`），读屏软件读得到；整张图对读屏软件是一个元素，
/// 上下划动前后翻看。
///
/// 横轴是格子（见 `BinanceKlineWindow`）：第 `k` 格的 K 线画在 `k + 0.5` 处，所以点中哪一格、字写在哪一格下面，
/// 都按绘图区等分算（`TimeAxisOverlay` 的 `.centered`）；首尾两个时刻往图里面写（`pinsEnds`），首格贴着绘图区的边，居中的字会伸到图外。
///
/// 横向拖动往回翻，竖向划动仍然滚页面：图在竖向滚动的页面里，拖动手势只认横向为主的那一种（见 `HorizontalPan`），竖着划它不接；
/// 不用系统的 `chartScrollableAxes`，它不会按翻到的这一屏重新定纵轴，也让上千个图元一起滚。
/// 选读数只认「点一下」（再点同一根取消），理由同折线图：长按拖动会抢走手指落在图上的滚动。
struct CandleChartView: View {
    let frame: BinanceKlineFrame
    /// selection 是选中的那一格；空着的格子没有 K 线，由调用方挡掉。
    @Binding var selection: Int?
    /// offset 是图此刻往回翻了多少根；onPan 请求翻到离最新 `offset` 根的位置，收进范围是调用方的事。
    let offset: Int
    let onPan: (Int) -> Void
    /// summary 是整张图的一句话，value 是此刻读数的第一行，读屏软件一起读出来。
    let summary: String
    let value: String
    let identifier: String

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .caption) private var plotHeight = BinanceKlineFrame.plotPoints
    @ScaledMetric(relativeTo: .caption2) private var axisBand = 20.0
    @State private var plotWidth: CGFloat = 0
    /// dragStart 是这一次拖动开始时图的位置；没在拖动是 nil。
    @State private var dragStart: Int?

    /// 无障碍字号下横轴的字大得放不下几个，只留首尾。
    private var tickLimit: Int { typeSize.isAccessibilitySize ? 2 : 4 }
    private static let axisGap = 4.0
    /// 蜡烛实体占一格的宽度比例，其余是相邻两根之间的缝。
    private static let bodyInset = 0.15

    var body: some View {
        let ticks = ChartGeometry.tickIndices(count: frame.bars.count, limit: tickLimit)
        Chart {
            candleContent
            emaContent
            selectionContent
        }
        .chartXScale(domain: 0...Double(max(frame.slots, 1)))
        .chartYScale(domain: frame.yDomain)
        .chartXAxis {
            // 横轴的字由覆盖层按每一格的实际位置自己摆；这里的标签只用来给覆盖层的字留出一行高度。
            AxisMarks(values: ticks.map { Double($0) + 0.5 }) { _ in
                AxisValueLabel(horizontalSpacing: 0, verticalSpacing: Self.axisGap) {
                    Text(verbatim: " ").font(.caption2).frame(height: axisBand)
                }
            }
        }
        .chartYAxis {
            // 价格在右边，和行情软件的习惯一致。
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 5)) { mark in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(Token.line.opacity(0.7))
                if let price = mark.as(Double.self) {
                    AxisValueLabel {
                        Text(BinanceFormat.price(price, decimals: 2))
                            .font(.caption2)
                            .monospacedDigit()
                            .foregroundStyle(.inkSoft)
                    }
                }
            }
        }
        .chartLegend(.hidden)
        .chartPlotStyle { plot in
            plot.onGeometryChange(for: CGFloat.self, of: { $0.size.width }, action: { plotWidth = $0 })
        }
        .chartOverlay { proxy in
            TimeAxisOverlay(
                proxy: proxy, labels: frame.labels, ticks: ticks, layout: .centered, band: axisBand,
                gap: Self.axisGap, pinsEnds: true, selection: $selection)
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

    @ChartContentBuilder private var selectionContent: some ChartContent {
        if let selection {
            RuleMark(x: .value("时间", Double(selection) + 0.5))
                .foregroundStyle(Token.shade.opacity(0.25))
                .lineStyle(StrokeStyle(lineWidth: 1))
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

    /// pan 是横向拖动：往右拖是看更早的（`offset` 变大）。只认横向为主的拖动，竖着划是在滚页面，图不抢；
    /// 一次拖动认定为横向之后一直算数，哪怕手指后来斜了。
    private var pan: HorizontalPan {
        HorizontalPan(
            onChange: { translation in
                if dragStart == nil { dragStart = offset }
                guard let start = dragStart, plotWidth > 0, frame.slots > 0 else { return }
                let slotWidth = plotWidth / CGFloat(frame.slots)
                onPan(start + Int((translation / slotWidth).rounded()))
            },
            onEnd: { dragStart = nil })
    }
}
