import Foundation

/// CalendarCellKind 是月历里一格的种类。
enum CalendarCellKind: Sendable, Equatable {
    /// pad 是首行为了对齐周一到周五而补的空位。
    case pad
    /// blank 是什么也不写的一天：首条记录之前、今天之后、或组合里没有这一天的点。
    case blank
    /// rest 是休息日（休市或没有净值），将来的也提前标出来。
    case rest
    /// dash 是净值还没公布的一天：晚于最新净值日、不晚于今天。
    case dash
    /// pl 是有当日收益的一天。
    case pl
}

/// CalendarCell 是月历里的一格。
struct CalendarCell: Identifiable, Equatable {
    /// id 是格子在月历里的序号：补位的格子没有日期，不能拿日期当编号。
    let id: Int
    let kind: CalendarCellKind
    let day: Int
    let date: String
    let daily: Double?
    let isToday: Bool
}

/// YearMonthCell 是年历里一个月的合计；这个月没有任何记录时合计是 nil。
struct YearMonthCell: Equatable {
    let month: Int
    let total: Double?
}

/// CalendarPeriodStats 是月视图或年视图上一期的盈亏统计（当日收益之和、盈亏天数、收益率）。
struct CalendarPeriodStats: Equatable {
    let periodReturn: Double
    let winDays: Int
    let lossDays: Int
    let returnRate: Double?
}

/// FundCalendar 是盈亏日历的算法，逐条对应 Web 的 `calendar.ts`：月视图只排周一到周五，年视图按月合计当日收益。
enum FundCalendar {
    /// buildMonthCells 排一个月的格子：周末不排，首行用 `pad` 补到周一对齐。
    /// 一天的种类按这个顺序判定：首条记录之前是 `blank`；休息日是 `rest`（将来的也标：美国休市日、节假日是提前就知道的，不用等那天到来）；
    /// 今天之后是 `blank`；有当日收益是 `pl`；晚于最新净值日是 `dash`；其余（组合当时没有持仓、但别的基金有净值的工作日）是 `blank`，不编造一个 0。
    static func monthCells(
        year: Int, month: Int, today: String, firstDate: String?, latestDate: String?,
        dailyByDate: [String: Double], restDays: Set<String>
    ) -> [CalendarCell] {
        var cells: [CalendarCell] = []
        var column = 0
        func append(_ kind: CalendarCellKind, day: Int, date: String, daily: Double? = nil, isToday: Bool = false) {
            cells.append(
                CalendarCell(id: cells.count, kind: kind, day: day, date: date, daily: daily, isToday: isToday))
        }
        for day in 1...FundDates.daysInMonth(year, month) {
            let date = FundDates.format(year, month, day)
            guard let weekday = FundDates.weekday(date), weekday != 0, weekday != 6 else { continue }
            while column < weekday - 1 {
                append(.pad, day: 0, date: "")
                column += 1
            }
            column += 1
            let isToday = date == today
            if let firstDate, FundDates.isBefore(date, firstDate) {
                append(.blank, day: day, date: date, isToday: isToday)
            } else if restDays.contains(date) {
                append(.rest, day: day, date: date, isToday: isToday)
            } else if FundDates.isBefore(today, date) {
                append(.blank, day: day, date: date, isToday: isToday)
            } else if let pl = dailyByDate[date] {
                append(.pl, day: day, date: date, daily: pl, isToday: isToday)
            } else if let latestDate, FundDates.isBefore(latestDate, date) {
                append(.dash, day: day, date: date, isToday: isToday)
            } else {
                append(.blank, day: day, date: date, isToday: isToday)
            }
        }
        return cells
    }

    /// yearMonths 是一年十二个月各自的当日收益合计。
    static func yearMonths(year: Int, points: [FundHistoryPoint]) -> [YearMonthCell] {
        var totals = [Double](repeating: 0, count: 12)
        var has = [Bool](repeating: false, count: 12)
        let prefix = "\(year)-"
        for point in points where point.date.hasPrefix(prefix) {
            guard let month = FundDates.strictParts(point.date)?.month, (1...12).contains(month) else { continue }
            totals[month - 1] += point.daily
            has[month - 1] = true
        }
        return (1...12).map { YearMonthCell(month: $0, total: has[$0 - 1] ? totals[$0 - 1] : nil) }
    }

    /// monthStats 算某个月的盈亏：窗口末累计减月初前最近一天的累计，盈/亏天数按当日收益符号；收益率用窗口末成本。
    static func monthStats(_ points: [FundHistoryPoint], year: Int, month: Int) -> CalendarPeriodStats {
        periodStats(points, year: year, month: month)
    }

    /// yearStats 算某一年的盈亏；口径与 `monthStats` 相同（窗口末累计减年初前最近一天的累计）。
    static func yearStats(_ points: [FundHistoryPoint], year: Int) -> CalendarPeriodStats {
        let start = FundDates.format(year, 1, 1)
        let end = FundDates.format(year, 12, 31)
        return calendarPeriodStats(FundRangeMath.windowStats(points, from: start, through: end))
    }

    private static func periodStats(_ points: [FundHistoryPoint], year: Int, month: Int) -> CalendarPeriodStats {
        let start = FundDates.format(year, month, 1)
        let end = FundDates.format(year, month, FundDates.daysInMonth(year, month))
        return calendarPeriodStats(FundRangeMath.windowStats(points, from: start, through: end))
    }

    private static func calendarPeriodStats(_ stats: RangeStats) -> CalendarPeriodStats {
        CalendarPeriodStats(
            periodReturn: stats.periodReturn, winDays: stats.winDays, lossDays: stats.lossDays,
            returnRate: stats.returnRate)
    }

    /// defaultSelectedDate 是月视图打开或翻页后的默认选中：这个月里有「今天」就选今天，否则选这个月最后一个有净值日的日子。
    static func defaultSelectedDate(
        year: Int, month: Int, today: String, points: [FundHistoryPoint], cells: [CalendarCell]
    ) -> String? {
        let prefix = FundReturnMessages.monthTitle(year: year, month: month) + "-"
        if today.hasPrefix(prefix), cells.contains(where: { $0.date == today && $0.kind != .pad }) {
            return today
        }
        return points.last { $0.date.hasPrefix(prefix) }?.date
    }

    /// dailyByDate 把点整理成「日期 → 当日收益」，日历按日期查。
    static func dailyByDate(_ points: [FundHistoryPoint]) -> [String: Double] {
        var result: [String: Double] = [:]
        for point in points { result[point.date] = point.daily }
        return result
    }

    // MARK: 翻页

    /// canGoToPreviousMonth：最早一条记录所在的月之前没有可看的了；没有记录就不能往前翻。
    static func canGoToPreviousMonth(year: Int, month: Int, firstDate: String?) -> Bool {
        guard let first = firstDate.flatMap(FundDates.strictParts) else { return false }
        return year > first.year || (year == first.year && month > first.month)
    }

    /// canGoToNextMonth：今天所在的月之后没有可看的了。
    static func canGoToNextMonth(year: Int, month: Int, today: String) -> Bool {
        guard let now = FundDates.strictParts(today) else { return false }
        return year < now.year || (year == now.year && month < now.month)
    }

    static func canGoToPreviousYear(year: Int, firstDate: String?) -> Bool {
        guard let first = firstDate.flatMap(FundDates.strictParts) else { return false }
        return year > first.year
    }

    static func canGoToNextYear(year: Int, today: String) -> Bool {
        guard let now = FundDates.strictParts(today) else { return false }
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
