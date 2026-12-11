import XCTest

/// 币安界面测试（下单与止盈）：夹具回放，不连真实服务器，更不会下单。
/// 下单类请求在夹具里按请求体应答：只有界面发出的请求体恰好是测试预期的那一份才回成功，别的回一个看得见的错误，
/// 所以「成功的提示出现了」就证明表单里选的数量与金额原样发了出去（键按字母排序、数字怎么写就怎么发）。
/// 夹具在回放时不会记住「下过单」：成功之后下一次轮询读到的仍是原来的状态，所以这里只核对提示与横幅，不核对之后的持仓。
/// `flat` 空仓；默认夹具是一多一空；`pending-order` 多头只有一张开仓单；`flat-unconfirmed`、`flat-refused`、`flat-lost`
/// 是空仓时开仓分别得到「不确定」「被拒绝」「没有回音」；`stale` 是数据中断（所有按钮停用并说明原因）。
final class BinanceTradeTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    // MARK: 开仓

    @MainActor
    func testTheOpenFormStartsAtOneLotAndFiveDollars() {
        let app = launch(.light, .standard, scenario: "flat")
        let quantity = item("binance.side.long.order.qty.value", in: app)
        XCTAssertTrue(quantity.waitForExistence(timeout: 12))
        XCTAssertEqual(quantity.label, "1 张，最多 3（1 张 = 1 QQQ）")
        XCTAssertEqual(item("binance.side.long.order.profit.value", in: app).label, "5.0 美元")
        XCTAssertEqual(item("binance.side.long.order.qty.slider", in: app).value as? String, "1 张", "读屏软件读的是数量，不是百分比")
        XCTAssertTrue(app.buttons["做多挂单"].exists)
        XCTAssertTrue(app.buttons["做多挂单"].isEnabled)
        XCTAssertFalse(item("binance.side.long.order.reason", in: app).exists, "云服务允许下单，没有原因要说明")
        attachScreenshot("binance-order-open-light-standard")

        reveal(item("binance.side.short.order.qty.value", in: app), in: app)
        XCTAssertTrue(app.buttons["做空挂单"].exists, "空头有自己的表单，只开空头")
        attachScreenshot("binance-order-open-light-standard-short")
    }

    @MainActor
    func testOpeningALongAsksTwiceAndSendsWhatWasOnTheScreen() {
        let app = launch(.light, .standard, scenario: "flat")
        let quantity = item("binance.side.long.order.qty.value", in: app)
        XCTAssertTrue(quantity.waitForExistence(timeout: 12))

        // 数量 1 → 1.2、金额 5.0 → 5.2：夹具只认这一份请求体。
        let more = item("binance.side.long.order.qty.up", in: app)
        tapWhenSettled(more)
        tapWhenSettled(more)
        waitUntil(quantity, "label BEGINSWITH '1.2 张'", "数量加了两格")
        tapWhenSettled(item("binance.side.long.order.profit.up", in: app))
        waitUntil(item("binance.side.long.order.profit.value", in: app), "label == '5.2 美元'", "金额加了一格")

        let start = app.buttons["做多挂单"]
        reveal(start, in: app)
        tapWhenSettled(start)
        let confirm = app.buttons["确认做多 1.2 张，盈 5.2 美元平仓"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "第一步把要下的单写全")
        XCTAssertTrue(app.buttons["取消"].exists)
        XCTAssertFalse(item("toast.success", in: app).exists, "第一次点击只是进入确认态，还没有发请求")
        XCTAssertFalse(item("toast.error", in: app).exists)
        attachScreenshot("binance-order-confirm-light-standard")

        tapWhenSettled(confirm)
        XCTAssertTrue(waitForToast("success", containing: "已挂出多头开仓单", in: app), "夹具只认 qty 1.2、tp_usd 5.2 的请求体")
        XCTAssertFalse(item("toast.error", in: app).exists)
        attachScreenshot("binance-order-sent-light-standard")
    }

    @MainActor
    func testBackingOutOfTheConfirmationSendsNothing() {
        let app = launch(.light, .standard, scenario: "flat")
        let start = app.buttons["做多挂单"]
        XCTAssertTrue(start.waitForExistence(timeout: 12))
        tapWhenSettled(start)
        XCTAssertTrue(app.buttons["确认做多 1 张，盈 5.0 美元平仓"].waitForExistence(timeout: 5))

        tapWhenSettled(app.buttons["取消"])
        XCTAssertTrue(app.buttons["做多挂单"].waitForExistence(timeout: 5), "取消之后复原")
        XCTAssertFalse(app.buttons["确认做多 1 张，盈 5.0 美元平仓"].exists)
        XCTAssertFalse(item("toast.success", in: app).exists)
        XCTAssertFalse(item("toast.error", in: app).exists)
    }

    @MainActor
    func testChangingTheOrderForgetsTheConfirmation() {
        let app = launch(.light, .standard, scenario: "flat")
        let start = app.buttons["做多挂单"]
        XCTAssertTrue(start.waitForExistence(timeout: 12))
        tapWhenSettled(start)
        XCTAssertTrue(app.buttons["确认做多 1 张，盈 5.0 美元平仓"].waitForExistence(timeout: 5))

        tapWhenSettled(item("binance.side.long.order.qty.up", in: app))

        XCTAssertTrue(app.buttons["做多挂单"].waitForExistence(timeout: 5), "改了数量，旧的「是」作废，要重新确认")
        XCTAssertFalse(app.buttons["确认做多 1 张，盈 5.0 美元平仓"].exists)
        XCTAssertFalse(item("toast.success", in: app).exists)
    }

    @MainActor
    func testTheOpenFormInDarkAndLarge() {
        let dark = launch(.dark, .standard, scenario: "flat")
        XCTAssertTrue(item("binance.side.long.order.qty.value", in: dark).waitForExistence(timeout: 12))
        tapWhenSettled(dark.buttons["做多挂单"])
        XCTAssertTrue(dark.buttons["确认做多 1 张，盈 5.0 美元平仓"].waitForExistence(timeout: 5))
        attachScreenshot("binance-order-confirm-dark-standard")
        dark.terminate()

        let large = launch(.light, .xl, scenario: "flat")
        XCTAssertTrue(item("binance.side.long.order.qty.value", in: large).waitForExistence(timeout: 12))
        let up = item("binance.side.long.order.qty.up", in: large)
        reveal(up, in: large)
        XCTAssertGreaterThanOrEqual(up.frame.height, 44, "大字号下按钮仍有 44 点的点击范围")
        attachScreenshot("binance-order-open-light-xl")
        let start = large.buttons["做多挂单"]
        reveal(start, in: large)
        attachScreenshot("binance-order-open-light-xl-button")
    }

    // MARK: 加仓

    @MainActor
    func testAddingKeepsTheTargetUntilTheSliderMoves() {
        let app = launch(.light, .standard)
        openDetails(of: "long", in: app)
        let profit = item("binance.side.long.order.profit.value", in: app)
        reveal(profit, in: app)
        XCTAssertEqual(profit.label, "沿用 15.00 美元")
        XCTAssertEqual(item("binance.side.long.order.qty.value", in: app).label, "1 张，最多 3（1 张 = 1 QQQ）")
        attachScreenshot("binance-add-light-standard")

        let start = app.buttons["多头加仓挂单"]
        reveal(start, in: app)
        tapWhenSettled(start)
        let confirm = app.buttons["确认多头加仓 1 张"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "没动过金额：确认键上不提新的止盈目标")
        attachScreenshot("binance-add-confirm-light-standard")

        tapWhenSettled(confirm)
        XCTAssertTrue(waitForToast("success", containing: "已挂出多头加仓单", in: app), "夹具只认不带 tp_usd 的请求体")
    }

    @MainActor
    func testAddingWithANewTarget() {
        let app = launch(.light, .standard)
        openDetails(of: "long", in: app)
        let profit = item("binance.side.long.order.profit.value", in: app)
        reveal(profit, in: app)

        tapWhenSettled(item("binance.side.long.order.qty.up", in: app))
        tapWhenSettled(item("binance.side.long.order.profit.up", in: app))
        waitUntil(profit, "label == '15.2 美元'", "金额动过之后不再写沿用")

        let start = app.buttons["多头加仓挂单"]
        reveal(start, in: app)
        tapWhenSettled(start)
        let confirm = app.buttons["确认多头加仓 1.1 张，改为盈 15.2 美元平仓"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "按钮上写明改成多少")
        tapWhenSettled(confirm)
        XCTAssertTrue(waitForToast("success", containing: "已挂出多头加仓单", in: app), "夹具只认 qty 1.1、tp_usd 15.2 的请求体")
    }

    // MARK: 止盈价

    @MainActor
    func testMovingTheTakeProfitPrice() {
        let app = launch(.light, .standard)
        openDetails(of: "long", in: app)
        let value = item("binance.side.long.tp.value", in: app)
        reveal(value, in: app)
        XCTAssertEqual(value.label, "当前 615.20")
        XCTAssertEqual(item("binance.side.long.tp.lo", in: app).label, "612.60")
        XCTAssertEqual(item("binance.side.long.tp.hi", in: app).label, "622.20")
        XCTAssertEqual(item("binance.side.long.tp.slider", in: app).value as? String, "615.20")
        let apply = app.buttons["binance.side.long.tp.apply"]
        XCTAssertEqual(apply.label, "改止盈价")
        XCTAssertFalse(apply.isEnabled, "没拖过，没有东西可改")
        attachScreenshot("binance-tp-light-standard")

        tapWhenSettled(item("binance.side.long.tp.up", in: app))
        waitUntil(value, "label == '615.40（高于现价 3.06）'", "拖到 615.40：写选中的价格与离现价多远")
        XCTAssertEqual(apply.label, "改止盈价为 615.40")
        XCTAssertTrue(apply.isEnabled)
        attachScreenshot("binance-tp-picked-light-standard")

        tapWhenSettled(apply)
        XCTAssertTrue(waitForToast("success", containing: "已把多头的止盈价改为 615.40", in: app), "夹具只认 tp_price 615.40 的请求体")
    }

    @MainActor
    func testATakeProfitOutOfReachStandsAtTheNearEndAndSaysWhereItReallyIs() {
        let app = launch(.light, .standard)
        openDetails(of: "short", in: app)
        let value = item("binance.side.short.tp.value", in: app)
        reveal(value, in: app)
        XCTAssertEqual(value.label, "当前 598.00", "读数是止盈单真实的价格")
        XCTAssertEqual(item("binance.side.short.tp.lo", in: app).label, "602.40")
        XCTAssertEqual(item("binance.side.short.tp.hi", in: app).label, "607.80")
        XCTAssertEqual(item("binance.side.short.tp.slider", in: app).value as? String, "602.40", "够不着的价格，滑块停在近的一头")
        attachScreenshot("binance-tp-short-light-standard")
    }

    @MainActor
    func testTheTakeProfitInDarkAndLarge() {
        let dark = launch(.dark, .standard)
        openDetails(of: "long", in: dark)
        reveal(item("binance.side.long.tp.value", in: dark), in: dark)
        tapWhenSettled(item("binance.side.long.tp.up", in: dark))
        attachScreenshot("binance-tp-picked-dark-standard")
        dark.terminate()

        let large = launch(.light, .xl)
        openDetails(of: "long", in: large)
        let value = item("binance.side.long.tp.value", in: large)
        reveal(value, in: large)
        attachScreenshot("binance-tp-light-xl")
    }

    // MARK: 撤单

    @MainActor
    func testCancellingAWaitingOrderSaysWhichSide() {
        let app = launch(.light, .standard, scenario: "pending-order")
        let cancel = item("binance.side.long.entry.cancel", in: app)
        XCTAssertTrue(cancel.waitForExistence(timeout: 12))
        XCTAssertEqual(cancel.label, "撤销挂单")
        XCTAssertTrue(cancel.isEnabled)
        attachScreenshot("binance-cancel-light-standard")

        tapWhenSettled(cancel)
        XCTAssertTrue(waitForToast("success", containing: "已撤销多头挂单", in: app), "夹具只认只带 side 的请求体")
    }

    // MARK: 被拒绝与不确定

    @MainActor
    func testARefusalSaysWhatTheServerSaidAndIsNotUncertain() {
        let app = launch(.light, .standard, scenario: "flat-refused")
        openALong(in: app)

        XCTAssertTrue(waitForToast("error", containing: "币安的数据已经超过 10 秒没更新，暂时不能下单", in: app))
        XCTAssertFalse(item("binance.uncertain.title", in: app).exists, "一定没发出去的不算「结果不确定」")
        XCTAssertFalse(item("toast.success", in: app).exists)
        attachScreenshot("binance-order-refused-light-standard")
    }

    @MainActor
    func testAnUncertainOrderStaysOnScreenUntilTheUserHasSeenIt() {
        let app = launch(.light, .standard, scenario: "flat-unconfirmed")
        openALong(in: app)

        let title = item("binance.uncertain.title", in: app)
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        XCTAssertEqual(title.label, "这次操作的结果不确定")
        XCTAssertTrue(item("binance.uncertain.message", in: app).label.contains("不要重复点击"))
        XCTAssertTrue(waitForToast("error", containing: "不确定这次操作有没有被云服务接收", in: app))
        attachScreenshot("binance-order-uncertain-light-standard")

        // 提示几秒就没了，这一条要一直留着，直到点「知道了」。
        XCTAssertTrue(waitForDisappearance(of: item("toast.error", in: app), timeout: 15), "提示自己消失了")
        XCTAssertTrue(title.exists, "说明还在")
        attachScreenshot("binance-order-uncertain-light-standard-after-toast")

        tapWhenSettled(item("binance.uncertain.dismiss", in: app))
        waitUntilGone(title, "点了「知道了」之后收起")
    }

    @MainActor
    func testAnAnswerThatNeverCameIsUncertainToo() {
        let app = launch(.light, .standard, scenario: "flat-lost")
        openALong(in: app)

        let message = item("binance.uncertain.message", in: app)
        XCTAssertTrue(message.waitForExistence(timeout: 10))
        XCTAssertTrue(message.label.contains("可能已经执行"), message.label)
        attachScreenshot("binance-order-lost-light-standard")
    }

    @MainActor
    func testTheUncertainBannerInDarkAndLarge() {
        let dark = launch(.dark, .standard, scenario: "flat-unconfirmed")
        openALong(in: dark)
        XCTAssertTrue(item("binance.uncertain.title", in: dark).waitForExistence(timeout: 10))
        attachScreenshot("binance-order-uncertain-dark-standard")
        dark.terminate()

        let large = launch(.light, .xl, scenario: "flat-unconfirmed")
        openALong(in: large)
        XCTAssertTrue(item("binance.uncertain.dismiss", in: large).waitForExistence(timeout: 10), "大字号下按钮仍在")
        attachScreenshot("binance-order-uncertain-light-xl")
    }

    // MARK: 不能下单

    @MainActor
    func testWhenTheDataIsStaleEveryButtonIsOffAndSaysWhy() {
        let app = launch(.light, .standard, scenario: "stale")
        openDetails(of: "long", in: app)
        let reason = item("binance.side.long.order.reason", in: app)
        reveal(reason, in: app)
        XCTAssertTrue(reason.label.contains("与币安的数据已经中断超过 10 秒"), reason.label)
        XCTAssertFalse(app.buttons["多头加仓挂单"].isEnabled)
        XCTAssertFalse(app.buttons["binance.side.long.tp.apply"].isEnabled)
        XCTAssertFalse(item("binance.side.long.tp.slider", in: app).isEnabled, "数据中断时滑块也不能动")
        XCTAssertTrue(item("binance.side.long.tp.reason", in: app).exists, "改止盈价被挡的原因也写出来")
        attachScreenshot("binance-order-stale-light-standard")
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

    /// openALong 在空仓的多头表单上用默认的数量与金额点两次挂单。
    @MainActor
    private func openALong(in app: XCUIApplication) {
        let start = app.buttons["做多挂单"]
        XCTAssertTrue(start.waitForExistence(timeout: 12))
        tapWhenSettled(start)
        let confirm = app.buttons["确认做多 1 张，盈 5.0 美元平仓"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        tapWhenSettled(confirm)
    }

    /// openDetails 展开一个方向卡片的「详情与加仓」。
    @MainActor
    private func openDetails(of side: String, in app: XCUIApplication) {
        let toggle = item("binance.side.\(side).details.toggle", in: app)
        reveal(toggle, in: app)
        if toggle.value as? String != "已展开" { toggle.tap() }
        waitUntil(toggle, "value == '已展开'", "展开了「\(side)」的详情")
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
