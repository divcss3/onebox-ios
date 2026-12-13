import XCTest

/// 违章举报「举报记录」的界面测试：夹具回放，不连真实的上游。
/// 受理中的第一页是 10 条（比一屏高）、第二页 3 条；审核通过与审核未通过各两条。
final class WeizhangRecordsTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    // MARK: 三个标签的样子

    @MainActor
    func testPendingLight() {
        let app = launch(.light, .standard)
        XCTAssertTrue(item("weizhang.tabs", in: app).waitForExistence(timeout: 12))
        // 页面一打开就问了一次计数：不必先点进标签。
        XCTAssertTrue(waitForLabel(weizhangTab("0", in: app), "受理中 13"))
        XCTAssertEqual(weizhangTab("3", in: app).label, "通过 2", "标签写短了，数量才不会被挤成省略号")
        XCTAssertEqual(weizhangTab("4", in: app).label, "未通过 2")

        tapWhenSettled(weizhangTab("0", in: app))
        XCTAssertTrue(item("weizhang.records.list", in: app).waitForExistence(timeout: 10))
        XCTAssertEqual(item("weizhang.records.total", in: app).label, "共 13 条")
        XCTAssertEqual(
            item("weizhang.record.20261200001.where", in: app).label, "2026-12-06 08:11:30 · 示例大道 1 号")
        XCTAssertEqual(
            item("weizhang.record.20261200001.reported", in: app).label, "举报时间 2026-12-06 09:11:12")
        XCTAssertEqual(
            item("weizhang.record.20261200001.numbers", in: app).label, "举报编号 FX20261200001 · 查询码 Q000001")
        XCTAssertFalse(item("weizhang.record.20261200001.reason", in: app).exists, "受理中的没有未通过原因")
        attachScreenshot("weizhang-records-pending-light-standard")
        app.swipeUp()
        attachScreenshot("weizhang-records-pending-light-scrolled")
    }

    @MainActor
    func testPendingDark() {
        let app = launch(.dark, .standard)
        tapWhenSettled(weizhangTab("0", in: app))
        XCTAssertTrue(item("weizhang.records.list", in: app).waitForExistence(timeout: 12))
        attachScreenshot("weizhang-records-pending-dark-standard")
    }

    @MainActor
    func testPendingAccessibilityXL() {
        let app = launch(.light, .xl)
        // 字放得很大时标签变成菜单：先点开，再选「受理中」。
        let menu = item("weizhang.tabs.menu", in: app)
        XCTAssertTrue(menu.waitForExistence(timeout: 12))
        tapWhenSettled(menu)
        let pending = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "受理中")).firstMatch
        XCTAssertTrue(pending.waitForExistence(timeout: 5))
        tapWhenSettled(pending)
        XCTAssertTrue(item("weizhang.records.list", in: app).waitForExistence(timeout: 12))
        attachScreenshot("weizhang-records-pending-light-xl")
        // 大字下卡片头部（车牌、类型、状态）要折行而不是挤在一起：滚到第一张卡片再看一眼。
        XCTAssertTrue(scroll(to: item("weizhang.record.20261200001.plate", in: app), in: app))
        // 车牌刚露头就算「在视野里」，再滑一下才能看全整张卡片。
        app.swipeUp()
        attachScreenshot("weizhang-records-pending-light-xl-cards")
    }

    @MainActor
    func testScrollingLoadsTheNextPage() {
        let app = launch(.light, .standard)
        tapWhenSettled(weizhangTab("0", in: app))
        XCTAssertTrue(item("weizhang.records.list", in: app).waitForExistence(timeout: 12))
        XCTAssertFalse(item("weizhang.record.20261200011", in: app).exists, "第二页要滚到底才会取")

        // 第一页 10 张卡片比一屏高，滚到末尾才触发下一页；最多滚 12 次。
        var tries = 0
        while !item("weizhang.records.noMore", in: app).exists, tries < 12 {
            app.swipeUp()
            tries += 1
        }
        XCTAssertTrue(item("weizhang.records.noMore", in: app).waitForExistence(timeout: 5), "两页取完，写「没有更多了」")
        XCTAssertTrue(item("weizhang.record.20261200013", in: app).exists, "第二页的最后一条也在")
        XCTAssertTrue(scroll(to: item("weizhang.records.noMore", in: app), in: app), "末尾的提示要滚进视野")
        attachScreenshot("weizhang-records-pending-light-end")
    }

    @MainActor
    func testApprovedTab() {
        let app = launch(.light, .standard)
        tapWhenSettled(weizhangTab("3", in: app))
        XCTAssertTrue(item("weizhang.records.list", in: app).waitForExistence(timeout: 12))
        XCTAssertEqual(item("weizhang.records.total", in: app).label, "共 2 条")
        XCTAssertTrue(item("weizhang.record.20261200021", in: app).exists)
        XCTAssertTrue(item("weizhang.record.20261200022", in: app).exists)
        XCTAssertTrue(item("weizhang.records.noMore", in: app).exists, "只有一页，直接写没有更多")
        attachScreenshot("weizhang-records-approved-light-standard")
    }

    @MainActor
    func testRejectedTabShowsTheReasons() {
        let app = launch(.light, .standard)
        tapWhenSettled(weizhangTab("4", in: app))
        let reason = item("weizhang.record.20261200031.reason", in: app)
        XCTAssertTrue(reason.waitForExistence(timeout: 12))
        XCTAssertEqual(reason.label, "未通过原因：示例原因：证据不足，无法认定违法事实")
        XCTAssertEqual(
            item("weizhang.record.20261200032.reason", in: app).label, "未通过原因：示例原因：车牌号码与视频不符")
        attachScreenshot("weizhang-records-rejected-light-standard")
    }

    @MainActor
    func testRejectedDark() {
        let app = launch(.dark, .standard)
        tapWhenSettled(weizhangTab("4", in: app))
        XCTAssertTrue(item("weizhang.record.20261200031.reason", in: app).waitForExistence(timeout: 12))
        attachScreenshot("weizhang-records-rejected-dark-standard")
    }

    // MARK: 空、失败、没资格

    @MainActor
    func testEmptyRecords() {
        let app = launch(.light, .standard, scenario: "records-empty")
        tapWhenSettled(weizhangTab("0", in: app))
        let empty = item("weizhang.records.empty", in: app)
        XCTAssertTrue(empty.waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts["没有受理中的举报。"].exists, "空状态是一句话加图标")
        XCTAssertEqual(item("weizhang.records.total", in: app).label, "共 0 条")
        tapWhenSettled(weizhangTab("3", in: app))
        XCTAssertTrue(app.staticTexts["没有审核通过的举报。"].waitForExistence(timeout: 10))
        tapWhenSettled(weizhangTab("4", in: app))
        XCTAssertTrue(app.staticTexts["没有审核未通过的举报。"].waitForExistence(timeout: 10))
        attachScreenshot("weizhang-records-empty-light-standard")
    }

    @MainActor
    func testRecordsShowASkeletonWhileTheyLoad() {
        let app = launch(.light, .standard, scenario: "records-loading")
        XCTAssertTrue(app.segmentedControls["weizhang.tabs"].waitForExistence(timeout: 12))
        tapWhenSettled(weizhangTab("0", in: app))
        XCTAssertTrue(item("weizhang.records.loading", in: app).waitForExistence(timeout: 10), "第一页读到之前是骨架")
        XCTAssertTrue(item("loadState.loading", in: app).exists)
        XCTAssertFalse(item("weizhang.records.list", in: app).exists)
        attachScreenshot("weizhang-records-loading-light-standard")
    }

    @MainActor
    func testFirstPageFailureOffersRetry() {
        let app = launch(.light, .standard, scenario: "records-failed")
        tapWhenSettled(weizhangTab("0", in: app))
        XCTAssertTrue(app.staticTexts["无法加载举报记录"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts["上游暂时连不上，请稍后重试"].exists, "原因写在列表里，不弹提示")
        XCTAssertTrue(app.buttons["重试"].exists)
        XCTAssertFalse(item("weizhang.records.list", in: app).exists)
        attachScreenshot("weizhang-records-failed-light-standard")
    }

    @MainActor
    func testNextPageFailureOffersRetry() {
        let app = launch(.light, .standard, scenario: "records-more-failed")
        tapWhenSettled(weizhangTab("0", in: app))
        XCTAssertTrue(item("weizhang.records.list", in: app).waitForExistence(timeout: 12))
        var tries = 0
        while !item("weizhang.records.moreFailed", in: app).exists, tries < 12 {
            app.swipeUp()
            tries += 1
        }
        XCTAssertTrue(item("weizhang.records.moreFailed", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["加载更多失败：上游暂时连不上，请稍后重试"].exists)
        XCTAssertTrue(app.buttons["weizhang.records.moreRetry"].exists)
        XCTAssertTrue(item("weizhang.record.20261200010", in: app).exists, "已经取到的卡片还在")
        XCTAssertTrue(scroll(to: app.buttons["weizhang.records.moreRetry"], in: app), "「重试」要滚进视野")
        attachScreenshot("weizhang-records-more-failed-light-standard")
    }

    @MainActor
    func testRecordsNeedTheProfile() {
        let app = launch(.light, .standard, scenario: "profile-missing")
        XCTAssertTrue(item("weizhang.tabs", in: app).waitForExistence(timeout: 12))
        XCTAssertFalse(weizhangTab("0", in: app).label.contains("受理中 "), "查不了就没有数量")
        tapWhenSettled(weizhangTab("0", in: app))
        let unready = item("weizhang.records.unready", in: app)
        XCTAssertTrue(unready.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["还不能查看举报记录"].exists)
        XCTAssertTrue(app.staticTexts["要在「举报人资料」里填上 token、id_card_eq 和 queryToken。"].exists)
        attachScreenshot("weizhang-records-unready-light-standard")

        tapWhenSettled(app.buttons["weizhang.records.fill"])
        XCTAssertTrue(item("weizhang.profile", in: app).waitForExistence(timeout: 10), "「去填写」打开举报人资料")
    }

    // MARK: 辅助

    @MainActor
    private func launch(
        _ appearance: FixtureAppearance, _ size: FixtureTextSize, scenario: String? = nil
    ) -> XCUIApplication {
        launchTool("weizhang", appearance, size, scenario: scenario)
    }

    @MainActor
    private func item(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
    }

    /// scroll 往上滑到元素进入视野（最多 12 次）：惰性栈里没滚到的元素可能还没造出来，所以先要求它存在。
    @MainActor
    private func scroll(to element: XCUIElement, in app: XCUIApplication) -> Bool {
        var tries = 0
        while !(element.exists && element.isHittable), tries < 12 {
            app.swipeUp()
            tries += 1
        }
        return element.exists && element.isHittable
    }

    /// waitForLabel 等一个元素的读法变成想要的样子：计数是页面打开后才来的，不是一出现就有。
    @MainActor
    private func waitForLabel(_ element: XCUIElement, _ label: String, timeout: TimeInterval = 10) -> Bool {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label == %@", label), object: element)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }
}
