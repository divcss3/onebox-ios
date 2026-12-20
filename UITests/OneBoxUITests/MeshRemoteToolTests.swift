import XCTest

/// MeshRemote 从上游整体镜像进来，自己的 MeshCentral 网络不经过 OneBox 夹具；
/// 界面测试只验「更多」里的入口、首次引导与添加服务器表单这些不连服务器的静态流程。
final class MeshRemoteToolTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor
    private func launch(
        _ appearance: FixtureAppearance, _ size: FixtureTextSize, onboarding: Bool
    ) -> XCUIApplication {
        launchTool(
            "mesh-remote", appearance, size,
            arguments: ["-meshremote.hasSeenOnboarding", onboarding ? "NO" : "YES"])
    }

    @MainActor
    private func root(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["tool.mesh-remote.root"]
    }

    @MainActor
    func testOpeningFromMoreShowsOnboarding() {
        FailureEvidence.install()
        let app = XCUIApplication()
        app.launchArguments += [
            "-OneBoxFixtureMode", "YES", "-OneBoxSignedIn", "YES", "-OneBoxColorScheme", "light",
            "-meshremote.hasSeenOnboarding", "NO",
        ]
        app.launch()
        tapWhenSettled(app.tabBars.firstMatch.buttons["更多"])
        let entry = app.buttons["more.tool.mesh-remote"]
        XCTAssertTrue(entry.waitForExistence(timeout: 10), "「更多」里应有 MeshRemote")
        attachScreenshot("meshremote-more-entry-light-standard")
        tapWhenSettled(entry)
        XCTAssertTrue(root(app).waitForExistence(timeout: 15), "点开 MeshRemote 应进入它的根视图")
        XCTAssertTrue(app.buttons["跳过"].waitForExistence(timeout: 15), "首次进入应显示 MeshRemote 的引导")
        attachScreenshot("meshremote-onboarding-light-standard")
    }

    @MainActor
    func testSkippingOnboardingShowsEmptyServerListInEveryAppearanceAndSize() {
        for appearance in [FixtureAppearance.light, .dark] {
            for size in [FixtureTextSize.standard, .xl] {
                let app = launch(appearance, size, onboarding: true)
                XCTAssertTrue(root(app).waitForExistence(timeout: 15), "没进到 MeshRemote")
                XCTAssertTrue(app.buttons["跳过"].waitForExistence(timeout: 15), "首次进入应显示引导")
                tapWhenSettled(app.buttons["跳过"])
                XCTAssertTrue(app.buttons["添加服务器"].waitForExistence(timeout: 10), "跳过引导后应看到空服务器列表")
                attachScreenshot("meshremote-empty-\(appearance.rawValue)-\(size.rawValue)")
                app.terminate()
            }
        }
    }

    @MainActor
    func testAddServerFormOpens() {
        let app = launch(.light, .standard, onboarding: false)
        XCTAssertTrue(root(app).waitForExistence(timeout: 15), "没进到 MeshRemote")
        let add = app.buttons["添加服务器"]
        XCTAssertTrue(add.waitForExistence(timeout: 10), "没有服务器时应显示「添加服务器」")
        tapWhenSettled(add)
        XCTAssertTrue(app.navigationBars["添加服务器"].waitForExistence(timeout: 10), "应弹出添加服务器表单")
        XCTAssertTrue(app.buttons["取消"].exists, "表单应有取消按钮")
        attachScreenshot("meshremote-add-server-light-standard")
    }
}
