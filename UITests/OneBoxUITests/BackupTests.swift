import XCTest

/// 异地备份界面测试：夹具回放，不连真实服务器。
/// 夹具是静态回放：点了「连接」之后接口给的状态还是原来那份，所以「连接之后出现授权码」只在单元测试里验；
/// 这里用「已经在等授权码」的场景看授权码那一块长什么样、复制按钮能不能用。
final class BackupTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    // MARK: 各种状态的样子

    @MainActor
    func testHealthyLight() {
        let app = launch(.light, .standard)
        let headline = item("backup.headline", in: app)
        XCTAssertTrue(headline.waitForExistence(timeout: 12))
        XCTAssertEqual(headline.label, "运行正常")
        XCTAssertTrue(app.buttons["backup.run"].isEnabled, "配好了就能立即备份")
        XCTAssertFalse(item("backup.setupCard", in: app).exists, "配齐之后不再出现步骤清单")
        XCTAssertTrue(item("backup.history.run-20261208-0200", in: app).exists)
        XCTAssertTrue(item("backup.lastGood", in: app).label.hasPrefix("上次成功备份"))
        attachScreenshot("backup-healthy-light-standard")
        app.swipeUp()
        attachScreenshot("backup-healthy-light-scrolled")
    }

    @MainActor
    func testHealthyDark() {
        let app = launch(.dark, .standard)
        XCTAssertTrue(item("backup.headline", in: app).waitForExistence(timeout: 12))
        attachScreenshot("backup-healthy-dark-standard")
        app.swipeUp()
        attachScreenshot("backup-healthy-dark-scrolled")
    }

    @MainActor
    func testHealthyAccessibilityXL() {
        let app = launch(.light, .xl)
        XCTAssertTrue(item("backup.headline", in: app).waitForExistence(timeout: 12))
        XCTAssertTrue(app.buttons["backup.run"].exists)
        attachScreenshot("backup-healthy-light-xl")
        // 备份记录里的时间串在大字号下最容易被折断，单独看它。
        app.swipeUp()
        attachScreenshot("backup-healthy-light-xl-history")
    }

    @MainActor
    func testHistoryRowsShareOneCard() {
        let app = launch(.light, .standard)
        let first = item("backup.history.run-20261208-0200", in: app)
        let second = item("backup.history.run-20261207-1430", in: app)
        XCTAssertTrue(first.waitForExistence(timeout: 12))
        XCTAssertTrue(second.exists)
        XCTAssertLessThan(
            second.frame.minY - first.frame.maxY, 2, "备份记录是同一张卡里的几行，行间只有发丝线：\(first.frame) \(second.frame)")
        XCTAssertEqual(first.frame.minX, second.frame.minX, accuracy: 1)
        XCTAssertEqual(first.frame.width, second.frame.width, accuracy: 1)
    }

    @MainActor
    func testLoadingShowsSkeletonsInsteadOfALine() {
        let app = launch(.light, .standard, scenario: "loading")
        let loading = item("loadState.loading", in: app)
        XCTAssertTrue(loading.waitForExistence(timeout: 12))
        XCTAssertGreaterThan(loading.frame.height, 60, "加载中是几行骨架，不是一行「正在加载…」：\(loading.frame)")
        XCTAssertFalse(item("backup.headline", in: app).exists, "还没读到就没有状态")
        XCTAssertFalse(app.buttons["backup.run"].exists, "还没读到就没有可点的按钮")
        attachScreenshot("backup-loading-light-standard")
    }

    @MainActor
    func testLoadingDark() {
        let app = launch(.dark, .standard, scenario: "loading")
        XCTAssertTrue(item("loadState.loading", in: app).waitForExistence(timeout: 12))
        attachScreenshot("backup-loading-dark-standard")
    }

    @MainActor
    func testRunningDisablesTheRunButton() {
        let app = launch(.light, .standard, scenario: "running")
        let headline = item("backup.headline", in: app)
        XCTAssertTrue(headline.waitForExistence(timeout: 12))
        XCTAssertEqual(headline.label, "正在备份…")
        XCTAssertFalse(app.buttons["backup.run"].isEnabled, "正在备份时不能再点「立即备份」")
        XCTAssertFalse(item("backup.detail", in: app).label.contains("下次备份"), "正在备份时不许诺下一次")
        attachScreenshot("backup-running-light-standard")
    }

    @MainActor
    func testWarningsAreShownAboveTheStatusCard() {
        let app = launch(.light, .standard, scenario: "warnings")
        let warning = item("backup.warning", in: app)
        XCTAssertTrue(warning.waitForExistence(timeout: 12))
        XCTAssertTrue(warning.label.contains("备份间隔"), "配置警告要把原话带出来：\(warning.label)")
        attachScreenshot("backup-warnings-light-standard")
    }

    // MARK: 连接 Google Drive

    @MainActor
    func testPendingAuthorizationShowsTheDeviceCode() {
        let app = launch(.light, .standard, scenario: "unauthorized")
        XCTAssertTrue(item("backup.pending", in: app).waitForExistence(timeout: 12))
        XCTAssertEqual(item("backup.userCode", in: app).value as? String, "ABCD-EFGH", "授权码要完整显示、可被朗读")
        XCTAssertTrue(item("backup.verificationURL", in: app).exists)
        XCTAssertTrue(app.buttons["backup.openVerification"].exists, "https 的验证地址才给「打开授权页面」")
        XCTAssertTrue(app.buttons["backup.copyCode"].isEnabled)
        XCTAssertFalse(app.buttons["backup.connect"].exists, "已经有授权码在等了，不再给「连接」按钮")
        attachScreenshot("backup-unauthorized-light-standard")
    }

    @MainActor
    func testPendingAuthorizationDark() {
        let app = launch(.dark, .standard, scenario: "unauthorized")
        XCTAssertTrue(item("backup.pending", in: app).waitForExistence(timeout: 12))
        attachScreenshot("backup-unauthorized-dark-standard")
    }

    @MainActor
    func testPendingAuthorizationAccessibilityXL() {
        let app = launch(.light, .xl, scenario: "unauthorized")
        XCTAssertTrue(item("backup.pending", in: app).waitForExistence(timeout: 12))
        XCTAssertTrue(app.buttons["backup.copyCode"].exists)
        attachScreenshot("backup-unauthorized-light-xl")
        // 授权码用最大的等宽字，放大到无障碍字号时最容易放不下，把它拖到屏幕中间单独看。
        let code = item("backup.userCode", in: app)
        for _ in 0..<6 where !code.isHittable || code.frame.minY > 500 { scrollUp(app, by: 0.25) }
        XCTAssertLessThan(code.frame.height, 120, "授权码要保持一行，不能拦腰折成几行：\(code.frame)")
        attachScreenshot("backup-unauthorized-light-xl-code")
    }

    @MainActor
    func testCopyingTheCodeShowsAToast() {
        let app = launch(.light, .standard, scenario: "unauthorized")
        let copy = app.buttons["backup.copyCode"]
        XCTAssertTrue(copy.waitForExistence(timeout: 12))
        tapWhenSettled(copy)
        XCTAssertTrue(waitForToast("success", containing: "已复制授权码", in: app))
        attachScreenshot("backup-copy-code-toast-light-standard")
    }

    @MainActor
    func testUnconnectedOffersTheConnectButton() {
        let app = launch(.light, .standard, scenario: "unconnected")
        let connect = app.buttons["backup.connect"]
        XCTAssertTrue(connect.waitForExistence(timeout: 12))
        XCTAssertTrue(connect.isEnabled, "客户端配好了就能连接")
        XCTAssertFalse(app.buttons["backup.run"].isEnabled, "没连上之前不能备份")
        XCTAssertFalse(app.buttons["backup.disconnect"].exists, "没连上也没失效，不需要「断开连接」")
        attachScreenshot("backup-unconnected-light-standard")

        tapWhenSettled(connect)
        XCTAssertFalse(item("toast.error", in: app).waitForExistence(timeout: 3), "夹具里授权接口是通的，不该报错")
        XCTAssertTrue(app.buttons["backup.connect"].waitForExistence(timeout: 5), "操作结束后按钮要回来")
    }

    @MainActor
    func testUnconfiguredExplainsWhatIsMissing() {
        let app = launch(.light, .standard, scenario: "unconfigured")
        let clientStep = app.staticTexts["填写 Google 客户端，未完成"]
        XCTAssertTrue(clientStep.waitForExistence(timeout: 12), "第一步要朗读成「未完成」")
        XCTAssertTrue(app.staticTexts["设置备份口令，未完成"].exists)
        XCTAssertTrue(app.staticTexts["连接 Google Drive，未完成"].exists)
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "到「系统管理」的「异地备份」里填写客户端 ID"))
                .firstMatch.exists, "要说清楚去哪里配")
        XCTAssertFalse(app.buttons["backup.connect"].isEnabled, "客户端没填，不能连接")
        XCTAssertEqual(item("backup.headline", in: app).label, "还没配置完")
        let client = item("backup.step.client", in: app)
        let passphrase = item("backup.step.passphrase", in: app)
        XCTAssertLessThan(
            passphrase.frame.minY - client.frame.maxY, 2, "三步是同一张卡里的几行，行间只有发丝线：\(client.frame) \(passphrase.frame)")
        attachScreenshot("backup-unconfigured-light-standard")
    }

    @MainActor
    func testUnconfiguredAccessibilityXL() {
        let app = launch(.light, .xl, scenario: "unconfigured")
        XCTAssertTrue(item("backup.setupCard", in: app).waitForExistence(timeout: 12))
        attachScreenshot("backup-unconfigured-light-xl")
    }

    @MainActor
    func testRevokedExplainsAndOffersReconnect() {
        let app = launch(.light, .standard, scenario: "revoked")
        XCTAssertTrue(item("backup.authInvalid", in: app).waitForExistence(timeout: 12))
        XCTAssertEqual(item("backup.headline", in: app).label, "Google 授权已失效")
        XCTAssertEqual(app.buttons["backup.connect"].label, "重新连接 Google Drive")
        XCTAssertTrue(app.buttons["backup.disconnect"].exists, "令牌失效了也要能放手")
        attachScreenshot("backup-revoked-light-standard")
    }

    @MainActor
    func testRevokedDark() {
        let app = launch(.dark, .standard, scenario: "revoked")
        XCTAssertTrue(item("backup.authInvalid", in: app).waitForExistence(timeout: 12))
        attachScreenshot("backup-revoked-dark-standard")
    }

    // MARK: 立即备份与断开

    @MainActor
    func testRunNowStartsABackup() {
        let app = launch(.light, .standard)
        let run = app.buttons["backup.run"]
        XCTAssertTrue(run.waitForExistence(timeout: 12))
        tapWhenSettled(run)
        XCTAssertTrue(waitForToast("success", containing: "已开始备份", in: app), "发起成功要有提示")
        attachScreenshot("backup-run-toast-light-standard")
    }

    @MainActor
    func testRunRefusalShowsTheServersWords() {
        let app = launch(.light, .standard, scenario: "run-busy")
        let run = app.buttons["backup.run"]
        XCTAssertTrue(run.waitForExistence(timeout: 12))
        tapWhenSettled(run)
        XCTAssertTrue(waitForToast("error", containing: "已经有一次备份在进行", in: app), "被拒绝时要把服务器的原话说出来")
        XCTAssertFalse(item("toast.success", in: app).exists, "被拒绝了不能同时说成功")
        attachScreenshot("backup-run-refused-light-standard")
    }

    @MainActor
    func testDisconnectAsksFirstAndCancelChangesNothing() {
        let app = launch(.light, .standard)
        let disconnect = app.buttons["backup.disconnect"]
        XCTAssertTrue(disconnect.waitForExistence(timeout: 12))
        tapWhenSettled(disconnect)

        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5), "断开前要有确认")
        XCTAssertTrue(alert.staticTexts["断开 Google Drive？"].exists)
        XCTAssertTrue(
            alert.staticTexts["断开后备份会停止，要重新连接 Google Drive 才能继续。网盘里已有的备份不受影响。"].exists,
            "确认框要写明后果")
        attachScreenshot("backup-disconnect-confirm-light-standard")
        alert.buttons["取消"].tap()

        XCTAssertTrue(waitForDisappearance(of: alert), "点了取消，确认框要收起")
        XCTAssertFalse(item("toast.success", in: app).waitForExistence(timeout: 2), "取消了就不该断开、不该有成功提示")
        XCTAssertTrue(app.buttons["backup.disconnect"].exists)
    }

    @MainActor
    func testDisconnectConfirmedShowsAToast() {
        let app = launch(.light, .standard)
        let disconnect = app.buttons["backup.disconnect"]
        XCTAssertTrue(disconnect.waitForExistence(timeout: 12))
        tapWhenSettled(disconnect)

        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["断开连接"].tap()

        XCTAssertTrue(waitForToast("success", containing: "已断开 Google Drive", in: app), "断开成功要有提示")
    }

    // MARK: 读取失败

    @MainActor
    func testLoadFailureOffersRetry() {
        let app = launch(.light, .standard, scenario: "error")
        XCTAssertTrue(app.staticTexts["无法加载备份的状态"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts["备份服务暂时读不出状态"].exists, "服务器的原话要带出来")
        let retry = app.buttons["重试"]
        XCTAssertTrue(retry.exists)
        attachScreenshot("backup-error-light-standard")

        retry.tap()
        XCTAssertTrue(app.staticTexts["无法加载备份的状态"].waitForExistence(timeout: 10), "夹具里仍然失败，应当还是失败态")
    }

    @MainActor
    func testLoadFailureDark() {
        let app = launch(.dark, .standard, scenario: "error")
        XCTAssertTrue(app.staticTexts["无法加载备份的状态"].waitForExistence(timeout: 12))
        attachScreenshot("backup-error-dark-standard")
    }

    // MARK: 辅助

    @MainActor
    private func launch(
        _ appearance: FixtureAppearance, _ size: FixtureTextSize, scenario: String? = nil
    ) -> XCUIApplication {
        launchTool("backup", appearance, size, scenario: scenario)
    }

    @MainActor
    private func item(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
    }

    /// scrollUp 把页面往上拖一小段（`fraction` 是屏幕高度的比例）：`swipeUp()` 一次走一整屏，想把某一块停在屏幕中间就不好控制。
    @MainActor
    private func scrollUp(_ app: XCUIApplication, by fraction: CGFloat) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8 - fraction))
        start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
    }
}
