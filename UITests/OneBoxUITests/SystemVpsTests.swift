import XCTest

/// 「系统管理 → VPS 线路」的界面测试：夹具场景 `vps` 只给这一组设置与两条线路，验面板、切换卡、线路列表与两种主题。
final class SystemVpsTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor
    func testVpsPanelLight() {
        let app = launch(.light)
        tapWhenSettled(item("system.row.vps", in: app))

        XCTAssertTrue(app.navigationBars["VPS 线路"].waitForExistence(timeout: 5))
        XCTAssertTrue(item("system.vps.panel", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(item("system.vps.ingress", in: app).exists, "外网入口卡在")
        XCTAssertTrue(item("system.vps.egress", in: app).exists, "币安出口卡在")
        XCTAssertTrue(item("system.vps.node.1", in: app).exists, "线路卡片要列出日本")
        attachScreenshot("system-vps-light-standard")

        app.swipeUp()
        XCTAssertTrue(item("system.vps.node.2", in: app).exists, "也要列出韩国")
        XCTAssertTrue(app.textFields["system.field.vps.domain"].exists)
        attachScreenshot("system-vps-light-scrolled")
    }

    @MainActor
    func testVpsPanelDark() {
        let app = launch(.dark)
        tapWhenSettled(item("system.row.vps", in: app))
        XCTAssertTrue(item("system.vps.panel", in: app).waitForExistence(timeout: 10))
        attachScreenshot("system-vps-dark-standard")
    }

    @MainActor
    private func launch(_ appearance: FixtureAppearance) -> XCUIApplication {
        launchTool("system", appearance, scenario: "vps")
    }

    @MainActor
    private func item(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
    }
}
