import Testing

@testable import ToolFund

/// 日历的口径逐条对应 Web 的 `calendar.ts`，向量取自 `calendar.test.ts` 与 `ProfitCalendar.test.ts`。
struct FundCalendarTests {
    private func cells(
        _ year: Int, _ month: Int, today: String, first: String?, latest: String?, daily: [String: Double] = [:],
        rest: [String] = []
    ) -> [CalendarCell] {
        FundCalendar.monthCells(
            year: year, month: month, today: today, firstDate: first, latestDate: latest, dailyByDate: daily,
            restDays: Set(rest))
    }

    private func cell(_ cells: [CalendarCell], _ date: String) -> CalendarCell? {
        cells.first { $0.date == date }
    }

    // MARK: 月视图

    @Test("休息日、净值未公布、没记录与有收益各是各的种类；不编造零")
    func kinds() throws {
        let result = cells(
            2026, 1, today: "2026-01-09", first: "2026-01-02", latest: "2026-01-05",
            daily: ["2026-01-02": 10, "2026-01-05": 0], rest: ["2026-01-06"])
        #expect(cell(result, "2026-01-06")?.kind == .rest)
        #expect(cell(result, "2026-01-02")?.kind == .pl)
        #expect(cell(result, "2026-01-02")?.daily == 10)
        #expect(cell(result, "2026-01-05")?.kind == .pl, "当日收益是 0 的一天仍是有收益的一天，写 0.0")
        #expect(cell(result, "2026-01-05")?.daily == 0)
        #expect(cell(result, "2026-01-07")?.kind == .dash)
        #expect(cell(result, "2026-01-09")?.kind == .dash, "今天本身净值也还没公布")
        #expect(cell(result, "2026-01-12")?.kind == .blank)
        #expect(cell(result, "2026-01-09")?.isToday == true)
        #expect(cell(result, "2026-01-08")?.isToday == false)
        #expect(cell(result, "2026-01-03") == nil, "周六不排")
    }

    @Test("首条记录之前是空白，休息日也一样")
    func beforeTheFirstRecord() {
        let result = cells(
            2026, 11, today: "2026-11-25", first: "2026-11-20", latest: "2026-11-24", rest: ["2026-11-02"])
        #expect(cell(result, "2026-11-02")?.kind == .blank)
    }

    @Test("将来的休息日也提前标出来：美国感恩节在它到来之前就是休")
    func restDaysToCome() {
        let result = cells(
            2026, 11, today: "2026-11-25", first: "2026-11-20", latest: "2026-11-24",
            daily: ["2026-11-24": 5], rest: ["2026-11-26"])
        #expect(cell(result, "2026-11-26")?.kind == .rest)
        #expect(cell(result, "2026-11-27")?.kind == .blank)
        #expect(cell(result, "2026-11-25")?.kind == .dash)
    }

    @Test("今天本身是休息日：写休，不写「净值还没公布」")
    func restOnToday() {
        let result = cells(
            2026, 11, today: "2026-11-26", first: "2026-11-20", latest: "2026-11-25",
            daily: ["2026-11-25": 5], rest: ["2026-11-26"])
        #expect(cell(result, "2026-11-26")?.kind == .rest)
        #expect(cell(result, "2026-11-26")?.isToday == true)
    }

    @Test("范围之内、组合当时没有持仓的工作日：留空，不写休也不写破折号")
    func portfolioGapDays() {
        let result = cells(
            2026, 1, today: "2026-01-09", first: "2026-01-02", latest: "2026-01-08",
            daily: ["2026-01-02": 10, "2026-01-08": 5])
        #expect(cell(result, "2026-01-07")?.kind == .blank)
        #expect(cell(result, "2026-01-07")?.daily == nil)
    }

    @Test("净值未公布只指晚于最新净值日的工作日：最新净值日当天没有点（数据不自洽）也只留空")
    func dashStartsAfterTheLatestDate() {
        let result = cells(
            2026, 1, today: "2026-01-09", first: "2026-01-02", latest: "2026-01-07",
            daily: ["2026-01-02": 10, "2026-01-06": 5])
        #expect(cell(result, "2026-01-07")?.kind == .blank)
        #expect(cell(result, "2026-01-08")?.kind == .dash)
        #expect(cell(result, "2026-01-09")?.kind == .dash, "今天本身净值也还没公布")
    }

    @Test("没有任何记录（首条与最晚都是空）：过去的工作日都是空白，休息日仍标休")
    func noRecordsAtAll() {
        let result = cells(2026, 12, today: "2026-12-08", first: nil, latest: nil, rest: ["2026-12-03"])
        #expect(cell(result, "2026-12-03")?.kind == .rest)
        #expect(cell(result, "2026-12-02")?.kind == .blank)
    }

