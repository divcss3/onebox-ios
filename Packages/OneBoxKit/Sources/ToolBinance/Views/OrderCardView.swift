import OneBoxDesign
import SwiftUI

/// OrderCardView 是一张委托卡。
struct OrderCardView: View {
    @Environment(\.dynamicTypeSize) private var typeSize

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
                OrderCardMetrics(order: order)
                OneBoxButton(BinanceMessages.cancelOrder, variant: .secondary, isLoading: busy == .cancel) {
                    onCancel()
                }
                .disabled(writesBlocked || busy != nil)
                .accessibilityIdentifier("binance.order.\(order.id).cancel")
            }
        }
        // 卡片要是一个容器：不然这个标识会落到每个没有自己标识的子元素上，卡片里的按钮就按不到了。
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("binance.order.\(order.id)")
    }

    /// 辅助功能字号下合约、标签与时间放不进一行，时间换到下一行。
    private var header: some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.sm))
        return layout {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                Text(order.symbol)
                    .font(Typography.cardTitle)
                    .lineLimit(1)
                Text(order.tag)
                    .font(Typography.caption)
                    .lineLimit(1)
                    .padding(.horizontal, Spacing.sm)
                    .padding(.vertical, Spacing.xs)
                    .background(tagTone.chipBackground)
                    .foregroundStyle(tagTone.color)
                    .clipShape(Capsule())
            }
            if !typeSize.isAccessibilitySize { Spacer(minLength: Spacing.sm) }
            Text(BinancePresentation.orderTime(order.time))
                .font(Typography.caption)
                .foregroundStyle(.inkSoft)
        }
    }
}

/// OrderCardMetrics 是委托卡中间的三列读数区。
private struct OrderCardMetrics: View {
    @Environment(\.dynamicTypeSize) private var typeSize

    let order: BinanceOrder

    var body: some View {
        metricsGrid
            .padding(Spacing.md)
            .background(Token.shade.opacity(0.04))
            .clipShape(RoundedRectangle(cornerRadius: Radius.control))
    }

    private var metricsGrid: some View {
        LazyVGrid(
            columns: Array(
                repeating: GridItem(.flexible(), spacing: Spacing.md), count: typeSize.isAccessibilitySize ? 1 : 3),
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
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
