import Foundation

/// FundRange 是收益曲线可选的区间：最近 30 天、90 天、一年、今年以来、全部。对应 Web 的 `range.ts`。
enum FundRange: String, CaseIterable, Sendable {
    case days30 = "30"
    case days90 = "90"
    case days365 = "365"
    case yearToDate = "ytd"
    case all

    /// cutoff 是区间的起始日（含）：日期不早于它的点才在区间里；`all`（以及「今天」写法不对）没有起始日。
    func cutoff(today: String) -> String? {
        switch self {
        case .all: nil
        case .yearToDate: FundDates.yearStart(today)
        case .days30: FundDates.addingDays(today, -30)
        case .days90: FundDates.addingDays(today, -90)
        case .days365: FundDates.addingDays(today, -365)
        }
    }
}

extension FundRange {
    /// title 是区间选择器里的文字。
    var title: String {
        switch self {
        case .days30: FundReturnMessages.range30
        case .days90: FundReturnMessages.range90
        case .days365: FundReturnMessages.range365
        case .yearToDate: FundReturnMessages.rangeYearToDate
        case .all: FundReturnMessages.rangeAll
        }
    }
}

/// RangeStats 是一个区间的收益统计，同时带着区间里的点（曲线就画它们）。
struct RangeStats: Equatable {
    /// periodReturn 是区间收益：区间最后一个点的累计收益，减去区间开始前最近一个点的累计收益（没有就按 0 算）。
    let periodReturn: Double
    /// winDays 与 lossDays 是当日收益为正与为负的天数；零不算。
    let winDays: Int
    let lossDays: Int
    /// returnRate 是区间收益除以区间最后一个点的成本；成本不是正数时没有收益率。
    let returnRate: Double?
    let filtered: [FundHistoryPoint]
}

enum FundRangeMath {
    /// filter 取区间里的点，保持原来的顺序。
    static func filter(_ points: [FundHistoryPoint], today: String, range: FundRange) -> [FundHistoryPoint] {
        guard let cutoff = range.cutoff(today: today) else { return points }
        return points.filter { !FundDates.isBefore($0.date, cutoff) }
    }

    /// baseTotalReturn 是起始日之前最近一个点的累计收益；那之前一个点都没有就是 0。
    /// 点按日期升序，遇到第一个不早于起始日的点就停。
    static func baseTotalReturn(_ points: [FundHistoryPoint], before cutoff: String) -> Double {
        var last: FundHistoryPoint?
        for point in points {
            if FundDates.isBefore(point.date, cutoff) {
                last = point
            } else {
                break
            }
        }
        return last?.totalReturn ?? 0
    }

    static func stats(_ points: [FundHistoryPoint], today: String, range: FundRange) -> RangeStats {
        let filtered = filter(points, today: today, range: range)
        return windowStats(points, filtered: filtered, baseBefore: range.cutoff(today: today))
    }

    /// windowStats 按闭区间 [起, 止] 算盈亏：`filtered` 是窗口里的点（升序），`baseBefore` 取窗口开始前最近一天的累计收益。
    static func windowStats(
        _ points: [FundHistoryPoint], filtered: [FundHistoryPoint], baseBefore start: String?
    ) -> RangeStats {
        guard let last = filtered.last else {
            return RangeStats(periodReturn: 0, winDays: 0, lossDays: 0, returnRate: nil, filtered: [])
        }
        let base = start.map { baseTotalReturn(points, before: $0) } ?? 0
        let periodReturn = last.totalReturn - base
        let winDays = filtered.filter { $0.daily > 0 }.count
        let lossDays = filtered.filter { $0.daily < 0 }.count
        return RangeStats(
            periodReturn: periodReturn, winDays: winDays, lossDays: lossDays,
            returnRate: last.cost > 0 ? periodReturn / last.cost : nil, filtered: filtered)
    }

    /// windowStats 取 `from`（含）到 `through`（含）之间的净值日；`from` 为 nil 时从最早的点开始。
    static func windowStats(
        _ points: [FundHistoryPoint], from start: String?, through end: String
    ) -> RangeStats {
        let filtered =
            points.filter { point in
                if let start, FundDates.isBefore(point.date, start) { return false }
                if FundDates.isBefore(end, point.date) { return false }
                return true
            }
        return windowStats(points, filtered: filtered, baseBefore: start)
    }
}
