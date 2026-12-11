import XCTest

/// 币安界面测试（行情与状态）：夹具回放，不连真实服务器，更不会下单。
/// 夹具（`Fixtures/binance/`）里的数字都是编的：默认是一多一空（多头 1.5 张赚 10.71 美元，空头 0.8 张亏 3.47 美元）；
/// `flat` 空仓，`pending-order` 多头只有一张开仓单、空头有持仓又挂着一张核实中的加仓单，`unmanaged` 是别处开的持仓，
/// `stale` 数据中断，`problem` 云服务说不能下单，`cloud-unreachable`、`not-configured`、`cloud-outdated`、`degraded` 是线上的几种问题，
/// `state-error` 是 OneBox 自己读失败。
final class BinanceTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    // MARK: 默认夹具

    @MainActor
    func testDefaultLight() {
        let app = launch(.light, .standard)
        XCTAssertTrue(item("binance.market.last", in: app).waitForExistence(timeout: 12))
        XCTAssertEqual(item("binance.market.symbol", in: app).label, "QQQUSDT")
        XCTAssertEqual(item("binance.market.contract", in: app).label, "永续合约 · 双向持仓 · 全仓 5 倍")
        XCTAssertEqual(item("binance.market.last", in: app).label, "612.34")
        XCTAssertEqual(item("binance.market.account", in: app).label, "账户余额 1,250.50 美元，可用 980.25 美元")
        XCTAssertFalse(item("binance.market.stale", in: app).exists)
        for banner in ["binance.problem", "binance.link", "binance.failure"] {
            XCTAssertFalse(item("\(banner).title", in: app).exists, "一切正常，没有「\(banner)」横幅")
        }

        XCTAssertEqual(item("binance.side.long.title", in: app).label, "多头持仓")
        XCTAssertEqual(item("binance.side.long.pnl", in: app).label, "+$10.71")
        XCTAssertEqual(item("binance.side.short.title", in: app).label, "空头持仓")
        XCTAssertEqual(item("binance.side.short.pnl", in: app).label, "-$3.47")
        XCTAssertEqual(sideOrder(in: app), ["long", "short"], "多头在前")
        XCTAssertEqual(item("binance.side.long.details.toggle", in: app).value as? String, "已折叠")
        attachScreenshot("binance-default-light-standard")

        reveal(item("binance.side.short.title", in: app), in: app)
        attachScreenshot("binance-default-light-standard-short")
    }

    @MainActor
    func testGaugesSayHowFarThePositionsHaveGone() {
        let app = launch(.light, .standard)
        let long = item("binance.side.long.gauge", in: app)
        XCTAssertTrue(long.waitForExistence(timeout: 12))
        XCTAssertEqual(long.label, "盈亏进度")
        XCTAssertEqual(long.value as? String, "盈利 10.71 美元，已到止盈目标 15.00 美元的 71%")
        let short = item("binance.side.short.gauge", in: app)
        reveal(short, in: app)
        XCTAssertEqual(short.value as? String, "亏损 3.47 美元，已到占用保证金（97.28 美元）的 4%")
    }

    @MainActor
    func testDefaultDark() {
        let app = launch(.dark, .standard)
        XCTAssertTrue(item("binance.market.last", in: app).waitForExistence(timeout: 12))
        attachScreenshot("binance-default-dark-standard")
    }

    @MainActor
    func testDefaultAccessibilityXL() {
        let app = launch(.light, .xl)
        XCTAssertTrue(item("binance.market.last", in: app).waitForExistence(timeout: 12))
        XCTAssertEqual(item("binance.market.last", in: app).label, "612.34", "大字号下价格仍在一行里写完")
        attachScreenshot("binance-default-light-xl")
        app.swipeUp()
        attachScreenshot("binance-default-light-xl-scrolled")
    }

    // MARK: 详情

    @MainActor
    func testDetailsOpenToTheFourFigures() {
        let app = launch(.light, .standard)
        let toggle = item("binance.side.long.details.toggle", in: app)
        reveal(toggle, in: app)
        toggle.tap()
        XCTAssertEqual(toggle.value as? String, "已展开")
        expectField("entry", of: "long", "持仓均价", "605.20", in: app)
        expectField("mark", of: "long", "当前价", "612.34", in: app)
        expectField("qty", of: "long", "数量", "1.5 张", in: app)
        expectField("liquidation", of: "long", "强平价", "520.15", in: app)
        XCTAssertFalse(item("binance.side.long.details.unmanaged", in: app).exists, "OneBox 开的持仓没有「不是 OneBox 开的」那句")
        attachScreenshot("binance-details-light-standard")
        toggle.tap()
        waitUntilGone(item("binance.side.long.details.entry", in: app), "收起后详情不在视图里")
    }

    @MainActor
    func testDetailsInDarkAndLarge() {
        let dark = launch(.dark, .standard)
        let toggle = item("binance.side.short.details.toggle", in: dark)
        reveal(toggle, in: dark)
        toggle.tap()
        expectField("liquidation", of: "short", "强平价", "1,203.40", in: dark)
        attachScreenshot("binance-details-dark-standard")
        dark.terminate()

        let large = launch(.light, .xl)
        let largeToggle = item("binance.side.long.details.toggle", in: large)
        reveal(largeToggle, in: large)
        largeToggle.tap()
        XCTAssertTrue(item("binance.side.long.details.qty", in: large).waitForExistence(timeout: 5))
        attachScreenshot("binance-details-light-xl")
    }

    // MARK: 最近的事件

    @MainActor
    func testEventsListNewestFirstWithTheTimeOfDay() {
        let app = launch(.light, .standard)
        let toggle = item("binance.events.toggle", in: app)
        reveal(toggle, in: app)
        XCTAssertEqual(toggle.value as? String, "已折叠")
        toggle.tap()

        let first = item("binance.event.0", in: app)
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertTrue(first.label.hasSuffix("已挂出多头止盈单，价格 615.20"), "新的在前：\(first.label)")
        XCTAssertNotNil(
            first.label.range(of: #"^\d{2}:\d{2}:\d{2}"#, options: .regularExpression), "前面是时分秒：\(first.label)")
        XCTAssertTrue(item("binance.event.1", in: app).label.hasSuffix("多头加仓单已全部成交，数量 0.5 张"))
        XCTAssertTrue(item("binance.event.2", in: app).label.hasSuffix("已挂出空头止盈单，价格 598.00"))
        // 展开后三行在标签栏之下，截图前往上推一屏，才看得见它们。
        app.swipeUp()
        attachScreenshot("binance-events-light-standard")
    }

    // MARK: 空仓

    @MainActor
    func testFlatHasNoPositionsAndNoEvents() {
        let app = launch(.light, .standard, scenario: "flat")
        XCTAssertTrue(item("binance.side.long.title", in: app).waitForExistence(timeout: 12))
        XCTAssertEqual(item("binance.side.long.title", in: app).label, "多头开仓")
        XCTAssertEqual(item("binance.side.short.title", in: app).label, "空头开仓")
        XCTAssertFalse(item("binance.side.long.pnl", in: app).exists)
        XCTAssertFalse(item("binance.side.long.details.toggle", in: app).exists)
        XCTAssertFalse(item("binance.events.toggle", in: app).exists, "没有事件就没有这一节，云服务给的是 null 也一样")
        XCTAssertEqual(item("binance.market.last", in: app).label, "612.34")
        attachScreenshot("binance-flat-light-standard")
    }

    // MARK: 挂单

    @MainActor
    func testPendingOrdersShowTheQueuedEntries() {
        let app = launch(.light, .standard, scenario: "pending-order")
        XCTAssertTrue(item("binance.side.long.title", in: app).waitForExistence(timeout: 12))
        XCTAssertEqual(sideOrder(in: app), ["short", "long"], "空头有持仓而多头只有挂单：手上有仓位的先出现")
        XCTAssertEqual(item("binance.side.long.title", in: app).label, "多头挂单中")
        XCTAssertEqual(item("binance.side.long.entry.line", in: app).label, "做多 1 张，挂在 611.90，已成交 0.3 / 1，已挂 12 秒。")
        XCTAssertEqual(
            item("binance.side.long.entry.note", in: app).label,
            "挂单只在盘口排队等成交，成交之后云服务会立刻挂上止盈单；撤销只影响这张没成交的单，另一个方向不受影响。")
        XCTAssertFalse(item("binance.side.long.entry.verifying", in: app).exists, "多头的单在正常排队，不是核实中")
        attachScreenshot("binance-pending-light-standard")

        // 空头持仓上挂着加仓单：折叠起来之后也要露出一句。
        let note = item("binance.side.short.entryNote", in: app)
        reveal(note, in: app)
        XCTAssertEqual(note.label, "加仓单还没成交完：已成交 0 / 0.5，展开「详情与加仓」可以查看和撤销。")
        let toggle = item("binance.side.short.details.toggle", in: app)
        reveal(toggle, in: app)
        toggle.tap()
        XCTAssertEqual(
            item("binance.side.short.entry.line", in: app).label, "做空 0.5 张，挂在 612.80，已成交 0 / 0.5，已挂 47 秒。")
        XCTAssertEqual(
            item("binance.side.short.entry.verifying", in: app).label, "币安没有明确回应这张单，云服务正在向它核实结果；核实清楚之前不能下新单。")
        attachScreenshot("binance-pending-light-standard-details")
    }

    @MainActor
    func testPendingOrdersInDarkAndLarge() {
        let dark = launch(.dark, .standard, scenario: "pending-order")
        XCTAssertTrue(item("binance.side.long.entry.line", in: dark).waitForExistence(timeout: 12))
        attachScreenshot("binance-pending-dark-standard")
        dark.terminate()

        let large = launch(.light, .xl, scenario: "pending-order")
        XCTAssertTrue(item("binance.side.long.entry.line", in: large).waitForExistence(timeout: 12))
        attachScreenshot("binance-pending-light-xl")
    }

    // MARK: 不是 OneBox 开的持仓

    @MainActor
    func testUnmanagedPositionsExplainThemselves() {
        let app = launch(.light, .standard, scenario: "unmanaged")
        let toggle = item("binance.side.long.details.toggle", in: app)
        reveal(toggle, in: app)
        toggle.tap()
        XCTAssertEqual(
            item("binance.side.long.details.unmanaged", in: app).label, "这个持仓不是 OneBox 开的，云服务不会替它挂止盈单。")
        expectField("liquidation", of: "long", "强平价", "—", in: app)
        XCTAssertFalse(
            item("binance.side.long.details.liquidation", in: app).label.contains("0.00"), "币安没给强平价：写破折号，不写 0.00")
        XCTAssertFalse(item("binance.side.long.gauge", in: app).exists, "没有止盈目标，没有进度条")
        let reason = item("binance.side.long.unmanagedReason", in: app)
        reveal(reason, in: app)
        XCTAssertEqual(
            reason.label, "账户里有一个不是 OneBox 开的多头仓位：云服务不会替它挂止盈单，请先在币安 App 里处理掉")
        attachScreenshot("binance-unmanaged-light-standard")

        let shortToggle = item("binance.side.short.details.toggle", in: app)
        reveal(shortToggle, in: app)
        shortToggle.tap()
        expectField("liquidation", of: "short", "强平价", "--", in: app)
        app.swipeUp()
        attachScreenshot("binance-unmanaged-light-standard-short")
    }

    // MARK: 数据中断与云服务的问题

    @MainActor
    func testStaleQuoteWarns() {
        let app = launch(.light, .standard, scenario: "stale")
        let stale = item("binance.market.stale", in: app)
        XCTAssertTrue(stale.waitForExistence(timeout: 12))
        XCTAssertEqual(stale.label, "与币安的数据已经中断超过 10 秒，上面的价格不是最新的，暂时不能下单；恢复后会自动可用。")
        XCTAssertEqual(item("binance.market.last", in: app).label, "612.34", "价格仍摆着，只是提醒它不是最新的")
        attachScreenshot("binance-stale-light-standard")
    }

    @MainActor
    func testProblemFromTheCloudIsTheFirstThingYouRead() {
        let app = launch(.light, .standard, scenario: "problem")
        let title = item("binance.problem.title", in: app)
        XCTAssertTrue(title.waitForExistence(timeout: 12))
        XCTAssertEqual(title.label, "云服务现在不能下单")
        XCTAssertTrue(item("binance.problem.message", in: app).label.hasPrefix("账户是单向持仓模式"))
        XCTAssertEqual(item("binance.market.noQuote", in: app).label, "还没有行情：云服务还没从币安读到数据。")
        XCTAssertFalse(item("binance.market.account", in: app).exists)
        XCTAssertEqual(item("binance.market.contract", in: app).label, "永续合约 · 双向持仓 · 逐仓 5 倍")
        attachScreenshot("binance-problem-light-standard")
    }

    @MainActor
    func testProblemInDarkAndLarge() {
        let dark = launch(.dark, .standard, scenario: "problem")
        XCTAssertTrue(item("binance.problem.title", in: dark).waitForExistence(timeout: 12))
        attachScreenshot("binance-problem-dark-standard")
        dark.terminate()

        let large = launch(.light, .xl, scenario: "problem")
        XCTAssertTrue(item("binance.problem.title", in: large).waitForExistence(timeout: 12))
        attachScreenshot("binance-problem-light-xl")
    }

    // MARK: 线上的问题

    @MainActor
    func testUnreachableCloudSaysWhatToFixAndOffersRetry() {
        let app = launch(.light, .standard, scenario: "cloud-unreachable")
        let title = item("binance.link.title", in: app)
        XCTAssertTrue(title.waitForExistence(timeout: 12))
        XCTAssertEqual(title.label, "连不上云服务，或它的回应不对")
        XCTAssertTrue(item("binance.link.message", in: app).label.hasPrefix("连不上云服务：请确认"))
        XCTAssertFalse(item("binance.link.note", in: app).exists, "没有旧数据，不说「下面是最后一次读到的数据」")
        XCTAssertFalse(item("binance.market.last", in: app).exists, "连不上就没有行情可摆")
        XCTAssertFalse(item("binance.side.long.title", in: app).exists)
        XCTAssertTrue(item("binance.retry", in: app).exists)
        attachScreenshot("binance-unreachable-light-standard")
        item("binance.retry", in: app).tap()
        XCTAssertTrue(item("binance.link.title", in: app).waitForExistence(timeout: 5), "重试之后夹具还是这个回答，横幅仍在")
    }

    @MainActor
    func testNotConfiguredPointsToSystemSettings() {
        let app = launch(.light, .standard, scenario: "not-configured")
        let message = item("binance.link.message", in: app)
        XCTAssertTrue(message.waitForExistence(timeout: 12))
        XCTAssertEqual(
            message.label, "还没有配置云服务：请到「系统管理」的「币安」组填写云服务地址和 HMAC 密钥。下单服务怎么安装见 docs/binance.md。")
        attachScreenshot("binance-not-configured-light-standard")
    }

    @MainActor
    func testOlderCloudIsSaidClearly() {
        let app = launch(.light, .standard, scenario: "cloud-outdated")
        let message = item("binance.link.message", in: app)
        XCTAssertTrue(message.waitForExistence(timeout: 12))
        XCTAssertTrue(message.label.contains("版本比页面旧"))
        XCTAssertTrue(message.label.contains("deploy-cloud"))
        XCTAssertFalse(item("binance.side.long.title", in: app).exists, "不认得的状态不摆")
        attachScreenshot("binance-outdated-light-standard")
    }

    @MainActor
    func testLinkBannersInDarkAndLarge() {
        let dark = launch(.dark, .standard, scenario: "cloud-unreachable")
        XCTAssertTrue(item("binance.link.title", in: dark).waitForExistence(timeout: 12))
        attachScreenshot("binance-unreachable-dark-standard")
        dark.terminate()

        let large = launch(.light, .xl, scenario: "cloud-unreachable")
        XCTAssertTrue(item("binance.link.title", in: large).waitForExistence(timeout: 12))
        XCTAssertTrue(item("binance.retry", in: large).exists, "大字号下重试按钮仍在")
        attachScreenshot("binance-unreachable-light-xl")
    }

    @MainActor
    func testADegradedLinkKeepsTheLastNumbersAndSaysTheyAreOld() {
        let app = launch(.light, .standard, scenario: "degraded")
        let note = item("binance.link.note", in: app)
        XCTAssertTrue(note.waitForExistence(timeout: 12))
        XCTAssertEqual(note.label, "下面是最后一次读到的数据，暂时不能下单。")
        XCTAssertTrue(item("binance.link.message", in: app).label.hasPrefix("云服务拒绝了 OneBox 的签名"))
        XCTAssertEqual(item("binance.market.last", in: app).label, "612.34", "数字仍摆着")
        XCTAssertEqual(item("binance.side.long.title", in: app).label, "多头持仓")
        attachScreenshot("binance-degraded-light-standard")
    }

    // MARK: OneBox 自己读失败

    @MainActor
    func testReadFailureSaysWhyAndKeepsRetrying() {
        let app = launch(.light, .standard, scenario: "state-error")
        let title = item("binance.failure.title", in: app)
        XCTAssertTrue(title.waitForExistence(timeout: 12))
        XCTAssertEqual(title.label, "无法读取币安的状态")
        XCTAssertEqual(item("binance.failure.message", in: app).label, "币安服务暂时读不出状态，会继续自动重试")
        XCTAssertFalse(item("loadState.loading", in: app).exists, "失败了就不再是「正在加载…」")
        XCTAssertTrue(item("binance.retry", in: app).exists)
        attachScreenshot("binance-failure-light-standard")
    }

    // MARK: 加载

    /// 第一次读还没回来时是几块骨架（行情与两个方向各占一块），不是一行「正在加载…」。
    @MainActor
    func testLoadingShowsSkeletonsInsteadOfALine() {
        let app = launch(.light, .standard, scenario: "loading")
        let skeletons = app.descendants(matching: .any).matching(identifier: "loadState.loading")
        XCTAssertTrue(skeletons.firstMatch.waitForExistence(timeout: 12))
        XCTAssertGreaterThanOrEqual(skeletons.count, 3, "行情与两个方向各是一块骨架")
        XCTAssertFalse(item("binance.market.last", in: app).exists, "还没读到就没有行情")
        XCTAssertFalse(app.activityIndicators.firstMatch.exists, "加载中不用转圈")
        attachScreenshot("binance-loading-light-standard")
    }

    @MainActor
    func testLoadingDark() {
        let app = launch(.dark, .standard, scenario: "loading")
        XCTAssertTrue(
            app.descendants(matching: .any).matching(identifier: "loadState.loading").firstMatch
                .waitForExistence(timeout: 12))
        attachScreenshot("binance-loading-dark-standard")
    }

    // MARK: 辅助

    @MainActor
    private func launch(
        _ appearance: FixtureAppearance, _ size: FixtureTextSize, scenario: String? = nil
    ) -> XCUIApplication {
        launchTool("binance", appearance, size, scenario: scenario)
    }

    @MainActor
    private func item(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
    }

    /// expectField 核对详情里的一格：旁白把名称和数值读在一起，两样都要在。
    @MainActor
    private func expectField(
        _ key: String, of side: String, _ title: String, _ value: String, in app: XCUIApplication,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        let field = item("binance.side.\(side).details.\(key)", in: app)
        XCTAssertTrue(field.waitForExistence(timeout: 5), "详情里要有「\(title)」", file: file, line: line)
        XCTAssertTrue(field.label.contains(title), "名称要在：\(field.label)", file: file, line: line)
        XCTAssertTrue(field.label.contains(value), "数值要在：\(field.label)", file: file, line: line)
    }

    /// sideOrder 按屏幕上从上到下的顺序，列出现在摆着的方向卡片（以卡片标题为准）。
    @MainActor
    private func sideOrder(in app: XCUIApplication) -> [String] {
        ["long", "short"]
            .compactMap { side -> (side: String, y: CGFloat)? in
                let title = item("binance.side.\(side).title", in: app)
                return title.exists ? (side, title.frame.minY) : nil
            }
            .sorted { $0.y < $1.y }
            .map(\.side)
    }

    /// reveal 滑动页面，直到元素点得到：元素在屏幕上半以上就往下拉，否则往上推。
    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, attempts: Int = 14) {
        XCTAssertTrue(element.waitForExistence(timeout: 12), "要点的元素得先出现：\(element)")
        for _ in 0..<attempts where !element.isHittable {
            if element.frame.midY < app.frame.midY { app.swipeDown() } else { app.swipeUp() }
        }
    }
}