    @Test("只排周一到周五：十二月有 23 个工作日，周六周日不在")
    func weekdaysOnly() {
        let result = cells(2026, 12, today: "2026-12-08", first: "2026-12-01", latest: "2026-12-07")
        let real = result.filter { $0.kind != .pad }
        #expect(real.count == 23)
        #expect(real.allSatisfy { (1...5).contains(FundDates.weekday($0.date) ?? 0) })
        #expect(cell(result, "2026-12-05") == nil)
        #expect(cell(result, "2026-12-06") == nil)
    }

    @Test("首行用空位对齐周一：1 日是周四补三个空位，1 日是周一不补")
    func leadingPads() {
        let thursday = cells(2026, 1, today: "2026-01-09", first: nil, latest: nil)
        #expect(thursday.prefix(3).allSatisfy { $0.kind == .pad })
        #expect(thursday[3].date == "2026-01-01")
        let tuesday = cells(2026, 12, today: "2026-12-08", first: nil, latest: nil)
        #expect(tuesday[0].kind == .pad, "2026-12-01 是周二，补一个空位")
        #expect(tuesday[1].date == "2026-12-01")
        let june = cells(2026, 6, today: "2026-06-15", first: nil, latest: nil)
        #expect(june[0].date == "2026-06-01" && june[0].kind != .pad, "2026-06-01 是周一，不补")
    }

    @Test("月初是周末：首行的空位只补到第一个工作日")
    func monthStartingOnAWeekend() {
        // 2026-08-01 是周六，第一个工作日是 8 月 3 日（周一），首行不补空位。
        let august = cells(2026, 8, today: "2026-08-20", first: nil, latest: nil)
        #expect(august[0].date == "2026-08-03")
        #expect(august[0].kind != .pad)
        // 2026-03-01 是周日，同样从 3 月 2 日（周一）起。
        let march = cells(2026, 3, today: "2026-03-20", first: nil, latest: nil)
        #expect(march[0].date == "2026-03-02")
    }

    @Test("月末是周末：最后一格是最后一个工作日；二月与闰二月的天数")
    func monthEnds() {
        let august = cells(2026, 8, today: "2026-09-01", first: nil, latest: nil)
        #expect(august.last?.date == "2026-08-31", "8 月 31 日是周一")
        let february = cells(2026, 2, today: "2026-03-01", first: nil, latest: nil)
        #expect(february.filter { $0.kind != .pad }.count == 20)
        let leap = cells(2028, 2, today: "2028-03-01", first: nil, latest: nil)
        #expect(leap.last?.date == "2028-02-29")
    }

    @Test("每一格的序号唯一：补位的格子没有日期，不能拿日期当编号")
    func idsAreUnique() {
        let result = cells(2026, 1, today: "2026-01-09", first: nil, latest: nil)
        #expect(Set(result.map(\.id)).count == result.count)
    }

    // MARK: 年视图

    @Test("按月合计当日收益；没有记录的月份是 nil")
    func yearMonths() {
        let list = [
            point("2026-01-02", daily: 10), point("2026-01-03", daily: 0),
            point("2026-11-23", daily: 12.34), point("2026-11-24", daily: 1222.22),
            point("2025-12-31", daily: 99),
        ]
        let months = FundCalendar.yearMonths(year: 2026, points: list)
        #expect(months.count == 12)
        #expect(months.map(\.month) == Array(1...12))
        #expect(months[0].total == 10)
        #expect(months[1].total == nil)
        #expect(abs((months[10].total ?? 0) - 1234.56) < 1e-9)
        #expect(months[11].total == nil, "上一年的点不进今年")
    }

    @Test("当日收益合计为零的月份仍是有记录的月份")
    func zeroTotalIsStillARecord() {
        let months = FundCalendar.yearMonths(
            year: 2026, points: [point("2026-03-02", daily: 5), point("2026-03-03", daily: -5)])
        #expect(months[2].total == 0)
    }

    @Test("按日期整理当日收益；同一天写了两次，后一个算数")
    func dailyByDate() {
        let map = FundCalendar.dailyByDate([point("2026-01-02", daily: 1), point("2026-01-02", daily: 2)])
        #expect(map == ["2026-01-02": 2])
    }

    // MARK: 翻页

    @Test("月视图的翻页：最早一条记录所在的月之前、今天所在的月之后不能翻")
    func monthNavigation() {
        #expect(!FundCalendar.canGoToPreviousMonth(year: 2026, month: 1, firstDate: "2026-01-02"))
        #expect(FundCalendar.canGoToPreviousMonth(year: 2026, month: 2, firstDate: "2026-01-02"))
        #expect(FundCalendar.canGoToPreviousMonth(year: 2026, month: 1, firstDate: "2025-12-31"))
        #expect(!FundCalendar.canGoToPreviousMonth(year: 2026, month: 5, firstDate: nil), "没有记录就不能往前")
        #expect(!FundCalendar.canGoToNextMonth(year: 2026, month: 1, today: "2026-01-10"))
        #expect(FundCalendar.canGoToNextMonth(year: 2026, month: 1, today: "2026-02-01"))
        #expect(FundCalendar.canGoToNextMonth(year: 2025, month: 12, today: "2026-01-10"))
        #expect(!FundCalendar.canGoToNextMonth(year: 2026, month: 3, today: "2026-01-10"))
    }

