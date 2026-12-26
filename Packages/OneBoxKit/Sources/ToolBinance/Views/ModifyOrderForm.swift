import OneBoxCore
import OneBoxDesign
import SwiftUI

/// ModifyOrderDraft 是委托卡内联改价或改数量的表单草稿。
@MainActor @Observable
final class ModifyOrderDraft: Identifiable {
    /// id 区分每一次打开的表单，便于外层认出「还是刚才那一份」。
    nonisolated let id = UUID()
    let order: BinanceOrder
    let field: BinanceOrderEditField
    let maxQty: Double?
    var last: Double?
    var value: String
    var failure = ""

    init(order: BinanceOrder, field: BinanceOrderEditField, maxQty: Double?) {
        self.order = order
        self.field = field
        self.maxQty = maxQty
        last = order.last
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

    /// update 只跟上页面轮询到的最新价，不覆盖用户已经输入的委托价格或数量。
    func update(last: Double?) {
        self.last = last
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

/// ModifyOrderForm 是委托卡内联的改单表单：字段标题旁显示最新价，点读数展开或收起，没有弹窗和取消按钮。
struct ModifyOrderForm: View {
    @Bindable var draft: ModifyOrderDraft
    let busy: Bool
    let writesBlocked: Bool
    let onSubmit: @MainActor @Sendable () -> Void

    private var lastText: String {
        draft.last.map { BinanceFormat.price($0, decimals: draft.order.priceDecimals) } ?? Format.noFigure
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                Text(draft.label)
                    .font(Typography.rowDetail.weight(.medium))
                    .foregroundStyle(.ink)
                Text(BinanceMessages.lastLabel)
                    .font(Typography.caption)
                    .foregroundStyle(.inkSoft)
                Text(verbatim: lastText)
                    .font(Typography.caption.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(.ink)
                    .accessibilityIdentifier("binance.modify.last")
                Spacer(minLength: 0)
            }
            OneBoxTextField(
                draft.label, text: $draft.value,
                error: draft.failure.isEmpty ? nil : draft.failure, keyboard: .decimalPad,
                showsLabel: false, identifier: "binance.modify.value"
            )
            .disabled(busy || writesBlocked)
            OneBoxButton(
                BinanceMessages.saveEdit, variant: .primary, isLoading: busy, fullWidth: true,
                action: onSubmit
            )
            .disabled(busy || writesBlocked)
            .accessibilityIdentifier("binance.modify.submit")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("binance.modify.form")
        .onChange(of: draft.value) { _, _ in draft.failure = "" }
    }
}
