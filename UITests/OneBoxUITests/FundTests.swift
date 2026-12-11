import XCTest

/// 基金界面测试（持仓与汇总）：夹具回放，不连真实服务器。
/// 排序与折叠存在本机的 UserDefaults 里，会在测试之间留下；所以每次启动都用参数把这两项盖回默认，
/// 只有验证「下次进来还是这样」的那一条第二次启动不盖。
final class FundTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    // MARK: 默认

    @MainActor
    func testDefaultLight() {
        let app = launch(.light, .standard)
        XCTAssertTrue(item("fund.summary.value", in: app).waitForExistence(timeout: 12))
        XCTAssertEqual(item("fund.summary.value", in: app).label, "¥30,042.23")
        XCTAssertEqual(item("fund.summary.daily", in: app).label, "当日收益 +210.49")
        XCTAssertEqual(item("fund.summary.total", in: app).label, "累计收益 +2,162.23")
        XCTAssertEqual(item("fund.summary.navDate", in: app).label, "净值日 2026-12-07")
        XCTAssertFalse(item("fund.summary.behind", in: app).exists, "净值是新的，不提示等待")
        XCTAssertFalse(item("fund.summary.degraded", in: app).exists, "节假日数据取到了，不提示估算")
        XCTAssertEqual(item("fund.holdings.toggle", in: app).value as? String, "已展开", "没存过偏好时持仓默认展开")
        attachScreenshot("fund-default-light-standard")

        XCTAssertEqual(cardOrder(in: app), [1, 2, 3, 4], "默认按市值从大到小")
        // 整张卡片是进详情页的链接，读成一句话：名字，代码与净值日，涨跌幅，三个数，再加定投与待确认的徽标。
        XCTAssertEqual(
            item("fund.card.1", in: app).label,
            "示例纳斯达克100指数A，000001 · 2026-12-07，+1.23%，市值 20,004.23，日收益 +243.06，总收益 +2,004.23，定 100，待确认 1 笔")
        XCTAssertEqual(
            item("fund.card.2", in: app).label,
            "示例标普500指数A，000002 · 2026-12-07，-0.45%，市值 7,204.80，日收益 -32.57，总收益 +324.80", "没开定投、没有待确认流水的没有徽标")
        XCTAssertEqual(
            item("fund.card.3", in: app).label,
            "示例景顺长城成长混合，000003 · 2026-12-07，0.00%，市值 2,833.20，日收益 0.00，总收益 -166.80，定 50")
        XCTAssertEqual(
            item("fund.card.4", in: app).label, "000004，000004 · —，市值 0.00，日收益 0.00，总收益 0.00，待确认 1 笔",
            "名字是空串时写代码，还没有净值日写破折号、没有涨跌幅")
        app.swipeUp()
        attachScreenshot("fund-default-light-scrolled")
    }

    @MainActor
    func testDefaultDark() {
        let app = launch(.dark, .standard)
        XCTAssertTrue(item("fund.summary.value", in: app).waitForExistence(timeout: 12))
        attachScreenshot("fund-default-dark-standard")
        app.swipeUp()
        attachScreenshot("fund-default-dark-scrolled")
    }

    @MainActor
    func testDefaultAccessibilityXL() {
        let app = launch(.light, .xl)
        XCTAssertTrue(item("fund.summary.value", in: app).waitForExistence(timeout: 12))
        XCTAssertTrue(item("fund.sort", in: app).exists, "大字号下排序菜单仍然在")
        attachScreenshot("fund-default-light-xl")
        app.swipeUp()
        attachScreenshot("fund-default-light-xl-scrolled")
    }

    // MARK: 导航栏与分组

    /// 页面级操作（添加基金、排序）在导航栏右侧：添加贴着右边缘、排序在它左边，各自点得到，页面内容里不再有第二份。
    /// 导航栏按钮的热区由系统保证不小于 44 pt（无障碍树里量到的是玻璃按钮的可见部分，比热区小），所以这里不量尺寸。
    @MainActor
    func testPageActionsLiveInTheNavigationBar() {
        let app = launch(.light, .standard)
        XCTAssertTrue(item("fund.summary.value", in: app).waitForExistence(timeout: 12))
        let bar = app.navigationBars["基金"]
        XCTAssertTrue(bar.exists)
        for id in ["fund.add.open", "fund.sort"] {
            let button = bar.buttons[id]
            XCTAssertTrue(button.exists, "「\(id)」在导航栏里")
            XCTAssertTrue(button.isHittable, "「\(id)」点得到")
            XCTAssertEqual(app.descendants(matching: .any).matching(identifier: id).count, 1, "页面内容里不再有第二份「\(id)」")
        }
        XCTAssertLessThan(bar.buttons["fund.sort"].frame.minX, bar.buttons["fund.add.open"].frame.minX, "排序在添加的左边")
        XCTAssertEqual(bar.buttons["fund.add.open"].label, "添加基金", "只有图标的按钮靠无障碍标签说话")
        XCTAssertEqual(bar.buttons["fund.sort"].label, sortReading("市值 ↓"), "排序按钮读出当前的排法")
        attachScreenshot("fund-navbar-light-standard")
    }

    /// 持仓是一个分组列表：相邻两行只隔一条发丝线，不再是一张张分开的卡片。
    @MainActor
    func testHoldingsAreRowsOfOneGroup() {
        let app = launch(.light, .standard)
        let first = item("fund.card.1", in: app)
        XCTAssertTrue(first.waitForExistence(timeout: 12))
        let second = item("fund.card.2", in: app)
        XCTAssertTrue(second.exists)
        XCTAssertLessThanOrEqual(second.frame.minY - first.frame.maxY, 2, "相邻两行贴在一起")
        XCTAssertGreaterThanOrEqual(first.frame.width, app.frame.width - 40, "行撑满分组容器，只留页面左右的边距")
    }

    // MARK: 排序

    @MainActor
    func testSortMenuReordersTheCards() {
        let app = launch(.light, .standard)
        XCTAssertTrue(item("fund.sort", in: app).waitForExistence(timeout: 12))
        XCTAssertEqual(item("fund.sort", in: app).label, sortReading("市值 ↓"))

        item("fund.sort", in: app).tap()
        XCTAssertTrue(app.buttons["日收益"].waitForExistence(timeout: 5), "菜单里要有「日收益」")
        attachScreenshot("fund-sort-menu-light-standard")
        app.buttons["日收益"].tap()
        XCTAssertEqual(item("fund.sort", in: app).label, sortReading("日收益 ↓"), "换一项默认降序")
        XCTAssertEqual(cardOrder(in: app), [1, 3, 4, 2], "日收益相等的按编号")
        app.swipeUp()
        attachScreenshot("fund-sort-daily-light-standard")

        choose("日收益 ↓", in: app)
        XCTAssertEqual(item("fund.sort", in: app).label, sortReading("日收益 ↑"), "再点正在用的那一项切换方向")
        XCTAssertEqual(cardOrder(in: app), [2, 3, 4, 1])

        choose("总收益", in: app)
        XCTAssertEqual(item("fund.sort", in: app).label, sortReading("总收益 ↓"))
        XCTAssertEqual(cardOrder(in: app), [1, 2, 4, 3])
    }

    @MainActor
    func testSortAndCollapseAreRemembered() {
        let first = launch(.light, .standard)
        XCTAssertTrue(item("fund.sort", in: first).waitForExistence(timeout: 12))
        choose("总收益", in: first)
        XCTAssertEqual(item("fund.sort", in: first).label, sortReading("总收益 ↓"))
        first.terminate()

        // 第二次启动不盖偏好：排序是上一次选的。
        let second = launchTool("fund", .light, .standard)
        XCTAssertTrue(item("fund.sort", in: second).waitForExistence(timeout: 12))
        XCTAssertEqual(item("fund.sort", in: second).label, sortReading("总收益 ↓"), "下次进来还是上次选的排序")
        XCTAssertEqual(cardOrder(in: second), [1, 2, 4, 3])
        item("fund.holdings.toggle", in: second).tap()
        XCTAssertEqual(item("fund.holdings.toggle", in: second).value as? String, "已折叠")
        second.terminate()

        let third = launchTool("fund", .light, .standard)
        XCTAssertTrue(item("fund.holdings.toggle", in: third).waitForExistence(timeout: 12))
        XCTAssertEqual(item("fund.holdings.toggle", in: third).value as? String, "已折叠", "折叠状态也记着")
        XCTAssertFalse(item("fund.card.1", in: third).exists)
        // 还原成默认，免得影响没有盖偏好的启动。
        item("fund.holdings.toggle", in: third).tap()
        XCTAssertTrue(item("fund.sort", in: third).waitForExistence(timeout: 5))
        choose("市值", in: third)
        XCTAssertEqual(item("fund.sort", in: third).label, sortReading("市值 ↓"))
    }

    // MARK: 折叠

    @MainActor
    func testHoldingsCanBeCollapsed() {
        let app = launch(.light, .standard)
        XCTAssertTrue(item("fund.card.1", in: app).waitForExistence(timeout: 12))
        item("fund.holdings.toggle", in: app).tap()
        XCTAssertEqual(item("fund.holdings.toggle", in: app).value as? String, "已折叠")
        XCTAssertTrue(waitForDisappearance(of: item("fund.card.1", in: app)), "收起后卡片不在视图里")
        XCTAssertFalse(item("fund.sort", in: app).exists)
        XCTAssertTrue(item("fund.summary.value", in: app).exists, "汇总不受折叠影响")
        attachScreenshot("fund-collapsed-light-standard")

        item("fund.holdings.toggle", in: app).tap()
        XCTAssertTrue(item("fund.card.1", in: app).waitForExistence(timeout: 5))
    }

    // MARK: 各种状态

    @MainActor
    func testEmptyExplainsHowToStart() {
        let app = launch(.light, .standard, scenario: "empty")
        XCTAssertTrue(app.staticTexts["还没有持仓，点「添加基金」开始记账。"].waitForExistence(timeout: 12))
        XCTAssertFalse(item("fund.summary.value", in: app).exists, "没有基金时不摆汇总的数")
        XCTAssertTrue(item("fund.holdings.empty", in: app).exists)
        XCTAssertEqual(item("fund.holdings.empty", in: app).label, "当前没有持仓。")
        attachScreenshot("fund-empty-light-standard")
    }

    /// 空状态里带一个按钮，直接打开「添加基金」，不必再去找导航栏里的加号。
    @MainActor
    func testEmptyOffersToAddAFundRightThere() {
        let app = launch(.light, .standard, scenario: "empty")
        let action = item("emptyState.action", in: app)
        XCTAssertTrue(action.waitForExistence(timeout: 12))
        XCTAssertEqual(action.label, "添加基金")
        tapWhenSettled(action)
        XCTAssertTrue(item("fund.add", in: app).waitForExistence(timeout: 10), "空状态里的按钮打开添加基金")
    }

    @MainActor
    func testEmptyDark() {
        let app = launch(.dark, .standard, scenario: "empty")
        XCTAssertTrue(app.staticTexts["还没有持仓，点「添加基金」开始记账。"].waitForExistence(timeout: 12))
        attachScreenshot("fund-empty-dark-standard")
    }

    @MainActor
    func testOnlyArchivedFundsShowTheHistoryNote() {
        let app = launch(.light, .standard, scenario: "history-only")
        let note = item("fund.historyOnly", in: app)
        XCTAssertTrue(note.waitForExistence(timeout: 12))
        XCTAssertEqual(note.label, "当前没有在持仓的基金；以下为历史汇总，尚无净值日。")
        XCTAssertEqual(item("fund.summary.value", in: app).label, "¥0.00")
        XCTAssertEqual(item("fund.summary.total", in: app).label, "累计收益 +50.00")
        XCTAssertFalse(item("fund.summary.navDate", in: app).exists, "没有净值日就没有这一行")
        XCTAssertEqual(item("fund.holdings.empty", in: app).label, "当前没有持仓。")
        attachScreenshot("fund-history-only-light-standard")
    }

    @MainActor
    func testBehindAndDegradedCalendarAreSaid() {
        let app = launch(.light, .standard, scenario: "nav-behind")
        XCTAssertTrue(item("fund.summary.behind", in: app).waitForExistence(timeout: 12))
        XCTAssertEqual(item("fund.summary.behind", in: app).label, "等待净值公布")
        XCTAssertEqual(item("fund.summary.degraded", in: app).label, "取不到节假日数据，开放日按周一到周五估算")
        XCTAssertEqual(item("fund.summary.navDate", in: app).label, "净值日 2026-12-05")
        attachScreenshot("fund-behind-light-standard")
    }

    @MainActor
    func testBehindDark() {
        let app = launch(.dark, .standard, scenario: "nav-behind")
        XCTAssertTrue(item("fund.summary.behind", in: app).waitForExistence(timeout: 12))
        attachScreenshot("fund-behind-dark-standard")
    }

    @MainActor
    func testLoadFailureExplainsAndOffersRetry() {
        let app = launch(.light, .standard, scenario: "error")
        XCTAssertTrue(item("inlineAlert", in: app).waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts["无法读取持仓"].exists)
        XCTAssertTrue(app.staticTexts["基金服务暂时读不出持仓"].exists, "写服务器的原话")
        XCTAssertTrue(app.buttons["重试"].exists)
        XCTAssertFalse(item("fund.holdingsSection", in: app).exists, "一次都没读到过，不摆持仓")
        attachScreenshot("fund-error-light-standard")

        app.buttons["重试"].tap()
        XCTAssertTrue(item("inlineAlert", in: app).waitForExistence(timeout: 12), "夹具一直是失败的：重试后仍是失败提示")
    }

    @MainActor
    func testLoadFailureDark() {
        let app = launch(.dark, .standard, scenario: "error")
        XCTAssertTrue(item("inlineAlert", in: app).waitForExistence(timeout: 12))
        attachScreenshot("fund-error-dark-standard")
    }

    /// 第一次读还没回来时各块是骨架：汇总、持仓、收益与纳指 ETF 各占自己的位置，不是整页一个转圈；导航栏里的操作一开始就在。
    @MainActor
    func testLoadingShowsSkeletonsInsteadOfASpinner() {
        let app = launch(.light, .standard, scenario: "loading")
        let skeletons = app.descendants(matching: .any).matching(identifier: "loadState.loading")
        XCTAssertTrue(skeletons.firstMatch.waitForExistence(timeout: 12))
        XCTAssertGreaterThanOrEqual(skeletons.count, 3, "汇总、持仓、收益各是一块骨架")
        XCTAssertTrue(app.navigationBars["基金"].buttons["fund.add.open"].exists, "没读到数据，加号也在")
        XCTAssertFalse(item("fund.card.1", in: app).exists)
        XCTAssertFalse(app.activityIndicators.firstMatch.exists, "加载中不用转圈")
        attachScreenshot("fund-loading-light-standard")
    }

    @MainActor
    func testLoadingDark() {
        let app = launch(.dark, .standard, scenario: "loading")
        XCTAssertTrue(
            app.descendants(matching: .any).matching(identifier: "loadState.loading").firstMatch
                .waitForExistence(timeout: 12))
        attachScreenshot("fund-loading-dark-standard")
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

    /// cardOrder 按屏幕上从上到下的顺序，列出现在摆着的基金卡片编号。
    @MainActor
    private func cardOrder(in app: XCUIApplication) -> [Int] {
        let cards = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier MATCHES %@", #"fund\.card\.[0-9]+"#))
        return (0..<cards.count)
            .map { cards.element(boundBy: $0) }
            .compactMap { card -> (id: Int, y: CGFloat)? in
                guard let id = Int(card.identifier.dropFirst("fund.card.".count)) else { return nil }
                return (id, card.frame.minY)
            }
            .sorted { $0.y < $1.y }
            .map(\.id)
    }

    /// sortReading 是排序按钮读出的话：名字加此刻的排法（导航栏里的按钮收不到 `accessibilityValue`，所以并进了标签）。
    private func sortReading(_ value: String) -> String {
        "持仓排序，\(value)"
    }

    /// choose 打开排序菜单，点其中名叫 `title` 的一项。
    @MainActor
    private func choose(_ title: String, in app: XCUIApplication) {
        item("fund.sort", in: app).tap()
        let option = app.buttons[title]
        XCTAssertTrue(option.waitForExistence(timeout: 5), "菜单里要有「\(title)」")
        option.tap()
    }
}
