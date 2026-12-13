import XCTest

/// 连接与登录的界面测试：用夹具模式（不碰真实钥匙串、不连任何服务器）把「敲门 → 登录 → 外壳」走通，
/// 再看各种失败与空状态。口令、邮箱、验证码都是明显的假值，与 `Fixtures/routes.json` 里的约定一致。
/// 截图是给人看的（`node scripts/ios.mjs screenshots`），断言只守「元素在、点得动、状态对」。
final class AuthFlowTests: XCTestCase {
    private enum Appearance: String {
        case light
        case dark
    }

    private enum TextSize: String {
        case standard
        case xl

        var category: String? {
            self == .xl ? "UICTContentSizeCategoryAccessibilityXL" : nil
        }
    }

    /// 夹具服务器认的假口令；链接里只有它是对的，`wrongLink` 里的是另一个 24 位的假值。
    private let secret = "FixtureSecret_0000000001"
    private let link = "https://box.example.test/FixtureSecret_0000000001"
    private let wrongLink = "https://box.example.test/WrongSecret_000000000002"
    private let email = "me@example.test"
    private let memberEmail = "member@example.test"

    override func setUp() {
        continueAfterFailure = false
    }

    // MARK: 连接界面

    @MainActor
    func testColdLaunchShowsTheConnectScreen() {
        let app = launch(.light, .standard)
        XCTAssertTrue(app.staticTexts["connect.title"].waitForExistence(timeout: 10), "没有任何凭据的冷启动应当停在连接界面")
        XCTAssertEqual(app.staticTexts["connect.title"].label, "连接 OneBox")
        XCTAssertTrue(app.textFields["connect.link"].exists, "默认是粘贴敲门链接")
        XCTAssertTrue(app.buttons["connect.paste"].exists, "链接框里有「粘贴」")
        XCTAssertTrue(app.buttons["connect.submit"].exists)
        assertNoMaskedFields(app)
        attachSettled("connect-light-standard")
    }

    @MainActor
    func testConnectScreenDark() {
        let app = launch(.dark, .standard)
        XCTAssertTrue(app.staticTexts["connect.title"].waitForExistence(timeout: 10))
        attachSettled("connect-dark-standard")
    }

    @MainActor
    func testConnectScreenLargestText() {
        let app = launch(.light, .xl)
        XCTAssertTrue(app.staticTexts["connect.title"].waitForExistence(timeout: 10))
        let submit = app.buttons["connect.submit"]
        XCTAssertTrue(submit.exists)
        attachSettled("connect-light-xl")
        // 最大字号一屏放不下：往上翻之后「连接」应当点得到。
        for _ in 0..<4 where !submit.isHittable { scrollUp(app) }
        XCTAssertTrue(submit.isHittable, "最大字号下翻一翻，「连接」应当点得到")
    }

    @MainActor
    func testMalformedLinkIsCaughtBeforeAnyRequest() {
        let app = launch(.light, .standard)
        type("abc", into: app.textFields["connect.link"])
        tapWhenSettled(app.buttons["connect.submit"])

        let error = app.staticTexts["connect.link.error"]
        XCTAssertTrue(error.waitForExistence(timeout: 5), "格式不对应当就地提示")
        XCTAssertEqual(error.label, "这不是有效的敲门链接，应当形如 https://你的域名/口令")
        XCTAssertTrue(app.staticTexts["connect.title"].exists, "不该离开连接界面")
        attachSettled("connect-badlink-light-standard")
    }

    @MainActor
    func testWrongSecretKeepsTheInputAndSaysSo() {
        let app = launch(.light, .standard)
        let field = app.textFields["connect.link"]
        type(wrongLink, into: field)
        tapWhenSettled(app.buttons["connect.submit"])

        let notice = app.staticTexts["口令不对或已更换，请重新粘贴最新的敲门链接"]
        XCTAssertTrue(notice.waitForExistence(timeout: 5), "服务器不认口令应当说口令不对或已更换")
        XCTAssertEqual(field.value as? String, wrongLink, "失败时输入要留着，方便改")
        XCTAssertFalse(app.staticTexts["login.title"].exists, "没敲开门就不该进登录")
        attachSettled("connect-rejected-light-standard")

        // 一开始改，上一次失败的话就该撤掉。
        field.tap()
        field.typeText("x")
        waitUntilGone(notice, "重新输入之后，上一次失败的提示应当撤掉")
    }

