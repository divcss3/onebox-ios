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
                HStack(alignment: .center, spacing: Spacing.sm) {
                    Text(pair.symbol)
                        .font(Typography.cardTitle)
                        .foregroundStyle(.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Spacer(minLength: Spacing.xs)
                    Button(action: onEdit) {
                        Image(systemName: "pencil")
                            .font(Typography.rowDetail)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(BinanceMessages.editPairA11y(pair.symbol))
                    .accessibilityIdentifier("binance.pair.\(pair.symbol).edit")
                }
                HStack(alignment: .center, spacing: Spacing.xs) {
                    Text(verbatim: quote.priceText)
                        .font(Typography.figure)
                        .foregroundStyle(quote.tone.color)
                        .lineLimit(1)
                        .minimumScaleFactor(0.45)
                        .layoutPriority(1)
                        .accessibilityIdentifier("binance.pair.\(pair.symbol).price")
                    Text(verbatim: quote.changeText)
                        .font(Typography.caption)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .layoutPriority(2)
                        .padding(.horizontal, Spacing.sm)
                        .padding(.vertical, Spacing.xs)
                        .background(quote.tone.chipBackground)
                        .foregroundStyle(quote.tone.color)
                        .clipShape(Capsule())
                }
                HStack(alignment: .center, spacing: Spacing.xs) {
                    Text(verbatim: BinanceMessages.offsetChip(quote.offsetText))
                        .font(Typography.caption)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, Spacing.sm)
                        .padding(.vertical, Spacing.xs)
                        .background(Token.shade.opacity(0.06))
                        .foregroundStyle(.inkSoft)
                        .clipShape(Capsule())
                        .layoutPriority(1)
                    Spacer(minLength: 0)
                    Button(action: onOrder) {
                        HStack(spacing: Spacing.xs) {
                            Text(BinanceMessages.orderLink)
                                .lineLimit(1)
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(.link)
                        .fixedSize(horizontal: true, vertical: false)
                    }
                    .buttonStyle(.plain)
                    .layoutPriority(2)
                    .accessibilityLabel(BinanceMessages.orderPairA11y(pair.symbol))
                    .accessibilityIdentifier("binance.pair.\(pair.symbol).order")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("binance.pair.\(pair.symbol)")
    }
}
