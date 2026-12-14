import Testing

@testable import ToolFund

/// 区间与统计的口径逐条对应 Web 的 `range.ts`，向量取自 `range.test.ts`。
struct FundRangeTests {
    private let points = [
        point("2025-12-31", daily: 0, total: 100, cost: 1000),
        point("2026-01-01", daily: 10, total: 110, cost: 1000),
        point("2026-01-15", daily: -5, total: 105, cost: 1000),
        point("2026-06-01", daily: 20, total: 300, cost: 2000),
    ]

    @Test("起始日：全部没有，今年从年初，滚动的往回数天")
    func cutoff() {
        #expect(FundRange.yearToDate.cutoff(today: "2026-06-15") == "2026-01-01")
        #expect(FundRange.days30.cutoff(today: "2026-06-15") == "2026-05-16")
        #expect(FundRange.days30.cutoff(today: "2026-01-05") == "2025-12-06")
        #expect(FundRange.days90.cutoff(today: "2026-06-15") == "2026-03-17")
        #expect(FundRange.days365.cutoff(today: "2026-06-15") == "2025-06-15")
        #expect(FundRange.all.cutoff(today: "2026-06-15") == nil)
        #expect(FundRange.days30.cutoff(today: "garbage") == nil, "今天写得不对就没有起始日，取全部")
    }

    @Test("五个区间的顺序、写法与服务端口径的键")
    func options() {
        #expect(FundRange.allCases.map(\.title) == ["近30天", "近90天", "近1年", "今年", "全部"])
        #expect(FundRange.allCases.map(\.rawValue) == ["30", "90", "365", "ytd", "all"])
    }

    @Test("今年：区间收益是最后一个点的累计收益，减去年前最近一个点的")
    func yearToDate() {
        let stats = FundRangeMath.stats(points, today: "2026-06-15", range: .yearToDate)
        #expect(stats.periodReturn == 200)
        #expect(stats.winDays == 2)
        #expect(stats.lossDays == 1)
        #expect(abs((stats.returnRate ?? 0) - 200.0 / 2000.0) < 1e-12)
        #expect(stats.filtered.map(\.date) == ["2026-01-01", "2026-01-15", "2026-06-01"])
    }

    @Test("起始日当天的点在区间里；之前的不在")
    func cutoffDayIsIncluded() {
        let kept = FundRangeMath.filter(points, today: "2026-01-31", range: .days30)
        #expect(kept.map(\.date) == ["2026-01-01", "2026-01-15", "2026-06-01"], "1 月 1 日正是 30 天前，算在里面")
        let dropped = FundRangeMath.filter(points, today: "2026-02-01", range: .days30)
        #expect(dropped.map(\.date) == ["2026-01-15", "2026-06-01"], "区间只有下限，起始日之前的才被去掉")
    }

    @Test("近 90 天：只剩 6 月 1 日这一点")
    func ninetyDays() {
        let filtered = FundRangeMath.filter(points, today: "2026-06-15", range: .days90)
        #expect(filtered.map(\.date) == ["2026-06-01"])
    }

    @Test("全部：所有点原样，基数是 0")
    func all() {
        let stats = FundRangeMath.stats(points, today: "2026-06-15", range: .all)
        #expect(stats.filtered == points)
        #expect(stats.periodReturn == 300)
        #expect(stats.winDays == 2 && stats.lossDays == 1)
    }

    @Test("起始日之前一个点也没有：基数按 0 算")
    func noPointBeforeTheStart() {
        let stats = FundRangeMath.stats(Array(points.dropFirst()), today: "2026-06-15", range: .yearToDate)
        #expect(stats.periodReturn == 300, "1 月 1 日之前没有点，不减任何东西")
    }

    @Test("基数取起始日之前最近的一个，遇到第一个不早于起始日的点就停")
    func baseStopsAtTheFirstPointOnOrAfterTheCutoff() {
        #expect(FundRangeMath.baseTotalReturn(points, before: "2026-01-01") == 100)
        #expect(FundRangeMath.baseTotalReturn(points, before: "2026-01-16") == 105)
        #expect(FundRangeMath.baseTotalReturn(points, before: "2025-12-31") == 0)
        #expect(FundRangeMath.baseTotalReturn([], before: "2026-01-01") == 0)
    }

    @Test("当日收益为零的天不算盈也不算亏")
    func zeroDaysAreNeither() {
        let stats = FundRangeMath.stats(points, today: "2026-06-15", range: .all)
        #expect(stats.winDays + stats.lossDays == 3, "四个点里有一个当日收益是 0")
    }

    @Test("成本不是正数时没有收益率")
    func noRateWithoutCost() {
        let free = [point("2026-06-01", daily: 20, total: 300, cost: 0)]
        #expect(FundRangeMath.stats(free, today: "2026-06-15", range: .all).returnRate == nil)
        let negative = [point("2026-06-01", daily: 20, total: 300, cost: -5)]
        #expect(FundRangeMath.stats(negative, today: "2026-06-15", range: .all).returnRate == nil)
    }

    @Test("区间里一个点也没有：全是零、没有收益率")
    func emptyRange() {
        let stats = FundRangeMath.stats(points, today: "2026-12-31", range: .days30)
        #expect(stats == RangeStats(periodReturn: 0, winDays: 0, lossDays: 0, returnRate: nil, filtered: []))
        #expect(FundRangeMath.stats([], today: "2026-12-31", range: .all).filtered.isEmpty)
    }

    @Test("按日期窗口算统计：与区间口径相同")
    func windowStats() {
        let stats = FundRangeMath.windowStats(points, from: "2026-01-01", through: "2026-01-15")
        #expect(stats.periodReturn == 5)
        #expect(stats.winDays == 1 && stats.lossDays == 1)
    }
}
