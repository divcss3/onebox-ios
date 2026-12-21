import OneBoxDesign
import SwiftUI

/// PairCardView 是交易对网格里的一张卡片：整张卡（编辑铅笔除外）点开下单弹层，标题只写币种。
struct PairCardView: View {
    let pair: BinancePair
    /// sparkCloses 是最近 96 根 15 分钟 K 线的收盘价；还没读到是空数组。
    let sparkCloses: [Double]
    let onEdit: () -> Void
    let onOrder: () -> Void

    private var quote: BinancePairQuote { BinancePresentation.pairQuote(pair) }

    var body: some View {
        OneBoxCard {
            VStack(alignment: .leading, spacing: Spacing.md) {
                titleRow
                priceRow
                sparkline
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // 整张卡片都能点开下单弹层；铅笔是单独的按钮，点按时先接住手势。
        .contentShape(Rectangle())
        .onTapGesture(perform: onOrder)
        .accessibilityAction(named: Text(BinanceMessages.orderPairA11y(pair.symbol))) { onOrder() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("binance.pair.\(pair.symbol)")
    }

    private var titleRow: some View {
        HStack(alignment: .center, spacing: Spacing.sm) {
            Text(BinanceFormat.pairName(pair.symbol))
                .font(Typography.cardTitle)
                .foregroundStyle(.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .accessibilityIdentifier("binance.pair.\(pair.symbol).symbol")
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

    /// 平仓偏移不单独占视觉位置，由小图的读屏标签念出来；编辑弹窗里仍能看和改。
    private var sparkline: some View {
        let points: [Double] = pair.last == nil ? [] : BinanceSpark.points(closes: sparkCloses, last: pair.last)
        let baseline = BinanceSpark.baseline(last: pair.last, changePct: pair.changePct)
        return BinanceSparklineView(
            points: points, baseline: baseline, tone: quote.tone.color,
            accessibilityLabel: BinanceMessages.offsetChip(quote.offsetText),
            identifier: "binance.pair.\(pair.symbol).offset"
        )
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
