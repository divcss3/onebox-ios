import OneBoxDesign
import SwiftUI

/// OrderCardView 是一张委托卡。
struct OrderCardView: View {
    let order: BinanceOrder
    let writesBlocked: Bool
    let busy: BinanceBusy?
    let onCancel: () -> Void

    var body: some View {
        OneBoxCard {
            VStack(alignment: .leading, spacing: Spacing.md) {
                HStack(alignment: .firstTextBaseline) {
                    Text(order.symbol)
                        .font(Typography.cardTitle)
                    Text(order.tag)
                        .font(Typography.caption)
                        .padding(.horizontal, Spacing.sm)
                        .padding(.vertical, Spacing.xs)
                        .background(order.side == .buy ? Token.rise.opacity(0.12) : Token.fall.opacity(0.12))
                        .foregroundStyle(order.side == .buy ? .rise : .fall)
                        .clipShape(Capsule())
                    Spacer()
                    Text(BinancePresentation.orderTime(order.time))
                        .font(Typography.caption)
                        .foregroundStyle(.inkSoft)
                }
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.md), count: 3),
                    spacing: Spacing.md
                ) {
                    cell(
                        BinanceMessages.orderPrice,
                        BinanceFormat.price(order.price, decimals: order.priceDecimals), accentPrice: true)
                    cell(
                        BinanceMessages.markLabel,
                        BinanceFormat.price(order.mark, decimals: order.priceDecimals))
                    cell(
                        BinanceMessages.orderQty,
                        BinancePresentation.orderQtyText(
                            qty: order.qty, filled: order.filled, decimals: order.qtyDecimals))
                }
                .padding(Spacing.md)
                .background(Token.shade.opacity(0.04))
                .clipShape(RoundedRectangle(cornerRadius: Radius.medium))
                OneBoxButton(BinanceMessages.cancelOrder, variant: .secondary, isLoading: busy == .cancel) {
                    onCancel()
                }
                .disabled(writesBlocked || busy != nil)
                .accessibilityIdentifier("binance.order.\(order.id).cancel")
            }
        }
        .accessibilityIdentifier("binance.order.\(order.id)")
    }

    private func cell(_ title: String, _ value: String, accentPrice: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(title).font(Typography.caption).foregroundStyle(.inkSoft)
            Text(value)
                .font(Typography.rowDetail.weight(.semibold))
                .foregroundStyle(accentPrice ? Token.link : Token.ink)
        }
    }
}
