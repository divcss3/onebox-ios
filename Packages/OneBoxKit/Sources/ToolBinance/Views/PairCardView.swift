import OneBoxDesign
import SwiftUI

/// PairCardView 是交易对网格里的一张卡片。
struct PairCardView: View {
    @Environment(\.dynamicTypeSize) private var typeSize

    let pair: BinancePair
    let onEdit: () -> Void
    let onOrder: () -> Void

    private var quote: BinancePairQuote { BinancePresentation.pairQuote(pair) }

    var body: some View {
        OneBoxCard {
            VStack(alignment: .leading, spacing: Spacing.md) {
                titleRow
                priceRow
                footerRow
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // 整张卡片都能点开下单弹层；铅笔与「下单」是各自的按钮，读屏软件走它们，点按时它们先接住手势。
        .contentShape(Rectangle())
        .onTapGesture(perform: onOrder)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("binance.pair.\(pair.symbol)")
    }

    private var titleRow: some View {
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
                    .foregroundStyle(.ink)
                    // 图标只有十几点见方：把可点的范围撑到够手指按，又不改变排版。
                    .padding(Spacing.md)
                    .contentShape(Rectangle())
                    .padding(-Spacing.md)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(BinanceMessages.editPairA11y(pair.symbol))
            .accessibilityIdentifier("binance.pair.\(pair.symbol).edit")
        }
    }

    private var priceRow: some View {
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
    }

    /// 偏移与「下单」两样东西在窄卡片里放不下一行：平常让偏移的字缩一点，辅助功能字号下干脆分成两行，卡片不能比格子宽。
    private var footerRow: some View {
        let stacked = typeSize.isAccessibilitySize
        let layout =
            stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Spacing.xs))
        return layout {
            offsetPill
            if !stacked { Spacer(minLength: 0) }
            orderLink
        }
    }

    private var offsetPill: some View {
        Text(verbatim: BinanceMessages.offsetChip(quote.offsetText))
            .font(Typography.caption)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, Spacing.sm)
            .padding(.vertical, Spacing.xs)
            .background(Token.shade.opacity(0.06))
            .foregroundStyle(.inkSoft)
            .clipShape(Capsule())
            .layoutPriority(1)
    }

    private var orderLink: some View {
        Button(action: onOrder) {
            HStack(spacing: Spacing.xs) {
                Text(BinanceMessages.orderLink)
                    .font(Typography.note.weight(.semibold))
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
