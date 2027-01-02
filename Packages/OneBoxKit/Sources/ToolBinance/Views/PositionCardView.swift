import OneBoxCore
import OneBoxDesign
import SwiftUI

/// BinancePositionForm 是持仓详情里可展开的内联表单。
enum BinancePositionForm: Hashable {
    case manualClose
    case stopLoss

    /// scrollID 是表单在滚动页里的锚点：展开时只滚到这一张卡的表单，不写死滚到页底。
    static func scrollID(_ positionID: String) -> String {
        "binance.position.\(positionID).formAnchor"
    }
}

/// PositionCardView 是一张持仓卡：折叠时只有标题、浮盈（下方带预估资金费）与盈利进度条，点卡片展开详情；
/// 详情底部在委托价格或止损价表单展开时显示对应表单，否则显示一键平仓。
struct PositionCardView: View {
    let position: BinancePosition
    let closeOrder: BinanceOrder?
    let writesBlocked: Bool
    let blockReason: String
    let busy: BinanceBusy?
    let closeArmed: Bool
    let activeForm: BinancePositionForm?
    let manualDraft: ManualCloseDraft?
    let stopLossDraft: StopLossDraft?
    let onToggleDetails: @MainActor @Sendable () -> Void
    let detailsOpen: Bool
    let serverTime: Int64
    let onCloseTap: @MainActor @Sendable () -> Void
    let onCloseConfirm: @MainActor @Sendable () -> Void
    let onToggleForm: @MainActor @Sendable (BinancePositionForm) -> Void
    let onSubmitManualClose: @MainActor @Sendable () -> Void
    let onSubmitStopLoss: @MainActor @Sendable () -> Void

    private var gauge: BinanceGauge { BinanceGauge.make(position: position) }
    private var idKey: String { position.id }
    // 预估资金费四舍五入到 $0.00 时整块资金费信息都不显示。
    private var showsFunding: Bool { BinanceFormat.dollar(position.fundingFee) != "$0.00" }
    private var toggleActionName: String {
        detailsOpen ? BinanceMessages.collapseDetails : BinanceMessages.expandDetails
    }

    var body: some View {
        OneBoxCard(padded: false) {
            VStack(alignment: .leading, spacing: 0) {
                summary
                if detailsOpen {
                    details
                }
            }
        }
        // 卡片要是一个容器：不然这个标识会落到每个没有自己标识的子元素上，卡片里的按钮就按不到了。
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("binance.position.\(idKey)")
        .accessibilityAction(named: Text(toggleActionName)) { onToggleDetails() }
    }

