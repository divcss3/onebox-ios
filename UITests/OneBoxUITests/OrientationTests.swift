import XCTest

/// 方向策略的界面测试：除了 MeshRemote 的远程桌面页，所有页面都强制竖屏；远程桌面页跟随设备朝向自适应横屏，离开后立刻回竖屏。
final class OrientationTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor
    private func isLandscape(_ app: XCUIApplication) -> Bool {
        let frame = app.windows.firstMatch.frame
        return frame.width > frame.height
    }

    @MainActor
    private func waitForOrientation(_ app: XCUIApplication, landscape: Bool, timeout: TimeInterval = 8) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if isLandscape(app) == landscape { return true }
            Thread.sleep(forTimeInterval: 0.2)
        }
        return isLandscape(app) == landscape
    }

    @MainActor
    func testOrdinaryToolStaysPortraitWhenDeviceTurnsLandscape() {
        XCUIDevice.shared.orientation = .portrait
        defer { XCUIDevice.shared.orientation = .portrait }
        FailureEvidence.install()
        let app = launchTool("binance", .light, .standard)
        XCTAssertTrue(app.descendants(matching: .any)["tool.binance.root"].waitForExistence(timeout: 15))
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(waitForOrientation(app, landscape: false), "普通应用页应强制竖屏")
        attachScreenshot("orientation-ordinary-tool-portrait")
    }

    @MainActor
    func testMeshRemoteNonDesktopPagesStayPortrait() {
        XCUIDevice.shared.orientation = .portrait
        defer { XCUIDevice.shared.orientation = .portrait }
        FailureEvidence.install()
        let app = launchTool(
            "mesh-remote", .light, .standard, arguments: ["-meshremote.hasSeenOnboarding", "YES"])
        XCTAssertTrue(app.buttons["添加服务器"].waitForExistence(timeout: 15), "应进到 MeshRemote 服务器列表")
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(waitForOrientation(app, landscape: false), "MeshRemote 非远程桌面页应强制竖屏")
        attachScreenshot("orientation-meshremote-list-portrait")
    }

    @MainActor
    func testRemoteDesktopAllowsLandscapeAndLeavingReturnsToPortrait() {
        XCUIDevice.shared.orientation = .portrait
        defer { XCUIDevice.shared.orientation = .portrait }
        FailureEvidence.install()
        let app = launchTool(
            "mesh-remote", .light, .standard,
            arguments: ["-meshremote.hasSeenOnboarding", "YES", "-meshremote.openDesktop", "YES"])
        let entry = app.descendants(matching: .any)["meshremote.fixture.openDesktop"]
        XCTAssertTrue(entry.waitForExistence(timeout: 15), "应先停在夹具设备的入口页")
        XCTAssertTrue(waitForOrientation(app, landscape: false), "入口页应强制竖屏")
        tapWhenSettled(entry)
        XCTAssertTrue(app.buttons["关闭"].waitForExistence(timeout: 10), "应推入远程桌面页")
        XCTAssertTrue(waitForOrientation(app, landscape: false), "进入远程桌面页时默认竖屏")
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(waitForOrientation(app, landscape: true), "远程桌面页应跟随设备转成横屏")
        attachScreenshot("orientation-remote-desktop-landscape")
        let back = app.navigationBars.buttons.element(boundBy: 0)
        XCTAssertTrue(back.waitForExistence(timeout: 5), "远程桌面页应有返回按钮")
        tapWhenSettled(back)
        XCTAssertTrue(waitForOrientation(app, landscape: false), "离开远程桌面页后应立刻转回竖屏")
        attachScreenshot("orientation-after-leaving-desktop-portrait")
    }
}
