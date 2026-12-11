import XCTest

/// 冒烟：App 能起来、第一屏是对的。用夹具模式，所以不碰真实的钥匙串、也不连任何服务器。
final class SmokeTests: XCTestCase {
    @MainActor
    func testLaunchShowsTheConnectScreen() {
        let app = XCUIApplication()
        app.launchArguments += ["-OneBoxFixtureMode", "YES"]
        app.launch()

        let title = app.staticTexts["connect.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 10), "没有任何凭据的冷启动应当停在连接界面")
        XCTAssertEqual(title.label, "连接 OneBox")
        attachScreenshot("launch-connect")
    }
}
