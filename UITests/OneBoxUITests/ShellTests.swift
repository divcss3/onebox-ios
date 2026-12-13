import XCTest

/// 外壳的界面测试：用夹具模式（不连任何服务器）起一个已登录的 App，看底部的标签栏、居中的导航标题、「更多」与离开确认。
/// 截图是给人看的（`node scripts/ios.mjs screenshots`），断言只守「元素在、点得动、几何不越界」。
final class ShellTests: XCTestCase {
    private enum Appearance: String {
        case light
        case dark
    }

    /// TextSize 是两档字号：默认，与「辅助功能 3」（`AccessibilityXL`）。
    private enum TextSize: String {
        case standard
        case xl

        var category: String? {
            self == .xl ? "UICTContentSizeCategoryAccessibilityXL" : nil
        }
    }

    override func setUp() {
        continueAfterFailure = false
    }

    // MARK: 标签栏与导航标题

    @MainActor
    func testTabBarShowsTheThreeToolsAndMore() {
        let app = launchShell(.light, .standard)
        XCTAssertTrue(tab("币安", in: app).waitForExistence(timeout: 10), "已登录后底部应当有标签栏")
        for title in ["币安", "基金", "服务器监控", "更多"] {
            XCTAssertTrue(tab(title, in: app).exists, "标签栏应当有「\(title)」")
        }
        XCTAssertEqual(app.tabBars.firstMatch.buttons.count, 4, "标签栏只有这四项")
        XCTAssertTrue(
            app.descendants(matching: .any)["tool.binance.root"].waitForExistence(timeout: 10), "默认落在币安")
        XCTAssertTrue(tab("币安", in: app).isSelected, "币安的标签应当是选中的")
        assertBarsGeometry(app)
        attachScreenshot("shell-tabs-light-standard")
    }

    @MainActor
    func testTabBarDark() {
        let app = launchShell(.dark, .standard)
        XCTAssertTrue(tab("币安", in: app).waitForExistence(timeout: 10))
        assertBarsGeometry(app)
        attachScreenshot("shell-tabs-dark-standard")
    }

    @MainActor
    func testTabBarLargestText() {
        let app = launchShell(.light, .xl)
        XCTAssertTrue(tab("币安", in: app).waitForExistence(timeout: 10))
        for title in ["币安", "基金", "服务器监控", "更多"] {
            XCTAssertTrue(tab(title, in: app).isHittable, "最大字号下「\(title)」仍然点得到")
        }
        attachScreenshot("shell-tabs-light-xl")
    }

    @MainActor
    func testTitleIsCenteredInlineAndTappingItDoesNothing() {
        let app = launchShell(.light, .standard)
        let bar = app.navigationBars["币安"]
        XCTAssertTrue(bar.waitForExistence(timeout: 10), "导航标题是应用名")
        let title = bar.staticTexts["币安"]
        XCTAssertTrue(title.exists)
        XCTAssertEqual(title.frame.midX, app.frame.midX, accuracy: 8, "标题居中")
        XCTAssertLessThan(title.frame.height, 40, "内联标题，不是大标题")

        title.tap()
        XCTAssertFalse(app.sheets.firstMatch.exists, "点标题没有动作：不弹面板")
        XCTAssertTrue(app.descendants(matching: .any)["tool.binance.root"].exists)
        XCTAssertTrue(bar.exists)
    }

    @MainActor
    func testSwitchingTabsKeepsEachTabsNavigation() {
        let app = launchShell(.light, .standard)
        tapWhenSettled(tab("基金", in: app))
        XCTAssertTrue(app.descendants(matching: .any)["tool.fund.root"].waitForExistence(timeout: 10), "点基金标签进入基金")
        XCTAssertTrue(app.navigationBars["基金"].exists, "标题换成基金")
        XCTAssertTrue(tab("基金", in: app).isSelected)

        // 在基金里推入一只基金的详情页，再切去别的标签、切回来：详情页还在。
        let card = app.descendants(matching: .any)["fund.card.1"]
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        tapWhenSettled(card)
        XCTAssertTrue(app.navigationBars["示例纳斯达克100指数A"].waitForExistence(timeout: 10))
        tapWhenSettled(tab("币安", in: app))
        XCTAssertTrue(app.descendants(matching: .any)["tool.binance.root"].waitForExistence(timeout: 10))
        tapWhenSettled(tab("基金", in: app))
        XCTAssertTrue(app.navigationBars["示例纳斯达克100指数A"].waitForExistence(timeout: 10), "切回来仍停在详情页：每个标签有自己的导航栈")
        attachScreenshot("shell-tab-state-kept")
    }

    // MARK: 更多

