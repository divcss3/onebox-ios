import OneBoxDesign
import SwiftUI

/// StatsCardView 是「收益」与「历史」两块：本地账本算的四个周期的收益（今日、本月、本年、累计），和下面的盈亏日历，
/// 各是一张卡片，小标题在卡片外面。
/// 账本还没开始记账时统计与日历各有一句话占着位置，不画 0：一排零会被当成「今天没赚没亏」。
/// 它不依赖云服务：云服务连不上时，统计与日历照样在。
struct StatsCardView: View {
    let stats: BinanceStats?
    let history: BinanceHistory?

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xl) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                GroupedHeader(BinanceStatsMessages.title)
                    .padding(.horizontal, Spacing.lg)
                OneBoxCard {
                    if let stats {
                        StatsFiguresView(stats: stats)
                    } else {
                        Text(BinanceStatsMessages.pending)
                            .font(Typography.rowDetail)
                            .foregroundStyle(.inkSoft)
                            .accessibilityIdentifier("binance.stats.pending")
                    }
                }
            }
            VStack(alignment: .leading, spacing: Spacing.sm) {
                GroupedHeader(BinanceStatsMessages.historyTitle)
                    .padding(.horizontal, Spacing.lg)
                OneBoxCard {
                    if let history {
                        PnlCalendarView(history: history)
                    } else {
                        Text(BinanceStatsMessages.calendarLoading)
                            .font(Typography.rowDetail)
                            .foregroundStyle(.inkSoft)
                            .accessibilityIdentifier("binance.calendar.loading")
                    }
                }
            }
        }
        // 容器上的标识会盖掉子元素的，要配 `.contain`（见 docs/ios.md「标签栏与「更多」」一节里的坑）。
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("binance.stats")
    }
}

/// StatsFiguresView 是当前资金一行加四块统计：手机上两列两行；无障碍字号下一列，数字才放得下。
private struct StatsFiguresView: View {
    let stats: BinanceStats

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text(BinanceStatsPresentation.capital(stats))
                .font(Typography.rowDetail)
                .monospacedDigit()
                .foregroundStyle(.inkSoft)
                .accessibilityIdentifier("binance.stats.capital")
            tiles
        }
    }

    @ViewBuilder private var tiles: some View {
        let items = BinanceStatsPresentation.tiles(stats)
        if typeSize.isAccessibilitySize {
            VStack(spacing: Spacing.md) {
                ForEach(items) { StatTileView(tile: $0) }
            }
        } else {
            // 非惰性的 `Grid`：惰性容器只给屏幕上的格子生成无障碍元素，读屏软件与界面测试就看不到屏外的那几块。
            Grid(horizontalSpacing: Spacing.md, verticalSpacing: Spacing.md) {
                ForEach(Array(stride(from: 0, to: items.count, by: 2)), id: \.self) { start in
                    GridRow {
                        ForEach(items[start..<min(start + 2, items.count)]) { StatTileView(tile: $0) }
                    }
                }
            }
        }
    }
}

/// StatTileView 是一块统计：标签、带号的收益率（大）、带号的净盈亏（小），后两行按盈亏上色（涨红跌绿，读作 0.00 的不上色）。
/// 底色用 `canvas`：卡片是 `surface`，嵌在里面的小块取页面底色，浅色深色下都分得出来。
private struct StatTileView: View {
    let tile: BinanceStatTile

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(tile.label)
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
            Text(verbatim: tile.ratio)
                .font(Typography.figure)
                .foregroundStyle(tile.tone.color)
                // 数字不折行：长了就缩一点。
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(verbatim: tile.amount)
                .font(Typography.rowDetail.monospacedDigit())
                .foregroundStyle(tile.tone.color)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .padding(Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.canvas, in: .rect(cornerRadius: Radius.control))
        // 合并的标签会用顿号连起来，两个光秃秃的数字也听不出是什么：写成一句。
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(BinanceStatsPresentation.tileLabel(tile))
        .accessibilityIdentifier("binance.stats.tile.\(tile.key.rawValue)")
    }
}
