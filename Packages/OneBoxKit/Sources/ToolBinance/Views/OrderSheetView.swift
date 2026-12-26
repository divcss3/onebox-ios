import OneBoxDesign
import SwiftUI

/// OrderDraft 是下单弹层的表单草稿：数量默认填交易对配置且必填，委托价格可选、留空按盘口价，都按合约精度校验。
@MainActor @Observable
final class OrderDraft: Identifiable {
    /// id 区分每一次打开的表单，弹层靠它认出「还是刚才那一份」。
    nonisolated let id = UUID()
    let pair: BinancePair
    var qtyText: String
    var priceText: String

    init(pair: BinancePair) {
        self.pair = pair
        qtyText = BinanceFormat.qty(pair.qty, decimals: pair.qtyDecimals)
        priceText = ""
    }

    var qtyError: String {
        BinanceOrderEdit.validateQty(
            qtyText.trimmingCharacters(in: .whitespacesAndNewlines), decimals: pair.qtyDecimals, maxQty: nil)
    }

    var priceError: String {
        let trimmed = priceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        return BinanceOrderEdit.validatePrice(trimmed, decimals: pair.priceDecimals)
    }

    func request(side: BinanceSide) -> BinanceOrderRequest? {
        guard qtyError.isEmpty, priceError.isEmpty else { return nil }
        let price = priceText.trimmingCharacters(in: .whitespacesAndNewlines)
        return BinanceOrderRequest(
            symbol: pair.symbol, side: side, qty: qtyText.trimmingCharacters(in: .whitespacesAndNewlines),
            price: price.isEmpty ? nil : price)
    }

    /// resetKey 只随真正会改变下单内容的输入变化：行情轮询只更新最新价与时刻，不该把两步确认撤掉。
    func resetKey(writesBlocked: Bool) -> AnyHashable {
        "\(pair.symbol)|\(writesBlocked)|\(qtyText)|\(priceText)"
    }
}

/// OrderSheetView 是点交易对卡片打开的下单弹层。
struct OrderSheetView: View {
    @Bindable var draft: OrderDraft
    let model: BinanceViewModel
    let writesBlocked: Bool
    let blockReason: String
    let busy: BinanceBusy?
    let chart: BinanceChartModel
    let cross: BinanceCrossModel
    let onDismiss: @MainActor @Sendable () -> Void
    let onBuy: @MainActor @Sendable () -> Void
    let onSell: @MainActor @Sendable () -> Void

    private var pair: BinancePair {
        model.pairs.first { $0.symbol == draft.pair.symbol } ?? draft.pair
    }

    private var observedAt: Int64? { model.state?.observedAt }

    private var liveQuote: BinanceLiveQuote? {
        guard let last = pair.last, let observedAt else { return nil }
        return BinanceLiveQuote(last: last, observedAt: observedAt)
    }

    private var quote: BinancePairQuote { BinancePresentation.pairQuote(pair) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    header
                    OneBoxCard { KlineSectionView(chart: chart, cross: cross) }
                    if writesBlocked {
                        Text(blockReason)
                            .font(Typography.rowDetail)
                            .foregroundStyle(.inkSoft)
                    }
                    orderFields
                    orderButtons
                }
                .padding(Spacing.lg)
            }
            .scrollDisabled(chart.isCrosshairHeld)
            .background(Token.canvas)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: onDismiss) {
                        Image(systemName: "xmark.circle.fill")
                    }
                    .accessibilityLabel(BinanceMessages.cancel)
                }
            }
        }
        .sheetDetents()
        .onAppear {
            chart.bind(symbol: pair.symbol)
            cross.bind(symbol: pair.symbol)
            chart.setLive(liveQuote)
            chart.setOpen(true)
        }
        .onDisappear {
            chart.setOpen(false)
        }
        .onChange(of: pair.symbol) { _, sym in
            chart.bind(symbol: sym)
            cross.bind(symbol: sym)
        }
        .onChange(of: liveQuote) { _, quote in
            chart.setLive(quote)
        }
    }

    /// 委托数量与委托价格并排各占一半。
    private var orderFields: some View {
        HStack(alignment: .top, spacing: Spacing.md) {
            OneBoxTextField(
                BinanceMessages.orderQty, text: $draft.qtyText,
                error: draft.qtyError.isEmpty ? nil : draft.qtyError,
                keyboard: .decimalPad, identifier: "binance.order.qty"
            )
            .frame(maxWidth: .infinity)
            OneBoxTextField(
                BinanceMessages.orderPrice, text: $draft.priceText,
                placeholder: BinanceMessages.orderPricePlaceholder,
                error: draft.priceError.isEmpty ? nil : draft.priceError,
                keyboard: .decimalPad, identifier: "binance.order.price"
            )
            .frame(maxWidth: .infinity)
        }
    }

    /// 买入与卖出并排。
    private var orderButtons: some View {
        HStack(spacing: Spacing.md) {
            TwoStepButton(
                BinanceMessages.buyLong, confirmTitle: BinanceMessages.confirmBuyLong, variant: .rise,
                isLoading: busy == .order, resetKey: draft.resetKey(writesBlocked: writesBlocked), action: onBuy
            )
            .disabled(writesBlocked || busy != nil || !draft.qtyError.isEmpty || !draft.priceError.isEmpty)
            .accessibilityIdentifier("binance.order.buy")
            TwoStepButton(
                BinanceMessages.sellShort, confirmTitle: BinanceMessages.confirmSellShort,
                variant: .fall, isLoading: busy == .order, resetKey: draft.resetKey(writesBlocked: writesBlocked),
                action: onSell
            )
            .disabled(writesBlocked || busy != nil || !draft.qtyError.isEmpty || !draft.priceError.isEmpty)
            .accessibilityIdentifier("binance.order.sell")
        }
    }

    /// 合约名与价格一行。
    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
            Text(BinanceMessages.perpetual(BinanceFormat.pairName(pair.symbol)))
                .font(Typography.title)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                Text(verbatim: quote.priceText)
                    .font(Typography.figure)
                    .foregroundStyle(quote.tone.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Text(verbatim: quote.changeText)
                    .font(Typography.rowDetail)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, Spacing.sm)
                    .padding(.vertical, Spacing.xs)
                    .background(quote.tone.chipBackground)
                    .foregroundStyle(quote.tone.color)
                    .clipShape(Capsule())
            }
            Spacer(minLength: 0)
        }
    }
}
