import OneBoxDesign
import SwiftUI

/// KlineSectionView 是行情卡里展开后的 K 线图一节：周期选择、两行读数、图（或一句说明）、读失败的原因、金叉死叉订阅。
/// 对应 Web 的 `MarketCard.vue` 里 `chartOpen` 之内的部分。
struct KlineSectionView: View {
    let chart: BinanceChartModel
    let cross: BinanceCrossModel

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .caption) private var plotHeight = BinanceKlineFrame.plotPoints

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            SegmentedChoice(
                label: BinanceMessages.klineIntervalLabel, options: BinanceKlineInterval.allCases,
                selection: Binding(get: { chart.interval }, set: { chart.choose($0) }), title: { $0.label },
                identifier: "binance.chart.interval")
            readouts
            plot
            if let failure = chart.failureText {
                Text(failure)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.warning)
                    .accessibilityIdentifier("binance.chart.failure")
            }
            if chart.canShowLatest {
                OneBoxButton(BinanceMessages.klineLatest, variant: .secondary, size: .small) { chart.showLatest() }
                    .accessibilityIdentifier("binance.chart.latest")
            }
            Divider()
            CrossToggleView(chart: chart, cross: cross)
        }
        // 每次展开读一次现在订阅的是哪个周期；收起时任务随视图一起取消。
        .task { await cross.load() }
    }

    // MARK: 读数

    /// readouts 是图上方的两行：第一行是某一根的时间与开高低收，第二行是三条均线在那一根上的值。
    /// 读数空着时仍占着行高：点选一动就换内容，行数变了图会被顶得上下跳。
    private var readouts: some View {
        let readout = chart.readout
        return VStack(alignment: .leading, spacing: Spacing.sm) {
            barText(readout?.bar ?? " ")
            averages(readout?.averages ?? BinanceKlineReadout.blankAverages)
        }
    }

    /// barText 是一根 K 线的时间与开高低收。平时占满两行（读数一换，下面的图不会被顶得上下跳）；
    /// 无障碍字号下几行不定，不预留，放开行数让字完整显示。
    @ViewBuilder private func barText(_ text: String) -> some View {
        let label = Text(text)
            .font(Typography.note)
            .monospacedDigit()
            .foregroundStyle(.inkSoft)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("binance.chart.bar")
        if typeSize.isAccessibilitySize {
            label
        } else {
            label.lineLimit(2, reservesSpace: true)
        }
    }

    /// averages 是三条均线的读数：一个周期一列，图例的色块和图上的线一样粗；无障碍字号下三列放不下，改成一行一条。
    @ViewBuilder private func averages(_ values: [BinanceKlineReadout.Average]) -> some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
            : AnyLayout(
                HStackLayout(alignment: .top, spacing: Spacing.md))
        layout {
            ForEach(values, id: \.line) { average in
                averageColumn(average)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func averageColumn(_ average: BinanceKlineReadout.Average) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack(spacing: Spacing.sm) {
                Capsule()
                    .fill(Self.swatch(of: average.line))
                    .frame(width: 14, height: average.line.width)
                    .accessibilityHidden(true)
                Text(average.line.name)
                    .font(Typography.caption)
                    .foregroundStyle(.inkSoft)
            }
            Text(average.text)
                .font(Typography.note)
                .monospacedDigit()
                .foregroundStyle(.ink)
        }
        // 名称与数值读在一起：旁白说「EMA(5)，612.31」。
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(average.line.name)
        .accessibilityValue(average.text)
        .accessibilityIdentifier("binance.chart.ema.\(average.line.period)")
    }

    private static func swatch(of line: BinanceEMALine) -> Color {
        switch line {
        case .fast: Token.emaFast
        case .mid: Token.emaMid
        case .slow: Token.emaSlow
        }
    }

    // MARK: 图

    /// plot 是图的位置：有 K 线就画图，没有就写一句话（或空着等第一次读取），高度与图一样，页面不会跳。
    @ViewBuilder private var plot: some View {
        let frame = chart.frame
        if let note = chart.note {
            Text(note)
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: plotHeight, maxHeight: plotHeight)
                .accessibilityIdentifier("binance.chart.note")
        } else if frame.bars.isEmpty {
            // 读失败、又没有读到过：原因写在图下面，这里只占着位置。
            Color.clear
                .frame(maxWidth: .infinity, minHeight: plotHeight, maxHeight: plotHeight)
                .accessibilityHidden(true)
        } else {
            CandleChartView(
                frame: frame,
                selection: Binding(
                    get: { chart.selectedOpenTime.flatMap { frame.slot(ofOpenTime: $0) } },
                    set: { chart.select(slot: $0) }),
                offset: chart.offset, onPan: { chart.pan(to: $0) }, summary: BinanceMessages.klineSummary,
                value: spoken(frame), identifier: "binance.chart")
        }
    }

    /// spoken 是读屏软件读的图的值：先说这一屏是哪一段，再说此刻点中（或最新）的那一根。
    private func spoken(_ frame: BinanceKlineFrame) -> String {
        var parts: [String] = []
        if let span = frame.span {
            parts.append(
                BinanceMessages.klineShowing(
                    from: BinanceKlineFormat.barTime(span.lowerBound, interval: chart.interval),
                    to: BinanceKlineFormat.barTime(span.upperBound, interval: chart.interval)))
        }
        if let bar = chart.readout?.bar { parts.append(bar) }
        return parts.joined(separator: "；")
    }
}
