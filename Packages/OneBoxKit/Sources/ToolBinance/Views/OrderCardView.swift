import OneBoxDesign
import SwiftUI

/// OrderCardView 是一张委托卡：合约、标签、撤单按钮、委托进度与两列读数常显；
/// 普通限价单点委托价格或数量在该卡内展开改单表单，再点收起。
struct OrderCardView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let order: BinanceOrder
    let writesBlocked: Bool
    let busy: BinanceBusy?
    let activeForm: BinanceOrderEditField?
    let modifyDraft: ModifyOrderDraft?
    let onCancel: @MainActor @Sendable () -> Void
    let onToggleForm: @MainActor @Sendable (BinanceOrderEditField) -> Void
    let onSubmit: @MainActor @Sendable () -> Void

    static func formAnchorID(_ id: String) -> String { "binance.order.\(id).formAnchor" }

    private var tagTone: BinanceTone {
        order.side == .buy ? .rise : .fall
    }

    private var gauge: BinanceGauge { BinanceGauge.make(order: order) }

    var body: some View {
        OneBoxCard(padded: false) {
            VStack(alignment: .leading, spacing: Spacing.md) {
                header
                GaugeBarView(gauge: gauge, label: BinanceMessages.orderGaugeLabel)
                    .accessibilityIdentifier("binance.order.\(order.id).gauge")
                OrderCardMetrics(
                    order: order, editable: BinanceOrderEdit.isEditable(order),
                    canEdit: !writesBlocked && busy == nil,
                    activeField: activeForm, onToggle: onToggleForm)
                if activeForm != nil, let modifyDraft {
                    Rectangle()
                        .fill(Token.shade.opacity(0.08))
                        .frame(height: 1)
                    ModifyOrderForm(
                        draft: modifyDraft, busy: busy == .modify, writesBlocked: writesBlocked,
                        onSubmit: onSubmit
                    )
                    .id(Self.formAnchorID(order.id))
                }
            }
            .padding(Spacing.lg)
        }
        // 卡片要是一个容器：不然这个标识会落到每个没有自己标识的子元素上，卡片里的按钮就按不到了。
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("binance.order.\(order.id)")
    }

    /// header 是合约、标签与右上角的撤单按钮一行。
    private var header: some View {
        HStack(alignment: .center, spacing: Spacing.sm) {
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
            cancelButton
        }
    }

    /// cancelButton 是标题行右上角的小号文字按钮，不撑成整块胶囊。
    private var cancelButton: some View {
        Button {
            onCancel()
        } label: {
            Group {
                if busy == .cancel {
                    Image(systemName: "progress.indicator")
                        .symbolEffect(.variableColor.iterative, isActive: !reduceMotion)
                } else {
                    Text(BinanceMessages.cancelOrder)
                        .font(Typography.rowDetail.weight(.medium))
                }
            }
            .foregroundStyle(Token.link)
            .padding(.horizontal, Spacing.sm)
            .padding(.vertical, Spacing.xs)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(writesBlocked || busy != nil)
        .opacity(writesBlocked || busy != nil ? 0.5 : 1)
        .accessibilityIdentifier("binance.order.\(order.id).cancel")
    }
}

/// OrderCardMetrics 是两列读数区；普通限价单的价格与数量可点开或收起内联改单表单。
private struct OrderCardMetrics: View {
    let order: BinanceOrder
    let editable: Bool
    let canEdit: Bool
    let activeField: BinanceOrderEditField?
    let onToggle: @MainActor @Sendable (BinanceOrderEditField) -> Void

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
        metric(
            BinanceMessages.orderPrice, BinanceFormat.price(order.price, decimals: order.priceDecimals),
            field: .price, identifier: "binance.order.\(order.id).editPrice", accent: true)
    }

    @ViewBuilder private var qtyMetric: some View {
        metric(
            BinanceMessages.orderQty,
            BinancePresentation.orderQtyText(qty: order.qty, filled: order.filled, decimals: order.qtyDecimals),
            field: .qty, identifier: "binance.order.\(order.id).editQty", accent: false)
    }

    @ViewBuilder private func metric(
        _ title: String, _ value: String, field: BinanceOrderEditField, identifier: String, accent: Bool
    ) -> some View {
        if editable {
            let active = activeField == field
            let enabled = active || canEdit
            Button {
                onToggle(field)
            } label: {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    HStack(spacing: Spacing.xs) {
                        Text(title).font(Typography.rowDetail).foregroundStyle(.inkSoft)
                        Image(systemName: "chevron.down")
                            .font(Typography.caption.weight(.medium))
                            .foregroundStyle(.inkSoft)
                            .rotationEffect(.degrees(active ? 180 : 0))
                    }
                    Text(value)
                        .font(Typography.rowTitle.weight(.medium))
                        .foregroundStyle(accent ? Token.link : Token.ink)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!enabled)
            .opacity(enabled ? 1 : 0.6)
            .accessibilityIdentifier(identifier)
        } else {
            metric(title, value, accent: accent)
        }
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
