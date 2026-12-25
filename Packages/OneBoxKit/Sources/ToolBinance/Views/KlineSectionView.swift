import OneBoxDesign
import SwiftUI

/// KlineSectionView 是下单弹层里的 K 线图一节：周期选择、图（或一句说明）、读失败的原因、金叉死叉订阅。
/// 对应 Web 的 `OrderDialog.vue` 里的 K 线部分；均线的字母与数值不再写在图上，三条线仍画在图里。
struct KlineSectionView: View {
    let chart: BinanceChartModel
    let cross: BinanceCrossModel

    @ScaledMetric(relativeTo: .caption) private var plotHeight = BinanceKlineFrame.plotPoints

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            SegmentedChoice(
                label: BinanceMessages.klineIntervalLabel, options: BinanceKlineInterval.pickerChoices,
                selection: Binding(get: { chart.interval }, set: { chart.choose($0) }), title: { $0.label },
                identifier: "binance.chart.interval")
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
                interval: chart.interval,
                selection: chart.selectedOpenTime.flatMap { frame.slot(ofOpenTime: $0) },
                crosshairPrice: chart.crosshairPrice,
                offset: chart.offset,
                onCrosshair: { slot, price in chart.placeCrosshair(slot: slot, price: price) },
                onHoldBegan: { chart.beginCrosshairHold() },
                onHoldEnded: { chart.endCrosshairHold() },
                onHoldCancelled: { chart.cancelCrosshairHold() },
                onPan: { chart.pan(to: $0) }, summary: BinanceMessages.klineSummary,
                value: spoken(frame), identifier: "binance.chart")
        }
    }

    /// spoken 是读屏软件读的图的值：先说这一屏是哪一段，再说此刻点中（或最新）的那一根与水平线价格。
    private func spoken(_ frame: BinanceKlineFrame) -> String {
        var parts: [String] = []
        if let span = frame.span {
            parts.append(
                BinanceMessages.klineShowing(
                    from: BinanceKlineFormat.barTime(span.lowerBound, interval: chart.interval),
                    to: BinanceKlineFormat.barTime(span.upperBound, interval: chart.interval)))
        }
        if let bar = chart.readout?.bar { parts.append(bar) }
        if let price = chart.crosshairPrice, let selected = chart.selectedOpenTime,
            frame.slot(ofOpenTime: selected) != nil
        {
            parts.append(BinanceMessages.klineCrosshairPrice(BinanceKlineFormat.axisPrice(price)))
        }
        return parts.joined(separator: "；")
    }
}
