import OneBoxDesign
import SwiftUI

/// PairCardView 是交易对列表里的一行：左边币种与时段胶囊，中间走势小图，右边最新价与涨跌幅。
/// 点名称与时段胶囊打开编辑弹层，点小图与右边价格区打开下单弹层；长按拖动排序由外层列表接管。
struct PairCardView: View {
    /// sideWidth 左右两列的固定宽度：左边留出纳指前 20 常见的五个字母代码，右边留出「000.00」与涨跌幅胶囊。
    static let sideWidth: CGFloat = 82
    /// chartWidth 是中间走势小图的固定宽度；左右两列等宽，所以它正好居中。
    static let chartWidth: CGFloat = 144

    let pair: BinancePair
    /// sparkCloses 是最近 144 根 5 分钟 K 线的收盘价；标的休市、A 股非盘中时段、没有时段或还没读到对应曲线时用它。
    let sparkCloses: [Double]
    /// sparkSession 是当前交易时段的基础序列；美股标的休市、没有时段或还没读到时为 nil。
    let sparkSession: BinanceSpark.SessionBase?
    /// serverTime 是云服务的当前时刻（毫秒），用来把最新价摆在时段进度的当前位置。
    let serverTime: Int64
    let onEdit: @MainActor @Sendable () -> Void
    let onOrder: @MainActor @Sendable () -> Void

    private var quote: BinancePairQuote { BinancePresentation.pairQuote(pair) }
    private var sessionText: String { BinanceMessages.sessionLabel(pair.session?.type) }

    var body: some View {
        HStack(spacing: 0) {
            identity
            Spacer(minLength: 0)
            sparkline
                .frame(width: Self.chartWidth)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .onTapGesture(perform: onOrder)
            Spacer(minLength: 0)
            quoteColumn
        }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: Text(BinanceMessages.editPairA11y(pair.symbol))) { onEdit() }
        .accessibilityAction(named: Text(BinanceMessages.orderPairA11y(pair.symbol))) { onOrder() }
        .accessibilityIdentifier("binance.pair.\(pair.symbol)")
    }

    private var identity: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(BinanceFormat.pairName(pair.symbol))
                .font(Typography.cardTitle)
                .foregroundStyle(.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("binance.pair.\(pair.symbol).symbol")
            if !sessionText.isEmpty {
                Text(sessionText)
                    .font(Typography.caption.weight(.medium))
                    .foregroundStyle(.inkSoft)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, Spacing.sm)
                    .padding(.vertical, Spacing.xs)
                    .background(Token.shade.opacity(0.08), in: .capsule)
                    .accessibilityIdentifier("binance.pair.\(pair.symbol).session")
            }
        }
        .frame(width: Self.sideWidth, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture(perform: onEdit)
    }

    private var quoteColumn: some View {
        VStack(alignment: .trailing, spacing: Spacing.xs) {
            Text(verbatim: quote.priceText)
                .font(Typography.figure)
                .foregroundStyle(quote.tone.color)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .accessibilityIdentifier("binance.pair.\(pair.symbol).price")
            Text(verbatim: quote.changeText)
                .font(Typography.caption.weight(.medium))
                .foregroundStyle(quote.tone.color)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, Spacing.sm)
                .padding(.vertical, Spacing.xs)
                .background(quote.tone.chipBackground, in: .capsule)
        }
        .frame(width: Self.sideWidth, alignment: .trailing)
        .contentShape(Rectangle())
        .onTapGesture(perform: onOrder)
    }

    /// 平仓偏移不单独占视觉位置，由小图的读屏标签念出来；编辑弹窗里仍能看和改。
    @ViewBuilder private var sparkline: some View {
        let label = BinanceMessages.offsetChip(quote.offsetText)
        let identifier = "binance.pair.\(pair.symbol).offset"
        Group {
            if let session = pair.session, BinanceSpark.usesSessionChart(session) {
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
    }
}
