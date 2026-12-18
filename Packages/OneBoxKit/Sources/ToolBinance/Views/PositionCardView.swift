import OneBoxCore
import OneBoxDesign
import SwiftUI

/// PositionCardView 是一张持仓卡。
struct PositionCardView: View {
    let position: BinancePosition
    let writesBlocked: Bool
    let blockReason: String
    let busy: BinanceBusy?
    let closeArmed: Bool
    let onToggleDetails: () -> Void
    let detailsOpen: Bool
    let onCloseTap: () -> Void
    let onCloseConfirm: () -> Void

    private var gauge: BinanceGauge { BinanceGauge.make(position: position) }
    private var idKey: String { position.id }

    var body: some View {
        OneBoxCard {
            VStack(alignment: .leading, spacing: Spacing.md) {
                header
                GaugeBarView(gauge: gauge)
                    .accessibilityIdentifier("binance.position.\(idKey).gauge")
                HStack {
                    DisclosureButton(
                        title: BinanceMessages.positionDetails, isExpanded: detailsOpen,
                        accessibilityIdentifier: "binance.position.\(idKey).details.toggle",
                        action: onToggleDetails
                    )
                    Spacer()
                    outlineClose
                }
                if detailsOpen {
                    detailsGrid
                    OneBoxButton(
                        closeArmed ? BinanceMessages.confirmCloseMaker : BinanceMessages.closeMaker,
                        variant: .primary,
                        isLoading: busy == .close
                    ) {
                        if closeArmed { onCloseConfirm() } else { onCloseTap() }
                    }
                    .disabled(writesBlocked || busy != nil)
                    .accessibilityIdentifier("binance.position.\(idKey).close.full")
                    if writesBlocked {
                        Text(blockReason)
                            .font(Typography.caption)
                            .foregroundStyle(.inkSoft)
                    }
                }
            }
        }
        .accessibilityIdentifier("binance.position.\(idKey)")
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(BinancePresentation.positionTitle(position.side))
                .font(Typography.cardTitle)
                .foregroundStyle(.ink)
            Text(position.symbol)
                .font(Typography.caption)
                .padding(.horizontal, Spacing.sm)
                .padding(.vertical, Spacing.xs)
                .background(Token.shade.opacity(0.06))
                .clipShape(Capsule())
            Spacer()
            Text(BinanceFormat.dollar(position.unrealized))
                .font(Typography.figure)
                .foregroundStyle(BinanceFormat.tone(position.unrealized).color)
                .accessibilityIdentifier("binance.position.\(idKey).pnl")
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

    private var detailsGrid: some View {
        let d = position.priceDecimals
        let q = position.qtyDecimals
        return LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.md), count: 3), spacing: Spacing.md
        ) {
            metric(
                BinanceMessages.quantityLabel, BinanceFormat.qty(position.qty, decimals: q) + " " + BinanceMessages.lots
            )
            metric(BinanceMessages.entryLabel, BinanceFormat.price(position.entry, decimals: d))
            metric(BinanceMessages.markLabel, BinanceFormat.price(position.mark, decimals: d))
            metric(BinanceMessages.roeLabel, BinanceFormat.percent(position.roe, sign: true))
            metric(
                BinanceMessages.targetLabel,
                position.target > 0 ? BinanceFormat.price(position.target, decimals: d) : Format.noFigure)
            metric(
                BinanceMessages.estCloseLabel,
                position.closePrice > 0 ? BinanceFormat.price(position.closePrice, decimals: d) : Format.noFigure,
                accent: position.closePrice > 0)
        }
    }

    private func metric(_ title: String, _ value: String, accent: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(title)
                .font(Typography.caption)
                .foregroundStyle(.inkSoft)
            Text(value)
                .font(Typography.rowDetail.weight(.semibold))
                .foregroundStyle(accent ? Token.link : Token.ink)
        }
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
                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.inkSoft)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(accessibilityIdentifier)
        .accessibilityValue(isExpanded ? "已展开" : "已折叠")
    }
}
