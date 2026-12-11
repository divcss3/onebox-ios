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

/// BinanceCalendarSummary 是日历下面的合计。金额与收益率各自上色，所以整句分成几段；`text` 是连起来的整句。
enum BinanceCalendarSummary: Equatable {
    case figures(lead: String, amount: String, middle: String, ratio: String, tone: BinanceTone)
    case noTrades(String)

    var text: String {
        switch self {
        case .figures(let lead, let amount, let middle, let ratio, _): lead + amount + middle + ratio
        case .noTrades(let text): text
        }
    }
}

/// BinanceStatsPresentation 是「收益」卡上的文字，逐条对应 Web `StatsCard.vue` 与 `PnlCalendar.vue` 里的 `computed`；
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

    /// dayDetail 是一天（或一个月）的明细：「2026-12-01：+8.45 美元，收益率 +0.85%」；点一格之后写在日历上面。
    static func dayDetail(label: String, pnl: Double, ratio: Double) -> String {
        BinanceStatsMessages.dayDetail(
            date: label, amount: BinanceFormat.money(pnl, sign: true), ratio: BinanceFormat.percent(ratio, sign: true))
    }

    /// cellLabel 是读屏软件读月历里一格的整句：有流水的一天读明细，其余只读日期；今天那一格补一句。
    static func cellLabel(_ cell: BinanceCalendarCell) -> String {
        var label = cell.date
        if cell.kind == .pnl, let pnl = cell.pnl, let ratio = cell.ratio {
            label = dayDetail(label: cell.date, pnl: pnl, ratio: ratio)
        }
        return cell.isToday ? "\(label)（\(BinanceStatsMessages.todayMark)）" : label
    }

    /// monthLabel 是读屏软件读年历里一个月的整句：「11月 盈利 185.4」；没有流水的月份只读月份。
    static func monthLabel(_ cell: BinanceYearMonth) -> String {
        let name = BinanceStatsMessages.monthName(cell.month)
        guard let pnl = cell.pnl else { return name }
        let sense = BinanceFormat.calendarSense(pnl)
        return [name, sense, BinanceFormat.calendarPnl(pnl)].filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// summary 是日历下面的合计：金额与收益率取绝对值，盈亏用「盈利」「亏损」两个字说（颜色看不见的人也读得到）。
    /// 词与颜色都按一位小数的口径定（同格子里一致），所以 0.04 美元的合计显示成 `0.04`、却不说盈利也不上色。
    static func summary(_ period: BinancePeriod?, title: String) -> BinanceCalendarSummary {
        guard let period else { return .noTrades(BinanceStatsMessages.noTrades(title: title)) }
        return .figures(
            lead: BinanceStatsMessages.summaryLead(title: title, sense: BinanceFormat.calendarSense(period.pnl)),
            amount: BinanceFormat.money(abs(period.pnl)), middle: BinanceStatsMessages.summaryMiddle,
            ratio: BinanceFormat.percent(abs(period.ratio)), tone: BinanceFormat.calendarTone(period.pnl))
    }

    private static func tile(_ key: BinanceStatTile.Key, _ label: String, _ period: BinancePeriod) -> BinanceStatTile {
        BinanceStatTile(
            key: key, label: label, ratio: BinanceFormat.percent(period.ratio, sign: true),
            amount: BinanceFormat.money(period.pnl, sign: true), tone: BinanceFormat.tone(period.pnl))
    }
}
