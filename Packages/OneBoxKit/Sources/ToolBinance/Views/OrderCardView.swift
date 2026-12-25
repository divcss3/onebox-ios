import OneBoxDesign
import SwiftUI

/// OrderCardView 是一张委托卡：折叠时显示合约、标签、时间与委托进度条，点卡片展开详情，
/// 详情里放委托价格数量（普通限价单可点开修改）与撤单按钮。
struct OrderCardView: View {
    let order: BinanceOrder
    let writesBlocked: Bool
    let busy: BinanceBusy?
    let detailsOpen: Bool
    let onToggleDetails: () -> Void
    let onCancel: () -> Void
    let onEdit: (BinanceOrderEditField) -> Void

    private var tagTone: BinanceTone {
        order.side == .buy ? .rise : .fall
    }

    private var gauge: BinanceGauge { BinanceGauge.make(order: order) }

    private var toggleActionName: String {
        detailsOpen ? BinanceMessages.collapseDetails : BinanceMessages.expandDetails
    }

    var body: some View {
        OneBoxCard(padded: false) {
            VStack(alignment: .leading, spacing: 0) {
                summary
                if detailsOpen {
                    details
                }
            }
        }
        // 卡片要是一个容器：不然这个标识会落到每个没有自己标识的子元素上，卡片里的按钮就按不到了。
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("binance.order.\(order.id)")
        .accessibilityAction(named: Text(toggleActionName)) { onToggleDetails() }
    }

    /// summary 是折叠时看到的整块：合约、标签、时间与进度条，点它展开或收起详情。
    private var summary: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            header
            GaugeBarView(gauge: gauge, label: BinanceMessages.orderGaugeLabel)
                .accessibilityIdentifier("binance.order.\(order.id).gauge")
        }
        .padding(Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture { onToggleDetails() }
    }

    /// details 是展开后的委托价格、数量（普通限价单可点开修改）与撤单按钮。
    private var details: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            OrderCardMetrics(
                order: order, editable: BinanceOrderEdit.isEditable(order),
                canEdit: !writesBlocked && busy == nil, onEdit: onEdit)
            OneBoxButton(BinanceMessages.cancelOrder, variant: .secondary, isLoading: busy == .cancel) {
                onCancel()
            }
            .disabled(writesBlocked || busy != nil)
            .accessibilityIdentifier("binance.order.\(order.id).cancel")
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.bottom, Spacing.lg)
    }

    /// header 是合约、标签与时间一行。
    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                Text(BinanceFormat.pairName(order.symbol))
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
            Spacer(minLength: Spacing.sm)
            Text(BinancePresentation.orderTime(order.time))
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
        }
    }
}

/// OrderCardMetrics 是展开后的两列读数区；普通限价单的价格与数量可点开修改。
private struct OrderCardMetrics: View {
    let order: BinanceOrder
    let editable: Bool
    let canEdit: Bool
    let onEdit: (BinanceOrderEditField) -> Void

    var body: some View {
        metricsGrid
            .padding(Spacing.md)
            .background(Token.shade.opacity(0.04))
            .clipShape(RoundedRectangle(cornerRadius: Radius.control))
    }

    private var metricsGrid: some View {
        LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.md), count: 2),
            spacing: Spacing.md
        ) {
            priceMetric
            qtyMetric
        }
    }

    @ViewBuilder private var priceMetric: some View {
        if editable {
            editMetric(
                BinanceMessages.orderPrice, BinanceFormat.price(order.price, decimals: order.priceDecimals),
                accent: true, id: "binance.order.\(order.id).editPrice", field: .price)
        } else {
            metric(
                BinanceMessages.orderPrice,
                BinanceFormat.price(order.price, decimals: order.priceDecimals), accent: true)
        }
    }

    @ViewBuilder private var qtyMetric: some View {
        if editable {
            editMetric(
                BinanceMessages.orderQty,
                BinancePresentation.orderQtyText(
                    qty: order.qty, filled: order.filled, decimals: order.qtyDecimals),
                accent: false, id: "binance.order.\(order.id).editQty", field: .qty)
        } else {
            metric(
                BinanceMessages.orderQty,
                BinancePresentation.orderQtyText(
                    qty: order.qty, filled: order.filled, decimals: order.qtyDecimals))
        }
    }

    private func editMetric(
        _ title: String, _ value: String, accent: Bool, id: String, field: BinanceOrderEditField
    ) -> some View {
        Button {
            onEdit(field)
        } label: {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                HStack(spacing: Spacing.xs) {
                    Text(title).font(Typography.rowDetail).foregroundStyle(.inkSoft)
                    Image(systemName: "chevron.down")
                        .font(Typography.caption.weight(.medium))
                        .foregroundStyle(.inkSoft)
                }
                Text(value)
                    .font(Typography.rowTitle.weight(.medium))
                    .foregroundStyle(accent ? Token.link : Token.ink)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!canEdit)
        .opacity(canEdit ? 1 : 0.6)
        .accessibilityIdentifier(id)
    }

    private func metric(_ title: String, _ value: String, accent: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(title).font(Typography.rowDetail).foregroundStyle(.inkSoft)
            Text(value)
                .font(Typography.rowTitle.weight(.medium))
                .foregroundStyle(accent ? Token.link : Token.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
