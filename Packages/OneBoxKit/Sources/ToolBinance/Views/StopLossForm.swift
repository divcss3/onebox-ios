import OneBoxCore
import OneBoxDesign
import SwiftUI

/// StopLossDraft 是设置止损参考价的表单草稿：只能填亏损金额（负数，留空清除），按开仓均价与数量折算成价。
@MainActor @Observable
final class StopLossDraft {
    let symbol: String
    let side: BinanceSide
    var entry: Double
    var qty: Double
    let priceDecimals: Int
    var amountText: String
    var failure = ""

    init(position: BinancePosition) {
        symbol = position.symbol
        side = position.side
        entry = position.entry
        qty = position.qty
        priceDecimals = position.priceDecimals
        amountText = BinanceStopLoss.inputText(position.stopLossAmount)
    }

    /// update 只跟上页面轮询到的开仓均价与持仓数量，用来重算预览，不覆盖已经输入的亏损金额。
    func update(entry: Double, qty: Double) {
        self.entry = entry
        self.qty = qty
    }

    var validation: BinanceStopLoss.Validation { BinanceStopLoss.validate(amountText) }

    var previewPrice: Double? {
        let current = validation
        guard current.error.isEmpty, let amount = current.amount, amount < 0 else { return nil }
        return BinanceStopLoss.price(
            side: side, qty: qty, entry: entry, decimals: priceDecimals, lossAmount: amount)
    }

    var previewText: String {
        guard let price = previewPrice else { return Format.noFigure }
        return BinanceFormat.price(price, decimals: priceDecimals)
    }

    /// errorText 是输入框下即时显示的错误：格式、正负、小数位或亏损过大。
    var errorText: String {
        let current = validation
        if !current.error.isEmpty { return current.error }
        if let amount = current.amount, amount < 0, previewPrice == nil { return BinanceMessages.stopLossTooLarge }
        return ""
    }

    func body() -> BinanceStopLossRequest? {
        let current = validation
        guard current.error.isEmpty else { return nil }
        if let amount = current.amount, amount < 0, previewPrice == nil { return nil }
        failure = ""
        return BinanceStopLossRequest(symbol: symbol, side: side, lossAmount: current.amount ?? 0)
    }
}

/// StopLossForm 是持仓详情里设置止损参考价的内联表单。
struct StopLossForm: View {
    @Bindable var draft: StopLossDraft
    let busy: Bool
    let writesBlocked: Bool
    let onSubmit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                Text(BinanceMessages.stopLossLabel)
                    .font(Typography.caption)
                    .foregroundStyle(.inkSoft)
                Spacer(minLength: Spacing.md)
                Text(verbatim: draft.previewText)
                    .font(Typography.rowDetail.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.ink)
                    .accessibilityIdentifier("binance.stopLoss.preview")
            }
            .padding(.horizontal, Spacing.md)
            .padding(.vertical, Spacing.sm)
            .background(Token.shade.opacity(0.04))
            .clipShape(RoundedRectangle(cornerRadius: Radius.control))
            OneBoxTextField(
                BinanceMessages.lossAmountLabel, text: $draft.amountText,
                error: draft.errorText.isEmpty ? nil : draft.errorText,
                keyboard: .numbersAndPunctuation, identifier: "binance.stopLoss.amount",
                suffix: {
                    Text(verbatim: "$")
                        .font(Typography.caption)
                        .foregroundStyle(.inkSoft)
                }
            )
            .disabled(busy)
            Text(BinanceMessages.stopLossHint)
                .font(Typography.caption)
                .foregroundStyle(.inkSoft)
            if !draft.failure.isEmpty {
                Text(draft.failure)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.danger)
                    .accessibilityIdentifier("binance.stopLoss.error")
            }
            OneBoxButton(
                BinanceMessages.saveStopLoss, variant: .primary, isLoading: busy, fullWidth: true,
                action: onSubmit
            )
            .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
            .disabled(busy || writesBlocked)
            .accessibilityIdentifier("binance.stopLoss.submit")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("binance.stopLoss.form")
        .onChange(of: draft.amountText) { _, _ in draft.failure = "" }
    }
}
