import OneBoxDesign
import SwiftUI

/// MarketCardView 是行情卡：合约名、最新价，数据中断时多一行说明；
/// 最下面是默认折叠的「K 线图」，展开才读 K 线，收起就停（图会一直轮询，所以收起时要把它从视图里拿掉，折叠行做的正是这个）。
struct MarketCardView: View {
    let presentation: BinanceMarketPresentation
    let chart: BinanceChartModel
    let cross: BinanceCrossModel

    var body: some View {
        OneBoxCard {
            VStack(alignment: .leading, spacing: Spacing.md) {
                Text(presentation.symbol)
                    .font(Typography.cardTitle)
                    .foregroundStyle(.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("binance.market.symbol")
                if let last = presentation.last {
                    Text(last)
                        .font(Typography.display)
                        .foregroundStyle(.ink)
                        // 价格不能折行：缩一点也要放在一行里。
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .accessibilityIdentifier("binance.market.last")
                } else {
                    Text(BinanceMessages.noQuote)
                        .foregroundStyle(.inkSoft)
                        .accessibilityIdentifier("binance.market.noQuote")
                }
                if presentation.isStale {
                    Text(BinanceMessages.staleQuote)
                        .font(Typography.rowDetail)
                        .foregroundStyle(.warning)
                        .accessibilityIdentifier("binance.market.stale")
                }
                Divider()
                DisclosureSection(
                    identifier: "binance.chart",
                    isExpanded: Binding(get: { chart.isOpen }, set: { chart.setOpen($0) })
                ) { _ in
                    Text(BinanceMessages.klineTitle)
                        .font(Typography.rowTitle)
                        .foregroundStyle(.ink)
                        .accessibilityAddTraits(.isHeader)
                } content: {
                    KlineSectionView(chart: chart, cross: cross)
                }
            }
        }
    }
}
