import Testing

@testable import ToolBinance

/// 日历的算法逐条对着 Web 的 `calendar.test.ts`：同样的日期、同样的期望，两个客户端排出同样的格子。
struct BinanceCalendarTests {
    private func cells(
        _ year: Int, _ month: Int, today: String, first: String, days: [BinanceCalendarDay] = []
    ) -> [BinanceCalendarCell] {
        BinanceCalendar.monthCells(
            year: year, month: month, today: today, first: first, byDate: BinanceCalendar.dayMap(days))
    }

    // MARK: 周

    @Test("一个月的第一天前面留几个空格，等于它前面有几个工作日：2026-11-01 是周日留六个，12-01 是周二留一个，06-01 是周一不留")
    func padsBeforeTheFirstOfTheMonth() {
        let november = cells(2026, 11, today: "2026-11-24", first: "2026-11-01")
        #expect(november.filter { $0.kind == .pad }.count == 6)
        #expect(november[6].day == 1 && november[6].date == "2026-11-01")
        #expect(november.count == 6 + 30)

        let december = cells(2026, 12, today: "2026-12-05", first: "2026-11-01")
        #expect(december.filter { $0.kind == .pad }.count == 1)
        #expect(december.count == 1 + 31)

        let june = cells(2026, 6, today: "2026-06-05", first: "2026-01-01")
        #expect(!june.contains { $0.kind == .pad })
    }

    @Test("补位的格子没有日期、没有数字，也不是今天；格子的编号是它在月里的序号")
    func padCellsAreEmpty() {
        let november = cells(2026, 11, today: "2026-11-01", first: "2026-11-01")
        for pad in november.filter({ $0.kind == .pad }) {
            #expect(pad.day == 0 && pad.date.isEmpty && pad.pnl == nil && pad.ratio == nil && !pad.isToday)
        }
        #expect(november.map(\.id) == Array(0..<november.count))
    }

    @Test("闰年的二月 29 天，平年 28 天；世纪年按四百年一闰")
    func februaryLengths() {
        func days(_ year: Int) -> Int {
            cells(year, 2, today: "\(year)-03-01", first: "1999-01-01").filter { $0.kind != .pad }.count
        }
        #expect(days(2028) == 29)
        #expect(days(2027) == 28)
        #expect(days(2000) == 29)
        #expect(days(2100) == 28)
    }

    @Test("月份不在 1 到 12 之间时没有格子，不崩")
    func anInvalidMonthHasNoCells() {
        #expect(cells(2026, 0, today: "2026-11-24", first: "2026-11-01").isEmpty)
        #expect(cells(2026, 13, today: "2026-11-24", first: "2026-11-01").isEmpty)
    }

    // MARK: 一天写什么

    private let sample = [
        makeDay("2026-10-31", 9),
        makeDay("2026-11-02", 3.5, ratio: 0.0035),
        makeDay("2026-11-23", -1.2),
        makeDay("2026-11-25", 7),
    ]

    @Test("有收入流水的一天写净盈亏，带着当天的收益率")
    func aDayWithIncomeShowsItsFigures() throws {
        let november = cells(2026, 11, today: "2026-11-24", first: "2026-11-01", days: sample)
        let second = try #require(november.first { $0.date == "2026-11-02" })
        #expect(second.kind == .pnl && second.pnl == 3.5 && second.ratio == 0.0035)
        let loss = try #require(november.first { $0.date == "2026-11-23" })
        #expect(loss.kind == .pnl && loss.pnl == -1.2)
    }

    @Test("没有流水的一天是空格，没有数字")
    func aDayWithoutIncomeIsBlank() throws {
        let november = cells(2026, 11, today: "2026-11-24", first: "2026-11-01", days: sample)
        let third = try #require(november.first { $0.date == "2026-11-03" })
        #expect(third.kind == .blank && third.pnl == nil && third.ratio == nil)
    }

