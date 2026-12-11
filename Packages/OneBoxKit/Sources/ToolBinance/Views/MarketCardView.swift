import OneBoxDesign
import SwiftUI

/// MarketCardView 是行情卡：合约名与「永续合约 · 双向持仓 · 全仓 5 倍」一行、最新价、账户余额，数据中断时多一行说明；
/// 最下面是默认折叠的「K 线图」，展开才读 K 线，收起就停（图会一直轮询，所以收起时要把它从视图里拿掉，折叠行做的正是这个）。
struct MarketCardView: View {
    let presentation: BinanceMarketPresentation
    let chart: BinanceChartModel
    let cross: BinanceCrossModel

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        OneBoxCard {
            VStack(alignment: .leading, spacing: Spacing.md) {
                header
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
                if let account = presentation.account {
                    Text(account)
                        .font(Typography.rowDetail)
                        .monospacedDigit()
                        .foregroundStyle(.inkSoft)
                        .accessibilityIdentifier("binance.market.account")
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

    @ViewBuilder private var header: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                symbol
                contract
            }
        } else {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.lg) {
                symbol
                Spacer(minLength: Spacing.sm)
                contract
            }
        }
    }

    private var symbol: some View {
        Text(presentation.symbol)
            .font(Typography.cardTitle)
            .foregroundStyle(.ink)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("binance.market.symbol")
    }

    private var contract: some View {
        Text(presentation.contract)
            .font(Typography.note)
            .foregroundStyle(.inkSoft)
            // 手机上与合约名同一行、靠右；字号放大后另起一行，跟着合约名靠左。
            .multilineTextAlignment(dynamicTypeSize.isAccessibilitySize ? .leading : .trailing)
            .accessibilityIdentifier("binance.market.contract")
    }
}