    @MainActor
    func testManualModeShowsTheValuesAndConnects() {
        let app = launch(.light, .standard)
        XCTAssertTrue(app.buttons["connect.mode"].waitForExistence(timeout: 10))
        tapWhenSettled(app.buttons["connect.mode"])

        let server = app.textFields["connect.server"]
        let secretField = app.textFields["connect.secret"]
        XCTAssertTrue(server.waitForExistence(timeout: 5), "手动模式应当有服务器地址框")
        XCTAssertTrue(secretField.exists, "手动模式应当有口令框")
        XCTAssertFalse(app.textFields["connect.link"].exists, "链接框应当收起")
        XCTAssertEqual(
            app.staticTexts["connect.message"].label, "填写你的 OneBox 服务器地址，和管理员发给你的口令。", "手填时说明也要跟着换，不能还叫人粘贴链接")
        type("https://box.example.test", into: server)
        type(secret, into: secretField)
        XCTAssertEqual(secretField.value as? String, secret, "口令直接显示，不遮成圆点（红线 13）")
        assertNoMaskedFields(app)
        attachSettled("connect-manual-light-standard")

        tapWhenSettled(app.buttons["connect.submit"])
        XCTAssertTrue(app.staticTexts["login.title"].waitForExistence(timeout: 10), "手填也该敲开门进登录")
    }

    @MainActor
    func testManualModeValidatesBeforeAnyRequest() {
        let app = launch(.light, .standard)
        XCTAssertTrue(app.buttons["connect.mode"].waitForExistence(timeout: 10))
        tapWhenSettled(app.buttons["connect.mode"])
        XCTAssertTrue(app.textFields["connect.server"].waitForExistence(timeout: 5))
        tapWhenSettled(app.buttons["connect.submit"])

        XCTAssertEqual(app.staticTexts["connect.server.error"].label, "请先填写服务器地址")
        XCTAssertEqual(app.staticTexts["connect.secret.error"].label, "请先填写口令")
        XCTAssertFalse(app.staticTexts["login.title"].exists)
    }

    // MARK: 登录界面

    @MainActor
    func testConnectingLeadsToLoginAndNeverEchoesTheSecret() {
        let app = launch(.light, .standard)
        connect(app)

        let host = app.descendants(matching: .any)["login.host"]
        XCTAssertTrue(host.waitForExistence(timeout: 5))
        XCTAssertEqual(host.label, "box.example.test", "登录界面只显示服务器的主机名")
        XCTAssertFalse(app.textFields["connect.link"].exists, "连接成功后链接框不该还在")
        let leaks = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", "FixtureSecret", "FixtureSecret"))
        XCTAssertEqual(leaks.count, 0, "口令不该出现在登录界面上的任何地方")
        assertNoMaskedFields(app)
        attachSettled("login-light-standard")
    }

    @MainActor
    func testLoginScreenDark() {
        let app = launch(.dark, .standard)
        connect(app)
        XCTAssertTrue(app.staticTexts["login.title"].waitForExistence(timeout: 5))
        attachSettled("login-dark-standard")
    }

    @MainActor
    func testLoginScreenLargestText() {
        let app = launch(.light, .xl)
        connect(app)
        XCTAssertTrue(app.staticTexts["login.title"].waitForExistence(timeout: 5))
        attachSettled("login-light-xl")
        let submit = app.buttons["login.submit"]
        for _ in 0..<4 where !submit.isHittable { scrollUp(app) }
        XCTAssertTrue(submit.isHittable, "最大字号下翻一翻，「登录」应当点得到")
    }

