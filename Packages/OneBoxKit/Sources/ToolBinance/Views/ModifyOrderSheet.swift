import OneBoxDesign
import SwiftUI

/// ModifyOrderDraft 是修改委托价格或数量的表单草稿。
@MainActor @Observable
final class ModifyOrderDraft: Identifiable {
    /// id 区分每一次打开的表单，弹层靠它认出「还是刚才那一份」。
    nonisolated let id = UUID()
    let order: BinanceOrder
    let field: BinanceOrderEditField
    let maxQty: Double?
    var value: String
    var failure = ""

    init(order: BinanceOrder, field: BinanceOrderEditField, maxQty: Double?) {
        self.order = order
        self.field = field
        self.maxQty = maxQty
        value =
            field == .price
            ? BinanceFormat.price(order.price, decimals: order.priceDecimals)
            : BinanceFormat.qty(order.qty, decimals: order.qtyDecimals)
    }

    var title: String {
        field == .price ? BinanceMessages.editOrderPrice : BinanceMessages.editOrderQty
    }

    var label: String {
        field == .price ? BinanceMessages.orderPrice : BinanceMessages.orderQty
    }

    func body() -> BinanceModifyOrderRequest? {
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let error =
            field == .price
            ? BinanceOrderEdit.validatePrice(text, decimals: order.priceDecimals)
            : BinanceOrderEdit.validateQty(text, decimals: order.qtyDecimals, maxQty: maxQty)
        if !error.isEmpty {
            failure = error
            return nil
        }
        failure = ""
        let price =
            field == .price ? text : BinanceFormat.price(order.price, decimals: order.priceDecimals)
        let qty =
            field == .qty ? text : BinanceFormat.qty(order.qty, decimals: order.qtyDecimals)
        return BinanceModifyOrderRequest(symbol: order.symbol, id: order.id, price: price, qty: qty)
    }
}

/// ModifyOrderSheet 是修改一张委托的价格或数量的弹层。
struct ModifyOrderSheet: View {
    @Bindable var draft: ModifyOrderDraft
    let busy: Bool
    let onCancel: () -> Void
    let onSubmit: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    if !draft.failure.isEmpty {
                        Text(draft.failure)
                            .font(Typography.rowDetail)
                            .foregroundStyle(.danger)
                            .accessibilityIdentifier("binance.modify.error")
                    }
                    OneBoxTextField(
                        draft.label, text: $draft.value, keyboard: .decimalPad,
                        identifier: "binance.modify.value")
                    HStack(spacing: Spacing.md) {
                        OneBoxButton(BinanceMessages.cancel, variant: .secondary, fullWidth: true, action: onCancel)
                            .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                        OneBoxButton(
                            BinanceMessages.saveEdit, variant: .primary, isLoading: busy, fullWidth: true,
                            action: onSubmit
                        )
                        .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                        .disabled(busy)
                        .accessibilityIdentifier("binance.modify.submit")
                    }
                }
                .padding(Spacing.lg)
            }
            .background(Token.canvas)
            .navigationTitle(draft.title)
            .navigationBarTitleDisplayMode(.inline)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("binance.modify.sheet")
        .sheetDetents()
        .onChange(of: draft.value) { _, _ in draft.failure = "" }
    }
}
