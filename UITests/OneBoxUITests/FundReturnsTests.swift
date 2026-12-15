import XCTest

/// 基金界面测试（收益曲线与盈亏日历）：夹具回放，不连真实服务器。
/// 夹具的曲线（`Fixtures/fund/history.json`）从 2026-08-17 到 2026-12-07，今天是 2026-12-08：
/// 前一个半月累计收益在零线以下、之后越过零线，所以「全部」里红绿两种颜色都有；
/// 十二月有赚、有亏、有一天持平，今天（12-08）净值还没公布，圣诞节（12-25）是将来的休息日。
final class FundReturnsTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    // MARK: 统计与曲线

    @MainActor
    func testDefaultRangeShowsThirtyDays() {
        let app = launch(.light, .standard)
        XCTAssertTrue(item("fund.returns.periodReturn", in: app).waitForExistence(timeout: 12))
        XCTAssertEqual(item("fund.returns.periodReturn", in: app).label, "区间收益（元） +1,193.76")
        XCTAssertEqual(item("fund.returns.winLoss", in: app).label, "盈/亏天数 13 / 6", "当日收益是 0 的那天不算盈也不算亏")
        XCTAssertEqual(item("fund.returns.rateCapsule", in: app).label, "收益率 4.26%")
        XCTAssertEqual(item("fund.returns.readout", in: app).label, "按住拖动曲线查看每日明细")
        XCTAssertEqual(item("fund.returns.range", in: app).buttons.count, 5)
        attachScreenshot("fund-returns-light-standard-top")

        let chart = item("fund.returns.chart", in: app)
        reveal(chart, in: app)
        XCTAssertTrue(chart.exists)
        XCTAssertTrue(chart.label.hasPrefix("累计收益折线图，20 天，2026-11-09 是 "), chart.label)
        XCTAssertTrue(chart.label.contains("最高 2026-12-07 +2,162.23"), chart.label)
        attachScreenshot("fund-returns-light-standard-chart")
    }

    @MainActor
    func testWholeHistoryCrossesTheZeroLine() {
        let app = launch(.light, .standard)
        let range = item("fund.returns.range", in: app)
        tapWhenSettled(range.buttons["全部"])
        waitUntil(
            item("fund.returns.periodReturn", in: app), "label == '区间收益（元） +2,162.23'", "换到「全部」，区间收益要跟着变")
        XCTAssertEqual(item("fund.returns.winLoss", in: app).label, "盈/亏天数 48 / 25")
        XCTAssertEqual(item("fund.returns.rateCapsule", in: app).label, "收益率 7.72%")
        let chart = item("fund.returns.chart", in: app)
        reveal(chart, in: app)
        XCTAssertTrue(chart.label.hasPrefix("累计收益折线图，74 天，2026-08-17 是 -302.65"), chart.label)
        XCTAssertTrue(chart.label.contains("最低 2026-09-14"), chart.label)
        attachScreenshot("fund-returns-light-standard-all")
    }

    @MainActor
    func testEveryRangeAnswers() {
        let app = launch(.light, .standard)
        let range = item("fund.returns.range", in: app)
        XCTAssertTrue(range.waitForExistence(timeout: 12))
        // 近 90 天、近 1 年、今年：后两个把整段曲线都装进去，所以数一样。
        let expected = [
            ("近90天", "区间收益（元） +2,633.60", "盈/亏天数 40 / 17"),
            ("近1年", "区间收益（元） +2,162.23", "盈/亏天数 48 / 25"),
            ("今年", "区间收益（元） +2,162.23", "盈/亏天数 48 / 25"),
            ("近30天", "区间收益（元） +1,193.76", "盈/亏天数 13 / 6"),
        ]
        for (title, period, winLoss) in expected {
            tapWhenSettled(range.buttons[title])
            waitUntil(item("fund.returns.periodReturn", in: app), "label == '\(period)'", "\(title)：区间收益")
            XCTAssertEqual(item("fund.returns.winLoss", in: app).label, winLoss, title)
        }
    }

    @MainActor
    func testTappingTheChartReadsThatDay() {
        let app = launch(.light, .standard)
        let chart = item("fund.returns.chart", in: app)
        let readout = item("fund.returns.readout", in: app)
        reveal(chart, in: app)
        XCTAssertEqual(readout.label, "按住拖动曲线查看每日明细")

        let spot = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.5))
        spot.tap()
        waitUntil(
            readout, "label MATCHES '^2026-\\\\d\\\\d-\\\\d\\\\d · [+-]?[0-9,]+\\\\.[0-9]{2}$'", "点一下曲线，读数要换成那一天的累计收益",
            timeout: 6)
        XCTAssertEqual(chart.value as? String, readout.label, "读屏软件读到的图的值就是这一行")
        attachScreenshot("fund-returns-light-standard-selected")

        spot.tap()
        waitUntil(readout, "label == '按住拖动曲线查看每日明细'", "再点同一处取消选择", timeout: 6)
    }

    @MainActor
    func testDraggingAlongTheChartReadsTheDayUnderTheFinger() {
        let app = launch(.light, .standard)
        let chart = item("fund.returns.chart", in: app)
        let readout = item("fund.returns.readout", in: app)
        reveal(chart, in: app)
        XCTAssertEqual(readout.label, "按住拖动曲线查看每日明细")

        let start = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5))
        let end = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
        waitUntil(
            readout, "label MATCHES '^2026-\\\\d\\\\d-\\\\d\\\\d · [+-]?[0-9,]+\\\\.[0-9]{2}$'", "横着拖，读数换成手指停下的那一天",
            timeout: 6)
        XCTAssertEqual(chart.value as? String, readout.label, "读屏软件读到的图的值就是这一行")
        attachScreenshot("fund-returns-light-standard-dragged")

        // 手松开后读数留在最后那一天；落点上再点一下就放掉，说明停下的正是落点下的那一天。
        end.tap()
        waitUntil(readout, "label == '按住拖动曲线查看每日明细'", "在落点上再点一下取消选择", timeout: 6)
    }

    @MainActor
    func testDraggingTheChartVerticallyStillScrollsThePage() {
        let app = launch(.light, .standard)
        let chart = item("fund.returns.chart", in: app)
        let readout = item("fund.returns.readout", in: app)
        reveal(chart, in: app)
        let before = chart.frame.midY

        let start = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: -1.2))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
        Thread.sleep(forTimeInterval: 1)
        XCTAssertGreaterThan(before - chart.frame.midY, 50, "从图上慢速上拖，页面要跟着滚动")
        XCTAssertEqual(readout.label, "按住拖动曲线查看每日明细", "竖着拖只滚页面，不选日")
    }

    @MainActor
    func testChangingTheRangeLetsGoOfTheSelectedDay() {
        let app = launch(.light, .standard)
        let chart = item("fund.returns.chart", in: app)
        let readout = item("fund.returns.readout", in: app)
        reveal(chart, in: app)
        chart.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.5)).tap()
        waitUntil(readout, "label CONTAINS ' · '", "先选一天", timeout: 6)

        // 区间选择在图的上面：滑回去点它，再看读数一行。
        let range = item("fund.returns.range", in: app)
        reveal(range, in: app)
        tapWhenSettled(range.buttons["近90天"])
        waitUntil(item("fund.returns.periodReturn", in: app), "label == '区间收益（元） +2,633.60'", "区间换了")
        XCTAssertEqual(readout.label, "按住拖动曲线查看每日明细", "换了区间，下标指的不是同一天，选中的要放掉")
    }

    @MainActor
    func testChartDark() {
        let app = launch(.dark, .standard)
        tapWhenSettled(item("fund.returns.range", in: app).buttons["全部"])
        let chart = item("fund.returns.chart", in: app)
        reveal(chart, in: app)
        chart.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.5)).tap()
        attachScreenshot("fund-returns-dark-standard-chart")
    }

    @MainActor
    func testChartAccessibilityXL() {
        let app = launch(.light, .xl)
        XCTAssertTrue(item("fund.returns.range", in: app).waitForExistence(timeout: 12))
        XCTAssertTrue(item("fund.returns.periodReturn", in: app).exists, "大字号下统计上下排，仍然都在")
        XCTAssertTrue(item("fund.returns.winLoss", in: app).exists)
        XCTAssertTrue(item("fund.returns.rateCapsule", in: app).exists)
        reveal(item("fund.returns.range", in: app), in: app)
        attachScreenshot("fund-returns-light-xl-top")
        reveal(item("fund.returns.chart", in: app), in: app)
        attachScreenshot("fund-returns-light-xl-chart")
    }

    // MARK: 大金额

    /// 夹具 `history-large.json` 是把曲线的金额都乘上一个不整的系数：近 30 天的区间收益到了六位数，带千分位与两位小数。
    private static let sixFigures = "^[+-][0-9]{3},[0-9]{3}\\.[0-9]{2}$"

    @MainActor
    func testLargeAmountsStayOnOneLineInTheStatsHeader() {
        let app = launch(.light, .standard, scenario: "large-amounts")
        let amount = item("fund.returns.amount", in: app)
        XCTAssertTrue(amount.waitForExistence(timeout: 12))
        XCTAssertNotNil(
            amount.label.range(of: Self.sixFigures, options: .regularExpression), "夹具的区间收益是六位数：\(amount.label)")
        XCTAssertLessThan(amount.frame.height, 40, "金额只占一行，没有被折断")
        XCTAssertTrue(item("fund.returns.rateCapsule", in: app).exists)
        XCTAssertTrue(item("fund.returns.winLoss", in: app).exists)
        XCTAssertLessThanOrEqual(
            item("fund.returns.winLoss", in: app).frame.maxX, app.frame.width, "右栏不能被金额挤出屏幕")
        attachScreenshot("fund-returns-large-light-standard-top")

        let chart = item("fund.returns.chart", in: app)
        reveal(chart, in: app)
        attachScreenshot("fund-returns-large-light-standard-chart")
    }

    @MainActor
    func testLargeAmountsInDarkAndLarge() {
        let dark = launch(.dark, .standard, scenario: "large-amounts")
        XCTAssertTrue(item("fund.returns.amount", in: dark).waitForExistence(timeout: 12))
        attachScreenshot("fund-returns-large-dark-standard-top")
        dark.terminate()

        let large = launch(.light, .xl, scenario: "large-amounts")
        let amount = item("fund.returns.amount", in: large)
        XCTAssertTrue(amount.waitForExistence(timeout: 12))
        XCTAssertLessThan(amount.frame.height, 90, "大字号下金额仍是一行（至多缩小），不折成两行")
        XCTAssertLessThanOrEqual(amount.frame.maxX, large.frame.width)
        attachScreenshot("fund-returns-large-light-xl-top")
    }

    @MainActor
    func testLargeAmountsInTheCalendar() {
        let app = launch(.light, .standard, scenario: "large-amounts")
        openCalendar(in: app)
        let amount = item("fund.returns.amount", in: app)
        XCTAssertTrue(amount.waitForExistence(timeout: 8))
        XCTAssertLessThan(amount.frame.height, 40, "月盈亏的金额只占一行")

        // 翻页的箭头与年月之间要有空隙：灰圆不能压住年份的数字。
        let previous = app.buttons["fund.calendar.previous"]
        let title = item("fund.calendar.title", in: app)
        // 灰圆直径 32，圆心就是按钮的中心（点击范围 44 比圆大一圈，量框的边会把这一圈也算进空隙）。
        let circleEdge = previous.frame.midX + 16
        XCTAssertGreaterThanOrEqual(title.frame.minX - circleEdge, 4, "灰圆不能贴着年份的数字")
        XCTAssertGreaterThanOrEqual(previous.frame.width, 44, "点击范围不小于 44 pt")

        tapWhenSettled(cell("2026-12-07", in: app))
        let detail = item("fund.calendar.detail.title", in: app)
        XCTAssertTrue(detail.label.contains("当日收益 +"), detail.label)
        attachScreenshot("fund-calendar-large-light-standard-month")

        tapWhenSettled(item("fund.calendar.mode", in: app).buttons["年"])
        waitUntil(item("fund.calendar.title", in: app), "label == '2026年'", "年视图的标题")
        attachScreenshot("fund-calendar-large-light-standard-year")
    }

    // MARK: 日历

    @MainActor
    func testCalendarMonthShowsEachKindOfDay() {
        let app = launch(.light, .standard)
        openCalendar(in: app)
        XCTAssertEqual(item("fund.calendar.title", in: app).label, "2026年12月")
        // 有收益的、亏的、持平的、净值还没公布的今天、将来的休息日、今天之后的、周末。
        XCTAssertEqual(label("2026-12-07", in: app), "2026-12-07 周一 · 当日收益 +210.49")
        XCTAssertEqual(label("2026-12-03", in: app), "2026-12-03 周四 · 当日收益 -35.40")
        XCTAssertEqual(label("2026-12-02", in: app), "2026-12-02 周三 · 当日收益 0.00")
        XCTAssertEqual(label("2026-12-08", in: app), "2026-12-08 周二 · 净值还没公布（今天）")
        XCTAssertEqual(label("2026-12-25", in: app), "2026-12-25 周五 · 休息日", "圣诞节是将来的休息日，提前标出来")
        XCTAssertEqual(label("2026-12-09", in: app), "2026-12-09 周三 · 没有记录")
        XCTAssertFalse(cell("2026-12-05", in: app).exists, "周末没有净值，不排")
        XCTAssertFalse(cell("2026-12-06", in: app).exists)
        attachScreenshot("fund-calendar-light-standard-month")
    }

    @MainActor
    func testTappingADayShowsItsDetail() {
        let app = launch(.light, .standard)
        openCalendar(in: app)
        XCTAssertEqual(
            item("fund.calendar.detail.title", in: app).label,
            "2026-12-08 周二 · 净值还没公布", "打开日历默认选中今天")

        tapWhenSettled(cell("2026-12-07", in: app))
        XCTAssertEqual(
            item("fund.calendar.detail.title", in: app).label, "2026-12-07 周一 · 当日收益 +210.49")
        XCTAssertEqual(
            item("fund.calendar.detail.more", in: app).label, "累计收益 +2,162.23　市值 30,042.23")
        XCTAssertTrue(cell("2026-12-07", in: app).isSelected)
        attachScreenshot("fund-calendar-light-standard-detail")

        // 将来的日子整格变淡、点不了：圣诞节是提前标出的休息日，点了也选不上，选中的仍是 7 号。
        // 25 号在日历的第四行，标准屏幕上落在折叠线以下，要先慢慢拖进屏幕中间再点。
        scrollToMiddle(cell("2026-12-25", in: app), in: app)
        tapWhenSettled(cell("2026-12-25", in: app))
        XCTAssertEqual(
            item("fund.calendar.detail.title", in: app).label, "2026-12-07 周一 · 当日收益 +210.49", "将来的日子点不了")
        XCTAssertTrue(cell("2026-12-07", in: app).isSelected)

        // 休息日没有第二行：往前翻到十一月，选感恩节。
        let previous = app.buttons["fund.calendar.previous"]
        reveal(previous, in: app)
        tapWhenSettled(previous)
        waitUntil(item("fund.calendar.title", in: app), "label == '2026年11月'", "往前翻一个月")
        scrollToMiddle(cell("2026-11-26", in: app), in: app)
        tapWhenSettled(cell("2026-11-26", in: app))
        XCTAssertEqual(item("fund.calendar.detail.title", in: app).label, "2026-11-26 周四 · 休息日")
        XCTAssertFalse(item("fund.calendar.detail.more", in: app).exists, "休息日没有第二行")

        tapWhenSettled(cell("2026-11-26", in: app))
        XCTAssertEqual(item("fund.calendar.detail.title", in: app).label, "2026-11-26 周四 · 休息日", "再点同一格仍保持选中")
    }

    @MainActor
    func testCalendarPaging() {
        let app = launch(.light, .standard)
        openCalendar(in: app)
        let next = app.buttons["fund.calendar.next"]
        let previous = app.buttons["fund.calendar.previous"]
        XCTAssertFalse(next.isEnabled, "今天所在的月之后翻不动")
        XCTAssertTrue(previous.isEnabled)

        tapWhenSettled(previous)
        waitUntil(item("fund.calendar.title", in: app), "label == '2026年11月'", "往前翻一个月")
        XCTAssertEqual(label("2026-11-26", in: app), "2026-11-26 周四 · 休息日", "美国感恩节")
        XCTAssertEqual(label("2026-11-25", in: app), "2026-11-25 周三 · 当日收益 -13.85")
        XCTAssertTrue(next.isEnabled)
        attachScreenshot("fund-calendar-light-standard-november")

        // 十月有一整个黄金周的休息日。
        tapWhenSettled(previous)
        waitUntil(item("fund.calendar.title", in: app), "label == '2026年10月'", "再往前")
        XCTAssertEqual(label("2026-10-01", in: app), "2026-10-01 周四 · 休息日")
        XCTAssertEqual(label("2026-10-07", in: app), "2026-10-07 周三 · 休息日")

        tapWhenSettled(previous)
        tapWhenSettled(previous)
        waitUntil(item("fund.calendar.title", in: app), "label == '2026年8月'", "最早一条记录在八月")
        XCTAssertFalse(previous.isEnabled, "最早一条记录所在的月之前翻不动")
        XCTAssertEqual(label("2026-08-14", in: app), "2026-08-14 周五 · 没有记录", "第一条记录之前留空")
        XCTAssertEqual(label("2026-08-17", in: app), "2026-08-17 周一 · 当日收益 +7.35")

        tapWhenSettled(next)
        waitUntil(item("fund.calendar.title", in: app), "label == '2026年9月'", "往后翻回去")
    }

    @MainActor
    func testCalendarYear() {
        let app = launch(.light, .standard)
        openCalendar(in: app)
        let mode = item("fund.calendar.mode", in: app)
        tapWhenSettled(mode.buttons["年"])
        waitUntil(item("fund.calendar.title", in: app), "label == '2026年'", "年视图的标题")
        XCTAssertEqual(item("fund.calendar.month.12", in: app).label, "2026年12月 · 当日收益 +303.29")
        XCTAssertEqual(item("fund.calendar.month.11", in: app).label, "2026年11月 · 当日收益 +1,080.12")
        XCTAssertEqual(item("fund.calendar.month.8", in: app).label, "2026年8月 · 当日收益 -180.49")
        XCTAssertEqual(item("fund.calendar.month.1", in: app).label, "2026年1月 · 没有记录")
        XCTAssertFalse(app.buttons["fund.calendar.next"].isEnabled, "今年之后翻不动")
        XCTAssertFalse(app.buttons["fund.calendar.previous"].isEnabled, "最早一条记录在今年")
        attachScreenshot("fund-calendar-light-standard-year")

        tapWhenSettled(item("fund.calendar.month.11", in: app))
        XCTAssertFalse(item("fund.calendar.detail.title", in: app).exists, "年视图不展示明细卡")

        tapWhenSettled(mode.buttons["月"])
        waitUntil(item("fund.calendar.title", in: app), "label == '2026年12月'", "回到月视图，仍是今天所在的月")
    }

    @MainActor
    func testCalendarKeepsItsMonthWhenSwitchingToTheChartAndBack() {
        let app = launch(.light, .standard)
        openCalendar(in: app)
        tapWhenSettled(app.buttons["fund.calendar.previous"])
        waitUntil(item("fund.calendar.title", in: app), "label == '2026年11月'", "先翻到上个月")

        // 翻到的月份存在「收益」一块里（上面的统计行跟着它变），切到曲线再切回来不丢，与 Web 一致。
        let mode = item("fund.returns.mode", in: app)
        reveal(mode, in: app)
        tapWhenSettled(mode.buttons["累计收益"])
        XCTAssertTrue(item("fund.returns.chart", in: app).waitForExistence(timeout: 6))
        tapWhenSettled(mode.buttons["单日盈亏"])
        waitUntil(item("fund.calendar.title", in: app), "label == '2026年11月'", "切回来仍停在上个月")
    }

    @MainActor
    func testCalendarDark() {
        let app = launch(.dark, .standard)
        openCalendar(in: app)
        tapWhenSettled(cell("2026-12-03", in: app))
        attachScreenshot("fund-calendar-dark-standard")
    }

    @MainActor
    func testCalendarAccessibilityXL() {
        let app = launch(.light, .xl)
        openCalendar(in: app)
        XCTAssertTrue(item("fund.calendar.title", in: app).exists)
        XCTAssertTrue(cell("2026-12-07", in: app).exists, "大字号下格子还在，读屏软件读的是完整的一句话")
        // 翻页器的标题大得几乎占满一行：灰圆不能压到年月上，两个箭头也不能被挤出卡片。
        let previous = app.buttons["fund.calendar.previous"]
        let next = app.buttons["fund.calendar.next"]
        let title = item("fund.calendar.title", in: app)
        XCTAssertLessThanOrEqual(previous.frame.maxX, title.frame.minX + 0.5, "左箭头的灰圆不压年月")
        XCTAssertLessThanOrEqual(title.frame.maxX, next.frame.minX + 0.5, "右箭头不压年月")
        XCTAssertLessThanOrEqual(next.frame.maxX, app.frame.width, "右箭头没被挤出屏幕")
        attachScreenshot("fund-calendar-light-xl")
        tapWhenSettled(cell("2026-12-03", in: app))
        XCTAssertEqual(item("fund.calendar.detail.title", in: app).label, "2026-12-03 周四 · 当日收益 -35.40")
        attachScreenshot("fund-calendar-light-xl-detail")
    }

    // MARK: 空与失败

    @MainActor
    func testNoHistoryYetSaysSo() {
        let app = launch(.light, .standard, scenario: "history-empty")
        XCTAssertTrue(app.staticTexts["还没有历史曲线，添加基金并等净值公布后出现。"].waitForExistence(timeout: 12))
        XCTAssertFalse(item("fund.returns.range", in: app).exists, "没有历史就没有区间选择")
        XCTAssertFalse(item("fund.returns.chart", in: app).exists)
        XCTAssertTrue(item("fund.summary.value", in: app).exists, "持仓页其余部分照常")
        attachScreenshot("fund-returns-empty-light-standard")
    }

    @MainActor
    func testNoFundsAtAllAlsoHasNoHistory() {
        let app = launch(.light, .standard, scenario: "empty")
        XCTAssertTrue(app.staticTexts["还没有历史曲线，添加基金并等净值公布后出现。"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts["还没有持仓，点「添加基金」开始记账。"].exists)
    }

    @MainActor
    func testHistoryFailureExplainsAndOffersRetry() {
        let app = launch(.light, .standard, scenario: "history-error")
        XCTAssertTrue(item("inlineAlert", in: app).waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts["无法读取收益"].exists)
        XCTAssertTrue(app.staticTexts["基金服务暂时读不出历史曲线"].exists, "写服务器的原话")
        XCTAssertTrue(item("fund.summary.value", in: app).exists, "曲线读不到不影响持仓")
        XCTAssertFalse(item("fund.returns.range", in: app).exists)
        attachScreenshot("fund-returns-error-light-standard")

        app.buttons["重试"].tap()
        XCTAssertTrue(item("inlineAlert", in: app).waitForExistence(timeout: 12), "夹具一直是失败的：重试后仍是失败提示")
    }

    @MainActor
    func testHistoryFailureDark() {
        let app = launch(.dark, .standard, scenario: "history-error")
        XCTAssertTrue(item("inlineAlert", in: app).waitForExistence(timeout: 12))
        attachScreenshot("fund-returns-error-dark-standard")
    }

    // MARK: 帮手

    @MainActor
    private func launch(
        _ appearance: FixtureAppearance, _ size: FixtureTextSize, scenario: String? = nil
    ) -> XCUIApplication {
        launchTool(
            "fund", appearance, size, scenario: scenario,
            arguments: ["-fund.sort", "", "-fund.holdings.open", ""])
    }

    @MainActor
    private func item(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
    }

    /// cell 是日历里某一天的那一格。
    @MainActor
    private func cell(_ date: String, in app: XCUIApplication) -> XCUIElement {
        item("fund.calendar.cell.\(date)", in: app)
    }

    @MainActor
    private func label(_ date: String, in app: XCUIApplication) -> String {
        cell(date, in: app).label
    }

    /// openCalendar 切到「单日盈亏」并滚到日历的标题处。
    @MainActor
    private func openCalendar(in app: XCUIApplication) {
        let mode = item("fund.returns.mode", in: app)
        XCTAssertTrue(mode.waitForExistence(timeout: 12))
        reveal(mode, in: app)
        choose("单日盈亏", in: mode, of: app)
        XCTAssertTrue(item("fund.calendar.title", in: app).waitForExistence(timeout: 8))
        reveal(item("fund.calendar.title", in: app), in: app)
    }

    /// choose 在分段控件里点一段；无障碍字号下它是点开的菜单，先点开再点菜单项。
    @MainActor
    private func choose(_ title: String, in picker: XCUIElement, of app: XCUIApplication) {
        let segment = picker.buttons[title]
        if segment.exists {
            tapWhenSettled(segment)
        } else {
            tapWhenSettled(picker)
            tapWhenSettled(app.buttons[title])
        }
    }

    /// scrollToMiddle 把元素慢慢拖到屏幕中线附近：`reveal` 是快划，惯性会把元素冲到顶栏底下，
    /// 那里 XCUITest 仍认为点得到、点下去却落在顶栏上；慢拖并在抬手前停住，页面不带惯性。
    @MainActor
    private func scrollToMiddle(_ element: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(element.waitForExistence(timeout: 12), "要点的元素得先出现：\(element)")
        let window = app.frame
        for _ in 0..<10 {
            let offset = element.frame.midY - window.midY
            if abs(offset) < window.height * 0.15 { return }
            let up = offset > 0
            let step = min(abs(offset), window.height * 0.5) / window.height
            let startY: CGFloat = up ? 0.75 : 0.25
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: startY))
            let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? startY - step : startY + step))
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.3)
        }
    }

    /// reveal 滑动页面，直到元素点得到：元素在屏幕上半以上就往下拉，否则往上推。
    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, attempts: Int = 10) {
        XCTAssertTrue(element.waitForExistence(timeout: 12), "要点的元素得先出现：\(element)")
        for _ in 0..<attempts where !element.isHittable {
            if element.frame.midY < app.frame.midY { app.swipeDown() } else { app.swipeUp() }
        }
    }
}