    @MainActor
    func testMoreListsTheOtherToolsTheAccountAndTheFooter() {
        let app = launchShell(.light, .standard)
        tapWhenSettled(tab("更多", in: app))

        XCTAssertTrue(app.navigationBars["更多"].waitForExistence(timeout: 5), "标题是「更多」")
        for id in ["files", "system", "rewards", "backup", "weizhang", "agent", "clash"] {
            XCTAssertTrue(app.buttons["more.tool.\(id)"].exists, "「更多」里应当列出 \(id)")
        }
        for id in ["binance", "fund", "monitor"] {
            XCTAssertFalse(app.buttons["more.tool.\(id)"].exists, "标签栏里已有的 \(id) 不重复列")
        }
        XCTAssertTrue(
            app.descendants(matching: .any)["more.account"].label.contains("me@example.test"), "账号一行写着登录的邮箱")
        XCTAssertTrue(app.buttons["more.update"].exists, "超管应当能看到更新 App")
        XCTAssertTrue(app.buttons["more.logout"].exists, "有会话的身份能退出登录")
        let footer = app.descendants(matching: .any)["more.footer"]
        XCTAssertTrue(footer.exists, "页脚在")
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'App '")).firstMatch.exists, "页脚写着 App 的版本")
        assertBarsGeometry(app)
        attachScreenshot("shell-more-light-standard")
    }

    @MainActor
    func testOpeningAToolFromMorePushesItWithABackButton() {
        let app = launchShell(.light, .standard)
        tapWhenSettled(tab("更多", in: app))
        tapWhenSettled(app.buttons["more.tool.files"])

        XCTAssertTrue(app.descendants(matching: .any)["tool.files.root"].waitForExistence(timeout: 10), "点文件管理就推入它")
        XCTAssertTrue(app.navigationBars["文件管理"].exists, "标题是应用名")
        XCTAssertTrue(app.navigationBars["文件管理"].buttons["更多"].exists, "返回键写着「更多」")
        XCTAssertTrue(tab("更多", in: app).isSelected, "仍在「更多」标签里")
        attachScreenshot("shell-more-pushed")

        app.navigationBars["文件管理"].buttons["更多"].tap()
        XCTAssertTrue(app.buttons["more.tool.files"].waitForExistence(timeout: 5), "返回后回到应用列表")
    }

    @MainActor
    func testMoreDark() {
        let app = launchShell(.dark, .standard)
        tapWhenSettled(tab("更多", in: app))
        XCTAssertTrue(app.buttons["more.logout"].waitForExistence(timeout: 5))
        attachScreenshot("shell-more-dark-standard")
    }

    @MainActor
    func testMoreLargestTextScrollsToTheLogoutButton() {
        let app = launchShell(.light, .xl)
        tapWhenSettled(tab("更多", in: app))
        let logout = app.buttons["more.logout"]
        XCTAssertTrue(logout.waitForExistence(timeout: 5))
        attachScreenshot("shell-more-light-xl")
        for _ in 0..<6 where !logout.isHittable { dragPage(in: app, up: true, x: 0.5) }
        XCTAssertTrue(logout.isHittable, "最大字号下翻一翻，退出登录应当点得到，不被标签栏盖住")
        attachScreenshot("shell-more-light-xl-scrolled")
    }

    // MARK: 离开确认、二级页面与提示（探针应用）

    @MainActor
    func testLeaveGuardAsksBeforeLeavingAToolInMore() {
        let app = launchShell(.light, .standard, openTool: "__probe")
        XCTAssertTrue(app.staticTexts["第 1 行"].waitForExistence(timeout: 10), "探针应用应当打开，它在「更多」里")
        XCTAssertTrue(tab("更多", in: app).isSelected)
        app.buttons["probe.dirty"].tap()

        let back = app.buttons["more.back"]
        XCTAssertTrue(back.waitForExistence(timeout: 5), "有没做完的内容时，返回键换成自绘的")
        back.tap()
        XCTAssertTrue(app.buttons["继续编辑"].waitForExistence(timeout: 5), "离开前应当先问")
        XCTAssertTrue(app.buttons["离开"].exists)
        attachScreenshot("shell-leave-dialog")

        app.buttons["继续编辑"].tap()
        XCTAssertTrue(app.staticTexts["第 1 行"].waitForExistence(timeout: 5), "选继续编辑就应当还在探针里")

        app.buttons["more.back"].tap()
        XCTAssertTrue(app.buttons["离开"].waitForExistence(timeout: 5), "改动还在，应当再问一次")
        app.buttons["离开"].tap()
        XCTAssertTrue(app.buttons["more.tool.files"].waitForExistence(timeout: 5), "选离开就回到应用列表")
    }

