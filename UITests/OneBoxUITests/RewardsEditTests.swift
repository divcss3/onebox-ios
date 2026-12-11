import XCTest

/// 微软积分的账号与定时界面测试：夹具回放，不连真实服务器。
/// 夹具是静态回放：保存、删除之后重读到的还是原来那份总览，所以「列表变成什么样」只在单元测试里验；
/// 这里验的是表单与弹层的样子、校验、失败写在哪里、提示与确认的字。
final class RewardsEditTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    // MARK: 添加账号

    @MainActor
    func testAddFormLight() {
        let app = openAddForm(.light, .standard)
        XCTAssertTrue(app.navigationBars["添加账号"].exists)
        XCTAssertTrue(app.textFields["rewards.form.password"].isEnabled, "新增时密码框是开着的")
        XCTAssertEqual(item("rewards.form.advanced.toggle", in: app).value as? String, "已折叠")
        XCTAssertEqual(app.secureTextFields.count, 0, "密码直接显示，不遮成圆点")
        attachScreenshot("rewards-add-light-standard")
    }

    @MainActor
    func testAddFormDarkWithAdvancedOpen() {
        let app = openAddForm(.dark, .standard)
        attachScreenshot("rewards-add-dark-standard")
        tapWhenSettled(item("rewards.form.advanced.toggle", in: app))
        XCTAssertTrue(app.textFields["rewards.form.geo"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["rewards.form.geo"].value as? String, "auto")
        XCTAssertEqual(app.textFields["rewards.form.lang"].value as? String, "en")
        app.swipeUp()
        attachScreenshot("rewards-add-advanced-dark-standard")
    }

    @MainActor
    func testAddFormAccessibilityXL() {
        let app = openAddForm(.light, .xl)
        attachScreenshot("rewards-add-light-xl")
        app.swipeUp()
        attachScreenshot("rewards-add-light-xl-scrolled")
    }

    @MainActor
    func testEmptyEmailIsRefusedInTheForm() {
        let app = openAddForm(.light, .standard)
        tapWhenSettled(app.buttons["rewards.form.submit"])
        let error = item("rewards.form.email.error", in: app)
        XCTAssertTrue(error.waitForExistence(timeout: 5))
        XCTAssertEqual(error.label, "请填写邮箱")
        XCTAssertTrue(item("rewards.accountForm", in: app).exists, "没填邮箱表单不关")
        XCTAssertFalse(item("toast.success", in: app).exists)
        attachScreenshot("rewards-add-empty-email-light-standard")
    }

    @MainActor
    func testAddSucceedsWithAToastAndClosesTheForm() {
        let app = openAddForm(.light, .standard)
        type("carol@example.test", into: app.textFields["rewards.form.email"])
        type("FixtureSecret_typed", into: app.textFields["rewards.form.password"])
        XCTAssertEqual(
            app.textFields["rewards.form.password"].value as? String, "FixtureSecret_typed", "敲的密码直接显示")
        attachSettled("rewards-add-filled-light-standard")
        tapWhenSettled(app.buttons["rewards.form.submit"])

        XCTAssertTrue(waitForToast("success", containing: "已添加，点「应用变更」后生效", in: app))
        XCTAssertTrue(waitForDisappearance(of: item("rewards.accountForm", in: app)), "保存成功表单就关上")
        attachScreenshot("rewards-add-saved-light-standard")
    }

    @MainActor
    func testRejectedAddWritesTheServersWordsInTheForm() {
        let app = openAddForm(.light, .standard, scenario: "account-rejected")
        type("alice@example.test", into: app.textFields["rewards.form.email"])
        tapWhenSettled(app.buttons["rewards.form.submit"])

        let failure = item("rewards.form.failure", in: app)
        XCTAssertTrue(failure.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["这个邮箱已经添加过了"].exists, "写服务器的原话")
        waitUntil(failure, "isHittable == true", "说明写在表单最下面，键盘还开着，要自己滚到看得见的地方")
        XCTAssertEqual(app.textFields["rewards.form.email"].value as? String, "alice@example.test", "敲的字留着")
        XCTAssertTrue(item("rewards.accountForm", in: app).exists, "被拒绝了表单不关")
        XCTAssertFalse(item("toast.success", in: app).exists, "被拒绝了不能说成功")
        XCTAssertFalse(item("toast.error", in: app).exists, "失败写在表单里，不弹提示")
        attachSettled("rewards-add-rejected-light-standard")
    }

    @MainActor
    func testBadPortOpensTheAdvancedSettingsAndSaysSo() {
        let app = openAddForm(.light, .standard)
        type("carol@example.test", into: app.textFields["rewards.form.email"])
        let toggle = item("rewards.form.advanced.toggle", in: app)
        tapWhenSettled(toggle)
        type("http://127.0.0.1", into: app.textFields["rewards.form.proxyUrl"])
        type("99999", into: app.textFields["rewards.form.proxyPort"])
        // 把高级设置收起来再保存：错误写在折叠的内容里，必须自己展开让人看到。
        tapWhenSettled(toggle)
        XCTAssertTrue(waitForDisappearance(of: app.textFields["rewards.form.proxyPort"], timeout: 5))
        tapWhenSettled(app.buttons["rewards.form.submit"])

        let error = item("rewards.form.proxyPort.error", in: app)
        XCTAssertTrue(error.waitForExistence(timeout: 5))
        XCTAssertEqual(error.label, "端口应当是 1 到 65535 的整数")
        XCTAssertEqual(toggle.value as? String, "已展开")
        waitUntil(error, "isHittable == true", "高级设置在表单下半截，展开之后要自己滚到端口框，让人看得到错误")
        XCTAssertFalse(item("toast.success", in: app).exists)
        attachSettled("rewards-add-bad-port-light-standard")
    }

    @MainActor
    func testCancelClosesTheFormWithoutSaving() {
        let app = openAddForm(.light, .standard)
        type("carol@example.test", into: app.textFields["rewards.form.email"])
        tapWhenSettled(app.buttons["rewards.form.cancel"])
        XCTAssertTrue(waitForDisappearance(of: item("rewards.accountForm", in: app)))
        XCTAssertFalse(item("toast.success", in: app).exists)
    }

    // MARK: 编辑账号

    @MainActor
    func testEditFormFillsInTheSavedValuesAndSecrets() {
        let app = openEditForm(.light, .standard, account: 1)
        XCTAssertTrue(app.navigationBars["编辑账号"].exists)
        XCTAssertEqual(app.textFields["rewards.form.email"].value as? String, "alice@example.test")
        // 密码类三项要单独读，读到后才填进来、框才开着。
        waitUntil(
            app.textFields["rewards.form.password"], "value == 'FixtureSecret_password'", "读到之后密码直接显示在框里")
        XCTAssertTrue(app.textFields["rewards.form.password"].isEnabled)
        XCTAssertEqual(app.textFields["rewards.form.totp"].value as? String, "FIXTURETOTPSECRET")
        attachScreenshot("rewards-edit-light-standard")

        tapWhenSettled(item("rewards.form.advanced.toggle", in: app))
        XCTAssertTrue(app.textFields["rewards.form.proxyUrl"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["rewards.form.proxyUrl"].value as? String, "http://127.0.0.1")
        XCTAssertEqual(app.textFields["rewards.form.proxyPort"].value as? String, "8080")
        XCTAssertEqual(app.textFields["rewards.form.proxyUser"].value as? String, "fixture-user")
        XCTAssertEqual(app.textFields["rewards.form.proxyPassword"].value as? String, "FixtureSecret_proxy")
        app.swipeUp()
        attachScreenshot("rewards-edit-advanced-light-standard")
    }

    @MainActor
    func testEditDark() {
        let app = openEditForm(.dark, .standard, account: 1)
        waitUntil(app.textFields["rewards.form.password"], "value == 'FixtureSecret_password'", "读到之后才填")
        attachScreenshot("rewards-edit-dark-standard")
    }

    @MainActor
    func testEditSavesWithAToast() {
        let app = openEditForm(.light, .standard, account: 1)
        waitUntil(app.textFields["rewards.form.password"], "value == 'FixtureSecret_password'", "读到之后才填")
        type("rescue@example.test", into: app.textFields["rewards.form.recovery"])
        tapWhenSettled(app.buttons["rewards.form.submit"])
        XCTAssertTrue(waitForToast("success", containing: "已保存，点「应用变更」后生效", in: app))
        XCTAssertTrue(waitForDisappearance(of: item("rewards.accountForm", in: app)))
    }

    @MainActor
    func testUnreadableSecretsKeepTheirBoxesShut() {
        let app = openEditForm(.light, .standard, account: 1, scenario: "secrets-failed")
        let note = item("rewards.form.secretsFailure", in: app)
        XCTAssertTrue(note.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '无法读取已保存的密码'")).firstMatch.exists)
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Rewards 服务还没有安装'")).firstMatch.exists,
            "原因用服务器的原话")
        XCTAssertFalse(app.textFields["rewards.form.password"].isEnabled, "读不到时密码框关着")
        XCTAssertFalse(app.textFields["rewards.form.totp"].isEnabled)
        XCTAssertTrue(app.textFields["rewards.form.email"].isEnabled, "别的字段照样能改")
        attachScreenshot("rewards-edit-secrets-failed-light-standard")
    }

    // MARK: 删除

    @MainActor
    func testDeleteAsksBeforeDeleting() {
        let app = launch(.light, .standard)
        let delete = item("rewards.account.2.delete", in: app)
        reveal(delete, in: app)
        tapWhenSettled(delete)

        let alert = app.alerts["删除这个账号？"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        XCTAssertTrue(
            alert.staticTexts.matching(NSPredicate(format: "label CONTAINS 'bob@example.test'")).firstMatch.exists)
        attachScreenshot("rewards-delete-alert-light-standard")
        alert.buttons["取消"].tap()
        XCTAssertTrue(waitForDisappearance(of: alert, timeout: 5))
        XCTAssertFalse(item("toast.success", in: app).exists, "取消了什么都没发生")

        tapWhenSettled(delete)
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["确认删除"].tap()
        XCTAssertTrue(waitForToast("success", containing: "已删除，点「应用变更」后生效", in: app))
    }

    @MainActor
    func testFailedDeleteShowsTheServersWords() {
        let app = launch(.light, .standard, scenario: "delete-failed")
        let delete = item("rewards.account.2.delete", in: app)
        reveal(delete, in: app)
        tapWhenSettled(delete)
        let alert = app.alerts["删除这个账号？"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["确认删除"].tap()
        XCTAssertTrue(waitForToast("error", containing: "账号不存在", in: app))
        XCTAssertFalse(item("toast.success", in: app).exists)
        XCTAssertTrue(item("rewards.account.2", in: app).exists, "没删成账号还在")
    }

    // MARK: 只运行一个账号

    @MainActor
    func testRunOneAccountShowsWhichOne() {
        let app = launch(.light, .standard)
        let run = item("rewards.account.1.run", in: app)
        reveal(run, in: app)
        XCTAssertTrue(run.isEnabled)
        tapWhenSettled(run)
        XCTAssertTrue(waitForToast("success", containing: "已开始运行 alice@example.test", in: app))
    }

    @MainActor
    func testRunOneIsOffWhenChangesArePending() {
        let app = launch(.light, .standard, scenario: "pending-apply")
        let run = item("rewards.account.1.run", in: app)
        reveal(run, in: app)
        XCTAssertFalse(run.isEnabled, "有待应用的变更时账号上的「运行」也不能点")
        XCTAssertTrue(item("rewards.account.1.edit", in: app).isEnabled, "编辑照样能点")
        attachScreenshot("rewards-account-actions-pending-light-standard")
    }

    @MainActor
    func testAccountActionsLight() {
        let app = launch(.light, .standard)
        reveal(item("rewards.account.1.run", in: app), in: app)
        attachScreenshot("rewards-account-actions-light-standard")
    }

    @MainActor
    func testAccountActionsAccessibilityXL() {
        let app = launch(.light, .xl)
        let run = item("rewards.account.1.run", in: app)
        reveal(run, in: app, attempts: 12)
        let edit = item("rewards.account.1.edit", in: app)
        let delete = item("rewards.account.1.delete", in: app)
        XCTAssertTrue(edit.exists && delete.exists)
        attachScreenshot("rewards-account-actions-light-xl")
        for cell in [run, edit, delete] {
            XCTAssertGreaterThanOrEqual(cell.frame.width, app.frame.width - 40, "大字号下三个操作各占一整行：\(cell.frame)")
        }
        XCTAssertGreaterThanOrEqual(edit.frame.minY, run.frame.maxY - 1, "编辑在运行下面")
        XCTAssertGreaterThanOrEqual(delete.frame.minY, edit.frame.maxY - 1, "删除在编辑下面")
    }

    // MARK: 定时运行

    @MainActor
    func testScheduleEditorLight() {
        let app = openScheduleEditor(.light, .standard)
        XCTAssertTrue(app.navigationBars["定时运行"].exists)
        XCTAssertEqual(item("rewards.schedule.start", in: app).value as? String, "8 点")
        XCTAssertEqual(item("rewards.schedule.end", in: app).value as? String, "12 点")
        XCTAssertTrue(app.segmentedControls["rewards.schedule.mode"].buttons["开启"].isSelected)
        attachScreenshot("rewards-schedule-light-standard")
    }

    @MainActor
    func testScheduleEditorDark() {
        _ = openScheduleEditor(.dark, .standard)
        attachScreenshot("rewards-schedule-dark-standard")
    }

    @MainActor
    func testScheduleEditorAccessibilityXL() {
        let app = openScheduleEditor(.light, .xl)
        XCTAssertTrue(item("rewards.schedule.start", in: app).exists)
        attachScreenshot("rewards-schedule-light-xl")
    }

    @MainActor
    func testTurningTheScheduleOffGreysTheHours() {
        let app = openScheduleEditor(.light, .standard)
        app.segmentedControls["rewards.schedule.mode"].buttons["关闭"].tap()
        waitUntil(item("rewards.schedule.start", in: app), "isEnabled == false", "关闭时开始的整点是灰的")
        XCTAssertFalse(item("rewards.schedule.end", in: app).isEnabled)
        attachScreenshot("rewards-schedule-off-light-standard")
        tapWhenSettled(app.buttons["rewards.schedule.submit"])
        XCTAssertTrue(waitForToast("success", containing: "已保存计划", in: app))
        XCTAssertTrue(waitForDisappearance(of: item("rewards.scheduleEditor", in: app)))
    }

    @MainActor
    func testStartMustBeBeforeEnd() {
        let app = openScheduleEditor(.light, .standard)
        chooseHour("rewards.schedule.start", "13 点", in: app)
        tapWhenSettled(app.buttons["rewards.schedule.submit"])
        let error = item("rewards.schedule.end.error", in: app)
        XCTAssertTrue(error.waitForExistence(timeout: 5))
        XCTAssertEqual(error.label, "结束时间要晚于开始时间")
        XCTAssertFalse(item("toast.success", in: app).exists, "校验没过什么都不发")
        attachScreenshot("rewards-schedule-range-error-light-standard")

        chooseHour("rewards.schedule.end", "15 点", in: app)
        tapWhenSettled(app.buttons["rewards.schedule.submit"])
        XCTAssertTrue(waitForToast("success", containing: "已保存计划", in: app))
        XCTAssertTrue(waitForDisappearance(of: item("rewards.scheduleEditor", in: app)))
    }

    @MainActor
    func testRejectedScheduleWritesTheServersWordsInTheSheet() {
        let app = openScheduleEditor(.light, .standard, scenario: "schedule-rejected")
        tapWhenSettled(app.buttons["rewards.schedule.submit"])
        let failure = item("rewards.schedule.failure", in: app)
        XCTAssertTrue(failure.waitForExistence(timeout: 10))
        XCTAssertTrue(
            app.staticTexts["时间段应当是 0 到 24 之间的整点，开始要早于结束，例如 7 到 9"].exists, "写服务器的原话")
        XCTAssertTrue(item("rewards.scheduleEditor", in: app).exists, "被拒绝了弹层不关")
        XCTAssertFalse(item("toast.error", in: app).exists, "失败写在弹层里，不弹提示")
        attachSettled("rewards-schedule-rejected-light-standard")
    }

    @MainActor
    func testRejectedScheduleScrollsToTheWordsAtAccessibilitySize() {
        let app = openScheduleEditor(.light, .xl, scenario: "schedule-rejected")
        tapWhenSettled(app.buttons["rewards.schedule.submit"])
        let failure = item("rewards.schedule.failure", in: app)
        XCTAssertTrue(failure.waitForExistence(timeout: 10))
        waitUntil(failure, "isHittable == true", "大字号下说明在屏幕外，要自己滚到看得见的地方")
        attachSettled("rewards-schedule-rejected-light-xl")
    }

    @MainActor
    func testCancelClosesTheScheduleSheet() {
        let app = openScheduleEditor(.light, .standard)
        tapWhenSettled(app.buttons["rewards.schedule.cancel"])
        XCTAssertTrue(waitForDisappearance(of: item("rewards.scheduleEditor", in: app)))
        XCTAssertFalse(item("toast.success", in: app).exists)
    }

    // MARK: 辅助

    @MainActor
    private func launch(
        _ appearance: FixtureAppearance, _ size: FixtureTextSize, scenario: String? = nil
    ) -> XCUIApplication {
        launchTool("rewards", appearance, size, scenario: scenario)
    }

    @MainActor
    private func item(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
    }

    /// openAddForm 打开「添加账号」表单，等邮箱框出现。
    @MainActor
    private func openAddForm(
        _ appearance: FixtureAppearance, _ size: FixtureTextSize, scenario: String? = nil
    ) -> XCUIApplication {
        let app = launch(appearance, size, scenario: scenario)
        let add = app.buttons["rewards.addAccount"]
        XCTAssertTrue(add.waitForExistence(timeout: 12))
        reveal(add, in: app)
        tapWhenSettled(add)
        XCTAssertTrue(app.textFields["rewards.form.email"].waitForExistence(timeout: 10))
        return app
    }

    /// openEditForm 打开某个账号的「编辑账号」表单，等邮箱框出现。
    @MainActor
    private func openEditForm(
        _ appearance: FixtureAppearance, _ size: FixtureTextSize, account: Int, scenario: String? = nil
    ) -> XCUIApplication {
        let app = launch(appearance, size, scenario: scenario)
        let edit = item("rewards.account.\(account).edit", in: app)
        XCTAssertTrue(edit.waitForExistence(timeout: 12))
        reveal(edit, in: app, attempts: 12)
        tapWhenSettled(edit)
        XCTAssertTrue(app.textFields["rewards.form.email"].waitForExistence(timeout: 10))
        return app
    }

    /// openScheduleEditor 打开「定时运行」的修改弹层。
    @MainActor
    private func openScheduleEditor(
        _ appearance: FixtureAppearance, _ size: FixtureTextSize, scenario: String? = nil
    ) -> XCUIApplication {
        let app = launch(appearance, size, scenario: scenario)
        let edit = app.buttons["rewards.schedule.edit"]
        XCTAssertTrue(edit.waitForExistence(timeout: 12))
        reveal(edit, in: app)
        tapWhenSettled(edit)
        XCTAssertTrue(item("rewards.scheduleEditor", in: app).waitForExistence(timeout: 10))
        return app
    }

    /// reveal 往上推页面，直到元素点得到。
    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, attempts: Int = 6) {
        XCTAssertTrue(element.waitForExistence(timeout: 12), "要点的元素得先出现：\(element)")
        for _ in 0..<attempts where !element.isHittable { app.swipeUp() }
    }

    /// type 点进输入框、敲字；表单里的框一开始是空的（或者是要整个换掉的，见 `replace`）。
    @MainActor
    private func type(_ text: String, into field: XCUIElement) {
        tapWhenSettled(field)
        field.typeText(text)
    }

    /// chooseHour 点开一个整点的下拉菜单，选其中一项。
    @MainActor
    private func chooseHour(_ identifier: String, _ label: String, in app: XCUIApplication) {
        tapWhenSettled(item(identifier, in: app))
        let option = app.buttons[label]
        XCTAssertTrue(option.waitForExistence(timeout: 5), "菜单里要有「\(label)」")
        option.tap()
        waitUntil(item(identifier, in: app), "value == '\(label)'", "选完之后框里是「\(label)」")
    }

    /// attachSettled 等键盘与内容的动画走完再截图：刚输入完的那一瞬，键盘还在升起、内容还在滑。
    @MainActor
    private func attachSettled(_ name: String) {
        Thread.sleep(forTimeInterval: 0.7)
        attachScreenshot(name)
    }
}
