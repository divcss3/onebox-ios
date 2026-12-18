import OneBoxDesign
import SwiftUI

/// OrderSheetView 是点交易对卡片打开的下单弹层。
struct OrderSheetView: View {
    let pair: BinancePair
    let writesBlocked: Bool
    let blockReason: String
    let busy: BinanceBusy?
    let resetKey: AnyHashable
    let chart: BinanceChartModel
    let cross: BinanceCrossModel
    let onDismiss: () -> Void
    let observedAt: Int64?
    let onBuy: () -> Void
    let onSell: () -> Void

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
                    HStack(spacing: Spacing.md) {
                        TwoStepButton(
                            BinanceMessages.buyLong, confirmTitle: BinanceMessages.confirmBuyLong, variant: .rise,
                            isLoading: busy == .order, resetKey: resetKey, action: onBuy
                        )
                        .disabled(writesBlocked || busy != nil)
                        .accessibilityIdentifier("binance.order.buy")
                        TwoStepButton(
                            BinanceMessages.sellShort, confirmTitle: BinanceMessages.confirmSellShort,
                            variant: .fall, isLoading: busy == .order, resetKey: resetKey, action: onSell
                        )
                        .disabled(writesBlocked || busy != nil)
                        .accessibilityIdentifier("binance.order.sell")
                    }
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
            if let last = pair.last, let observedAt {
                chart.setLive(BinanceLiveQuote(last: last, observedAt: observedAt))
            }
            chart.setOpen(true)
        }
        .onDisappear {
            chart.setOpen(false)
        }
        .onChange(of: pair.symbol) { _, sym in
            chart.bind(symbol: sym)
            cross.bind(symbol: sym)
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(BinanceMessages.perpetual(pair.symbol))
                .font(Typography.title)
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
            Spacer()
        }
    }
}