    @Test("记账之前与今天之后什么也不画，即使列表里有（不该有）")
    func nothingBeforeTheBooksOrAfterToday() throws {
        // 记账从 11-02 起：10-31 即使有记录也不画。
        let october = cells(2026, 10, today: "2026-11-24", first: "2026-11-02", days: sample)
        #expect(october.first { $0.date == "2026-10-31" }?.kind == .blank)
        // 11-25 在「今天」之后。
        let november = cells(2026, 11, today: "2026-11-24", first: "2026-11-02", days: sample)
        #expect(november.first { $0.date == "2026-11-25" }?.kind == .blank)
        // 空白格不带数字：界面看到数字就会画出来。
        for cell in [october.first { $0.date == "2026-10-31" }, november.first { $0.date == "2026-11-25" }] {
            #expect(cell?.pnl == nil && cell?.ratio == nil)
        }
        // 起点与今天本身都算。
        let edges = cells(2026, 11, today: "2026-11-23", first: "2026-11-02", days: sample)
        #expect(edges.first { $0.date == "2026-11-02" }?.kind == .pnl)
        #expect(edges.first { $0.date == "2026-11-23" }?.kind == .pnl)
    }

    @Test("今天那一格有标记，只有一格；今天不在这个月就一格也没有")
    func marksToday() {
        let november = cells(2026, 11, today: "2026-11-24", first: "2026-11-01", days: sample)
        #expect(november.filter(\.isToday).map(\.date) == ["2026-11-24"])
        let october = cells(2026, 10, today: "2026-11-24", first: "2026-10-01", days: sample)
        #expect(!october.contains { $0.isToday })
    }

    @Test("同一天出现两次：后面的盖掉前面的；列表为空就是空表")
    func theLookup() {
        #expect(BinanceCalendar.dayMap([]).isEmpty)
        let map = BinanceCalendar.dayMap([makeDay("2026-11-02", 1), makeDay("2026-11-02", 2), makeDay("2026-11-03", 3)])
        #expect(map.count == 2)
        #expect(map["2026-11-02"]?.pnl == 2)
    }

    // MARK: 一年

    @Test("一年十二个月，只有标签落在这一年的月份有数")
    func aYearHasTwelveMonths() {
        let months = BinanceCalendar.yearMonths(
            year: 2026,
            months: [makePeriod("2025-12", 99), makePeriod("2026-10", 2), makePeriod("2026-11", 12.5, opening: 1000)])
        #expect(months.count == 12)
        #expect(months.map(\.month) == Array(1...12))
        #expect(months.map(\.pnl) == [nil, nil, nil, nil, nil, nil, nil, nil, nil, 2, 12.5, nil])
        #expect(months[10].ratio == 0.0125)
    }

    @Test("云服务还没有话说（空列表）时一个月也没有数；标签读不懂的月份跳过")
    func nothingToSay() {
        #expect(BinanceCalendar.yearMonths(year: 2026, months: []).allSatisfy { $0.pnl == nil })
        let odd = BinanceCalendar.yearMonths(
            year: 2026, months: [makePeriod("2026", 5), makePeriod("2026-13", 6), makePeriod("garbage", 7)])
        #expect(odd.allSatisfy { $0.pnl == nil })
    }

    // MARK: 这一页的合计

    @Test("月视图的合计取标签是「年-月」的那一项（月份补成两位），年视图取标签是年份的那一项")
    func summaryPicksTheMatchingPeriod() {
        let history = makeHistory(
            months: [makePeriod("2026-03", 3), makePeriod("2026-11", 11)], years: [makePeriod("2026", 14)])
        #expect(BinanceCalendar.summary(history: history, mode: .month, year: 2026, month: 3)?.pnl == 3)
        #expect(BinanceCalendar.summary(history: history, mode: .month, year: 2026, month: 11)?.pnl == 11)
        #expect(BinanceCalendar.summary(history: history, mode: .year, year: 2026, month: 3)?.pnl == 14)
    }

