import XCTest

/// 系统管理「日志」界面测试：夹具回放，不连真实服务器。
/// 夹具是静态回放：筛选条件换了之后服务器回对应的那份（unit=mihomo 有一份单独的），所以这里能验选择服务后的结果；
/// 自动刷新的节奏由单元测试验，这里验控件都在、复制会提示、各种状态的样子与浅色/深色/大字号截图。
final class SystemLogsTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor
    func testLogsLight() {
        let app = openLogs(.light, .standard)
        XCTAssertTrue(item("system.logs.list", in: app).waitForExistence(timeout: 10))
        XCTAssertEqual(item("system.logs.note", in: app).label, "只读查看本机 systemd 服务的最近日志。")
        XCTAssertTrue(item("system.logs.line.0", in: app).label.contains("auth: request failed"))
        XCTAssertTrue(item("system.logs.line.1", in: app).label.contains("sending the sign-in code is slow"))
        XCTAssertTrue(item("system.logs.line.4", in: app).label.contains("onebox started"))
        XCTAssertTrue(app.navigationBars["日志"].buttons["system.logs.refresh"].exists)
        XCTAssertTrue(app.navigationBars["日志"].buttons["system.logs.copy"].exists)
        XCTAssertTrue(app.buttons["system.logs.unit"].exists)
        XCTAssertTrue(app.buttons["system.logs.range"].exists)
        XCTAssertTrue(app.buttons["system.logs.level"].exists)
        XCTAssertTrue(app.buttons["system.logs.lines"].exists)
        XCTAssertTrue(app.textFields["system.logs.keyword"].exists)
        XCTAssertTrue(app.switches["system.logs.autoRefresh"].exists)
        attachScreenshot("system-logs-light-standard")
    }

    @MainActor
    func testLogsDark() {
        let app = openLogs(.dark, .standard)
        XCTAssertTrue(item("system.logs.list", in: app).waitForExistence(timeout: 10))
        attachScreenshot("system-logs-dark-standard")
    }

    @MainActor
    func testLogsAccessibilityXL() {
        let app = openLogs(.light, .xl)
        XCTAssertTrue(item("system.logs.list", in: app).waitForExistence(timeout: 10))
        attachScreenshot("system-logs-light-xl")
        app.swipeUp()
        attachScreenshot("system-logs-light-xl-scrolled")
    }

    @MainActor
    func testAddingAServiceFilterShowsThatServicesLogs() {
        let app = openLogs(.light, .standard)
        XCTAssertTrue(item("system.logs.list", in: app).waitForExistence(timeout: 10))
        tapWhenSettled(app.buttons["system.logs.unit"])
        tapWhenSettled(app.buttons["mihomo"])
        waitUntil(
            item("system.logs.line.0", in: app), "label CONTAINS 'DomainSuffix(live.com)'",
            "选了 mihomo 之后应显示 mihomo 的夹具")
    }

    @MainActor
    func testCopyingShowsAToast() {
        let app = openLogs(.light, .standard)
        XCTAssertTrue(item("system.logs.list", in: app).waitForExistence(timeout: 10))
        tapWhenSettled(app.navigationBars["日志"].buttons["system.logs.copy"])
        XCTAssertTrue(waitForToast("success", containing: "已复制日志", in: app))
    }

    @MainActor
    func testLoadingShowsSkeleton() {
        let app = openLogs(.light, .standard, scenario: "logs-loading")
        let loading = item("loadState.loading", in: app)
        XCTAssertTrue(loading.waitForExistence(timeout: 10))
        XCTAssertGreaterThan(loading.frame.height, 60)
        XCTAssertFalse(item("system.logs.list", in: app).exists)
        attachScreenshot("system-logs-loading-light-standard")
    }

    @MainActor
    func testEmptyStateSaysSo() {
        let app = openLogs(.light, .standard, scenario: "logs-empty")
        XCTAssertTrue(app.staticTexts["没有符合条件的日志。"].waitForExistence(timeout: 10))
        XCTAssertFalse(item("system.logs.list", in: app).exists)
        attachScreenshot("system-logs-empty-light-standard")
    }

    @MainActor
    func testFailureOffersRetry() {
        let app = openLogs(.light, .standard, scenario: "logs-error")
        XCTAssertTrue(app.staticTexts["无法加载日志"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["读取日志失败"].exists)
        XCTAssertTrue(app.buttons["重试"].exists)
        XCTAssertFalse(item("system.logs.list", in: app).exists)
        attachScreenshot("system-logs-error-light-standard")
    }

    @MainActor
    func testTruncatedNoteIsShown() {
        let app = openLogs(.light, .standard, scenario: "logs-truncated")
        XCTAssertTrue(item("system.logs.truncated", in: app).waitForExistence(timeout: 10))
        XCTAssertEqual(item("system.logs.truncated", in: app).label, "日志较多，只显示最新的一部分。")
        attachScreenshot("system-logs-truncated-light-standard")
    }

    @MainActor
    private func openLogs(
        _ appearance: FixtureAppearance, _ size: FixtureTextSize, scenario: String? = nil
    ) -> XCUIApplication {
        let app = launchTool("system", appearance, size, scenario: scenario)
        let row = item("system.row.logs", in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 12))
        tapWhenSettled(row)
        XCTAssertTrue(app.navigationBars["日志"].waitForExistence(timeout: 5))
        return app
    }

    @MainActor
    private func item(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
    }
}
