import OneBoxCore
import OneBoxDesign
import SwiftUI

/// ManualCloseDraft 是手动挂单平仓弹层的表单草稿。
@MainActor @Observable
final class ManualCloseDraft: Identifiable {
    /// id 区分每一次打开的表单，弹层靠它认出「还是刚才那一份」。
    nonisolated let id = UUID()
    let symbol: String
    let side: BinanceSide
    let priceDecimals: Int
    let qtyDecimals: Int
    var last: Double?
    var maxQty: Double
    var priceText: String
    var qtyText: String
    var failure = ""

    init(position: BinancePosition) {
        symbol = position.symbol
        side = position.side
        priceDecimals = position.priceDecimals
        qtyDecimals = position.qtyDecimals
        last = position.last
        maxQty = position.qty
        priceText =
            position.closePrice > 0
            ? BinanceFormat.price(position.closePrice, decimals: position.priceDecimals)
            : BinanceFormat.price(position.last ?? position.mark, decimals: position.priceDecimals)
        qtyText = BinanceFormat.qty(position.qty, decimals: position.qtyDecimals)
    }

    var resetKey: AnyHashable { "\(symbol)|\(side.rawValue)|\(priceText)|\(qtyText)" }

    /// update 只跟上页面轮询到的最新价与持仓上限，不覆盖用户已经输入的委托价格与数量。
    func update(last: Double?, maxQty: Double) {
        self.last = last
        self.maxQty = maxQty
    }

    func body() -> BinanceCloseLimitRequest? {
        let price = priceText.trimmingCharacters(in: .whitespacesAndNewlines)
        let qty = qtyText.trimmingCharacters(in: .whitespacesAndNewlines)
        let priceError = BinanceOrderEdit.validatePrice(price, decimals: priceDecimals)
        if !priceError.isEmpty {
            failure = priceError
            return nil
        }
        let qtyError = BinanceOrderEdit.validateQty(qty, decimals: qtyDecimals, maxQty: maxQty)
        if !qtyError.isEmpty {
            failure = qtyError
            return nil
        }
        failure = ""
        return BinanceCloseLimitRequest(symbol: symbol, side: side, price: price, qty: qty)
    }
}

/// ManualCloseSheet 是填价格与数量挂 Maker 限价平仓单的弹层。
struct ManualCloseSheet: View {
    @Bindable var draft: ManualCloseDraft
    let busy: Bool
    let onCancel: () -> Void
    let onSubmit: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    Text(BinanceMessages.manualCloseHint)
                        .font(Typography.caption)
                        .foregroundStyle(.inkSoft)
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                        Text(BinanceMessages.lastLabel)
                            .font(Typography.caption)
                            .foregroundStyle(.inkSoft)
                        Spacer(minLength: Spacing.md)
                        Text(
                            verbatim: draft.last.map { BinanceFormat.price($0, decimals: draft.priceDecimals) }
                                ?? Format.noFigure
                        )
                        .font(Typography.rowDetail.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(.ink)
                        .accessibilityIdentifier("binance.manualClose.last")
                    }
                    .padding(.horizontal, Spacing.md)
                    .padding(.vertical, Spacing.sm)
                    .background(Token.shade.opacity(0.04))
                    .clipShape(RoundedRectangle(cornerRadius: Radius.control))
                    if !draft.failure.isEmpty {
                        Text(draft.failure)
                            .font(Typography.rowDetail)
                            .foregroundStyle(.danger)
                            .accessibilityIdentifier("binance.manualClose.error")
                    }
                    OneBoxTextField(
                        BinanceMessages.orderPrice, text: $draft.priceText, keyboard: .decimalPad,
                        identifier: "binance.manualClose.price")
                    OneBoxTextField(
                        BinanceMessages.orderQty, text: $draft.qtyText, keyboard: .decimalPad,
                        identifier: "binance.manualClose.qty")
                    HStack(spacing: Spacing.md) {
                        OneBoxButton(BinanceMessages.cancel, variant: .secondary, fullWidth: true, action: onCancel)
                            .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                        TwoStepButton(
                            BinanceMessages.manualCloseAction, confirmTitle: BinanceMessages.confirmManualClose,
                            variant: .primary, isLoading: busy, resetKey: draft.resetKey, action: onSubmit
                        )
                        .disabled(busy)
                        .accessibilityIdentifier("binance.manualClose.submit")
                    }
                }
                .padding(Spacing.lg)
            }
            .background(Token.canvas)
            .navigationTitle(BinanceMessages.manualCloseTitle(BinanceFormat.pairName(draft.symbol)))
            .navigationBarTitleDisplayMode(.inline)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("binance.manualClose.sheet")
        .sheetDetents()
        .onChange(of: draft.priceText) { _, _ in draft.failure = "" }
        .onChange(of: draft.qtyText) { _, _ in draft.failure = "" }
    }
}
