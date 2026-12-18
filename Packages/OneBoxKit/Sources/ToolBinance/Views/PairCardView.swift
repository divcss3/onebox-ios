import OneBoxDesign
import SwiftUI

/// PairCardView 是交易对网格里的一张卡片。
struct PairCardView: View {
    let pair: BinancePair
    let onEdit: () -> Void
    let onOrder: () -> Void

    private var quote: BinancePairQuote { BinancePresentation.pairQuote(pair) }

    var body: some View {
        OneBoxCard {
            VStack(alignment: .leading, spacing: Spacing.md) {
                HStack {
                    Text(pair.symbol)
                        .font(Typography.cardTitle)
                        .foregroundStyle(.ink)
                    Spacer()
                    Button(action: onEdit) {
                        Image(systemName: "pencil")
                            .font(Typography.rowDetail)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(BinanceMessages.editPairA11y(pair.symbol))
                    .accessibilityIdentifier("binance.pair.\(pair.symbol).edit")
                }
                HStack(alignment: .firstTextBaseline) {
                    Text(quote.priceText)
                        .font(Typography.figure)
                        .foregroundStyle(quote.tone.color)
                        .accessibilityIdentifier("binance.pair.\(pair.symbol).price")
                    Spacer(minLength: Spacing.sm)
                    Text(quote.changeText)
                        .font(Typography.caption)
                        .padding(.horizontal, Spacing.sm)
                        .padding(.vertical, Spacing.xs)
                        .background(quote.tone.chipBackground)
                        .foregroundStyle(quote.tone.color)
                        .clipShape(Capsule())
                }
                HStack {
                    Text(BinanceMessages.offsetChip(quote.offsetText))
                        .font(Typography.caption)
                        .padding(.horizontal, Spacing.sm)
                        .padding(.vertical, Spacing.xs)
                        .background(Token.shade.opacity(0.06))
                        .foregroundStyle(.inkSoft)
                        .clipShape(Capsule())
                    Spacer()
                    Button(action: onOrder) {
                        HStack(spacing: Spacing.xs) {
                            Text(BinanceMessages.orderLink)
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(.link)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(BinanceMessages.orderPairA11y(pair.symbol))
                    .accessibilityIdentifier("binance.pair.\(pair.symbol).order")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("binance.pair.\(pair.symbol)")
    }
}