    @MainActor
    func testAskingForACodeShowsTheCooldownAndTheHint() {
        let app = launch(.light, .standard)
        connect(app)
        type(email, into: app.textFields["login.email"])
        let send = app.buttons["login.send"]
        XCTAssertEqual(send.label, "发送验证码")
        tapWhenSettled(send)

        waitUntil(send, "label CONTAINS '秒后重发'", "要过验证码之后，按钮应当进入冷却倒计时")
        XCTAssertFalse(send.isEnabled, "冷却中不能再要")
        let hint = app.staticTexts["login.code.hint"]
        XCTAssertTrue(hint.waitForExistence(timeout: 5), "要过之后，验证码框下面应当有提示")
        XCTAssertEqual(hint.label, "若这个邮箱有权访问，验证码已发出，5 分钟内有效。")
        attachSettled("login-sent-light-standard")
    }

    @MainActor
    func testEmailWithoutAtSignGetsTheServersOwnWords() {
        let app = launch(.light, .standard)
        connect(app)
        type("not-an-email", into: app.textFields["login.email"])
        tapWhenSettled(app.buttons["login.send"])

        let error = app.staticTexts["login.email.error"]
        XCTAssertTrue(error.waitForExistence(timeout: 5), "格式不对的邮箱，服务器会拒绝，话要原样挂在邮箱框上")
        XCTAssertEqual(error.label, "请输入有效的邮箱地址")
        XCTAssertEqual(app.buttons["login.send"].label, "发送验证码", "没要成，不该进冷却")
    }

