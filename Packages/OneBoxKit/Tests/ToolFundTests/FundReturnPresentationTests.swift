import Testing

@testable import ToolFund

struct FundReturnPresentationTests {
    private let points = [
        point("2026-12-03", daily: 10, total: 100, value: 1100),
        point("2026-12-04", daily: -4, total: 96, value: 1096),
        point("2026-12-07", daily: 24.5, total: 120.5, value: 1120.5),
    ]

    // MARK: 统计

    @Test("统计写法：区间收益带号两位小数，盈亏天数「盈/亏」，收益率两位小数加百分号")
    func stats() {
        let stats = RangeStats(periodReturn: 200, winDays: 2, lossDays: 1, returnRate: 0.1, filtered: [])
        #expect(FundReturnPresentation.periodReturn(stats) == "+200.00")
        #expect(FundReturnPresentation.winLoss(stats) == "2 / 1")
        #expect(FundReturnPresentation.rate(stats) == "10.00%")
    }

    @Test("收益率是负的写负号，没有收益率就没有这一项")
    func rate() {
        #expect(
            FundReturnPresentation.rate(
                RangeStats(periodReturn: -1, winDays: 0, lossDays: 1, returnRate: -0.01234, filtered: [])) == "-1.23%")
        #expect(
            FundReturnPresentation.rate(
                RangeStats(periodReturn: 1, winDays: 1, lossDays: 0, returnRate: nil, filtered: [])) == nil)
    }

    // MARK: 曲线

    @Test("横轴上每一天的写法是去掉年份的日期")
    func labels() {
        #expect(FundReturnPresentation.labels(points) == ["12-03", "12-04", "12-07"])
    }

    @Test("区间日期写成 MM/DD – MM/DD")
    func chartDateRange() {
        #expect(FundReturnPresentation.chartDateRange(points) == "12/03 – 12/07")
        #expect(FundReturnPresentation.chartDateRange([]) == nil)
    }

    @Test("盈/亏横条把整条的宽按天数比例切成两段，中间留 2 pt 的缝，某一侧为零就不画、另一段占满")
    func winLossBars() {
        #expect(
            FundReturnPresentation.winLossBarWidths(win: 0, loss: 0, total: 80) == WinLossBarWidths(win: 0, loss: 0))
        #expect(
            FundReturnPresentation.winLossBarWidths(win: 9, loss: 0, total: 80) == WinLossBarWidths(win: 80, loss: 0))
        #expect(
            FundReturnPresentation.winLossBarWidths(win: 0, loss: 4, total: 80) == WinLossBarWidths(win: 0, loss: 80))
        let split = FundReturnPresentation.winLossBarWidths(win: 9, loss: 11, total: 80)
        #expect(abs(split.win + split.loss + 2 - 80) < 1e-9)
        #expect(split.win < split.loss, "亏的天数多，亏的那段长")
    }

    @Test("盈/亏横条单段至少 12 pt：天数悬殊时少的一段也看得见；没有宽度就什么都不画")
    func winLossBarsKeepEachSegmentVisible() {
        let fewLosses = FundReturnPresentation.winLossBarWidths(win: 99, loss: 1, total: 80)
        #expect(fewLosses.loss == 12)
        #expect(abs(fewLosses.win + fewLosses.loss + 2 - 80) < 1e-9)
        let fewWins = FundReturnPresentation.winLossBarWidths(win: 1, loss: 99, total: 80)
        #expect(fewWins.win == 12)
        #expect(abs(fewWins.win + fewWins.loss + 2 - 80) < 1e-9)
        #expect(
            FundReturnPresentation.winLossBarWidths(win: 3, loss: 2, total: 0) == WinLossBarWidths(win: 0, loss: 0))
    }

    @Test("选中的那一天读出日期与累计收益；没选或下标已经出了范围就没有读数")
    func readout() {
        #expect(FundReturnPresentation.readout(points, selected: 1) == ReturnReadout(date: "2026-12-04", value: 96))
        #expect(FundReturnPresentation.readout(points, selected: nil) == nil)
        #expect(FundReturnPresentation.readout(points, selected: 3) == nil)
        #expect(FundReturnPresentation.readout(points, selected: -1) == nil)
        #expect(FundReturnPresentation.readout([], selected: 0) == nil)
    }

    @Test("读数一行：日期、点号、带号的金额")
    func readoutText() {
        #expect(
            FundReturnPresentation.readoutText(ReturnReadout(date: "2026-12-04", value: 1234.5))
                == "2026-12-04 · +1,234.50")
        #expect(
            FundReturnPresentation.readoutText(ReturnReadout(date: "2026-12-04", value: -3)) == "2026-12-04 · -3.00")
        #expect(FundReturnPresentation.readoutText(ReturnReadout(date: "2026-12-04", value: 0)) == "2026-12-04 · 0.00")
    }

    @Test("整张曲线对读屏软件的一句话：起止与高低")
    func chartSummary() {
        #expect(
            FundReturnPresentation.chartSummary(points)
                == "累计收益折线图，3 天，2026-12-03 是 +100.00，2026-12-07 是 +120.50；最高 2026-12-07 +120.50，最低 2026-12-04 +96.00。")
    }

    @Test("曲线是平的只说起止，不说高低；没有数据说没有数据")
    func chartSummaryDegenerate() {
        let flat = [point("2026-12-03", total: 5), point("2026-12-04", total: 5)]
        #expect(!FundReturnPresentation.chartSummary(flat).contains("最高"))
        #expect(FundReturnPresentation.chartSummary([]) == "这个区间没有数据")
    }

    // MARK: 日历

    @Test("周几：从日期算，写得不对是空")
    func weekdayName() {
        #expect(FundReturnPresentation.weekdayName("2026-12-07") == "周一")
        #expect(FundReturnPresentation.weekdayName("2026-12-06") == "周日")
        #expect(FundReturnPresentation.weekdayName("2026-12-12") == "周六")
        #expect(FundReturnPresentation.weekdayName("x") == "")
    }

    private func cell(_ kind: CalendarCellKind, date: String = "2026-12-07", daily: Double? = nil, today: Bool = false)
        -> CalendarCell
    {
        CalendarCell(id: 0, kind: kind, day: 7, date: date, daily: daily, isToday: today)
    }

    @Test("有收益的一天：第一行是当日收益，第二行是累计收益与市值")
    func dayWithProfit() throws {
        let detail = try #require(
            FundReturnPresentation.cellDetail(cell(.pl, daily: 24.5), point: points[2]))
        #expect(detail.title == "2026-12-07 周一 · 当日收益 +24.50")
        #expect(detail.detail == "累计收益 +120.50 · 市值 1,120.50")
    }

    @Test("有收益但手里没有对应的点：只有第一行")
    func dayWithoutItsPoint() throws {
        let detail = try #require(FundReturnPresentation.cellDetail(cell(.pl, daily: -3), point: nil))
        #expect(detail.title == "2026-12-07 周一 · 当日收益 -3.00")
        #expect(detail.detail == nil)
    }

    @Test("休息日、净值未公布、没有记录各说各的；补位的格子没有说明")
    func otherKinds() throws {
        #expect(try #require(FundReturnPresentation.cellDetail(cell(.rest), point: nil)).title == "2026-12-07 周一 · 休息日")
        #expect(
            try #require(FundReturnPresentation.cellDetail(cell(.dash), point: nil)).title == "2026-12-07 周一 · 净值还没公布")
        #expect(
            try #require(FundReturnPresentation.cellDetail(cell(.blank), point: nil)).title == "2026-12-07 周一 · 没有记录")
        #expect(FundReturnPresentation.cellDetail(cell(.pad, date: ""), point: nil) == nil)
    }

    @Test("读屏软件读一格：同样的整句，今天再补一句")
    func cellLabel() {
        #expect(FundReturnPresentation.cellLabel(cell(.pl, daily: 24.5)) == "2026-12-07 周一 · 当日收益 +24.50")
        #expect(FundReturnPresentation.cellLabel(cell(.dash, today: true)) == "2026-12-07 周一 · 净值还没公布（今天）")
        #expect(FundReturnPresentation.cellLabel(cell(.pad, date: "")) == "")
    }

    @Test("年视图里的月：有合计写合计，没有记录说没有记录")
    func monthDetail() {
        #expect(
            FundReturnPresentation.monthDetail(year: 2026, cell: YearMonthCell(month: 11, total: 1234.56))
                == "2026年11月 · 当日收益 +1,234.56")
        #expect(
            FundReturnPresentation.monthDetail(year: 2026, cell: YearMonthCell(month: 2, total: nil))
                == "2026年2月 · 没有记录")
        #expect(
            FundReturnPresentation.monthDetail(year: 2026, cell: YearMonthCell(month: 3, total: 0))
                == "2026年3月 · 当日收益 0.00")
    }

    @Test("标题：月视图两位月份，年视图带「年」；统计与月份的写法")
    func titles() {
        #expect(FundReturnMessages.monthTitle(year: 2026, month: 3) == "2026-03")
        #expect(FundReturnMessages.monthTitle(year: 2026, month: 12) == "2026-12")
        #expect(FundReturnMessages.yearTitle(year: 2026) == "2026年")
        #expect(FundReturnMessages.monthName(11) == "11月")
        #expect(FundReturnMessages.winLossText(win: 5, loss: 3) == "5 / 3")
    }

    @Test("明细卡第二行用全角空格隔开累计收益与市值")
    func calendarDetailLines() throws {
        let lines = try #require(
            FundReturnPresentation.calendarDetailLines(cell(.pl, daily: 24.5), point: points[2]))
        #expect(lines.footnote == "累计收益 +120.50　市值 1,120.50")
    }
}
