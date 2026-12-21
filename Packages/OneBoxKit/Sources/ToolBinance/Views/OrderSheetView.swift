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
    @Environment(\.dynamicTypeSize) private var typeSize

    @Bindable var draft: OrderDraft
    let model: BinanceViewModel
    let writesBlocked: Bool
    let blockReason: String
    let busy: BinanceBusy?
    let chart: BinanceChartModel
    let cross: BinanceCrossModel
    let onDismiss: () -> Void
    let onBuy: () -> Void
    let onSell: () -> Void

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
                            .font(Typography.caption)
                            .foregroundStyle(.inkSoft)
                    }
                    orderFields
                    orderButtons
                }
                .padding(Spacing.lg)
            }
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

    /// 委托数量与委托价格平常各占一半；辅助功能字号下并排会把标签与错误提示挤坏，改成上下两个。
    private var orderFields: some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.lg))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Spacing.md))
        return layout {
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

    /// 买入与卖出平常并排；辅助功能字号下按钮上的字放不进半行，改成上下两个。
    private var orderButtons: some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Spacing.md))
            : AnyLayout(HStackLayout(spacing: Spacing.md))
        return layout {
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

    /// 辅助功能字号下合约名与价格放不进一行，价格换到下一行；平常是一行。
    private var header: some View {
        let stacked = typeSize.isAccessibilitySize
        let layout =
            stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.sm))
        return layout {
            Text(BinanceMessages.perpetual(pair.symbol))
                .font(Typography.title)
                .lineLimit(stacked ? 2 : 1)
                .minimumScaleFactor(0.7)
            HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                Text(verbatim: quote.priceText)
                    .font(Typography.figure)
                    .foregroundStyle(quote.tone.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(verbatim: quote.changeText)
                    .font(Typography.caption)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, Spacing.sm)
                    .padding(.vertical, Spacing.xs)
                    .background(quote.tone.chipBackground)
                    .foregroundStyle(quote.tone.color)
                    .clipShape(Capsule())
            }
            if !stacked { Spacer(minLength: 0) }
        }
    }
}
