import XCTest

/// 系统管理「成员」界面测试：夹具回放，不连真实服务器。
/// 夹具是静态回放：添加、改授权、删除之后名单变成夹具里那份「改完」的样子，所以「保存之后整份名单变成什么」只在单元测试里验；
/// 这里验的是各种状态的样子、对话框与确认弹窗的操作、点了之后有没有提示与错误。
final class SystemMembersTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    // MARK: 名单

    @MainActor
    func testMembersListLight() {
        let app = openMembers(.light, .standard)

        XCTAssertTrue(item("system.members.super", in: app).label.contains("me@example.test"))
        XCTAssertTrue(item("system.members.super", in: app).label.contains("超级管理员，能用全部应用"))
        // 一行是一个按钮：读作「邮箱、授权了哪些应用」，点一下改授权。
        let wife = app.buttons["system.members.row.7"]
        XCTAssertTrue(wife.label.contains("wife@example.test"))
        XCTAssertTrue(wife.label.contains("Clash、基金"))
        XCTAssertTrue(app.buttons["system.members.row.9"].label.contains("没有授权应用"))
        let guest = app.buttons["system.members.row.12"]
        XCTAssertTrue(guest.label.contains("文件管理"))
        XCTAssertFalse(guest.label.contains("影像归档"), "服务器记着的影像归档，这个 App 里没有页面，不写出来")
        XCTAssertTrue(app.buttons["system.members.add"].exists)
        XCTAssertFalse(app.buttons["system.members.row.7.remove"].exists, "删除藏在滑动里，不在每一行摆两个按钮")
        attachScreenshot("system-members-light-standard")
    }

    @MainActor
    func testAddButtonLivesInTheNavigationBar() {
        let app = openMembers(.light, .standard)
        let add = app.buttons["system.members.add"]
        XCTAssertTrue(add.exists)
        XCTAssertTrue(add.isHittable)
        XCTAssertLessThan(add.frame.midY, 140, "页面级的操作在导航栏里，不在内容里")
        XCTAssertGreaterThan(add.frame.midX, app.frame.width * 0.7, "在导航栏右侧")
    }

    @MainActor
    func testLoadingShowsSkeletons() {
        let app = launchTool("system", .light, .standard, scenario: "members-loading")
        tapWhenSettled(item("system.row.members", in: app))
        let loading = item("loadState.loading", in: app)
        XCTAssertTrue(loading.waitForExistence(timeout: 12))
        XCTAssertGreaterThan(loading.frame.height, 60, "加载中是几行骨架，不是一行字")
        XCTAssertFalse(app.buttons["system.members.add"].exists, "名单还没读到，没有可添加的")
        attachScreenshot("system-members-loading-light-standard")
    }

    @MainActor
    func testSwipingARowRevealsRemove() {
        let app = openMembers(.light, .standard)
        app.buttons["system.members.row.7"].swipeLeft()
        let remove = app.buttons["system.members.row.7.remove"]
        XCTAssertTrue(remove.waitForExistence(timeout: 5), "左划应当露出「删除」")
        XCTAssertEqual(remove.label, "删除成员 wife@example.test", "读屏软件要说清是哪个成员")
        attachScreenshot("system-members-swipe-light-standard")
    }

    @MainActor
    func testMembersListDark() {
        _ = openMembers(.dark, .standard)
        attachScreenshot("system-members-dark-standard")
    }

    @MainActor
    func testMembersListAccessibilityXL() {
        let app = openMembers(.light, .xl)
        attachScreenshot("system-members-light-xl")
        app.swipeUp()
        attachScreenshot("system-members-light-xl-scrolled")
    }

    @MainActor
    func testEmptyListSaysSo() {
        let app = openMembers(.light, .standard, scenario: "members-empty", waitingFor: "system.members.empty")
        XCTAssertEqual(item("system.members.empty", in: app).label, "还没有成员。")
        XCTAssertTrue(item("system.members.super", in: app).exists, "超管仍在名单最前面")
        XCTAssertTrue(app.buttons["system.members.add"].exists)
        attachScreenshot("system-members-empty-light-standard")
    }

    @MainActor
    func testUpstreamListOnlyExplainsWhereItIsKept() {
        let app = openMembers(
            .light, .standard, scenario: "members-upstream", waitingFor: "system.members.upstream")
        XCTAssertEqual(
            item("system.members.upstream", in: app).label, "成员名单在上游服务器上，请到那边的「系统管理」里管理")
        XCTAssertFalse(app.buttons["system.members.add"].exists, "名单不在这台服务器上，没有可添加的")
        XCTAssertFalse(app.buttons["重试"].exists, "这不是故障，重试没有意义")
        attachScreenshot("system-members-upstream-light-standard")
    }

    @MainActor
    func testLoadFailureOffersRetry() {
        let app = openMembers(.light, .standard, scenario: "members-error", waitingFor: "无法加载成员")
        XCTAssertTrue(app.staticTexts["服务器内部错误"].exists, "要写服务器的原话")
        XCTAssertTrue(app.buttons["重试"].exists)
        XCTAssertFalse(app.buttons["system.members.add"].exists)
        attachScreenshot("system-members-error-light-standard")
        app.buttons["重试"].tap()
        XCTAssertTrue(app.staticTexts["无法加载成员"].waitForExistence(timeout: 10), "夹具里仍然失败，应当还是失败态")
    }

    // MARK: 添加

    @MainActor
    func testAddingAMemberNeedsAnEmailThenShowsAToast() {
        let app = openMembers(.light, .standard)
        tapWhenSettled(app.buttons["system.members.add"])

        let email = app.textFields["system.member.email"]
        XCTAssertTrue(email.waitForExistence(timeout: 10))
        XCTAssertTrue(app.navigationBars["添加成员"].exists)
        XCTAssertFalse(app.buttons["system.member.submit"].isEnabled, "邮箱还是空的，不能添加")
        XCTAssertTrue(app.switches["system.member.app.files"].exists, "服务器说能授权、页面又认得的应用要列出来")
        XCTAssertFalse(app.switches["system.member.app.system"].exists, "系统管理是超管专用的，不能授权")
        XCTAssertFalse(app.switches["system.member.app.exif"].exists, "影像归档这个 App 里没有页面，列出来没有意义")
        XCTAssertEqual(app.secureTextFields.count, 0)
        attachScreenshot("system-member-add-light-standard")

        tapWhenSettled(email)
        email.typeText("new@example.test")
        XCTAssertTrue(app.buttons["system.member.submit"].isEnabled)
        tapSwitch("system.member.app.files", in: app)
        XCTAssertEqual(app.switches["system.member.app.files"].value as? String, "1")
        attachScreenshot("system-member-add-filled-light-standard")
        tapWhenSettled(app.buttons["system.member.submit"])

        XCTAssertTrue(waitForToast("success", containing: "已添加", in: app))
        XCTAssertTrue(waitForDisappearance(of: item("system.member.editor", in: app)), "保存成功对话框就关上")
        XCTAssertTrue(
            item("system.members.row.13", in: app).waitForExistence(timeout: 10), "名单换成服务器回的那份，里面有新成员")
        XCTAssertTrue(item("system.members.row.13", in: app).label.contains("文件管理"))
        attachScreenshot("system-member-added-light-standard")
    }

    @MainActor
    func testRefusedAddShowsTheServersWordsUnderTheEmail() {
        let app = openMembers(.light, .standard, scenario: "member-refused")
        tapWhenSettled(app.buttons["system.members.add"])
        let email = app.textFields["system.member.email"]
        XCTAssertTrue(email.waitForExistence(timeout: 10))
        tapWhenSettled(email)
        email.typeText("wife@example.test")
        tapWhenSettled(app.buttons["system.member.submit"])

        let error = item("system.member.email.error", in: app)
        XCTAssertTrue(error.waitForExistence(timeout: 10))
        XCTAssertEqual(error.label, "这个邮箱已经是成员", "要写服务器的原话，写在邮箱框下面")
        XCTAssertEqual(email.value as? String, "wife@example.test", "敲的字留着")
        XCTAssertTrue(item("system.member.editor", in: app).exists, "被拒绝了对话框不关")
        XCTAssertFalse(item("toast.success", in: app).exists, "被拒绝了不能说成功")
        XCTAssertFalse(item("toast.error", in: app).exists, "失败写在邮箱框下面，不弹提示")
        attachScreenshot("system-member-add-refused-light-standard")
    }

    @MainActor
    func testCancelClosesTheDialogWithoutSaving() {
        let app = openMembers(.light, .standard)
        tapWhenSettled(app.buttons["system.members.add"])
        XCTAssertTrue(app.textFields["system.member.email"].waitForExistence(timeout: 10))

        tapWhenSettled(app.buttons["system.member.cancel"])

        XCTAssertTrue(waitForDisappearance(of: item("system.member.editor", in: app)))
        XCTAssertFalse(item("toast.success", in: app).exists)
        XCTAssertFalse(item("system.members.row.13", in: app).exists)
    }

    @MainActor
    func testAddDialogDark() {
        let app = openMembers(.dark, .standard)
        tapWhenSettled(app.buttons["system.members.add"])
        XCTAssertTrue(app.textFields["system.member.email"].waitForExistence(timeout: 10))
        attachScreenshot("system-member-add-dark-standard")
    }

    @MainActor
    func testAddDialogAccessibilityXL() {
        let app = openMembers(.light, .xl)
        tapWhenSettled(app.buttons["system.members.add"])
        XCTAssertTrue(app.textFields["system.member.email"].waitForExistence(timeout: 10))
        attachScreenshot("system-member-add-light-xl")
    }

    // MARK: 改授权

    @MainActor
    func testGrantingShowsWhoAndTheCurrentGrantThenShowsAToast() {
        let app = openMembers(.light, .standard)
        tapWhenSettled(app.buttons["system.members.row.7"])

        XCTAssertTrue(item("system.member.target", in: app).waitForExistence(timeout: 10))
        XCTAssertEqual(item("system.member.target", in: app).label, "wife@example.test")
        XCTAssertTrue(app.navigationBars["授权应用"].exists)
        XCTAssertFalse(app.textFields["system.member.email"].exists, "改授权不再问邮箱")
        XCTAssertTrue(app.buttons["system.member.submit"].isEnabled, "改授权不用写邮箱")
        XCTAssertEqual(app.switches["system.member.app.clash"].value as? String, "1")
        XCTAssertEqual(app.switches["system.member.app.fund"].value as? String, "1")
        XCTAssertEqual(app.switches["system.member.app.files"].value as? String, "0")
        attachScreenshot("system-member-grant-light-standard")

        tapSwitch("system.member.app.fund", in: app)
        XCTAssertEqual(app.switches["system.member.app.fund"].value as? String, "0")
        tapWhenSettled(app.buttons["system.member.submit"])

        XCTAssertTrue(waitForToast("success", containing: "已保存", in: app))
        XCTAssertTrue(waitForDisappearance(of: item("system.member.editor", in: app)))
        waitUntil(
            app.buttons["system.members.row.7"], "label CONTAINS 'Clash' AND NOT label CONTAINS '基金'", "名单换成服务器回的那份")
    }

    @MainActor
    func testGrantFailureStaysInTheDialog() {
        let app = openMembers(.light, .standard, scenario: "member-gone")
        tapWhenSettled(app.buttons["system.members.row.7"])
        tapSwitch("system.member.app.files", in: app)
        tapWhenSettled(app.buttons["system.member.submit"])

        let failure = item("system.member.failure", in: app)
        XCTAssertTrue(failure.waitForExistence(timeout: 10))
        XCTAssertEqual(failure.label, "成员不存在")
        XCTAssertEqual(app.switches["system.member.app.files"].value as? String, "1", "勾着的留着")
        XCTAssertFalse(item("toast.error", in: app).exists, "失败写在对话框里，不弹提示")
        attachScreenshot("system-member-grant-failed-light-standard")
    }

    // MARK: 删除

    @MainActor
    func testRemovingAsksFirstAndCancelLeavesTheMember() {
        let app = openMembers(.light, .standard)
        askToRemove(7, in: app)

        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        XCTAssertTrue(alert.staticTexts["删除成员"].exists)
        XCTAssertTrue(
            alert.staticTexts["wife@example.test 将不能再登录，已登录的设备也会退出。"].exists, "弹窗里写明后果")
        attachScreenshot("system-member-remove-alert-light-standard")
        alert.buttons["取消"].tap()

        XCTAssertTrue(waitForDisappearance(of: alert))
        XCTAssertTrue(item("system.members.row.7", in: app).exists, "取消了就还在")
        XCTAssertFalse(item("toast.success", in: app).exists)
    }

    @MainActor
    func testConfirmingRemovesTheMemberAndShowsAToast() {
        let app = openMembers(.light, .standard)
        askToRemove(7, in: app)
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5))

        alert.buttons["确认删除"].tap()

        XCTAssertTrue(waitForToast("success", containing: "已删除", in: app))
        XCTAssertTrue(waitForDisappearance(of: item("system.members.row.7", in: app)), "名单换成服务器回的那份，里面没有他了")
        XCTAssertTrue(item("system.members.row.9", in: app).exists)
        attachScreenshot("system-member-removed-light-standard")
    }

    @MainActor
    func testRemoveFailureShowsTheServersWords() {
        let app = openMembers(.light, .standard, scenario: "member-gone")
        askToRemove(7, in: app)
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["确认删除"].tap()

        XCTAssertTrue(waitForToast("error", containing: "成员不存在", in: app))
        XCTAssertTrue(item("system.members.row.7", in: app).exists, "没删成，这一行留在原处")
    }

    // MARK: 辅助

    /// openMembers 进到系统管理，推入「成员」页，并等名单（或 `waitingFor` 指的元素）出现。
    @MainActor
    private func openMembers(
        _ appearance: FixtureAppearance, _ size: FixtureTextSize, scenario: String? = nil,
        waitingFor ready: String = "system.members.row.7"
    ) -> XCUIApplication {
        let app = launchTool("system", appearance, size, scenario: scenario)
        tapWhenSettled(item("system.row.members", in: app))
        let target = ready.hasPrefix("system.") ? item(ready, in: app) : app.staticTexts[ready]
        XCTAssertTrue(target.waitForExistence(timeout: 12), "成员页要出现：\(ready)")
        return app
    }

    @MainActor
    private func item(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
    }

    /// askToRemove 左划一行、点露出来的「删除」：删除藏在滑动里，不在每一行摆按钮。
    @MainActor
    private func askToRemove(_ id: Int, in app: XCUIApplication) {
        app.buttons["system.members.row.\(id)"].swipeLeft()
        tapWhenSettled(app.buttons["system.members.row.\(id).remove"])
    }

    /// tapSwitch 点开关本身：开关一行是「名字在左、开关在右」，点正中会落在名字上，所以点最右边。
    @MainActor
    private func tapSwitch(_ identifier: String, in app: XCUIApplication) {
        let toggle = app.switches[identifier]
        XCTAssertTrue(toggle.waitForExistence(timeout: 10), "开关要先出现：\(identifier)")
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
    }
}
