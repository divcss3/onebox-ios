import Foundation

/// BinanceCalendarCellKind 是月历里一格的种类。
enum BinanceCalendarCellKind: Sendable, Equatable {
    /// pad 是首行为了对齐周一而补的空位。
    case pad
    /// blank 是什么也不写的一天：记账之前、今天之后、或那天没有任何已实现盈亏或手续费。
    case blank
    /// pnl 是有收入流水的一天：写净盈亏。
    case pnl
}

/// BinanceCalendarCell 是月历里的一格。
struct BinanceCalendarCell: Identifiable, Equatable {
    /// id 是格子在月历里的序号：补位的格子没有日期，不能拿日期当编号。
    let id: Int
    let kind: BinanceCalendarCellKind
    let day: Int
    let date: String
    /// pnl 与 ratio 只在 `pnl` 格里有：当天净盈亏与收益率（0.0123 表示 1.23%）。
    let pnl: Double?
    let ratio: Double?
    let isToday: Bool
}

/// BinanceYearMonth 是年历里一个月：有流水的月份给出净盈亏与收益率，其余为 nil。
struct BinanceYearMonth: Equatable {
    let month: Int
    let pnl: Double?
    let ratio: Double?
}

/// BinanceCalendar 是盈亏日历的算法，逐条对应 Web 的 `calendar.ts`。日期都是云服务给的北京日，当作纯日历日处理，
/// 不经过手机的时区：手机在哪个时区，日历上的「今天」都是云服务说的那一天。
enum BinanceCalendar {
    /// dayMap 把逐日的列表整理成「日期 → 那一天」，日历按日期查；日期重复时后面的盖掉前面的。
    static func dayMap(_ days: [BinanceCalendarDay]) -> [String: BinanceCalendarDay] {
        Dictionary(days.map { ($0.date, $0) }, uniquingKeysWith: { _, later in later })
    }

    /// monthCells 排一个月的格子：周一到周日七列，首行用 `pad` 补齐。有收入流水的日子是 `pnl` 格，其余是 `blank`。
    /// 记账起点之前与今天之后的日子即使列表里有也不算（`counted`）。月份不在 1 到 12 之间时没有格子。
    static func monthCells(
        year: Int, month: Int, today: String, first: String, byDate: [String: BinanceCalendarDay]
    ) -> [BinanceCalendarCell] {
        guard (1...12).contains(month) else { return [] }
        var cells: [BinanceCalendarCell] = []
        for _ in 0..<BinanceDates.weekdayIndex(year, month, 1) {
            cells.append(
                BinanceCalendarCell(
                    id: cells.count, kind: .pad, day: 0, date: "", pnl: nil, ratio: nil, isToday: false))
        }
        for day in 1...BinanceDates.daysInMonth(year, month) {
            let date = BinanceDates.format(year, month, day)
            let record = byDate[date]
            // 日期是定宽的 `YYYY-MM-DD`，字典序就是日历顺序。
            let counted = record != nil && date >= first && date <= today
            cells.append(
                BinanceCalendarCell(
                    id: cells.count, kind: counted ? .pnl : .blank, day: day, date: date,
                    pnl: counted ? record?.pnl : nil, ratio: counted ? record?.ratio : nil, isToday: date == today))
        }
        return cells
    }

    /// yearMonths 是一年十二个月：`months` 里标签落在这一年的月份给出净盈亏与收益率。
    static func yearMonths(year: Int, months: [BinancePeriod]) -> [BinanceYearMonth] {
        var cells = (1...12).map { BinanceYearMonth(month: $0, pnl: nil, ratio: nil) }
        for period in months {
            guard let parts = BinanceDates.monthParts(period.label), parts.year == year else { continue }
            cells[parts.month - 1] = BinanceYearMonth(month: parts.month, pnl: period.pnl, ratio: period.ratio)
        }
        return cells
    }

    /// summary 是当前这一页的合计：直接取云服务按月、按年汇总好的那一项，和上面的「本月」「本年」同一个口径；没有就是 nil。
    static func summary(history: BinanceHistory, mode: BinanceCalendarMode, year: Int, month: Int) -> BinancePeriod? {
        switch mode {
        case .month:
            let label = BinanceStatsMessages.monthTitle(year: year, month: month)
            return history.months.first { $0.label == label }
        case .year:
            return history.years.first { $0.label == String(year) }
        }
    }

    // MARK: 翻页

    /// canGoToPreviousMonth：记账起点所在的月之前没有可看的了。
    static func canGoToPreviousMonth(year: Int, month: Int, first: String) -> Bool {
        guard let start = BinanceDates.parts(first) else { return false }
        return year > start.year || (year == start.year && month > start.month)
    }

    /// canGoToNextMonth：今天所在的月之后没有可看的了。
    static func canGoToNextMonth(year: Int, month: Int, today: String) -> Bool {
        guard let now = BinanceDates.parts(today) else { return false }
        return year < now.year || (year == now.year && month < now.month)
    }

    static func canGoToPreviousYear(year: Int, first: String) -> Bool {
        guard let start = BinanceDates.parts(first) else { return false }
        return year > start.year
    }

    static func canGoToNextYear(year: Int, today: String) -> Bool {
        guard let now = BinanceDates.parts(today) else { return false }
        return year < now.year
    }

    /// shiftMonth 往前或往后翻若干个月，跨年时年份跟着变。
    static func shiftMonth(year: Int, month: Int, by delta: Int) -> (year: Int, month: Int) {
        var (years, months) = (year * 12 + (month - 1) + delta).quotientAndRemainder(dividingBy: 12)
        // 余数带着被除数的正负：往前翻过了一月时余数是负的，借一年回来。
        if months < 0 {
            years -= 1
            months += 12
        }
        return (years, months + 1)
    }
}
