import OneBoxCore
import OneBoxDesign
import SwiftUI

/// PositionCardView 是一张持仓卡。
struct PositionCardView: View {
    @Environment(\.dynamicTypeSize) private var typeSize

    let position: BinancePosition
    let closeOrder: BinanceOrder?
    let writesBlocked: Bool
    let blockReason: String
    let busy: BinanceBusy?
    let closeArmed: Bool
    let onToggleDetails: () -> Void
    let detailsOpen: Bool
    let onCloseTap: () -> Void
    let onCloseConfirm: () -> Void
    let onManualClose: () -> Void
    let onEditOrderPrice: (BinanceOrder) -> Void

    private var gauge: BinanceGauge { BinanceGauge.make(position: position) }
    private var idKey: String { position.id }
    private var stacked: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        OneBoxCard {
            VStack(alignment: .leading, spacing: Spacing.md) {
                header
                GaugeBarView(gauge: gauge)
                    .accessibilityIdentifier("binance.position.\(idKey).gauge")
                actionRow
                if writesBlocked {
                    Text(blockReason)
                        .font(Typography.caption)
                        .foregroundStyle(.inkSoft)
                }
                if detailsOpen {
                    detailsGrid
                    HStack(spacing: 0) {
                        Spacer(minLength: 0)
                        outlineClose
                    }
                }
            }
        }
        // 卡片要是一个容器：不然这个标识会落到每个没有自己标识的子元素上，卡片里的按钮就按不到了。
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("binance.position.\(idKey)")
    }

    /// 辅助功能字号下方向徽标、币种与浮盈放不进一行，分成两行；平常是一行，浮盈靠右。
    private var header: some View {
        let layout =
            stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Spacing.sm))
        return layout {
            HStack(alignment: .center, spacing: Spacing.sm) {
                PositionSideBadge(side: position.side)
                Text(position.symbol)
                    .font(Typography.cardTitle)
                    .foregroundStyle(.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            if !stacked { Spacer(minLength: Spacing.sm) }
            Text(BinanceFormat.dollar(position.unrealized))
                .font(Typography.figure)
                .foregroundStyle(BinanceFormat.tone(position.unrealized).color)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .layoutPriority(1)
                .accessibilityIdentifier("binance.position.\(idKey).pnl")
        }
    }

    private var actionRow: some View {
        let layout =
            stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.md))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Spacing.md))
        return layout {
            DisclosureButton(
                title: BinanceMessages.positionDetails, isExpanded: detailsOpen,
                accessibilityIdentifier: "binance.position.\(idKey).details.toggle",
                action: onToggleDetails
            )
            if !stacked { Spacer(minLength: 0) }
            manualClose
        }
    }

    private var manualClose: some View {
        OneBoxButton(BinanceMessages.manualClose, variant: .secondary, size: .small) {
            onManualClose()
        }
        .disabled(writesBlocked || busy != nil)
        .accessibilityIdentifier("binance.position.\(idKey).manualClose")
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

    private var detailsGrid: some View {
        let d = position.priceDecimals
        let q = position.qtyDecimals
        return LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.md), count: stacked ? 1 : 3),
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
            metric(
                BinanceMessages.targetLabel,
                position.target > 0 ? BinanceFormat.price(position.target, decimals: d) : Format.noFigure)
            metric(
                BinanceMessages.liquidationPrice,
                BinanceFormat.liquidationPrice(position.liquidation, decimals: d),
                identifier: "binance.position.\(idKey).liquidation")
        }
    }

    @ViewBuilder private var orderPriceMetric: some View {
        if let order = closeOrder {
            Button {
                onEditOrderPrice(order)
            } label: {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    HStack(spacing: Spacing.xs) {
                        Text(BinanceMessages.orderPrice).font(Typography.caption).foregroundStyle(.inkSoft)
                        Image(systemName: "chevron.down")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.inkSoft)
                    }
                    Text(BinanceFormat.price(order.price, decimals: order.priceDecimals))
                        .font(Typography.rowDetail.weight(.semibold))
                        .foregroundStyle(Token.link)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(writesBlocked || busy != nil)
            .opacity(writesBlocked || busy != nil ? 0.6 : 1)
            .accessibilityIdentifier("binance.position.\(idKey).orderPrice")
        } else {
            metric(BinanceMessages.orderPrice, Format.noFigure)
        }
    }

    private func metric(
        _ title: String, _ value: String, tone: BinanceTone? = nil, accent: Bool = false, identifier: String? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(title)
                .font(Typography.caption)
                .foregroundStyle(.inkSoft)
            Text(value)
                .font(Typography.rowDetail.weight(.semibold))
                .foregroundStyle(tone?.color ?? (accent ? Token.link : Token.ink))
                .accessibilityIdentifier(identifier ?? "")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
            .font(.subheadline.weight(.bold))
            .foregroundStyle(Token.onSolid)
            .lineLimit(1)
            .fixedSize()
            .frame(width: sideLength, height: sideLength)
            .background(fill, in: RoundedRectangle(cornerRadius: sideLength * 0.25, style: .continuous))
            .accessibilityLabel(BinancePresentation.positionBadge(side))
    }
}

/// DisclosureButton 是「仓位详情」折叠行。
private struct DisclosureButton: View {
    let title: String
    let isExpanded: Bool
    let accessibilityIdentifier: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.xs) {
                Text(title)
                    .foregroundStyle(.ink)
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.inkSoft)
                    .rotationEffect(.degrees(isExpanded ? 180 : 0))
                    .transaction { $0.animation = nil }
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(accessibilityIdentifier)
        .accessibilityValue(isExpanded ? "已展开" : "已折叠")
    }
}