    @Test("年视图的翻页")
    func yearNavigation() {
        #expect(!FundCalendar.canGoToPreviousYear(year: 2026, firstDate: "2026-08-17"))
        #expect(FundCalendar.canGoToPreviousYear(year: 2027, firstDate: "2026-08-17"))
        #expect(!FundCalendar.canGoToPreviousYear(year: 2026, firstDate: nil))
        #expect(!FundCalendar.canGoToNextYear(year: 2026, today: "2026-12-08"))
        #expect(FundCalendar.canGoToNextYear(year: 2025, today: "2026-12-08"))
    }

    @Test("翻月：跨年时年份跟着变")
    func shift() {
        #expect(FundCalendar.shiftMonth(year: 2026, month: 1, by: -1) == (2025, 12))
        #expect(FundCalendar.shiftMonth(year: 2026, month: 12, by: 1) == (2027, 1))
        #expect(FundCalendar.shiftMonth(year: 2026, month: 6, by: 1) == (2026, 7))
        #expect(FundCalendar.shiftMonth(year: 2026, month: 6, by: -1) == (2026, 5))
        #expect(FundCalendar.shiftMonth(year: 2026, month: 3, by: -14) == (2025, 1))
        #expect(FundCalendar.shiftMonth(year: 2026, month: 3, by: 0) == (2026, 3))
    }

    @Test("翻月：年份很小、月数折成负数时也要借一年回来")
    func shiftBelowYearZero() {
        #expect(FundCalendar.shiftMonth(year: 0, month: 1, by: -1) == (-1, 12))
        #expect(FundCalendar.shiftMonth(year: 0, month: 6, by: -7) == (-1, 11))
    }

    @Test("yearStats 用全年窗口与全量历史算基数，不是只拿当年点当全集")
    func yearStats() throws {
        let points = [
            FundHistoryPoint(date: "2025-12-31", value: 1, cost: 100, daily: 0, totalReturn: 50, realized: 0),
            FundHistoryPoint(date: "2026-01-02", value: 1, cost: 100, daily: 5, totalReturn: 55, realized: 0),
            FundHistoryPoint(date: "2026-06-01", value: 1, cost: 200, daily: -2, totalReturn: 80, realized: 0),
        ]
        let stats = FundCalendar.yearStats(points, year: 2026)
        #expect(stats.periodReturn == 30)
        #expect(stats.winDays == 1 && stats.lossDays == 1)
        let rate = try #require(stats.returnRate)
        #expect(abs(rate - 30.0 / 200.0) < 1e-12)
    }

    @Test("monthStats 按窗口末累计减月初前基数，盈/亏天数看每日当日收益")
    func monthStats() throws {
        let points = [
            FundHistoryPoint(date: "2026-11-30", value: 1, cost: 100, daily: 0, totalReturn: 100, realized: 0),
            FundHistoryPoint(date: "2026-12-01", value: 1, cost: 100, daily: 10, totalReturn: 110, realized: 0),
            FundHistoryPoint(date: "2026-12-02", value: 1, cost: 200, daily: -3, totalReturn: 107, realized: 0),
        ]
        let stats = FundCalendar.monthStats(points, year: 2026, month: 12)
        #expect(stats.periodReturn == 7)
        #expect(stats.winDays == 1)
        #expect(stats.lossDays == 1)
        let rate = try #require(stats.returnRate, "月末成本是正数，应当算得出收益率")
        #expect(abs(rate - 7.0 / 200.0) < 1e-12)
    }

    @Test("defaultSelectedDate：这个月有「今天」就选今天，否则选最后一个净值日")
    func defaultSelectedDate() {
        let today = "2026-12-08"
        let decCells = cells(2026, 12, today: today, first: "2026-12-01", latest: "2026-12-07")
        let points = [point("2026-12-01", daily: 1), point("2026-12-07", daily: 2)]
        #expect(
            FundCalendar.defaultSelectedDate(
                year: 2026, month: 12, today: today, points: points, cells: decCells) == today)
        let novCells = cells(
            2026, 11, today: today, first: "2026-11-01", latest: "2026-11-28", daily: ["2026-11-28": 1])
        let novPoints = [point("2026-11-28", daily: 1)]
        #expect(
            FundCalendar.defaultSelectedDate(
                year: 2026, month: 11, today: today, points: novPoints, cells: novCells) == "2026-11-28")
    }
}
