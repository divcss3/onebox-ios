import XCTest

/// 违章举报「打点记录」弹层的界面测试：夹具回放，不连真实的云服务，也不碰真实的蓝牙。
/// 夹具是静态回放：删除、清空、上报之后云服务那份列表再读还是原来的三条，所以「做完之后怎么变」只看页面自己更新的部分；
/// 设备蓝牙是 Debug 里装上的假设备（按固件真实行为写的），口令与设备编号都是明显的假值，请求体由夹具路由逐字核对。
final class WeizhangMarksTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private let passcode = "fixture-ble-token"

    // MARK: 云服务里的列表

    @MainActor
    func testMarksListLight() {
        let app = launch(.light, .standard)
        openMarks(in: app)
        XCTAssertTrue(item("weizhang.marks.count", in: app).waitForExistence(timeout: 10))
        XCTAssertEqual(item("weizhang.marks.count", in: app).label, "共 3 条")
        XCTAssertEqual(item("weizhang.mark.12.time", in: app).label, "2026-12-07 22:30:25", "北京时间，新的在前")
        XCTAssertEqual(item("weizhang.mark.11.time", in: app).label, "2026-12-07 07:59:58")
        XCTAssertEqual(item("weizhang.mark.10.time", in: app).label, "2026-12-07 04:46:40")
        XCTAssertEqual(app.buttons["weizhang.mark.12.delete"].label, "删除 2026-12-07 22:30:25", "读屏时带上是哪一条")
        XCTAssertEqual(item("weizhang.device.status", in: app).label, "未连接")
        attachScreenshot("weizhang-marks-light-standard")
        XCTAssertTrue(scrollUntilHittable(item("weizhang.mark.10.time", in: app), in: app, x: 0.5))
        attachScreenshot("weizhang-marks-light-scrolled")
    }

    @MainActor
    func testMarksListDark() {
        let app = launch(.dark, .standard)
        openMarks(in: app)
        XCTAssertTrue(item("weizhang.mark.12.time", in: app).waitForExistence(timeout: 10))
        attachScreenshot("weizhang-marks-dark-standard")
    }

    @MainActor
    func testMarksListAccessibilityXL() {
        let app = launch(.light, .xl)
        XCTAssertTrue(app.navigationBars.firstMatch.buttons["weizhang.menu"].waitForExistence(timeout: 12))
        attachScreenshot("weizhang-header-light-xl")
        openMarks(in: app)
        XCTAssertTrue(item("weizhang.device.status", in: app).waitForExistence(timeout: 10))
        attachScreenshot("weizhang-marks-light-xl")
        XCTAssertTrue(scrollUntilHittable(item("weizhang.mark.12.time", in: app), in: app, x: 0.5))
        attachScreenshot("weizhang-marks-light-xl-list")
    }

    @MainActor
    func testEmptyList() {
        let app = launch(.light, .standard, scenario: "marks-empty")
        openMarks(in: app)
        XCTAssertTrue(item("weizhang.marks.empty", in: app).waitForExistence(timeout: 10))
        XCTAssertEqual(item("weizhang.marks.count", in: app).label, "共 0 条")
        XCTAssertFalse(app.buttons["weizhang.marks.clear"].exists, "没有记录就没有「清空」")
        XCTAssertTrue(scrollUntilHittable(item("weizhang.marks.empty", in: app), in: app, x: 0.5))
        attachScreenshot("weizhang-marks-empty-light-standard")
    }

    @MainActor
    func testListFailureOffersRetry() {
        let app = launch(.light, .standard, scenario: "marks-failed")
        openMarks(in: app)
        XCTAssertTrue(app.staticTexts["无法加载打点记录"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["连不上打点服务，请稍后再试"].exists, "原因就地写出来")
        XCTAssertFalse(item("weizhang.marks.count", in: app).exists)
        XCTAssertTrue(item("weizhang.device", in: app).exists, "云服务连不上不影响设备蓝牙那一块")
        attachScreenshot("weizhang-marks-failed-light-standard")
        let retry = app.buttons["重试"]
        XCTAssertTrue(retry.exists)
        tapWhenSettled(retry)
        XCTAssertTrue(app.staticTexts["无法加载打点记录"].waitForExistence(timeout: 10), "夹具还是失败：重试之后仍是失败态")
    }

    @MainActor
    func testClosesWithTheCloseButton() {
        let app = launch(.light, .standard)
        openMarks(in: app)
        tapWhenSettled(app.buttons["weizhang.marks.close"])
        XCTAssertTrue(waitForDisappearance(of: item("weizhang.marks", in: app)))
        XCTAssertTrue(app.buttons["weizhang.menu"].exists, "回到违章举报页")
    }

    // MARK: 删一条与清空

    @MainActor
    func testDeleteOneNeedsNoConfirmation() {
        let app = launch(.light, .standard)
        openMarks(in: app)
        XCTAssertTrue(item("weizhang.mark.12.time", in: app).waitForExistence(timeout: 10))
        tapWhenSettled(app.buttons["weizhang.mark.12.delete"])
        XCTAssertTrue(waitForDisappearance(of: item("weizhang.mark.12.time", in: app)), "删掉的那一条立刻从列表里去掉")
        XCTAssertEqual(item("weizhang.marks.count", in: app).label, "共 2 条")
        XCTAssertTrue(item("weizhang.mark.11.time", in: app).exists)
        XCTAssertFalse(item("weizhang.marks.notice", in: app).exists, "删成功不提示")
    }

    @MainActor
    func testDeletingAMarkThatIsAlreadyGoneIsSilent() {
        let app = launch(.light, .standard, scenario: "marks-delete-gone")
        openMarks(in: app)
        XCTAssertTrue(item("weizhang.mark.12.time", in: app).waitForExistence(timeout: 10))
        tapWhenSettled(app.buttons["weizhang.mark.12.delete"])
        XCTAssertTrue(waitForDisappearance(of: item("weizhang.mark.12.time", in: app)))
        XCTAssertFalse(item("weizhang.marks.notice", in: app).exists, "别处已经删掉了，用户要的结果已经有了")
    }

    @MainActor
    func testDeleteFailureIsWrittenInTheSheet() {
        let app = launch(.light, .standard, scenario: "marks-delete-failed")
        openMarks(in: app)
        XCTAssertTrue(item("weizhang.mark.12.time", in: app).waitForExistence(timeout: 10))
        tapWhenSettled(app.buttons["weizhang.mark.12.delete"])
        let notice = item("weizhang.marks.notice", in: app)
        XCTAssertTrue(notice.waitForExistence(timeout: 10), "弹层盖住了页面上的提示，错误写在弹层里")
        XCTAssertEqual(notice.label, "连不上打点服务，请稍后再试")
        XCTAssertTrue(item("weizhang.mark.12.time", in: app).exists, "没删成，这一条还在")
        attachScreenshot("weizhang-marks-delete-failed-light-standard")
    }

    @MainActor
    func testClearAllNeedsTwoSteps() {
        let app = launch(.light, .standard)
        openMarks(in: app)
        let clear = app.buttons["weizhang.marks.clear"]
        XCTAssertTrue(clear.waitForExistence(timeout: 10))
        tapWhenSettled(clear)
        let confirm = app.buttons["weizhang.marks.clearConfirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        XCTAssertEqual(confirm.label, "确认清空 3 条")
        XCTAssertFalse(clear.exists, "确认时「清空」按钮收起")
        attachScreenshot("weizhang-marks-confirm-light-standard")

        // 取消：回到原样，什么也没清。
        tapWhenSettled(app.buttons["weizhang.marks.clearCancel"])
        XCTAssertTrue(waitForDisappearance(of: confirm))
        XCTAssertTrue(app.buttons["weizhang.marks.clear"].exists)

        // 再来一次并确认：夹具只认「清到编号 12」，说明页面清的是看见过的最大编号。
        tapWhenSettled(app.buttons["weizhang.marks.clear"])
        tapWhenSettled(app.buttons["weizhang.marks.clearConfirm"])
        let notice = item("weizhang.marks.notice", in: app)
        XCTAssertTrue(notice.waitForExistence(timeout: 10))
        XCTAssertEqual(notice.label, "已清空 3 条")
        XCTAssertFalse(app.buttons["weizhang.marks.clearConfirm"].exists)
        attachScreenshot("weizhang-marks-cleared-light-standard")
    }

    @MainActor
    func testClearFailureIsWrittenInTheSheet() {
        let app = launch(.light, .standard, scenario: "marks-clear-failed")
        openMarks(in: app)
        tapWhenSettled(app.buttons["weizhang.marks.clear"])
        tapWhenSettled(app.buttons["weizhang.marks.clearConfirm"])
        let notice = item("weizhang.marks.notice", in: app)
        XCTAssertTrue(notice.waitForExistence(timeout: 10))
        XCTAssertEqual(notice.label, "连不上打点服务，请稍后再试")
        XCTAssertFalse(app.buttons["weizhang.marks.clearConfirm"].exists, "确认态收起")
        XCTAssertEqual(item("weizhang.marks.count", in: app).label, "共 3 条", "没清成，列表不变")
    }

    // MARK: 设备蓝牙：口令与连接

    @MainActor
    func testPasscodeIsAskedForFirst() {
        let app = launch(.light, .standard)
        openMarks(in: app)
        let field = app.textFields["weizhang.device.passcode"]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "还没有口令就摆出输入框，直接显示输入的字")
        XCTAssertFalse(app.secureTextFields["weizhang.device.passcode"].exists)
        XCTAssertFalse(app.buttons["weizhang.device.connect"].isEnabled, "没有口令不能连")
        XCTAssertFalse(app.buttons["weizhang.device.savePasscode"].isEnabled, "空口令不能保存")
        attachScreenshot("weizhang-device-passcode-light-standard")

        tapWhenSettled(field)
        field.typeText(passcode)
        XCTAssertEqual(field.value as? String, passcode, "口令是明文")
        attachScreenshot("weizhang-device-passcode-typed-light-standard")
        field.typeText("\n")
        XCTAssertTrue(waitForDisappearance(of: field), "保存之后输入框收起")
        XCTAssertTrue(app.buttons["weizhang.device.connect"].isEnabled)
        XCTAssertTrue(app.buttons["weizhang.device.changePasscode"].exists)
        XCTAssertTrue(app.buttons["weizhang.device.forgetPasscode"].exists)
        XCTAssertTrue(item("weizhang.device.howto", in: app).exists)
    }

    @MainActor
    func testForgetThePasscode() {
        let app = launch(.light, .standard)
        openMarks(in: app)
        savePasscode(passcode, in: app)
        tapWhenSettled(app.buttons["weizhang.device.forgetPasscode"])
        XCTAssertTrue(app.textFields["weizhang.device.passcode"].waitForExistence(timeout: 5), "忘掉之后重新要口令")
        XCTAssertFalse(app.buttons["weizhang.device.connect"].isEnabled)
    }

    @MainActor
    func testConnectReadsTheDevice() {
        let app = launch(.light, .standard)
        openMarks(in: app)
        connectDevice(in: app)
        XCTAssertEqual(item("weizhang.device.status", in: app).label, "已连接 Weizhang-C5")
        XCTAssertEqual(
            item("weizhang.device.info", in: app).label, "设备 AA:BB:CC:DD:EE:FF · 共 3 / 100 条，1 条时间未知")
        XCTAssertTrue(item("weizhang.device.row.103.time", in: app).label.contains("时间未知"), "没有时间的写明，不猜")
        XCTAssertTrue(item("weizhang.device.row.102.time", in: app).label.contains("2026-12-08 11:05:09"))
        XCTAssertTrue(item("weizhang.device.row.101.time", in: app).label.contains("2026-12-08 10:00:00"))
        XCTAssertEqual(app.buttons["weizhang.device.row.103.delete"].label, "从设备上删除 #103")
        XCTAssertFalse(item("weizhang.device.notice", in: app).exists)
        attachScreenshot("weizhang-device-connected-light-standard")
    }

    @MainActor
    func testConnectedDark() {
        let app = launch(.dark, .standard)
        openMarks(in: app)
        connectDevice(in: app)
        attachScreenshot("weizhang-device-connected-dark-standard")
    }

    @MainActor
    func testConnectedAccessibilityXL() {
        let app = launch(.light, .xl)
        openMarks(in: app)
        connectDevice(in: app)
        attachScreenshot("weizhang-device-connected-light-xl")
        XCTAssertTrue(scrollUntilHittable(item("weizhang.device.row.101.time", in: app), in: app, x: 0.5))
        attachScreenshot("weizhang-device-connected-light-xl-rows")
    }

    @MainActor
    func testWrongPasscodeOpensTheChangeField() {
        let app = launch(.light, .standard)
        openMarks(in: app)
        savePasscode("wrong-token", in: app)
        tapWhenSettled(app.buttons["weizhang.device.connect"])
        let notice = item("weizhang.device.notice", in: app)
        XCTAssertTrue(notice.waitForExistence(timeout: 15))
        XCTAssertEqual(notice.label, "蓝牙口令不对：要和固件 secrets.h 里的 WZ_BLE_AUTH_TOKEN 一致")
        XCTAssertTrue(app.textFields["weizhang.device.passcode"].exists, "口令不对就直接摆出输入框")
        XCTAssertEqual(item("weizhang.device.status", in: app).label, "未连接")
        attachScreenshot("weizhang-device-wrong-passcode-light-standard")

        // 改成对的口令，再连就连上了。
        let field = app.textFields["weizhang.device.passcode"]
        tapWhenSettled(field)
        field.typeText(passcode + "\n")
        XCTAssertTrue(waitForDisappearance(of: field))
        tapWhenSettled(app.buttons["weizhang.device.connect"])
        XCTAssertTrue(waitForStatus("已连接 Weizhang-C5", in: app))
    }

    @MainActor
    func testDeviceNotFound() {
        let app = launch(.light, .standard, scenario: "marks-device-not-found")
        openMarks(in: app)
        savePasscode(passcode, in: app)
        tapWhenSettled(app.buttons["weizhang.device.connect"])
        let notice = item("weizhang.device.notice", in: app)
        XCTAssertTrue(notice.waitForExistence(timeout: 20))
        XCTAssertEqual(notice.label, "连不上设备，请靠近设备后重试")
        XCTAssertEqual(item("weizhang.device.status", in: app).label, "未连接")
        XCTAssertTrue(app.buttons["weizhang.device.connect"].isEnabled, "可以再试")
    }

    @MainActor
    func testConnectionLostAfterConnecting() {
        let app = launch(.light, .standard, scenario: "marks-device-lost")
        openMarks(in: app)
        connectDevice(in: app)
        tapWhenSettled(app.buttons["weizhang.device.refresh"])
        let notice = item("weizhang.device.notice", in: app)
        XCTAssertTrue(notice.waitForExistence(timeout: 15))
        XCTAssertTrue(notice.label.hasPrefix("蓝牙已断开：设备可能重启了"))
        XCTAssertEqual(item("weizhang.device.status", in: app).label, "未连接")
        XCTAssertTrue(app.buttons["weizhang.device.connect"].exists, "回到未连接，可以重新连")
        attachScreenshot("weizhang-device-lost-light-standard")
    }

    @MainActor
    func testDisconnect() {
        let app = launch(.light, .standard)
        openMarks(in: app)
        connectDevice(in: app)
        tapWhenSettled(app.buttons["weizhang.device.disconnect"])
        XCTAssertTrue(waitForStatus("未连接", in: app))
        XCTAssertFalse(item("weizhang.device.row.101.time", in: app).exists, "断开后设备的列表收起")
        XCTAssertFalse(item("weizhang.device.notice", in: app).exists, "主动断开不是故障，什么也不说")
    }

    // MARK: 设备蓝牙：上报、刷新、删、清空

    @MainActor
    func testReportAndClear() {
        let app = launch(.light, .standard)
        openMarks(in: app)
        connectDevice(in: app)
        tapWhenSettled(app.buttons["weizhang.device.report"])

        // 夹具只认「设备 AA:BB:… 的 101、102 两条」这一份请求体（时间未知的 103 不报），请求对不上就是 400。
        let notice = item("weizhang.device.notice", in: app)
        XCTAssertTrue(notice.waitForExistence(timeout: 15))
        XCTAssertEqual(
            notice.label,
            "已上报 2 条，已从设备删除 2 条；另有 1 条时间未知没有上报，仍留在设备上（设备对过时之后再按的才有时间）")
        XCTAssertFalse(item("weizhang.device.row.101.time", in: app).exists, "云服务收下的从设备上删掉了")
        XCTAssertFalse(item("weizhang.device.row.102.time", in: app).exists)
        XCTAssertTrue(item("weizhang.device.row.103.time", in: app).exists, "时间未知的留在设备上")
        XCTAssertEqual(
            item("weizhang.device.info", in: app).label, "设备 AA:BB:CC:DD:EE:FF · 共 1 / 100 条，1 条时间未知")
        attachScreenshot("weizhang-device-reported-light-standard")

        // 刷新：以设备此刻的为准。
        tapWhenSettled(app.buttons["weizhang.device.refresh"])
        XCTAssertTrue(item("weizhang.device.row.103.time", in: app).waitForExistence(timeout: 10))

        // 清空设备要两步。
        tapWhenSettled(app.buttons["weizhang.device.clear"])
        XCTAssertTrue(item("weizhang.device.confirm", in: app).waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["weizhang.device.clearConfirm"].label, "确认清空 1 条")
        attachScreenshot("weizhang-device-confirm-light-standard")
        tapWhenSettled(app.buttons["weizhang.device.clearConfirm"])
        XCTAssertTrue(item("weizhang.device.empty", in: app).waitForExistence(timeout: 10))
        XCTAssertEqual(notice.label, "已清空设备上的 1 条记录")
        attachScreenshot("weizhang-device-cleared-light-standard")
    }

    @MainActor
    func testReportPartiallyFailed() {
        let app = launch(.light, .standard, scenario: "marks-report-partial")
        openMarks(in: app)
        connectDevice(in: app)
        tapWhenSettled(app.buttons["weizhang.device.report"])
        let notice = item("weizhang.device.notice", in: app)
        XCTAssertTrue(notice.waitForExistence(timeout: 15))
        XCTAssertTrue(notice.label.hasPrefix("已上报 1 条（其中 1 条云端已有），已从设备删除 1 条；后面的没报成：连不上打点服务，仍留在设备上"))
        XCTAssertFalse(item("weizhang.device.row.101.time", in: app).exists, "收下的删掉")
        XCTAssertTrue(item("weizhang.device.row.102.time", in: app).exists, "没报成的留在设备上")
        attachScreenshot("weizhang-device-report-partial-light-standard")
    }

    @MainActor
    func testReportFailureLeavesTheDeviceAlone() {
        let app = launch(.light, .standard, scenario: "marks-report-failed")
        openMarks(in: app)
        connectDevice(in: app)
        tapWhenSettled(app.buttons["weizhang.device.report"])
        let notice = item("weizhang.device.notice", in: app)
        XCTAssertTrue(notice.waitForExistence(timeout: 15))
        XCTAssertEqual(notice.label, "连不上打点服务，请稍后再试")
        for id in [101, 102, 103] {
            XCTAssertTrue(item("weizhang.device.row.\(id).time", in: app).exists, "上报没成，设备上一条也没动")
        }
    }

    @MainActor
    func testDeleteOneFromTheDevice() {
        let app = launch(.light, .standard)
        openMarks(in: app)
        connectDevice(in: app)
        tapWhenSettled(app.buttons["weizhang.device.row.102.delete"])
        XCTAssertTrue(waitForDisappearance(of: item("weizhang.device.row.102.time", in: app)))
        XCTAssertTrue(item("weizhang.device.row.101.time", in: app).exists)
        XCTAssertEqual(
            item("weizhang.device.info", in: app).label, "设备 AA:BB:CC:DD:EE:FF · 共 2 / 100 条，1 条时间未知")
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

    /// openMarks 点开导航栏右侧菜单里的「打点记录」，等弹层出现。
    @MainActor
    private func openMarks(in app: XCUIApplication) {
        tapWeizhangMenuItem("weizhang.marksButton", in: app)
        XCTAssertTrue(item("weizhang.marks", in: app).waitForExistence(timeout: 10), "打点记录弹层要出现")
    }

    /// savePasscode 在口令框里输入并按回车保存：夹具里口令存在内存，每次启动都要输一次。
    @MainActor
    private func savePasscode(_ value: String, in app: XCUIApplication) {
        let field = app.textFields["weizhang.device.passcode"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        tapWhenSettled(field)
        field.typeText(value + "\n")
        XCTAssertTrue(waitForDisappearance(of: field), "保存之后输入框收起")
    }

    /// connectDevice 输入正确的口令、点「连接设备」，等到连上并读出设备上的记录。
    @MainActor
    private func connectDevice(in app: XCUIApplication) {
        savePasscode(passcode, in: app)
        tapWhenSettled(app.buttons["weizhang.device.connect"])
        XCTAssertTrue(waitForStatus("已连接 Weizhang-C5", in: app), "假设备在一两秒内连上")
        XCTAssertTrue(item("weizhang.device.info", in: app).waitForExistence(timeout: 10))
    }

    @MainActor
    private func waitForStatus(_ text: String, in app: XCUIApplication, timeout: TimeInterval = 20) -> Bool {
        let status = item("weizhang.device.status", in: app)
        let matches = expectation(for: NSPredicate(format: "label == %@", text), evaluatedWith: status)
        return XCTWaiter().wait(for: [matches], timeout: timeout) == .completed
    }
}
