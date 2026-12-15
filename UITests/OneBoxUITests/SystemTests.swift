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
        XCTAssertTrue(item("system.deepseek.pricing", in: app).exists)
        XCTAssertFalse(item("system.field.deepseek.api_key.status", in: app).exists, "不再显示更新人邮箱")

        let key = app.textFields["system.field.deepseek.api_key"]
        XCTAssertTrue(key.exists)
        XCTAssertEqual(key.value as? String, "FixtureSecret_deepseek_api_key")
        XCTAssertEqual(app.secureTextFields.count, 0, "没有任何遮成圆点的输入框")
        XCTAssertEqual(app.textFields["system.field.deepseek.model"].value as? String, "deepseek-chat")
        XCTAssertFalse(app.buttons["system.group.deepseek.save"].isEnabled, "没改过就不能保存")
        XCTAssertLessThanOrEqual(
            item("system.group.deepseek", in: app).frame.width, app.frame.width, "整张表单不能比屏幕宽：宽出去的内容两头都会被裁掉")

        // 排版：只有页面（16）与卡片（12）两层边距，输入框没有被套进第三层底里；模型名短，标签在左、框在右同一行。
        // 无障碍元素是框里的文字区，比框再缩进一个框内边距（12），所以边界取 16 + 12 + 12 并留 4 的余量。
        XCTAssertLessThanOrEqual(key.frame.minX, 44, "密钥框的左缘离屏幕边只隔页面与卡片两层边距")
        XCTAssertGreaterThanOrEqual(key.frame.maxX, app.frame.width - 44, "密钥框占满卡片的宽")
        let modelLabel = app.staticTexts["模型"]
        let modelField = app.textFields["system.field.deepseek.model"]
        XCTAssertEqual(modelLabel.frame.midY, modelField.frame.midY, accuracy: 2, "「模型」与它的框在同一行")
        XCTAssertLessThan(modelLabel.frame.maxX, modelField.frame.minX, "标签在框的左边")
        attachScreenshot("system-deepseek-light-standard")

        // 价格表：三行、两列，列标题就是「空闲价」「高峰价」，每个格子里不再重复写一遍。
        let lastPrice = app.textFields["system.field.deepseek.price_out_peak"]
        XCTAssertTrue(lastPrice.waitForExistence(timeout: 5))
        XCTAssertEqual(lastPrice.value as? String, "8.00")
        XCTAssertEqual(app.textFields["system.field.deepseek.price_hit_idle"].value as? String, "0.02")
        XCTAssertEqual(app.staticTexts.matching(identifier: "空闲价").count, 1, "只有表头写着「空闲价」")
        XCTAssertEqual(app.staticTexts.matching(identifier: "高峰价").count, 1, "只有表头写着「高峰价」")

        // 滑到底：高峰日七个按钮等分一行、一个也不能被挤出屏幕，底部的两个按钮并排在右边。
        // 不用「可点」当判据滑到哪停：浮动的标签栏盖在内容上，被盖住一半的按钮中心点仍算可点，页面就不会动。
        app.swipeUp()
        let monday = app.buttons["system.deepseek.peakDay.1"]
        let sunday = app.buttons["system.deepseek.peakDay.7"]
        XCTAssertTrue(sunday.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(monday.frame.minX, 0, "周一不能被挤出屏幕左边")
        XCTAssertLessThanOrEqual(sunday.frame.maxX, app.frame.width, "周日不能被挤出屏幕右边")
        XCTAssertEqual(monday.frame.midY, sunday.frame.midY, accuracy: 1, "七个高峰日排在同一行")
        XCTAssertTrue(monday.isSelected, "夹具里的高峰日是周一到周五")
        XCTAssertFalse(sunday.isSelected)
        let restore = app.buttons["system.group.deepseek.restore"]
        let save = app.buttons["system.group.deepseek.save"]
        XCTAssertTrue(save.isHittable)
        XCTAssertEqual(restore.frame.midY, save.frame.midY, accuracy: 1, "「恢复默认」与「保存」排在同一行")
        XCTAssertLessThan(restore.frame.maxX, save.frame.minX, "「恢复默认」在「保存」左边")
        attachScreenshot("system-deepseek-light-scrolled")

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
        // 字号放大后「模型」与它的框并排放不下，改成标签在上、框在下，不把标签挤成几行。
        let modelLabel = app.staticTexts["模型"]
        let modelField = app.textFields["system.field.deepseek.model"]
        XCTAssertTrue(modelField.exists)
        XCTAssertLessThanOrEqual(modelLabel.frame.maxY, modelField.frame.minY + 1, "辅助功能字号下标签在框的上面")
        attachScreenshot("system-deepseek-light-xl")
        app.swipeUp()
        attachScreenshot("system-deepseek-light-xl-scrolled")
    }

    // MARK: 保存

    @MainActor
    func testSavingShowsAToast() {
        let app = launch(.light, .standard)
        tapWhenSettled(item("system.row.deepseek", in: app))
        let save = app.buttons["system.group.deepseek.save"]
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
        tapWhenSettled(app.buttons["system.group.deepseek.save"])

        let error = item("system.field.deepseek.api_key.error", in: app)
        XCTAssertTrue(error.waitForExistence(timeout: 10))
        XCTAssertEqual(error.label, "API Key 只能包含英文字母、数字和符号，不能有空格、换行或中文", "要写服务器的原话，写在输入框下面")
        XCTAssertEqual(field.value as? String, "sk bad value", "敲的字留着")
        XCTAssertFalse(item("toast.success", in: app).exists, "被拒绝了不能说成功")
        XCTAssertFalse(item("toast.error", in: app).exists, "失败写在输入框下面，不弹提示")
        // 点保存时页面滑到了底，回到上面才看得见输入框和它下面的错误。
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

        // 间隔小时数是几个数字的短值：标签在左，框只有一格数字那么宽、靠右，不占满一行。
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
        XCTAssertLessThan(message.frame.height, 28, "这句提示在一行里，刷新不挤占它的宽度")
        let refresh = app.buttons["system.balance.openrouter.refresh"]
        XCTAssertTrue(refresh.exists)
        XCTAssertGreaterThan(refresh.frame.minY, message.frame.maxY - 1, "刷新在提示下面一行，不在它右边")
    }

    // MARK: 候选项

    @MainActor
    func testPickingFromTheChoicesOnlyFillsTheBox() {
        let app = launch(.light, .standard)
        tapWhenSettled(item("system.row.openrouter", in: app))
        let field = app.textFields["system.field.openrouter.model"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        // 带候选项的字段是标签在上、框占满一行，没有值时提示可以选也可以写，不是一个只有箭头的空框。
        XCTAssertEqual(field.placeholderValue, "选择或直接输入")
        XCTAssertGreaterThan(field.frame.width, 200, "框占满一行，不是 220 pt 的窄框")
        XCTAssertLessThanOrEqual(app.staticTexts["模型"].frame.maxY, field.frame.minY + 1, "标签在框的上面")
        attachScreenshot("system-openrouter-light-standard")

        tapWhenSettled(app.buttons["system.field.openrouter.model.menu"])
        let option = app.buttons["Nova: Charlie (free)"]
        XCTAssertTrue(option.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["（未设置）"].exists, "菜单第一项是「（未设置）」")
        attachScreenshot("system-openrouter-menu-light-standard")
        option.tap()

        waitUntil(field, "value == 'nova/charlie:free'", "选中只是把值填进输入框")
        XCTAssertTrue(app.buttons["system.group.openrouter.save"].isEnabled, "填了就有可保存的")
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
    /// 文字比输入框还长时，最右边点到的是看得见的最后一个字，后面还剩几个字没删掉，所以删完再看一眼，没删光就再点再删。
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
