import Foundation
import OneBoxCore

/// ReturnReadout 是曲线下方读数一行的内容：哪一天、累计收益多少。
struct ReturnReadout: Equatable {
    let date: String
    let value: Double
}

/// FundReturnPresentation 把收益卡上要显示与要读出来的文字集中在一处：这些都是纯函数，不用界面就能测。
enum FundReturnPresentation {
    // MARK: 统计

    static func periodReturn(_ stats: RangeStats) -> String { FundFormat.money(stats.periodReturn, sign: true) }

    static func winLoss(_ stats: RangeStats) -> String {
        FundReturnMessages.winLossText(win: stats.winDays, loss: stats.lossDays)
    }

    /// rate 是区间收益率「1.23%」；成本不是正数时没有这一项。百分号前两位小数，与 Web 的 `toFixed(2)` 同一个口径。
    static func rate(_ stats: RangeStats) -> String? {
        stats.returnRate.map { Format.toFixed($0 * 100, 2) + "%" }
    }

    static func periodReturn(_ stats: CalendarPeriodStats) -> String {
        FundFormat.money(stats.periodReturn, sign: true)
    }

    static func winLoss(_ stats: CalendarPeriodStats) -> String {
        FundReturnMessages.winLossText(win: stats.winDays, loss: stats.lossDays)
    }

    static func rate(_ stats: CalendarPeriodStats) -> String? {
        stats.returnRate.map { Format.toFixed($0 * 100, 2) + "%" }
    }

    // MARK: 曲线

    /// labels 是横轴上每一天的写法：日期去掉年份，「12-05」。
    static func labels(_ points: [FundHistoryPoint]) -> [String] {
        points.map { String($0.date.dropFirst(5)) }
    }

    /// readout 是选中那一天的读数；没选或选的位置已经不在区间里（数据换了）就是 nil。
    static func readout(_ points: [FundHistoryPoint], selected: Int?) -> ReturnReadout? {
        guard let selected, points.indices.contains(selected) else { return nil }
        return ReturnReadout(date: points[selected].date, value: points[selected].totalReturn)
    }

    /// readoutText 是读数一行的整句：「2026-12-05 · +123.45」。
    static func readoutText(_ readout: ReturnReadout) -> String {
        "\(readout.date) · \(FundFormat.money(readout.value, sign: true))"
    }

    /// chartSummary 是整张曲线对读屏软件的一句话：画出来的线没有文字可读，这一句说出起止与高低。
    static func chartSummary(_ points: [FundHistoryPoint]) -> String {
        guard let first = points.first, let last = points.last else { return FundReturnMessages.noData }
        let values = points.map(\.totalReturn)
        var text = "\(FundReturnMessages.chartLabel)，\(points.count) 天，"
        text += "\(first.date) 是 \(FundFormat.money(first.totalReturn, sign: true))，"
        text += "\(last.date) 是 \(FundFormat.money(last.totalReturn, sign: true))"
        if let high = values.indices.max(by: { values[$0] < values[$1] }),
            let low = values.indices.min(by: { values[$0] < values[$1] }), high != low
        {
            text += "；最高 \(points[high].date) \(FundFormat.money(values[high], sign: true))"
            text += "，最低 \(points[low].date) \(FundFormat.money(values[low], sign: true))"
        }
        return text + "。"
    }

    // MARK: 日历

    /// weekdayName 是「周几」，日期写得不对返回空串。
    static func weekdayName(_ date: String) -> String {
        guard let weekday = FundDates.weekday(date) else { return "" }
        return FundReturnMessages.weekdayNames[weekday]
    }

    /// cellDetail 是点一格之后显示的两行说明；第二行只有有记录的一天才有。补位的格子没有说明。
    static func cellDetail(_ cell: CalendarCell, point: FundHistoryPoint?) -> (title: String, detail: String?)? {
        let heading = "\(cell.date) \(weekdayName(cell.date))"
        switch cell.kind {
        case .pad:
            return nil
        case .rest:
            return (heading + " · " + FundReturnMessages.restDay, nil)
        case .dash:
            return (heading + " · " + FundReturnMessages.pendingNav, nil)
        case .blank:
            return (heading + " · " + FundReturnMessages.noRecord, nil)
        case .pl:
            let daily = cell.daily ?? 0
            let title = "\(heading) · \(FundMessages.dailyLabel) \(FundFormat.money(daily, sign: true))"
            guard let point else { return (title, nil) }
            let detail =
                "\(FundMessages.totalLabel) \(FundFormat.money(point.totalReturn, sign: true))"
                + " · \(FundMessages.valueLabel) \(FundFormat.money(point.value))"
            return (title, detail)
        }
    }

    /// cellLabel 是一格对读屏软件的整句；格子里的字是缩写，这里读完整的数。
    static func cellLabel(_ cell: CalendarCell) -> String {
        guard let detail = cellDetail(cell, point: nil) else { return "" }
        return detail.title + (cell.isToday ? "（\(FundReturnMessages.todayMark)）" : "")
    }

    /// monthDetail 是年视图里点一个月之后的说明；这个月没有记录就说没有记录。
    static func monthDetail(year: Int, cell: YearMonthCell) -> String {
        let name = "\(year)年\(FundReturnMessages.monthName(cell.month))"
        guard let total = cell.total else { return "\(name) · \(FundReturnMessages.noRecord)" }
        return "\(name) · \(FundMessages.dailyLabel) \(FundFormat.money(total, sign: true))"
    }
}
