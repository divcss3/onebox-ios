import OneBoxDesign
import SwiftUI

/// StatsCardView 是「收益」卡：本地账本算的四个周期的收益（今日、本月、本年、累计）。
/// 账本还没开始记账时有一句话占着位置，不画 0：一排零会被当成「今天没赚没亏」。
/// 默认显示带 $ 的金额，点任意一块四块一起切到百分比显示，再点切回金额。
/// 它不依赖云服务：云服务连不上时统计照样在。
struct StatsCardView: View {
    let stats: BinanceStats?

    var body: some View {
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
        // 容器上的标识会盖掉子元素的，要配 `.contain`（见 docs/ios.md「标签栏与「更多」」一节里的坑）。
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("binance.stats")
    }
}

/// StatsFiguresView 是四块统计：手机上两列两行；四块共用同一个显示模式。
private struct StatsFiguresView: View {
    let stats: BinanceStats
    @State private var showPercent = false

    var body: some View {
        let items = BinanceStatsPresentation.tiles(stats)
        // 非惰性的 `Grid`：惰性容器只给屏幕上的格子生成无障碍元素，读屏软件与界面测试就看不到屏外的那几块。
        Grid(horizontalSpacing: Spacing.md, verticalSpacing: Spacing.md) {
            ForEach(Array(stride(from: 0, to: items.count, by: 2)), id: \.self) { start in
                GridRow {
                    ForEach(items[start..<min(start + 2, items.count)]) { item in
                        StatTileView(tile: item, showPercent: showPercent) {
                            showPercent.toggle()
                        }
                    }
                }
            }
        }
    }
}

/// StatTileView 是一块统计：标签与金额（带 $）或收益率，按盈亏上色（涨红跌绿，读作 0.00 的不上色）。
/// 整块是一个按钮：点任意一块，四块一起切换金额与百分比。
/// 底色用 `canvas`：卡片是 `surface`，嵌在里面的小块取页面底色，浅色深色下都分得出来。
private struct StatTileView: View {
    let tile: BinanceStatTile
    let showPercent: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(tile.label)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                Text(verbatim: showPercent ? tile.ratio : tile.amount)
                    .font(Typography.figure)
                    .foregroundStyle(tile.tone.color)
                    // 数字不折行：长了就缩一点。
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .padding(Spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.canvas, in: .rect(cornerRadius: Radius.control))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(BinanceStatsPresentation.tileLabel(tile, showPercent: showPercent))
        .accessibilityIdentifier("binance.stats.tile.\(tile.key.rawValue)")
    }
}
