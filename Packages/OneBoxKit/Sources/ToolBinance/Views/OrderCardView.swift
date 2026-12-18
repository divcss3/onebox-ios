import OneBoxDesign
import SwiftUI

/// OrderCardView 是一张委托卡。
struct OrderCardView: View {
    let order: BinanceOrder
    let writesBlocked: Bool
    let busy: BinanceBusy?
    let onCancel: () -> Void

    private var tagTone: BinanceTone {
        order.side == .buy ? .rise : .fall
    }

    var body: some View {
        OneBoxCard {
            VStack(alignment: .leading, spacing: Spacing.md) {
                header
                metrics
                OneBoxButton(BinanceMessages.cancelOrder, variant: .secondary, isLoading: busy == .cancel) {
                    onCancel()
                }
                .disabled(writesBlocked || busy != nil)
                .accessibilityIdentifier("binance.order.\(order.id).cancel")
            }
        }
        .accessibilityIdentifier("binance.order.\(order.id)")
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(order.symbol)
                .font(Typography.cardTitle)
            Text(order.tag)
                .font(Typography.caption)
                .padding(.horizontal, Spacing.sm)
                .padding(.vertical, Spacing.xs)
                .background(tagTone.chipBackground)
                .foregroundStyle(tagTone.color)
                .clipShape(Capsule())
            Spacer()
            Text(BinancePresentation.orderTime(order.time))
                .font(Typography.caption)
                .foregroundStyle(.inkSoft)
        }
    }

    private var metrics: some View {
        OrderCardMetrics(order: order)
    }

}

/// OrderCardMetrics 是委托卡中间的三列读数区。
private struct OrderCardMetrics: View {
    let order: BinanceOrder

    var body: some View {
        metricsGrid
            .padding(Spacing.md)
            .background(Token.shade.opacity(0.04))
            .clipShape(RoundedRectangle(cornerRadius: Radius.control))
    }

    private var metricsGrid: some View {
        LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.md), count: 3),
            spacing: Spacing.md
        ) {
            metric(
                BinanceMessages.orderPrice,
                BinanceFormat.price(order.price, decimals: order.priceDecimals), accent: true)
            metric(
                BinanceMessages.markLabel,
                BinanceFormat.price(order.mark, decimals: order.priceDecimals))
            metric(
                BinanceMessages.orderQty,
                BinancePresentation.orderQtyText(
                    qty: order.qty, filled: order.filled, decimals: order.qtyDecimals))
        }
    }

    private func metric(_ title: String, _ value: String, accent: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(title).font(Typography.caption).foregroundStyle(.inkSoft)
            Text(value)
                .font(Typography.rowDetail.weight(.semibold))
                .foregroundStyle(accent ? Token.link : Token.ink)
        }
    }
}
