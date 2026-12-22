import Foundation
import OneBoxCore

/// BinanceStatTile 是统计里的一块：今日、本月、本年或累计的金额（带 $）与收益率，两种显示都按盈亏上色。
struct BinanceStatTile: Identifiable, Equatable {
    enum Key: String, Sendable {
        case today, month, year, total
    }

    let key: Key
    let label: String
    /// ratio 是带号的收益率，amount 是带号且带 `$` 的净盈亏。
    let ratio: String
    let amount: String
    let tone: BinanceTone

    var id: Key { key }
}

/// BinanceStatsPresentation 是顶部总余额卡里收益区域的文字，逐条对应 Web `BalanceCard.vue` 里的 `computed`；
/// 纯函数，不碰界面，所以能直接用单元测试验。
enum BinanceStatsPresentation {
    /// tiles 是四块统计，次序是今日、本月、本年、累计。
    static func tiles(_ stats: BinanceStats) -> [BinanceStatTile] {
        [
            tile(.today, BinanceStatsMessages.todayLabel, stats.today),
            tile(.month, BinanceStatsMessages.monthLabel, stats.month),
            tile(.year, BinanceStatsMessages.yearLabel, stats.year),
            tile(.total, BinanceStatsMessages.totalLabel, stats.total),
        ]
    }

    /// tileLabel 是读屏软件读一块统计的整句：只念此刻显示的那一项，补上单位。
    static func tileLabel(_ tile: BinanceStatTile, showPercent: Bool) -> String {
        showPercent
            ? "\(tile.label)，收益率 \(tile.ratio)"
            : "\(tile.label)，净盈亏 \(tile.amount)"
    }

    private static func tile(_ key: BinanceStatTile.Key, _ label: String, _ period: BinancePeriod) -> BinanceStatTile {
        BinanceStatTile(
            key: key, label: label, ratio: BinanceFormat.percent(period.ratio, sign: true),
            amount: BinanceFormat.dollar(period.pnl), tone: BinanceFormat.tone(period.pnl))
    }
}
