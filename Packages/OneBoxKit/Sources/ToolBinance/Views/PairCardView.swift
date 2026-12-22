import OneBoxDesign
import SwiftUI

/// PairCardView 是交易对横滑条里的一张卡片：整张卡（编辑铅笔除外）点开下单弹层，长按打开排序弹层，标题只写币种。
struct PairCardView: View {
    let pair: BinancePair
    /// sparkCloses 是最近 288 根 5 分钟 K 线的收盘价；还没读到是空数组。
    let sparkCloses: [Double]
    /// sparkSession 是当前交易时段的基础序列；没有时段或还没读到时为 nil。
    let sparkSession: BinanceSpark.SessionBase?
    /// serverTime 是云服务的当前时刻（毫秒），用来把最新价摆在时段进度的当前位置。
    let serverTime: Int64
    let onEdit: () -> Void
    let onOrder: () -> Void
    let onSort: () -> Void

    @State private var sortHaptic = 0

    private var quote: BinancePairQuote { BinancePresentation.pairQuote(pair) }
    private var sessionText: String { BinanceMessages.sessionLabel(pair.session?.type) }

    var body: some View {
        OneBoxCard(padded: false) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                titleRow
                Group {
                    if !sessionText.isEmpty {
                        Text(sessionText)
                            .font(.caption2)
                            .foregroundStyle(.inkSoft)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.horizontal, Spacing.xs)
                            .padding(.vertical, 1)
                            .background(Token.shade.opacity(0.08))
                            .clipShape(Capsule())
                            .accessibilityIdentifier("binance.pair.\(pair.symbol).session")
                    } else {
                        Color.clear
                    }
                }
                .frame(height: 16, alignment: .leading)
                priceRow
                sparkline
            }
            .padding(Spacing.sm)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // 整张卡片都能点开下单弹层；铅笔是单独的按钮，点按时先接住手势；长按弹出排序。
        // 点按与长按写成互斥手势：分开挂时长按松手也会触发点按，把排序弹层换回下单弹层。
        .contentShape(Rectangle())
        .gesture(
            LongPressGesture(minimumDuration: 0.5)
                .exclusively(before: TapGesture())
                .onEnded { value in
                    switch value {
                    case .first:
                        sortHaptic += 1
                        onSort()
                    case .second:
                        onOrder()
                    }
                }
        )
        .haptic(.medium, trigger: sortHaptic)
        .accessibilityAction(named: Text(BinanceMessages.orderPairA11y(pair.symbol))) { onOrder() }
        .accessibilityAction(named: Text(BinanceMessages.sortPairs)) { onSort() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("binance.pair.\(pair.symbol)")
    }

    private var titleRow: some View {
        HStack(alignment: .center, spacing: 2) {
            Text(BinanceFormat.pairName(pair.symbol))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .accessibilityIdentifier("binance.pair.\(pair.symbol).symbol")
            Spacer(minLength: 0)
            Button(action: onEdit) {
                Image(systemName: "pencil")
                    .font(.caption2)
                    .foregroundStyle(.ink)
                    // 图标很小：把可点的范围撑到够手指按，又不改变排版。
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
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: quote.priceText)
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(quote.tone.color)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityIdentifier("binance.pair.\(pair.symbol).price")
            Text(verbatim: quote.changeText)
                .font(.caption2)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, Spacing.xs)
                .padding(.vertical, 1)
                .background(quote.tone.chipBackground)
                .foregroundStyle(quote.tone.color)
                .clipShape(Capsule())
        }
    }

    /// 平仓偏移不单独占视觉位置，由小图的读屏标签念出来；编辑弹窗里仍能看和改。
    @ViewBuilder private var sparkline: some View {
        let label = BinanceMessages.offsetChip(quote.offsetText)
        let identifier = "binance.pair.\(pair.symbol).offset"
        Group {
            if let session = pair.session {
                if pair.last != nil, let base = sparkSession, base.key == BinanceSpark.sessionKey(session) {
                    let series = BinanceSpark.sessionSeries(
                        base: base, last: pair.last, now: serverTime, session: session)
                    BinanceSparklineView(
                        points: [], timedPoints: series.points, session: session, baseline: series.baseline,
                        tone: BinanceFormat.tone(series.change).color,
                        accessibilityLabel: label, identifier: identifier)
                } else {
                    BinanceSparklineView(
                        points: [], timedPoints: [], session: session, baseline: sparkSession?.baseline,
                        tone: Token.ink, accessibilityLabel: label, identifier: identifier)
                }
            } else {
                let points: [Double] = pair.last == nil ? [] : BinanceSpark.points(closes: sparkCloses, last: pair.last)
                let baseline = BinanceSpark.baseline(last: pair.last, changePct: pair.changePct)
                BinanceSparklineView(
                    points: points, baseline: baseline, tone: quote.tone.color,
                    accessibilityLabel: label, identifier: identifier)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
