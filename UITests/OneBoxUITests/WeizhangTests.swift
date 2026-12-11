import XCTest

/// 违章举报界面测试：夹具回放，不连真实服务器，更不会提交真实的举报。
/// 夹具是静态回放：保存资料、新增或删除常用地址之后，读接口给的还是原来那份；
/// 所以「写完之后页面怎么变」这里只看页面自己更新的部分（资料保存后提醒消失、新增的地址出现在列表里）。
final class WeizhangTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    // MARK: 页面的样子

    @MainActor
    func testDefaultLight() {
        let app = launch(.light, .standard)
        XCTAssertTrue(item("weizhang.tabs", in: app).waitForExistence(timeout: 12))
        XCTAssertFalse(item("weizhang.missing", in: app).exists, "资料填全了就没有提醒")
        XCTAssertEqual(weizhangTab("local", in: app).label, "待提交 4", "标签的读法带着数量")
        XCTAssertTrue(weizhangTab("local", in: app).isSelected)
        attachScreenshot("weizhang-default-light-standard")
        app.swipeUp()
        attachScreenshot("weizhang-default-light-scrolled")
    }

    @MainActor
    func testDefaultDark() {
        let app = launch(.dark, .standard)
        XCTAssertTrue(item("weizhang.tabs", in: app).waitForExistence(timeout: 12))
        attachScreenshot("weizhang-default-dark-standard")
        app.swipeUp()
        attachScreenshot("weizhang-default-dark-scrolled")
    }

    @MainActor
    func testDefaultAccessibilityXL() {
        let app = launch(.light, .xl)
        // 字放得很大时四个标签一行放不下，改成一个菜单。
        XCTAssertTrue(item("weizhang.tabs.menu", in: app).waitForExistence(timeout: 12))
        XCTAssertTrue(app.navigationBars.firstMatch.buttons["weizhang.menu"].exists, "字号放大后菜单仍在导航栏里")
        attachScreenshot("weizhang-default-light-xl")
        app.swipeUp()
        attachScreenshot("weizhang-default-light-xl-scrolled")
    }

    @MainActor
    func testNavigationBarHoldsThePageActions() {
        let app = launch(.light, .standard)
        let bar = app.navigationBars.firstMatch
        let pick = bar.buttons["weizhang.pick"]
        let menu = bar.buttons["weizhang.menu"]
        XCTAssertTrue(pick.waitForExistence(timeout: 12), "选择视频在导航栏右侧")
        XCTAssertTrue(menu.exists, "打点记录与举报人资料收在菜单里")
        XCTAssertTrue(pick.isHittable)
        XCTAssertTrue(menu.isHittable)
        XCTAssertLessThan(pick.frame.minX, menu.frame.minX, "选择视频在菜单左边")
        XCTAssertEqual(pick.label, "选择视频")
        XCTAssertEqual(menu.label, "更多操作")
        XCTAssertFalse(app.buttons["weizhang.marksButton"].exists, "页面里不再摆这两个按钮")
        tapWhenSettled(menu)
        XCTAssertEqual(app.buttons["weizhang.marksButton"].label, "打点记录")
        XCTAssertEqual(app.buttons["weizhang.profileButton"].label, "举报人资料")
        attachScreenshot("weizhang-menu-light-standard")
    }

    @MainActor
    func testPageShowsASkeletonWhileItLoads() {
        let app = launch(.light, .standard, scenario: "page-loading")
        let loading = item("loadState.loading", in: app)
        XCTAssertTrue(loading.waitForExistence(timeout: 12), "读启动信息时是骨架，不是一行字")
        XCTAssertEqual(loading.label, "正在加载…")
        XCTAssertFalse(app.buttons["weizhang.pick"].exists, "页面没读到之前不能选视频")
        XCTAssertFalse(app.buttons["weizhang.menu"].exists, "读到之前菜单里的两项也没用")
        attachScreenshot("weizhang-loading-light-standard")
    }

    @MainActor
    func testReportListShowsASkeletonWhileItLoads() {
        let app = launch(.light, .standard, scenario: "reports-loading")
        XCTAssertTrue(item("weizhang.reports.loading", in: app).waitForExistence(timeout: 12))
        XCTAssertTrue(item("loadState.loading", in: app).exists)
        XCTAssertTrue(app.segmentedControls["weizhang.tabs"].exists, "标签先出来，列表在下面等")
        XCTAssertEqual(weizhangTab("local", in: app).label, "待提交", "列表还没读回来，数量先不写，免得 0 被当成真的一条也没有")
        XCTAssertFalse(item("weizhang.reports.list", in: app).exists)
        attachScreenshot("weizhang-reports-loading-light-standard")
    }

    @MainActor
    func testTabsAreTheSystemSegmentedControl() {
        let app = launch(.light, .standard)
        let tabs = app.segmentedControls["weizhang.tabs"]
        XCTAssertTrue(tabs.waitForExistence(timeout: 12))
        let labels = (0..<tabs.buttons.count).map { tabs.buttons.element(boundBy: $0).label }
        XCTAssertEqual(labels.count, 4)
        XCTAssertEqual(
            labels.map { $0.split(separator: " ").first.map(String.init) ?? $0 }, ["待提交", "受理中", "审核通过", "审核未通过"])
    }

    @MainActor
    func testReportCardsSayWhatWillHappen() {
        let app = launch(.light, .standard)
        let scheduled = item("weizhang.report.3.schedule", in: app)
        XCTAssertTrue(scheduled.waitForExistence(timeout: 12))
        XCTAssertTrue(scheduled.label.hasPrefix("将在 "), "待提交的写几点自动提交：\(scheduled.label)")
        XCTAssertTrue(scheduled.label.hasSuffix(" 自动提交"))
        XCTAssertEqual(
            item("weizhang.report.3.where", in: app).label, "2026-12-07 08:15:30 · 示例大道与示例路交叉口")

        let retry = item("weizhang.report.2.schedule", in: app)
        XCTAssertTrue(retry.label.hasPrefix("已失败 2 次，将在 "), "在等重试的写失败次数：\(retry.label)")
        XCTAssertEqual(item("weizhang.report.2.error", in: app).label, "上游暂时不可用，稍后重试")

        XCTAssertEqual(item("weizhang.report.4.schedule", in: app).label, "正在提交…")
        XCTAssertFalse(item("weizhang.report.4.error", in: app).exists, "提交中的没有失败原因")

        app.swipeUp()
        let failed = item("weizhang.report.1.schedule", in: app)
        XCTAssertTrue(failed.waitForExistence(timeout: 5))
        XCTAssertEqual(failed.label, "已失败 5 次，不会再自动重试")
        XCTAssertEqual(item("weizhang.report.1.error", in: app).label, "举报人资料不完整")
    }

    @MainActor
    func testEmptyReports() {
        let app = launch(.light, .standard, scenario: "reports-empty")
        XCTAssertTrue(item("weizhang.reports.empty", in: app).waitForExistence(timeout: 12))
        XCTAssertEqual(weizhangTab("local", in: app).label, "待提交 0")
        attachScreenshot("weizhang-empty-light-standard")
    }

    @MainActor
    func testReportsFailureOffersRetry() {
        let app = launch(.light, .standard, scenario: "reports-failed")
        let message = app.staticTexts["服务器内部错误"]
        XCTAssertTrue(message.waitForExistence(timeout: 12), "读举报列表失败时就地写原因")
        XCTAssertTrue(app.buttons["重试"].exists)
        XCTAssertFalse(item("weizhang.reports.list", in: app).exists)
        attachScreenshot("weizhang-reports-failed-light-standard")
    }

    @MainActor
    func testTabsSwitch() {
        let app = launch(.light, .standard)
        XCTAssertTrue(item("weizhang.tabs", in: app).waitForExistence(timeout: 12))
        tapWhenSettled(weizhangTab("0", in: app))
        XCTAssertTrue(weizhangTab("0", in: app).isSelected)
        XCTAssertFalse(weizhangTab("local", in: app).isSelected)
        XCTAssertFalse(item("weizhang.reports.list", in: app).exists, "切到别的标签，待提交的列表收起")
        tapWhenSettled(weizhangTab("local", in: app))
        XCTAssertTrue(item("weizhang.reports.list", in: app).waitForExistence(timeout: 5))
    }

    // MARK: 举报人资料

    @MainActor
    func testMissingProfileShowsTheBanner() {
        let app = launch(.light, .standard, scenario: "profile-missing")
        let banner = item("weizhang.missing", in: app)
        XCTAssertTrue(banner.waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts["举报人资料还没填完"].exists)
        XCTAssertTrue(app.staticTexts["还差 2 项。不填完，举报只能保存，提交不出去。"].exists)
        attachScreenshot("weizhang-missing-light-standard")
        attachScreenshot("weizhang-missing-light-standard-banner")
    }

    @MainActor
    func testMissingProfileDark() {
        let app = launch(.dark, .standard, scenario: "profile-missing")
        XCTAssertTrue(item("weizhang.missing", in: app).waitForExistence(timeout: 12))
        attachScreenshot("weizhang-missing-dark-standard")
    }

    @MainActor
    func testFillingTheProfileSavesAndClearsTheBanner() {
        let app = launch(.light, .standard, scenario: "profile-missing")
        XCTAssertTrue(item("weizhang.missing", in: app).waitForExistence(timeout: 12))
        tapWhenSettled(app.buttons["weizhang.missing.fill"])
        XCTAssertTrue(item("weizhang.profile", in: app).waitForExistence(timeout: 10))

        let save = app.buttons["weizhang.profile.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        XCTAssertFalse(save.isEnabled, "没改动时不能保存")
        let token = app.textFields["weizhang.profile.field.token"]
        XCTAssertTrue(token.waitForExistence(timeout: 10))
        XCTAssertEqual((token.value as? String) ?? "", "", "没填的项是空的")
        attachScreenshot("weizhang-profile-light-standard")

        tapWhenSettled(token)
        token.typeText("FixtureToken_not_real")
        XCTAssertEqual(token.value as? String, "FixtureToken_not_real", "口令直接显示，不遮成圆点")
        XCTAssertTrue(save.isEnabled)
        attachScreenshot("weizhang-profile-light-standard-edited")

        tapWhenSettled(save)
        XCTAssertTrue(waitForToast("success", containing: "已保存", in: app))
        XCTAssertTrue(waitForDisappearance(of: item("weizhang.profile", in: app)), "保存成功后弹层关上")
        XCTAssertTrue(
            waitForDisappearance(of: item("weizhang.missing", in: app)),
            "服务器回的资料已经填全，页面顶部的提醒随之消失")
    }

    @MainActor
    func testProfileSaveFailureStaysInTheSheet() {
        let app = launch(.light, .standard, scenario: "profile-save-failed")
        XCTAssertTrue(app.buttons["weizhang.menu"].waitForExistence(timeout: 12))
        tapWeizhangMenuItem("weizhang.profileButton", in: app)
        let name = app.textFields["weizhang.profile.field.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))

        replaceText(of: name, with: "坏名字")
        tapWhenSettled(app.buttons["weizhang.profile.save"])
        let failure = item("weizhang.profile.failure", in: app)
        XCTAssertTrue(failure.waitForExistence(timeout: 10))
        XCTAssertEqual(failure.label, "姓名 不正确", "服务器的原话写在弹层里")
        XCTAssertTrue(failure.isHittable, "写在表单上面，不用滚下去才看得见")
        XCTAssertEqual(name.value as? String, "坏名字", "填的内容原样留着")
        XCTAssertTrue(item("weizhang.profile", in: app).exists, "失败时弹层不关")
        attachScreenshot("weizhang-profile-failure-light-standard")
    }

    @MainActor
    func testProfileSheetDarkAndXL() {
        let dark = launch(.dark, .standard)
        XCTAssertTrue(dark.buttons["weizhang.menu"].waitForExistence(timeout: 12))
        tapWeizhangMenuItem("weizhang.profileButton", in: dark)
        XCTAssertTrue(dark.textFields["weizhang.profile.field.name"].waitForExistence(timeout: 10))
        attachScreenshot("weizhang-profile-dark-standard")
        dark.terminate()

        let xl = launch(.light, .xl)
        XCTAssertTrue(xl.buttons["weizhang.menu"].waitForExistence(timeout: 12))
        tapWeizhangMenuItem("weizhang.profileButton", in: xl)
        XCTAssertTrue(xl.textFields["weizhang.profile.field.name"].waitForExistence(timeout: 10))
        attachScreenshot("weizhang-profile-light-xl")
    }

    // MARK: 常用违法地址

    @MainActor
    func testUsingAPreset() {
        let app = launch(.light, .standard)
        openPresets(in: app)
        XCTAssertTrue(item("weizhang.presets", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(item("weizhang.preset.2", in: app).exists)
        XCTAssertTrue(item("weizhang.preset.1", in: app).exists)
        attachScreenshot("weizhang-presets-light-standard")

        tapWhenSettled(app.buttons["weizhang.preset.2.use"])
        XCTAssertTrue(waitForDisappearance(of: item("weizhang.presets", in: app)), "选了地址弹层关上")
        let field = item("weizhang.form.illegalAddr", in: app)
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, "示例大道与示例路交叉口", "选中的地址写进了违法地点的输入框")
    }

    @MainActor
    func testAddingAPresetPutsItFirst() {
        let app = launch(.light, .standard)
        openPresets(in: app)
        let draft = app.textFields["weizhang.presets.draft"]
        XCTAssertTrue(draft.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["weizhang.presets.add"].isEnabled, "输入框是空的时不能添加")

        tapWhenSettled(draft)
        draft.typeText("示例新增地址")
        XCTAssertTrue(app.buttons["weizhang.presets.add"].isEnabled)
        tapWhenSettled(app.buttons["weizhang.presets.add"])

        let added = item("weizhang.preset.3", in: app)
        XCTAssertTrue(added.waitForExistence(timeout: 10), "新增的地址出现在列表里")
        XCTAssertEqual(item("weizhang.preset.3.address", in: app).label, "示例新增地址")
        XCTAssertEqual((draft.value as? String) ?? "", "", "添加成功后输入框清空")
        XCTAssertLessThan(added.frame.minY, item("weizhang.preset.2", in: app).frame.minY, "新增的放在最前面")
    }

    @MainActor
    func testDuplicatePresetShowsTheReasonInTheSheet() {
        let app = launch(.light, .standard, scenario: "preset-duplicate")
        openPresets(in: app)
        let draft = app.textFields["weizhang.presets.draft"]
        XCTAssertTrue(draft.waitForExistence(timeout: 10))
        tapWhenSettled(draft)
        draft.typeText("示例大道 100 号附近")
        tapWhenSettled(app.buttons["weizhang.presets.add"])
        let failure = item("weizhang.presets.failure", in: app)
        XCTAssertTrue(failure.waitForExistence(timeout: 10))
        XCTAssertEqual(failure.label, "已经有同样的预设地址了")
        XCTAssertEqual(draft.value as? String, "示例大道 100 号附近", "输入框里的内容留着")
        attachScreenshot("weizhang-presets-duplicate-light-standard")
    }

    @MainActor
    func testEditingAPreset() {
        let app = launch(.light, .standard)
        openPresets(in: app)
        XCTAssertTrue(app.buttons["weizhang.preset.2.edit"].waitForExistence(timeout: 10))
        tapWhenSettled(app.buttons["weizhang.preset.2.edit"])
        let field = app.textFields["weizhang.presets.editDraft"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, "示例大道与示例路交叉口", "编辑从原来的地址开始")
        attachScreenshot("weizhang-presets-editing-light-standard")

        replaceText(of: field, with: "示例大道与示例路交叉口（改）")
        tapWhenSettled(app.buttons["weizhang.presets.editSave"])
        XCTAssertTrue(waitForDisappearance(of: field), "存好之后收起编辑态")
        XCTAssertEqual(item("weizhang.preset.2.address", in: app).label, "示例大道与示例路交叉口（改）")
    }

    @MainActor
    func testDeletingAPresetNeedsTwoTaps() {
        let app = launch(.light, .standard)
        openPresets(in: app)
        let delete = app.buttons["weizhang.preset.1.delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: 10))
        XCTAssertEqual(delete.label, "删除 示例大道 100 号附近")
        tapWhenSettled(delete)
        XCTAssertEqual(delete.label, "确认删除 示例大道 100 号附近", "第一次只是进入确认")
        XCTAssertTrue(item("weizhang.preset.1", in: app).exists)
        attachScreenshot("weizhang-presets-confirm-light-standard")

        tapWhenSettled(delete)
        XCTAssertTrue(waitForDisappearance(of: item("weizhang.preset.1", in: app)), "第二次才真的删")
        XCTAssertTrue(item("weizhang.preset.2", in: app).exists, "别的地址不受影响")
    }

    @MainActor
    func testCancellingTheDeleteConfirmation() {
        let app = launch(.light, .standard)
        openPresets(in: app)
        let delete = app.buttons["weizhang.preset.1.delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: 10))
        tapWhenSettled(delete)
        tapWhenSettled(app.buttons["weizhang.preset.1.cancelDelete"])
        XCTAssertEqual(delete.label, "删除 示例大道 100 号附近")
        XCTAssertTrue(item("weizhang.preset.1", in: app).exists)
    }

    @MainActor
    func testEmptyPresets() {
        let app = launch(.light, .standard, scenario: "presets-empty")
        openPresets(in: app)
        XCTAssertTrue(item("weizhang.presets.empty", in: app).waitForExistence(timeout: 10))
        attachScreenshot("weizhang-presets-empty-light-standard")
    }

    @MainActor
    func testPresetsDarkAndXL() {
        let dark = launch(.dark, .standard)
        openPresets(in: dark)
        XCTAssertTrue(dark.buttons["weizhang.preset.2.use"].waitForExistence(timeout: 10))
        attachScreenshot("weizhang-presets-dark-standard")
        dark.terminate()

        let xl = launch(.light, .xl)
        openPresets(in: xl)
        XCTAssertTrue(xl.buttons["weizhang.preset.2.use"].waitForExistence(timeout: 10))
        attachScreenshot("weizhang-presets-light-xl")
    }

    // MARK: 常用备注

    @MainActor
    func testUsingARemark() {
        let app = launch(.light, .standard)
        openRemarks(in: app)
        XCTAssertTrue(item("weizhang.remarks", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["常用"].exists)
        XCTAssertTrue(app.staticTexts["其他常见违法代码"].exists)
        attachScreenshot("weizhang-remarks-light-standard")

        tapWhenSettled(app.buttons["weizhang.remark.0.0"])
        XCTAssertTrue(waitForDisappearance(of: item("weizhang.remarks", in: app)), "选了备注弹层关上")
        let field = item("weizhang.form.description", in: app)
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertEqual(
            field.value as? String, "81001起步、转弯、变更车道、靠边停车不按规定使用转向灯", "选中的备注写进了补充描述的输入框")
    }

    @MainActor
    func testRemarksDarkAndXL() {
        let dark = launch(.dark, .standard)
        openRemarks(in: dark)
        XCTAssertTrue(item("weizhang.remarks", in: dark).waitForExistence(timeout: 10))
        attachScreenshot("weizhang-remarks-dark-standard")
        dark.terminate()

        let xl = launch(.light, .xl)
        openRemarks(in: xl)
        XCTAssertTrue(item("weizhang.remarks", in: xl).waitForExistence(timeout: 10))
        attachScreenshot("weizhang-remarks-light-xl")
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

    /// openPresets 选好示例视频，滚到表单里违法地址旁的「常用」按钮，点开常用违法地址：
    /// 和 Web 一样，常用地址只在新建举报的表单里才有入口。
    @MainActor
    private func openPresets(in app: XCUIApplication) {
        pickWeizhangSample(in: app)
        let usual = app.buttons["weizhang.form.illegalAddr.usual"]
        XCTAssertTrue(scrollUntilHittable(usual, in: app), "表单里的「常用」按钮要滚得到")
        tapWhenSettled(usual)
    }

    /// openRemarks 同上，点开补充描述旁的「常用」备注。
    @MainActor
    private func openRemarks(in app: XCUIApplication) {
        pickWeizhangSample(in: app)
        let usual = app.buttons["weizhang.form.description.usual"]
        XCTAssertTrue(scrollUntilHittable(usual, in: app), "表单里的「常用」按钮要滚得到")
        tapWhenSettled(usual)
    }

    /// replaceText 点进输入框，删光原来的字，再敲新的。
    /// 第一下点在哪光标就落在哪，所以聚焦后再点一次输入框的最右边，把光标送到文字末尾。
    @MainActor
    private func replaceText(of field: XCUIElement, with text: String) {
        tapWhenSettled(field)
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        let current = (field.value as? String) ?? ""
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count + 5))
        if !text.isEmpty { field.typeText(text) }
    }
}
