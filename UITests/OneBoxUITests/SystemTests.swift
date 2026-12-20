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
        XCTAssertTrue(item("system.row.agent", in: app).waitForExistence(timeout: 12))
        XCTAssertTrue(item("system.row.agent", in: app).label.contains("Agent"))
        XCTAssertTrue(item("system.row.backup", in: app).label.contains("异地备份"))
        XCTAssertTrue(item("system.row.bark", in: app).exists)
        XCTAssertFalse(item("system.row.deepseek", in: app).exists)
        XCTAssertFalse(item("system.row.openrouter", in: app).exists)
        attachScreenshot("system-groups-light-standard")
        app.swipeUp()
        XCTAssertTrue(item("system.row.meter", in: app).exists, "每组都要排得出来")
        attachScreenshot("system-groups-light-scrolled")
    }

    @MainActor
    func testGroupListDark() {
        let app = launch(.dark, .standard)
        XCTAssertTrue(item("system.row.agent", in: app).waitForExistence(timeout: 12))
        attachScreenshot("system-groups-dark-standard")
    }

    @MainActor
    func testGroupListAccessibilityXL() {
        let app = launch(.light, .xl)
        XCTAssertTrue(item("system.row.agent", in: app).waitForExistence(timeout: 12))
        attachScreenshot("system-groups-light-xl")
    }

    @MainActor
    func testLoadFailureOffersRetry() {
        let app = launch(.light, .standard, scenario: "error")
        XCTAssertTrue(app.staticTexts["无法加载设置"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts["服务器内部错误"].exists, "要写服务器的原话")
        XCTAssertTrue(app.buttons["重试"].exists)
        XCTAssertFalse(item("system.row.agent", in: app).exists)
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
        XCTAssertFalse(item("system.row.agent", in: app).exists)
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
        tapWhenSettled(item("system.row.agent", in: app))

        XCTAssertTrue(app.navigationBars["Agent"].waitForExistence(timeout: 5), "详情页以组名为标题")
        XCTAssertTrue(item("system.balance.agent.item.总余额", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(item("system.balance.agent.item.总余额", in: app).label.contains("¥12.34"))
        XCTAssertFalse(item("system.deepseek.pricing", in: app).exists, "计费单价已经删掉")
        XCTAssertFalse(item("system.field.agent.deepseek_api_key.status", in: app).exists, "不再显示更新人邮箱")

        let key = app.textFields["system.field.agent.deepseek_api_key"]
        XCTAssertTrue(key.exists)
        XCTAssertEqual(key.value as? String, "FixtureSecret_deepseek_api_key")
        XCTAssertEqual(app.secureTextFields.count, 0, "没有任何遮成圆点的输入框")
        XCTAssertEqual(app.textFields["system.field.agent.deepseek_model"].value as? String, "deepseek-chat")
        XCTAssertFalse(app.buttons["system.group.agent.save"].isEnabled, "没改过就不能保存")
        XCTAssertLessThanOrEqual(
            item("system.group.agent", in: app).frame.width, app.frame.width, "整张表单不能比屏幕宽：宽出去的内容两头都会被裁掉")

        XCTAssertLessThanOrEqual(key.frame.minX, 44, "密钥框的左缘离屏幕边只隔页面与卡片两层边距")
        XCTAssertGreaterThanOrEqual(key.frame.maxX, app.frame.width - 44, "密钥框占满卡片的宽")
        let modelLabel = app.staticTexts["DeepSeek 模型"]
        let modelField = app.textFields["system.field.agent.deepseek_model"]
        XCTAssertEqual(modelLabel.frame.midY, modelField.frame.midY, accuracy: 2, "「DeepSeek 模型」与它的框在同一行")
        XCTAssertLessThan(modelLabel.frame.maxX, modelField.frame.minX, "标签在框的左边")
        attachScreenshot("system-agent-light-standard")

        // 滑到底：恢复默认与保存按钮并排在右边，节假日地址等字段还在。
        app.swipeUp()
        let restore = app.buttons["system.group.agent.restore"]
        let save = app.buttons["system.group.agent.save"]
        XCTAssertTrue(save.isHittable)
        XCTAssertEqual(restore.frame.midY, save.frame.midY, accuracy: 1, "「恢复默认」与「保存」排在同一行")
        XCTAssertLessThan(restore.frame.maxX, save.frame.minX, "「恢复默认」在「保存」左边")
        XCTAssertTrue(app.textFields["system.field.agent.holiday_url"].exists)
        attachScreenshot("system-agent-light-scrolled")

        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(item("system.row.agent", in: app).waitForExistence(timeout: 5))
    }

    @MainActor
    func testGroupDark() {
        let app = launch(.dark, .standard)
        tapWhenSettled(item("system.row.agent", in: app))
        XCTAssertTrue(item("system.balance.agent.item.总余额", in: app).waitForExistence(timeout: 10))
        attachScreenshot("system-agent-dark-standard")
        app.swipeUp()
        attachScreenshot("system-agent-dark-scrolled")
    }

    @MainActor
    func testGroupAccessibilityXL() {
        let app = launch(.light, .xl)
        tapWhenSettled(item("system.row.agent", in: app))
        XCTAssertTrue(item("system.balance.agent.item.总余额", in: app).waitForExistence(timeout: 10))
        let modelLabel = app.staticTexts["DeepSeek 模型"]
        let modelField = app.textFields["system.field.agent.deepseek_model"]
        XCTAssertTrue(modelField.exists)
        XCTAssertLessThanOrEqual(modelLabel.frame.maxY, modelField.frame.minY + 1, "辅助功能字号下标签在框的上面")
        attachScreenshot("system-agent-light-xl")
        app.swipeUp()
        attachScreenshot("system-agent-light-xl-scrolled")
    }

    // MARK: 保存

    @MainActor
    func testSavingShowsAToast() {
        let app = launch(.light, .standard)
        tapWhenSettled(item("system.row.agent", in: app))
        let save = app.buttons["system.group.agent.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        XCTAssertFalse(save.isEnabled)

        let field = app.textFields["system.field.agent.deepseek_model"]
        replaceText(of: field, with: "deepseek-reasoner")
        XCTAssertTrue(save.isEnabled, "改了才能保存")
        tapWhenSettled(save)

        XCTAssertTrue(waitForToast("success", containing: "已保存", in: app))
        attachScreenshot("system-save-toast-light-standard")
    }

    @MainActor
    func testRefusedSaveShowsTheServersWordsUnderTheBox() {
        let app = launch(.light, .standard, scenario: "save-error")
        tapWhenSettled(item("system.row.agent", in: app))
        let field = app.textFields["system.field.agent.deepseek_api_key"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        replaceText(of: field, with: "sk bad value")
        tapWhenSettled(app.buttons["system.group.agent.save"])

        let error = item("system.field.agent.deepseek_api_key.error", in: app)
        XCTAssertTrue(error.waitForExistence(timeout: 10))
        XCTAssertEqual(error.label, "DeepSeek API Key 只能包含英文字母、数字和符号，不能有空格、换行或中文", "要写服务器的原话，写在输入框下面")
        XCTAssertEqual(field.value as? String, "sk bad value", "敲的字留着")
        XCTAssertFalse(item("toast.success", in: app).exists, "被拒绝了不能说成功")
        XCTAssertFalse(item("toast.error", in: app).exists, "失败写在输入框下面，不弹提示")
        app.swipeDown()
        attachScreenshot("system-save-refused-light-standard")
    }

    @MainActor
    func testRestoringTheDefaultShowsAToast() {
        let app = launch(.light, .standard)
        tapWhenSettled(item("system.row.backup", in: app))
        let restore = app.buttons["system.group.backup.restore"]
        let save = app.buttons["system.group.backup.save"]
        XCTAssertTrue(restore.waitForExistence(timeout: 10), "有默认值的组才显示「恢复默认」")
        XCTAssertEqual(app.textFields["system.field.backup.interval_hours"].value as? String, "6")

        let intervalLabel = app.staticTexts["备份间隔（小时）"]
        let interval = app.textFields["system.field.backup.interval_hours"]
        XCTAssertEqual(intervalLabel.frame.midY, interval.frame.midY, accuracy: 2, "标签与框在同一行")
        XCTAssertLessThan(intervalLabel.frame.maxX, interval.frame.minX, "标签在框的左边")
        XCTAssertLessThan(interval.frame.width, 120, "窄档的框只有一格数字那么宽")
        attachScreenshot("system-backup-light-standard")

        tapWhenSettled(restore)
        XCTAssertEqual(app.textFields["system.field.backup.interval_hours"].value as? String, "12")
        XCTAssertTrue(save.isEnabled)
        tapWhenSettled(save)

        XCTAssertTrue(waitForToast("success", containing: "已保存", in: app))
        XCTAssertFalse(restore.isEnabled, "草稿已是默认值时「恢复默认」停用")
    }

    // MARK: 余额

    @MainActor
    func testBalanceFailureShowsItsReason() {
        let app = launch(.light, .standard, scenario: "balance-failed")
        tapWhenSettled(item("system.row.agent", in: app))
        let message = item("system.balance.agent.message", in: app)
        XCTAssertTrue(message.waitForExistence(timeout: 10))
        XCTAssertEqual(message.label, "连不上 DeepSeek，请检查服务器的网络或代理")
        XCTAssertFalse(item("system.balance.agent.item.总余额", in: app).exists, "没查到就没有数字")
        XCTAssertTrue(app.textFields["system.field.agent.deepseek_api_key"].exists, "余额失败不影响下面的设置")
        attachScreenshot("system-balance-failed-light-standard")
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

    @MainActor
    private func replaceText(of field: XCUIElement, with text: String) {
        tapWhenSettled(field)
        for _ in 0..<3 {
            field.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
            let current = (field.value as? String) ?? ""
            if current.isEmpty || current == field.placeholderValue { break }
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count + 5))
        }
        field.typeText(text)
    }
}
