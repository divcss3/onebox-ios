import OneBoxCore
import OneBoxDesign
import SwiftUI

/// StopLossDraft 是设置止损参考价的表单草稿：只能填亏损金额（负数，留空清除），按开仓均价与数量折算成价。
@MainActor @Observable
final class StopLossDraft: Identifiable {
    /// id 区分每一次打开的表单，弹层靠它认出「还是刚才那一份」。
    nonisolated let id = UUID()
    let symbol: String
    let side: BinanceSide
    let entry: Double
    let qty: Double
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

/// StopLossSheet 是设置止损参考价的弹层。
struct StopLossSheet: View {
    @Bindable var draft: StopLossDraft
    let busy: Bool
    let onCancel: () -> Void
    let onSubmit: () -> Void

    private var title: String {
        BinanceMessages.stopLossTitle(BinanceFormat.pairName(draft.symbol))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.lg) {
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
                        })
                    Text(BinanceMessages.stopLossHint)
                        .font(Typography.caption)
                        .foregroundStyle(.inkSoft)
                    if !draft.failure.isEmpty {
                        Text(draft.failure)
                            .font(Typography.rowDetail)
                            .foregroundStyle(.danger)
                            .accessibilityIdentifier("binance.stopLoss.error")
                    }
                    HStack(spacing: Spacing.md) {
                        OneBoxButton(BinanceMessages.cancel, variant: .secondary, fullWidth: true, action: onCancel)
                            .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                        OneBoxButton(
                            BinanceMessages.saveStopLoss, variant: .primary, isLoading: busy, fullWidth: true,
                            action: onSubmit
                        )
                        .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                        .disabled(busy)
                        .accessibilityIdentifier("binance.stopLoss.submit")
                    }
                }
                .padding(Spacing.lg)
            }
            .background(Token.canvas)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("binance.stopLoss.sheet")
        .sheetDetents()
        .onChange(of: draft.amountText) { _, _ in draft.failure = "" }
    }
}