    /// summary 是折叠时看到的整块：点它展开或收起详情。
    private var summary: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            header
            GaugeBarView(gauge: gauge)
                .accessibilityIdentifier("binance.position.\(idKey).gauge")
            if writesBlocked {
                Text(blockReason)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
            }
        }
        .padding(Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture { onToggleDetails() }
    }

    /// details 是展开后的 3×2 读数与底部区域；有表单展开时显示表单，否则显示一键平仓。
    private var details: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            detailsGrid
            if let activeForm {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    Rectangle()
                        .fill(Token.shade.opacity(0.08))
                        .frame(height: 1)
                    inlineForm(activeForm)
                }
                .id(BinancePositionForm.scrollID(idKey))
            } else {
                HStack(spacing: Spacing.sm) {
                    Spacer(minLength: 0)
                    outlineClose
                }
            }
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.bottom, Spacing.lg)
    }

    /// header 是方向徽标、币种与浮盈一行，浮盈靠右。
    private var header: some View {
        HStack(alignment: .center, spacing: Spacing.sm) {
            HStack(alignment: .center, spacing: Spacing.sm) {
                PositionSideBadge(side: position.side)
                Text(BinanceFormat.pairName(position.symbol))
                    .font(Typography.cardTitle)
                    .foregroundStyle(.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            Spacer(minLength: Spacing.sm)
            VStack(alignment: .trailing, spacing: Spacing.xs) {
                Text(BinanceFormat.dollar(position.unrealized))
                    .font(Typography.figure)
                    .foregroundStyle(BinanceFormat.tone(position.unrealized).color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .layoutPriority(1)
                    .accessibilityIdentifier("binance.position.\(idKey).pnl")
                if showsFunding {
                    Text(verbatim: "\(BinanceMessages.fundingFeeLabel) \(BinanceFormat.dollar(position.fundingFee))")
                        .font(Typography.rowDetail)
                        .foregroundStyle(BinanceFormat.tone(position.fundingFee).color)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .layoutPriority(1)
                        .accessibilityIdentifier("binance.position.\(idKey).fundingFee")
                }
            }
        }
    }

    private var outlineClose: some View {
        OneBoxButton(
            closeArmed ? BinanceMessages.confirmClose : BinanceMessages.closePosition,
            variant: .secondary, size: .small, isLoading: busy == .close
        ) {
            if closeArmed { onCloseConfirm() } else { onCloseTap() }
        }
        .disabled(writesBlocked || busy != nil)
        .accessibilityIdentifier("binance.position.\(idKey).close")
    }

    @ViewBuilder private func inlineForm(_ form: BinancePositionForm) -> some View {
        switch form {
        case .manualClose:
            if let manualDraft {
                ManualCloseForm(
                    draft: manualDraft, busy: busy == .close, writesBlocked: writesBlocked,
                    onSubmit: onSubmitManualClose)
            }
        case .stopLoss:
            if let stopLossDraft {
                StopLossForm(
                    draft: stopLossDraft, busy: busy == .stopLoss, writesBlocked: writesBlocked,
                    onSubmit: onSubmitStopLoss)
            }
        }
    }

    private var detailsGrid: some View {
        let d = position.priceDecimals
        let q = position.qtyDecimals
        return LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.md), count: 3),
            spacing: Spacing.md
        ) {
            metric(
                BinanceMessages.quantityLabel, BinanceFormat.qty(position.qty, decimals: q) + " " + BinanceMessages.lots
            )
            metric(BinanceMessages.entryLabel, BinanceFormat.price(position.entry, decimals: d))
            metric(
                BinanceMessages.lastLabel,
                position.last.map { BinanceFormat.price($0, decimals: d) } ?? Format.noFigure,
                identifier: "binance.position.\(idKey).last")
            orderPriceMetric
            stopLossMetric
            metric(
                BinanceMessages.liquidationPrice,
                BinanceFormat.liquidationPrice(position.liquidation, decimals: d),
                identifier: "binance.position.\(idKey).liquidation")
            if showsFunding {
                metric(
                    BinanceMessages.fundingRateLabel,
                    BinanceFormat.fundingRate(position.fundingRate),
                    identifier: "binance.position.\(idKey).fundingRate")
                fundingCountdownMetric
                metric(
                    BinanceMessages.estimatedFundingLabel,
                    BinanceFormat.dollar(position.fundingFee),
                    tone: BinanceFormat.tone(position.fundingFee),
                    identifier: "binance.position.\(idKey).fundingFeeDetail")
            }
        }
    }

    private var fundingCountdownMetric: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(BinanceMessages.nextFundingLabel)
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
            FundingCountdownText(
                nextFundingTime: position.nextFundingTime, serverTime: serverTime,
                identifier: "binance.position.\(idKey).fundingCountdown"
            )
            .font(Typography.rowTitle.weight(.medium))
            .foregroundStyle(Token.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// metricEnabled 让已展开的表单仍可点合上，即使行情暂时停用写入或正在处理别的操作。
    private func metricEnabled(_ form: BinancePositionForm) -> Bool {
        activeForm == form || (!writesBlocked && busy == nil)
    }

    private var stopLossMetric: some View {
        let value =
            position.stopLoss > 0
            ? BinanceFormat.price(position.stopLoss, decimals: position.priceDecimals)
            : Format.noFigure
        let active = activeForm == .stopLoss
        let enabled = metricEnabled(.stopLoss)
        return Button {
            onToggleForm(.stopLoss)
        } label: {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                HStack(spacing: Spacing.xs) {
                    Text(BinanceMessages.stopLossLabel).font(Typography.rowDetail).foregroundStyle(.inkSoft)
                    Image(systemName: "chevron.down")
                        .font(Typography.caption.weight(.medium))
                        .foregroundStyle(.inkSoft)
                        .rotationEffect(.degrees(active ? 180 : 0))
                }
                Text(value)
                    .font(Typography.rowTitle.weight(.medium))
                    .foregroundStyle(Token.link)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.6)
        .accessibilityIdentifier("binance.position.\(idKey).stopLoss")
    }

    private var orderPriceMetric: some View {
        let value =
            closeOrder.map { BinanceFormat.price($0.price, decimals: $0.priceDecimals) }
            ?? Format.noFigure
        let active = activeForm == .manualClose
        let enabled = metricEnabled(.manualClose)
        return Button {
            onToggleForm(.manualClose)
        } label: {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                HStack(spacing: Spacing.xs) {
                    Text(BinanceMessages.orderPrice).font(Typography.rowDetail).foregroundStyle(.inkSoft)
                    Image(systemName: "chevron.down")
                        .font(Typography.caption.weight(.medium))
                        .foregroundStyle(.inkSoft)
                        .rotationEffect(.degrees(active ? 180 : 0))
                }
                Text(value)
                    .font(Typography.rowTitle.weight(.medium))
                    .foregroundStyle(Token.link)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.6)
        .accessibilityIdentifier("binance.position.\(idKey).orderPrice")
    }

    private func metric(
        _ title: String, _ value: String, tone: BinanceTone? = nil, accent: Bool = false, identifier: String? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(title)
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
            Text(value)
                .font(Typography.rowTitle.weight(.medium))
                .foregroundStyle(tone?.color ?? (accent ? Token.link : Token.ink))
                .accessibilityIdentifier(identifier ?? "")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// FundingCountdownText 用云服务的当前时刻做锚点，每秒刷新下次资金费的倒计时，避免客户端时钟偏差。
private struct FundingCountdownText: View {
    let nextFundingTime: Int64
    let serverTime: Int64
    let identifier: String

    @State private var baseServerTime: Int64
    @State private var baseDate: Date

    init(nextFundingTime: Int64, serverTime: Int64, identifier: String) {
        self.nextFundingTime = nextFundingTime
        self.serverTime = serverTime
        self.identifier = identifier
        _baseServerTime = State(initialValue: serverTime)
        _baseDate = State(initialValue: Date())
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            Text(countdown(now: context.date))
                .accessibilityIdentifier(identifier)
        }
        .onChange(of: serverTime) { _, value in
            baseServerTime = value
            baseDate = Date()
        }
        .onChange(of: nextFundingTime) { _, _ in
            baseServerTime = serverTime
            baseDate = Date()
        }
    }

    private func countdown(now: Date) -> String {
        guard nextFundingTime > 0 else { return Format.noFigure }
        let serverNow = Double(baseServerTime) + now.timeIntervalSince(baseDate) * 1000
        return BinanceFormat.countdown(remainingMs: Double(nextFundingTime) - serverNow)
    }
}

/// PositionSideBadge 是持仓卡片标题前的圆角方形方向徽标：多头红底「多」、空头绿底「空」。
private struct PositionSideBadge: View {
    let side: BinanceSide
    @ScaledMetric(relativeTo: .headline) private var sideLength: CGFloat = 22

    private var fill: Color {
        side == .long ? Token.riseSolid : Token.fallSolid
    }

    var body: some View {
        Text(verbatim: BinancePresentation.positionBadge(side))
            .font(Typography.caption.weight(.semibold))
            .foregroundStyle(Token.onSolid)
            .lineLimit(1)
            .fixedSize()
            .frame(width: sideLength, height: sideLength)
            .background(fill, in: RoundedRectangle(cornerRadius: sideLength * 0.25, style: .continuous))
            .accessibilityLabel(BinancePresentation.positionBadge(side))
    }
}
