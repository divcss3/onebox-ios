import XCTest

/// 币安界面测试（收益统计与盈亏日历）：夹具回放（`Fixtures/binance/state.json` 的统计、`history*.json` 的逐日流水），不连真实服务器，更不会下单。
/// 默认夹具：起始资金 1,000，现在 1,250.50；记账从 2026-10-12 开始，今天是 2026-12-08；
/// 12 月亏 30.20（前三天一赚两亏），11 月赚 185.40，10 月赚 95.30，全年赚 250.50。
/// `flat` 是账本还没开始记账（统计与日历都只有一句话），`calendar-error` 是读日历失败，
/// `cloud-unreachable` 是云服务连不上（统计与日历不依赖它），`not-configured` 是云服务没配置（统计没有、日历有）。
final class BinanceHistoryTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    // MARK: 默认夹具

    @MainActor
    func testStatsShowTheFourPeriods() {
        let app = launch(.light, .standard)
        let capital = item("binance.stats.capital", in: app)
        // 滚到最后一块统计露出来为止：「收益」整张卡（标题、资金、四块）才都在屏幕里。
        reveal(item("binance.stats.tile.total", in: app), in: app)
        XCTAssertEqual(capital.label, "当前资金 1,250.50 美元，起始 1,000.00 美元")
        let tiles = [
            "today": "今日，收益率 +1.00%，+12.34 美元", "month": "本月，收益率 -2.36%，-30.20 美元",
            "year": "本年，收益率 +25.05%，+250.50 美元", "total": "累计，收益率 +25.05%，+250.50 美元",
        ]
        for (key, label) in tiles {
            let tile = item("binance.stats.tile.\(key)", in: app)
            XCTAssertTrue(tile.exists, key)
            XCTAssertEqual(tile.label, label, key)
        }
        XCTAssertFalse(item("binance.stats.pending", in: app).exists, "有统计就没有「还在准备」那句话")
        attachScreenshot("binance-stats-light-standard")
    }

    @MainActor
    func testCalendarOpensOnTodaysMonth() {
        let app = launch(.light, .standard)
        let title = item("binance.calendar.title", in: app)
        reveal(title, in: app)
        XCTAssertEqual(title.label, "2026-12")
        XCTAssertTrue(app.segmentedControls["binance.calendar.mode"].buttons["月"].isSelected, "默认看月")
        XCTAssertTrue(item("binance.calendar.previous", in: app).isEnabled)
        XCTAssertFalse(item("binance.calendar.next", in: app).isEnabled, "今天所在的月之后没有可看的")
        XCTAssertEqual(item("binance.calendar.hint", in: app).label, "点一格，查看明细")
        XCTAssertFalse(item("binance.calendar.detail", in: app).exists)
        XCTAssertFalse(item("binance.calendar.loading", in: app).exists, "读到了就没有「正在读取」那句话")

        let cells = [
            "2026-12-01": "2026-12-01：+8.45 美元，收益率 +0.66%",
            "2026-12-02": "2026-12-02：-22.18 美元，收益率 -1.72%",
            "2026-12-03": "2026-12-03：-32.89 美元，收益率 -2.60%",
            "2026-12-04": "2026-12-04：+4.06 美元，收益率 +0.33%",
            "2026-12-07": "2026-12-07：+0.02 美元，收益率 0.00%",
            "2026-12-08": "2026-12-08：+12.34 美元，收益率 +1.00%（今天）",
            "2026-12-05": "2026-12-05", "2026-12-09": "2026-12-09", "2026-12-31": "2026-12-31",
        ]
        for (date, label) in cells {
            let cell = item("binance.calendar.cell.\(date)", in: app)
            XCTAssertTrue(cell.exists, date)
            XCTAssertEqual(cell.label, label, date)
        }
        XCTAssertEqual(item("binance.calendar.summary", in: app).label, "2026-12 合计亏损 30.20 美元，收益率 2.36%")
        reveal(item("binance.calendar.summary", in: app), in: app)
        attachScreenshot("binance-calendar-light-standard")
    }

    @MainActor
    func testWeeksStartOnMonday() {
        let app = launch(.light, .standard)
        reveal(item("binance.calendar.summary", in: app), in: app)
        // 2026-12-01 是周二：第一行从周二起，周日（12-06）收尾；12-07 是下一行的周一，12-08 与它同行、在它右边一列。
        let tuesday = item("binance.calendar.cell.2026-12-01", in: app).frame
        let sunday = item("binance.calendar.cell.2026-12-06", in: app).frame
        let monday = item("binance.calendar.cell.2026-12-07", in: app).frame
        let nextTuesday = item("binance.calendar.cell.2026-12-08", in: app).frame
        let nextMonday = item("binance.calendar.cell.2026-12-14", in: app).frame
        XCTAssertEqual(tuesday.minX, nextTuesday.minX, accuracy: 1, "同是周二，在同一列")
        XCTAssertEqual(monday.minX, nextMonday.minX, accuracy: 1, "同是周一，在同一列")
        XCTAssertLessThan(monday.minX, tuesday.minX, "周一在周二的左边")
        XCTAssertGreaterThan(sunday.minX, tuesday.minX, "周日是最右边的一列")
        XCTAssertEqual(tuesday.minY, sunday.minY, accuracy: 1, "12-01 与 12-06 在第一行")
        XCTAssertEqual(monday.minY, nextTuesday.minY, accuracy: 1, "12-07 与 12-08 在第二行")
        XCTAssertLessThan(tuesday.minY, monday.minY)
        XCTAssertLessThan(monday.minY, nextMonday.minY)
    }

    @MainActor
    func testAMonthThatStartsOnSundayPutsTheFirstInTheLastColumn() {
        let app = launch(.light, .standard)
        let previous = item("binance.calendar.previous", in: app)
        reveal(previous, in: app)
        tapWhenSettled(previous)
        XCTAssertEqual(item("binance.calendar.title", in: app).label, "2026-11")
        // 2026-11-01 是周日：独占第一行的最后一格，11-02（周一）在第二行的第一格。
        let sunday = item("binance.calendar.cell.2026-11-01", in: app).frame
        let monday = item("binance.calendar.cell.2026-11-02", in: app).frame
        XCTAssertGreaterThan(sunday.minX, monday.minX)
        XCTAssertLessThan(sunday.minY, monday.minY)
        attachScreenshot("binance-calendar-sunday-start-light-standard")
    }

    // MARK: 点一天

    @MainActor
    func testTappingADayShowsItsFiguresAndTappingAgainPutsItAway() {
        let app = launch(.light, .standard)
        let cell = item("binance.calendar.cell.2026-12-03", in: app)
        reveal(cell, in: app)
        tapWhenSettled(cell)

        let detail = item("binance.calendar.detail", in: app)
        XCTAssertTrue(detail.waitForExistence(timeout: 5))
        XCTAssertEqual(detail.label, "2026-12-03：-32.89 美元，收益率 -2.60%")
        XCTAssertFalse(item("binance.calendar.hint", in: app).exists, "有明细就不再显示提示")
        XCTAssertTrue(cell.isSelected, "选中的格子要让读屏软件知道")
        attachScreenshot("binance-calendar-detail-light-standard")

        let other = item("binance.calendar.cell.2026-12-04", in: app)
        tapWhenSettled(other)
        waitUntil(detail, "label == '2026-12-04：+4.06 美元，收益率 +0.33%'", "点另一天，明细换成那一天")
        XCTAssertFalse(cell.isSelected)

        tapWhenSettled(other)
        waitUntilGone(detail, "再点同一天，明细收起")
        XCTAssertTrue(item("binance.calendar.hint", in: app).waitForExistence(timeout: 5), "提示回来了")
    }

    @MainActor
    func testPagingForgetsTheSelectedDay() {
        let app = launch(.light, .standard)
        let cell = item("binance.calendar.cell.2026-12-03", in: app)
        reveal(cell, in: app)
        tapWhenSettled(cell)
        XCTAssertTrue(item("binance.calendar.detail", in: app).waitForExistence(timeout: 5))

        tapWhenSettled(item("binance.calendar.previous", in: app))
        XCTAssertEqual(item("binance.calendar.title", in: app).label, "2026-11")
        waitUntilGone(item("binance.calendar.detail", in: app), "翻页之后选中的那一天不在了")
        XCTAssertTrue(item("binance.calendar.hint", in: app).exists)
    }

    // MARK: 翻页

    @MainActor
    func testMonthsPageBackToTheStartOfTheLedgerAndNoFurther() {
        let app = launch(.light, .standard)
        let previous = item("binance.calendar.previous", in: app)
        let next = item("binance.calendar.next", in: app)
        let title = item("binance.calendar.title", in: app)
        reveal(previous, in: app)

        tapWhenSettled(previous)
        XCTAssertEqual(title.label, "2026-11")
        XCTAssertEqual(item("binance.calendar.summary", in: app).label, "2026-11 合计盈利 185.40 美元，收益率 16.93%")
        XCTAssertEqual(
            item("binance.calendar.cell.2026-11-24", in: app).label, "2026-11-24：+58.10 美元，收益率 +4.76%")
        XCTAssertTrue(next.isEnabled)

        tapWhenSettled(previous)
        XCTAssertEqual(title.label, "2026-10")
        XCTAssertEqual(item("binance.calendar.summary", in: app).label, "2026-10 合计盈利 95.30 美元，收益率 9.53%")
        XCTAssertFalse(previous.isEnabled, "记账从 10 月开始，再往前没有可看的")
        XCTAssertEqual(
            item("binance.calendar.cell.2026-10-12", in: app).label, "2026-10-12：+5.20 美元，收益率 +0.52%", "起始那一天算")
        XCTAssertEqual(
            item("binance.calendar.cell.2026-10-05", in: app).label, "2026-10-05", "起始之前的日子没有数字")
        attachScreenshot("binance-calendar-first-month-light-standard")

        tapWhenSettled(next)
        tapWhenSettled(next)
        XCTAssertEqual(title.label, "2026-12")
        XCTAssertFalse(next.isEnabled)
    }

    @MainActor
    func testYearViewShowsTwelveMonths() {
        let app = launch(.light, .standard)
        let picker = app.segmentedControls["binance.calendar.mode"]
        reveal(picker, in: app)
        choose("年", in: picker, of: app)

        let title = item("binance.calendar.title", in: app)
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, "2026年")
        XCTAssertFalse(item("binance.calendar.hint", in: app).exists, "年视图没有可点的格子，也就没有提示")
        let months = [
            1: "1月", 9: "9月", 10: "10月 盈利 95.3", 11: "11月 盈利 185.4", 12: "12月 亏损 30.2",
        ]
        for (month, label) in months {
            let cell = item("binance.calendar.month.\(month)", in: app)
            XCTAssertTrue(cell.exists, "\(month) 月")
            XCTAssertEqual(cell.label, label, "\(month) 月")
        }
        XCTAssertEqual(item("binance.calendar.summary", in: app).label, "2026年 合计盈利 250.50 美元，收益率 25.05%")
        XCTAssertFalse(item("binance.calendar.previous", in: app).isEnabled, "记账从 2026 年开始")
        XCTAssertFalse(item("binance.calendar.next", in: app).isEnabled, "今年之后没有可看的")
        reveal(item("binance.calendar.summary", in: app), in: app)
        attachScreenshot("binance-calendar-year-light-standard")

        choose("月", in: picker, of: app)
        waitUntil(title, "label == '2026-12'", "换回月视图，回到今天所在的月")
    }

    // MARK: 没有数据

    @MainActor
    func testANewLedgerOnlyHasTheTwoSentences() {
        let app = launch(.light, .standard, scenario: "flat")
        let pending = item("binance.stats.pending", in: app)
        reveal(pending, in: app)
        XCTAssertEqual(pending.label, "收益统计还在准备：OneBox 读到第一批收入流水之后就会显示。")
        let loading = item("binance.calendar.loading", in: app)
        XCTAssertTrue(loading.exists)
        XCTAssertEqual(loading.label, "日历正在读取；读不到时会自动重试。")
        for id in ["binance.stats.capital", "binance.calendar.title", "binance.calendar.summary"] {
            XCTAssertFalse(item(id, in: app).exists, "没开始记账时不画零：\(id)")
        }
        attachScreenshot("binance-calendar-new-ledger-light-standard")
    }

    @MainActor
    func testReadingTheCalendarFailsQuietly() {
        let app = launch(.light, .standard, scenario: "calendar-error")
        XCTAssertTrue(item("binance.pair.QQQUSDT.price", in: app).waitForExistence(timeout: 12), "页面其余部分不受影响")
        XCTAssertEqual(item("binance.pair.QQQUSDT.price", in: app).label, "505.00")
        let loading = item("binance.calendar.loading", in: app)
        reveal(loading, in: app)
        XCTAssertEqual(loading.label, "日历正在读取；读不到时会自动重试。")
        XCTAssertFalse(item("binance.failure.title", in: app).exists, "日历读不到不弹失败横幅，页面照常")
        XCTAssertTrue(item("binance.stats.capital", in: app).exists, "统计来自状态，照常显示")
    }

    @MainActor
    func testStatsAndCalendarDoNotNeedTheCloudService() {
        let app = launch(.light, .standard, scenario: "cloud-unreachable")
        let capital = item("binance.stats.capital", in: app)
        reveal(capital, in: app)
        XCTAssertTrue(capital.exists)
        XCTAssertTrue(item("binance.calendar.title", in: app).exists)
        XCTAssertEqual(item("binance.calendar.title", in: app).label, "2026-12")
    }

    @MainActor
    func testAnUnconfiguredCloudServiceStillShowsTheCalendar() {
        let app = launch(.light, .standard, scenario: "not-configured")
        let pending = item("binance.stats.pending", in: app)
        reveal(pending, in: app)
        XCTAssertTrue(pending.exists, "没配置云服务就没有收益统计")
        XCTAssertTrue(item("binance.calendar.title", in: app).exists, "但账本在 OneBox 自己手里，日历照常")
    }

    // MARK: 深色与大字号

    @MainActor
    func testCalendarInDark() {
        let app = launch(.dark, .standard)
        reveal(item("binance.stats.tile.total", in: app), in: app)
        attachScreenshot("binance-stats-dark-standard")
        reveal(item("binance.calendar.summary", in: app), in: app)
        attachScreenshot("binance-calendar-dark-standard")
        let cell = item("binance.calendar.cell.2026-12-02", in: app)
        tapWhenSettled(cell)
        XCTAssertTrue(item("binance.calendar.detail", in: app).waitForExistence(timeout: 5))
        attachScreenshot("binance-calendar-detail-dark-standard")
    }

    @MainActor
    func testCalendarWithLargeText() {
        let app = launch(.light, .xl)
        let capital = item("binance.stats.capital", in: app)
        reveal(capital, in: app)
        attachScreenshot("binance-stats-light-xl")
        for key in ["today", "month", "year", "total"] {
            XCTAssertTrue(item("binance.stats.tile.\(key)", in: app).exists, key)
        }
        reveal(item("binance.stats.tile.total", in: app), in: app)
        attachScreenshot("binance-stats-light-xl-tiles")
        let title = item("binance.calendar.title", in: app)
        reveal(title, in: app)
        attachScreenshot("binance-calendar-light-xl")
        XCTAssertEqual(title.label, "2026-12")
        XCTAssertTrue(item("binance.calendar.cell.2026-12-03", in: app).exists, "大字号下格子也都在")
        reveal(item("binance.calendar.summary", in: app), in: app)
        attachScreenshot("binance-calendar-light-xl-summary")
    }

    // MARK: 辅助

    @MainActor
    private func launch(
        _ appearance: FixtureAppearance, _ size: FixtureTextSize, scenario: String? = nil
    ) -> XCUIApplication {
        launchTool("binance", appearance, size, scenario: scenario)
    }

    @MainActor
    private func item(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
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

    /// reveal 滑动页面，直到元素点得到：元素在屏幕上半以上就往下拉，否则往上推。
    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, attempts: Int = 14) {
        XCTAssertTrue(element.waitForExistence(timeout: 12), "要点的元素得先出现：\(element)")
        for _ in 0..<attempts where !element.isHittable {
            scrollPage(app, towardsTop: element.frame.midY < app.frame.midY)
        }
    }

    /// scrollPage 在屏幕最左边的空白处拖一段：空仓的页面里有两排滑块，从屏幕中间起拖会落在滑块上，页面纹丝不动。
    @MainActor
    private func scrollPage(_ app: XCUIApplication, towardsTop: Bool) {
        let from = CGVector(dx: 0.02, dy: towardsTop ? 0.3 : 0.8)
        let to = CGVector(dx: 0.02, dy: towardsTop ? 0.8 : 0.3)
        app.coordinate(withNormalizedOffset: from).press(
            forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: to))
    }
}
