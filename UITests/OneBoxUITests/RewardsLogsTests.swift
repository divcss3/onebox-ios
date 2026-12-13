import XCTest

/// 微软积分的最近的错误与日志界面测试：夹具回放，不连真实服务器。
/// 错误来自总览（场景 `history` 里有三条错误），日志是单独的接口。
/// 时间按设备的时区显示，所以这里只断言时间「在」，不断言它的值；值的写法在单元测试里验。
final class RewardsLogsTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor
    func testErrorsAreCollapsedByDefault() {
        let app = launch(.light, .standard, scenario: "history")
        let errors = item("rewards.errors.toggle", in: app)
        reveal(errors, in: app)
        XCTAssertEqual(errors.value as? String, "已折叠")
        XCTAssertEqual(errors.label, "最近的错误（3）")
        XCTAssertFalse(item("rewards.history.toggle", in: app).exists, "运行记录板块已去掉")
        XCTAssertFalse(item("rewards.errors.line.0", in: app).exists)
        reveal(app.buttons["rewards.logs.open"], in: app)
        attachScreenshot("rewards-errors-collapsed-light-standard")
    }

    // MARK: 最近的错误

    @MainActor
    func testNoErrorsNoErrorsSection() {
        let app = launch(.light, .standard)
        XCTAssertFalse(item("rewards.errors.toggle", in: app).exists, "总览里没有错误，这一块就不出现")
        XCTAssertFalse(item("rewards.history.toggle", in: app).exists)
    }

    @MainActor
    func testErrorsListExpands() {
        let app = launch(.light, .standard, scenario: "history")
        let toggle = item("rewards.errors.toggle", in: app)
        reveal(toggle, in: app)
        tapWhenSettled(toggle)
        XCTAssertEqual(toggle.value as? String, "已展开")
        for offset in 0...2 {
            XCTAssertTrue(item("rewards.errors.line.\(offset)", in: app).waitForExistence(timeout: 5))
        }
        // 每条的标题是「时间 · 名字」，名字依次取标题、平台、账号；下面是脚本的原话。
        let first = item("rewards.errors.line.0", in: app).label
        XCTAssertTrue(first.contains(" · login"), "有标题就写标题：\(first)")
        XCTAssertTrue(first.contains("Login failed: fixture"), "写脚本的原话：\(first)")
        XCTAssertTrue(item("rewards.errors.line.1", in: app).label.contains(" · mobile"), "没有标题就写平台")
        XCTAssertTrue(item("rewards.errors.line.2", in: app).label.contains(" · carol@example.test"), "都没有就写账号")
        scrollDown(app, by: 0.5)
        attachSettled("rewards-errors-light-standard")
    }

    /// 错误是同一个分组里的几行：相邻两条只隔一条发丝线。
    @MainActor
    func testErrorLinesAreRowsOfOneGroup() {
        let app = launch(.light, .standard, scenario: "history")
        let toggle = item("rewards.errors.toggle", in: app)
        reveal(toggle, in: app)
        tapWhenSettled(toggle)
        let first = item("rewards.errors.line.0", in: app)
        let second = item("rewards.errors.line.1", in: app)
        XCTAssertTrue(second.waitForExistence(timeout: 5))
        XCTAssertLessThan(second.frame.minY - first.frame.maxY, 2, "相邻两条贴在一起：\(first.frame) \(second.frame)")
        XCTAssertEqual(first.frame.width, second.frame.width, accuracy: 1)
        XCTAssertGreaterThanOrEqual(first.frame.width, app.frame.width - 40, "行撑满分组容器，只留页面左右的边距")
    }

    // MARK: 日志

    /// 「刷新」是这一页的操作，在导航栏右侧（只有图标，靠无障碍标签说话），页面内容里不再有第二份；说明那句话留在列表上方。
    @MainActor
    func testRefreshLivesInTheNavigationBar() {
        let app = openLogs(.light, .standard)
        XCTAssertTrue(item("rewards.logs.list", in: app).waitForExistence(timeout: 10))
        let refresh = app.navigationBars["日志"].buttons["rewards.logs.refresh"]
        XCTAssertTrue(refresh.exists, "「刷新」在导航栏里")
        XCTAssertTrue(refresh.isHittable)
        XCTAssertEqual(refresh.label, "刷新", "只有图标的按钮靠无障碍标签说话")
        XCTAssertEqual(
            app.descendants(matching: .any).matching(identifier: "rewards.logs.refresh").count, 1, "页面内容里不再有第二份")
        XCTAssertLessThan(
            item("rewards.logs.note", in: app).frame.maxY, item("rewards.logs.list", in: app).frame.minY + 1,
            "说明在列表上方")
    }

    /// 读的路上是一块骨架，「刷新」在导航栏里也是灰的。
    @MainActor
    func testLogsLoadingShowsASkeleton() {
        let app = openLogs(.light, .standard, scenario: "logs-loading")
        let skeleton = item("loadState.loading", in: app)
        XCTAssertTrue(skeleton.waitForExistence(timeout: 10))
        XCTAssertGreaterThan(skeleton.frame.height, 30, "加载中是几行骨架，不是一行字：\(skeleton.frame)")
        XCTAssertFalse(item("rewards.logs.list", in: app).exists)
        let refresh = app.navigationBars["日志"].buttons["rewards.logs.refresh"]
        XCTAssertTrue(refresh.exists)
        XCTAssertFalse(refresh.isEnabled, "读的时候「刷新」是灰的")
        attachSettled("rewards-logs-loading-light-standard")
    }

    @MainActor
    func testLogsPageLight() {
        let app = openLogs(.light, .standard)
        XCTAssertTrue(app.navigationBars["日志"].exists)
        XCTAssertEqual(item("rewards.logs.note", in: app).label, "最近 200 条，最新的在最上面。")
        let list = item("rewards.logs.list", in: app)
        XCTAssertTrue(list.waitForExistence(timeout: 10))
        XCTAssertTrue(item("rewards.logs.line.0", in: app).label.contains("Fixture summary"), "最新的在最上面")
        XCTAssertTrue(item("rewards.logs.line.7", in: app).label.contains("Fixture run started"), "最旧的在最下面")
        attachSettled("rewards-logs-light-standard")
    }

    @MainActor
    func testLogLevelsAreSpokenAsWellAsColoured() {
        let app = openLogs(.light, .standard)
        XCTAssertTrue(item("rewards.logs.list", in: app).waitForExistence(timeout: 10))
        // 倒过来之后：0 摘要、1 警告、2 长的一行、3 错误、4 搜索、5 警告、6 登录、7 开始。
        XCTAssertTrue(item("rewards.logs.line.3", in: app).label.hasPrefix("错误："), "错误行旁白里带级别词")
        XCTAssertTrue(item("rewards.logs.line.1", in: app).label.hasPrefix("警告："), "警告行旁白里带级别词")
        XCTAssertFalse(item("rewards.logs.line.0", in: app).label.hasPrefix("错误："), "平常的行不带")
    }

    @MainActor
    func testLogsPageDark() {
        let app = openLogs(.dark, .standard)
        XCTAssertTrue(item("rewards.logs.list", in: app).waitForExistence(timeout: 10))
        attachSettled("rewards-logs-dark-standard")
    }

    @MainActor
    func testLogsPageAccessibilitySize() {
        let app = openLogs(.light, .xl)
        XCTAssertTrue(item("rewards.logs.list", in: app).waitForExistence(timeout: 10))
        attachSettled("rewards-logs-light-xl")
        scrollDown(app, by: 0.8)
        attachSettled("rewards-logs-light-xl-scrolled")
    }

    @MainActor
    func testRefreshReadsAgainAndKeepsTheLines() {
        let app = openLogs(.light, .standard)
        XCTAssertTrue(item("rewards.logs.list", in: app).waitForExistence(timeout: 10))
        let refresh = app.buttons["rewards.logs.refresh"]
        tapWhenSettled(refresh)
        XCTAssertTrue(item("rewards.logs.line.0", in: app).waitForExistence(timeout: 5))
        waitUntil(refresh, "isEnabled == true", "读完之后「刷新」又能点了")
        XCTAssertFalse(item("loadState.stale", in: app).exists, "刷新成功不写「暂时刷新不了」")
    }

    @MainActor
    func testBackFromLogsReturnsToThePage() {
        let app = openLogs(.light, .standard)
        XCTAssertTrue(item("rewards.logs", in: app).waitForExistence(timeout: 10))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(item("tool.rewards.root", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["rewards.logs.open"].waitForExistence(timeout: 5), "回到总览页，日志入口还在")
        XCTAssertFalse(item("rewards.logs", in: app).exists)
    }

    @MainActor
    func testNoLogsSaysSo() {
        let app = openLogs(.light, .standard, scenario: "logs-empty")
        XCTAssertTrue(app.staticTexts["还没有日志。"].waitForExistence(timeout: 10))
        XCTAssertFalse(item("rewards.logs.list", in: app).exists)
        attachSettled("rewards-logs-empty-light-standard")
    }

    @MainActor
    func testLogsFailureIsWrittenInThePageWithRetry() {
        let app = openLogs(.light, .standard, scenario: "logs-failed")
        let alert = item("inlineAlert", in: app)
        XCTAssertTrue(alert.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["无法加载日志"].exists)
        XCTAssertTrue(app.staticTexts["连不上 Rewards 服务，请确认容器正在运行"].exists, "写服务器的原话")
        XCTAssertTrue(app.buttons["重试"].exists)
        XCTAssertFalse(item("toast.error", in: app).exists, "读日志是静默的，失败写在页面里，不弹提示")
        attachSettled("rewards-logs-failed-light-standard")
    }

    // MARK: 辅助

    @MainActor
    private func launch(
        _ appearance: FixtureAppearance, _ size: FixtureTextSize, scenario: String? = nil
    ) -> XCUIApplication {
        launchTool("rewards", appearance, size, scenario: scenario)
    }

    @MainActor
    private func item(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
    }

    /// openLogs 点「查看最近的日志」推入日志页。
    @MainActor
    private func openLogs(
        _ appearance: FixtureAppearance, _ size: FixtureTextSize, scenario: String? = nil
    ) -> XCUIApplication {
        let app = launch(appearance, size, scenario: scenario)
        let open = app.buttons["rewards.logs.open"]
        reveal(open, in: app, attempts: 14)
        tapWhenSettled(open)
        XCTAssertTrue(item("rewards.logs", in: app).waitForExistence(timeout: 10), "推入日志页")
        return app
    }

    /// reveal 往上推页面，直到元素点得到。
    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, attempts: Int = 8) {
        XCTAssertTrue(element.waitForExistence(timeout: 12), "要点的元素得先出现：\(element)")
        for _ in 0..<attempts where !element.isHittable { app.swipeUp() }
    }

    /// scrollDown 把页面往上推一段（手指从下往上拖 `fraction` 个屏高），比整屏翻页更好控制看到哪一块。
    @MainActor
    private func scrollDown(_ app: XCUIApplication, by fraction: CGFloat) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85 - fraction))
        start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
    }

    /// attachSettled 等动画走完再截图。
    @MainActor
    private func attachSettled(_ name: String) {
        Thread.sleep(forTimeInterval: 0.7)
        attachScreenshot(name)
    }
}
