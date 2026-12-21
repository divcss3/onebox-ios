import Foundation
import OneBoxCore

/// BinanceStatTile 是统计里的一块：今日、本月、本年或累计的收益率与净盈亏，两行都按盈亏上色。
struct BinanceStatTile: Identifiable, Equatable {
    enum Key: String, Sendable {
        case today, month, year, total
    }

    let key: Key
    let label: String
    /// ratio 是带号的收益率，amount 是带号的净盈亏（美元）。
    let ratio: String
    let amount: String
    let tone: BinanceTone

    var id: Key { key }
}

/// BinanceStatsPresentation 是「收益」卡上的文字，逐条对应 Web `StatsCard.vue` 里的 `computed`；
/// 纯函数，不碰界面，所以能直接用单元测试验。
enum BinanceStatsPresentation {
    /// capital 是统计上面的一行：当前资金与起始资金。
    static func capital(_ stats: BinanceStats) -> String {
        BinanceStatsMessages.capital(
            current: BinanceFormat.money(stats.capital), start: BinanceFormat.money(stats.startCapital))
    }

    /// tiles 是四块统计，次序是今日、本月、本年、累计。
    static func tiles(_ stats: BinanceStats) -> [BinanceStatTile] {
        [
            tile(.today, BinanceStatsMessages.todayLabel, stats.today),
            tile(.month, BinanceStatsMessages.monthLabel, stats.month),
            tile(.year, BinanceStatsMessages.yearLabel, stats.year),
            tile(.total, BinanceStatsMessages.totalLabel, stats.total),
        ]
    }

    /// tileLabel 是读屏软件读一块统计的整句：两个数字光念出来分不清是什么，补上「收益率」与单位。
    static func tileLabel(_ tile: BinanceStatTile) -> String {
        "\(tile.label)，收益率 \(tile.ratio)，\(tile.amount) 美元"
    }

    private static func tile(_ key: BinanceStatTile.Key, _ label: String, _ period: BinancePeriod) -> BinanceStatTile {
        BinanceStatTile(
            key: key, label: label, ratio: BinanceFormat.percent(period.ratio, sign: true),
            amount: BinanceFormat.money(period.pnl, sign: true), tone: BinanceFormat.tone(period.pnl))
    }
}