    @Test("没有那一项就是 nil：这一页没有交易记录")
    func summaryOfAnEmptyPage() {
        let history = makeHistory(months: [makePeriod("2026-03", 3)], years: [makePeriod("2026", 14)])
        #expect(BinanceCalendar.summary(history: history, mode: .month, year: 2026, month: 4) == nil)
        #expect(BinanceCalendar.summary(history: history, mode: .month, year: 2025, month: 3) == nil)
        #expect(BinanceCalendar.summary(history: history, mode: .year, year: 2025, month: 3) == nil)
    }

    // MARK: 能翻到哪里

    @Test("不往记账起点所在的月之前翻，也不往今天所在的月之后翻")
    func monthBounds() {
        #expect(!BinanceCalendar.canGoToPreviousMonth(year: 2026, month: 11, first: "2026-11-05"))
        #expect(BinanceCalendar.canGoToPreviousMonth(year: 2026, month: 12, first: "2026-11-05"))
        #expect(BinanceCalendar.canGoToPreviousMonth(year: 2027, month: 1, first: "2026-11-05"))
        #expect(!BinanceCalendar.canGoToPreviousMonth(year: 2026, month: 3, first: "2026-11-05"))

        #expect(!BinanceCalendar.canGoToNextMonth(year: 2026, month: 11, today: "2026-11-24"))
        #expect(BinanceCalendar.canGoToNextMonth(year: 2026, month: 10, today: "2026-11-24"))
        #expect(BinanceCalendar.canGoToNextMonth(year: 2025, month: 12, today: "2026-11-24"))
        #expect(!BinanceCalendar.canGoToNextMonth(year: 2027, month: 1, today: "2026-11-24"))
    }

    @Test("按年翻同样有头有尾")
    func yearBounds() {
        #expect(!BinanceCalendar.canGoToPreviousYear(year: 2026, first: "2026-11-05"))
        #expect(BinanceCalendar.canGoToPreviousYear(year: 2027, first: "2026-11-05"))
        #expect(!BinanceCalendar.canGoToNextYear(year: 2026, today: "2026-11-24"))
        #expect(BinanceCalendar.canGoToNextYear(year: 2025, today: "2026-11-24"))
    }

    @Test("起点或今天写得不对：哪边都翻不动，不崩")
    func garbageBounds() {
        #expect(!BinanceCalendar.canGoToPreviousMonth(year: 2026, month: 5, first: "garbage"))
        #expect(!BinanceCalendar.canGoToNextMonth(year: 2026, month: 5, today: "garbage"))
        #expect(!BinanceCalendar.canGoToPreviousYear(year: 2026, first: ""))
        #expect(!BinanceCalendar.canGoToNextYear(year: 2026, today: ""))
    }

    @Test("翻月在年底年初跨年，往前往后都对")
    func stepsOverTheTurnOfTheYear() {
        #expect(BinanceCalendar.shiftMonth(year: 2026, month: 1, by: -1) == (2025, 12))
        #expect(BinanceCalendar.shiftMonth(year: 2026, month: 12, by: 1) == (2027, 1))
        #expect(BinanceCalendar.shiftMonth(year: 2026, month: 6, by: 1) == (2026, 7))
        #expect(BinanceCalendar.shiftMonth(year: 2026, month: 3, by: -14) == (2025, 1))
        #expect(BinanceCalendar.shiftMonth(year: 2026, month: 3, by: 0) == (2026, 3))
    }

    /// 总月数为负时余数也是负的（Swift 的取余跟着被除数的正负）；写法再怪的日期也不能翻出第 0 月或第 13 月。
    @Test("总月数为负时借一年回来，月份始终在 1 到 12")
    func borrowsAYearWhenTheRemainderIsNegative() {
        #expect(BinanceCalendar.shiftMonth(year: 0, month: 1, by: -1) == (-1, 12))
        #expect(BinanceCalendar.shiftMonth(year: 0, month: 6, by: -7) == (-1, 11))
    }
}