    @MainActor
    func testWrongCodeSaysSoAndTheRightOneSignsIn() {
        let app = launch(.light, .standard)
        connect(app)
        type(email, into: app.textFields["login.email"])
        tapWhenSettled(app.buttons["login.send"])
        let code = app.textFields["login.code"]
        type("000000", into: code)
        tapWhenSettled(app.buttons["login.submit"])

        let error = app.staticTexts["login.code.error"]
        XCTAssertTrue(error.waitForExistence(timeout: 5), "验证码不对应当就地提示")
        XCTAssertEqual(error.label, "验证码不正确或已过期")
        XCTAssertTrue(app.staticTexts["login.title"].exists, "没登录成功就不该离开登录界面")
        attachSettled("login-wrongcode-light-standard")

        // 验证码只留 6 位数字：先删掉再输；一开始改，错误就撤掉。
        code.tap()
        code.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 6))
        waitUntilGone(error, "重新输入验证码之后，上一次的错误应当撤掉")
        code.typeText("123456")
        tapWhenSettled(app.buttons["login.submit"])

        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 10), "验证码对了应当进入外壳")
        XCTAssertFalse(app.staticTexts["login.title"].exists)
        attachSettled("signedin-light-standard")
    }

    @MainActor
    func testCodeFieldKeepsAtMostSixDigits() {
        let app = launch(.light, .standard)
        connect(app)
        let code = app.textFields["login.code"]
        // 只输数字：数字键盘在没接硬件键盘时打不出字母，字母与横线的过滤由模型的单元测试守着。
        type("1234567890", into: code)
        // 多出来的几位在输入停下之后才被收回去，所以先等；再停一会儿，确认收回去之后没有再多出字符
        // （输入框在一串按键中间被改写时，随后的按键会漏掉，显示的是 123456890 这样的东西，并且一直留着）。
        waitUntil(code, "value == '123456'", "验证码最多 6 位：多输的几位应当被收回去")
        Thread.sleep(forTimeInterval: 0.5)
        XCTAssertEqual(code.value as? String, "123456", "收回去之后不该再多出字符")
    }

    @MainActor
    func testSwitchingServerAsksFirstAndThenForgetsIt() {
        let app = launch(.light, .standard)
        connect(app)
        let alert = app.alerts["换一台服务器？"]

        tapWhenSettled(app.buttons["login.switch"])
        XCTAssertTrue(alert.waitForExistence(timeout: 5), "换服务器要先确认：它会忘掉这台服务器的口令")
        attachSettled("login-switch-alert-light-standard")
        alert.buttons["取消"].tap()
        waitUntilGone(alert, "取消应当收起确认")
        XCTAssertTrue(app.staticTexts["login.title"].exists, "取消之后仍在登录界面")

        tapWhenSettled(app.buttons["login.switch"])
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["换服务器"].tap()
        XCTAssertTrue(app.staticTexts["connect.title"].waitForExistence(timeout: 5), "确认之后应当回到连接界面")
        XCTAssertNotEqual(app.textFields["connect.link"].value as? String, link, "上一次的链接不该留在输入框里")
    }

    // MARK: 退出、连不上、没有授权

    @MainActor
    func testSignedInLaunchSkipsConnectAndLogin() {
        let app = launch(.light, .standard, signedIn: true)
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 10), "带着会话启动应当直接进外壳")
        XCTAssertFalse(app.staticTexts["connect.title"].exists)
        XCTAssertFalse(app.staticTexts["login.title"].exists)
    }

    @MainActor
    func testSignedInLaunchCanOpenAToolDirectly() {
        let app = launch(.light, .standard, signedIn: true, openTool: "files")
        XCTAssertTrue(app.descendants(matching: .any)["tool.files.root"].waitForExistence(timeout: 12), "指定了应用就应当直接进它")
        XCTAssertTrue(app.navigationBars["文件管理"].exists, "导航标题是应用名")
    }

    @MainActor
    func testSecretChangedOnTheServerSendsYouBackToConnectWithTheReason() {
        let app = launch(.light, .standard, scenario: "gate-rejected", signedIn: true)
        XCTAssertTrue(app.staticTexts["connect.title"].waitForExistence(timeout: 10), "口令被服务器拒绝，应当回到连接界面")
        XCTAssertTrue(
            app.staticTexts["口令不对或已更换，请重新粘贴最新的敲门链接"].exists, "一回来就要说明原因，不能让人猜")
        XCTAssertFalse(app.staticTexts["login.title"].exists)
        attachSettled("connect-expired-light-standard")
    }

    @MainActor
    func testSigningOutFromMoreReturnsToLogin() {
        let app = launch(.light, .standard, signedIn: true)
        let more = app.tabBars.buttons["更多"]
        XCTAssertTrue(more.waitForExistence(timeout: 10))
        more.tap()
        let logout = app.buttons["more.logout"]
        XCTAssertTrue(logout.waitForExistence(timeout: 5))
        logout.tap()
        confirmLogout(in: app)

        XCTAssertTrue(app.staticTexts["login.title"].waitForExistence(timeout: 10), "退出之后应当回到登录界面")
        XCTAssertTrue(app.descendants(matching: .any)["login.host"].exists, "服务器还记着，不用重新敲门")
        XCTAssertFalse(app.tabBars.firstMatch.exists)
    }

    @MainActor
    func testUnreachableShowsTheFullScreenNoticeWithRetryAndKnockAgain() {
        let app = launch(.light, .standard, scenario: "unreachable", signedIn: true)
        let title = app.staticTexts["unreachable.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 10), "服务器连不上时应当是整屏提示")
        XCTAssertEqual(title.label, "连不上服务器")
        XCTAssertEqual(app.staticTexts["unreachable.message"].label, "请求超时，请稍后重试")
        XCTAssertEqual(app.descendants(matching: .any)["unreachable.host"].label, "box.example.test")
        attachSettled("unreachable-light-standard")

        tapWhenSettled(app.buttons["unreachable.retry"])
        XCTAssertTrue(title.waitForExistence(timeout: 10), "重试后仍然连不上，提示应当还在，不能卡在转圈")
        XCTAssertTrue(app.buttons["unreachable.retry"].waitForExistence(timeout: 10))

        tapWhenSettled(app.buttons["unreachable.knock"])
        XCTAssertTrue(app.staticTexts["connect.title"].waitForExistence(timeout: 5), "重新敲门应当去连接界面")
    }

    @MainActor
    func testUnreachableDark() {
        let app = launch(.dark, .standard, scenario: "unreachable", signedIn: true)
        XCTAssertTrue(app.staticTexts["unreachable.title"].waitForExistence(timeout: 10))
        attachSettled("unreachable-dark-standard")
    }

    @MainActor
    func testMemberWithoutAppsGetsTheEmptyStateAfterLoggingIn() {
        let app = launch(.light, .standard, scenario: "noapps")
        connect(app)
        type(memberEmail, into: app.textFields["login.email"])
        tapWhenSettled(app.buttons["login.send"])
        type("123456", into: app.textFields["login.code"])
        tapWhenSettled(app.buttons["login.submit"])

        let empty = app.staticTexts["还没有给你开通任何应用，请联系管理员。"]
        XCTAssertTrue(empty.waitForExistence(timeout: 10), "没有任何授权的成员应当看到说明，而不是空白页")
        XCTAssertEqual(app.tabBars.firstMatch.buttons.count, 1, "没有应用时，标签栏只剩「更多」")
        XCTAssertTrue(app.navigationBars["更多"].exists)
        attachSettled("noapps-light-standard")

        tapWhenSettled(app.buttons["more.logout"])
        confirmLogout(in: app)
        XCTAssertTrue(app.staticTexts["login.title"].waitForExistence(timeout: 10), "空状态里也能退出登录")
    }

    @MainActor
    func testMemberWithoutAppsEmptyStateDark() {
        let app = launch(.dark, .standard, scenario: "noapps", signedIn: true)
        XCTAssertTrue(app.staticTexts["还没有给你开通任何应用，请联系管理员。"].waitForExistence(timeout: 10))
        attachSettled("noapps-dark-standard")
    }

    // MARK: 辅助

    @MainActor
    private func launch(
        _ appearance: Appearance, _ size: TextSize, scenario: String? = nil, signedIn: Bool = false,
        openTool: String? = nil
    ) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-OneBoxFixtureMode", "YES", "-OneBoxColorScheme", appearance.rawValue]
        if signedIn { app.launchArguments += ["-OneBoxSignedIn", "YES"] }
        if let openTool { app.launchArguments += ["-OneBoxOpenTool", openTool] }
        if let category = size.category { app.launchArguments += ["-UIPreferredContentSizeCategoryName", category] }
        if let scenario { app.launchArguments += ["-OneBoxFixtureScenario", scenario] }
        app.launch()
        return app
    }

    /// confirmLogout 点掉退出登录前的确认：alert 的标题与确认按钮都叫「退出登录」，限定在 alert 里找，才不会点到列表里的同名一行。
    @MainActor
    private func confirmLogout(in app: XCUIApplication) {
        let alert = app.alerts["退出登录"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5), "退出登录之前要再问一次")
        alert.buttons["退出登录"].tap()
    }

    /// connect 在连接界面粘贴（输入）正确的链接并连接，等到登录界面出现。
    @MainActor
    private func connect(_ app: XCUIApplication) {
        type(link, into: app.textFields["connect.link"])
        tapWhenSettled(app.buttons["connect.submit"])
        XCTAssertTrue(app.staticTexts["login.title"].waitForExistence(timeout: 10), "正确的链接应当敲开门、进入登录")
    }

    @MainActor
    private func type(_ text: String, into field: XCUIElement) {
        XCTAssertTrue(field.waitForExistence(timeout: 10), "要输入的框得先出现：\(field)")
        field.tap()
        field.typeText(text)
    }

    /// attachSettled 等键盘与内容的动画走完再截图：刚输入完的那一瞬，键盘还在升起、内容还在滑，截到的是半途的样子。
    @MainActor
    private func attachSettled(_ name: String) {
        Thread.sleep(forTimeInterval: 0.7)
        attachScreenshot(name)
    }

    /// scrollUp 把内容往上推：从最左边的留白拖，免得在输入框上拖成移动光标。
    @MainActor
    private func scrollUp(_ app: XCUIApplication) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.8))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.3))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.4)
    }

    /// assertNoMaskedFields 守根目录红线 13：任何界面上都不该有遮成圆点的输入框。
    @MainActor
    private func assertNoMaskedFields(_ app: XCUIApplication) {
        XCTAssertEqual(app.secureTextFields.count, 0, "不能有遮成圆点的输入框")
    }
}
