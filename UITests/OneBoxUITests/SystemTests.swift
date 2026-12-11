import XCTest

/// 系统管理界面测试：夹具回放，不连真实服务器。
/// 夹具是静态回放：保存之后重读到的还是夹具里那份「已保存」的状态，所以「保存完整份设置变成什么样」只在单元测试里验；
/// 这里验的是各种状态的样子、点了之后有没有提示与错误、一组的详情页推得进也退得回。
final class SystemTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    // MARK: 设置组列表

    @MainActor
    func testGroupListLight() {
        let app = launch(.light, .standard)
        XCTAssertTrue(item("system.row.deepseek", in: app).waitForExistence(timeout: 12))
        XCTAssertTrue(item("system.row.deepseek", in: app).label.contains("DeepSeek"))
        XCTAssertTrue(item("system.row.openrouter", in: app).exists)
        XCTAssertTrue(item("system.row.backup", in: app).label.contains("异地备份"))
        XCTAssertTrue(item("system.row.bark", in: app).exists)
        attachScreenshot("system-groups-light-standard")
        app.swipeUp()
        XCTAssertTrue(item("system.row.meter", in: app).exists, "十组都要排得出来")
        attachScreenshot("system-groups-light-scrolled")
    }

    @MainActor
    func testGroupListDark() {
        let app = launch(.dark, .standard)
        XCTAssertTrue(item("system.row.deepseek", in: app).waitForExistence(timeout: 12))
        attachScreenshot("system-groups-dark-standard")
    }

    @MainActor
    func testGroupListAccessibilityXL() {
        let app = launch(.light, .xl)
        XCTAssertTrue(item("system.row.deepseek", in: app).waitForExistence(timeout: 12))
        attachScreenshot("system-groups-light-xl")
    }

    @MainActor
    func testLoadFailureOffersRetry() {
        let app = launch(.light, .standard, scenario: "error")
        XCTAssertTrue(app.staticTexts["无法加载设置"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts["服务器内部错误"].exists, "要写服务器的原话")
        XCTAssertTrue(app.buttons["重试"].exists)
        XCTAssertFalse(item("system.row.deepseek", in: app).exists)
        attachScreenshot("system-error-light-standard")
        app.buttons["重试"].tap()
        XCTAssertTrue(app.staticTexts["无法加载设置"].waitForExistence(timeout: 10), "夹具里仍然失败，应当还是失败态")
    }

    @MainActor
    func testLoadingShowsSkeletonsAndKeepsTheMembersRow() {
        let app = launch(.light, .standard, scenario: "loading")
        let loading = item("loadState.loading", in: app)
        XCTAssertTrue(loading.waitForExistence(timeout: 12))
        XCTAssertGreaterThan(loading.frame.height, 60, "加载中是几行骨架，不是一行字")
        XCTAssertTrue(item("system.row.members", in: app).exists, "成员的入口不依赖设置读到没有")
        XCTAssertFalse(item("system.row.deepseek", in: app).exists)
        attachScreenshot("system-loading-light-standard")
    }

    @MainActor
    func testLoadingDark() {
        let app = launch(.dark, .standard, scenario: "loading")
        XCTAssertTrue(item("loadState.loading", in: app).waitForExistence(timeout: 12))
        attachScreenshot("system-loading-dark-standard")
    }

    // MARK: 一组的详情页

    @MainActor
    func testOpeningAGroupShowsBalanceAndSettings() {
        let app = launch(.light, .standard)
        tapWhenSettled(item("system.row.deepseek", in: app))

        XCTAssertTrue(app.navigationBars["DeepSeek"].waitForExistence(timeout: 5), "详情页以组名为标题")
        XCTAssertTrue(item("system.balance.deepseek.item.总余额", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(item("system.balance.deepseek.item.总余额", in: app).label.contains("¥12.34"))
        XCTAssertTrue(item("system.balance.deepseek.time", in: app).label.hasPrefix("查询于 "))

        // 密钥与别的设置一样直接显示（红线 13）。
        let key = app.textFields["system.field.deepseek.api_key"]
        XCTAssertTrue(key.exists)
        XCTAssertEqual(key.value as? String, "FixtureSecret_deepseek_api_key")
        XCTAssertEqual(app.secureTextFields.count, 0, "没有任何遮成圆点的输入框")
        XCTAssertEqual(app.textFields["system.field.deepseek.model"].value as? String, "deepseek-chat")
        XCTAssertTrue(
            item("system.field.deepseek.api_key.status", in: app).label.hasPrefix("me@example.test 更新于 "),
            "保存过的项写谁什么时候保存的")
        XCTAssertFalse(item("system.field.deepseek.model.status", in: app).exists, "没保存过的项没有这一行")
        XCTAssertFalse(app.buttons["system.field.deepseek.api_key.save"].isEnabled, "没改过就没有可保存的")
        attachScreenshot("system-deepseek-light-standard")

        // 退回根页面，各组都还在。
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(item("system.row.deepseek", in: app).waitForExistence(timeout: 5))
    }

    @MainActor
    func testGroupDark() {
        let app = launch(.dark, .standard)
        tapWhenSettled(item("system.row.deepseek", in: app))
        XCTAssertTrue(item("system.balance.deepseek.item.总余额", in: app).waitForExistence(timeout: 10))
        attachScreenshot("system-deepseek-dark-standard")
        app.swipeUp()
        attachScreenshot("system-deepseek-dark-scrolled")
    }

    @MainActor
    func testGroupAccessibilityXL() {
        let app = launch(.light, .xl)
        tapWhenSettled(item("system.row.deepseek", in: app))
        XCTAssertTrue(item("system.balance.deepseek.item.总余额", in: app).waitForExistence(timeout: 10))
        attachScreenshot("system-deepseek-light-xl")
        app.swipeUp()
        attachScreenshot("system-deepseek-light-xl-scrolled")
    }

    // MARK: 保存

    @MainActor
    func testSavingShowsAToast() {
        let app = launch(.light, .standard)
        tapWhenSettled(item("system.row.deepseek", in: app))
        let save = app.buttons["system.field.deepseek.model.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        XCTAssertFalse(save.isEnabled)

        let field = app.textFields["system.field.deepseek.model"]
        replaceText(of: field, with: "deepseek-reasoner")
        XCTAssertTrue(save.isEnabled, "改了才能保存")
        tapWhenSettled(save)

        XCTAssertTrue(waitForToast("success", containing: "已保存", in: app))
        attachScreenshot("system-save-toast-light-standard")
    }

    @MainActor
    func testRefusedSaveShowsTheServersWordsUnderTheBox() {
        let app = launch(.light, .standard, scenario: "save-error")
        tapWhenSettled(item("system.row.deepseek", in: app))
        let field = app.textFields["system.field.deepseek.api_key"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        replaceText(of: field, with: "sk bad value")
        tapWhenSettled(app.buttons["system.field.deepseek.api_key.save"])

        let error = item("system.field.deepseek.api_key.error", in: app)
        XCTAssertTrue(error.waitForExistence(timeout: 10))
        XCTAssertEqual(error.label, "API Key 只能包含英文字母、数字和符号，不能有空格、换行或中文", "要写服务器的原话，写在输入框下面")
        XCTAssertEqual(field.value as? String, "sk bad value", "敲的字留着")
        XCTAssertFalse(item("toast.success", in: app).exists, "被拒绝了不能说成功")
        XCTAssertFalse(item("toast.error", in: app).exists, "失败写在输入框下面，不弹提示")
        attachScreenshot("system-save-refused-light-standard")
    }

    @MainActor
    func testRestoringTheDefaultShowsAToast() {
        let app = launch(.light, .standard)
        tapWhenSettled(item("system.row.backup", in: app))
        let restore = app.buttons["system.field.backup.interval_hours.restore"]
        XCTAssertTrue(restore.waitForExistence(timeout: 10), "保存过、又有默认值的项才有「恢复默认」")
        XCTAssertFalse(app.buttons["system.field.backup.passphrase.restore"].exists, "没有默认值的项没有它")
        XCTAssertFalse(app.buttons["system.field.backup.google_client_id.restore"].exists)
        XCTAssertEqual(app.textFields["system.field.backup.interval_hours"].value as? String, "6")
        attachScreenshot("system-backup-light-standard")

        tapWhenSettled(restore)

        XCTAssertTrue(waitForToast("success", containing: "已恢复默认", in: app))
        XCTAssertTrue(waitForDisappearance(of: restore), "回到默认之后就没有可恢复的了")
        XCTAssertEqual(app.textFields["system.field.backup.interval_hours"].value as? String, "12")
    }

    // MARK: 余额

    @MainActor
    func testBalanceFailureShowsItsReason() {
        let app = launch(.light, .standard, scenario: "balance-failed")
        tapWhenSettled(item("system.row.deepseek", in: app))
        let message = item("system.balance.deepseek.message", in: app)
        XCTAssertTrue(message.waitForExistence(timeout: 10))
        XCTAssertEqual(message.label, "连不上 DeepSeek，请检查服务器的网络或代理")
        XCTAssertFalse(item("system.balance.deepseek.item.总余额", in: app).exists, "没查到就没有数字")
        XCTAssertTrue(app.textFields["system.field.deepseek.api_key"].exists, "余额失败不影响下面的设置")
        attachScreenshot("system-balance-failed-light-standard")
    }

    @MainActor
    func testBalanceWithoutAKeyTellsWhatToDoNext() {
        let app = launch(.light, .standard)
        tapWhenSettled(item("system.row.openrouter", in: app))
        let message = item("system.balance.openrouter.message", in: app)
        XCTAssertTrue(message.waitForExistence(timeout: 10))
        XCTAssertEqual(message.label, "「系统管理」里还没有设置 OpenRouter 的 API Key")
        XCTAssertTrue(app.buttons["system.balance.openrouter.refresh"].exists)
    }

    // MARK: 候选项

    @MainActor
    func testPickingFromTheChoicesOnlyFillsTheBox() {
        let app = launch(.light, .standard)
        tapWhenSettled(item("system.row.openrouter", in: app))
        let field = app.textFields["system.field.openrouter.model"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        let status = item("system.field.openrouter.model.choices", in: app)
        waitUntil(status, "label CONTAINS '共 5 项'", "候选项取到后状态行写项数")
        XCTAssertTrue(status.label.contains("已只按性能指数排序"), "服务器的降级说明要带出来")
        attachScreenshot("system-openrouter-light-standard")

        tapWhenSettled(app.buttons["system.field.openrouter.model.menu"])
        let option = app.buttons["Nova: Charlie (free)"]
        XCTAssertTrue(option.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["（未设置）"].exists, "菜单第一项是「（未设置）」")
        attachScreenshot("system-openrouter-menu-light-standard")
        option.tap()

        waitUntil(field, "value == 'nova/charlie:free'", "选中只是把值填进输入框")
        XCTAssertTrue(app.buttons["system.field.openrouter.model.save"].isEnabled, "填了就有可保存的")
        XCTAssertFalse(item("toast.success", in: app).exists, "选一项不等于保存")
    }

    // MARK: 发送测试

    @MainActor
    func testSendingATestShowsItsResult() {
        let app = launch(.light, .standard)
        tapWhenSettled(item("system.row.bark", in: app))
        let send = app.buttons["system.test.bark.send"]
        for _ in 0..<4 where !send.isHittable { app.swipeUp() }
        tapWhenSettled(send)

        let message = item("system.test.bark.message", in: app)
        XCTAssertTrue(message.waitForExistence(timeout: 10))
        XCTAssertEqual(message.label, "已发送，请看看手机上收到了没有。")
        XCTAssertTrue(item("system.test.bark.time", in: app).label.hasPrefix("测试于 "))
        attachScreenshot("system-test-light-standard")
    }

    // MARK: 辅助

    @MainActor
    private func launch(
        _ appearance: FixtureAppearance, _ size: FixtureTextSize, scenario: String? = nil
    ) -> XCUIApplication {
        launchTool("system", appearance, size, scenario: scenario)
    }

    @MainActor
    private func item(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
    }

    /// replaceText 点进输入框，删光原来的字，再敲新的。
    /// 第一下点在哪光标就落在哪（点在文字中间，删除键只删得掉光标前面的），所以聚焦后再点一次输入框的最右边，把光标送到文字末尾。
    @MainActor
    private func replaceText(of field: XCUIElement, with text: String) {
        tapWhenSettled(field)
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        let current = (field.value as? String) ?? ""
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count + 5))
        field.typeText(text)
    }
}
