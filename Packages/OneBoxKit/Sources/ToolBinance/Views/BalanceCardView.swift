import OneBoxCore
import OneBoxDesign
import SwiftUI

/// BalanceCardView 是页面顶部的账户总余额卡：钱包余额以 `$` 显示，点一下总余额展开本地账本算出的收益统计。
/// 统计默认收起，没有展开收起图标：展开后今日收益一行，下面本月、本年、累计三列；点任意一块四块一起切换金额与百分比。
struct BalanceCardView: View {
    let balance: BinanceAccountBalance?
    let error: String
    let stats: BinanceStats?
    let showsStats: Bool
    @State private var expanded = false

    var body: some View {
        OneBoxCard {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    Text(BinanceMessages.totalBalance)
                        .font(Typography.rowDetail)
                        .foregroundStyle(.inkSoft)
                    Spacer(minLength: Spacing.sm)
                    if let balance {
                        Text(verbatim: BinanceBalanceFormat.dollar(balance.total))
                            .font(Typography.figure)
                            .foregroundStyle(.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            .accessibilityIdentifier("binance.balance.total")
                    } else {
                        Text(verbatim: Format.noFigure)
                            .font(Typography.figure)
                            .foregroundStyle(.ink)
                            .accessibilityIdentifier("binance.balance.total")
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture { expanded.toggle() }
                if !error.isEmpty {
                    Text(error)
                        .font(Typography.rowDetail)
                        .foregroundStyle(.danger)
                        .accessibilityIdentifier("binance.balance.error")
                }
                if expanded {
                    if let stats {
                        BalanceStatsView(stats: stats)
                            .padding(.top, Spacing.xs)
                    } else if showsStats {
                        Text(BinanceStatsMessages.pending)
                            .font(Typography.rowDetail)
                            .foregroundStyle(.inkSoft)
                            .padding(.top, Spacing.sm)
                            .accessibilityIdentifier("binance.stats.pending")
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("binance.balance.card")
    }
}

/// BalanceStatsView 是余额卡里的四块收益统计：今日一行，下面三列；四块共用同一个显示模式。
private struct BalanceStatsView: View {
    let stats: BinanceStats
    @State private var showPercent = false

    var body: some View {
        let tiles = BinanceStatsPresentation.tiles(stats)
        let today = tiles[0]
        let rest = Array(tiles.dropFirst())
        VStack(alignment: .leading, spacing: Spacing.md) {
            Divider()
                .overlay(Token.shade.opacity(0.08))
            Button {
                showPercent.toggle()
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    HStack(spacing: Spacing.sm) {
                        Circle()
                            .fill(today.tone.color)
                            .frame(width: 7, height: 7)
                        Text(BinanceStatsMessages.todayIncome)
                            .font(Typography.rowDetail)
                            .foregroundStyle(.inkSoft)
                    }
                    Spacer(minLength: Spacing.sm)
                    Text(verbatim: showPercent ? today.ratio : today.amount)
                        .font(Typography.figure)
                        .foregroundStyle(today.tone.color)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(BinanceStatsPresentation.tileLabel(today, showPercent: showPercent))
            .accessibilityIdentifier("binance.stats.tile.\(today.key.rawValue)")

            Divider()
                .overlay(Token.shade.opacity(0.08))

            HStack(alignment: .top, spacing: 0) {
                ForEach(Array(rest.enumerated()), id: \.element.key) { index, tile in
                    if index > 0 {
                        Rectangle()
                            .fill(Token.shade.opacity(0.08))
                            .frame(width: 1)
                            .padding(.vertical, 2)
                    }
                    Button {
                        showPercent.toggle()
                    } label: {
                        VStack(spacing: Spacing.xs) {
                            Text(tile.label)
                                .font(Typography.rowDetail)
                                .foregroundStyle(.inkSoft)
                            Text(verbatim: showPercent ? tile.ratio : tile.amount)
                                .font(Typography.rowTitle.weight(.medium))
                                .foregroundStyle(tile.tone.color)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(BinanceStatsPresentation.tileLabel(tile, showPercent: showPercent))
                    .accessibilityIdentifier("binance.stats.tile.\(tile.key.rawValue)")
                }
            }
        }
    }
}