    @MainActor
    func testEdgeSwipeDoesNotPopAToolWithUnsavedChanges() {
        let app = launchShell(.light, .standard, openTool: "__probe")
        XCTAssertTrue(app.buttons["probe.dirty"].waitForExistence(timeout: 10))
        app.buttons["probe.dirty"].tap()
        XCTAssertTrue(app.buttons["more.back"].waitForExistence(timeout: 5))

        // 有未完成内容时系统返回键被隐藏，边缘右滑返回跟着失效：滑了也不弹窗、也不离开。
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
        edge.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)))
        XCTAssertTrue(app.buttons["probe.dirty"].waitForExistence(timeout: 5), "边缘右滑不应把有未完成内容的应用弹掉")
        XCTAssertFalse(app.buttons["继续编辑"].exists, "手势被关掉，不会走到确认")
    }

    @MainActor
    func testWithoutUnsavedChangesTheSystemBackButtonLeavesAtOnce() {
        let app = launchShell(.light, .standard, openTool: "__probe")
        XCTAssertTrue(app.staticTexts["第 1 行"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["more.back"].exists, "没有未完成的内容时用系统的返回键")
        app.navigationBars.buttons["更多"].tap()
        XCTAssertTrue(app.buttons["more.tool.files"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["继续编辑"].exists, "没有未完成的内容就不问")
    }

    @MainActor
    func testEdgeSwipeLeavesAToolWithoutUnsavedChanges() {
        let app = launchShell(.light, .standard, openTool: "__probe")
        XCTAssertTrue(app.staticTexts["第 1 行"].waitForExistence(timeout: 10))

        // 与上一条「有未完成内容」的对照：同样的手势在没有未完成内容时能返回，说明那一条不是手势没滑到。
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
        edge.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)))
        XCTAssertTrue(app.buttons["more.tool.files"].waitForExistence(timeout: 5), "边缘右滑回到「更多」的列表")
    }

    @MainActor
    func testSecondaryPageHasABackButtonAndTheTabBarStays() {
        let app = launchShell(.light, .standard, openTool: "__probe")
        XCTAssertTrue(app.buttons["probe.detail"].waitForExistence(timeout: 10))
        app.buttons["probe.detail"].tap()
        XCTAssertTrue(app.staticTexts["probe.detail.root"].waitForExistence(timeout: 5))
        XCTAssertTrue(tab("币安", in: app).isHittable, "二级页里标签栏仍在")
        attachScreenshot("shell-secondary-page")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["probe.detail"].waitForExistence(timeout: 5), "返回后回到应用的根页")
    }

    @MainActor
    func testToastFloatsAboveTheTabBar() {
        let app = launchShell(.light, .standard, openTool: "__probe")
        XCTAssertTrue(app.buttons["probe.toast"].waitForExistence(timeout: 10))
        app.buttons["probe.toast"].tap()
        let toast = app.descendants(matching: .any)["toast.success"]
        XCTAssertTrue(toast.waitForExistence(timeout: 5), "点按钮应当弹出提示")
        XCTAssertLessThanOrEqual(
            toast.frame.maxY, app.tabBars.firstMatch.frame.minY + 1, "提示浮在标签栏之上，不盖住它")
        attachScreenshot("shell-toast-above-tabs")
    }

    @MainActor
    func testScrollingContentGoesUnderTheBars() {
        let app = launchShell(.light, .standard, openTool: "__probe")
        XCTAssertTrue(app.staticTexts["第 1 行"].waitForExistence(timeout: 10))
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.5)
        attachScreenshot("shell-scroll-light")
    }

    // MARK: 辅助

    @MainActor
    private func launchShell(
        _ appearance: Appearance, _ size: TextSize, scenario: String? = nil, openTool: String? = nil
    ) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += [
            "-OneBoxFixtureMode", "YES", "-OneBoxSignedIn", "YES", "-OneBoxColorScheme", appearance.rawValue,
        ]
        if let category = size.category { app.launchArguments += ["-UIPreferredContentSizeCategoryName", category] }
        if let scenario { app.launchArguments += ["-OneBoxFixtureScenario", scenario] }
        if let openTool { app.launchArguments += ["-OneBoxOpenTool", openTool] }
        app.launch()
        return app
    }

    /// tab 是标签栏里名叫 `title` 的那一项。
    @MainActor
    private func tab(_ title: String, in app: XCUIApplication) -> XCUIElement {
        app.tabBars.firstMatch.buttons[title]
    }

    /// assertBarsGeometry 守几何：标签栏整个在屏幕里，四项依次从左到右、间距够点，每一项的热区够高。
    @MainActor
    private func assertBarsGeometry(_ app: XCUIApplication) {
        let bar = app.tabBars.firstMatch.frame
        XCTAssertGreaterThanOrEqual(bar.minX, app.frame.minX, "标签栏不能超出屏幕左边")
        XCTAssertLessThanOrEqual(bar.maxX, app.frame.maxX, "标签栏不能超出屏幕右边")
        XCTAssertLessThanOrEqual(bar.maxY, app.frame.maxY, "标签栏不能超出屏幕底边")
        let items = app.tabBars.firstMatch.buttons.allElementsBoundByIndex.map(\.frame)
        // iOS 26 的浮动标签栏里，每一项的外框比它占的间距略宽（给选中的胶囊留边），所以比的是中心点而不是边。
        for (left, right) in zip(items, items.dropFirst()) {
            XCTAssertGreaterThanOrEqual(right.midX - left.midX, 44, "标签栏的相邻两项中心至少隔 44 pt：\(items)")
        }
        for item in items {
            XCTAssertGreaterThanOrEqual(item.height, 44, "每一项的热区不小于 44 pt 高")
        }
    }
}
